// lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/fees.dart';
import '../models/payment.dart';
import '../providers/settings_provider.dart';
import '../providers/student_provider.dart';
import '../services/analytics.dart';
import '../services/reg_number.dart';

void _err(BuildContext c, Object e) => ScaffoldMessenger.of(c).showSnackBar(
  SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
);

void _ok(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Classes'),
            Tab(text: 'Fees'),
            Tab(text: 'Seasons'),
            Tab(text: 'Cleanup'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [_ClassesTab(), _FeesTab(), _SeasonsTab(), _CleanupTab()],
      ),
    ),
  );
}

// ---------------------------------------------------------------- Classes
class _ClassesTab extends StatelessWidget {
  const _ClassesTab();

  Future<void> _add(BuildContext context) async {
    final name = TextEditingController();
    final code = TextEditingController();
    var codeEdited = false;
    var type = ClassType.monthly;
    var termMonths = 4;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add class'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Class name',
                    hintText: 'Grade 10',
                  ),
                  onChanged: (v) {
                    if (!codeEdited) code.text = RegNumber.suggestCode(v);
                  },
                ),
                TextField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Code (used in reg number)',
                    hintText: 'G10',
                  ),
                  onChanged: (_) => codeEdited = true,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ClassType>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Payment type'),
                  items: [
                    for (final item in ClassType.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(switch (item) {
                          ClassType.monthly => 'Monthly fee',
                          ClassType.daily => 'Daily fee',
                          ClassType.term => 'Term (4 or 6 months)',
                        }),
                      ),
                  ],
                  onChanged: (value) => setS(() => type = value ?? type),
                ),
                if (type == ClassType.term)
                  DropdownButtonFormField<int>(
                    value: termMonths,
                    decoration: const InputDecoration(labelText: 'Term length'),
                    items: const [
                      DropdownMenuItem(value: 4, child: Text('4 months')),
                      DropdownMenuItem(value: 6, child: Text('6 months')),
                    ],
                    onChanged: (value) =>
                        setS(() => termMonths = value ?? termMonths),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await context.read<SettingsProvider>().addClass(
        name.text,
        code.text,
        type,
        termMonths,
      );
    } catch (e) {
      if (context.mounted) _err(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<SettingsProvider>();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Add class'),
      ),
      body: RefreshIndicator(
        onRefresh: st.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (st.classes.isEmpty)
              const ListTile(
                title: Text('No classes yet'),
                subtitle: Text('Tap "Add class" to create the first one.'),
              ),
            for (final c in st.classes)
              SwitchListTile(
                title: Text(c.name),
                subtitle: Text(
                  'Code: ${c.code}  •  ${c.typeLabel}  •  '
                  '${c.active ? 'Active' : 'Archived'}',
                ),
                value: c.active,
                onChanged: (v) async {
                  try {
                    await st.setArchived(c, !v);
                  } catch (e) {
                    if (context.mounted) _err(context, e);
                  }
                },
              ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- Fees
class _FeesTab extends StatefulWidget {
  const _FeesTab();
  @override
  State<_FeesTab> createState() => _FeesState();
}

class _FeesState extends State<_FeesTab> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String get _key => monthKey(_month);
  void _shift(int d) =>
      setState(() => _month = DateTime(_month.year, _month.month + d));

  Future<void> _setFee(ClassInfo c, num current) async {
    final ctl = TextEditingController(
      text: current > 0 ? current.toString() : '',
    );
    final fee = await showDialog<num>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${c.name} ${c.type == ClassType.daily ? 'rate' : 'fee'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                prefixText: 'Rs. ',
                labelText: c.type == ClassType.daily
                    ? 'Fee per day'
                    : 'Monthly fee',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Applies from ${monthLabel(_key)} onward, until you set a new '
              '${c.type == ClassType.daily ? 'rate' : 'fee'} for a later '
              'month. Earlier months are not changed.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, num.tryParse(ctl.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (fee == null || !mounted) return;
    try {
      await context.read<SettingsProvider>().setFee(c.name, _key, fee);
      if (mounted) _ok(context, 'Fee saved');
    } catch (e) {
      if (mounted) _err(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<SettingsProvider>();
    return RefreshIndicator(
      onRefresh: st.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shift(-1),
              ),
              Text(
                monthLabel(_key),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _shift(1),
              ),
            ],
          ),
          if (st.activeClasses
              .where((classInfo) => classInfo.type != ClassType.term)
              .isEmpty)
            const ListTile(title: Text('Add a class first (Classes tab).')),
          for (final c in st.activeClasses.where(
            (classInfo) => classInfo.type != ClassType.term,
          ))
            Builder(
              builder: (_) {
                final rule = st.feeBook.ruleFor(c.name, _key);
                final fee = rule?.fee ?? 0;
                final history =
                    st.feeBook.rules
                        .where(
                          (r) =>
                              r.className.toLowerCase() == c.name.toLowerCase(),
                        )
                        .toList()
                      ..sort((a, b) => b.fromMonth.compareTo(a.fromMonth));
                return ExpansionTile(
                  title: Text(c.name),
                  subtitle: Text(
                    rule == null
                        ? 'Not set for ${monthLabel(_key)}'
                        : 'Since ${monthLabel(rule.fromMonth)}',
                  ),
                  trailing: Text(
                    fee > 0
                        ? 'Rs. ${money(fee)}'
                              '${c.type == ClassType.daily ? ' / day' : ''}'
                        : '—',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: [
                    for (final r in history)
                      ListTile(
                        dense: true,
                        title: Text('From ${monthLabel(r.fromMonth)}'),
                        trailing: Text('Rs. ${money(r.fee)}'),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton.tonal(
                        onPressed: () => _setFee(c, fee),
                        child: Text('Set fee from ${monthLabel(_key)}'),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Seasons
class _SeasonsTab extends StatelessWidget {
  const _SeasonsTab();

  Future<void> _add(BuildContext context, ClassInfo classInfo) async {
    final settings = context.read<SettingsProvider>();
    final existing = settings.seasonsFor(classInfo.name);
    var startMonth = existing.isEmpty
        ? monthKey(DateTime.now())
        : addMonths(existing.last.endMonth, 1);
    final fee = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('New season • ${classInfo.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () =>
                        setS(() => startMonth = addMonths(startMonth, -1)),
                  ),
                  Text('Starts ${monthLabel(startMonth)}'),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () =>
                        setS(() => startMonth = addMonths(startMonth, 1)),
                  ),
                ],
              ),
              Text(
                'Runs ${classInfo.termMonths} months, until '
                '${monthLabel(addMonths(startMonth, classInfo.termMonths - 1))}.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              TextField(
                controller: fee,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  prefixText: 'Rs. ',
                  labelText: 'Season fee',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await settings.addSeason(
        classInfo,
        startMonth,
        num.tryParse(fee.text.trim()) ?? 0,
      );
    } catch (e) {
      if (context.mounted) _err(context, e);
    } finally {
      fee.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final termClasses = settings.activeClasses
        .where((c) => c.type == ClassType.term)
        .toList();
    return RefreshIndicator(
      onRefresh: settings.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (termClasses.isEmpty)
            const ListTile(
              title: Text('No term classes'),
              subtitle: Text(
                'Add a class with payment type "Term" in the Classes tab.',
              ),
            ),
          for (final classInfo in termClasses)
            ExpansionTile(
              initiallyExpanded: true,
              title: Text(classInfo.name),
              subtitle: Text('${classInfo.termMonths}-month seasons'),
              children: [
                for (final season in settings.seasonsFor(classInfo.name))
                  ListTile(
                    dense: true,
                    title: Text(season.title),
                    subtitle: Text(season.id),
                    trailing: Text('Rs. ${money(season.fee)}'),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.tonal(
                    onPressed: () => _add(context, classInfo),
                    child: const Text('Add season'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Cleanup
class _CleanupTab extends StatefulWidget {
  const _CleanupTab();
  @override
  State<_CleanupTab> createState() => _CleanupState();
}

class _CleanupState extends State<_CleanupTab> {
  String? _cls;
  bool _busy = false;

  Future<void> _deactivate() async {
    final sp = context.read<StudentProvider>();
    setState(() => _busy = true);
    try {
      await sp.load(); // fresh data before deciding who to change
      final targets = sp.students
          .where((s) => s.isActive && s.className == _cls)
          .toList();
      if (targets.isEmpty) {
        if (mounted) _err(context, Exception('No active students in $_cls.'));
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Deactivate ${targets.length} students?'),
          content: Text(
            'All active students in $_cls will be marked inactive. Their '
            'payment history stays in the sheet, and you can reactivate '
            'any student later.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await sp.setStatus(targets.map((s) => s.regNo), 'inactive');
      if (mounted) _ok(context, '${targets.length} students deactivated');
    } catch (e) {
      if (mounted) _err(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<SettingsProvider>();
    final students = context.watch<StudentProvider>().students;

    final names = {
      ...st.classes.map((c) => c.name),
      ...students.map((s) => s.className).where((n) => n.isNotEmpty),
    }.toList()..sort();

    int active(String n) =>
        students.where((s) => s.isActive && s.className == n).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'End-of-year cleanup',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Mark every student of a finished class as inactive. Inactive '
          'students disappear from lists and unpaid counts, but their '
          'payments are kept and still count in the collection totals.',
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _cls,
          decoration: const InputDecoration(
            labelText: 'Class',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final n in names)
              DropdownMenuItem(
                value: n,
                child: Text('$n (${active(n)} active)'),
              ),
          ],
          onChanged: (v) => setState(() => _cls = v),
        ),
        const SizedBox(height: 16),
        FilledButton.tonalIcon(
          icon: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.archive),
          label: const Text('Deactivate all students in this class'),
          onPressed: (_cls == null || _busy) ? null : _deactivate,
        ),
      ],
    );
  }
}
