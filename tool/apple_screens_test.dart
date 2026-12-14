// Run with EDGE_APPLE_CAPTURE=/absolute/output on macOS to also save images.
// Synthetic data only. UIKit platform views need a separate iPhone check.
import 'dart:io';
import 'package:openstrap_edge/ui2/screens/band_stress_page.dart';
import 'package:openstrap_edge/ui2/screens/phenotypic_age_screen.dart';
import '../test/support/band_example.dart';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/whoop_stress_log.dart';
import 'package:openstrap_edge/ui2/screens/whoop_stress.dart';
import 'package:openstrap_edge/ui2/screens/health_history.dart';
import 'package:openstrap_edge/ui2/profile/whoop_transfer.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/state/clock_format.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/today_session_card.dart';
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/setup.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart' show LoggedSet;
import 'package:openstrap_edge/ui2/onboarding/welcome.dart';
import 'package:openstrap_edge/ui2/profile/profile.dart';
import 'package:openstrap_edge/ui2/profile/settings.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart';

import '../test/support/bundled_fonts.dart';
import '../test/support/guide_r2_scenes.dart' show r2OpenDb, r2Tab;
import '../test/support/live_guide_harness.dart';

class _DailyReadings extends GuideFakeRepo {
  _DailyReadings({this.history = false});
  final bool history;

  @override
  Future<Map<String, dynamic>> getToday() async => {
    ...await super.getToday(),
    'status': {
      'today_day': todayLabel(),
      'overnight_day': todayLabel(),
      'overnight_state': 'ready',
    },
    'sleep': {'duration_min': 420},
    'step_goal': 7000,
  };

  @override
  Future<Map<String, dynamic>> getDayStrain(String date) async => {
    ...await super.getDayStrain(date),
    'served_date': date,
  };
  @override
  Future<Map<String, dynamic>> getDayStress(String date) async => const {};
  @override
  Future<Map<String, dynamic>> getDayHeart(String date) async => const {};
  @override
  Future<List<JournalFieldSpec>> getJournalFields() async => const [];

  @override
  Future<Map<String, dynamic>?> getJournalEntry(String date) async => null;

  @override
  Future<Map<String, dynamic>> getChart(
    String metric, {
    int? from,
    int? to,
    Set<String> signals = const {},
  }) async {
    final today = DateTime.now();
    final series = <String, List<double>>{
      if (history) 'resting_hr': [52, 50, 54, 53, 56, 49, 51, 53, 55],
      if (history) 'sleep': [420, 388, 493, 422, 398, 490, 413, 472],
      'steps': [10450, 5220, 9600, 11100, 9000, 7360, 5230],
      'strength_minutes': [25, 32, 55, 18, 26, 52, 36],
      'ref_whoop_age': [30.4, 30.5, 30.3, 30.3, 30.5, 30.1, 29.8, 29.7],
      'ref_whoop_pace': [.92, .93, .95, .94, .98, .91, .93, .9],
      'food_protein_g': [88, 125, 92, 113, 141, 122, 91],
      'food_kcal': [1950, 2020, 2100, 2160, 2280],
      'calories_total': [2100, 2310, 1850, 2160, 2450],
      'strain': [9.4, 11.3, 12.7, 5.3, 7.2, 12.9, 10.2, 8.9, 13.2, 16.3],
      'recovery': [72, 55, 61, 72, 86, 80, 61, 49, 57, 59, 61, 72],
    };
    final values = series[metric];
    return {
      'points': [
        if (values != null)
          for (var i = 29; i >= 0; i--)
            if (i != 12 &&
                !(history && i == 3) &&
                !(metric.startsWith("food_") && i == 0))
              {
                't':
                    DateTime(
                      today.year,
                      today.month,
                      today.day - i,
                      12,
                    ).millisecondsSinceEpoch ~/
                    1000,
                'v': values[i % values.length],
              },
      ],
    };
  }
}

class _Learning extends _DailyReadings {
  @override
  Future<Map<String, dynamic>> getToday() async {
    final today = await super.getToday();
    return {
      ...today,
      'daily': {
        ...today['daily'] as Map,
        'readiness': {'note': 'need_baseline:have=4,need=14'},
        'strain': {'value': 11.6, 'confidence': .7, 'tier': 'ESTIMATE'},
      },
      'sleep': {'duration_min': 487},
    };
  }
}

