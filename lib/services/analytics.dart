import '../models/fees.dart';
import '../models/payment.dart';
import '../models/student.dart';
import '../providers/settings_provider.dart';

enum FeeStatus { paid, partial, unpaid, noFee }

String money(num value) => value.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

class DueRow {
  DueRow(this.student, this.period, this.fee, this.received);
  final Student student;
  final String period;
  final num fee, received;

  num get balance => fee - received;

  FeeStatus get status {
    if (fee <= 0) return FeeStatus.noFee;
    if (received >= fee) return FeeStatus.paid;
    return received > 0 ? FeeStatus.partial : FeeStatus.unpaid;
  }
}

class DueSummary {
  int billed = 0, paid = 0, partial = 0, unpaid = 0;
  num expected = 0, outstanding = 0;
}

class DailyStats {
  int attended = 0, paid = 0, pending = 0;
  num collected = 0;
}

class Analytics {
  Analytics(
    this.students,
    this.ledger,
    this.settings, [
    this.attendance = const <AttendanceRecord>[],
  ]) {
    for (final entry in ledger.entries) {
      for (final payment in entry.value) {
        final key = '${entry.key.name}|${payment.regNo}|${payment.month}';
        _received[key] = (_received[key] ?? 0) + payment.amount;
      }
    }
    for (final record in attendance) {
      _latestAttendance['${record.regNo}|${record.day}'] = record;
    }
    for (final student in students) {
      _byReg[student.regNo] = student;
    }
  }

  final List<Student> students;
  final Map<ClassType, List<Payment>> ledger;
  final SettingsProvider settings;
  final List<AttendanceRecord> attendance;
  final Map<String, num> _received = {};
  final Map<String, Student> _byReg = {};
  final Map<String, AttendanceRecord> _latestAttendance = {};

  static String todayKey() => DateTime.now().toIso8601String().substring(0, 10);

  String classOfReg(String regNo) => _byReg[regNo]?.className ?? '(unknown)';

  int activeCount(String className) =>
      students.where((s) => s.isActive && s.className == className).length;

  List<Payment> get allPayments => [
    for (final payments in ledger.values) ...payments,
  ];

  num _sum(Iterable<Payment> payments) =>
      payments.fold<num>(0, (total, payment) => total + payment.amount);

  Iterable<Payment> get _today =>
      allPayments.where((payment) => payment.paidDate == todayKey());
  num get todayTotal => _sum(_today);
  int get todayCount => _today.length;

  Iterable<Payment> _paidIn(String month) =>
      allPayments.where((payment) => payment.paidDate.startsWith(month));
  num cashInMonth(String month) => _sum(_paidIn(month));
  int cashCountInMonth(String month) => _paidIn(month).length;

  num cashByClassInMonth(String className, String month) => _sum(
    _paidIn(month).where((payment) => classOfReg(payment.regNo) == className),
  );

