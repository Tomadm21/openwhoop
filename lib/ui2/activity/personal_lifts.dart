import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../state/prefs.dart';

enum MuscleArea {
  chest,
  back,
  shoulders,
  biceps,
  triceps,
  quads,
  hamstrings,
  glutes,
  calves,
  core;

  String get field => 'gym_soreness10_$name';
}

/// The identifier is permanent. Renaming or reassigning muscles would also
/// rewrite past volume, so a changed movement gets its own entry.
class PersonalLift {
  PersonalLift._(
    this.key,
    this.name,
    this.main,
    this.helpers,
    this.equipment,
    this.bodyweight,
    this.oneSide,
    this.multiJoint,
    this.archived,
    this.timed,
  );

  final String key, name, equipment;
  final MuscleArea main;
  final Set<MuscleArea> helpers;
  final bool bodyweight, oneSide, multiJoint, archived, timed;
  static const prefix = 'custom_';
  static const _pref = 'gym.personal_lifts.v1';
  static String? _pending, _cached;
  static Map<String, PersonalLift>? _index;

  Map<String, Object> toJson() => {
    'id': key,
    'name': name,
    'main': main.name,
    'helpers': [for (final area in helpers) area.name],
    'equipment': equipment,
    'bodyweight': bodyweight,
    'oneSide': oneSide,
    'multiJoint': multiJoint,
    'archived': archived,
    'timed': timed,
  };

  static PersonalLift _parse(Map<String, dynamic> row) {
    final lift = PersonalLift._(
      row['id'] as String,
      row['name'] as String,
      MuscleArea.values.byName(row['main'] as String),
      Set.unmodifiable(
        (row['helpers'] as List).map(
          (v) => MuscleArea.values.byName(v as String),
        ),
      ),
      row['equipment'] as String,
      row['bodyweight'] as bool,
      row['oneSide'] as bool,
      row['multiJoint'] as bool,
      row['archived'] as bool,
      row.containsKey('timed') ? row['timed'] as bool : false,
    );
    if (!RegExp(r'^custom_[0-9a-f]{32}$').hasMatch(lift.key) ||
        lift.name.trim().isEmpty ||
        lift.name.length > 80 ||
        lift.equipment.length > 60 ||
        lift.helpers.contains(lift.main)) {
      throw const FormatException();
    }
    return lift;
  }

  static Map<String, PersonalLift>? read() {
    if (!Prefs.loaded) return null;
    try {
      final raw = _pending ?? Prefs.getString(_pref, '');
      if (raw == _cached) return _index;
      final data = raw.isEmpty ? const [] : jsonDecode(raw) as List;
      final items = <String, PersonalLift>{};
      for (final row in data) {
        final lift = _parse(row as Map<String, dynamic>);
        if (items.containsKey(lift.key)) return null;
        items[lift.key] = lift;
      }
      _cached = raw;
      return _index = Map.unmodifiable(items);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  static Future<bool> _write(Iterable<PersonalLift> items) async {
    if (_pending != null) return false;
    final before = Prefs.getString(_pref, '');
    _pending = before;
    try {
      if (await Prefs.setStringAcked(_pref, jsonEncode(items.toList()))) {
        return true;
      }
      await Prefs.setStringAcked(_pref, before);
      return false;
    } finally {
      _pending = null;
    }
  }

  static Future<String?> add({
    required String name,
    required MuscleArea main,
    required Set<MuscleArea> helpers,
    required String equipment,
    required bool bodyweight,
    required bool oneSide,
    required bool multiJoint,
    bool timed = false,
  }) async {
    final current = read();
    final title = name.trim();
    if (current == null ||
        title.isEmpty ||
        title.length > 80 ||
        equipment.trim().length > 60 ||
        helpers.contains(main) ||
        current.values.any(
          (e) => !e.archived && e.name.toLowerCase() == title.toLowerCase(),
        )) {
      return null;
    }
    final id = prefix + const Uuid().v4().replaceAll('-', '');
    final lift = PersonalLift._(
      id,
      title,
      main,
      Set.unmodifiable(helpers),
      equipment.trim(),
      bodyweight,
      oneSide,
      multiJoint,
      false,
      timed,
    );
    return await _write([lift, ...current.values]) ? id : null;
  }

  Future<bool> toggleArchive() async {
    final current = read();
    if (current == null ||
        current[key] != this ||
        archived &&
            current.values.any(
              (e) => !e.archived && e.name.toLowerCase() == name.toLowerCase(),
            )) {
      return false;
    }
    return _write([
      for (final e in current.values)
        if (e == this) _parse({...toJson(), 'archived': !archived}) else e,
    ]);
  }
}
