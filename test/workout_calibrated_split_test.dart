import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/workout_links.dart';
import 'package:openstrap_edge/ui2/activity/workout_strength_review.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

const store = WorkoutLinks();
int _start(int day) =>
    DateTime(2026, 3, day, 12).millisecondsSinceEpoch ~/ 1000;

Future<void> _add(
  String id,
  int day, {
  int? muscular,
  String? log,
  bool private = false,
  bool hasTrace = true,
  int bpm = 120,
  String type = 'weight_training',
  int hourOffset = 0,
}) async {
  final start = _start(day) + hourOffset * 3600;
  final db = await LocalDb.instance;
  await db.insert('sessions', {
    'id': id,
    'start_ts': start,
    'end_ts': start + 600,
    'status': 'done',
    'private': private ? 1 : 0,
    'type': type,
    'created_at': start * 1000,
    'strength_log_id': log,
    'avg_hr': bpm,
    if (muscular != null) ...{
      'whoop_muscular_pct': muscular,
      'whoop_cardio_pct': 100 - muscular,
    },
    if (hasTrace) ...{
      'trace_samples': 540,
      'trace_json': jsonEncode({
        'trace_samples': 540,
        'trace_seconds': 540,
        'hr': {'t0': start, 'dt': 60, 'v': List.filled(9, bpm)},
      }),
    },
  });
  if (log == null) {
    await LocalDb.saveStrengthSets(id, [
      {
        'exercise_key': 'bench_press',
        'reps': 10,
        'load_kg': 50,
        'set_index': 1,
      },
    ]);
  }
}

Future<WorkoutStrengthData> _read() async =>
    (await store.strength((await store.read('now'))!))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('workout_calibrated_split_test.db');
  });
  tearDownAll(LocalDb.close);
  setUp(() async {
    final db = await LocalDb.instance;
    await db.delete('strength_set');
    await db.delete('sessions');
    await db.delete('decoded_onehz');
    await _add('now', 29, muscular: 88);
    await _add('log', 26, hourOffset: 1, muscular: 5, bpm: 170);
    await _add('recording', 26, muscular: 60, log: 'log');
    await _add('one', 27, muscular: 64);
    await _add('two', 28, muscular: 68);
  });
  test(
    'only earlier same-sport eligible pairs, anchor HR and label to recording, never copy estimate',
    () async {
      await _add('outside', -2, muscular: 3);
      await _add('sameDay', 29, hourOffset: -1, muscular: 3);
      await _add('future', 30, muscular: 3);
      await _add('hidden', 25, muscular: 3, private: true);
      await _add('other', 24, type: 'running', muscular: 3);
      await _add('thin', 23, muscular: 3, hasTrace: false);
      final data = await _read();
      final result = data.calibration!;
      expect(result.pairs, 4);
      expect(result.estimate.matches, 3);
      expect(result.estimate.muscular, 64);
      expect(result.estimate.error, 4);
      expect(LiftReview.from(data)['bench_press']!.load!.count, 5);
      final current = (await store.read('now'))!;
      expect(current.split!.muscular, 88);
      expect(await store.setSplit(current, null), isTrue);
      expect(await store.strength(current), isNull);
      expect((await _read()).calibration!.estimate.cardio, 36);
      expect((await store.read('now'))!.split, isNull);
      final db = await LocalDb.instance;
      await db.update('sessions', {
        'whoop_cardio_pct': null,
      }, where: "id='one'");
      expect((await _read()).calibration!.estimate.muscular, isNull);
    },
  );
  test(
    'no estimate from corrupt trace or avg_hr alone, raw primary coverage only',
    () async {
      final db = await LocalDb.instance;
      await db.update('sessions', {'trace_json': '{'}, where: "id='now'");
      expect((await _read()).calibration!.estimate.gap, SplitGap.pulse);
      await db.update('sessions', {
        'trace_json': null,
        'trace_samples': null,
      }, where: "id='now'");
      expect((await _read()).calibration!.estimate.gap, SplitGap.pulse);
      final batch = db.batch();
      for (var i = 0; i < 481; i++) {
        final t = _start(29) + i;
        batch.insert('decoded_onehz', {
          'device_id': i == 479 ? 'different' : '',
          'ts_ms': t * 1000,
          'rec_ts': t,
          'counter': i,
          'hr': 120,
          if (i == 480) 'source': 'unsupported',
        });
      }
      await batch.commit(noResult: true);
      final thin = (await _read()).calibration!;
      expect(thin.covered, 479);
      expect(thin.estimate.gap, SplitGap.pulse);
      await db.insert('decoded_onehz', {
        'device_id': '',
        'ts_ms': (_start(29) + 479) * 1000,
        'rec_ts': _start(29) + 479,
        'counter': 479,
        'hr': 120,
      });
      expect((await _read()).calibration!.estimate.muscular, 64);
      await LocalDb.replaceStrengthSets('now', [
        {
          'exercise_key': 'bench_press',
          'reps': 10,
          'load_kg': 50,
          'set_index': 1,
        },
        {'exercise_key': 'deadlift', 'reps': 4, 'set_index': 1},
      ]);
      expect((await _read()).calibration!.estimate.gap, SplitGap.volume);
    },
  );
  for (final lang in ['de', 'en']) {
    testWidgets('$lang estimate, holdout error and muscle map at large text', (
      t,
    ) async {
      final data = (await t.runAsync(_read))!;
      final app = await pumpLiveGuideApp(
        t,
        size: const Size(320, 800),
        textScale: 2,
        locale: Locale(lang),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WorkoutStrengthReview(
              data,
              entered: WhoopSplit.read(88, 12),
            ),
          ),
        ),
      );
      try {
        expect(
          find.text(lang == 'de' ? 'Muskulär 64 %' : 'Muscular 64 %'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            lang == 'de' ? '24 Prozentpunkte' : '24 percentage points',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(lang == 'de' ? 'Rückblick' : 'Retrospective'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('relative-work-bench_press')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('workout-muscle-map')),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    });
  }
}
