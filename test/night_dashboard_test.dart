import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/home_screen.dart';
import 'package:openstrap_edge/ui2/screens/night_dashboard.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

class _NightRepo extends GuideFakeRepo {
  @override
  Future<Map<String, dynamic>> getToday() async {
    final today = await super.getToday();
    return {
      ...today,
      'status': {
        'today_day': todayLabel(),
        'overnight_day': todayLabel(),
        'overnight_state': 'ready',
      },
      'sleep': {
        'efficiency': {'value': 94, 'confidence': .95, 'unit': '%'},
      },
      'stress': {'value': 21, 'score': 21, 'confidence': .9},
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('night_dashboard_test.db');
  });
  tearDownAll(LocalDb.close);
  const local = {
    'hrv': {'rmssd': 68, 'confidence': .8},
    'resp': {'value': 15.6, 'confidence': .9},
    'stress': {'value': 0, 'score': 0, 'confidence': .7},
    'skin_temp': {
      'value': 1.8,
      'dev_c': .4,
      'provisional': true,
      'confidence': .8,
    },
    'spo2': {'dip_index': 8},
  };
  test('never labels a prior or still building night as current', () {
    for (final status in [
      {'today_day': '2026-03-29', 'overnight_day': '2026-03-28'},
      {'showing_prior_overnight': true},
      {'overnight_state': 'building'},
    ]) {
      final night = NightDashboard.fromToday({...local, 'status': status});
      expect(
        [
          night.hrv,
          night.resp,
          night.stress,
          night.temperature,
        ].every((v) => v.isEmpty),
        isTrue,
      );
    }
    expect(nightHrv({'rmssd': 42, 'confidence': 0}).isEmpty, isTrue);
  });

  testWidgets('personal ranges keep imported and local nights separate', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final c = t.element(find.byType(Scaffold));
    const day = '2026-03-30';
    final history = {
      day: {'temperature': 34.0, 'spo2': 96.0, 'rmssd': 50.0},
      for (var i = 1; i <= 14; i++)
        dayLabelBefore(day, i)!: {
          'temperature': i.isEven ? 33.0 : 32.0,
          'spo2': i.isEven ? 97.0 : 99.0,
          'rmssd': i.isEven ? 49.0 : 51.0,
        },
      '2026-03-01': {'temperature': 40.0},
      '2026-03-31': {'temperature': 40.0},
    };
    final ranges = NightDashboard.importedRanges(history, day);
    expect(ranges['temperature']!.usual, 32.5);
    final night = NightDashboard.fromToday({
      'hrv': local['hrv'],
      'night_baselines': {
        'hrv': {'baseline': 65, 'spread': 4, 'n_valid': 20},
      },
    });
    final result = night.tiles(
      c,
      Metric.empty,
      history[day]!,
      fromExport: false,
      importedRanges: ranges,
    );
    expect(result[1].note, contains('60–70'));
    expect(result[1].importRange, isFalse);
    expect(result[3].note, contains('Below usual'));
    expect(result[4].note, contains('+1.5 °C'));
    expect(result[4].reading, '34.0 °C');
    expect(result[4].importRange, isTrue);
    history.remove('2026-03-16');
    expect(NightDashboard.importedRanges(history, day), isEmpty);
  });

  testWidgets(
    'a real zero, a missing saturation, invalid input and imported units stay distinct',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      final c = t.element(find.byType(Scaffold));
      List<NightTile> tiles(NightDashboard data, Map<String, double> values) =>
          data.tiles(c, Metric.empty, values, fromExport: false);
      final native = tiles(NightDashboard.fromToday(local), {
        'rmssd': 30,
        'temperature': 34.1,
      });
      expect(native.map((e) => e.reading), [
        '—',
        '68 ms',
        '15.6 /min',
        '—',
        '0.4 °C',
        '0 / 100',
      ]);
      expect(native[4].note, contains('provisional'));
      final imported = tiles(
        const NightDashboard(
          stress: Metric(value: 110, confidence: 1),
          hrv: Metric(value: double.nan, confidence: .6),
        ),
        {'spo2': 97, 'temperature': 34.1, 'resp': double.infinity, 'rmssd': 34},
      );
      expect(imported.map((e) => e.reading), [
        '—',
        '34 ms',
        '—',
        '97.0 %',
        '34.1 °C',
        '—',
      ]);
      expect(imported[3].note, contains('WHOOP'));
      expect(imported.every((tile) => tile.detail == null), isTrue);
      expect(tiles(const NightDashboard(), {'spo2': 110})[3].reading, '—');
      expect(
        tiles(
          const NightDashboard(
            temperature: Metric(value: -1.3, confidence: .7),
          ),
          {},
        )[4].reading,
        '-1.3 σ',
      );
    },
  );

  testWidgets(
    'landing tab uses RMSSD import and percentage points, selection refreshes immediately',
    (t) async {
      await t.runAsync(() async {
        final db = await LocalDb.instance;
        await db.insert('whoop_context', {
          'date': todayLabel(),
          'field': 'rmssd',
          'value': 71,
        });
      });
      final app = await pumpLiveGuideApp(
        t,
        repo: _NightRepo(),
        locale: const Locale('de'),
      );
      try {
        await settleLiveGuide(t, frames: 18);
        final action = find.text('Gesundheitsmonitor');
        await t.scrollUntilVisible(
          action,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settleLiveGuide(t);
        expect(find.text('71 ms'), findsOneWidget);
        expect(find.text('WHOOP · Import'), findsOneWidget);
        expect(find.text('94'), findsOneWidget);
        expect(find.text('9400'), findsNothing);
        await t.tap(action.hitTestable());
        await settleLiveGuide(t);
        await t.tap(find.text('Nachtstress').hitTestable());
        await t.tap(find.text('Übernehmen').hitTestable());
        await settleLiveGuide(t);
        expect(find.text('21 / 100'), findsOneWidget);
        expect(find.text('71 ms'), findsOneWidget);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Today edits a local ordered selection only after confirmation at ${scale}x',
      (t) async {
        final data = HomeData(
          rhr: const Metric(value: 51, confidence: .9),
          night: NightDashboard.fromToday(local),
        );
        final app = await pumpLiveGuideApp(
          t,
          locale: const Locale('de'),
          textScale: scale,
          size: const Size(375, 812),
          home: Scaffold(body: HomeScreen(data: data, workoutLive: false)),
        );
        try {
          Prefs.setString('home.night.pinned.v1', '');
          Future<void> tap(String label) async {
            final finder = find.text(label).last;
            await Scrollable.ensureVisible(t.element(finder), alignment: .5);
            await settleLiveGuide(t);
            await t.tap(finder.hitTestable());
            await settleLiveGuide(t);
          }

          await t.scrollUntilVisible(
            find.text('Gesundheitsmonitor'),
            320,
            scrollable: find.byType(Scrollable).first,
          );
          await tap('Gesundheitsmonitor');
          await tap('HRV');
          await tap('Abbrechen');
          expect(pinnedNightSignals(), isEmpty);
          await tap('Gesundheitsmonitor');
          await tap('Nachtstress');
          await tap('HRV');
          await tap('Übernehmen');
          expect(pinnedNightSignals().toList(), [
            NightSignal.stress,
            NightSignal.hrv,
          ]);
          final cards = t.widgetList<SignalCard>(find.byType(SignalCard));
          expect(
            cards.map((c) => c.value),
            containsAllInOrder(['0 / 100', '68 ms']),
          );
          expect(t.takeException(), isNull);
        } finally {
          Prefs.setString('home.night.pinned.v1', '');
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
    );
  }
}
