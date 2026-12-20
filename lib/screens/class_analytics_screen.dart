import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/fees.dart';
import '../models/payment.dart';
import '../providers/payment_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/student_provider.dart';
import '../services/analytics.dart';
import '../services/whatsapp_service.dart';
import 'student_detail_screen.dart';
import 'widgets/monthly_bar_chart.dart';

class ClassAnalyticsScreen extends StatefulWidget {
  const ClassAnalyticsScreen({super.key, required this.className});
  final String className;
  @override
  State<ClassAnalyticsScreen> createState() => _State();
}

class _State extends State<ClassAnalyticsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int? _seasonIdx;

  Future<void> _refresh() async {
    await Future.wait([
      context.read<StudentProvider>().load(),
      context.read<PaymentProvider>().load(),
      context.read<SettingsProvider>().load(),
    ]);
  }

  Future<void> _remind(
    String phone,
    String name,
    String label,
    num balance,
  ) async {
    final message =
        'Hello $name, the class fee for $label is still pending. '
        'Balance: Rs. ${money(balance)}. '
        'Please ignore this message if you have already paid.';
    try {
      final opened = await WhatsAppService.openText(phone, message);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp could not be opened.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp could not be opened.')),
        );
      }
    }
  }

  Widget _selector(String label, VoidCallback? back, VoidCallback? next) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      IconButton(icon: const Icon(Icons.chevron_left), onPressed: back),
      Flexible(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      IconButton(icon: const Icon(Icons.chevron_right), onPressed: next),
    ],
  );

  Widget _stat(String label, String value) => Column(
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 4),
      Text(
        value,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    ],
  );

  List<Widget> _dueSection(
    Analytics analytics,
    ClassInfo classInfo,
    String period,
    String label,
    String chartKey,
  ) {
    final rows = analytics.rowsFor(classInfo, period);
    final summary = analytics.summarize(rows);
    const order = {
      FeeStatus.unpaid: 0,
      FeeStatus.partial: 1,
      FeeStatus.paid: 2,
      FeeStatus.noFee: 3,
    };
    rows.sort((a, b) {
      final statusOrder = order[a.status]!.compareTo(order[b.status]!);
      return statusOrder != 0
          ? statusOrder
          : a.student.regNo.compareTo(b.student.regNo);
    });
    final textTheme = Theme.of(context).textTheme;

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _stat('Expected', 'Rs. ${money(summary.expected)}'),
              _stat(
                'Collected',
                'Rs. ${money(analytics.collected(classInfo, period))}',
              ),
              _stat('Outstanding', 'Rs. ${money(summary.outstanding)}'),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          '${summary.paid} paid • ${summary.partial} partial • '
          '${summary.unpaid} unpaid',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Collected per ${classInfo.type == ClassType.term ? 'season' : 'month'}',
        style: textTheme.titleMedium,
      ),
      MonthlyBarChart(data: analytics.series(classInfo, 6), selected: chartKey),
      const SizedBox(height: 8),
      Text('Students (${rows.length})', style: textTheme.titleMedium),
      for (final row in rows)
        ListTile(
          dense: true,
          leading: switch (row.status) {
            FeeStatus.paid => const Icon(
              Icons.check_circle,
              color: Colors.green,
            ),
            FeeStatus.partial => const Icon(
              Icons.timelapse,
              color: Colors.amber,
            ),
            FeeStatus.unpaid => const Icon(
              Icons.radio_button_unchecked,
              color: Colors.red,
            ),
            FeeStatus.noFee => const Icon(Icons.help_outline),
          },
          title: Text(row.student.name),
          subtitle: Text(row.student.regNo),
          trailing: row.status == FeeStatus.paid
              ? Text('Rs. ${money(row.received)}')
              : row.status == FeeStatus.noFee
              ? const Text('No fee')
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Rs. ${money(row.balance)} due',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      tooltip: 'Remind on WhatsApp',
                      icon: const Icon(Icons.chat),
                      onPressed: () => _remind(
                        row.student.phone,
                        row.student.name,
                        label,
                        row.balance,
                      ),
                    ),
                  ],
                ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StudentDetailScreen(student: row.student),
            ),
          ),
        ),
    ];
  }

  List<Widget> _dailySection(Analytics analytics, ClassInfo classInfo) {
    final month = monthKey(_month);
    final byDay = analytics.dailyByDay(classInfo.name, month);
    final attendanceByDay = analytics.dailyAttendanceByDay(
      classInfo.name,
      month,
    );
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    final attendanceDays = attendanceByDay.keys.toList();
    for (final day in attendanceDays) {
      if (!days.contains(day)) days.add(day);
    }
    days.sort((a, b) => b.compareTo(a));
    final stats = analytics.dailyStats(classInfo, month);
    final today = dayKey(DateTime.now());
    final todayList =
        analytics.dailyByDay(classInfo.name, monthKey(DateTime.now()))[today] ??
        <Payment>[];
    final todayTotal = todayList.fold<num>(
      0,
      (total, payment) => total + payment.amount,
    );
    final todayStudents = todayList
        .map((payment) => payment.regNo)
        .toSet()
        .length;
    final textTheme = Theme.of(context).textTheme;

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _stat('Collected', 'Rs. ${money(stats.collected)}'),
              _stat('Attended', '${stats.attended}'),
              _stat('Paid', '${stats.paid}'),
              _stat('Pending', '${stats.pending}'),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          'Today: $todayStudents students • '
          'Rs. ${money(todayTotal)}',
        ),
      ),
      const SizedBox(height: 8),
      Text('Collected per month', style: textTheme.titleMedium),
      MonthlyBarChart(data: analytics.series(classInfo, 6), selected: month),
      const SizedBox(height: 8),
      Text('By day', style: textTheme.titleMedium),
      if (days.isEmpty)
        const ListTile(title: Text('No collections this month')),
      for (final day in days)
        Builder(
          builder: (_) {
            final paymentList = byDay[day] ?? const <Payment>[];
            final attendanceList =
                attendanceByDay[day] ?? const <AttendanceRecord>[];
            var paid = 0;
            var pending = 0;
            for (final record in attendanceList) {
              final fee = analytics.settings.feeBook.feeFor(
                classInfo.name,
                month,
              );
              final received = analytics.receivedFor(
                ClassType.daily,
                record.regNo,
                day,
              );
              if (fee > 0 && received >= fee) {
                paid++;
              } else if (fee > 0) {
                pending++;
              }
            }
            final collected = paymentList.fold<num>(
              0,
              (total, payment) => total + payment.amount,
            );
            return ListTile(
              dense: true,
              title: Text(day),
              subtitle: Text(
                '${attendanceList.length} attended • $paid paid • '
                '$pending pending',
              ),
              trailing: Text(
                'Rs. ${money(collected)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            );
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final students = context.watch<StudentProvider>();
    final payments = context.watch<PaymentProvider>();
    final settings = context.watch<SettingsProvider>();
    final loading = students.loading || payments.loading || settings.loading;
    final classInfo = settings.classOf(widget.className);

    if (classInfo == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.className)),
        body: const Center(child: Text('Class not found')),
      );
    }

    final analytics = Analytics(
      students.students,
      payments.ledger,
      settings,
      payments.attendance,
    );
    final now = DateTime.now();
    final monthKeyValue = monthKey(_month);
    final isCurrent = monthKeyValue == monthKey(now);

    final children = <Widget>[];
    if (classInfo.type == ClassType.term) {
      final seasons = settings.seasonsFor(classInfo.name);
      if (seasons.isEmpty) {
        children.add(
          const ListTile(
            title: Text('No seasons yet'),
            subtitle: Text('Add one in Settings → Seasons.'),
          ),
        );
      } else {
        final current = seasons.indexWhere(
          (season) => season.containsMonth(monthKey(now)),
        );
        final index =
            (_seasonIdx ?? (current >= 0 ? current : seasons.length - 1))
                .clamp(0, seasons.length - 1)
                .toInt();
        final season = seasons[index];
        children.add(
          _selector(
            season.title,
            index > 0 ? () => setState(() => _seasonIdx = index - 1) : null,
            index < seasons.length - 1
                ? () => setState(() => _seasonIdx = index + 1)
                : null,
          ),
        );
        children.addAll(
          _dueSection(
            analytics,
            classInfo,
            season.id,
            season.title,
            season.startMonth,
          ),
        );
      }
    } else {
      children.add(
        _selector(
          monthLabel(monthKeyValue),
          () =>
              setState(() => _month = DateTime(_month.year, _month.month - 1)),
          isCurrent
              ? null
              : () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1),
                ),
        ),
      );
      children.addAll(
        classInfo.type == ClassType.daily
            ? _dailySection(analytics, classInfo)
            : _dueSection(
                analytics,
                classInfo,
                monthKeyValue,
                monthLabel(monthKeyValue),
                monthKeyValue,
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${classInfo.name} • ${classInfo.typeLabel}'),
        actions: [
          loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh,
                ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: children,
        ),
      ),
    );
  }
}
