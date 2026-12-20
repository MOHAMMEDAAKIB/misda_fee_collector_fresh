import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/fees.dart';
import '../models/payment.dart';
import '../models/student.dart';
import '../providers/payment_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/student_provider.dart';
import '../services/analytics.dart';
import '../services/whatsapp_service.dart';
import 'student_qr_screen.dart';

class StudentDetailScreen extends StatefulWidget {
  const StudentDetailScreen({super.key, required this.student});
  final Student student;
  @override
  State<StudentDetailScreen> createState() => _State();
}

class _State extends State<StudentDetailScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _day = DateTime.now();
  int? _seasonIdx;
  bool _busy = false;

  void _snack(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  String _clean(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Future<num?> _askAmount(num balance) {
    final controller = TextEditingController(text: balance.toString());
    return showDialog<num>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final text = controller.text.trim();
          final value = num.tryParse(text);
          String? error;
          if (text.isNotEmpty) {
            if (value == null || value <= 0) {
              error = 'Enter a valid amount';
            } else if (value > balance) {
              error = 'More than the balance (Rs. ${money(balance)})';
            }
          }
          final valid = value != null && value > 0 && value <= balance;
          return AlertDialog(
            title: const Text('Amount received'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    prefixText: 'Rs. ',
                    errorText: error,
                  ),
                  onChanged: (_) => setS(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  valid
                      ? 'Balance after: Rs. ${money(balance - value)}'
                      : 'Balance now: Rs. ${money(balance)}',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(ctx, value) : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addPayment(
    Student student,
    ClassType type,
    String period,
    num fee,
    num balance,
  ) async {
    final amount = await _askAmount(balance);
    if (amount == null || !mounted) return;

    final payments = context.read<PaymentProvider>();
    setState(() => _busy = true);
    try {
      if (type == ClassType.daily) {
        await payments.setAttendance(student, period, true);
      }
      await payments.addPayment(type, student, period, amount, fee);
      if (mounted) _snack('Payment saved');
    } on AlreadyPaidException {
      if (mounted) _snack('Already fully paid for this period.');
    } on OverpaymentException catch (error) {
      if (mounted) {
        _snack('The balance is only Rs. ${money(error.balance)}. Try again.');
      }
    } catch (error) {
      if (mounted) _snack(_clean(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendReceipt(
    Student student,
    String periodName,
    String periodLabel,
    num fee,
    num paid,
    Payment last,
  ) async {
    try {
      final opened = await WhatsAppService.openText(
        student.phone,
        WhatsAppService.receipt(
          student,
          last,
          periodName: periodName,
          periodLabel: periodLabel,
          fee: fee,
          totalPaid: paid,
        ),
      );
      if (!opened && mounted) _snack('WhatsApp could not be opened.');
    } catch (_) {
      if (mounted) _snack('WhatsApp could not be opened.');
    }
  }

  Future<void> _setStatus(Student student, String status) async {
    try {
      await context.read<StudentProvider>().setStatus([student.regNo], status);
    } catch (error) {
      if (mounted) _snack(_clean(error));
    }
  }

  Future<void> _setAttendance(Student student, String day, bool present) async {
    try {
      await context.read<PaymentProvider>().setAttendance(
        student,
        day,
        present,
      );
      if (mounted) {
        _snack(present ? 'Attendance marked' : 'Attendance removed');
      }
    } catch (error) {
      if (mounted) _snack(_clean(error));
    }
  }

  Widget _row(String label, num value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          'Rs. ${money(value)}',
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final students = context.watch<StudentProvider>();
    final payments = context.watch<PaymentProvider>();
    final settings = context.watch<SettingsProvider>();
    final student = students.students.firstWhere(
      (item) => item.regNo == widget.student.regNo,
      orElse: () => widget.student,
    );

    final type = settings.typeOf(student.className);
    final seasons = settings.seasonsFor(student.className);
    final now = DateTime.now();

    var period = '';
    var label = '';
    var periodName = 'Month';
    num fee = 0;
    var noSeason = false;
    VoidCallback? back;
    VoidCallback? next;

    if (type == ClassType.monthly) {
      period = monthKey(_month);
      label = monthLabel(period);
      fee = settings.feeBook.feeFor(student.className, period);
      back = () =>
          setState(() => _month = DateTime(_month.year, _month.month - 1));
      next = period == monthKey(now)
          ? null
          : () => setState(
              () => _month = DateTime(_month.year, _month.month + 1),
            );
    } else if (type == ClassType.daily) {
      periodName = 'Day';
      period = dayKey(_day);
      label = period;
      fee = settings.feeBook.feeFor(student.className, monthKey(_day));
      back = () =>
          setState(() => _day = DateTime(_day.year, _day.month, _day.day - 1));
      next = period == dayKey(now)
          ? null
          : () => setState(
              () => _day = DateTime(_day.year, _day.month, _day.day + 1),
            );
    } else {
      periodName = 'Season';
      if (seasons.isEmpty) {
        noSeason = true;
      } else {
        final current = seasons.indexWhere(
          (season) => season.containsMonth(monthKey(now)),
        );
        final index =
            (_seasonIdx ?? (current >= 0 ? current : seasons.length - 1))
                .clamp(0, seasons.length - 1)
                .toInt();
        final season = seasons[index];
        period = season.id;
        label = season.title;
        fee = season.fee;
        back = index > 0 ? () => setState(() => _seasonIdx = index - 1) : null;
        next = index < seasons.length - 1
            ? () => setState(() => _seasonIdx = index + 1)
            : null;
      }
    }

    final paid = noSeason ? 0 : payments.paidFor(type, student.regNo, period);
    final balance = fee - paid;
    final paymentList = noSeason
        ? <Payment>[]
        : payments.paymentsFor(type, student.regNo, period);
    final dailyAttended =
        type == ClassType.daily && payments.isAttended(student.regNo, period);

    String status;
    Color background;
    if (noSeason) {
      status = 'NO SEASON';
      background = Colors.orange.shade50;
    } else if (fee <= 0) {
      status = 'FEE NOT SET';
      background = Colors.orange.shade50;
    } else if (type == ClassType.daily && balance <= 0) {
      status = 'PAID';
      background = Colors.green.shade50;
    } else if (type == ClassType.daily && dailyAttended && paid > 0) {
      status = 'ATTENDED • PARTIALLY PAID';
      background = Colors.amber.shade50;
    } else if (type == ClassType.daily && dailyAttended) {
      status = 'ATTENDED • PAYMENT PENDING';
      background = Colors.amber.shade50;
    } else if (type == ClassType.daily && paid > 0) {
      status = 'NOT ATTENDED • PARTIALLY PAID';
      background = Colors.amber.shade50;
    } else if (type == ClassType.daily) {
      status = 'NOT ATTENDED';
      background = Colors.grey.shade200;
    } else if (balance <= 0) {
      status = 'PAID';
      background = Colors.green.shade50;
    } else if (paid > 0) {
      status = 'PARTIALLY PAID';
      background = Colors.amber.shade50;
    } else {
      status = 'NOT PAID';
      background = Colors.red.shade50;
    }

    final dailyByPeriod = <String, num>{};
    if (type == ClassType.daily) {
      for (final payment in payments.ledger[ClassType.daily]!) {
        if (payment.regNo == student.regNo &&
            payment.month.startsWith(monthKey(_day))) {
          dailyByPeriod[payment.month] =
              (dailyByPeriod[payment.month] ?? 0) + payment.amount;
        }
      }
    }
    final daysPaid = dailyByPeriod.entries.where((entry) {
      final paidOn = DateTime.tryParse(entry.key);
      if (paidOn == null) return false;
      final dailyFee = settings.feeBook.feeFor(
        student.className,
        monthKey(paidOn),
      );
      return dailyFee > 0 && entry.value >= dailyFee;
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(student.regNo),
        actions: [
          IconButton(
            tooltip: 'QR code',
            icon: const Icon(Icons.qr_code),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => StudentQrScreen(student: student),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(student.name, style: Theme.of(context).textTheme.headlineSmall),
          Text(
            '${student.className} (${classTypeLabel(type)}) • ${student.phone}',
          ),
          const SizedBox(height: 12),
          if (!student.isActive)
            Card(
              color: Colors.orange.shade50,
              child: ListTile(
                title: const Text('Inactive student'),
                trailing: FilledButton.tonal(
                  onPressed: () => _setStatus(student, 'active'),
                  child: const Text('Reactivate'),
                ),
              ),
            ),
          if (!noSeason)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: back,
                ),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: next,
                ),
              ],
            ),
          Card(
            color: background,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (noSeason)
                    Text(
                      'Add a season for ${student.className} in Settings → Seasons.',
                    )
                  else if (fee <= 0)
                    Text(
                      type == ClassType.term
                          ? 'This season has no fee.'
                          : 'Set the fee for ${student.className} in Settings → Fees.',
                    )
                  else ...[
                    _row(type == ClassType.daily ? 'Rate per day' : 'Fee', fee),
                    _row('Paid', paid),
                    _row('Balance', balance < 0 ? 0 : balance, bold: true),
                  ],
                ],
              ),
            ),
          ),
          if (type == ClassType.daily)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Days paid in ${monthLabel(monthKey(_day))}: $daysPaid',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final payment in paymentList)
            ListTile(
              dense: true,
              leading: const Icon(Icons.payments_outlined),
              title: Text('Rs. ${money(payment.amount)}'),
              subtitle: Text('${payment.paidDate} • ${payment.collectedBy}'),
            ),
          const SizedBox(height: 12),
          if (type == ClassType.daily && student.isActive && fee > 0)
            if (dailyAttended)
              OutlinedButton.icon(
                icon: const Icon(Icons.person_remove_alt_1),
                label: const Text('Undo attendance'),
                onPressed: _busy
                    ? null
                    : () => _setAttendance(student, period, false),
              )
            else
              OutlinedButton.icon(
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Mark attended'),
                onPressed: _busy
                    ? null
                    : () => _setAttendance(student, period, true),
              ),
          if (type == ClassType.daily && student.isActive && fee > 0)
            const SizedBox(height: 8),
          if (student.isActive && !noSeason && fee > 0 && balance > 0)
            FilledButton.icon(
              icon: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.payments),
              label: Text(
                type == ClassType.daily
                    ? 'Collect day fee'
                    : paid > 0
                    ? 'Add payment'
                    : 'Record payment',
              ),
              onPressed: _busy
                  ? null
                  : () => _addPayment(student, type, period, fee, balance),
            ),
          if (paymentList.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long),
              label: const Text('Send receipt on WhatsApp'),
              onPressed: () => _sendReceipt(
                student,
                periodName,
                label,
                fee,
                paid,
                paymentList.last,
              ),
            ),
          ],
          if (student.isActive)
            TextButton(
              onPressed: () => _setStatus(student, 'inactive'),
              child: const Text('Mark student as inactive'),
            ),
        ],
      ),
    );
  }
}
