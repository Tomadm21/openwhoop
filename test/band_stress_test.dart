import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_edge/data/band_stress.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/ui2/screens/band_stress_page.dart';
import 'package:openstrap_edge/ui2/screens/dashboard_habits.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'support/live_guide_harness.dart';
import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/band_example.dart';

const day = '2026-03-29';
final start = localDayStartSec(day)!;

class _Repo extends GuideFakeRepo {
  @override
  Future<Map<String, dynamic>> getChart(
    String metric, {
    int? from,
    int? to,
    Set<String> signals = const {},
  }) async => {
    'points': [
      {'t': start - 1, 'v': 99},
      {'t': start + 43200, 'v': 60},
    ],
  };
  @override
  Future<Map<String, dynamic>> getDaySleepV2(String date) async => {
    'has_sleep': true,
    'onset_ts': start - 1800,
    'wake_ts': start + 1800,
    'duration_min': 54,
    'need_min': 420,
    'efficiency': .9,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('edge_band_stress_test.db');
  });
  tearDownAll(LocalDb.close);
  test('gravity-only bands reject jumps, missing and corrupt gravity', () {
    expect(stillGravity((0, 0, 1), (0, 0, 1)), isTrue);
    expect(stillGravity((0, 0, 1), (0, 1, 0)), isFalse);
    expect(stillGravity((0, 0, 0), null), isFalse);
    expect(stillGravity((0, 0, double.nan), null), isFalse);
  });
  test('invalid, flat, short and interrupted windows abstain', () {
    final ts = List.generate(300, (i) => 1000.0 * i);
    final rr = List.generate(300, (i) => 980.0 + 2 * (i % 21));
    expect(restingWindow(ts, rr, 0)?.si, greaterThan(0));
    expect(restingWindow(ts, List.filled(300, 1000), 0), isNull);
    expect(restingWindow(ts.sublist(30), rr.sublist(30), 0), isNull);
    expect(
      restingWindow(
        [...ts]..removeRange(20, 33),
        [...rr]..removeRange(20, 33),
        0,
      ),
      isNull,
    );
    expect(restingWindow(ts, [...rr]..[0] = double.nan, 0), isNull);
  });
  test(
    'sleep requires four inputs, actual coverage, valid pair and full hour',
    () {
      EdgeSleep estimate({double? pair = 60, int observed = 4800}) => EdgeSleep(
        seconds: 6000,
        observed: observed,
        high: 960,
        asleepMin: 80,
        needMin: 100,
        efficiency: .8,
        pairSri: pair,
      );
      expect(estimate().performance, closeTo(80, 1e-8));
      expect(estimate(pair: null).performance, isNull);
      expect(estimate(pair: 101).agreement, isNull);
      expect(estimate(observed: 4799).calm, isNull);
      expect(EdgeSleep(seconds: 3300, observed: 3300, high: 0).calm, isNull);
    },
  );
  test(
    'primary band only, complete local windows, overnight, motion, private workout and export isolation',
    () async {
      final db = await LocalDb.instance;
      await db.insert('day_result', {
        'day_id': day,
        'algo_version': 1,
        'payload_json': '{}',
        'computed_at': 1,
      });
      await db.insert('metric_series_version', {
        'date': day,
        'algo_version': 1,
        'source': 'band',
      });
      final batch = db.batch();
      for (var i = -1800; i < 3000; i++) {
        final t = start + i;
        final shared = {
          'ts_ms': t * 1000,
          'rec_ts': t,
          if (i >= 2400 && i < 2700) 'source': 'untrusted',
        };
        batch.insert('decoded_onehz', {
          ...shared,
          'hr': 60,
          'counter': t,
          // A positive raw byte is common even at rest. A zero byte on its
          // own (the final window) must never be treated as stillness.
          'step_cadence': i < 2700 ? 42 : 0,
          if (i < 0) ...{
            'ax': 0.0,
            'ay': 0.0,
            'az': 1.0,
          } else if (i < 2700)
            'dyn_accel_g': i == 1810 ? .2 : .01,
        });
        batch.insert('decoded_rr', {
          ...shared,
          'beat_index': 0,
          'rr_ms': 980 + 2 * (i % 21),
          'rr_ts_ms': t * 1000,
        });
      }
      await batch.commit(noResult: true);
      await db.insert('sessions', {
        'id': 'private',
        'status': 'done',
        'private': 1,
        'type': 'running',
        'start_ts': start + 2110,
        'end_ts': start + 2200,
        'created_at': 1,
      });
      final a = await readBandDay(_Repo(), day, nowSec: start + 3000);
      expect(a.day.length, 10);
      expect(a.day.take(6).every((s) => s.value != null), isTrue);
      expect(a.day.skip(6).every((s) => s.value == null), isTrue);
      expect(a.night.length, 12);
      expect(a.sleep.observed, 3600);
      expect(a.sleep.agreement, 80);
      expect(a.sleep.performance, isNotNull);
      await db.update(
        'metric_series_version',
        {'source': 'whoop_export'},
        where: 'date=?',
        whereArgs: [day],
      );
      final b = await readBandDay(_Repo(), day, nowSec: localDayEndSec(day)!);
      expect(b.night, isEmpty);
      expect(b.day.length, localDayLengthSec(day)! ~/ 300);
    },
  );
  test(
    'habit calendar counts local days once and omits private or invalid logs',
    () async {
      final db = await LocalDb.instance;
      for (final i in [0, 1, 2]) {
        await db.insert('sessions', {
          'id': 'run$i',
          'type': 'running',
          'private': 0,
          'status': 'done',
          'start_ts': start - 3600 - i,
          'end_ts': start - 3300 - i,
          'created_at': 1,
        });
      }
      await db.insert('journal_metric', {
        'field': 'weight_kg',
        'date': day,
        'value': 70,
        'updated_at': 1,
      });
      final h = await DashboardHabits.read(day);
      expect(h.weighIns, {day});
      expect(h.workouts, {dayLabelBefore(day, 1)});
      expect(h.week(h.workouts), 1);
      expect(h.streak, 0);
    },
  );
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Band chart, missing time, sleep drilldown and day switch $scale',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          locale: const Locale('de'),
          textScale: scale,
          size: const Size(375, 812),
          home: const BandStressPage(load: exampleBandDay),
        );
        try {
          expect(find.byType(Scrubber), findsOneWidget);
          expect(find.textContaining('Niedrig ·'), findsOneWidget);
          await t.tap(find.text('1 h'));
          await settleLiveGuide(t);
          expect(find.byTooltip('Früher'), findsOneWidget);
          await t.tap(find.byTooltip('Früher'));
          await settleLiveGuide(t);
          await t.tap(find.text('Schlafleistung'));
          await settleLiveGuide(t);
          expect(find.text('Schlafleistung · OpenWhoop'), findsOneWidget);
          await t.tap(find.byTooltip('Vorheriger Tag'));
          await settleLiveGuide(t);
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
  testWidgets(
    'weight habit opens actual journal',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        locale: const Locale('de'),
        size: const Size(390, 844),
      );
      try {
        await t.scrollUntilVisible(
          find.text('Wiegen'),
          240,
          scrollable: find.bySubtype<Scrollable>().first,
        );
        await Scrollable.ensureVisible(
          t.element(find.text('Wiegen')),
          alignment: .5,
        );
        await settleLiveGuide(t);
        await t.tap(find.text('Wiegen').hitTestable());
        await settleLiveGuide(t);
        expect(find.byType(JournalCompose), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
