import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/workout_links.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/strength_measure.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/activity/workout_strength_review.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

const _store = WorkoutLinks();
final _day = DateTime(2026, 3, 29, 12);
final _start = _day.millisecondsSinceEpoch ~/ 1000;

Map<String, Object?> _bench(double? kg) => {
  'exercise_key': 'bench_press',
  'set_index': 1,
  'reps': 8,
  'load_kg': kg,
  'note': 'not for display',
};

Future<void> _add(
  String id,
  DateTime at, {
  bool private = false,
  bool live = false,
  List<Map<String, Object?>> sets = const [],
}) async {
  final start = at.millisecondsSinceEpoch ~/ 1000;
  await (await LocalDb.instance).insert('sessions', {
    'id': id,
    'start_ts': start,
    'end_ts': live ? null : start + 1801,
    'type': 'weight_training',
    'status': live ? 'live' : 'done',
    'private': private ? 1 : 0,
    'created_at': start * 1000,
  });
  await LocalDb.saveStrengthSets(id, sets);
}

Future<WorkoutAttachment> _read([String id = 'lift']) async =>
    (await _store.read(id))!;

Future<void> _tap(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  for (var n = 0; n < 12 && f.evaluate().isEmpty; n++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, -320));
    await settleLiveGuide(t, frames: 3);
  }
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await settleLiveGuide(t, frames: 4);
  await t.tap(f.hitTestable());
  await settleLiveGuide(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('workout_strength_review_test.db');
  });
  tearDownAll(LocalDb.close);
  setUp(() async {
    final db = await LocalDb.instance;
    await db.delete('strength_set');
    await db.delete('sessions');
    await db.delete('decoded_onehz');
    await _add(
      'lift',
      _day,
      sets: [
        _bench(60),
        {'exercise_key': 'plank', 'set_index': 1, 'hold_sec': 45},
      ],
    );
  });

  test(
    'retiming drops a split and rejects edits for the stale window',
    () async {
      final before = await _read();
      expect(await _store.setSplit(before, WhoopSplit.read(25, 75)!), isTrue);
      final previous = await _read();
      expect(
        await LocalDb.setSessionWindow('lift', _start + 1, _start + 1801),
        1,
      );
      expect((await _read()).hasSplitEntry, isFalse);
      expect(
        await _store.setSplit(previous, WhoopSplit.read(50, 50)!),
        isFalse,
      );
    },
  );

  test(
    'WHOOP requires two explicit valid values and rejects stale writes',
    () async {
      for (final (m, c) in [
        (null, 100),
        (100, null),
        (50, 49),
        (-1, 101),
        (66.5, 33.5),
        ('70', 30),
      ]) {
        expect(WhoopSplit.read(m, c), isNull);
      }
      final original = await _read();
      expect(original.hasSplitEntry, isFalse);
      expect(await _store.setSplit(original, WhoopSplit.read(0, 100)!), isTrue);
      expect(
        await _store.setSplit(original, WhoopSplit.read(45, 55)!),
        isFalse,
      );
      final first = await _read();
      expect(first.split!.muscular, 0);
      expect(await _store.setSplit(first, WhoopSplit.read(37, 63)!), isTrue);
      expect((await _read()).split!.cardio, 63);
      expect(await _store.setSplit(await _read(), null), isTrue);
      expect((await _read()).hasSplitEntry, isFalse);
      final db = await LocalDb.instance;
      await db.update('sessions', {'whoop_muscular_pct': 20});
      final corrupt = await _read();
      expect(corrupt.split, isNull);
      expect(corrupt.hasSplitEntry, isTrue);
      expect(await _store.setSplit(corrupt, null), isTrue);
      expect(
        await _store.setSplit(await _read(), WhoopSplit.read(25, 75)!),
        isTrue,
      );
      final snapshot = await _read();
      await db.update('sessions', {'private': 1});
      expect((await _read()).split, isNull);
      expect((await _read()).hasSplitEntry, isFalse);
      expect(
        await _store.setSplit(snapshot, WhoopSplit.read(100, 0)!),
        isFalse,
      );
      expect(await _store.strength(snapshot), isNull);
    },
  );

  test(
    'own and linked logs use complete prior exercises once, with local calendar bounds',
    () async {
      await _add('edge', DateTime(2026, 2, 27), sets: [_bench(40)]);
      await _add('outside', DateTime(2026, 2, 26, 23), sets: [_bench(80)]);
      await _add('second', DateTime(2026, 3, 1), sets: [_bench(50)]);
      await _add(
        'hidden',
        DateTime(2026, 3, 2),
        private: true,
        sets: [_bench(100)],
      );
      await _add(
        'running',
        DateTime(2026, 3, 3),
        live: true,
        sets: [_bench(100)],
      );
      await _add(
        'partial',
        DateTime(2026, 3, 4),
        sets: [_bench(30), _bench(null)],
      );
      await _add(
        'invalid',
        DateTime(2026, 3, 5),
        sets: [_bench(30), _bench(501)],
      );
      await _add('sameDay', DateTime(2026, 3, 29, 8), sets: [_bench(90)]);
      await _add('future', DateTime(2026, 3, 30), sets: [_bench(80)]);
      final first = await _read();
      Future<void> check(WorkoutAttachment a) async {
        final data = (await _store.strength(a))!;
        expect(data.logId, 'lift');
        expect(data.rows.toString(), isNot(contains('not for display')));
        final review = LiftReview.from(data);
        expect(review['bench_press']!.volumeKg, 480);
        expect(review['bench_press']!.previousKg, [320, 400]);
        expect(review['bench_press']!.meanKg, 360);
        expect(review['plank']!.volumeKg, isNull);
        expect(review['plank']!.log.holdSeconds, 45);
      }

      await check(first);
      await _add('recording', DateTime(2026, 3, 29, 11));
      final a = await _read('recording');
      final log = (await _store.choices(
        a,
      )).singleWhere((s) => s.window.id == 'lift');
      expect(await _store.link(a, log), isTrue);
      expect(await _store.strength(first), isNull);
      expect(await _store.setSplit(first, WhoopSplit.read(35, 65)!), isFalse);
      final linked = await _read('recording');
      await check(linked);
      expect(await _store.unlink(linked), isTrue);
      expect(await _store.strength(linked), isNull);
      expect((await _store.strength(await _read('recording')))!.rows, isEmpty);
    },
  );

  test(
    'paired sides, incomplete sets, bodyweight and measured zero stay distinct',
    () async {
      await LocalDb.replaceStrengthSets('lift', [
        for (final side in LiftSide.values)
          {..._bench(10), 'exercise_key': 'custom_row', 'note': side.marker},
        _bench(60),
        _bench(null),
        {..._bench(null), 'exercise_key': 'push_up'},
        {..._bench(0), 'exercise_key': 'squat'},
      ]);
      final data = (await _store.strength(await _read()))!;
      final reviews = LiftReview.from(data);
      expect(reviews['custom_row']!.log.setCount, 1);
      expect(reviews['custom_row']!.volumeKg, 160);
      expect(reviews['bench_press']!.volumeKg, isNull);
      expect(reviews['push_up']!.volumeKg, isNull);
      expect(reviews['squat']!.volumeKg, 0);
      expect(reviews['squat']!.meanKg, isNull);
      expect(
        data.motion.every((b) => b.covered == 0 && b.maxDynamicG == null),
        isTrue,
      );
    },
  );

  test(
    'movement uses recording seconds only, never blends other devices, fills gaps or counts a second twice',
    () async {
      final db = await LocalDb.instance;
      Future<void> sample(int offset, Map<String, Object?> data) async {
        final t = _start + offset;
        await db.insert('decoded_onehz', {
          'device_id': '',
          'ts_ms': t * 1000,
          'rec_ts': t,
          'counter': 1,
          ...data,
        });
      }

      const xyz = {'ax': 0, 'ay': 0, 'az': 1};
      await sample(-1, xyz);
      await sample(0, {...xyz, 'dyn_accel_g': 0});
      await sample(1, {'ax': 0, 'ay': 0});
      await sample(2, {...xyz, 'device_id': 'other'});
      await sample(3, {...xyz, 'source': 'unsupported'});
      await sample(4, {'dyn_accel_g': 17});
      await sample(155, xyz);
      await sample(1800, {'dyn_accel_g': 0.125});
      await sample(1801, xyz);
      final bins = (await _store.strength(await _read()))!.motion;
      expect(bins.fold<int>(0, (n, b) => n + b.seconds), 1801);
      expect(bins.fold<int>(0, (n, b) => n + b.covered), 3);
      expect(bins.first.maxDynamicG, 0);
      expect(bins[1].maxDynamicG, isNull);
      expect(bins.last.maxDynamicG, .125);
      expect(bins.last.covered, 1);
      await _add('watch', DateTime(2026, 3, 29, 10));
      final a = await _read('watch');
      await _store.link(a, (await _store.choices(a)).single);
      final linked = (await _store.strength(await _read('watch')))!;
      expect(linked.logId, 'lift');
      expect(linked.motion.every((b) => b.covered == 0), isTrue);
    },
  );

  for (final lang in ['de', 'en']) {
    testWidgets(
      '$lang saved summary shows logged volume and allows explicit correction and removal',
      (t) async {
        final de = lang == 'de';
        final result = ActivityResult(
          activityByName('weight_training')!,
          start: _day,
          duration: const Duration(seconds: 1801),
          sessionId: 'lift',
        );
        final app = await pumpLiveGuideApp(
          t,
          home: ActivitySummary(result),
          size: const Size(375, 812),
          locale: Locale(lang),
          textScale: de ? 2 : 1,
        );
        try {
          await _tap(t, 'workout-strength');
          expect(
            find.textContaining(de ? 'Volumen 480 kg' : 'Volume 480 kg'),
            findsOneWidget,
          );
          expect(
            find.textContaining(de ? 'Brust · 1' : 'Chest · 1'),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              de ? 'Keine Beschleunigungsdaten' : 'No acceleration data',
            ),
            findsOneWidget,
          );
          await _tap(t, 'split-edit');
          await t.enterText(find.byKey(const ValueKey('split-muscular')), '65');
          await _tap(t, 'split-save');
          expect(
            find.textContaining(de ? '100 % ergeben' : 'add up to 100%'),
            findsOneWidget,
          );
          expect((await _read()).split, isNull);
          await t.enterText(find.byKey(const ValueKey('split-cardio')), '35');
          await _tap(t, 'split-save');
          expect((await _read()).split!.muscular, 65);
          await _tap(t, 'split-edit');
          await t.enterText(find.byKey(const ValueKey('split-muscular')), '55');
          await t.enterText(find.byKey(const ValueKey('split-cardio')), '45');
          await _tap(t, 'split-save');
          expect((await _read()).split!.cardio, 45);
          await _tap(t, 'split-edit');
          await _tap(t, 'split-remove');
          expect((await _read()).hasSplitEntry, isFalse);
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
