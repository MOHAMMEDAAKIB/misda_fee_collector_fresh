import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/payment.dart';
import '../providers/payment_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/student_provider.dart';
import '../services/analytics.dart';
import 'class_analytics_screen.dart';
import 'widgets/monthly_bar_chart.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _State();
}

class _State extends State<AnalyticsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String get _key => monthKey(_month);
  bool get _isCurrent => _key == monthKey(DateTime.now());

  void _shift(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  Future<void> _refresh() async {
    await Future.wait([
      context.read<StudentProvider>().load(),
      context.read<PaymentProvider>().load(),
      context.read<SettingsProvider>().load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final students = context.watch<StudentProvider>();
    final payments = context.watch<PaymentProvider>();
    final settings = context.watch<SettingsProvider>();
    final loading = students.loading || payments.loading || settings.loading;
    final analytics = Analytics(
      students.students,
      payments.ledger,
      settings,
      payments.attendance,
    );
    final now = DateTime.now();
    final summary = analytics.summarize(analytics.currentDues(now));
    final warnings = analytics.setupWarnings(now);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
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
          children: [
            if (warnings.isNotEmpty)
              Card(
                color: Colors.orange.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Setup needed',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      for (final warning in warnings) Text('• $warning'),
                    ],
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _shift(-1),
                ),
                Text(monthLabel(_key), style: textTheme.titleLarge),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _isCurrent ? null : () => _shift(1),
                ),
              ],
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _Num(
                      'Cash received',
                      'Rs. ${money(analytics.cashInMonth(_key))}',
                    ),
                    _Num('Payments', '${analytics.cashCountInMonth(_key)}'),
                    _Num('Today', 'Rs. ${money(analytics.todayTotal)}'),
                  ],
                ),
              ),
            ),
            Text(
              'Cash received counts money by the day it was paid, across all '
              'class types.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Text('Last 6 months (cash)', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            MonthlyBarChart(data: analytics.cashLastMonths(6), selected: _key),
            const SizedBox(height: 16),
            Text('Dues right now', style: textTheme.titleMedium),
            Card(
              child: ListTile(
                title: Text('${summary.paid} of ${summary.billed} paid'),
                subtitle: Text(
                  '${summary.partial} partial • ${summary.unpaid} unpaid • '
                  'Rs. ${money(summary.outstanding)} outstanding\n'
                  'Monthly classes (this month) and term classes '
                  '(current season).',
                ),
                isThreeLine: true,
              ),
            ),
            const SizedBox(height: 16),
            Text('Class by class', style: textTheme.titleMedium),
            if (settings.classes.isEmpty)
              const ListTile(title: Text('No classes yet')),
            for (final classInfo in settings.classes)
              ListTile(
                title: Text(classInfo.name),
                subtitle: Text(
                  '${classInfo.typeLabel} • '
                  '${analytics.activeCount(classInfo.name)} active students',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Rs. ${money(analytics.cashByClassInMonth(classInfo.name, _key))}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('cash this month', style: textTheme.bodySmall),
                  ],
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ClassAnalyticsScreen(className: classInfo.name),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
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
}
