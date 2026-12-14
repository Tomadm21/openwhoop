import 'package:sqflite/sqflite.dart';

import 'day_label.dart';

/// Status markers for a visible local month (including the boundary week).
/// v_sessions excludes private workouts and the second half of a linked pair.
typedef CalendarEntry = ({String type, bool done});

Future<Map<String, List<CalendarEntry>>> calendarEntries(
  DatabaseExecutor db,
  DateTime month, {
  required bool meals,
  required DateTime now,
}) async {
  final start = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  final from = DateTime(start.year, start.month, 2 - start.weekday);
  final until = DateTime(last.year, last.month, last.day + 8 - last.weekday);
  if (meals) {
    final rows = await db.query(
      'food_entry',
      distinct: true,
      columns: ['date'],
      where: 'date >= ? AND date < ? AND date <= ?',
      whereArgs: [dayLabelOf(from), dayLabelOf(until), dayLabelOf(now)],
    );
    return {
      for (final row in rows)
        row['date'] as String: const [(type: 'meal', done: true)],
    };
  }
  final a = from.millisecondsSinceEpoch ~/ 1000;
  final b = until.millisecondsSinceEpoch ~/ 1000;
  final through = now.millisecondsSinceEpoch ~/ 1000;
  final rows = await db.rawQuery(
    '''
    SELECT start_ts, type, status FROM v_sessions
    WHERE start_ts >= ? AND start_ts < ? AND start_ts <= ?
      AND (status = 'live' OR (status = 'done' AND end_ts > start_ts AND end_ts <= ?))
    UNION ALL
    SELECT start_ts, kind, 'done' FROM imported_workout
    WHERE start_ts >= ? AND start_ts < ? AND end_ts > start_ts AND end_ts <= ?
      AND trim(source) <> ''
    ORDER BY start_ts
  ''',
    [a, b, through, through, a, b, through],
  );
  final result = <String, List<CalendarEntry>>{};
  for (final row in rows) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      (row['start_ts'] as int) * 1000,
    );
    (result[dayLabelOf(local)] ??= []).add((
      type: row['type'] as String,
      done: row['status'] == 'done',
    ));
  }
  return result;
}
