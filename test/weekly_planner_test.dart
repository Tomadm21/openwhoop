import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/strength_week_plan.dart';
import 'package:openstrap_edge/ui2/screens/mobility_routine.dart';
import 'package:openstrap_edge/ui2/screens/weekly_overview.dart';
import 'package:openstrap_edge/ui2/screens/weekly_schedule.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('weekly_planner_test.db');
  });
  tearDownAll(LocalDb.close);

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'move by tap or drag previews and protects rest days at $scale',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () => openWeeklyOverview(c),
                child: const Text('Open'),
              ),
            ),
          ),
          locale: const Locale('de'),
          textScale: scale,
          size: const Size(375, 812),
        );
        try {
          await Prefs.reload();
          StrengthWeekPlan.setFrequency(2);
          final plan = StrengthWeekPlan(2);
          expect(await plan.save({1, 3}), isTrue);
          expect(
            await WeeklySchedule.load()!.save(
              after: (
                activity: WeekActivity.rest,
                weekday: 4,
                minutes: null,
                place: null,
              ),
              fixed: plan.weekdays,
            ),
            isTrue,
          );
          await t.tap(find.text('Open'));
          await settleLiveGuide(t, frames: 18);
          await _tap(t, find.text('Einheiten verschieben'));
          await _tap(t, _key('move-strength-1'));
          expect(t.widget<Pressable>(_key('move-to-4')).onTap, isNull);
          expect(t.widget<Pressable>(_key('move-to-3')).onTap, isNull);
          await _tap(t, _key('move-to-2'));
          expect(plan.weekdays, {1, 3});
          await _tap(t, _key('move-cancel'));
          expect(plan.weekdays, {1, 3});
          await _tap(t, find.text('Einheiten verschieben'));
          final source = _key('move-strength-1');
          await Scrollable.ensureVisible(t.element(source), alignment: .3);
          await t.pumpAndSettle();
          final gesture = await t.startGesture(t.getCenter(source));
          await t.pump(const Duration(milliseconds: 650));
          await gesture.moveTo(t.getCenter(_key('move-to-2')));
          await t.pump();
          await gesture.up();
          await t.pumpAndSettle();
          expect(find.textContaining('→'), findsWidgets);
          expect(plan.weekdays, {1, 3});
          await _tap(t, _key('move-apply'));
          expect(plan.weekdays, {2, 3});
          await _tap(t, find.text('Einheiten verschieben'));
          await _tap(t, _key('move-rest-4'));
          await _tap(t, _key('move-to-5'));
          await _tap(t, _key('move-apply'));
          await Prefs.reload();
          expect(
            WeeklySchedule.load()!.onDay(5).single.activity,
            WeekActivity.rest,
          );
          expect(WeeklySchedule.load()!.onDay(4), isEmpty);
          expect(plan.weekdays, {2, 3});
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
    'DE 2x weekly plan previews, moves, opens the selected routine and leaves last week alone',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => openWeeklyOverview(context),
              child: const Text('Open'),
            ),
          ),
        ),
        locale: const Locale('de'),
        textScale: 2,
        size: const Size(375, 812),
      );
      try {
        await Prefs.reload();
        StrengthWeekPlan.setFrequency(6);
        expect(await StrengthWeekPlan(6).save({1, 2, 3, 4, 5, 6}), isTrue);
        await t.tap(find.text('Open'));
        await settleLiveGuide(t, frames: 18);
        expect(find.text('0 / 6'), findsOneWidget);
        final add = _key('week-session-add');
        final save = _key('week-session-save');
        await _tap(t, _key('week-day-0'));
        await _tap(t, add);
        await _tap(t, find.text('Ruhetag'));
        expect(t.widget<BigButton>(save).onTap, isNull);
        await _tap(t, find.text('Mobility'));
        await _tap(t, _key('week-duration-10'));
        await _tap(t, find.text('Studio'));
        expect(
          find.text('Montag · Mobility · 10 min · Studio'),
          findsOneWidget,
        );
        expect(WeeklySchedule.load()!.entries, isEmpty);
        await _tap(t, save);
        expect(WeeklySchedule.load()!.onDay(1).single.minutes, 10);
        await _tap(t, find.text('Mobility'));
        await _tap(t, _key('week-move-7'));
        await _tap(t, find.text('Abbrechen'));
        expect(WeeklySchedule.load()!.onDay(7), isEmpty);
        await _tap(t, find.text('Mobility'));
        await _tap(t, _key('week-move-7'));
        await _tap(t, save);
        await Prefs.reload();
        expect(WeeklySchedule.load()!.onDay(1), isEmpty);
        expect(WeeklySchedule.load()!.onDay(7).single.place, WeekPlace.gym);
        expect(find.text('JEDEN SONNTAG'), findsOneWidget);
        await _tap(t, _key('week-mobility'));
        expect(
          t.widget<MobilityRoutine>(find.byType(MobilityRoutine)).minutes,
          10,
        );
        expect(find.text('2 Runden'), findsOneWidget);
        app.navigator.pop();
        await settleLiveGuide(t, frames: 18);
        await _tap(t, find.text('Vorwoche'));
        await settleLiveGuide(t, frames: 18);
        expect(find.text('TAGESMITTEL'), findsOneWidget);
        expect(add, findsNothing);
        expect(_key('week-mobility'), findsNothing);
        expect(find.text('Mobility'), findsNothing);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'DE 2x mobility self-check adapts duration after confirmation only',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(375, 812);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const MobilityRoutine(minutes: 10),
        ),
      );
      await t.pumpAndSettle();
      await _tap(t, _key('mobility-check'));
      for (var i = 0; i < 5; i++) {
        await _tap(t, _key('check-skip'));
      }
      expect(_key('check-apply'), findsNothing);
      expect(_key('mobility-toggle'), findsNothing);
      await _tap(t, find.text('Abbrechen'));
      expect(find.text('10 min'), findsOneWidget);
      await _tap(t, _key('mobility-check'));
      for (final a in [
        'limited',
        'comfortable',
        'skip',
        'skip',
        'comfortable',
      ]) {
        await _tap(t, _key('check-$a'));
      }
      await _tap(t, _key('check-apply'));
      expect(find.text('4 min'), findsOneWidget);
      expect(find.text('1. Brustkorb drehen'), findsOneWidget);
      await _tap(t, _key('mobility-toggle'));
      expect(find.text('Übung 1 / 4 · Brustkorb drehen'), findsOneWidget);
      await t.pump(const Duration(minutes: 3));
      expect(find.text('Übung 4 / 4 · Fußgelenke bewegen'), findsOneWidget);
      await t.pump(const Duration(minutes: 1));
      expect(find.text('Kein Training gespeichert.'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'EN guided timer advances, stays paused after interruption and ends without a workout',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MobilityRoutine(),
        ),
      );
      await t.pumpAndSettle();
      final toggle = _key('mobility-toggle');
      await _tap(t, toggle);
      expect(find.text('Move 1 / 5 · Shoulder rolls'), findsOneWidget);
      await t.pump(const Duration(seconds: 60));
      expect(find.text('Move 2 / 5 · Upper body turns'), findsOneWidget);
      await _tap(t, toggle);
      await t.pump(const Duration(minutes: 2));
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Move 2 / 5 · Upper body turns'), findsOneWidget);
      await _tap(t, _key('mobility-skip'));
      expect(find.text('Move 3 / 5 · Side bends'), findsOneWidget);
      await _tap(t, toggle);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(minutes: 4));
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Move 3 / 5 · Side bends'), findsOneWidget);
      await _tap(t, toggle);
      await t.pump(const Duration(minutes: 3));
      expect(find.text('Routine ended'), findsOneWidget);
      expect(find.text('No workout saved.'), findsOneWidget);
      expect(toggle, findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
