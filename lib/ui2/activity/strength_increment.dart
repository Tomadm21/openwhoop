import 'dart:convert';

import '../../l10n/decimal_text.dart';
import '../../state/prefs.dart';
import '../../state/units_controller.dart';
import 'summary.dart';

/// Plate sizes are equipment choices. Keep kg and lb choices independent so
/// changing units never turns a plate size into an arbitrary conversion.
class StrengthIncrement {
  const StrengthIncrement(this.exercise, this.catalogueKg, this.units);

  final String exercise;
  final double catalogueKg;
  final UnitsController? units;

  bool get imperial => units?.isImperial ?? false;
  String get unit => units?.weightUnit ?? 'kg';
  String get _key => 'workout.load_step.$unit.$exercise';

  String get _listKey => 'workout.load_list.$unit.$exercise';

  // The unnamed profile keeps the existing keys. Named equipment and the
  // selection travel together in one write. Never use user text in pref keys.
  String get _equipmentKey => 'workout.equipment.$exercise';
  ({String active, Map<String, Map<String, dynamic>> profiles}) get _equipment {
    final profiles = <String, Map<String, dynamic>>{};
    var active = '';
    try {
      final raw = Prefs.getString(_equipmentKey, '');
      if (raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['profiles'] is Map) {
          for (final entry in (decoded['profiles'] as Map).entries) {
            final name = entry.key;
            final data = entry.value;
            if (name is String && validName(name) && data is Map<String, dynamic>) {
              profiles[name] = data;
            }
          }
          if (profiles.containsKey(decoded['active'])) {
            active = decoded['active'] as String;
          }
        }
      }
    } on FormatException {
      // An unreadable profile must not prevent a workout.
    } on TypeError {
      // Older or malformed preference.
    }
    return (active: active, profiles: profiles);
  }

  String get profile => _equipment.active;
  List<String> get profiles => _equipment.profiles.keys.toList();
  static bool validName(String name) =>
      name.isNotEmpty && name.length <= 60 && name == name.trim() &&
      !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name) &&
      !const {'default', 'standard'}.contains(name.toLowerCase());

  bool canCreate(String name) => validName(name) &&
      !profiles.any((p) => p.toLowerCase() == name.toLowerCase());

  Future<bool> selectProfile(String name, {bool create = false}) {
    final data = _equipment;
    if (create) {
      if (!canCreate(name)) return Future.value(false);
      data.profiles[name] = {};
    } else if (name.isNotEmpty && !data.profiles.containsKey(name)) {
      return Future.value(false);
    }
    return _saveEquipment(name, data.profiles);
  }

  Future<bool> _saveEquipment(
    String active,
    Map<String, Map<String, dynamic>> profiles,
  ) async {
    final key = _equipmentKey;
    final String before;
    try {
      before = Prefs.getString(key, '');
    } on TypeError {
      return false;
    }
    final next = jsonEncode({'active': active, 'profiles': profiles});
    if (await Prefs.setStringAcked(key, next)) return true;
    await Prefs.setStringAcked(key, before);
    return false;
  }

  /// Values and inclusive ranges (5-20/2.5) share the same validation.
  /// Expand in hundredths of the display unit to avoid cumulative drift.
  List<double>? parseList(String text) {
    if (text.trim().isEmpty) return const [];
    final choices = <double>{};
    final number = RegExp(r'^[0-9]+([.,][0-9]{1,2})?$');
    for (final item in text.trim().split(RegExp(r'\s+'))) {
      if (number.hasMatch(item)) {
        final value = parse(item);
        if (value == null) return null;
        choices.add(value);
        continue;
      }
      final range = RegExp(r'^([0-9.,]+)[–-]([0-9.,]+)/([0-9.,]+)$').firstMatch(item);
      if (range == null) return null;
      final parts = range.groups([1, 2, 3]).cast<String>();
      if (parts.any((s) => !number.hasMatch(s) || parse(s) == null)) return null;
      final [start, end, delta] = parts
          .map((s) => (parseTypedNumber(s)! * 100).round()).toList();
      if (start >= end || (end - start) % delta != 0 ||
          (end - start) ~/ delta >= 500) {
        return null;
      }
      for (var n = start; n <= end; n += delta) {
        choices.add(imperial ? units!.weightToKg((n / 100).toString())! : n / 100);
      }
    }
    return choices.toList()..sort();
  }

  List<double> get available {
    try {
      final data = _equipment;
      if (data.active.isNotEmpty) {
        final list = data.profiles[data.active]?['${unit}List'];
        return list is String ? parseList(list) ?? const [] : const [];
      }
      return parseList(Prefs.getString(_listKey, '')) ?? const [];
    } on TypeError {
      return const [];
    }
  }

  String describe(List<double> values) =>
      values.map((v) => formatStrengthWeight(v, units)).join(' ');

  Future<bool> saveList(String input) async {
    final values = parseList(input);
    if (values == null) return false;
    final old = available;
    String encode(List<double> items) => items
        .map((v) => (units?.weightValue(v) ?? v).toStringAsFixed(2))
        .join(' ');
    final data = _equipment;
    if (data.active.isNotEmpty) {
      data.profiles[data.active]!['${unit}List'] = encode(values);
      return _saveEquipment(data.active, data.profiles);
    }
    final key = _listKey;
    final before = encode(old);
    if (await Prefs.setStringAcked(key, encode(values))) return true;
    await Prefs.setStringAcked(key, before);
    return false;
  }

  bool offers(double load) {
    final list = available;
    return list.isEmpty || list.any((v) => (v - load).abs() < 1e-6);
  }

  double progressionStep(double? previous) {
    if (previous == null || available.isEmpty) return kg;
    if (!offers(previous)) return 0;
    return step(previous, increase: true) - previous;
  }

  double get defaultKg => units?.loadStepKg(catalogueKg) ?? catalogueKg;

  // Hundredths in display units match the metric editor's precision.
  // Zero means "use the catalogue", including non-stepping bodyweight lifts.
  double get kg {
    if (catalogueKg <= 0) return 0;
    final data = _equipment;
    final Object? stored;
    try {
      stored = data.active.isEmpty
          ? Prefs.getInt(_key, 0)
          : data.profiles[data.active]?['${unit}Step'];
    } on TypeError {
      return defaultKg;
    }
    if (stored is! int || stored <= 0) return defaultKg;
    return parse((stored / 100).toString()) ?? defaultKg;
  }

  double? parse(String text) {
    final value = parseTypedNumber(text);
    if (value == null || value <= 0 || catalogueKg <= 0) return null;
    if (imperial) {
      if (value > kMaxStrengthLb || roundLbHalf(value) != value) return null;
      return units!.weightToKg(text);
    }
    if (value > kMaxStrengthKg ||
        double.parse(value.toStringAsFixed(2)) != value) {
      return null;
    }
    return value;
  }

  Future<bool> save(double valueKg) async {
    final value = units?.weightValue(valueKg) ?? valueKg;
    if (!value.isFinite || value <= 0 ||
        value > (imperial ? kMaxStrengthLb : kMaxStrengthKg) + 1e-6) {
      return false;
    }
    final stored = valueKg == defaultKg ? 0 : (value * 100).round();
    if (valueKg != defaultKg && (value * 100 - stored).abs() > 1e-6) return false;
    if (stored != 0 && parse((stored / 100).toString()) == null) return false;
    final data = _equipment;
    if (data.active.isNotEmpty) {
      data.profiles[data.active]!['${unit}Step'] = stored;
      return _saveEquipment(data.active, data.profiles);
    }
    final key = _key;
    final int before;
    try {
      before = Prefs.getInt(key, 0);
    } on TypeError {
      return false;
    }
    if (await Prefs.setIntAcked(key, stored)) return true;
    await Prefs.setIntAcked(key, before);
    return false;
  }

  /// The shared imperial stepper always adds 5 lb. For other plates use
  /// its same half-pound display grid and load cap, converting only once.
  double step(double currentKg, {required bool increase}) {
    final list = available;
    if (list.isNotEmpty) {
      final order = increase ? list : list.reversed;
      for (final choice in order) {
        final diff = choice - currentKg;
        if (increase ? diff > 1e-6 : diff < -1e-6) return choice;
      }
      return currentKg;
    }
    final delta = increase ? kg : -kg;
    if (!imperial || delta == 0 || delta.abs() == defaultKg) {
      return stepStrengthLoad(currentKg, delta, units);
    }
    final u = units!;
    final lb = roundLbHalf(u.weightValue(currentKg));
    final next = (lb + roundLbHalf(u.weightValue(delta))).clamp(
      0.0,
      kMaxStrengthLb,
    );
    return u.weightToKg(next.toString())!;
  }
}