  List<MapEntry<String, num>> cashLastMonths(int count) {
    final now = DateTime.now();
    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final key = monthKey(DateTime(now.year, now.month - i));
          return MapEntry<String, num>(key, cashInMonth(key));
        }(),
    ];
  }

  num _got(ClassType type, String regNo, String period) =>
      _received['${type.name}|$regNo|$period'] ?? 0;

  num receivedFor(ClassType type, String regNo, String period) =>
      _got(type, regNo, period);

  bool _registeredBy(Student student, String month) {
    final registered = RegExp(
      r'^\d{4}-\d{2}',
    ).stringMatch(student.registeredDate);
    return registered == null || registered.compareTo(month) <= 0;
  }

  DueRow? dueFor(Student student, ClassType type, String period) {
    if (type == ClassType.monthly) {
      if (!_registeredBy(student, period)) return null;
      return DueRow(
        student,
        period,
        settings.feeBook.feeFor(student.className, period),
        _got(type, student.regNo, period),
      );
    }
    if (type == ClassType.term) {
      final season = settings.seasonById(period);
      if (season == null || season.className != student.className) return null;
      if (!_registeredBy(student, season.endMonth)) return null;
      return DueRow(
        student,
        period,
        season.fee,
        _got(type, student.regNo, period),
      );
    }
    return null;
  }

  List<DueRow> rowsFor(ClassInfo classInfo, String period) {
    final rows = <DueRow>[];
    for (final student in students) {
      if (!student.isActive || student.className != classInfo.name) continue;
      final row = dueFor(student, classInfo.type, period);
      if (row != null) rows.add(row);
    }
    return rows..sort((a, b) => a.student.regNo.compareTo(b.student.regNo));
  }

  String? currentPeriod(ClassInfo classInfo, DateTime now) {
    final month = monthKey(now);
    if (classInfo.type == ClassType.monthly) return month;
    if (classInfo.type == ClassType.term) {
      return settings.seasonAt(classInfo.name, month)?.id;
    }
    return null;
  }

  List<DueRow> currentDues(DateTime now) {
    final rows = <DueRow>[];
    for (final classInfo in settings.classes) {
      final period = currentPeriod(classInfo, now);
      if (period != null) rows.addAll(rowsFor(classInfo, period));
    }
    return rows;
  }

  DueSummary summarize(Iterable<DueRow> rows) {
    final summary = DueSummary();
    for (final row in rows) {
      final status = row.status;
      if (status == FeeStatus.noFee) continue;
      summary.billed++;
      summary.expected += row.fee;
      if (status == FeeStatus.paid) {
        summary.paid++;
      } else if (status == FeeStatus.partial) {
        summary.partial++;
      } else {
        summary.unpaid++;
      }
      if (row.balance > 0) summary.outstanding += row.balance;
    }
    return summary;
  }

  List<String> setupWarnings(DateTime now) {
    final month = monthKey(now);
    final warnings = <String>[];
    for (final classInfo in settings.activeClasses) {
      if (activeCount(classInfo.name) == 0) continue;
      if (classInfo.type == ClassType.term) {
        if (settings.seasonAt(classInfo.name, month) == null) {
          warnings.add('${classInfo.name}: no season for this month');
        }
      } else if (settings.feeBook.feeFor(classInfo.name, month) <= 0) {
        warnings.add(
          classInfo.type == ClassType.daily
              ? '${classInfo.name}: daily rate not set'
              : '${classInfo.name}: monthly fee not set',
        );
      }
    }
    return warnings;
  }

  num collected(ClassInfo classInfo, String period) => _sum(
    (ledger[classInfo.type] ?? const <Payment>[]).where(
      (payment) =>
          classOfReg(payment.regNo) == classInfo.name &&
          (classInfo.type == ClassType.daily
              ? payment.month.startsWith(period)
              : payment.month == period),
    ),
  );

  Map<String, List<Payment>> dailyByDay(String className, String month) {
    final byDay = <String, List<Payment>>{};
    for (final payment in ledger[ClassType.daily] ?? const <Payment>[]) {
      if (payment.month.startsWith(month) &&
          classOfReg(payment.regNo) == className) {
        byDay.putIfAbsent(payment.month, () => []).add(payment);
      }
    }
    return byDay;
  }

  Map<String, List<AttendanceRecord>> dailyAttendanceByDay(
    String className,
    String month,
  ) {
    final byDay = <String, List<AttendanceRecord>>{};
    for (final record in _latestAttendance.values) {
      if (!record.isPresent || !record.day.startsWith(month)) continue;
      if (classOfReg(record.regNo) != className) continue;
      byDay.putIfAbsent(record.day, () => []).add(record);
    }
    return byDay;
  }

  DailyStats dailyStats(ClassInfo classInfo, String month) {
    final stats = DailyStats();
    stats.collected = collected(classInfo, month);
    for (final record in _latestAttendance.values) {
      if (!record.isPresent ||
          !record.day.startsWith(month) ||
          classOfReg(record.regNo) != classInfo.name) {
        continue;
      }
      stats.attended++;
      final fee = settings.feeBook.feeFor(classInfo.name, month);
      final paid = _got(ClassType.daily, record.regNo, record.day);
      if (fee > 0 && paid >= fee) {
        stats.paid++;
      } else if (fee > 0) {
        stats.pending++;
      }
    }
    return stats;
  }

  List<MapEntry<String, num>> series(ClassInfo classInfo, int count) {
    if (classInfo.type == ClassType.term) {
      final seasons = settings.seasonsFor(classInfo.name);
      final lastSeasons = seasons.length > count
          ? seasons.sublist(seasons.length - count)
          : seasons;
      return [
        for (final season in lastSeasons)
          MapEntry<String, num>(
            season.startMonth,
            collected(classInfo, season.id),
          ),
      ];
    }
    final now = DateTime.now();
    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final key = monthKey(DateTime(now.year, now.month - i));
          return MapEntry<String, num>(key, collected(classInfo, key));
        }(),
    ];
  }
}
