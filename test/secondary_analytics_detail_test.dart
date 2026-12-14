import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/ui2/activity/zones.dart';
import 'package:openstrap_edge/ui2/screens/circadian_detail.dart';
import 'package:openstrap_edge/ui2/screens/day_steps.dart';
import 'package:openstrap_edge/ui2/screens/investigate.dart';
import 'package:openstrap_edge/ui2/screens/readiness_detail.dart';
import 'package:openstrap_edge/ui2/screens/day_timeline.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

Future<void> _show(
  WidgetTester tester,
  Widget screen, {
  String language = 'en',
}) async {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildTheme(Brightness.light),
      home: screen,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the recovery headline identifies an estimated score', (t) async {
    await _show(t, const ReadinessDetail(data: ReadinessData(
      readiness: Metric(value: 62, tier: MetricTier.estimate),
    )), language: 'de');
    expect(find.text('62'), findsOneWidget);
    expect(find.text('Geschätzt'), findsOneWidget);
  });

  test('timeline overview keeps extrema and splits even subpixel gaps', () {
    final ranges = columnRanges([60, 170, null, 62, null, null, 70, 71], 2);
    expect(ranges.toList(), [
      (column: 0, low: 60.0, high: 170.0),
      (column: 0, low: 62.0, high: 62.0),
      (column: 1, low: 70.0, high: 71.0),
    ]);
    expect(columnRanges([null, double.nan], 1), isEmpty);
  });

  testWidgets('undated entries open from the top of a populated day', (
    t,
  ) async {
    await _show(
      t,
      DayTimelineScreen(
        data: TimelineData(
          day: '2026-08-14',
          moments: [
            for (var i = 0; i < 15; i++)
              Moment(
                at: 1786708800 + i * 3600,
                title: 'Event $i',
                icon: Icons.timer,
              ),
          ],
          notes: const [DayNote('Food note', 'Snack', Icons.notes)],
        ),
      ),
    );
    final link = find.text('Entries without a time (1)');
    expect(
      t.getTopLeft(find.text('Event 0')).dy,
      lessThan(t.getTopLeft(link).dy),
    );
    expect(find.text('Food note'), findsNothing);
    await t.ensureVisible(link);
    await t.pumpAndSettle();
    await t.tap(link);
    await t.pumpAndSettle();
    expect(find.text('Food note'), findsOneWidget);
  });

  testWidgets(
    'diagnostic statistics use the screen locale and name their spread',
    (t) async {
      await _show(
        t,
        const Investigate(
          'resting_hr',
          data: InvestigateData(day: '2026-08-14', series: [52, 55]),
        ),
        language: 'de',
      );
      expect(find.text('Standardabweichung'), findsOneWidget);
      expect(find.text('53,50'), findsWidgets);
      expect(find.text('2,12'), findsOneWidget);
    },
  );

  testWidgets('adjacent zone starts cover every displayed whole bpm', (
    t,
  ) async {
    await _show(
      t,
      ZonesDetail(
        data: ZonesData(
          age: 34,
          zones: [
            for (var i = 0; i < 5; i++)
              (
                zone: i + 1,
                name: 'Zone ${i + 1}',
                lo: 100 + i * 18,
                hi: 117 + i * 18,
              ),
          ],
        ),
      ),
    );
    expect(find.text('100–117 bpm'), findsOneWidget);
    expect(find.text('118–135 bpm'), findsOneWidget);
    expect(find.text('172+ bpm'), findsOneWidget);
    expect(find.textContaining('picture of the age estimate'), findsNothing);
    expect(find.textContaining('No reason recorded'), findsWidgets);
  });

  testWidgets('a heart-rate graph without events stands on its own', (t) async {
    await _show(
      t,
      const DayTimelineScreen(
        data: TimelineData(
          day: '2026-08-14',
          graph: DayGraph(hr: [60, 68, 64]),
        ),
      ),
    );
    expect(find.byType(ChartFrame), findsOneWidget);
    expect(
      find.textContaining('What was logged for it is below'),
      findsNothing,
    );
    expect(
      find.textContaining('Nothing on this day carries a time'),
      findsNothing,
    );
    expect(find.text('What happened'), findsNothing);
    expect(find.text('No timeline entries'), findsNothing);
  });

  testWidgets('German step counts follow the screen locale', (t) async {
    final hour = DateTime(2026, 8, 15, 13).millisecondsSinceEpoch ~/ 1000;
    await _show(
      t,
      DayStepsDetail(
        data: DayStepsData(
          day: '2026-08-15',
          total: 4440,
          phone: 4440,
          spans: [
            DayStepSpan(
              startTs: hour,
              endTs: hour + 3600,
              steps: 4440,
              fromBand: false,
            ),
          ],
        ),
      ),
      language: 'de',
    );
    expect(find.text('4.440'), findsWidgets);
    expect(find.text('4,440'), findsNothing);
    expect(find.text('2.500'), findsOneWidget);
    expect(find.text('5.000'), findsOneWidget);
  });

  testWidgets(
    'body-clock coverage counts recorded nights and preserves a specific reason',
    (t) async {
      const windows = [
        [0.5],
        null,
        [0.8],
      ];
      await _show(
        t,
        const CircadianDetail(data: CircadianData(actogram: windows)),
      );
      expect(
        find.textContaining(
          'Nights with recorded sleep times: 2.\nReason not recorded.\nAt least 4 hours must overlap.\n',
        ),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
      await _show(
        t,
        const CircadianDetail(
          data: CircadianData(
            actogram: windows,
            regularity: Metric(note: 'no valid epoch pairs'),
          ),
        ),
      );
      expect(find.textContaining('no valid epoch pairs'), findsOneWidget);
    },
  );
  testWidgets('a stored four-hour coverage failure is identified', (t) async {
    await _show(t, const CircadianDetail(data: CircadianData(
      regularity: Metric(note: 'no adjacent-day pair has ≥240 epochs observed on both days (have=239 epochs in total)'),
    )), language: 'de');
    expect(find.textContaining('Zu wenig Überlappung erfasst.\nMindestens 4 Stunden nötig.\n'), findsOneWidget);
    expect(find.textContaining('Grund nicht dokumentiert'), findsNothing);
    expect(find.textContaining('Nächte erfasst'), findsNothing);
  });
  testWidgets('seven sleep windows cannot substitute for a usable regularity score', (t) async {
    final windows = List.generate(7, (_) => [0.5]);
    await _show(t, CircadianDetail(data: CircadianData(
      actogram: windows,
      regularity: const Metric(value: 77, confidence: 0),
    )), language: 'de');
    expect(find.textContaining('Mindestens 4 Stunden'), findsOneWidget);
    expect(find.textContaining('77 / 100'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _show(t, CircadianDetail(data: CircadianData(
      actogram: windows,
      regularity: const Metric(value: 77, confidence: .6, tier: MetricTier.estimate),
    )), language: 'de');
    expect(find.text('77 / 100 · Geschätzt'), findsOneWidget);
    expect(find.textContaining('Mindestens 4 Stunden'), findsNothing);
  });

}
