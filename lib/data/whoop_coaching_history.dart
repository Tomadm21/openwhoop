import 'package:sqflite/sqflite.dart';

import 'day_label.dart';

/// Separate WHOOP series. Its scores may inform a coaching choice but are
/// never appended to Edge's sensor baselines or used as workout set records.
class WhoopCoachingHistory {
  final String today;
  final Map<String, Map<String, double>> days;
  final Set<String> strengthDays;
  final List<({String date, String question, bool yes, String? note})> journal;
  final bool highWorkoutStrain;
  final int recentWorkouts;
  const WhoopCoachingHistory(
    this.today,
    this.days,
    this.strengthDays,
    this.journal, {
    this.highWorkoutStrain = false,
    this.recentWorkouts = 0,
  });

  static Future<Set<String>> strengthDaysSince(
    Database db,
    DateTime now, {
    DateTime? completedThrough,
  }) async {
    final start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final rows = await db.rawQuery(
      '''
      SELECT DISTINCT date FROM v_sessions
      WHERE source='whoop' AND status='done' AND type IN ('weight_training','strength','powerlifting','weightlifting','strength_trainer')
        AND start_ts BETWEEN ? AND ? AND end_ts BETWEEN start_ts AND ?
    ''',
      [
        start.millisecondsSinceEpoch ~/ 1000,
        now.millisecondsSinceEpoch ~/ 1000,
        (completedThrough ?? now).millisecondsSinceEpoch ~/ 1000,
      ],
    );
    return {for (final row in rows) row['date'] as String};
  }

  /// The same two import stores as dailyValues, restricted to the dates
  /// carrying the requested headline. Load the details only on selection.
  static Future<List<String>> readingDays(DatabaseExecutor db, {required bool sleep}) async {
    final rows = await db.rawQuery("""
      SELECT date FROM whoop_context WHERE field=? AND value IS NOT NULL
      UNION
      SELECT m.date FROM v_metric m JOIN metric_series_version v ON m.date=v.date
      WHERE v.source='whoop_export' AND m.key=? AND m.value IS NOT NULL
    """, [sleep ? 'asleepMin' : 'recovery', sleep ? 'tst_min' : 'readiness']);
    final today = todayLabel();
    return [for (final row in rows)
      if (row['date'] case final String date)
        if (dayLabelBefore(date, 0) == date && date.compareTo(today) <= 0) date];
  }

  static Future<Map<String, Map<String, double>>> dailyValues(
    DatabaseExecutor db,
    String from,
    String through,
  ) async {
    final days = <String, Map<String, double>>{};
    // Existing installs have WHOOP-valued metric_series rows but no separate
    // snapshot yet. Select only dates explicitly stamped with that source.
    const names = {
      'strain': 'strain',
      'calories_total': 'caloriesTotal',
      'rmssd': 'rmssd',
      'rhr': 'rhr',
      'tst_min': 'asleepMin',
      'readiness': 'recovery',
      'rem_min': 'remMin',
      'deep_min': 'deepMin',
      'light_min': 'lightMin',
      'efficiency': 'effPct',
      'spo2': 'spo2',
      'resp_rate': 'resp',
    };
    final old = await db.rawQuery(
      '''SELECT m.date,m.key,m.value FROM v_metric m
      JOIN metric_series_version v ON m.date=v.date
      WHERE v.source='whoop_export' AND m.date BETWEEN ? AND ? AND m.value IS NOT NULL''',
      [from, through],
    );
    for (final r in old) {
      final field = names[r['key']];
      if (field != null) {
        (days[r['date'] as String] ??= {})[field] = (r['value'] as num)
            .toDouble();
      }
    }
    final snapshots = await db.rawQuery(
      "SELECT date,field,value FROM whoop_context WHERE date BETWEEN ? AND ? AND field NOT LIKE 'journal/%'",
      [from, through],
    );
    for (final row in snapshots) {
      (days[row['date'] as String] ??= {})[row['field'] as String] =
          (row['value'] as num).toDouble();
    }
    return days;
  }

  static Future<({String date, double strain})?> lastStrainBefore(
    Database db,
    String day,
  ) async {
    final rows = await db.rawQuery(
      '''SELECT date, value FROM (
      SELECT date,value,1 AS priority FROM whoop_context
        WHERE field='strain' AND value BETWEEN 0 AND 21 AND date < ?
      UNION ALL
      SELECT m.date,m.value,0 AS priority FROM v_metric m
        JOIN metric_series_version v ON m.date=v.date
        WHERE v.source='whoop_export' AND m.key='strain'
        AND m.value BETWEEN 0 AND 21 AND m.date < ?
      ) ORDER BY date DESC, priority DESC LIMIT 1''',
      [day, day],
    );
    if (rows.isEmpty) return null;
    return (
      date: rows.first['date'] as String,
      strain: (rows.first['value'] as num).toDouble(),
    );
  }

