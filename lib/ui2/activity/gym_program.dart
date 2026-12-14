import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/day_label.dart';
import '../../state/prefs.dart';
import 'gym_preferences.dart';

export 'gym_preferences.dart';

enum GymGoal { build, maintain, recompose, lose }

enum GymSplit { fullBody, upperLower, pushPull }

const gymA = [
  'leg_press',
  'bench_press',
  'barbell_row',
  'romanian_deadlift',
  'barbell_curl',
];
const gymB = [
  'back_squat',
  'incline_db_press',
  'lat_pulldown',
  'hip_thrust',
  'triceps_pushdown',
];

/// Each slot has a distinct alternative, so A and B remain disjoint. No load
/// or rep history is transferred to a different exercise.
const gymAlternatives = {
  'leg_press': 'front_squat',
  'bench_press': 'cable_fly',
  'barbell_row': 'pull_up',
  'incline_db_press': 'push_up',
  'triceps_pushdown': 'overhead_extension',
};

class GymProgram {
  const GymProgram({
    this.goal = GymGoal.build,
    this.preferences = const GymPreferences(),
    this.split = GymSplit.fullBody,
    this.swaps = const {},
    this.reduced = const {},
    this.bodyFatEstimate,
    this.cycleStart,
  });

  final GymGoal goal;
  final GymPreferences preferences;
  final GymSplit split;
  final Set<String> swaps, reduced;
  // Optional user estimate for the plan, never a measured body composition.
  final double? bodyFatEstimate;
  final String? cycleStart;

  /// A single opt-in calendar block. Midnight and daylight-saving transitions
  /// follow local dates. No automatic renewal when the six weeks end.
  int? cycleWeek([DateTime? on]) {
    final start = cycleStart;
    if (start == null) return null;
    final days = calendarDaysBetween(
      DateTime.parse(start),
      (on ?? DateTime.now()).toLocal(),
    );
    return days >= 0 && days < 42 ? days ~/ 7 + 1 : null;
  }

  bool lighterWeek([DateTime? on]) => switch (cycleWeek(on)) {
    1 || 6 => true,
    _ => false,
  };

  String requested(String slot) =>
      swaps.contains(slot) ? gymAlternatives[slot]! : slot;

  // Only unavailable equipment triggers a substitute. Explicit exclusions
  // and avoided regions remove the chosen lift without suggesting a workaround.
  String lift(String slot) {
    final key = requested(slot);
    if (preferences.avoids(key) || preferences.missing(key).isEmpty) return key;
    final alternative = key == slot ? gymAlternatives[slot] : slot;
    return alternative != null && preferences.allows(alternative)
        ? alternative
        : key;
  }

  String slotFor(String key) =>
      gymAlternatives.keys
          .where((s) => gymAlternatives[s] == key)
          .firstOrNull ??
      key;

  List<String> slots(bool first) => switch (split) {
    GymSplit.fullBody => first ? gymA : gymB,
    GymSplit.upperLower =>
      first
          ? const [
              'bench_press',
              'barbell_row',
              'incline_db_press',
              'lat_pulldown',
              'barbell_curl',
              'triceps_pushdown',
            ]
          : const [
              'leg_press',
              'romanian_deadlift',
              'back_squat',
              'hip_thrust',
            ],
    GymSplit.pushPull =>
      first
          ? const [
              'bench_press',
              'leg_press',
              'incline_db_press',
              'back_squat',
              'triceps_pushdown',
            ]
          : const [
              'barbell_row',
              'romanian_deadlift',
              'lat_pulldown',
              'hip_thrust',
              'barbell_curl',
            ],
  };

  List<String> template(bool first) {
    return preferences.order(slots(first).map(lift).where(preferences.allows));
  }

  // Training volume only. These preferences never set calorie targets.
  int base(int days) => switch (goal) {
    GymGoal.build =>
      days == 2
          ? 3
          : days <= 4
          ? 2
          : 1,
    GymGoal.recompose => days <= 4 ? 2 : 1,
    GymGoal.maintain || GymGoal.lose => days == 2 ? 2 : 1,
  };

