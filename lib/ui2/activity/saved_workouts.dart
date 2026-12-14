import 'dart:convert';

import '../../data/day_label.dart';
import '../../state/prefs.dart';
import 'catalogue.dart';
import 'strength_options.dart' show maxWorkSets;

/// Planned sets in exercise order. No performed sets, loads or session history.
/// A day card owns its contents, even if its source is changed or deleted.
class SavedWorkout {
  SavedWorkout._(this.id, this.version, this.name, Map<String, int> targets,
      {this.day, this.sourceId, this.sourceVersion})
      : targets = Map.unmodifiable(targets);

  final int id, version;
  final String name;
  final Map<String, int> targets;
  final String? day;
  final int? sourceId, sourceVersion;

  bool get available => targets.keys.every((k) => exerciseByKey(k) != null);

  static bool valid(String name, Map<String, int> targets) =>
      name.trim().isNotEmpty &&
      targets.isNotEmpty &&
      targets.entries.every((e) =>
          e.key.isNotEmpty && e.value >= 1 && e.value <= maxWorkSets);

  Map<String, Object> toJson() => {
    'id': id,
    'version': version,
    'name': name,
    // Preserve exercise order even through a backup that sorts object keys.
    'lifts': [for (final e in targets.entries) [e.key, e.value]],
    if (day != null) ...{
      'day': day!,
      'sourceId': sourceId!,
      'sourceVersion': sourceVersion!,
    },
  };

  static SavedWorkout _decode(Map<String, dynamic> item) {
    final id = item['id'] as int;
    final version = item['version'] as int;
    final day = item['day'] as String?;
    final name = item['name'] as String;
    final source = item['sourceId'] as int?;
    final revision = item['sourceVersion'] as int?;
    final lifts = <String, int>{};
    for (final lift in item['lifts'] as List) {
      if (lift is! List || lift.length != 2 || lifts.containsKey(lift.first)) {
        throw const FormatException();
      }
      lifts[lift.first as String] = lift.last as int;
    }
    if (id < 1 || version < 1 || !valid(name, lifts) ||
        (day == null
            ? source != null || revision != null
            : dayLabelBefore(day, 0) != day ||
                source == null || source < 1 || source >= id ||
                revision == null || revision < 1)) {
      throw const FormatException();
    }
    return SavedWorkout._(id, version, name, lifts,
        day: day, sourceId: source, sourceVersion: revision);
  }
}

/// One acknowledged write per change. Reject stale editors and preserve
/// malformed or newer data for recovery instead of replacing it on first edit.
class WorkoutLibrary {
  static const prefKey = 'gym.saved_workouts.v1';
  static bool _saving = false;

  WorkoutLibrary._(this._raw, this._next, List<SavedWorkout> items)
      : entries = List.unmodifiable(items);
  final String _raw;
  final int _next;
  final List<SavedWorkout> entries;

  static WorkoutLibrary? read() {
    if (!Prefs.loaded) return null;
    try {
      final raw = Prefs.getString(prefKey, '');
      if (raw.isEmpty) return WorkoutLibrary._('', 1, []);
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final next = map['next'] as int;
      if (map['v'] != 1 || next < 1) return null;
      final items = <SavedWorkout>[];
      final ids = <int>{};
      for (final data in map['items'] as List) {
        final item = SavedWorkout._decode(data as Map<String, dynamic>);
        if (item.id >= next || !ids.add(item.id)) return null;
        items.add(item);
      }
      return WorkoutLibrary._(raw, next, items);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  bool get current => !_saving && read()?._raw == _raw;

  Future<bool> _write(List<SavedWorkout> items, int next) async {
    if (!current) return false;
    _saving = true;
    try {
      final value = jsonEncode({'v': 1, 'next': next, 'items': items});
      if (await Prefs.setStringAcked(prefKey, value)) return true;
      // SharedPreferences has already changed its in-memory copy.
      await Prefs.setStringAcked(prefKey, _raw);
      return false;
    } finally {
      _saving = false;
    }
  }

  Future<bool> save(String name, Map<String, int> targets,
      {SavedWorkout? editing}) async {
    if (editing != null && !entries.contains(editing)) return false;
    if (!SavedWorkout.valid(name, targets)) return false;
    final item = SavedWorkout._(editing?.id ?? _next,
        (editing?.version ?? 0) + 1, name.trim(), targets,
        day: editing?.day, sourceId: editing?.sourceId,
        sourceVersion: editing?.sourceVersion);
    if (!item.available) return false;
    return _write([
      if (editing == null) item,
      for (final e in entries) e == editing ? item : e,
    ], editing == null ? _next + 1 : _next);
  }

  Future<SavedWorkout?> addToday(SavedWorkout template) async {
    if (!entries.contains(template) || template.day != null ||
        !template.available) {
      return null;
    }
    final copy = SavedWorkout._(_next, 1, template.name, template.targets,
        day: todayLabel(), sourceId: template.id,
        sourceVersion: template.version);
    return await _write([copy, ...entries], _next + 1) ? copy : null;
  }

  Future<bool> remove(SavedWorkout item) async =>
      entries.contains(item) &&
      await _write(entries.where((e) => e != item).toList(), _next);
}
