import 'dart:convert';

import '../../state/prefs.dart';

enum WeekActivity { strength, cardio, mobility, rest }

enum WeekPlace { home, gym, outdoors }

/// The strength entry holds shared preferences for all strength sessions.
/// StrengthWeekPlan alone owns their frequency and recurring weekdays.
typedef WeekSession = ({
  WeekActivity activity,
  int? weekday,
  int? minutes,
  WeekPlace? place,
});

enum ScheduleConflict { duplicate, restDay, invalid }

class WeeklySchedule {
  static const key = 'week.sessions.v1';
  static const mobilityMinutes = [5, 10, 15];

  final List<WeekSession> entries;
  final String _source;
  WeeklySchedule._(this.entries, this._source);

  Iterable<WeekSession> onDay(int weekday) =>
      entries.where((s) => s.weekday == weekday);

  WeekSession? get strength =>
      entries.where((s) => s.activity == WeekActivity.strength).firstOrNull;

  static ScheduleConflict? _check(
    Iterable<WeekSession> others,
    WeekSession session,
    Set<int> fixed,
  ) {
    final (:activity, :weekday, :minutes, :place) = session;
    if (activity == WeekActivity.strength
        ? weekday != null
        : weekday == null || weekday < 1 || weekday > 7) {
      return ScheduleConflict.invalid;
    }
    if (activity == WeekActivity.rest) {
      if (minutes != null || place != null) return ScheduleConflict.invalid;
      if (fixed.contains(weekday)) return ScheduleConflict.restDay;
    } else if (place == null ||
        minutes == null ||
        minutes <= 0 ||
        minutes > 1440 ||
        activity == WeekActivity.mobility && !mobilityMinutes.contains(minutes)) {
      return ScheduleConflict.invalid;
    }
    for (final item in others.where((s) => s.weekday == weekday)) {
      if (item.activity == activity) return ScheduleConflict.duplicate;
      if (activity == WeekActivity.rest || item.activity == WeekActivity.rest) {
        return ScheduleConflict.restDay;
      }
    }
    return null;
  }

  /// Invalid restores must not silently drop appointments on the next edit.
  static WeeklySchedule? load() {
    try {
      final source = Prefs.getString(key, '[]');
      final rows = jsonDecode(source);
      if (rows is! List || rows.length > 15) return null;
      final entries = <WeekSession>[];
      for (final row in rows) {
        if (row is! Map<String, dynamic>) return null;
        final WeekSession session = (
          activity: WeekActivity.values.byName(row['activity'] as String),
          weekday: row['weekday'] as int?,
          minutes: row['minutes'] as int?,
          place: row['place'] == null
              ? null
              : WeekPlace.values.byName(row['place'] as String),
        );
        // A later strength schedule change may overlap an existing rest day.
        // Keep both visible so the user can decide which to move.
        if (_check(entries, session, const {}) != null) return null;
        entries.add(session);
      }
      return WeeklySchedule._(List.unmodifiable(entries), source);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }

  ScheduleConflict? conflict(
    WeekSession session, {
    WeekSession? replacing,
    required Set<int> fixed,
  }) => _check(entries.where((s) => s != replacing), session, fixed);

  /// Replace in a single acknowledged write, including a move between days.
  Future<bool> save({
    WeekSession? before,
    WeekSession? after,
    required Set<int> fixed,
  }) async {
    if (before == after ||
        before != null && !entries.contains(before) ||
        after != null && conflict(after, replacing: before, fixed: fixed) != null ||
        load()?._source != _source) {
      return false;
    }
    final encoded = jsonEncode([
      for (final s in [...entries.where((s) => s != before), ?after])
        {
          'activity': s.activity.name,
          'weekday': s.weekday,
          'minutes': s.minutes,
          'place': s.place?.name,
        },
    ]);
    if (await Prefs.setStringAcked(key, encoded)) return true;
    await Prefs.setStringAcked(key, _source);
    return false;
  }
}
