import 'payment.dart';

enum ClassType { monthly, daily, term }

ClassType parseClassType(String value) => ClassType.values.firstWhere(
  (type) => type.name == value.trim().toLowerCase(),
  orElse: () => ClassType.monthly,
);

String classTypeLabel(ClassType type) => switch (type) {
  ClassType.monthly => 'Monthly',
  ClassType.daily => 'Daily',
  ClassType.term => 'Term',
};

bool isMonthKey(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
  if (match == null) return false;
  final month = int.parse(match.group(2)!);
  return month >= 1 && month <= 12;
}

String addMonths(String ym, int count) {
  if (!isMonthKey(ym)) throw FormatException('Invalid month key: $ym');
  final parts = ym.split('-');
  return monthKey(DateTime(int.parse(parts[0]), int.parse(parts[1]) + count));
}

class ClassInfo {
  ClassInfo({
    required this.name,
    required this.code,
    required this.active,
    required this.rowNumber,
    this.type = ClassType.monthly,
    this.termMonths = 0,
  });

  final String name, code;
  final bool active;
  final int rowNumber;
  final ClassType type;
  final int termMonths;

  String get typeLabel => type == ClassType.term
      ? 'Term ($termMonths months)'
      : classTypeLabel(type);

  factory ClassInfo.fromRow(List<Object?> row, int rowNumber) {
    String cell(int index) =>
        index < row.length ? row[index].toString().trim() : '';
    return ClassInfo(
      name: cell(0),
      code: cell(1).toUpperCase(),
      active: cell(2).toLowerCase() != 'archived',
      rowNumber: rowNumber,
      type: parseClassType(cell(3)),
      termMonths: int.tryParse(cell(4)) ?? 0,
    );
  }
}

class FeeRule {
  FeeRule(this.className, this.fromMonth, this.fee);
  final String className, fromMonth;
  final num fee;

  factory FeeRule.fromRow(List<Object?> row) => FeeRule(
    row[0].toString().trim(),
    row[1].toString().trim(),
    num.tryParse(row[2].toString().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0,
  );
}

class FeeBook {
  FeeBook(this.rules);
  final List<FeeRule> rules;

  FeeRule? ruleFor(String className, String month) {
    FeeRule? best;
    for (final rule in rules) {
      if (rule.className.toLowerCase() != className.trim().toLowerCase()) {
        continue;
      }
      if (rule.fromMonth.compareTo(month) > 0) continue;
      if (best == null || rule.fromMonth.compareTo(best.fromMonth) >= 0) {
        best = rule;
      }
    }
    return best;
  }

  num feeFor(String className, String month) =>
      ruleFor(className, month)?.fee ?? 0;
}

class Season {
  Season({
    required this.id,
    required this.className,
    required this.label,
    required this.startMonth,
    required this.months,
    required this.fee,
  });

  final String id, className, label, startMonth;
  final int months;
  final num fee;

  String get endMonth => addMonths(startMonth, months - 1);
  bool containsMonth(String month) =>
      month.compareTo(startMonth) >= 0 && month.compareTo(endMonth) <= 0;

  String get title => label.isNotEmpty
      ? label
      : '${shortMonth(startMonth)} ${startMonth.substring(0, 4)} – '
            '${shortMonth(endMonth)} ${endMonth.substring(0, 4)}';

  factory Season.fromRow(List<Object?> row) {
    String cell(int index) =>
        index < row.length ? row[index].toString().trim() : '';
    return Season(
      id: cell(0),
      className: cell(1),
      label: cell(2),
      startMonth: cell(3),
      months: int.tryParse(cell(4)) ?? 0,
      fee: num.tryParse(cell(5).replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0,
    );
  }
}
