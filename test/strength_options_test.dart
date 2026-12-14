import 'package:flutter/cupertino.dart' show CupertinoSwitch, CupertinoTextField;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/state/units_controller.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/live_set_table.dart';
import 'package:openstrap_edge/ui2/activity/saved_workouts.dart';
import 'package:openstrap_edge/ui2/activity/strength_increment.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bench = 'bench_press';
const leg = 'leg_press';
const machine = StrengthIncrement(bench, 2.5, null);
final activity = activityByName('weight_training')!;

Finder keyed(String key) => find.byKey(ValueKey(key));

Future<void> tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

Future<void> mount(WidgetTester t, List<List<LoggedSet>> writes, {
  bool guided = true,
  String lang = 'de',
  double scale = 1,
}) async {
  t.view
    ..physicalSize = const Size(375, 812)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final previous = LoggedSet(bench, 12, loadKg: 50, rpe: 8, at: DateTime(2026, 1, 1));
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light).copyWith(platform: TargetPlatform.iOS),
    locale: Locale(lang),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: LiveStrength(
      activity,
      gymPlan: const [bench, leg],
      gymSets: guided ? 2 : null,
      history: {bench: SetHistory(previous: previous, completed: [previous, previous])},
      onSets: writes.add,
    ),
  ));
  await t.pumpAndSettle();
}

