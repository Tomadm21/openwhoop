import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'strength_replay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  const path = String.fromEnvironment('EDGE_STRENGTH_COPY');
  if (path.isNotEmpty) {
    test('aggregate first-set replay from explicit offline copy', () async {
      final result = await replayStrength(File(path));
      // ignore: avoid_print
      print(jsonEncode(result));
    });
  }

  test(
    'fixed scenarios compare only past completed sets and never disclose dates, ids or notes',
    () async {
      final folder = await Directory.systemTemp.createTemp('strength-replay-');
      addTearDown(() => folder.delete(recursive: true));
      final copy = File('${folder.path}/copy.db');
      await expectLater(replayStrength(copy), throwsArgumentError);
      expect(copy.existsSync(), isFalse);
      final db = await databaseFactoryFfi.openDatabase(copy.path);
      await db.execute(
        'CREATE TABLE sessions (id TEXT,start_ts INTEGER,end_ts INTEGER,status TEXT,private INTEGER)',
      );
      await db.execute(
        'CREATE TABLE strength_set (session_id TEXT,seq INTEGER, exercise_key TEXT,load_kg REAL,reps INTEGER,rpe INTEGER, hold_sec INTEGER,note TEXT)',
      );
      Future<void> add(
        String id,
        int start,
        double? kg,
        int reps, {
        int? rpe = 8,
        int private = 0,
        String status = 'done',
        int sets = 1,
      }) async {
        await db.insert('sessions', {
          'id': id,
          'start_ts': start,
          'end_ts': start + 3600,
          'status': status,
          'private': private,
        });
        for (var i = 0; i < sets; i++) {
          await db.insert('strength_set', {
            'session_id': id,
            'seq': i,
            'exercise_key': 'bench_press',
            'load_kg': kg,
            'reps': reps,
            'rpe': rpe,
            'note': 'private text',
          });
        }
      }

      await add('previous', 10000, 50, 12, sets: 2);
      await add('private', 20000, 100, 8, private: 1);
      await add('open', 30000, 200, 8, status: 'live');
      await add('raised', 40000, 52.5, 8, rpe: null);
      await add('repeat', 50000, 52.5, 8, rpe: 10);
      await add('overlaps', 51000, 40, 9);
      await add('long gap', 5000000, 40, 9);
      await db.close();
      final before = await copy.readAsBytes();
      final result = await replayStrength(copy);
      expect(await copy.readAsBytes(), before);
      final scenarios = result['scenarios'] as Map;
      final two = scenarios['sets_2'] as Map;
      expect(two['visits'], 5);
      expect(two['compared'], 2);
      expect(two['proposal_exact'], 2);
      expect(two['proposal_only'], 1);
      expect(two['repeat_exact'], 1);
      expect(two['previous_missing_effort'], 1);
      expect(two['observed_effort_known'], 1);
      expect(two['observed_rpe_10'], 1);
      expect(two['rules'], {'addLoad': 1, 'repeat': 1});
      expect(scenarios['sets_3']['proposal_only'], 0);
      for (final secret in [
        'bench_press',
        'private text',
        'raised',
        '5000000',
      ]) {
        expect(jsonEncode(result), isNot(contains(secret)));
      }
    },
  );
}
