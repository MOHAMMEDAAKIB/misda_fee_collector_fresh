import 'package:flutter_test/flutter_test.dart';
import 'package:misda_fee_collector/models/fees.dart';
import 'package:misda_fee_collector/models/payment.dart';
import 'package:misda_fee_collector/models/student.dart';

void main() {
  group('class and period models', () {
    test('legacy class rows default to monthly', () {
      final classInfo = ClassInfo.fromRow(['Grade 10', 'g10', 'active'], 2);

      expect(classInfo.type, ClassType.monthly);
      expect(classInfo.termMonths, 0);
      expect(classInfo.code, 'G10');
    });

    test('parses daily and term classes from sheet rows', () {
      expect(
        ClassInfo.fromRow(['Theory', 'TH', 'active', 'daily'], 3).type,
        ClassType.daily,
      );
      final term = ClassInfo.fromRow([
        'Scholarship',
        'SCH',
        'active',
        'term',
        '4',
      ], 4);
      expect(term.type, ClassType.term);
      expect(term.typeLabel, 'Term (4 months)');
    });

    test(
      'fee rules use the latest effective month, with later ties winning',
      () {
        final book = FeeBook([
          FeeRule('Grade 10', '2026-09', 1400),
          FeeRule('Grade 10', '2026-11', 1500),
          FeeRule('Grade 10', '2026-11', 1600),
        ]);

        expect(book.feeFor(' grade 10 ', '2026-10'), 1400);
        expect(book.feeFor('Grade 10', '2026-11'), 1600);
        expect(book.feeFor('Grade 10', '2026-08'), 0);
      },
    );

    test('season includes both boundary months across year changes', () {
      final season = Season(
        id: 'SCH-2026-11',
        className: 'Scholarship',
        label: '',
        startMonth: '2026-11',
        months: 4,
        fee: 12000,
      );

      expect(season.endMonth, '2027-02');
      expect(season.containsMonth('2026-11'), isTrue);
      expect(season.containsMonth('2027-02'), isTrue);
      expect(season.containsMonth('2027-03'), isFalse);
    });

    test('rejects invalid month keys before month arithmetic', () {
      expect(isMonthKey('2026-13'), isFalse);
      expect(isMonthKey('2026-11'), isTrue);
      expect(() => addMonths('2026-13', 1), throwsFormatException);
    });

    test('day and student batch keys use their documented fallbacks', () {
      expect(dayKey(DateTime(2026, 11, 9)), '2026-11-09');
      expect(
        Student(
          regNo: 'REG26TH0001',
          name: 'Student',
          phone: '',
          className: 'Theory',
          registeredDate: '',
        ).batchYear,
        '2026',
      );
    });
  });
}