  static Future<WhoopCoachingHistory> load(Database db, DateTime now) async {
    final today = dayLabelOf(now);
    final from = dayLabelBefore(today, 28)!;
    final days = await dailyValues(db, from, today);
    final journal =
        <({String date, String question, bool yes, String? note})>[];
    final rows = await db.rawQuery(
      '''SELECT date,field,value,note FROM whoop_context
      WHERE field LIKE 'journal/%' AND (date BETWEEN ? AND ? OR date=(
        SELECT MAX(date) FROM whoop_context WHERE field LIKE 'journal/%' AND date<=?))
      ORDER BY date DESC,field''',
      [from, today, today],
    );
    for (final r in rows) {
      final field = r['field'] as String, date = r['date'] as String;
      final v = (r['value'] as num).toDouble();
      if (field.startsWith('journal/')) {
        journal.add((
          date: date,
          question: field.substring(8),
          yes: v == 1,
          note: r['note'] as String?,
        ));
      }
    }
    final workouts = await db.rawQuery(
      '''SELECT date,strain FROM v_sessions
      WHERE source='whoop' AND status='done' AND start_ts>=? AND end_ts<=?''',
      [localDayStartSec(from), now.millisecondsSinceEpoch ~/ 1000],
    );
    final yesterday = dayLabelBefore(today, 1)!;
    final recent = <double>[], prior = <double>[];
    for (final w in workouts) {
      final strain = w['strain'];
      if (strain is num && strain.isFinite && strain >= 0 && strain <= 21) {
        ((w['date'] as String).compareTo(yesterday) >= 0 ? recent : prior).add(
          strain.toDouble(),
        );
      }
    }
    prior.sort();
    final heavy =
        prior.length >= 7 &&
        recent.any((s) => s > prior[((prior.length - 1) * .8).round()]);
    return WhoopCoachingHistory(
      today,
      days,
      await strengthDaysSince(db, now),
      journal,
      highWorkoutStrain: heavy,
      recentWorkouts: workouts.length,
    );
  }

  double? value(
    String date,
    String field, {
    double min = 0,
    double max = double.infinity,
  }) {
    final v = days[date]?[field];
    return v != null && v.isFinite && v >= min && v <= max ? v : null;
  }

  double? _medianBefore(
    String date,
    String field, {
    required double min,
    required double max,
  }) {
    final values = [
      for (final d in days.keys)
        if (d.compareTo(date) < 0)
          if (value(d, field, min: min, max: max) case final double v) v,
    ]..sort();
    if (values.length < 7) return null;
    return (values[(values.length - 1) ~/ 2] + values[values.length ~/ 2]) / 2;
  }

  /// A completed WHOOP cycle can cross midnight; ignore the open current
  /// day. Older imports lack cycle end; require a scored night on those days.
  List<double> get energyHistory => [
    for (final e in days.entries)
      if (e.key.compareTo(today) < 0 &&
          (e.value['cycleEnd'] != null ||
              value(e.key, 'asleepMin', min: 1, max: 1440) != null))
        if (value(e.key, 'caloriesTotal', min: 1) case final double kcal) kcal,
  ];

  double? get recovery => value(today, 'recovery', max: 100);
  double? get strain => value(today, 'strain', max: 21);
  double? get sleep => value(today, 'asleepMin', min: 1, max: 1440);
  bool get shortNight {
    final reference =
        value(today, 'sleepNeed', min: 1, max: 1440) ??
        _medianBefore(today, 'asleepMin', min: 1, max: 1440);
    return reference != null && sleep != null && sleep! < .8 * reference;
  }

  bool get lowRecovery {
    if (recovery != null) return recovery! < 34;
    final pulse = value(today, 'rhr', min: 1),
        hrv = value(today, 'rmssd', min: 1);
    final usualPulse = _medianBefore(today, 'rhr', min: 1, max: 250),
        usualHrv = _medianBefore(today, 'rmssd', min: 1, max: 500);
    return pulse != null &&
        hrv != null &&
        usualPulse != null &&
        usualHrv != null &&
        pulse > usualPulse * 1.1 &&
        hrv < usualHrv * .8;
  }

  bool get highLoad {
    if (highWorkoutStrain) return true;
    for (final date in [today, dayLabelBefore(today, 1)!]) {
      final v = value(date, 'strain', max: 21);
      final past = [
        for (final d in days.keys)
          if (d.compareTo(date) < 0)
            if (value(d, 'strain', max: 21) case final double n) n,
      ]..sort();
      if (v != null &&
          past.length >= 7 &&
          v > past[((past.length - 1) * .8).round()]) {
        return true;
      }
    }
    return false;
  }

  bool get reportedSore => journal.any(
    (e) =>
        e.date == today &&
        e.yes &&
        const {
          'hattest du muskelkater?',
          'experienced muscle soreness?',
          'had muscle soreness?',
        }.contains(e.question.toLowerCase()),
  );
}
