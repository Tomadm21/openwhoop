// Whole screens at phone width, at every text size a phone reaches.
//
// `ui2_component_sweep_test.dart` sweeps the gallery's COMPONENTS. No screen is
// in the gallery, and the cards a screen builds for itself were never swept:
// this sweep found four that overflowed at large text on a 390 pt phone
// (readiness ring, zone rows, the cycle-day card, a MetricRow holding a
// word), one of them in German already at 2x. Fourteen screens are swept.
//
// The bundled type is loaded so text measures as on a phone, and every shipped
// language runs, because the long words are not in English. A screen added here is
// swept from then on; each takes its own preloaded data, so nothing touches
// the database.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:openstrap_edge/compute/hr_max.dart' show trainingZones;
import 'package:openstrap_edge/data/local_repository_impl.dart' show LocalRepositoryImpl;
import 'package:openstrap_edge/ai/nightly_sweep.dart' show SweepFinding;
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/activity/zones.dart';
import 'package:openstrap_edge/ui2/screens/screens.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/cycle_strain_review_data.dart';

Future<void> _loadType() async {
  final files = Directory('assets/fonts/Manrope')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.ttf'));
  for (final family in const ['Manrope', '.SF Pro Text']) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(f
          .readAsBytes()
          .then((b) => ByteData.sublistView(Uint8List.fromList(b))));
    }
    await loader.load();
  }
}

final _onset = DateTime(2026, 5, 19, 23).millisecondsSinceEpoch ~/ 1000;
final _wake = DateTime(2026, 5, 20, 7).millisecondsSinceEpoch ~/ 1000;
final _nine = DateTime(2026, 8, 17, 9).millisecondsSinceEpoch ~/ 1000;


Metric _m(num v) => Metric(value: v, confidence: .8, tier: MetricTier.high);

/// Newest-last daily points at local noon, ending today.
List<ChartPoint> _daily(List<double?> v, {DateTime? end}) {
  final now = end ?? DateTime.now();
  return [
    for (var i = 0; i < v.length; i++)
      if (v[i] != null)
        (
          t: DateTime(now.year, now.month, now.day - (v.length - 1 - i), 12)
                  .millisecondsSinceEpoch ~/
              1000,
          v: v[i]!,
        ),
  ];
}

String _todayLabel() {
  final n = DateTime.now();
  String two(int x) => x.toString().padLeft(2, '0');
  return '${n.year}-${two(n.month)}-${two(n.day)}';
}

