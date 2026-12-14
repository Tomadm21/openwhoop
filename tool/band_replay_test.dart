import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/band_stress.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Aggregate coverage, never sensor values, dates or identifiers. Read the
/// existing schema as-is, with neither migrations nor startup side effects.
Future<Map<String, int>> replayBand(File copy) async {
  if (!await copy.exists()) throw ArgumentError('Database copy is missing');
  final db = await databaseFactoryFfi.openDatabase(
    copy.absolute.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final rows = await db.rawQuery("""
      SELECT DISTINCT date(rec_ts,'unixepoch','localtime') AS day
      FROM decoded_onehz WHERE device_id='' AND ${derivableSourceSql()}
    """);
    var covered = 0, accepted = 0, days = 0;
    for (final row in rows) {
      final day = row['day'];
      if (day is! String) continue;
      final start = localDayStartSec(day)!, end = localDayEndSec(day)!;
      final counts = await db.rawQuery(
        """
        SELECT COUNT(DISTINCT ((rec_ts-?)/300)) AS n FROM decoded_onehz
        WHERE device_id='' AND ${derivableSourceSql()} AND ts_ms>=? AND ts_ms<?
      """,
        [start, start * 1000, end * 1000],
      );
      covered += counts.single['n'] as int;
      final result = await readBandWindows(db, start, end);
      final n = result.day.where((w) => w.value != null).length;
      accepted += n;
      if (n > 0) days++;
    }
    return {
      'days': rows.length,
      'days_with_estimate': days,
      'sampled_bins': covered,
      'estimated_bins': accepted,
    };
  } finally {
    await db.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  const path = String.fromEnvironment('EDGE_BAND_COPY');
  if (path.isNotEmpty) {
    test('offline aggregate coverage', () async {
      final result = await replayBand(File(path));
      // ignore: avoid_print
      print(jsonEncode(result));
      expect(
        result['estimated_bins'],
        lessThanOrEqualTo(result['sampled_bins']!),
      );
    }, timeout: const Timeout(Duration(minutes: 12)));
  }
  test('coverage excludes other devices, motion and untrusted sources', () async {
    final folder = await Directory.systemTemp.createTemp('band-replay-');
    addTearDown(() => folder.delete(recursive: true));
    final copy = File('${folder.path}/copy.db');
    await expectLater(replayBand(copy), throwsArgumentError);
    final db = await databaseFactoryFfi.openDatabase(copy.path);
    await db.execute(
      'CREATE TABLE sessions (start_ts INTEGER,end_ts INTEGER,status TEXT)',
    );
    await db.execute(
      'CREATE TABLE decoded_onehz(device_id TEXT, source TEXT, rec_ts INTEGER,ts_ms INTEGER,hr REAL,hr_valid INTEGER,on_wrist INTEGER,dyn_accel_g REAL,ax REAL,ay REAL,az REAL)',
    );
    await db.execute(
      'CREATE TABLE decoded_rr(device_id TEXT, source TEXT, ts_ms INTEGER,beat_index INTEGER,rr_ts_ms INTEGER,beat_ts_ms INTEGER,rr_ms INTEGER)',
    );
    final start = localDayStartSec('2025-03-30')!;
    final batch = db.batch();
    for (var i = 0; i < 1200; i++) {
      final t = start + i;
      final shared = {
        'ts_ms': t * 1000,
        'device_id': i < 600 || i >= 900 ? '' : 'other',
        'source': i < 900 ? null : 'untrusted',
      };
      batch.insert('decoded_onehz', {
        ...shared,
        'rec_ts': t,
        'hr': 60,
        'dyn_accel_g': i == 305 ? .4 : .02,
      });
      batch.insert('decoded_rr', {
        ...shared,
        'beat_index': 0,
        'rr_ts_ms': t * 1000,
        'rr_ms': 980 + 2 * (i % 21),
      });
    }
    await batch.commit(noResult: true);
    await db.close();
    final before = await copy.readAsBytes();
    expect(await replayBand(copy), {
      'days': 1,
      'days_with_estimate': 1,
      'sampled_bins': 2,
      'estimated_bins': 1,
    });
    expect(await copy.readAsBytes(), before);
  });
}
