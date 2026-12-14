import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sqflite/sqflite.dart';

import '../ui2/activity/strength_measure.dart';
import 'day_label.dart';
import 'db.dart';
import 'step_calibration.dart';
import 'workout_strength_inputs.dart';

typedef WorkoutWindow = ({String id, int start, int end});

/// Both numbers must come from the same WHOOP summary. Never infer a
/// missing field from its partner, heart rate or logged sets.
class WhoopSplit {
  final int muscular, cardio;
  const WhoopSplit._(this.muscular, this.cardio);

  static WhoopSplit? read(Object? muscular, Object? cardio) =>
      muscular is int &&
          cardio is int &&
          muscular >= 0 &&
          cardio >= 0 &&
          muscular <= 100 &&
          cardio <= 100 &&
          muscular + cardio == 100
      ? WhoopSplit._(muscular, cardio)
      : null;
}

typedef MotionInterval = ({int seconds, int covered, double? maxDynamicG});
typedef WorkoutStrengthData = ({
  String? logId,
  List<Map<String, Object?>> rows,
  List<MotionInterval> motion,
  SplitReview? calibration,
});

/// Only what the user reviews. Notes, measurements and routes never leave
/// their original session. Even the exercise counts are read afresh.
class StrengthPreview {
  final WorkoutWindow window;
  final Map<String, int> exercises;
  const StrengthPreview._(this.window, this.exercises);

  int get count => exercises.values.fold(0, (a, b) => a + b);

  bool matches(StrengthPreview other) =>
      window == other.window && mapEquals(exercises, other.exercises);
}

class WorkoutAttachment {
  final WorkoutWindow window;
  final int? wearing;
  final bool _private, _ownsSets;
  final String? _logId;
  final StrengthPreview? preview;
  final WorkoutWindow? recording;
  final Object? _muscular, _cardio;
  WhoopSplit? get split =>
      canCompare ? WhoopSplit.read(_muscular, _cardio) : null;
  bool get hasSplitEntry =>
      canCompare && (_muscular != null || _cardio != null);

  const WorkoutAttachment._(
    this.window,
    this.wearing,
    this._private,
    this._ownsSets,
    this._logId,
    this.preview,
    this.recording,
    this._muscular,
    this._cardio,
  );

  bool get canCompare => !_private && recording == null;
  bool get canChoose => !_private && !_ownsSets && _logId == null;
  bool get canUnlink => _logId != null || recording != null;
}

WorkoutWindow _window(Map<String, Object?> row) => (
  id: row['id'] as String,
  start: row['start_ts'] as int,
  end: row['end_ts'] as int,
);

/// A recording references a log. The latter remains editable and is the
/// sole owner of its sets. Ignore missing, ambiguous or newly private pairs
/// in every read, including the SQL used for workout totals.
class WorkoutLinks {
  const WorkoutLinks();

  // Match validWorkAmount on both the preview and the SQL-only count path.
  static const _work =
      '''
    trim(s.exercise_key) <> '' AND (
      (typeof(s.reps) = 'integer' AND s.reps BETWEEN 1 AND $kMaxStrengthReps
       AND COALESCE(s.hold_sec, 0) = 0)
      OR (typeof(s.hold_sec) = 'integer' AND s.hold_sec BETWEEN 1 AND $kMaxHoldSec
          AND COALESCE(s.reps, 0) = 0))
  ''';
  static const _log =
      '''
    l.status = 'done' AND l.private = 0 AND l.end_ts > l.start_ts
    AND l.id <> '' AND l.strength_log_id IS NULL
    AND EXISTS (SELECT 1 FROM strength_set s WHERE s.session_id = l.id AND $_work)
  ''';
  static const _pairs =
      '''
    FROM sessions a JOIN sessions l ON l.id = a.strength_log_id
    WHERE a.status = 'done' AND a.private = 0 AND a.end_ts > a.start_ts
      AND a.id <> '' AND a.id <> l.id AND $_log
      AND NOT EXISTS (SELECT 1 FROM strength_set own WHERE own.session_id = a.id)
      AND NOT EXISTS (SELECT 1 FROM sessions other
        WHERE other.strength_log_id = l.id AND other.id <> a.id)
  ''';
  static const logIdsSql = 'SELECT l.id $_pairs';

  Future<Set<String>> linkedLogIds() async {
    final db = await LocalDb.instance;
    return {
      for (final row in await db.rawQuery(logIdsSql)) row['id'] as String,
    };
  }

