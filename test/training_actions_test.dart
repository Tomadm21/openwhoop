import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_cycle_page.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/picker.dart';
import 'package:openstrap_edge/ui2/activity/setup.dart';
import 'package:openstrap_edge/ui2/activity/strength_agenda.dart';
import 'package:openstrap_edge/ui2/activity/strength_week_plan.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/screens/log_workout.dart';
import 'package:openstrap_edge/ui2/screens/workout_screen.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';
import 'support/bundled_fonts.dart';
import 'strength_options_test.dart' show keyed, tap;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('training_actions_test.db');
  });
  tearDownAll(LocalDb.close);
  final ios = TargetPlatformVariant.only;
  testWidgets(
    'explicit rest day opens a preview without logging a workout',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        locale: const Locale('de'),
        home: const Scaffold(body: WorkoutScreen()),
      );
      try {
        expect(find.text('Ruhetag'), findsNothing);
        final before = Prefs.getString('week.sessions.v1', '[]');
        await Prefs.setStringAcked(
          'week.sessions.v1',
          '[{"activity":"rest","weekday":${DateTime.now().weekday}}]',
        );
        app.state.bumpInsights();
        await settleLiveGuide(t, frames: 22);
        expect(find.text('Ruhetag'), findsOneWidget);
        await tap(t, find.text('Zum nächsten Training'));
        expect(find.byType(ActivitySetup), findsOneWidget);
        expect(LiveDraft.current, isNull);
        await Prefs.setStringAcked('week.sessions.v1', before);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: ios(TargetPlatform.iOS),
  );
  testWidgets(
    'calendar and shortcuts open distinct destinations without starting',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        home: const Scaffold(body: WorkoutScreen()),
        locale: const Locale('de'),
      );
      try {
        Future<void> check(Finder f, Finder destination) async {
          await t.ensureVisible(f);
          await settleLiveGuide(t);
          await t.tap(f.hitTestable());
          await settleLiveGuide(t, frames: 18);
          expect(destination, findsWidgets);
          expect(LiveDraft.current, isNull);
          app.navigatorKey.currentState!.pop();
          await settleLiveGuide(t, frames: 14);
        }

        final i = DateTime.now().weekday % 7;
        await check(
          keyed('training-day-$i'),
          find.ancestor(
            of: keyed('week-day-$i'),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected == true,
            ),
          ),
        );
        await check(
          keyed('training-preview-leg_press'),
          find.text('Ausgangsposition'),
        );
        await check(keyed('training-optimize'), find.byType(GrowthCyclePage));
        await check(find.text('Aktivität wählen'), find.byType(ActivityPicker));
        await check(
          find.text('Gespeicherte Einheiten'),
          find.text('Neue Vorlage'),
        );
        await check(keyed('training-log-past'), find.byType(LogWorkout));
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: ios(TargetPlatform.iOS),
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'training pause is explicit, reversible and respected by setup at $scale',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          locale: Locale(scale == 2 ? 'de' : 'en'),
          textScale: scale,
          home: const Scaffold(body: WorkoutScreen()),
        );
        try {
          final original = Prefs.getString('gym.cycle.v1', '');
          await tap(t, keyed('training-status'));
          await tap(t, keyed('training-status-vacation'));
          await tap(t, keyed('training-status-cancel'));
          expect(StrengthWeekPlan.status, TrainingStatus.active);
          expect(keyed('training-preview-leg_press'), findsOneWidget);
          await tap(t, keyed('training-status'));
          final option = scale == 2
              ? TrainingStatus.sick
              : TrainingStatus.vacation;
          await tap(t, keyed('training-status-${option.name}'));
          expect(StrengthWeekPlan.paused, isFalse);
          await tap(t, keyed('training-status-apply'));
          expect(StrengthWeekPlan.status, option);
          expect(keyed('training-preview-leg_press'), findsNothing);
          expect(keyed('training-session'), findsNothing);
          app.navigatorKey.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => ActivitySetup(
                activityByName('weight_training')!,
                openGuided: true,
                host: const ActivityHost(),
              ),
            ),
          );
          await settleLiveGuide(t, frames: 18);
          expect(find.byType(StrengthAgenda), findsNothing);
          await tap(t, keyed('setup-training-status'));
          await tap(t, keyed('training-status-active'));
          await tap(t, keyed('training-status-apply'));
          expect(find.byType(StrengthAgenda), findsOneWidget);
          app.navigatorKey.currentState!.pop();
          await settleLiveGuide(t, frames: 18);
          expect(keyed('training-preview-leg_press'), findsOneWidget);
          expect(Prefs.getString('gym.cycle.v1', ''), original);
          expect(LiveDraft.current, isNull);
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
      variant: ios(TargetPlatform.iOS),
    );

    testWidgets(
      'session edits, reset, start and jumping without logging at $scale',
      (t) async {
        final sets = <List<LoggedSet>>[];
        var starts = 0;
        final app = await pumpLiveGuideApp(
          t,
          locale: const Locale('de'),
          textScale: scale,
          home: ActivitySetup(
            activityByName('weight_training')!,
            openGuided: true,
            host: ActivityHost(
              loadReview: scale == 1
                  ? null
                  : () async => const GrowthReview(
                      lifts: {},
                      energy: NutrientMean(null, 0, 0),
                      protein: NutrientMean(null, 0, 0),
                      week: GrowthWeek(0, 7, 0, {}),
                      soreness: MuscleSoreness(scores: {MuscleArea.quads: 7}),
                    ),
              onStart: (a) async {
                starts++;
                return true;
              },
              onSets: sets.add,
            ),
          ),
        );
        try {
          Map<String, int> targets() =>
              t.widget<StrengthAgenda>(find.byType(StrengthAgenda)).targets;
          final base = targets();
          expect(base['leg_press'], scale == 1 ? 3 : 2);
          final program = Prefs.getString('gym.cycle.v1', '');
          Future<void> pick(String key, String name) async {
            await tap(t, keyed(key));
            await t.enterText(find.byType(EditableText), name);
            await t.pumpAndSettle();
            await tap(t, find.text(name).last);
          }

          if (scale == 1) {
            await pick('swap-leg_press', 'Bankdrücken');
            expect(targets(), base);
            expect(
              find.text('Diese Übung ist bereits im Plan.'),
              findsOneWidget,
            );
            await t.pump(const Duration(seconds: 5));
            await t.pumpAndSettle();
          }
          await pick('swap-leg_press', 'Kniebeuge');
          expect(targets().keys.first, 'back_squat');
          expect(targets()['back_squat'], base['leg_press']);
          await tap(t, keyed('reset-session-edits'));
          expect(targets(), base);
          await pick('swap-leg_press', 'Kniebeuge');
          await pick('add-session-exercise', 'Fliegende am Kabelzug');
          final preview = targets();
          expect(preview.keys, [
            'back_squat',
            ...base.keys.skip(1),
            'cable_fly',
          ]);
          expect(preview['cable_fly'], 1);
          expect(starts, 0);
          expect(LiveDraft.current, isNull);
          await t.tap(find.text('Training starten').hitTestable());
          await t.pumpAndSettle();
          expect(starts, 1);
          expect(LiveDraft.current!.data['gym_targets'], preview);
          expect(
            LiveDraft.current!.data['exercise_plan'],
            preview.keys.toList(),
          );
          final live = t.widget<LiveStrength>(find.byType(LiveStrength));
          expect(live.gymPlan, preview.keys.toList());
          expect(live.gymTargets, preview);
          await tap(t, keyed('live-exercise-list'));
          await tap(t, keyed('jump-cable_fly'));
          expect(LiveDraft.current!.data['exercise_index'], preview.length - 1);
          expect(
            LiveDraft.current!.data['exercise_plan'],
            preview.keys.toList(),
          );
          expect(Prefs.getString('gym.cycle.v1', ''), program);
          expect(sets, isEmpty);
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          LiveDraft.clear();
          app.dispose();
        }
      },
      variant: ios(TargetPlatform.iOS),
    );
  }
}