/// One fixture per screen, longest realistic values where there is a choice.
Map<String, Widget Function()> _screens() => {
      'sleep': () => SleepDetail(
            data: SleepData(
              day: '2026-05-20',
              night: {
                'duration_min': 360,
                'in_bed_min': 480,
                'efficiency': .75,
                'onset_ts': _onset,
                'wake_ts': _wake,
                'hypnogram': [
                  {'t': _onset, 'stage': 'light'},
                  {'t': _onset + 3600, 'stage': 'deep'},
                  {'t': _onset + 7200, 'stage': 'awake'},
                  {'t': _onset + 14400, 'stage': 'rem'},
                  {'t': _wake - 1800, 'stage': 'deep'},
                  {'t': _wake, 'stage': 'deep'},
                ],
              },
              timeline: {
                'hr': [
                  for (var m = 0; m <= 480; m++)
                    {'t': _onset + 60 * m, 'v': (56 + 5 * math.sin(m / 24)).round()},
                ],
                'resp': [
                  {'t': _onset + 14400, 'v': 17.5},
                ],
              },
            ),
          ),
      'readiness': () => ReadinessDetail(
            data: ReadinessData(
              readiness: const Metric(
                  value: 62,
                  unit: '',
                  confidence: .8,
                  tier: MetricTier.estimate),
              day: '2026-05-20',
              series: [for (var i = 0; i < 27; i++) 40.0 + i, 62],
              anchor: DateTime(2026, 5, 20),
            ),
          ),
      'zones': () {
        const age = 34;
        final set = trainingZones(age: age, deviceFamily: 'gen4')!;
        return ZonesDetail(data: ZonesData(
          age: age,
          source: set.source,
          maxHr: set.maxHr.round(),
          zones: [
            for (final z in set.zones)
              (zone: z.number, name: LocalRepositoryImpl.zoneNames[z.number - 1],
               lo: z.lower.round(), hi: z.upper.round()),
          ],
        ));
      },
      'circadian': () => CircadianDetail(
            data: CircadianData(actogram: [
              for (var i = 0; i < 7; i++) List<double>.filled(24, .5),
            ]),
          ),
      'day_strain': () => DayStrainDetail(data: reviewDayStrain()),
      'day_steps': () => DayStepsDetail(
            data: DayStepsData(
              spans: [
                DayStepSpan(
                    startTs: _nine,
                    endTs: _nine + 3600,
                    steps: 1200,
                    fromBand: false),
                DayStepSpan(
                    startTs: _nine + 14400,
                    endTs: _nine + 18000,
                    steps: 3240,
                    fromBand: true,
                    activity: 'walking'),
              ],
              total: 4440,
              strap: 3240,
              phone: 1200,
              bandLabel: 'WHOOP 4',
            ),
          ),
      'home': () => HomeScreen(
            data: HomeData(
              dayId: '2026-10-04',
              readiness: _m(62),
              sleepMin: _m(412),
              sleepNeedMin: _m(486),
              strain: _m(14.6),
              strainTarget: const {'value': 12, 'low': 10, 'high': 14},
            ),
          ),
      'health': () => HealthScreen(
            data: HealthData(charts: {
              'hrv': _daily([for (var i = 0; i < 30; i++) 60.0 + i % 7]),
              'rhr': _daily([for (var i = 0; i < 30; i++) 52.0 + i % 4]),
            }),
          ),
      'investigate': () => Investigate(
            'rhr',
            data: InvestigateData(
              day: _todayLabel(),
              series: [for (var i = 0; i < 30; i++) 52.0 + i % 4],
              stress: const {'si': 112.5, 'level': 'moderate', 'score': 54.2},
            ),
          ),
      'metric_detail': () => MetricDetail(
            'rhr',
            data: MetricData(
              daysAvailable: 30,
              series: _daily([for (var i = 0; i < 30; i++) 50.0 + i % 6]),
            ),
          ),
      'timeline': () => DayTimelineScreen(
            data: TimelineData(
              day: '2026-08-14',
              graph: DayGraph(
                dayStart: DateTime(2026, 8, 14).millisecondsSinceEpoch ~/ 1000,
                hr: [
                  for (var m = 0; m < 1440; m++)
                    if (m >= 900 && m < 960) null
                    else (m < 400 || m >= 1320 ? 55 : 76) +
                        4 * math.sin(m / 27) + 2 * math.sin(m / 3) +
                        (m >= 1080 && m <= 1140
                            ? 55 * math.sin((m - 1080) * math.pi / 60)
                            : 0),
                ],
                movement: List.filled(1440, null),
              ),
            ),
          ),
      'beats': () => Beats(
            data: BeatsData(
              day: '2026-08-15',
              nn: [
                for (var i = 0; i < 2400; i++)
                  880 + (i % 37) * 3.0 - (i % 11) * 4.0,
              ],
              rawBeats: 2685,
              cleanFraction: .983,
              poincare: const {'sd1': 29.9, 'sd2': 150.7, 'flag': false},
              bins: [
                for (var i = 0; i < 17; i++)
                  (
                    startSec: i * 1800,
                    nBeats: 900,
                    v: 30 + i * 1.5,
                    lo: 26 + i * 1.5,
                    hi: 35 + i * 1.5,
                  ),
              ],
              firstThirdMs: 34.1,
              lastThirdMs: 51.2,
              shape: const Metric(value: 1, confidence: .9),
              dcPoints: _daily([for (var i = 0; i < 30; i++) 7.5 + (i % 5) * .4], end: DateTime(2026, 8, 15)),
              dcAnchors: 10435,
              dc: const Metric(value: 8.27, confidence: .95),
              rhythmPoints:
                  _daily([for (var i = 0; i < 30; i++) i == 17 ? 1 : 0], end: DateTime(2026, 8, 15)),
              deviceFamily: 'gen4',
            ),
          ),
      'what_changed': () => WhatChangedScreen(
            data: WhatChangedData(
              day: _todayLabel(),
              days: [_todayLabel()],
              findings: const [
                SweepFinding(
                    key: 'rhr',
                    text: 'resting heart rate 62 bpm — the highest in 30 days (usually 50 bpm–56 bpm)',
                    z: 2.4,
                    high: true),
                SweepFinding(
                    key: 'rmssd',
                    text: 'HRV 36 ms — the lowest in 30 days (usually 48 ms–60 ms)',
                    z: -2.1,
                    high: false),
              ],
              longestHistory: 30,
              hadToday: true,
            ),
          ),
      'cycle': () => const CycleTab(data: reviewCycle),
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadType();
  });

  test('review fixtures use the same observations for summary and history', () {
    final gaps = cycleGaps(startDates(reviewCycle));
    expect(gaps, [26, 28, 30, 32]);
    expect(reviewCycle.gapN, gaps.length);
    final strain = reviewDayStrain();
    final minutes = strain.curve.whereType<double>();
    expect(minutes.length, 720);
    expect(minutes.last, closeTo(strain.strain!, 0.000001));
    expect(strain.strain!.toStringAsFixed(1), '16.8');
    expect(strain.coveragePct, 51);
  });

  for (final locale in const ['en', 'de', 'es', 'fr', 'hi', 'ru', 'th', 'zh']) {
    for (final scale in const [1.0, 2.0, 3.1]) {
      testWidgets('no screen overflows: $locale, ${scale}x text', (t) async {
        t.view.physicalSize = const Size(390 * 3, 9000 * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        final app = AppState.forTesting();
        addTearDown(app.dispose);

        final failures = <String>[];
        for (final e in _screens().entries) {
          final errors = <FlutterErrorDetails>[];
          final previous = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
              value: app,
              child: MaterialApp(
                locale: Locale(locale),
                localizationsDelegates:
                    AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: buildTheme(Brightness.light),
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: e.value(),
              ),
            ));
            await t.pumpAndSettle();
          } finally {
            FlutterError.onError = previous;
          }
          for (final err in errors) {
            final s = err.toString();
            final what = RegExp(r'A RenderFlex overflowed by [^\n]+')
                    .firstMatch(s)
                    ?.group(0) ??
                s.split('\n').first;
            final where = RegExp(r'lib/ui2/[^\s:]+:\d+')
                .allMatches(s)
                .map((m) => m.group(0))
                .toSet()
                .join(', ');
            failures.add('${e.key}: $what ($where)');
          }
          await t.pumpWidget(const SizedBox());
        }
        expect(failures, isEmpty, reason: failures.join('\n'));
      });
    }
  }
}
