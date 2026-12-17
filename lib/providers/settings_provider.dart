import 'package:flutter/foundation.dart';
import '../models/fees.dart';
import '../services/sheets_service.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._sheets);
  final SheetsService _sheets;

  List<ClassInfo> classes = [];
  List<Season> seasons = [];
  FeeBook feeBook = FeeBook(<FeeRule>[]);
  bool loading = false;
  String? error;

  List<ClassInfo> get activeClasses =>
      classes.where((classInfo) => classInfo.active).toList();

  ClassInfo? classOf(String name) {
    for (final classInfo in classes) {
      if (classInfo.name.toLowerCase() == name.trim().toLowerCase()) {
        return classInfo;
      }
    }
    return null;
  }

  ClassType typeOf(String className) =>
      classOf(className)?.type ?? ClassType.monthly;

  List<Season> seasonsFor(String className) =>
      seasons
          .where(
            (season) =>
                season.className.toLowerCase() ==
                className.trim().toLowerCase(),
          )
          .toList()
        ..sort((a, b) => a.startMonth.compareTo(b.startMonth));

  Season? seasonAt(String className, String month) {
    for (final season in seasonsFor(className)) {
      if (season.containsMonth(month)) return season;
    }
    return null;
  }

  Season? seasonById(String id) {
    for (final season in seasons) {
      if (season.id == id) return season;
    }
    return null;
  }

  Future<void> _fetch() async {
    final data = await _sheets.readMany([
      'Classes!A2:E',
      'Fees!A2:C',
      'Seasons!A2:F',
    ]);
    classes = [
      for (var i = 0; i < data[0].length; i++)
        if (data[0][i].isNotEmpty && data[0][i][0].toString().trim().isNotEmpty)
          ClassInfo.fromRow(data[0][i], i + 2),
    ];
    feeBook = FeeBook([
      for (final row in data[1])
        if (row.length >= 3) FeeRule.fromRow(row),
    ]);
    seasons =
        [
              for (final row in data[2])
                if (row.length >= 6) Season.fromRow(row),
            ]
            .where(
              (season) => season.months > 0 && isMonthKey(season.startMonth),
            )
            .toList();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _fetch();
    } catch (e) {
      error = 'Could not load settings: $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> addClass(
    String name,
    String code,
    ClassType type,
    int termMonths,
  ) async {
    final n = name.trim();
    final c = code.trim().toUpperCase();
    if (n.isEmpty) throw Exception('Enter a class name.');
    if (!RegExp(r'^[A-Z0-9]{1,6}$').hasMatch(c)) {
      throw Exception('Code must be 1-6 letters or digits, e.g. G10.');
    }
    if (type == ClassType.term && termMonths != 4 && termMonths != 6) {
      throw Exception('Term length must be 4 or 6 months.');
    }
    await _fetch();
    if (classes.any(
      (classInfo) => classInfo.name.toLowerCase() == n.toLowerCase(),
    )) {
      throw Exception('That class already exists.');
    }
    if (classes.any((classInfo) => classInfo.code == c)) {
      throw Exception('The code $c is already used by another class.');
    }
    await _sheets.append('Classes!A:E', [
      n,
      c,
      'active',
      type.name,
      type == ClassType.term ? termMonths : '',
    ], raw: true);
    await _fetch();
    notifyListeners();
  }

  Future<void> setArchived(ClassInfo classInfo, bool archived) async {
    await _sheets.update('Classes!C${classInfo.rowNumber}', [
      archived ? 'archived' : 'active',
    ]);
    await _fetch();
    notifyListeners();
  }

  Future<void> setFee(String className, String fromMonth, num fee) async {
    if (fee <= 0) throw Exception('Fee must be above 0.');
    if (!isMonthKey(fromMonth)) {
      throw Exception('Choose a valid month.');
    }
    await _sheets.append('Fees!A:C', [className, fromMonth, fee], raw: true);
    await _fetch();
    notifyListeners();
  }

  Future<void> addSeason(
    ClassInfo classInfo,
    String startMonth,
    num fee,
  ) async {
    if (classInfo.type != ClassType.term || classInfo.termMonths <= 0) {
      throw Exception('${classInfo.name} is not a term class.');
    }
    if (fee <= 0) throw Exception('Enter the season fee.');
    if (!isMonthKey(startMonth)) {
      throw Exception('Choose a valid start month.');
    }
    await _fetch();
    final endMonth = addMonths(startMonth, classInfo.termMonths - 1);
    for (final season in seasonsFor(classInfo.name)) {
      if (startMonth.compareTo(season.endMonth) <= 0 &&
          season.startMonth.compareTo(endMonth) <= 0) {
        throw Exception('This overlaps the season ${season.title}.');
      }
    }
    await _sheets.append('Seasons!A:F', [
      '${classInfo.code}-$startMonth',
      classInfo.name,
      '',
      startMonth,
      classInfo.termMonths,
      fee,
    ], raw: true);
    await _fetch();
    notifyListeners();
  }
}
