import 'dart:convert';
import 'dart:isolate';

import 'package:openstrap_analytics/edge.dart';

import '../ui2/activity/strength_measure.dart';
import '../ui2/activity/summary.dart'
    show LoggedSet, StrengthLog, strengthLoadInRange;
import 'series_codec.dart';

typedef StrengthRow = Map<String, Object?>;
typedef SplitReview = ({
  StrengthEstimate estimate,
  int? covered,
  int seconds,
  int pairs,
});

/// Use the same strict row adapter for relative work and calibration.
LoggedSet? recordedSet(StrengthRow row) {
  final key = row['exercise_key'];
  final reps = row['reps'], hold = row['hold_sec'], kg = row['load_kg'];
  if (key is! String ||
      key.trim().isEmpty ||
      (reps != null && reps is! int) ||
      (hold != null && hold is! int) ||
      !validWorkAmount(reps, hold) ||
      kg != null && (kg is! num || !strengthLoadInRange(kg.toDouble(), null))) {
    return null;
  }
  return LoggedSet(
    key,
    (reps as int?) ?? 0,
    loadKg: (kg as num?)?.toDouble(),
    holdSec: hold as int?,
    note: row['side'] as String? ?? '',
    at: DateTime.fromMillisecondsSinceEpoch((row['start_ts'] as int) * 1000),
  );
}

bool balancedSides(StrengthLog log) {
  final sides = log.sets.where((s) => s.side != null).toList();
  return sides.isEmpty ||
      sides.length == log.sets.length &&
          sides.where((s) => s.side == LiftSide.left).length * 2 ==
              sides.length;
}

Map<String, double>? _volumes(List<StrengthRow> rows) {
  final groups = <String, List<LoggedSet>>{};
  for (final row in rows) {
    final s = recordedSet(row);
    if (s == null || s.timed || s.loadKg == null || s.loadKg! <= 0) return null;
    (groups[s.exerciseKey] ??= []).add(s);
  }
  final result = <String, double>{};
  for (final e in groups.entries) {
    final log = StrengthLog(e.value);
    final kg = log.volumeKg;
    if (kg == null || !balancedSides(log)) return null;
    result[e.key] = kg;
  }
  return result;
}

// Stored elapsed coverage (not sample count for sparse wearables). Only use
// a frozen trace for its own window, with a matching sensor sample count.
int? _coverage(StrengthRow row) {
  final count = row['trace_samples'];
  if (count is! int || count <= 0) return null;
  if (row['raw'] == true) return count;
  final json = row['trace_json'];
  if (json is! String) return null;
  try {
    final trace = jsonDecode(json);
    if (trace is! Map || trace['trace_samples'] != count) return null;
    final seconds = trace.containsKey('trace_seconds')
        ? trace['trace_seconds']
        : count;
    if (seconds is! int || seconds < count) return null;
    final curve = SeriesCodec.decodeCurve(trace['hr']);
    if (curve is! List || curve.isEmpty || curve.length > count) return null;
    final start = row['start_ts'] as int, end = row['end_ts'] as int;
    if (seconds > end - start || count > curve.length * 60) return null;
    final avg = row['avg_hr'];
    if (avg is! num || !avg.isFinite) return null;
    var last = start - 60;
    var below = false, above = false;
    for (final point in curve) {
      if (point is! Map) return null;
      final t = point['t'], bpm = point['v'];
      if (t is! int ||
          t <= last ||
          t >= end ||
          t % 60 != 0 ||
          bpm is! num ||
          !bpm.isFinite ||
          bpm < 30 ||
          bpm > 240) {
        return null;
      }
      // Minute means and the session mean are rounded separately.
      if (bpm <= avg + 1) below = true;
      if (bpm >= avg - 1) above = true;
      last = t;
    }
    return below && above ? seconds : null;
  } on FormatException {
    return null;
  }
}

SplitReview _review(List<StrengthRow> sessions, List<StrengthRow> sets) {
  final byLog = <String, List<StrengthRow>>{};
  for (final row in sets) {
    (byLog[row['session_id'] as String] ??= []).add(row);
  }
  StrengthSession sample(StrengthRow row) => (
    start: row['start_ts'] as int,
    end: row['end_ts'] as int,
    covered: _coverage(row),
    bpm: row['avg_hr'] is num ? (row['avg_hr'] as num).toDouble() : null,
    volumeKg: _volumes(byLog[row['log_id']] ?? const []),
  );
  final target = sample(sessions.first);
  final history = <LabelledStrength>[
    for (final row in sessions.skip(1))
      (
        session: sample(row),
        muscular: row['whoop_muscular_pct'] as int,
        cardio: row['whoop_cardio_pct'] as int,
      ),
  ];
  return (
    estimate: estimateStrengthSplit(target, history),
    covered: target.covered,
    seconds: target.end - target.start,
    pairs: history.length,
  );
}

// Pass only value snapshots to the worker. Never capture the DB transaction.
Future<SplitReview> reviewSplit(
  List<StrengthRow> sessions,
  List<StrengthRow> sets,
) async {
  if (sessions.length == 1 &&
      sessions.first['trace_json'] == null &&
      sets.length < 200) {
    return _review(sessions, sets);
  }
  return Isolate.run(() => _review(sessions, sets));
}