  int sets(String key, int normal) =>
      reduced.contains(slotFor(key)) && normal > 1 ? normal - 1 : normal;

  Map<String, Object?> toJson() => {
    'goal': goal.name,
    'preferences': preferences.toJson(),
    if (cycleStart != null) 'cycleStart': cycleStart,
    'split': split.name,
    'swaps': swaps.toList()..sort(),
    'reduced': reduced.toList()..sort(),
    if (bodyFatEstimate != null) 'estimate': bodyFatEstimate,
  };

  static GymProgram? parse(Object? raw) {
    if (raw is! Map) return null;
    final goal = GymGoal.values.where((g) => g.name == raw['goal']).firstOrNull;
    final split = GymSplit.values
        .where((s) => s.name == raw['split'])
        .firstOrNull;
    final swaps = raw['swaps'],
        reduced = raw['reduced'],
        estimate = raw['estimate'];
    final preferences = raw.containsKey('preferences')
        ? GymPreferences.parse(raw['preferences'])
        : const GymPreferences();
    if (preferences == null ||
        !preferences.excluded.every(
          (key) =>
              gymA.contains(key) ||
              gymB.contains(key) ||
              gymAlternatives.containsValue(key),
        )) {
      return null;
    }
    final start = raw['cycleStart'];
    if (start != null &&
        (start is! String || dayLabelBefore(start, 0) != start)) {
      return null;
    }
    if (goal == null ||
        split == null ||
        swaps is! List ||
        !swaps.every(gymAlternatives.containsKey) ||
        reduced is! List ||
        !reduced.every((s) => gymA.contains(s) || gymB.contains(s)) ||
        estimate != null &&
            (estimate is! num ||
                !estimate.isFinite ||
                estimate <= 0 ||
                estimate >= 100)) {
      return null;
    }
    final plan = GymProgram(
      goal: goal,
      preferences: preferences,
      cycleStart: start as String?,
      split: split,
      swaps: Set<String>.unmodifiable(swaps.cast<String>()),
      reduced: Set<String>.unmodifiable(reduced.cast<String>()),
      bodyFatEstimate: (estimate as num?)?.toDouble(),
    );
    return plan.template(true).isEmpty && plan.template(false).isEmpty
        ? null
        : plan;
  }
}

/// One acknowledged write covers both the new program and the exact prior
/// version. Keep optimistic platform writes out of a concurrent session start.
class GymProgramStore {
  static const key = 'gym.cycle.v1';
  static final _revision = ValueNotifier<int>(0);
  static Listenable get changes => _revision;
  static String? _pending;
  static String get _raw {
    try {
      return _pending ?? Prefs.getString(key, '');
    } on TypeError {
      return '';
    }
  }

  static GymProgramStore read() {
    final raw = _raw;
    if (raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw);
        if (data is Map) {
          final current = GymProgram.parse(data['current']);
          if (current != null) {
            return GymProgramStore._(
              raw,
              current,
              GymProgram.parse(data['previous']),
            );
          }
        }
      } on FormatException {
        // Ignore an invalid backup. No partial program should take effect.
      }
    }
    return GymProgramStore._(raw, const GymProgram(), null);
  }

  GymProgramStore._(this._source, this.current, this.previous);
  final String _source;
  final GymProgram current;
  final GymProgram? previous;

  Future<bool> apply(GymProgram next) => _write(next, current);
  Future<bool> undo() async =>
      previous != null && await _write(previous!, null);

  Future<bool> _write(GymProgram next, GymProgram? previous) async {
    if (_pending != null ||
        _source != _raw ||
        GymProgram.parse(next.toJson()) == null) {
      return false;
    }
    final value = jsonEncode({'current': next, 'previous': previous});
    _pending = _source;
    try {
      if (!await Prefs.setStringAcked(key, value)) {
        await Prefs.setStringAcked(key, _source);
        return false;
      }
    } finally {
      _pending = null;
    }
    _revision.value++;
    return true;
  }
}