LiveSetTable table(WidgetTester t) =>
    t.widget<LiveSetTable>(find.byType(LiveSetTable));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    LiveDraft.begin(activity);
    addTearDown(LiveDraft.clear);
  });

  for (final guided in [true, false]) {
    testWidgets('save a reviewed plan from the live screen, guided=$guided', (t) async {
      final draft = LiveDraft.current!;
      final writes = <List<LoggedSet>>[];
      await mount(t, writes, guided: guided, lang: 'en');
      await tap(t, keyed('live-exercise-list'));
      await tap(t, keyed('live-save-template'));
      expect(find.textContaining('one set.'), guided ? findsNothing : findsOneWidget);
      await t.enterText(find.byType(CupertinoTextField), 'Session');
      expect(WorkoutLibrary.read()!.entries, isEmpty);
      await tap(t, find.text('Save template'));
      final item = WorkoutLibrary.read()!.entries.single;
      expect(item.targets.keys, [bench, leg]);
      expect(item.targets.values, guided ? [2, 2] : [1, 1]);
      expect(item.day, isNull);
      expect(LiveDraft.current, same(draft));
      expect(writes, isEmpty);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('exercise list preserves work, rest and the active draft', (t) async {
    final writes = <List<LoggedSet>>[];
    await mount(t, writes);
    await tap(t, find.text('Satz erfassen'));
    expect(keyed('live-exercise-list'), findsNothing);
    expect(writes.single.single.exerciseKey, bench);
    await tap(t, find.text('Pause überspringen'));
    await tap(t, find.bySemanticsLabel('WIEDERHOLUNGEN erhöhen'));
    final reps = table(t).draft!.reps;
    await tap(t, keyed('live-exercise-list'));
    expect(find.textContaining('Sätze · 1 / 2'), findsOneWidget);
    await tap(t, keyed('jump-$bench'));
    expect(table(t).draft!.reps, reps);
    await tap(t, keyed('live-exercise-list'));
    await tap(t, keyed('jump-$leg'));
    expect(LiveDraft.current!.data['exercise_index'], 1);
    expect(writes.single.single.exerciseKey, bench);
    expect(table(t).confirmed, isEmpty);
  });

  test('profiles retain kg and lb separately and preserve legacy equipment', () async {
    final units = UnitsController.seed(UnitSystem.imperial);
    addTearDown(units.dispose);
    final lb = StrengthIncrement(bench, 2.5, units);
    expect(await machine.save(1.25), isTrue);
    expect(await machine.saveList('50 51,25'), isTrue);
    expect(await machine.selectProfile('A', create: true), isTrue);
    expect(machine.available, isEmpty);
    expect(machine.kg, 2.5);
    expect(await machine.save(2), isTrue);
    expect(await machine.saveList('47 50 53'), isTrue);
    expect(lb.profile, 'A');
    expect(lb.available, isEmpty);
    expect(await lb.saveList('95 100 102.5'), isTrue);
    expect(await lb.save(lb.parse('2.5')!), isTrue);
    expect(await machine.selectProfile('B', create: true), isTrue);
    expect(await machine.saveList('40 50 60'), isTrue);
    expect(machine.progressionStep(50), 10);
    expect(await machine.selectProfile('A'), isTrue);
    await Prefs.reload();
    expect(machine.profile, 'A');
    expect(machine.kg, 2);
    expect(machine.progressionStep(50), 3);
    expect(machine.progressionStep(51), 0);
    expect(units.weightValue(lb.kg), closeTo(2.5, 1e-8));
    expect(lb.available.map(units.weightValue).last, closeTo(102.5, 1e-8));
    expect(const StrengthIncrement(leg, 5, null).profiles, isEmpty);
    for (final name in ['', 'a', 'Default', 'Standard', ' ', 'A\nB']) {
      expect(await machine.selectProfile(name, create: true), isFalse);
    }
    expect(await machine.selectProfile('missing'), isFalse);
    expect(machine.profile, 'A');
    expect(await machine.selectProfile(''), isTrue);
    expect(machine.available, [50, 51.25]);
    expect(machine.kg, 1.25);
    expect(Prefs.getString('workout.load_list.kg.bench_press', ''), '50.00 51.25');
  });

  test('invalid equipment data does not supply loads', () {
    for (final value in ['{', '[]', '{"active":"X","profiles":{"X":1}}',
      '{"active":"X","profiles":{"X":{"kgStep":"7","kgList":1}}}']) {
      Prefs.setString('workout.equipment.bench_press', value);
      expect(machine.kg, machine.defaultKg);
      expect(machine.available, isEmpty);
    }
  });

  test('ranges mix with individual weights and require an exact last step', () async {
    final units = UnitsController.seed(UnitSystem.imperial);
    addTearDown(units.dispose);
    final lb = StrengthIncrement(bench, 2.5, units);
    expect(await machine.saveList('10 5–10/2,5 12'), isTrue);
    expect(machine.available, [5, 7.5, 10, 12]);
    expect(await lb.saveList('10-11/0.5'), isTrue);
    expect(lb.available, hasLength(3));
    expect(units.weightValue(lb.available[1]), closeTo(10.5, 1e-8));
    expect(lb.parseList('10-11/0.25'), isNull);
    for (final input in ['1-4/0', '1-500/0.01', '2-7/2', '7-5/1', '5-501/1']) {
      expect(await machine.saveList(input), isFalse);
    }
    expect(machine.available, [5, 7.5, 10, 12]);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('warm-ups stay out of work and superset progress at ${scale}x', (t) async {
      final writes = <List<LoggedSet>>[];
      LiveDraft.current!.putAll({
        'exercise_plan': [bench, leg],
        'supersets': [[bench, leg]],
      });
      await mount(t, writes, scale: scale);
      await tap(t, keyed('edit-set-goal'));
      await t.enterText(keyed('work-set-count'), '7');
      await tap(t, find.text('Übernehmen'));
      expect(table(t).goal, 7);
      expect(table(t).draft!.load, 50);
      await tap(t, find.bySemanticsLabel('RPE 9'));
      final work = table(t).draft;
      await tap(t, keyed('add-warmup'));
      await t.enterText(keyed('warmup-weight'), '17,5');
      await t.enterText(keyed('warmup-reps'), '6');
      await tap(t, find.text('Aufwärmsatz erfassen'));
      expect(writes, isEmpty);
      expect(table(t).draft, work);
      expect(table(t).warmups.single.loadKg, 17.5);
      expect(table(t).confirmed, isEmpty);
      expect(LiveDraft.current!.data['exercise_index'], 0);
      expect(LiveDraft.current!.data['strength_rest_until'], isNull);
      expect(LiveDraft.current!.data['sets'], isNull);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      LiveDraft.debugForget();
      await mount(t, writes, scale: scale);
      expect(table(t).goal, 7);
      expect(table(t).warmups.single.reps, 6);
      expect(table(t).draft!.load, 50);
      expect(table(t).draft!.rpe, isNull);
      await tap(t, keyed('warmup-set-0'));
      await tap(t, find.byType(CupertinoSwitch));
      await tap(t, find.text('Speichern'));
      expect(table(t).warmups.single.loadKg, isNull);
      expect(writes, isEmpty);
      await tap(t, find.text('Satz erfassen'));
      expect(writes.single.single.loadKg, 50);
      expect(writes.single.single.restSec, isNull);
      expect(StrengthLog(writes.single).volumeKg, 600);
      expect(table(t).goal, 2);
      expect(table(t).warmups, isEmpty);
      expect(LiveDraft.current!.data['exercise_index'], 1);
      expect(find.text('Pause überspringen'), findsNothing);
      await tap(t, find.bySemanticsLabel('Vorherige Übung'));
      await tap(t, keyed('warmup-set-0'));
      await tap(t, find.text('Aufwärmsatz löschen'));
      expect(table(t).warmups, isEmpty);
      expect(table(t).confirmed.single.loadKg, 50);
      expect(writes, hasLength(1));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('free goals validate, cancel, reset and advance after completed work', (t) async {
    final writes = <List<LoggedSet>>[];
    await mount(t, writes, guided: false, lang: 'en');
    expect(table(t).goal, isNull);
    Future<void> change(String value) async {
      await tap(t, keyed('edit-set-goal'));
      await t.enterText(keyed('work-set-count'), value);
      await tap(t, find.text('Apply'));
    }
    await change('0');
    expect(find.text('Enter a number from 1 to 99.'), findsOneWidget);
    await tap(t, find.text('Cancel'));
    expect(table(t).goal, isNull);
    await change('3');
    expect(table(t).goal, 3);
    await tap(t, keyed('edit-set-goal'));
    await tap(t, find.text('Reset set goal'));
    expect(table(t).goal, isNull);
    await change('1');
    await tap(t, find.text('Log set'));
    expect(writes.single.single.exerciseKey, bench);
    await tap(t, find.text('Skip rest'));
    expect(table(t).goal, isNull);
    expect(LiveDraft.current!.data['exercise_index'], 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('changing equipment updates suggestions without logging work', (t) async {
    final writes = <List<LoggedSet>>[];
    await mount(t, writes, scale: 2);
    expect(table(t).draft!.load, 52.5);
    await tap(t, find.bySemanticsLabel('WIEDERHOLUNGEN erhöhen'));
    expect(table(t).draft!.reps, 9);
    await tap(t, keyed('live-exercise-options'));
    await tap(t, keyed('equipment-profile'));
    await t.enterText(keyed('equipment-name'), 'Studio');
    await tap(t, find.text('Gerät hinzufügen'));
    expect(machine.profile, 'Studio');
    await tap(t, keyed('live-exercise-options'));
    await tap(t, keyed('available-weights'));
    await t.enterText(find.byType(EditableText), '25 35 45');
    await t.pump();
    expect(find.text('25 · 35 · 45 kg'), findsOneWidget);
    await tap(t, find.text('Übernehmen'));
    expect(table(t).draft!.load, isNull);
    expect(table(t).draft!.reps, 9);
    await tap(t, keyed('live-exercise-options'));
    await tap(t, keyed('equipment-profile'));
    await tap(t, keyed('equipment-'));
    expect(table(t).draft!.load, 52.5);
    await tap(t, keyed('live-exercise-options'));
    await tap(t, keyed('equipment-profile'));
    await tap(t, keyed('equipment-Studio'));
    expect(table(t).draft!.load, isNull);
    expect(machine.available, [25, 35, 45]);
    expect(writes, isEmpty);
    expect(t.takeException(), isNull);
  });
}
