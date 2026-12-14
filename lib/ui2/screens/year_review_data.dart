import '../../compute/derivation_engine.dart' show kAlgoVersion;
import '../../data/band_reading.dart';
import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/journal_fields.dart';
import '../../data/whoop_coaching_history.dart';

enum ReviewHabit { workout, water, mood }

typedef ReviewRun = ({String start, String end, int length});
typedef ReviewPeak = ({String date, double value, int samples, bool whoop});

/// A run is evidence of consecutive logs within the selected year. Missing
/// days break it, even when the next known value is just one row away.
class HabitHistory {
  final Set<String> dates;
  final ReviewRun? longest;
  final ReviewRun? throughEnd;

  const HabitHistory._(this.dates, this.longest, this.throughEnd);

  factory HabitHistory(Iterable<String> labels, DateTime through) {
    final end = dayLabelOf(through);
    final dates = labels.where((d) => _inYear(d, end)).toSet().toList()..sort();
    ReviewRun? run, best;
    for (final date in dates) {
      final consecutive = run != null && dayLabelBefore(date, 1) == run.end;
      run = (
        start: consecutive ? run.start : date,
        end: date,
        length: consecutive ? run.length + 1 : 1,
      );
      if (best == null || run.length > best.length) best = run;
    }
    return HabitHistory._(
      Set.unmodifiable(dates),
      best,
      run?.end == end ? run : null,
    );
  }
}

bool _inYear(String date, String end) =>
    date.length == 10 &&
    date.startsWith(end.substring(0, 5)) &&
    date.compareTo(end) <= 0 &&
    dayLabelBefore(date, 0) == date;

class YearReviewData {
  final DateTime through;
  final Map<ReviewHabit, HabitHistory> habits;
  final List<ReviewPeak> sleep;
  final List<ReviewPeak> recovery;

  YearReviewData({
    required this.through,
    required Map<ReviewHabit, Iterable<String>> logs,
    this.sleep = const [],
    this.recovery = const [],
  }) : habits = {
         for (final habit in ReviewHabit.values)
           habit: HabitHistory(logs[habit] ?? const [], through),
       };
}

/// Choose a single source per day and field before grouping. Vendor scores
/// and local scores are not comparable for a shared maximum.
List<ReviewPeak> _peaks(
  String field,
  String end,
  Map<String, Map<String, num>> local,
  Map<String, Map<String, double>> imported,
) {
  final peaks = <bool, ReviewPeak>{};
  final dates = {...local.keys, ...imported.keys}.toList()..sort();
  for (final date in dates) {
    if (!_inYear(date, end)) continue;
    final r = bandReading(field, local[date]?[field], imported[date]);
    if (r == null) continue;
    final old = peaks[r.whoop];
    final higher = old == null || r.value > old.value;
    peaks[r.whoop] = (
      date: higher ? date : old.date,
      value: higher ? r.value : old.value,
      samples: (old?.samples ?? 0) + 1,
      whoop: r.whoop,
    );
  }
  return [for (final source in [false, true]) ?peaks[source]];
}

Future<YearReviewData> readYearReview(int year, DateTime now) async {
  final today = now.toLocal();
  if (year > today.year || year < 1) throw ArgumentError.value(year);
  final through = year == today.year ? today : DateTime(year, 12, 31);
  final start = DateTime(year);
  final from = dayLabelOf(start), end = dayLabelOf(through);
  final db = await LocalDb.instance;
  return db.transaction((tx) async {
    // v_sessions excludes private sessions and uses the local start date.
    // Count days, not sessions, including when a second source overlaps.
    final sessions = await tx.rawQuery('''
      SELECT DISTINCT date FROM v_sessions
      WHERE status = 'done' AND start_ts >= ? AND start_ts < ?
        AND end_ts > start_ts AND end_ts <= ?
    ''', [
      start.millisecondsSinceEpoch ~/ 1000,
      DateTime(year + 1).millisecondsSinceEpoch ~/ 1000,
      today.millisecondsSinceEpoch ~/ 1000,
    ]);
    final logs = <ReviewHabit, Set<String>>{
      ReviewHabit.workout: {for (final row in sessions) row['date'] as String},
      ReviewHabit.water: {},
      ReviewHabit.mood: {},
    };
    final fields = await tx.rawQuery('''
      SELECT date, field, value FROM journal_metric
      WHERE date BETWEEN ? AND ? AND field IN ('water_ml', 'mood')
    ''', [from, end]);
    for (final row in fields) {
      final field = row['field'] as String;
      final spec = kJournalFieldsByKey[field]!;
      final n = row['value'];
      if (n is! num || !n.isFinite || n > spec.max || n < 0) continue;
      if (spec.isRating && (n < 1 || n != n.round())) continue;
      // This is the habit of logging. An explicit zero is a water entry.
      final habit = field == 'water_ml' ? ReviewHabit.water : ReviewHabit.mood;
      logs[habit]!.add(row['date'] as String);
    }

    // Only closed days with an explicit provenance stamp qualify. Never
    // relabel an unversioned legacy record as a sensor measurement.
    final last = year == today.year ? dayLabelBefore(end, 1)! : end;
    final local = <String, Map<String, num>>{};
    final rows = await tx.rawQuery('''
      SELECT m.date, m.key, m.value FROM v_metric m
      JOIN metric_series_version v ON v.date = m.date
      JOIN day_result r ON r.day_id = v.date AND r.algo_version = v.algo_version
      LEFT JOIN metric_method mm ON mm.date = m.date AND mm.key = m.key
      WHERE m.date BETWEEN ? AND ? AND m.key IN ('tst_min', 'readiness')
        AND v.source = 'band' AND v.algo_version <= ?
        AND r.skipped = 0 AND r.partial = 0
        AND (mm.class IS NULL OR mm.class NOT IN ('estimated', 'unavailable'))
    ''', [from, last, kAlgoVersion]);
    for (final row in rows) {
      final value = row['value'];
      if (value is! num) continue;
      final field = row['key'] == 'tst_min' ? 'asleepMin' : 'recovery';
      (local[row['date'] as String] ??= {})[field] = value;
    }
    final imported = await WhoopCoachingHistory.dailyValues(tx, from, last);
    return YearReviewData(
      through: through,
      logs: logs,
      sleep: _peaks('asleepMin', last, local, imported),
      recovery: _peaks('recovery', last, local, imported),
    );
  });
}
