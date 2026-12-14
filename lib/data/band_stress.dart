import 'dart:isolate';
import 'dart:math' as math;

import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_analytics/onehz.dart' show StressIndex;
import 'package:sqflite/sqflite.dart';

import 'day_label.dart';
import 'db.dart';
import 'local_repository.dart';

typedef BandWindow = ({int start, StressIndex? value});

class BandDay {
  final List<BandWindow> day, night;
  final EdgeSleep sleep;
  const BandDay(this.day, this.night, this.sleep);
}

/// Compact batches, not a platform-channel map per beat. Include motion flags
/// even for seconds without a beat. The isolate unpacks and evaluates windows.
Future<BandDay> readBandDay(
  LocalRepository repo,
  String date, {
  int? nowSec,
}) async {
  final start = localDayStartSec(date)!;
  final now = nowSec ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final end = math.min(localDayEndSec(date)!, now);
  final stamp = await LocalDb.dayResult(date, includeSource: true);
  final sleep = stamp?['series_source'] == 'band'
      ? await repo.getDaySleepV2(date)
      : const <String, dynamic>{};
  final onset = sleep['onset_ts'], wake = sleep['wake_ts'];
  final valid =
      sleep['has_sleep'] == true &&
      sleep['sleep_source'] != 'whoop_export' &&
      onset is int &&
      wake is int &&
      onset < wake &&
      wake - onset <= 86400 &&
      wake >= start &&
      wake <= end &&
      wake < localDayEndSec(date)!;
  final int? lo = valid ? onset : null, hi = valid ? wake : null;
  double? sri;
  if (valid) {
    final chart = await repo.getChart(
      'sleep_pair_sri',
      from: start,
      to: end - 1,
    );
    final points = chart['points'];
    if (points is List) {
      for (final point in points.whereType<Map>()) {
        final t = point['t'], v = point['v'];
        // A daily chart labels even a completed morning pair at local noon.
        if (t is int && t >= start && t < localDayEndSec(date)! && v is num) {
          sri = v.toDouble();
        }
      }
    }
  }
  return readBandWindows(
    await LocalDb.instance,
    start,
    end,
    onset: lo,
    wake: hi,
    asleep: valid ? (sleep['duration_min'] as num?)?.toDouble() : null,
    need: valid ? (sleep['need_min'] as num?)?.toDouble() : null,
    efficiency: valid ? (sleep['efficiency'] as num?)?.toDouble() : null,
    sri: sri,
  );
}

/// Shared with the read-only replay. Only transfer raw evidence here. The
/// unverified cadence byte is neither a motion veto nor proof of stillness.
Future<BandDay> readBandWindows(
  Database db,
  int start,
  int end, {
  int? onset,
  int? wake,
  double? asleep,
  double? need,
  double? efficiency,
  double? sri,
}) async {
  final from = math.min(start, onset ?? start);
  final sessions = await db.rawQuery(
    """
    SELECT start_ts,COALESCE(end_ts,?) AS stop FROM sessions
    WHERE start_ts < ? AND COALESCE(end_ts,?) > ?
    AND status IN ('done','live')
  """,
    [end, end, end, from],
  );
  // The primary key is (device_id, ts_ms). Filtering on rec_ts alone
  // would rescan the entire device history for every three-hour batch.
  final chunks = <String>[];
  for (int a = from; a < end; a += 10800) {
    final rows = await db.rawQuery(
      '''
      SELECT group_concat(line,';') AS batch FROM (
        SELECT h.rec_ts || ',' || COALESCE(r.beat_ts_ms, r.rr_ts_ms,'') || ',' ||
          COALESCE(r.rr_ms,'') || ',' ||
          CASE WHEN h.on_wrist=0 OR h.hr_valid=0 THEN 1 ELSE 0 END || ',' ||
          COALESCE(h.hr,'') || ',' || COALESCE(h.dyn_accel_g,'') ||
          CASE WHEN h.dyn_accel_g IS NULL AND h.ax IS NOT NULL AND h.ay IS NOT NULL AND h.az IS NOT NULL
            THEN ',' || h.ax || ',' || h.ay || ',' || h.az ELSE '' END AS line
        FROM decoded_onehz h LEFT JOIN decoded_rr r
        ON r.device_id=h.device_id AND r.ts_ms=h.ts_ms AND ${derivableSourceSql('r.source')}
        WHERE h.device_id='' AND h.ts_ms>=? AND h.ts_ms<? AND ${derivableSourceSql('h.source')}
        ORDER BY h.ts_ms, r.beat_index
      )
    ''',
      [a * 1000, math.min(a + 10800, end) * 1000],
    );
    if (rows.single['batch'] case final String chunk) chunks.add(chunk);
  }
  return _calculate(
    chunks,
    sessions,
    start,
    end,
    onset,
    wake,
    asleep,
    need,
    efficiency,
    sri,
  );
}

Future<BandDay> _calculate(
  List<String> batches,
  List<Map<String, Object?>> sessions,
  int start,
  int end,
  int? onset,
  int? wake,
  double? asleep,
  double? need,
  double? efficiency,
  double? sri,
) => Isolate.run(() {
  final bins = <int, RestingBin>{};
  int? lastSecond;
  for (final batch in batches) {
    for (final line in batch.split(';')) {
      final cells = line.split(',');
      final second = int.parse(cells[0]);
      // Anchor to the selected local midnight even on a DST transition.
      final key = second - (second - start) % 300;
      final bin = bins.putIfAbsent(key, () => RestingBin(key));
      if (lastSecond != second) {
        lastSecond = second;
        bin.observe(
          second,
          invalid: cells[3] == '1',
          heartRate: double.tryParse(cells[4]),
          dynamicG: double.tryParse(cells[5]),
          gravity: cells.length == 9
              ? (
                  double.parse(cells[6]),
                  double.parse(cells[7]),
                  double.parse(cells[8]),
                )
              : null,
        );
      }
      final beat = double.tryParse(cells[1]),
          interval = double.tryParse(cells[2]);
      if (beat != null && interval != null) bin.beat(second, beat, interval);
    }
  }
  final daytime = <BandWindow>[], night = <BandWindow>[];
  var high = 0, observed = 0;
  for (
    var t = onset == null
        ? start
        : math.min(start, onset - (onset - start) % 300);
    t + 300 <= end;
    t += 300
  ) {
    final b = bins[t];
    final active = sessions.any(
      (r) => (r['start_ts'] as int) < t + 300 && (r['stop'] as int) > t,
    );
    final value = active ? null : b?.estimate;
    final point = (start: t, value: value);
    if (t >= start) daytime.add(point);
    if (onset != null && t >= onset && t + 300 <= wake!) {
      night.add(point);
      if (value != null) {
        observed += 300;
        if (value.level == 'high') high += 300;
      }
    }
  }
  return BandDay(
    daytime,
    night,
    EdgeSleep(
      seconds: onset == null ? 0 : wake! - onset,
      observed: observed,
      high: high,
      asleepMin: asleep,
      needMin: need,
      efficiency: efficiency,
      pairSri: sri,
    ),
  );
});
