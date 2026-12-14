import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/exercise_history.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/live_set_table.dart';
import 'package:openstrap_edge/ui2/activity/personal_lift_editor.dart';
import 'package:openstrap_edge/ui2/activity/personal_lifts.dart';
import 'package:openstrap_edge/ui2/activity/strength_measure.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/charts.dart';
import 'package:openstrap_edge/ui2/screens/load_growth_review.dart';
import 'package:openstrap_edge/ui2/screens/workout_screen.dart'
    show loadSetHistory;
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;

final activity = activityByName('weight_training')!;

Future<String> createLift({bool timed = true}) async => (await PersonalLift.add(
  name: 'Side plank',
  main: MuscleArea.core,
  helpers: {MuscleArea.shoulders},
  equipment: '',
  bodyweight: timed,
  oneSide: true,
  multiJoint: false,
  timed: timed,
))!;

Finder keyed(String key) => find.byKey(ValueKey(key));

Future<void> tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

Widget frame(Widget home, String lang, double scale) => MaterialApp(
  theme: buildTheme(Brightness.light).copyWith(platform: TargetPlatform.iOS),
  locale: Locale(lang),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

LiveSetTable table(WidgetTester t) => t.widget(find.byType(LiveSetTable));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('strength_measure_test.db');
  });
  tearDownAll(LocalDb.close);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    LiveDraft.begin(activity);
    addTearDown(LiveDraft.clear);
  });

  test(
    'unit survives archive, legacy exercises keep reps and text notes',
    () async {
      final key = await createLift();
      expect(await PersonalLift.read()![key]!.toggleArchive(), isTrue);
      await Prefs.reload();
      final archived = PersonalLift.read()![key]!;
      expect(archived.timed && archived.oneSide && archived.archived, isTrue);
      final old = archived.toJson()..remove('timed');
      await Prefs.setStringAcked('gym.personal_lifts.v1', jsonEncode([old]));
      expect(PersonalLift.read()![key]!.timed, isFalse);
      expect(storedSide(key, 'left'), isNull);
      expect(storedSide('bench_press', LiftSide.left.marker), isNull);
      expect(validWorkAmount(8, 30), isFalse);
      expect(validWorkAmount(0, 0), isFalse);
      expect(validWorkAmount(0, kMaxHoldSec + 1), isFalse);
    },
  );

  test(
    'SQLite retains two sides, one weekly set and zero rep progression',
    () async {
      final key = await createLift();
      final now = DateTime.now();
      const id = 'measured-sides';
      final seconds = now.millisecondsSinceEpoch ~/ 1000;
      final db = await LocalDb.instance;
      await db.insert('sessions', {
        'id': id,
        'start_ts': seconds,
        'end_ts': seconds,
        'created_at': seconds,
        'type': 'weight_training',
        'status': 'done',
        'private': 0,
      });
      final sets = [
        for (final side in LiftSide.values)
          LoggedSet(
            key,
            0,
            loadKg: 20,
            holdSec: side == LiftSide.left ? 301 : 43,
            rpe: 8,
            note: side.marker,
            at: now,
          ),
      ];
      for (var i = 0; i < 2; i++) {
        await LocalDb.replaceStrengthSets(id, strengthSetsToRows(sets));
      }
      final stored = (await loadSetHistory())[key]!.completed;
      final log = StrengthLog(stored);
      expect(stored.map((s) => (s.side, s.holdSec, s.reps)), [
        (LiftSide.left, 301, 0),
        (LiftSide.right, 43, 0),
      ]);
      expect(log.holdSeconds, 344);
      expect(log.setCount, 1);
      expect(log.repCount, 0);
      expect(log.volumeKg, isNull);
      expect(log.topSet, isNull);
      expect(oneRepMax(stored.first), isNull);
      expect(ExerciseSession(id, now, stored).top?.holdSec, 301);
      final rows = await LocalDb.recentTrainingSets(through: now);
      expect(GrowthWeek.fromRows(rows, now).done, {
        MuscleArea.core: 1.0,
        MuscleArea.shoulders: .5,
      });
      final reps = [
        for (final row in rows) {...row, 'hold_sec': null, 'reps': 10},
      ];
      expect(reviewTrainingRows([...rows, ...reps], now), isEmpty);
      expect(
        GrowthWeek.fromRows([
          ...reps,
          {...reps.first, 'session_id': 'other'},
        ], now).done[MuscleArea.core],
        2.0,
      );
      await LocalDb.replaceStrengthSets(id, []);
      expect(await LocalDb.strengthSets(id), isEmpty);
    },
  );

  testWidgets('personal lift editor persists timed one-sided exercise at 2x', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(375, 812)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? choice;
    await t.pumpWidget(
      frame(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await Navigator.of(context).push<String>(
                  MaterialPageRoute(builder: (_) => const PersonalLiftEditor()),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
        'de',
        2,
      ),
    );
    await tap(t, find.text('Open'));
    await t.enterText(keyed('lift-name'), 'Seitstütz');
    for (final id in [
      'lift-timed',
      'lift-one-side',
      'lift-main-core',
      'lift-save',
    ]) {
      if (keyed(id).evaluate().isEmpty) {
        await t.dragUntilVisible(
          keyed(id),
          find.byType(ListView),
          const Offset(0, -240),
          maxIteration: 24,
        );
        await t.pumpAndSettle();
      }
      await tap(t, keyed(id));
    }
    await Prefs.reload();
    final lift = PersonalLift.read()![choice]!;
    expect(lift.timed && lift.oneSide, isTrue);
    expect(lift.main, MuscleArea.core);
    expect(t.takeException(), isNull);
  });

  for (final lang in ['de', 'en']) {
    final de = lang == 'de';
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '$lang ${scale}x time, warm-up, cold resume, edit and confirmed removal',
        (t) async {
          t.view
            ..physicalSize = const Size(375, 812)
            ..devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final key = await createLift();
          final writes = <List<LoggedSet>>[];
          Future<void> mount() async {
            await t.pumpWidget(
              frame(
                LiveStrength(
                  activity,
                  gymPlan: [key],
                  gymSets: 1,
                  onSets: writes.add,
                ),
                lang,
                scale,
              ),
            );
            await t.pumpAndSettle();
          }

          Future<void> resume() async {
            await t.pumpWidget(const SizedBox());
            await t.pumpAndSettle();
            LiveDraft.debugForget();
            await mount();
          }

          Future<void> logTime(int value) async {
            await tap(t, find.text(de ? 'Dauer eingeben' : 'Enter duration'));
            await t.enterText(find.byType(EditableText), '$value');
            await tap(t, find.text(de ? 'Fertig' : 'Done'));
            await tap(t, find.text(de ? 'Satz erfassen' : 'Log set'));
          }

          await mount();
          expect(table(t).draftSide, LiftSide.left);
          expect(table(t).draft!.reps, 0);
          await tap(t, keyed('add-warmup'));
          await t.enterText(keyed('warmup-seconds'), '21');
          await tap(t, find.text(de ? 'Aufwärmsatz erfassen' : 'Log warm-up'));
          expect(writes, isEmpty);
          await logTime(310);
          expect(writes.single.single.holdSec, 310);
          expect(writes.single.single.reps, 0);
          expect(writes.single.single.side, LiftSide.left);
          await resume();
          expect(table(t).draftSide, LiftSide.right);
          expect(table(t).draftHoldSec, isNull);
          expect(table(t).warmups.single.holdSec, 21);
          expect(table(t).confirmed.single.holdSec, 310);
          await tap(t, keyed('logged-set-0'));
          await t.enterText(find.byType(EditableText), '311');
          await tap(t, find.text(de ? 'Speichern' : 'Save'));
          expect(writes.last.single.holdSec, 311);
          expect(writes.last.single.side, LiftSide.left);
          await logTime(45);
          expect(writes.last.map((s) => s.holdSec), [311, 45]);
          expect(StrengthLog(writes.last).setCount, 1);
          await tap(t, find.text(de ? 'Pause überspringen' : 'Skip rest'));
          expect(table(t).draftHoldSec, 311);
          expect(find.textContaining('311 s'), findsWidgets);
          expect(find.textContaining('× 311'), findsNothing);
          Future<void> remove() async {
            await tap(t, keyed('live-exercise-options'));
            expect(keyed('options-range'), findsNothing);
            await tap(t, keyed('remove-exercise'));
          }

          final before = jsonEncode(LiveDraft.current!.data);
          await remove();
          await tap(t, keyed('cancel-remove-exercise'));
          expect(jsonEncode(LiveDraft.current!.data), before);
          expect(writes.last, hasLength(2));
          await remove();
          await tap(t, keyed('confirm-remove-exercise'));
          expect(writes.last, isEmpty);
          await resume();
          expect(find.byType(LiveSetTable), findsNothing);
          expect(LiveDraft.current!.data['exercise_plan'], isEmpty);
          expect(LiveDraft.current!.data['warmup_sets'], isEmpty);
          expect(PersonalLift.read()![key]!.archived, isFalse);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'a pair cannot unlock a two-set progression or advance a superset early',
    (t) async {
      final id = await createLift(timed: false);
      final now = DateTime.now();
      final history = [
        for (final side in LiftSide.values)
          LoggedSet(id, 12, loadKg: 50, rpe: 8, note: side.marker, at: now),
      ];
      final writes = <List<LoggedSet>>[];
      LiveDraft.current!.putAll({
        'exercise_plan': [id, 'push_up'],
        'supersets': [
          [id, 'push_up'],
        ],
      });
      await t.pumpWidget(
        frame(
          LiveStrength(
            activity,
            gymSets: 2,
            history: {id: SetHistory(completed: history)},
            onSets: writes.add,
          ),
          'en',
          1,
        ),
      );
      await t.pumpAndSettle();
      expect(table(t).draft!.load, 50);
      await tap(t, keyed('set-side-right'));
      await tap(t, find.text('Log set'));
      expect(table(t).draftSide, LiftSide.left);
      expect(table(t).draft!.load, 50);
      expect(LiveDraft.current!.data['exercise_index'], 0);
      await tap(t, find.text('Log set'));
      expect(LiveDraft.current!.data['exercise_index'], 1);
      expect(writes.last.map((s) => s.side), [LiftSide.right, LiftSide.left]);
      expect(StrengthLog(writes.last).volumeKg, 1200);
      await tap(t, find.text('Log set'));
      await tap(t, find.text('Skip rest'));
      await tap(t, keyed('live-exercise-options'));
      await tap(t, keyed('remove-exercise'));
      await tap(t, keyed('confirm-remove-exercise'));
      expect(writes.last.single.exerciseKey, 'push_up');
      expect(LiveDraft.current!.data['exercise_plan'], ['push_up']);
      expect(LiveDraft.current!.data['supersets'], isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('history shows one duration per visit for the selected side', (
    t,
  ) async {
    final id = await createLift();
    final day = DateTime(2026, 9, 3);
    await t.pumpWidget(
      frame(
        Scaffold(
          body: SingleChildScrollView(
            child: ExerciseHistory(
              sessions: {
                id: [
                  for (final i in [2, 1])
                    ExerciseSession('$i', DateTime(2026, 9, i), [
                      LoggedSet(
                        id,
                        0,
                        holdSec: 30 + i,
                        at: day,
                        note: LiftSide.left.marker,
                      ),
                      LoggedSet(
                        id,
                        0,
                        holdSec: 20 + i,
                        at: day,
                        note: LiftSide.right.marker,
                      ),
                    ]),
                ],
              },
              onRetry: () {},
            ),
          ),
        ),
        'en',
        2,
      ),
    );
    await t.pumpAndSettle();
    List<double?> bars() => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<Bars>()
        .single
        .d;
    expect(bars(), [21, 22]);
    await tap(t, keyed('history-side-left'));
    expect(bars(), [31, 32]);
    expect(find.text('Left · Bodyweight · 32 s'), findsOneWidget);
    expect(find.textContaining('reps'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
