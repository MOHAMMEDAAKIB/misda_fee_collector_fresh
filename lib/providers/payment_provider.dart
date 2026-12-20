import 'package:flutter/foundation.dart';
import '../models/fees.dart';
import '../models/payment.dart';
import '../models/student.dart';
import '../services/auth_service.dart';
import '../services/sheets_service.dart';

class AlreadyPaidException implements Exception {}

class OverpaymentException implements Exception {
  OverpaymentException(this.balance);
  final num balance;
}

const _tabs = {
  ClassType.monthly: 'Payments',
  ClassType.daily: 'DailyPayments',
  ClassType.term: 'TermPayments',
};

class PaymentProvider extends ChangeNotifier {
  PaymentProvider(this._sheets, this._auth);
  final SheetsService _sheets;
  final AuthService _auth;

  final Map<ClassType, List<Payment>> ledger = {
    for (final type in ClassType.values) type: <Payment>[],
  };
  List<AttendanceRecord> attendance = [];
  bool loading = false;
  String? error;

  List<Payment> _parse(List<List<Object?>> rows) =>
      rows.where((row) => row.isNotEmpty).map(Payment.fromRow).toList();

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await _sheets.readMany([
        for (final type in ClassType.values) '${_tabs[type]}!A2:F',
        'DailyAttendance!A2:F',
      ]);
      for (var i = 0; i < ClassType.values.length; i++) {
        ledger[ClassType.values[i]] = _parse(data[i]);
      }
      attendance = data[3]
          .where((row) => row.isNotEmpty)
          .map(AttendanceRecord.fromRow)
          .toList();
    } catch (e) {
      error = 'Could not load payments: $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  num paidFor(ClassType type, String regNo, String period) => paymentsFor(
    type,
    regNo,
    period,
  ).fold<num>(0, (total, payment) => total + payment.amount);

  List<Payment> paymentsFor(ClassType type, String regNo, String period) =>
      ledger[type]!
          .where((payment) => payment.regNo == regNo && payment.month == period)
          .toList();

  AttendanceRecord? attendanceFor(String regNo, String day) {
    AttendanceRecord? latest;
    for (final record in attendance) {
      if (record.regNo == regNo && record.day == day) {
        latest = record;
      }
    }
    return latest;
  }

  bool isAttended(String regNo, String day) =>
      attendanceFor(regNo, day)?.isPresent ?? false;

  Future<AttendanceRecord> setAttendance(
    Student student,
    String day,
    bool present,
  ) async {
    final now = DateTime.now();
    final record = AttendanceRecord(
      id: 'A${now.millisecondsSinceEpoch}',
      regNo: student.regNo,
      day: day,
      status: present ? 'present' : 'absent',
      markedDate: now.toIso8601String().substring(0, 10),
      markedBy: _auth.user?.email ?? '',
    );
    await _sheets.append('DailyAttendance!A:F', record.toRow(), raw: true);
    attendance = [...attendance, record];
    notifyListeners();
    return record;
  }

  Future<Payment> addPayment(
    ClassType type,
    Student student,
    String period,
    num amount,
    num fee,
  ) async {
    if (fee <= 0) {
      throw Exception(
        'The fee is not set for ${student.className}. Check Settings.',
      );
    }
    if (amount <= 0) throw Exception('Enter an amount above 0.');

    ledger[type] = _parse(await _sheets.read('${_tabs[type]}!A2:F'));
    final balance = fee - paidFor(type, student.regNo, period);
    if (balance <= 0) {
      notifyListeners();
      throw AlreadyPaidException();
    }
    if (amount > balance) throw OverpaymentException(balance);

    final payment = Payment(
      id: 'P${DateTime.now().millisecondsSinceEpoch}',
      regNo: student.regNo,
      month: period,
      amount: amount,
      paidDate: DateTime.now().toIso8601String().substring(0, 10),
      collectedBy: _auth.user?.email ?? '',
    );
    await _sheets.append('${_tabs[type]}!A:F', payment.toRow(), raw: true);
    ledger[type] = [...ledger[type]!, payment];
    notifyListeners();
    return payment;
  }
}
