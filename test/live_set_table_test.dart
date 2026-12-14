import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/locale_controller.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/state/units_controller.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/live_set_table.dart';
import 'package:openstrap_edge/ui2/activity/strength_increment.dart';
import 'package:openstrap_edge/ui2/activity/strength_rep_range.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget frame(Widget home, {String language = 'en'}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: home,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final activity = activityByName('weight_training')!;
  LoggedSet lift(double kg) => LoggedSet(
    'bench_press',
    12,
    loadKg: kg,
    rpe: 8,
    at: DateTime(2026, 12, 1),
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    final locale = LocaleController.seed('en')..useForPresentation();
    addTearDown(locale.dispose);
    addTearDown(LiveDraft.clear);
  });

  test(
    'irregular machine loads use decimal commas, isolate units, and preserve the progression cap',
    () async {
      const step = StrengthIncrement('bench_press', 2.5, null);
      final units = UnitsController.seed(UnitSystem.imperial);
      addTearDown(units.dispose);
      final pounds = StrengthIncrement('bench_press', 2.5, units);
      expect(await step.saveList('50 54 54 42,25\n70'), isTrue);
      expect(await pounds.saveList('80 92.5'), isTrue);
      await Prefs.reload();
      expect(step.available, [42.25, 50, 54, 70]);
      expect(step.step(51, increase: true), 54);
      expect(step.step(50, increase: false), 42.25);
      expect(step.step(70, increase: true), 70);
      expect(step.step(0, increase: true), 42.25);
      expect(step.progressionStep(52.5), 0);
      expect(step.progressionStep(70), 0);
      expect(
        units.weightValue(pounds.step(units.weightToKg('80')!, increase: true)),
        closeTo(92.5, 1e-8),
      );
      expect(pounds.parseList('75 87.25'), isNull);
      expect(const StrengthIncrement('leg_press', 5, null).available, isEmpty);
      for (final input in [
        '500.01',
        '0',
        '-1',
        '1,000',
        '10 20x',
        '1.235',
        'NaN',
      ]) {
        expect(await step.saveList(input), isFalse);
        expect(step.available, [42.25, 50, 54, 70]);
      }
      SetTarget prescribe(double kg) => nextSetTarget(
        previous: [lift(kg)],
        today: [],
        setCount: 1,
        stepKg: step.progressionStep(kg),
      );
      expect(prescribe(50).kg, 54);
      expect(prescribe(54).rule, LiftRule.repeat);
      expect(await step.saveList(''), isTrue);
      expect(step.step(50, increase: true), 52.5);
    },
  );
  for (final scale in [1.0, 2.0]) {
    testWidgets('machine load list preview, cancel and apply at ${scale}x', (
      t,
    ) async {
      t.view
        ..physicalSize = const Size(375, 812)
        ..devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(
        frame(
          LiveStrength(
            activity,
            gymPlan: const ['bench_press', 'leg_press'],
            gymSets: 2,
            history: {
              'bench_press': SetHistory(completed: [lift(50), lift(50)]),
            },
          ),
          language: 'de',
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await Scrollable.ensureVisible(t.element(f), alignment: .5);
        await t.pumpAndSettle();
        await t.tap(f.hitTestable());
        await t.pumpAndSettle();
      }

      final button = find.byKey(const ValueKey('available-weights'));
      await tap(find.byKey(const ValueKey('live-exercise-options')));
      await tap(button);
      await t.enterText(find.byType(EditableText), '50 54 70');
      await t.pump();
      expect(find.text('50 · 54 · 70 kg'), findsOneWidget);
      await tap(find.text('Abbrechen'));
      expect(find.text('52.5 kg × 8'), findsOneWidget);
      await tap(find.byKey(const ValueKey('live-exercise-options')));
      await tap(button);
      await t.enterText(find.byType(EditableText), '50 54 70');
      await t.pump();
      await tap(find.text('Übernehmen'));
      expect(find.text('54 kg × 8'), findsOneWidget);
      await tap(find.byKey(const ValueKey('live-exercise-options')));
      await tap(button);
      await t.enterText(find.byType(EditableText), '35 40 45');
      await t.pump();
      await tap(find.text('Übernehmen'));
      expect(find.text('— × 8'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  test(
    'increments are local to the lift and unit and obey load limits',
    () async {
      const metric = StrengthIncrement('bench_press', 2.5, null);
      final units = UnitsController.seed(UnitSystem.imperial);
      addTearDown(units.dispose);
      final pounds = StrengthIncrement('bench_press', 2.5, units);
      expect(metric.parse('1,25'), 1.25);
      for (final input in ['-1', '0', 'NaN', 'Infinity', '0.001', '500.01']) {
        expect(metric.parse(input), isNull);
      }
      expect(await metric.save(1.25), isTrue);
      expect(units.weightValue(pounds.kg), closeTo(5, 1e-8));
      expect(pounds.parse('1.25'), isNull);
      expect(await pounds.save(pounds.parse('2.5')!), isTrue);
      await Prefs.reload();
      expect(metric.kg, 1.25);
      expect(metric.step(499, increase: true), 500);
      expect(metric.step(0.5, increase: false), 0);
      expect(const StrengthIncrement('incline_db_press', 2, null).kg, 2);
      expect(const StrengthIncrement('plank', 0, null).parse('1'), isNull);
      var load = units.weightToKg('135')!;
      for (var i = 0; i < 10; i++) {
        load = pounds.step(load, increase: true);
      }
      expect(units.weightValue(load), closeTo(160, 1e-8));
      expect(
        units.weightValue(pounds.step(load, increase: false)),
        closeTo(157.5, 1e-8),
      );
      expect(await metric.save(metric.defaultKg), isTrue);
      expect(metric.kg, 2.5);
      expect(units.weightValue(pounds.kg), closeTo(2.5, 1e-8));
    },
  );

  test(
    'no progression on a rest day or above the existing ten percent limit',
    () {
      for (final count in [0, 1]) {
        final result = nextSetTarget(
          previous: [lift(50)],
          today: const [],
          setCount: count,
          stepKg: count == 0 ? 1.25 : 6,
        );
        expect(result.rule, LiftRule.repeat);
        expect(result.kg, 50);
      }
    },
  );

  test(
    'progression respects the selected limits and requests a fresh load for high reps',
    () {
      for (final range in RepRange.values) {
        SetTarget next(int reps, {bool easy = false}) => nextSetTarget(
          previous: [lift(50).copyWith(reps: reps)],
          today: const [],
          setCount: 1,
          stepKg: 2.5,
          range: range,
          easy: easy,
        );
        expect(next(range.max), (
          reps: range.min,
          kg: 52.5,
          rule: LiftRule.addLoad,
        ));
        expect(next(range.max - 1).rule, LiftRule.addRep);
        expect(next(range.max + 1).rule, LiftRule.repeat);
        expect(next(range.max, easy: true).kg, 50);
        if (range == RepRange.high) expect(next(6).kg, isNull);
      }
    },
  );

  testWidgets(
    'large German exercise name gets the full width under navigation',
    (t) async {
      t.view
        ..physicalSize = const Size(375, 812)
        ..devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(
        frame(
          LiveStrength(
            activity,
            gymPlan: const ['bench_press', 'leg_press'],
            gymSets: 2,
          ),
          language: 'de',
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Bankdrücken')).dy,
        greaterThanOrEqualTo(
          t.getBottomLeft(find.bySemanticsLabel('Nächste Übung')).dy,
        ),
      );
    },
  );

  testWidgets(
    'range is scoped to the lift, cancellable, and leaves manual targets untouched',
    (t) async {
      t.view
        ..physicalSize = const Size(375, 1400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final writes = <List<LoggedSet>>[];
      await t.pumpWidget(
        frame(
          LiveStrength(
            activity,
            gymPlan: const ['bench_press', 'leg_press'],
            gymSets: 2,
            onSets: writes.add,
            history: {
              'bench_press': SetHistory(completed: [lift(50), lift(50)]),
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f.hitTestable());
        await t.pumpAndSettle();
      }

      final goal = find.textContaining('working sets');
      await tap(goal);
      await tap(find.text('15–20'));
      await tap(find.text('Cancel'));
      expect(repRangeFor('bench_press'), RepRange.standard);
      await tap(goal);
      await tap(find.text('15–20'));
      await tap(find.text('Apply'));
      expect(repRangeFor('bench_press'), RepRange.high);
      expect(repRangeFor('leg_press'), RepRange.standard);
      expect(find.text('— × 15'), findsOneWidget);
      await tap(find.bySemanticsLabel('REPS up'));
      await tap(goal);
      await tap(find.text('5–8'));
      await tap(find.text('Apply'));
      expect(find.text('— × 16'), findsOneWidget);
      expect(writes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'only confirmed rows persist, using the edited increment and reported effort',
    (t) async {
      t.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      LiveDraft.begin(activity);
      final writes = <List<LoggedSet>>[];
      await t.pumpWidget(
        frame(
          LiveStrength(
            activity,
            gymPlan: const ['bench_press', 'leg_press'],
            gymSets: 3,
            onSets: writes.add,
            history: {
              'bench_press': SetHistory(
                completed: [lift(50), lift(50), lift(50)],
              ),
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      final active = find.byKey(const ValueKey('active-set'));
      final planned = find.byKey(const ValueKey('planned-set-2'));
      expect(active, findsOneWidget);
      expect(planned, findsOneWidget);
      expect(find.text('52.5 kg × 8'), findsOneWidget);
      expect(
        find.descendant(of: planned, matching: find.textContaining('kg')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('logged-set-0')), findsNothing);
      await t.tap(find.bySemanticsLabel('RPE 10'));
      await t.pump();
      Future<void> changeStep(String text) async {
        await t.tap(find.bySemanticsLabel(RegExp('^Weight increment,')));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), text);
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
      }

      await changeStep('1,25');
      expect(find.text('51.25 kg × 8'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('WEIGHT up'));
      await t.pump();
      expect(find.text('52.5 kg × 8'), findsOneWidget);
      await changeStep('1');
      expect(
        find.text('52.5 kg × 8'),
        findsOneWidget,
        reason: 'keep manual entries',
      );
      expect(writes, isEmpty);
      expect(LiveDraft.current!.data['sets'], isNull);
      await t.tap(find.text('Log set'));
      await t.pump();
      expect(writes.single.single.loadKg, 52.5);
      expect(writes.single.single.rpe, 10);
      await t.tap(find.text('Skip rest'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('logged-set-0')), findsOneWidget);
      expect(
        find.text('52.5 kg × 7'),
        findsOneWidget,
        reason: 'RPE 10 eases the next target',
      );
      expect(
        t.widget<LiveSetTable>(find.byType(LiveSetTable)).draft!.rpe,
        isNull,
      );
      expect(planned, findsOneWidget);
      await t.tap(find.byKey(const ValueKey('logged-set-0')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '11');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(writes.last.single.reps, 11);
      expect(find.text('52.5 kg × 10'), findsOneWidget);
      expect((LiveDraft.current!.data['sets'] as List), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('imperial targets and stepper share the selected plate size', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(390, 1500)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final units = UnitsController.seed(UnitSystem.imperial);
    addTearDown(units.dispose);
    final increment = StrengthIncrement('bench_press', 2.5, units);
    await increment.save(units.weightToKg('2.5')!);
    await t.pumpWidget(
      frame(
        ChangeNotifierProvider.value(
          value: units,
          child: LiveStrength(
            activity,
            gymPlan: const ['bench_press', 'leg_press'],
            gymSets: 1,
            history: {
              'bench_press': SetHistory(
                completed: [lift(units.weightToKg('100')!)],
              ),
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('102.5 lb × 8'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('WEIGHT up'));
    await t.pump();
    expect(find.text('105 lb × 8'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Next exercise'));
    await t.pumpAndSettle();
    expect(find.text('Step ±5 lb'), findsOneWidget);
    expect(find.text('— × 8'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('WEIGHT down'));
    await t.pumpAndSettle();
    expect(find.text('Choose working weight'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'German large type distinguishes bodyweight, draft and blank planned sets',
    (t) async {
      t.view
        ..physicalSize = const Size(320, 900)
        ..devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(
        frame(
          Scaffold(
            body: SingleChildScrollView(
              child: LiveSetTable(
                confirmed: [LoggedSet('push_up', 9, at: DateTime(2026, 12, 1))],
                onEdit: (_) {},
                goal: 3,
                increment: '1,25 kg',
                onIncrement: () {},
                formatLoad: (kg) => '$kg kg',
                draft: (load: null, bodyweight: false, reps: 8, rpe: null),
              ),
            ),
          ),
          language: 'de',
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('1  Erfasst'), findsOneWidget);
      expect(find.text('Körpergewicht × 9'), findsOneWidget);
      expect(find.text('2  Aktiv'), findsOneWidget);
      expect(find.text('— × 8'), findsOneWidget);
      expect(find.text('3  Geplant'), findsOneWidget);
      expect(find.text('RPE —'), findsNWidgets(3));
      expect(t.takeException(), isNull);
    },
  );
}