  Future<WorkoutAttachment?> read(String id) async {
    final db = await LocalDb.instance;
    return db.transaction((tx) => _read(tx, id));
  }

  Future<WorkoutAttachment?> _read(Transaction tx, String id) async {
    final rows = await tx.rawQuery(
      '''
      SELECT id, start_ts, end_ts, private, activity_wearing, strength_log_id,
        whoop_muscular_pct, whoop_cardio_pct,
        EXISTS(SELECT 1 FROM strength_set s WHERE s.session_id = a.id) AS own
      FROM sessions a WHERE id = ? AND id <> ''
        AND status = 'done' AND end_ts > start_ts
    ''',
      [id],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final logId = row['strength_log_id'] as String?;
    final hidden = row['private'] != 0;
    final own = row['own'] == 1;
    StrengthPreview? preview;
    WorkoutWindow? recording;
    if (!hidden && logId != null) {
      final logs = await _logs(tx, '$_pairs AND a.id = ?', [id]);
      preview = logs.singleOrNull;
    } else if (!hidden && own) {
      final owner = await tx.rawQuery(
        'SELECT a.id, a.start_ts, a.end_ts $_pairs AND l.id = ?',
        [id],
      );
      if (owner.isNotEmpty) recording = _window(owner.single);
    }
    return WorkoutAttachment._(
      _window(row),
      Wearing.parse(row['activity_wearing']),
      hidden,
      own,
      logId,
      preview,
      recording,
      row['whoop_muscular_pct'],
      row['whoop_cardio_pct'],
    );
  }

  Future<bool> setSplit(WorkoutAttachment activity, WhoopSplit? split) async {
    if (!activity.canCompare) return false;
    final w = activity.window;
    final db = await LocalDb.instance;
    return await db.update(
          'sessions',
          {
            'whoop_muscular_pct': split?.muscular,
            'whoop_cardio_pct': split?.cardio,
          },
          where:
              "id = ? AND status = 'done' AND private = 0 AND start_ts = ? AND end_ts = ? "
              'AND whoop_muscular_pct IS ? AND whoop_cardio_pct IS ? '
              'AND id NOT IN ($logIdsSql)',
          whereArgs: [
            w.id,
            w.start,
            w.end,
            activity._muscular,
            activity._cardio,
          ],
        ) ==
        1;
  }

  /// Always anchor motion to the recording. Only the set rows come from
  /// the log, which may have been entered later. Read the pair atomically.
  Future<WorkoutStrengthData?> strength(WorkoutAttachment activity) async {
    if (!activity.canCompare) return null;
    final db = await LocalDb.instance;
    final snapshot = await db.transaction((tx) async {
      final w = activity.window;
      final a = await _read(tx, w.id);
      if (a == null ||
          !a.canCompare ||
          a.window != w ||
          a.preview?.window != activity.preview?.window ||
          a._ownsSets != activity._ownsSets ||
          a._muscular != activity._muscular ||
          a._cardio != activity._cardio) {
        return null;
      }
      final log = a._ownsSets ? w.id : a.preview?.window.id;
      final day = dayLabelOf(
        DateTime.fromMillisecondsSinceEpoch(w.start * 1000),
      );
      final first = localDayStartSec(dayLabelBefore(day, 30)!)!;
      final midnight = localDayStartSec(day)!;
      // Use the recording date even if its log was entered later. The same
      // valid owner supplies the sets, HR window and paired label exactly once.
      const owners =
          """
        FROM sessions r
        LEFT JOIN (SELECT a.id AS owner, l.id AS log $_pairs) pair ON pair.owner = r.id
        JOIN sessions l ON l.id = COALESCE(pair.log,r.id)
        WHERE r.status = 'done' AND r.private = 0 AND r.end_ts > r.start_ts
          AND r.id <> '' AND (r.strength_log_id IS NULL OR pair.log IS NOT NULL)
          AND NOT EXISTS (SELECT 1 FROM sessions x WHERE x.strength_log_id = r.id)
          AND (r.id = ? OR (r.start_ts >= ? AND r.start_ts < ? AND r.end_ts <= ?
            AND l.end_ts <= ? AND r.interrupted IS NOT 1 AND l.interrupted IS NOT 1))
      """;
      final args = [w.id, first, midnight, w.start, w.start];
      final rows = log == null
          ? const <StrengthRow>[]
          : await tx.rawQuery(
              """
        SELECT s.session_id, o.start_ts, s.exercise_key, s.reps, s.hold_sec, s.load_kg,
               CASE WHEN s.note IN (?, ?) THEN s.note END AS side
        FROM (SELECT l.id, r.start_ts $owners) o JOIN strength_set s ON s.session_id = o.id
        ORDER BY o.start_ts, o.id, s.seq
        """,
              [LiftSide.left.marker, LiftSide.right.marker, ...args],
            );
      final sessions = <Map<String, dynamic>>[];
      if (log != null) {
        final candidates = await tx.rawQuery(
          """
          SELECT r.id, r.status, r.start_ts, r.end_ts, l.id AS log_id,
            r.avg_hr, r.trace_samples, r.trace_json, r.whoop_muscular_pct, r.whoop_cardio_pct
          $owners
            AND r.interrupted IS NOT 1 AND l.interrupted IS NOT 1
            AND trim(r.type) <> '' AND r.type = (SELECT type FROM sessions WHERE id = ?)
            AND (r.id = ? OR (r.whoop_muscular_pct IS NOT NULL AND r.whoop_cardio_pct IS NOT NULL))
          ORDER BY r.start_ts DESC, r.id
          """,
          [...args, w.id, w.id],
        );
        if (candidates.isNotEmpty && candidates.first['id'] == w.id) {
          for (final row in candidates) {
            if (row['id'] != w.id &&
                WhoopSplit.read(
                      row['whoop_muscular_pct'],
                      row['whoop_cardio_pct'],
                    ) ==
                    null) {
              continue;
            }
            if (row['trace_json'] != null || row['trace_samples'] != null) {
              sessions.add(row);
              continue;
            }
            // Fresh sessions may not have a frozen trace yet. Only use
            // admitted primary-band seconds. Never use an unverified avg_hr.
            final hr = (await tx.rawQuery(
              """
              SELECT COUNT(*) AS trace_samples, AVG(hr) AS avg_hr
              FROM decoded_onehz WHERE device_id = ? AND ${derivableSourceSql()}
                AND ts_ms >= ? AND ts_ms < ? AND ts_ms = rec_ts * 1000
                AND hr BETWEEN 30 AND 240
            """,
              [
                LocalDb.kPrimaryDeviceId,
                (row['start_ts'] as int) * 1000,
                (row['end_ts'] as int) * 1000,
              ],
            )).single;
            sessions.add({...row, ...hr, 'raw': true});
          }
        }
      }
      return (
        log: log,
        rows: rows,
        motion: await _motion(tx, w),
        sessions: await LocalDb.withoutFlagOffScores(sessions, executor: tx),
      );
    });
    if (snapshot == null) return null;
    final calibration = snapshot.sessions.isEmpty
        ? null
        : await reviewSplit(snapshot.sessions, snapshot.rows);
    return (
      logId: snapshot.log,
      rows: snapshot.rows,
      motion: snapshot.motion,
      calibration: calibration,
    );
  }

  // Bounded SQL result. The primary band may supply a complete 3-axis
  // reading, the Gen5 dynamic scalar, or both in the same second. Keep
  // the latter in its native units, never convert the axes to that scalar.
  Future<List<MotionInterval>> _motion(Transaction tx, WorkoutWindow w) async {
    final duration = w.end - w.start;
    final bins = duration.clamp(1, 12);
    final rows = await tx.rawQuery(
      '''
      SELECT ((rec_ts - ?) * ? / ?) AS slot, COUNT(DISTINCT rec_ts) AS n,
             MAX(dynamic_g) AS peak
      FROM (
        SELECT rec_ts, ax, ay, az,
               CASE WHEN dyn_accel_g BETWEEN 0 AND 16 THEN dyn_accel_g END AS dynamic_g
        FROM decoded_onehz
        WHERE device_id = ? AND ${derivableSourceSql()}
          AND ts_ms >= ? AND ts_ms < ? AND rec_ts = ts_ms / 1000
      )
      WHERE dynamic_g IS NOT NULL OR (ax BETWEEN -16 AND 16
        AND ay BETWEEN -16 AND 16 AND az BETWEEN -16 AND 16)
      GROUP BY slot
    ''',
      [
        w.start,
        bins,
        duration,
        LocalDb.kPrimaryDeviceId,
        w.start * 1000,
        w.end * 1000,
      ],
    );
    final bySlot = {for (final row in rows) row['slot']: row};
    int boundary(int i) => (duration * i + bins - 1) ~/ bins;
    return [
      for (var i = 0; i < bins; i++)
        (
          seconds: boundary(i + 1) - boundary(i),
          covered: bySlot[i]?['n'] as int? ?? 0,
          maxDynamicG: (bySlot[i]?['peak'] as num?)?.toDouble(),
        ),
    ];
  }

  Future<List<StrengthPreview>> _logs(
    Transaction tx,
    String from,
    List<Object?> args,
  ) async {
    final rows = await tx.rawQuery(
      '''
      SELECT l.id, l.start_ts, l.end_ts, s.exercise_key,
        CASE WHEN s.note IN (?, ?) THEN s.note END AS side
      FROM (SELECT l.id, l.start_ts, l.end_ts $from) l
      JOIN strength_set s ON s.session_id = l.id
      WHERE $_work ORDER BY l.start_ts DESC, l.id, s.seq
    ''',
      [LiftSide.left.marker, LiftSide.right.marker, ...args],
    );
    final grouped = <WorkoutWindow, Map<String, int>>{};
    final counters = <WorkoutWindow, WorkSetCounter>{};
    for (final row in rows) {
      final window = _window(row);
      final key = row['exercise_key'] as String;
      final counter = counters[window] ??= WorkSetCounter();
      if (counter.add(key, storedSide(key, row['side']))) {
        (grouped[window] ??= {}).update(key, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return [
      for (final entry in grouped.entries)
        StrengthPreview._(entry.key, Map.unmodifiable(entry.value)),
    ];
  }

  Future<List<StrengthPreview>> choices(WorkoutAttachment activity) async {
    final db = await LocalDb.instance;
    return db.transaction((tx) => _choices(tx, activity));
  }

  Future<List<StrengthPreview>> _choices(
    Transaction tx,
    WorkoutAttachment activity,
  ) async {
    final window = activity.window;
    final current = await _read(tx, window.id);
    if (!activity.canChoose ||
        current == null ||
        !current.canChoose ||
        current.window != window) {
      throw StateError('Workout changed');
    }
    // A manually entered log may start after the recording ended. Include
    // the same local day and overlapping sessions spanning midnight.
    final day = dayLabelOf(
      DateTime.fromMillisecondsSinceEpoch(window.start * 1000),
    );
    return _logs(
      tx,
      '''
      FROM sessions l WHERE $_log AND l.id <> ?
        AND ((l.start_ts >= ? AND l.start_ts < ?)
          OR (l.start_ts < ? AND l.end_ts > ?))
        AND NOT EXISTS (SELECT 1 FROM sessions a WHERE a.strength_log_id = l.id)
    ''',
      [
        window.id,
        localDayStartSec(day),
        localDayEndSec(day),
        window.end,
        window.start,
      ],
    );
  }

  /// The preview is never a write permit. Recheck privacy, ownership and
  /// content inside the same transaction that claims the log.
  Future<bool> link(WorkoutAttachment activity, StrengthPreview log) async {
    final db = await LocalDb.instance;
    return db.transaction((tx) async {
      final choices = await _choices(tx, activity);
      if (!choices.any(log.matches)) {
        return false;
      }
      return await tx.update(
            'sessions',
            {'strength_log_id': log.window.id},
            where: 'id = ? AND strength_log_id IS NULL',
            whereArgs: [activity.window.id],
          ) ==
          1;
    });
  }

  Future<bool> unlink(WorkoutAttachment activity) async {
    if (!activity.canUnlink) return false;
    final db = await LocalDb.instance;
    return db.transaction((tx) async {
      final current = await _read(tx, activity.window.id);
      if (current == null ||
          current.window != activity.window ||
          current.recording != activity.recording ||
          current._logId != activity._logId) {
        return false;
      }
      return await tx.update(
            'sessions',
            {'strength_log_id': null},
            where: 'id = ? AND strength_log_id = ?',
            whereArgs: [
              activity.recording?.id ?? activity.window.id,
              activity._logId ?? activity.window.id,
            ],
          ) ==
          1;
    });
  }

  /// Per-session annotation only. Never change device.wearing or calibration.
  Future<bool> setWearing(WorkoutAttachment activity, int? code) async {
    if (code != null && !Wearing.known.contains(code)) return false;
    final db = await LocalDb.instance;
    final w = activity.window;
    return await db.update(
          'sessions',
          {'activity_wearing': code},
          where:
              "id = ? AND status = 'done' AND start_ts = ? AND end_ts = ? "
              'AND activity_wearing IS ?',
          whereArgs: [w.id, w.start, w.end, activity.wearing],
        ) ==
        1;
  }
}
