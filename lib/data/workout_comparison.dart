import 'day_label.dart';
import 'db.dart';

typedef WorkoutStat = ({double? current, double? mean, int samples});

/// Compare only completed public sessions in the same sport. The milestone
/// includes every source. Means require the same recording source and cover
/// the 30 complete local days before the selected activity.
class WorkoutComparison {
  const WorkoutComparison._(this.count, this.source, this.stats);
  final int count;
  final String? source;
  final Map<String, WorkoutStat> stats;
  int get milestone => ((count + 9) ~/ 10) * 10;

  static Future<WorkoutComparison?> read(String id) async {
    final db = await LocalDb.instance;
    return db.transaction((tx) async {
      const fields =
          's.id, s.start_ts, s.end_ts, s.status, s.type, s.source, '
          's.calories, s.avg_hr, s.max_hr, s.duration_min, s.strain, s.whoop_zone0_min';
      // Membership of v_sessions handles private and linked rows. Apply
      // current sensor permissions to both selections using the live mask.
      const eligible =
          'FROM sessions s JOIN v_sessions v ON v.id = s.id '
          "WHERE s.status = 'done' AND s.end_ts > s.start_ts";
      final current = (await tx.rawQuery(
        'SELECT $fields $eligible AND s.id = ?',
        [id],
      )).singleOrNull;
      if (current == null) return null;
      final type = current['type'];
      if (type is! String || type.trim().isEmpty) return null;
      final source = current['source'] as String?;
      final start = current['start_ts'] as int;
      final day = dayLabelOf(DateTime.fromMillisecondsSinceEpoch(start * 1000));
      final first = localDayStartSec(dayLabelBefore(day, 30)!)!;
      final midnight = localDayStartSec(day)!;
      final count =
          (await tx.rawQuery(
                'SELECT COUNT(*) AS n $eligible AND s.type = ? '
                'AND (s.id = ? OR s.end_ts <= ?)',
                [type, id, start],
              )).single['n']
              as int;
      final prior = source == null || source.trim().isEmpty
          ? const <Map<String, dynamic>>[]
          : await tx.rawQuery(
              'SELECT $fields $eligible AND s.type = ? AND s.source = ? '
              'AND s.start_ts >= ? AND s.start_ts < ? AND s.end_ts <= ?',
              [type, source, first, midnight, start],
            );
      final rows = await LocalDb.withoutFlagOffScores([
        current,
        ...prior,
      ], executor: tx);
      WorkoutStat stat(String key) {
        double? valid(Map<String, dynamic> row) {
          final v = row[key];
          if (v is! num || !v.isFinite || v < 0) return null;
          if ((key == 'avg_hr' || key == 'max_hr') && (v < 1 || v > 250)) {
            return null;
          }
          if (key == 'strain' && v > 21) return null;
          return v.toDouble();
        }

        final values = rows.skip(1).map(valid).whereType<double>().toList();
        return (
          current: valid(rows.first),
          mean: values.isEmpty
              ? null
              : values.reduce((a, b) => a + b) / values.length,
          samples: values.length,
        );
      }

      return WorkoutComparison._(count, source, {
        for (final k in [
          if (source == 'whoop') 'whoop_zone0_min',
          'duration_min',
          'calories',
          'avg_hr',
          'max_hr',
          'strain',
        ])
          k: stat(k),
      });
    });
  }
}