final output = Platform.environment['EDGE_APPLE_CAPTURE'];
Future<void> _image(WidgetTester t, String name) async {
  if (output == null) return;
  final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final img = await layer.toImage(Offset.zero & t.view.physicalSize);
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$output/$name.png').writeAsBytes(data!.buffer.asUint8List());
    } finally {
      img.dispose();
    }
  });
}

void _expectOneLine(WidgetTester t, String label) {
  final paragraph = t.renderObject<RenderParagraph>(find.text(label).first);
  expect(
    paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: label.length),
    ),
    hasLength(1),
    reason: label,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    if (output != null) {
      await Directory(output!).create(recursive: true);
      final sf = await File('/System/Library/Fonts/SFNS.ttf').readAsBytes();
      for (final family in {
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        'Roboto',
        '.SF UI Text',
        '.SF UI Display',
      }) {
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(sf)))).load();
      }
    }
    await r2OpenDb('edge-apple-surfaces.db');
    // Synthetic sessions in the isolated screenshot database only.
    final db = await LocalDb.instance;
    final now = DateTime.now();
    for (final ago in [0, 2, 3, 4, 5, 9, 10]) {
      final start = DateTime(now.year, now.month, now.day - ago);
      final ts = start.millisecondsSinceEpoch ~/ 1000;
      if (ts + 1200 > now.millisecondsSinceEpoch ~/ 1000) continue;
      await db.insert('sessions', {
        'id': 'calendar-example-$ago', 'type': 'walking',
        'start_ts': ts, 'end_ts': ts + 1200, 'duration_min': 20,
        'status': 'done', 'created_at': ts,
      });
    }
  });
  tearDownAll(LocalDb.close);

  for (final (name, brightness, scale) in [
    ('hell', Brightness.light, 1.0),
    ('dunkel', Brightness.dark, 1.0),
    ('gross', Brightness.light, 2.0),
  ]) {
    testWidgets(
      'Stress, transfer and healthspan pages $name',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          repo: _DailyReadings(),
          locale: const Locale('de'),
          brightness: brightness,
          textScale: scale,
          size: const Size(390, 844),
        );
        try {
          final stress = StressDay.parse(
            dayLabelBefore(todayLabel(), 1)!,
            '05:00;0.4;sleep;90;low\n06:30;1.2;sleep;20;medium\n'
                '06:50;0.5;sleep;45;low\n07:35;2.5;sleep;10;high\n'
                '08:05;0.8;sleep;15;low\n08:40;1.4;rest;45;medium',
            '4.5',
          );
          expect(await WhoopStressLog.load().save(stress), isTrue);
          for (final (label, screen) in <(String, Widget)>[
            ('Tagesstress', const WhoopStressScreen()),
            ('Schlafstress', const WhoopStressScreen(sleepFirst: true)),
            ('Bandstress', const BandStressPage(load: exampleBandDay)),
            (
              'Schlafleistung',
              const BandStressPage(sleep: true, load: exampleBandDay),
            ),
            ('Laboralter', const PhenoAgeScreen()),
            ('Konto', const WhoopTransfer()),
          ]) {
            app.navigator.push(
              CupertinoPageRoute<void>(builder: (_) => screen),
            );
            await settleLiveGuide(t, frames: 18);
            expect(find.byType(screen.runtimeType), findsOneWidget);
            if (screen is WhoopStressScreen) {
              await t.tap(
                find.byKey(const ValueKey('stress-previous-day')).hitTestable(),
              );
              await settleLiveGuide(t);
              expect(
                find.text(screen.sleepFirst ? '4,5 %' : '05:00 · 0,4'),
                findsOneWidget,
              );
            }
            await _image(t, '$label-$name');
            app.navigator.pop();
            await settleLiveGuide(t);
          }
          final home = t.element(
            find.byKey(const ValueKey('root-page-heading')),
          );
          showHealthHistory(home);
          await settleLiveGuide(t, frames: 18);
          await t.tap(
            find.byKey(const ValueKey('healthspan-trends')).hitTestable(),
          );
          await settleLiveGuide(t, frames: 18);
          await _image(t, 'Healthspan-$name');
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'Neutral controls from welcome to settings and journal $name',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          repo: _DailyReadings(),
          locale: const Locale('de'),
          brightness: brightness,
          textScale: scale,
          size: const Size(390, 844),
        );
        try {
          final avatar = find.bySemanticsLabel('Profil und Einstellungen');
          await t.tap(avatar.hitTestable());
          await settleLiveGuide(t);
          expect(find.byType(ProfileHomeView), findsOneWidget);
          if (scale == 1) expect(find.byType(RowGlyph), findsWidgets);
          await _image(t, 'Profil-$name');
          final settings = find.text('Einstellungen');
          await t.ensureVisible(settings);
          await t.tap(settings.hitTestable());
          await settleLiveGuide(t);
          expect(find.byType(MoreSettingsView), findsOneWidget);
          await _image(t, 'Einstellungen-$name');
          app.navigator.push(
            CupertinoPageRoute<void>(builder: (_) => const JournalCompose()),
          );
          await settleLiveGuide(t);
          expect(find.byType(MoodPicker), findsOneWidget);
          final fourth = find.descendant(
            of: find.byType(MoodPicker),
            matching: find.text('4'),
          );
          await t.tap(fourth.hitTestable());
          await settleLiveGuide(t);
          expect(t.widget<MoodPicker>(find.byType(MoodPicker)).value, 4);
          await _image(t, 'Journal-$name');
          app.navigator.push(
            CupertinoPageRoute<void>(
              builder: (_) => WelcomeView(onNew: () {}, onImport: () {}),
            ),
          );
          await settleLiveGuide(t);
          expect(
            t.widget<BigButton>(find.byType(BigButton).first).monochrome,
            isTrue,
          );
          await _image(t, 'Willkommen-$name');
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'Training setup and live actions $name',
      (t) async {
        final last = LoggedSet(
          'leg_press',
          10,
          loadKg: 65,
          rpe: 8,
          at: DateTime(2026, 1, 1),
        );
        // The last session was B, so the real rotation opens A with the
        // earlier leg-press set available as a suggestion.
        final recent = LoggedSet(
          'back_squat',
          8,
          loadKg: 50,
          at: DateTime(2026, 1, 3),
        );
        final app = await pumpLiveGuideApp(
          t,
          locale: const Locale('de'),
          textScale: scale,
          brightness: brightness,
          size: const Size(390, 844),
          home: ActivitySetup(
            activityByName('weight_training')!,
            openGuided: true,
            host: ActivityHost(
              history: {
                'leg_press': SetHistory(previous: last, completed: [last]),
                'back_squat': SetHistory(previous: recent, completed: [recent]),
              },
            ),
          ),
        );
        try {
          expect(
            t.getTopLeft(find.text('Beinpresse')).dx,
            closeTo(t.getTopLeft(find.text('Bankdrücken')).dx, .5),
          );
          _expectOneLine(t, 'Langhantelrudern');
          await _image(t, 'Einheit-$name');
          await t.tap(find.text('Training starten').hitTestable());
          await t.pumpAndSettle();
          final weight = t.getRect(find.text('GEWICHT'));
          final reps = t.getRect(find.text('WIEDERHOLUNGEN'));
          if (scale == 1) {
            expect(weight.top, closeTo(reps.top, .5));
            // The MCI reference and the set table both put repetitions first.
            expect(reps.right, lessThan(weight.left));
          } else {
            expect(reps.bottom, lessThan(weight.top));
          }
          await _image(t, 'Satz-$name');
          for (final (id, label) in [
            ('live-exercise-options', 'Optionen'),
            ('live-exercise-list', 'Übungen'),
          ]) {
            final button = find.byKey(ValueKey(id));
            expect(button.hitTestable(), findsOneWidget);
            expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(S.tap));
            await t.tap(button.hitTestable());
            await t.pumpAndSettle();
            await _image(t, '$label-$name');
            app.navigatorKey.currentState!.pop();
            await t.pumpAndSettle();
          }
          await t.tap(find.text('Satz erfassen').hitTestable());
          await t.pumpAndSettle();
          expect(find.text('Beinpresse · Satz 1'), findsOneWidget);
          await _image(t, 'Pause-$name');
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'Calibration stays separate from a measured score $name',
      (t) async {
        t.view.padding = const FakeViewPadding(top: 54, bottom: 34);
        final app = await pumpLiveGuideApp(
          t,
          repo: _Learning(),
          locale: const Locale('de'),
          brightness: brightness,
          textScale: scale,
        );
        try {
          await settleLiveGuide(t, frames: 14);
          final row = find.byKey(const ValueKey('today-ring-recovery'));
          expect(
            find.descendant(of: row, matching: find.text('4 von 14 Nächten')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: row,
              matching: find.text('Wird kalibriert', findRichText: true),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: row,
              matching: find.textContaining('/100', findRichText: true),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('today-ring-strain')),
              matching: find.text('Geschätzt'),
            ),
            findsOneWidget,
          );
          await _image(t, 'Kalibrierung-$name');
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'Today opens the three section headers $name',
      (t) async {
        t.view.padding = const FakeViewPadding(top: 54, bottom: 34);
        t.view.viewPadding = const FakeViewPadding(top: 54, bottom: 34);
        final app = await pumpLiveGuideApp(
          t,
          repo: _DailyReadings(),
          locale: const Locale('de'),
          textScale: scale,
          brightness: brightness,
          size: const Size(393, 852),
        );
        try {
          await settleLiveGuide(t, frames: 14);
          await _image(t, 'Tageswerte-$name');
          final calendar = find.byKey(const ValueKey('studio-calendar'));
          final rings = find.byKey(const ValueKey('today-activity-rings'));
          expect(rings, findsOneWidget);
          expect(find.ancestor(of: rings, matching: find.byType(Surface)), findsNothing);
          expect(t.getSize(rings), const Size.square(210));
          await t.drag(calendar, const Offset(0, 100));
          await settleLiveGuide(t);
          expect(find.byKey(const ValueKey('calendar-month')), findsOneWidget);
          await _image(t, 'Monat-$name');
          await t.drag(calendar, const Offset(0, -100));
          await settleLiveGuide(t);
          expect(find.byKey(const ValueKey('calendar-week')), findsOneWidget);
          for (final (id, label, tone) in [
            ('sleep', 'SCHLAF', C.domSleep),
            ('recovery', 'ERHOLUNG', C.domRecovery),
            ('strain', 'TAGESBELASTUNG', C.domMove),
          ]) {
            final row = find.byKey(ValueKey('today-ring-$id'));
            await t.ensureVisible(row);
            await settleLiveGuide(t);
            await t.tap(row.hitTestable());
            await settleLiveGuide(t, frames: 15);
            final heading = find.byKey(const ValueKey('metric-page-heading'));
            expect(
              find.descendant(of: heading, matching: find.text(label)),
              findsOneWidget,
            );
            final page = find.ancestor(
              of: heading,
              matching: find.byType(StudioFade),
            );
            expect(t.widget<StudioFade>(page).accent, tone);
            expect(t.getTopLeft(page).dy, 0);
            expect(t.getTopLeft(find.text(label)).dy, greaterThanOrEqualTo(54));
            expect(find.byKey(ValueKey('activity-ring-$id')), findsOneWidget);
            expect(calendar, findsOneWidget);
            final glass = find.ancestor(of: calendar, matching: find.byType(BackdropFilter));
            expect(glass, findsOneWidget);
            expect(find.descendant(of: glass, matching: heading), findsOneWidget);
            await _image(t, '$id-$name');
            await t.tap(find.bySemanticsLabel('Zurück').hitTestable().first);
            await settleLiveGuide(t);
            expect(row, findsOneWidget);
          }
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
    testWidgets(
      'German iOS tab navigation and chart comparison $name',
      (t) async {
        final clock = ClockFormatController.seed(ClockFormat.h24);
        addTearDown(clock.dispose);
        final app = await pumpLiveGuideApp(
          t,
          repo: _DailyReadings(),
          locale: const Locale('de'),
          textScale: scale,
          brightness: brightness,
          size: const Size(390, 844),
        );
        try {
          for (final (index, title) in [
            (0, 'Heute'),
            (2, 'Training'),
            (4, 'Ernährung'),
            (5, 'Statistiken'),
            (1, 'Schlaf'),
            (3, 'Gesundheit'),
          ]) {
            if (index == 3) {
              await t.tap(r2Tab(5).hitTestable());
              await settleLiveGuide(t);
            }
            final tab = switch (index) {
              1 => find.byKey(const ValueKey('open-sleep')).hitTestable(),
              3 => find.byKey(const ValueKey('open-health')).hitTestable(),
              _ => r2Tab(index).hitTestable(),
            };
            final visibleTitle = title == 'Heute'
                ? 'HALLO'
                : title.toUpperCase();
            final box = t.getSize(tab);
            expect(box.width, greaterThanOrEqualTo(S.tap));
            expect(box.height, greaterThanOrEqualTo(S.tap));
            if (index != 0) await t.tap(tab);
            await settleLiveGuide(t, frames: 14);
            final bar = find.byKey(const ValueKey('root-page-heading'));
            final fade = find.ancestor(
              of: bar,
              matching: find.byType(StudioFade),
            );
            expect(
              t.widget<StudioFade>(fade).accent,
              [
                C.domHome,
                C.domSleep,
                C.domMove,
                C.domHealth,
                C.domFood,
                C.domMove,
              ][index],
            );
            expect(bar, findsOneWidget);
            expect(
              find.descendant(of: bar, matching: find.text(visibleTitle)),
              findsWidgets,
            );
            final heading = find.descendant(
              of: bar,
              matching: find.text(visibleTitle),
            );
            final profile = find.descendant(
              of: bar,
              matching: find.bySemanticsLabel('Profil und Einstellungen'),
            );
            expect(heading, findsOneWidget);
            expect(profile.hitTestable(), findsOneWidget);
            expect(
              t.getSize(profile).shortestSide,
              greaterThanOrEqualTo(S.tap),
            );
            expect(
              t.getCenter(profile).dy,
              closeTo(t.getCenter(heading).dy, 1),
            );
            final theme = Theme.of(t.element(bar));
            expect(theme.brightness, brightness);
            expect(
              theme.scaffoldBackgroundColor,
              P(brightness == Brightness.dark).bg,
            );
            if (title == 'Training') {
              _expectOneLine(t, 'Trainingszyklus');
              if (scale == 1) {
                _expectOneLine(t, 'Langhantelrudern');
                final strip = find.byKey(
                  const ValueKey('training-lift-preview'),
                );
                final title = find.descendant(
                  of: strip,
                  matching: find.text('Langhantelrudern'),
                );
                expect(
                  t.getTopRight(title).dx,
                  lessThanOrEqualTo(t.getTopRight(strip).dx + .1),
                );
              }
            }
            if (scale == 2 && title == 'Training') {
              final first = find.text('Beinpresse').first;
              final sets = find.text('3 Sätze').first;
              expect(
                t.getTopLeft(sets).dy,
                greaterThanOrEqualTo(t.getBottomLeft(first).dy),
              );
            }
            if (scale == 2 && title == 'Gesundheit') {
              expect(find.text('7 Std.'), findsOneWidget);
            }
            if (scale == 2 && title == 'Schlaf') {
              expect(find.text('7 Std.'), findsOneWidget);
              expect(
                t.getTopLeft(find.text('Aufgestanden')).dy,
                greaterThan(t.getBottomLeft(find.text('Ins Bett gegangen')).dy),
              );
            }
            expect(t.takeException(), isNull);
            await _image(t, '$title-$name');
            if (title == 'Heute') {
              final calendar = find.byKey(const ValueKey('studio-calendar'));
              final position = Scrollable.of(t.element(calendar)).position;
              final top = t.getTopLeft(bar);
              position.jumpTo(310);
              await settleLiveGuide(t);
              expect(t.getTopLeft(bar), top);
              expect(calendar, findsNothing);
              await _image(t, 'Heute-scroll-$name');
              position.jumpTo(0);
              await settleLiveGuide(t);
            }
            if (title == 'Training') {
              final day = dayLabelBefore(todayLabel(), 2)!;
              final calendar = find.byKey(const ValueKey('studio-calendar'));
              await t.drag(calendar, const Offset(0, 100));
              await settleLiveGuide(t);
              if (DateTime.now().day > 2) {
                expect(find.byKey(ValueKey('calendar-check-$day')), findsOneWidget);
              }
              await _image(t, 'Trainingsmonat-$name');
              final weekTop = t.getTopLeft(calendar);
              await t.dragFrom(const Offset(177, 669), const Offset(0, -180));
              await settleLiveGuide(t);
              expect(find.byKey(const ValueKey('calendar-week')), findsOneWidget);
              expect(t.getTopLeft(calendar), weekTop);
              final glass = find.ancestor(of: calendar, matching: find.byType(BackdropFilter));
              expect(glass, findsOneWidget);
              expect(find.descendant(of: glass, matching: bar), findsOneWidget);
              await _image(t, 'Training-scroll-$name');
              await t.dragFrom(const Offset(177, 350), const Offset(0, 360));
              await settleLiveGuide(t);
              expect(find.byKey(const ValueKey('calendar-week')), findsOneWidget);
            }
            if (title == 'Heute' || title == 'Training') {
              if (find.byType(TodaySessionCard).evaluate().isEmpty) {
                await t.scrollUntilVisible(
                  find.byType(TodaySessionCard),
                  200,
                  scrollable: find.bySubtype<Scrollable>().first,
                );
                await settleLiveGuide(t);
              }
              expect(find.byType(TodaySessionCard), findsOneWidget);
            }
            if (title == 'Statistiken') {
              for (final (category, series) in [
                ('Ernährung', 'food_kcal'),
                ('Cardio', 'steps'),
                ('Training', 'strain'),
              ]) {
                await t.tap(find.text(category).hitTestable().first);
                await settleLiveGuide(t);
                expect(find.byKey(ValueKey('stats-$series')), findsOneWidget);
                await _image(t, 'Statistik-$category-$name');
              }
            }
            if (title == 'Ernährung') {
              final saved = Prefs.getString('home.comparison.v1', '');
              await t.tap(find.text('Woche').hitTestable().first);
              await settleLiveGuide(t);
              await _image(t, 'Essenswoche-$name');
              for (final (label, first, second) in [
                (
                  'Aufnahme & Verbrauch',
                  'Energieaufnahme',
                  'Energieverbrauch (geschätzt)',
                ),
                ('Eiweiß & Belastung', 'Eiweiß', 'Belastung'),
                (
                  'Gewicht & Energieaufnahme',
                  'Gewichtstrend',
                  'Energieaufnahme',
                ),
              ]) {
                final target = find.text(label);
                await Scrollable.ensureVisible(
                  t.element(target),
                  alignment: .5,
                );
                await settleLiveGuide(t);
                await t.tap(target.hitTestable());
                await settleLiveGuide(t);
                expect(find.text(first), findsOneWidget);
                expect(find.text(second), findsOneWidget);
                if (first == 'Eiweiß') {
                  expect(find.text('125 g'), findsOneWidget);
                  await _image(t, 'Eiweiß-$name');
                }
                app.navigator.pop();
                await settleLiveGuide(t);
                expect(Prefs.getString('home.comparison.v1', ''), saved);
              }
              // At 2× the tab selector can be outside the list's cache after
              // returning from the last comparison. Scroll it back into view.
              if (find.text('Woche').evaluate().isEmpty) {
                await t.drag(
                  find.text('Gewicht & Energieaufnahme').hitTestable(),
                  const Offset(0, 650),
                );
                await settleLiveGuide(t);
              }
              await Scrollable.ensureVisible(
                t.element(find.text('Woche').first),
                alignment: 0,
              );
              await settleLiveGuide(t);
              await t.tap(
                find
                    .descendant(
                      of: find.byType(SubTabs),
                      matching: find.text('Heute'),
                    )
                    .hitTestable()
                    .first,
              );
              await settleLiveGuide(t);
              final history = find.byKey(
                const ValueKey('meal-breakfast-history'),
              );
              await Scrollable.ensureVisible(t.element(history), alignment: .5);
              await settleLiveGuide(t);
              await t.tap(history.hitTestable());
              await settleLiveGuide(t);
              expect(find.text('Zuletzt'), findsOneWidget);
              await _image(t, 'Smart Search-$name');
              app.navigator.pop();
              await settleLiveGuide(t);
              final add = find.byKey(const ValueKey('nutrition-add-meal'));
              await Scrollable.ensureVisible(t.element(add), alignment: .5);
              await settleLiveGuide(t);
              await t.tap(add.hitTestable());
              await settleLiveGuide(t);
              expect(find.byType(LogFoodSheet), findsOneWidget);
              await _image(t, 'Eintragen-$name');
              final library = find.text('Rezepte & eigene Lebensmittel');
              if (library.evaluate().isEmpty) {
                await t.dragUntilVisible(
                  library,
                  find.descendant(
                    of: find.byType(LogFoodSheet),
                    matching: find.byType(CustomScrollView),
                  ),
                  const Offset(0, -180),
                );
              }
              await Scrollable.ensureVisible(t.element(library), alignment: .5);
              await settleLiveGuide(t);
              await t.tap(library.hitTestable());
              await settleLiveGuide(t);
              expect(find.text('Neues Rezept'), findsOneWidget);
              await _image(t, 'Rezepte-$name');
              for (var j = 0; j < 2; j++) {
                app.navigator.pop();
                await settleLiveGuide(t);
              }
            }
            if (title == 'Training') {
              for (final section in ['Aktivitäten', 'Verlauf', 'Für dich']) {
                await t.tap(find.text(section).hitTestable().first);
                await settleLiveGuide(t);
                if (section != 'Für dich') await _image(t, '$section-$name');
                expect(t.takeException(), isNull);
              }
            }
          }
          await t.tap(r2Tab(0).hitTestable());
          await settleLiveGuide(t);
          final habits = find.text('GEWOHNHEITEN');
          await t.scrollUntilVisible(
            habits,
            230,
            scrollable: find.bySubtype<Scrollable>().first,
          );
          await Scrollable.ensureVisible(t.element(habits), alignment: .17);
          await settleLiveGuide(t);
          expect(find.text('Wiegen'), findsOneWidget);
          await _image(t, 'Gewohnheiten-$name');
          // Seed each capture independently of the picker exercised by the previous theme.
          await Prefs.setStringAcked('home.comparison.v1', 'recovery,strain');
          final findCompare = find.text('Werte vergleichen');
          await t.scrollUntilVisible(
            findCompare,
            300,
            scrollable: find.bySubtype<Scrollable>().first,
          );
          await Scrollable.ensureVisible(t.element(findCompare), alignment: .5);
          await settleLiveGuide(t);
          await t.tap(findCompare.hitTestable());
          await settleLiveGuide(t);
          expect(find.text('72 /100'), findsOneWidget);
          expect(find.text('9,4 /21'), findsOneWidget);
          expect(t.takeException(), isNull);
          await _image(t, 'Vergleich-$name');
          await t.tap(
            find.byKey(const ValueKey('compare-first')).hitTestable(),
          );
          await settleLiveGuide(t);
          await _image(t, 'Wertauswahl-$name');
          await t.enterText(find.byType(EditableText), 'vo2');
          await settleLiveGuide(t);
          expect(find.text('VO₂max (geschätzt)'), findsOneWidget);
          await t.tap(find.text('VO₂max (geschätzt)').hitTestable());
          await settleLiveGuide(t);
          expect(find.text('Keine Werte im Zeitraum'), findsOneWidget);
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
    'goals and history on populated tabs, pinned profile after scroll',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        locale: const Locale('de'),
        repo: _DailyReadings(history: true),
      );
      try {
        app.state.user = {
          'kcal_target': 2400,
          'protein_target': 150,
          'carbs_target': 270,
          'fat_target': 80,
        };
        await t.runAsync(() async {
          final db = await LocalDb.instance;
          await NutritionDb.put(
            db,
            FoodEntry(
              id: 'demo-porridge',
              date: todayLabel(),
              meal: 'breakfast',
              label: 'Porridge mit Beeren',
              kcal: 480,
              proteinG: 25,
              carbsG: 68,
              fatG: 12,
            ),
          );
          await NutritionDb.put(
            db,
            FoodEntry(
              id: 'demo-bowl',
              date: todayLabel(),
              meal: 'lunch',
              label: 'Reis mit Gemüse und Tofu',
              kcal: 690,
              proteinG: 41,
              carbsG: 82,
              fatG: 22,
            ),
          );
        });
        await t.tap(r2Tab(4).hitTestable());
        await settleLiveGuide(t, frames: 18);
        expect(find.text('1.230'), findsOneWidget);
        expect(find.text('66 / 150 g'), findsOneWidget);
        await _image(t, 'Ernährung-Beispiel');
        await t.tap(r2Tab(5).hitTestable());
        await settleLiveGuide(t, frames: 18);
        await t.tap(find.byKey(const ValueKey('open-health')).hitTestable());
        await settleLiveGuide(t, frames: 18);
        final charts = find.descendant(
          of: find.byType(MetricRow),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter != null,
          ),
        );
        expect(charts, findsNWidgets(2));
        await _image(t, 'Gesundheit-Beispiel');
        final bar = find.byKey(const ValueKey('root-page-heading'));
        final title = find.descendant(
          of: bar,
          matching: find.text('GESUNDHEIT'),
        );
        final avatar = find.descendant(
          of: bar,
          matching: find.bySemanticsLabel('Profil und Einstellungen'),
        );
        final initial = t.getCenter(title);
        await t.drag(find.text('Ruhepuls').first, const Offset(0, -180));
        await settleLiveGuide(t);
        expect(t.getCenter(title).dx, closeTo(195, 1));
        expect(t.getCenter(title).dy, lessThan(initial.dy));
        expect(avatar.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
