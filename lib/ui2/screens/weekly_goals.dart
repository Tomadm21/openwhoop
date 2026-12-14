import 'dart:convert';

import '../../data/day_label.dart';
import '../../data/journal_fields.dart';
import '../../state/prefs.dart';

typedef WeekTargets = ({
  int strength,
  int? steps,
  double? protein,
  double? water,
  bool automatic,
  int? low,
  int? high,
});

String zoneGoalKey(bool high) => high ? 'week.zone45' : 'week.zone13';

int? zoneGoal(bool high) {
  try {
    final v = Prefs.getInt(zoneGoalKey(high), 0);
    return v > 0 && v <= 10080 ? v : null;
  } on TypeError {
    return null;
  }
}

// Never turn a malformed restore into an empty history on the next save.
Map<String, T>? _read<T>(
  String weeklyStorageKey,
  T Function(Map<String, dynamic>) decode,
) {
  if (!Prefs.loaded) return null;
  try {
    final rows =
        jsonDecode(Prefs.getString(weeklyStorageKey, '{}'))
            as Map<String, dynamic>;
    final result = <String, T>{};
    for (final date in rows.keys.toList()..sort()) {
      if (dayLabelBefore(date, 0) != date) return null;
      result[date] = decode(rows[date] as Map<String, dynamic>);
    }
    return result;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

// SharedPreferences updates its cache before the platform acknowledges it.
// Serialize read/modify/write and rollback, including overlapping reloads.
Future<void>? _tail;
Future<bool> _write(String weeklyStorageKey, String? Function() encode) {
  final task = (_tail ?? Future<void>.value()).then((_) async {
    final next = encode();
    if (next == null) return false;
    final old = Prefs.getString(weeklyStorageKey, '{}');
    if (next == old || await Prefs.setStringAcked(weeklyStorageKey, next)) {
      return true;
    }
    await Prefs.setStringAcked(weeklyStorageKey, old);
    return false;
  });
  final pending = task.then<void>((_) {}, onError: (Object _) {});
  _tail = pending;
  pending.whenComplete(() {
    if (identical(_tail, pending)) _tail = null;
  });
  return task;
}

/// External goals have no change log. Only keep what the week page actually
/// observed on a local day. A gap must stay a gap, even between equal targets.
class WeekGoalHistory {
  static const key = 'week.goals.v1';

  static WeekTargets _decode(Map<String, dynamic> row) {
    final WeekTargets goals = (
      strength: row['strength'] as int,
      steps: row['steps'] as int?,
      protein: (row['protein'] as num?)?.toDouble(),
      water: (row['water'] as num?)?.toDouble(),
      automatic: row['automatic'] as bool,
      low: row['low'] as int?,
      high: row['high'] as int?,
    );
    if (!_valid(goals)) throw const FormatException();
    return goals;
  }

  static bool _valid(WeekTargets goals) {
    final (:strength, :steps, :protein, :water, :low, :high, automatic: _) =
        goals;
    if (strength < 2 ||
        strength > 6 ||
        steps != null && (steps < 500 || steps > 100000) ||
        protein != null && (!protein.isFinite || protein <= 0) ||
        water != null &&
            (!water.isFinite ||
                water <= 0 ||
                water > kJournalFieldsByKey['water_ml']!.max) ||
        [low, high].whereType<int>().any((v) => v <= 0 || v > 10080)) {
      return false;
    }
    return true;
  }

  static Map<String, WeekTargets>? load() => _read(key, _decode);

  static Future<bool> observe(DateTime now, WeekTargets goals) =>
      _write(key, () {
        final history = load();
        if (history == null || !_valid(goals)) return null;
        final day = dayLabelOf(now);
        history[day] = goals;
        return jsonEncode({
          for (final MapEntry(key: date, value: g) in history.entries)
            date: {
              'strength': g.strength,
              'steps': g.steps,
              'protein': g.protein,
              'water': g.water,
              'automatic': g.automatic,
              'low': g.low,
              'high': g.high,
            },
        });
      });
}

/// Unlike the profile, these recurring goals are edited here. Each revision
/// takes effect on its own date and stays in force until explicitly changed.
/// The actual check-ins live exclusively in the journal.
class BehaviorPlan {
  static const key = 'week.behaviors.v1';
  final Map<String, Map<String, int>> _versions;
  final String _source;
  BehaviorPlan._(this._versions, this._source);

  static bool validTag(String tag) =>
      tag.isNotEmpty &&
      tag == tag.trim() &&
      tag.length <= 64 &&
      !RegExp(r'[\x00-\x1f\x7f]').hasMatch(tag);

  static BehaviorPlan? load() {
    final versions = _read(key, (row) {
      final goals = Map<String, int>.from(row);
      final names = <String>{};
      for (final MapEntry(key: tag, value: days) in goals.entries) {
        if (!validTag(tag) ||
            !names.add(tag.toLowerCase()) ||
            days < 1 ||
            days > 7) {
          throw const FormatException();
        }
      }
      return Map<String, int>.unmodifiable(goals);
    });
    return versions == null
        ? null
        : BehaviorPlan._(versions, Prefs.getString(key, '{}'));
  }

  Map<String, int> on(String date) {
    final last = _versions.keys.where((d) => d.compareTo(date) <= 0).lastOrNull;
    return _versions[last] ?? const {};
  }

  bool duplicate(String date, String tag, String? replacing) => on(
    date,
  ).keys.any((t) => t != replacing && t.toLowerCase() == tag.toLowerCase());

  Future<bool> save(DateTime now, {String? before, String? tag, int? days}) =>
      _write(key, () {
        final date = dayLabelOf(now);
        final goals = {...on(date)};
        if (load()?._source != _source ||
            before != null && !goals.containsKey(before) ||
            tag == null && (before == null || days != null) ||
            tag != null &&
                (!validTag(tag) ||
                    days == null ||
                    days < 1 ||
                    days > 7 ||
                    duplicate(date, tag, before))) {
          return null;
        }
        if (before != null) goals.remove(before);
        if (tag != null) goals[tag] = days!;
        return jsonEncode({..._versions, date: goals});
      });

  /// Count each local date at most once. Entries before a goal was added,
  /// during a pause, outside the selected week or in the future do not count.
  List<DateTime> confirmed(
    String tag,
    List<DateTime> week,
    String through,
    Map<String, Set<String>> journal,
  ) => [
    for (final date in week)
      if (dayLabelOf(date).compareTo(through) <= 0 &&
          on(dayLabelOf(date)).containsKey(tag) &&
          journal[dayLabelOf(date)]?.contains(tag) == true)
        date,
  ];
}
