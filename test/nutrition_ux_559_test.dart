// #559: the Nutrition tab, made easier to use — search over everything ever
// logged, a meal time that can be set after the fact, entries that can be
// edited rather than only deleted, and today's protein against its target.

import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'support/live_guide_harness.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/screens/load_growth_review.dart';
import 'package:openstrap_edge/ui2/screens/workout_screen.dart' show activityHost;
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/off_lookup.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/clock_format.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart'
    show OsTextField;
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

class _FoodDayRepo extends GuideFakeRepo {
  @override
  Future<Map<String, JournalMetricValue>> getJournalMetrics(String date) async => {};
}

FoodEntry _e(String id, String label,
        {String? date, double? kcal, double? protein, int? at}) =>
    FoodEntry(
      id: id,
      date: date ?? todayLabel(),
      meal: 'lunch',
      label: label,
      atTs: at,
      kcal: kcal,
      proteinG: protein,
      sodiumMg: 400,
      note: 'kept',
    );

/// Real sqflite work runs on another isolate, so fake-async pumping alone
/// never sees it finish.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pump(WidgetTester t, Widget body, {AppState? app}) async {
  t.view.physicalSize = const Size(390 * 3, 2400 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  Widget home = Scaffold(body: body);
  if (app != null) {
    home = ChangeNotifierProvider<AppState>.value(value: app, child: home);
  }
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
    home: home,
  ));
  await _settle(t);
}

Finder _field(String upperLabel) => find.descendant(
      of: find.widgetWithText(OsTextField, upperLabel),
      matching: find.byType(TextField),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;

  late Directory databaseDir;
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    databaseDir = await Directory.systemTemp.createTemp('nutrition-ux-');
    await databaseFactory.setDatabasesPath(databaseDir.path);
  });
  tearDownAll(() => databaseDir.delete(recursive: true));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ClockFormatController.seed(ClockFormat.h24);
    await LocalDb.close();
    LocalDb.dbName = 'nutrition_ux_559_test.db';
    await databaseFactory.deleteDatabase(
        p.join(await databaseFactory.getDatabasesPath(), LocalDb.dbName));
    db = await LocalDb.instance;
  });
  tearDown(() async {
    ClockFormatController.debugReset();
    await LocalDb.close();
  });

  test('adding energy preserves the current row and detects conflicting corrections', () async {
    await NutritionDb.put(db, _e('soup', 'Soup', at: 12347, protein: 1.234));
    await db.update('food_entry', {'note': 'Changed after opening'}, where: 'id = ?', whereArgs: ['soup']);
    final entry = await NutritionDb.addMissingEnergy(db, 'soup', 0);
    expect((entry.kcal, entry.atTs, entry.proteinG, entry.note),
        (0.0, 12347, 1.234, 'Changed after opening'));
    expect((await NutritionDb.addMissingEnergy(db, 'soup', 0)).id, 'soup');
    await expectLater(NutritionDb.addMissingEnergy(db, 'soup', 25), throwsStateError);
    await NutritionDb.delete(db, 'soup');
    await expectLater(NutritionDb.addMissingEnergy(db, 'soup', 0), throwsStateError);
  });

  test('regional soreness saves, corrects and clears independently of other journal values', () async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.repo = LocalRepositoryImpl(getProfileMap: () => {});
    final host = activityHost(app);
    final today = todayLabel();
    await db.insert('journal_metric', {'date':today,'field':'soreness','value':5,'updated_at':1});
    await Future.wait([
      host.saveSoreness!(today,{MuscleArea.chest:9}),
      host.saveSoreness!(today,{MuscleArea.quads:3}),
    ]);
    await host.saveSoreness!(today,{MuscleArea.chest:7});
    final review = await host.loadReview!();
    expect(review.soreness.scores,{MuscleArea.chest:7,MuscleArea.quads:3});
    expect(review.journalFeeling,isNull);
    await host.saveSoreness!(today,{MuscleArea.chest:null,MuscleArea.quads:null});
    expect((await host.loadReview!()).soreness.scores,isEmpty);
    expect((await LocalDb.journalMetricsForDay(today))['soreness']?.value,5);
  });
  test('coaching joins actual sessions, nutrition targets, weight and the current journal', () async {
    final now = DateTime.now();
    for (var back = 1; back <= 22; back++) {
      final time = DateTime(now.year, now.month, now.day - back, 19);
      final date = dayLabelOf(time);
      final sec = time.millisecondsSinceEpoch ~/ 1000;
      await NutritionDb.put(db, _e('f$back', 'Day total', date: date, kcal: 2500, protein: 100, at: sec));
      await db.insert('journal_metric', {'date':date, 'field':'weight_kg', 'value':80, 'updated_at':sec});
      if (back % 7 == 1) {
        await LocalDb.putSession({'id':date, 'start_ts':sec-1800, 'end_ts':sec,
          'status':'done', 'type':'weight_training', 'created_at':sec});
        await LocalDb.saveStrengthSets(date, [
          for(var n = 1; n <= 3; n++)
            {'exercise_key':'bench_press', 'reps':10, 'rpe':8, 'load_kg':50.0, 'set_index':n, 'at_ts':sec-60*n},
        ]);
      }
    }
    await NutritionDb.put(db, _e('today', 'Partial', kcal: 800, protein: 20));
    await db.insert('journal_metric', {'date':todayLabel(), 'field':'soreness', 'value':5, 'updated_at':now.millisecondsSinceEpoch ~/ 1000});
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.user = {'age':30, 'weight_kg':80, 'growth_goals':true};
    final coach = await loadGrowthReview(app);
    expect(coach.lifts['bench_press']!.trend, LiftTrend.level);
    expect(coach.journalFeeling, DayFeeling.tired);
    expect((coach.energy.value, coach.energy.days, coach.protein.value), (2500, 7, 100));
    expect((coach.kcalGoal, coach.trendAdjustment, coach.proteinGoal), (2600, 100, 128));
    expect(coach.advice(gymA,GymFocus.balanced,3,null).move, CoachMove.lighter);
    expect(coach.advice(gymA,GymFocus.balanced,3,DayFeeling.recovered).move, CoachMove.nutrition);
  });

  test('update rewrites in place: same id, created_at kept, totals follow',
      () async {
    await NutritionDb.put(db, _e('f1', 'Chocolate', kcal: 100, protein: 2));
    final created = (await db.query('food_entry')).single['created_at'];
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await NutritionDb.update(db, _e('f1', 'Chocolate', kcal: 500, protein: 8));
    final rows = await db.query('food_entry');
    expect(rows, hasLength(1));
    expect(rows.single['created_at'], created);
    final day = rollupDay(todayLabel(),
        await NutritionDb.entriesForDay(db, todayLabel()),
        today: todayLabel());
    expect(day.kcal.value, 500);
    expect(day.protein.value, 8);
  });

  test('recent(query) searches the whole history, not the last five',
      () async {
    for (var i = 0; i < 8; i++) {
      await NutritionDb.put(db, _e('f$i', 'Food $i', kcal: 10));
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
    expect((await NutritionDb.recent(db, limit: 5)).map((e) => e.label),
        isNot(contains('Food 0')));
    expect((await NutritionDb.recent(db, query: 'food 0')).single.label,
        'Food 0');
  });

  test('recent(query) reads % and _ as text, not wildcards', () async {
    await NutritionDb.put(db, _e('a', 'Milk 50% less fat', kcal: 10));
    await NutritionDb.put(db, _e('b', 'Milk 500 ml', kcal: 10));
    await NutritionDb.put(db, _e('c', 'a_b bar', kcal: 10));
    await NutritionDb.put(db, _e('d', 'axb bar', kcal: 10));
    expect((await NutritionDb.recent(db, query: '50%')).single.label,
        'Milk 50% less fat');
    expect((await NutritionDb.recent(db, query: 'a_b')).single.label,
        'a_b bar');
  });

  testWidgets('the log sheet searches past foods', (t) async {
    await t.runAsync(() async {
      for (var i = 0; i < 8; i++) {
        await NutritionDb.put(db, _e('f$i', 'Food $i', kcal: 10));
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      await NutritionDb.put(db, _e('fz', 'Oat porridge', kcal: 300));
    });
    await _pump(t, const LogFoodSheet());
    await t.tap(find.text('Again'));
    await t.pumpAndSettle();
    expect(find.text('Food 0'), findsNothing, reason: 'only five by default');
    await t.enterText(_field('SEARCH YOUR FOODS'), 'Food 0');
    await _settle(t);
    expect(find.widgetWithText(FoodRow, 'Food 0'), findsOneWidget);
    expect(find.text('Oat porridge'), findsNothing);
    await t.enterText(_field('SEARCH YOUR FOODS'), 'zzz');
    await _settle(t);
    expect(find.text('Nothing you have logged matches that.'), findsOneWidget);
  });

  testWidgets('empty Today has one entry and directly accepts a protein-only food on iPhone', (t) async {
    final app = await pumpLiveGuideApp(t, home: const Scaffold(body: NutritionScreen()),
        repo: LocalRepositoryImpl(getProfileMap: () => {}), locale: const Locale('de'), textScale: 1.3, size: const Size(375, 812));
    try {
      await setOffLookupAllowed(false);
      final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
      // Every meal slot is on Today from the start (MCI layout).
      await settleLiveGuide(t, frames: 22);
      expect(find.byType(MealRow), findsNWidgets(4));
      await t.ensureVisible(find.text(l.nutritionWaterLabel));
      await settleLiveGuide(t);
      expect(find.text(l.nutritionWaterLabel).hitTestable(), findsOneWidget);
      final add = find.bySemanticsLabel('Wasser hinzufügen, 250 Milliliter');
      await t.tap(add);
      for (var i = 0; i < 10 && find.text('0,25 L').evaluate().isEmpty; i++) {
        await settleLiveGuide(t);
      }
      expect(find.text('0,25 L'), findsOneWidget);
      expect(find.bySemanticsLabel('Wasser, 250 Milliliter'), findsOneWidget);
      await t.ensureVisible(find.text(l.nutritionMealSnacks));
      await settleLiveGuide(t);
      await t.tap(find.text(l.nutritionMealSnacks));
      await settleLiveGuide(t);
      final food = find.widgetWithText(OsTextField, l.nutritionFoodName);
      final protein = find.widgetWithText(OsTextField, '${l.logFoodProteinLabel} (g)');
      expect(find.text(l.nutritionQuickMealHint), findsOneWidget);
      expect(find.text(l.nutritionSaveMeal).hitTestable(), findsOneWidget);
      final scan = find.text(l.logFoodScanBarcode);
      expect(t.getTopLeft(food).dy, lessThan(t.getTopLeft(scan).dy));
      await t.ensureVisible(scan);
      await t.pumpAndSettle();
      await t.tap(scan);
      await settleLiveGuide(t);
      final decline = find.text(l.logFoodNotNow);
      await t.ensureVisible(decline);
      await t.pumpAndSettle();
      await t.tap(decline);
      await settleLiveGuide(t);
      expect(find.text('${l.logFoodProteinLabel} (g)').hitTestable(), findsOneWidget);
      // Today lists "Frühstück" as a meal slot too; the choice is the sheet's.
      final breakfast = find.descendant(
          of: find.byType(LogFoodSheet), matching: find.text(l.logFoodBreakfast));
      final formScroll = find.descendant(
        of: find.byType(LogFoodSheet),
        matching: find.byType(CustomScrollView),
      );
      await t.dragUntilVisible(breakfast, formScroll, const Offset(0, 250));
      await t.ensureVisible(breakfast);
      await t.pumpAndSettle();
      await t.tap(breakfast);
      await t.pump();
      expect(t.widget<HealthChoice>(find.widgetWithText(HealthChoice, l.logFoodBreakfast)).selected, isTrue);
      await t.enterText(find.descendant(of: food, matching: find.byType(EditableText)), 'Quark');
      await t.pump();
      final editable = t.getSemantics(find.descendant(
        of: food,
        matching: find.byType(EditableText),
      )).getSemanticsData();
      expect(editable.label, contains(l.nutritionFoodName));
      expect(editable.value, 'Quark');
      expect(editable.hasAction(SemanticsAction.setText), isTrue);
      await t.enterText(find.descendant(of: protein, matching: find.byType(EditableText)), '24');
      final save = find.text(l.nutritionSaveMeal);
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      for (var i = 0; i < 10 && find.text('24 g').evaluate().isEmpty; i++) {
        await settleLiveGuide(t);
      }
      final e = (await t.runAsync(() => NutritionDb.entriesForDay(db, todayLabel())))!.single;
      expect((e.label, e.proteinG, e.kcal, e.meal), ('Quark', 24, null, 'breakfast'));
      // The calorie card's protein bar states the grams.
      expect(find.text('24 g'), findsOneWidget);
      final row = find.bySemanticsLabel(RegExp(r'Quark, Eiweiß 24 g, .*, Bearbeiten'));
      await t.ensureVisible(find.byType(FoodRow));
      await t.pumpAndSettle();
      expect(row, findsOneWidget);
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox());
      app.dispose();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('quick meal saves from the visible footer and history reopens at large text', (t) async {
    await t.runAsync(() => NutritionDb.put(db, _e('known', 'Joghurt', protein: 10)));
    final app = await pumpLiveGuideApp(t, home: const Scaffold(body: NutritionScreen()),
        repo: _FoodDayRepo(),
        locale: const Locale('de'), textScale: 1.3, size: const Size(375, 812));
    try {
      final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
      final log = find.text(l.nutritionMealSnacks);
      for (var i = 0; i < 10 && log.evaluate().isEmpty; i++) {
        await settleLiveGuide(t);
      }
      await t.ensureVisible(log);
      await settleLiveGuide(t);
      await t.tap(log);
      await settleLiveGuide(t);
      final save = find.text(l.nutritionSaveMeal).hitTestable();
      final food = find.text(l.nutritionFoodName);
      final lunch = find.widgetWithText(HealthChoice, l.logFoodLunch);
      expect(t.getBottomLeft(lunch).dy, lessThan(t.getTopLeft(save).dy));
      expect(t.getBottomLeft(food).dy, lessThan(t.getTopLeft(save).dy));
      expect(lunch.hitTestable(), findsOneWidget);
      await t.tap(lunch);
      await t.pump();
      await t.tap(save);
      // A committed row can precede both the pop animation and the tab's
      // second SQLite read. Wait for the new row in the actual day view.
      final saved = find.descendant(
        of: find.byType(NutritionScreen),
        matching: find.byWidgetPredicate(
          (w) => w is FoodRow && w.entry.id != 'known' && w.entry.meal == 'lunch',
        ),
      );
      for (var i = 0; i < 80 && (saved.evaluate().isEmpty ||
          find.byType(LogFoodSheet).evaluate().isNotEmpty); i++) {
        await settleLiveGuide(t, frames: 2);
      }
      expect(saved, findsOneWidget);
      expect(find.byType(LogFoodSheet), findsNothing);
      final rows = (await t.runAsync(() => NutritionDb.entriesForDay(db, todayLabel())))!;
      final quick = rows.singleWhere((e) => e.id != 'known');
      expect(t.widget<FoodRow>(saved).entry.id, quick.id);
      expect((quick.meal, quick.proteinG, quick.kcal), ('lunch', null, null));
      await Scrollable.ensureVisible(t.element(log), alignment: .5);
      await t.pumpAndSettle();
      expect(log.hitTestable(), findsOneWidget);
      await t.tap(log.hitTestable());
      await settleLiveGuide(t);
      final menu = find.text(l.nutritionBarcodeOrHistory);
      await t.ensureVisible(menu);
      await t.pumpAndSettle();
      await t.tap(menu);
      await t.pumpAndSettle();
      expect(find.text(l.logFoodScanBarcode).hitTestable(), findsOneWidget);
      await t.tap(find.text(l.logFoodAgain));
      await t.pumpAndSettle();
      final repeat = find.descendant(
        of: find.byType(LogFoodSheet),
        matching: find.widgetWithText(FoodRow, 'Joghurt'),
      );
      for (var i = 0; i < 80 && repeat.evaluate().isEmpty; i++) {
        await settleLiveGuide(t, frames: 2);
      }
      expect(repeat, findsOneWidget);
      await Scrollable.ensureVisible(t.element(repeat), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(repeat.hitTestable());
      for (var i = 0; i < 80 && find.byType(LogFoodSheet).evaluate().isNotEmpty; i++) {
        await settleLiveGuide(t, frames: 2);
      }
      expect(find.byType(LogFoodSheet), findsNothing);
      await settleLiveGuide(t);
      final updated = (await t.runAsync(() => NutritionDb.entriesForDay(db, todayLabel())))!;
      expect(updated.singleWhere((e) => e.source == FoodSource.repeat).proteinG, 10);
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox());
      app.dispose();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  for (final multiple in [false, true]) {
    testWidgets('energy correction edits a missing entry (several: $multiple)', (t) async {
      await t.runAsync(() async {
        await NutritionDb.put(db, _e('known', 'Rice', kcal: 200, protein: 10));
        await NutritionDb.put(db, _e('one', 'Bread'));
        if (multiple) await NutritionDb.put(db, _e('two', 'Egg'));
      });
      final app = AppState.forTesting()..user = {'protein_target': 100};
      addTearDown(app.dispose);
      await _pump(t, const NutritionScreen(), app: app);
      // 10 g known plus an entry without protein: a floor against the goal.
      expect(find.text('≥ 10 / 100 g'), findsOneWidget);
      final fix = find.text('Add missing calories');
      await t.ensureVisible(fix);
      await t.tap(fix);
      await _settle(t);
      if (multiple) {
        expect(find.byType(LogFoodSheet), findsNothing);
        await t.tap(find.widgetWithText(ListTile, 'Egg'));
        await _settle(t);
      }
      final sheet = t.widget<LogFoodSheet>(find.byType(LogFoodSheet));
      expect(sheet.entry?.id, multiple ? 'two' : 'one');
      expect(sheet.energyOnly, isTrue);
      expect(find.descendant(of: find.byType(LogFoodSheet),
          matching: find.byType(EditableText)), findsOneWidget);
      expect(find.text('Remove this entry'), findsNothing);
      final save = find.widgetWithText(BigButton, 'Save');
      expect(t.widget<BigButton>(save).onTap, isNull);
      await t.enterText(_field('ENERGY (KCAL)'), '80');
      await t.pump();
      expect(t.widget<BigButton>(save).onTap, isNotNull);
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await _settle(t);
      final entries = (await t.runAsync(() => NutritionDb.entriesForDay(db, todayLabel())))!;
      expect(entries.length, multiple ? 3 : 2);
      final corrected = entries.singleWhere((entry) => entry.id == sheet.entry!.id);
      expect(corrected.kcal, 80);
      expect(find.text('Saved · ${corrected.label} · 80 kcal'), findsOneWidget);
    });
  }

  testWidgets('a nutrient target gap has no weight-trend arrow', (t) async {
    final now = DateTime.now();
    final prior = DateTime(now.year, now.month, now.day - 1, 19);
    await t.runAsync(() => NutritionDb.put(db, _e('prior', 'Dinner',
        date: dayLabelOf(prior), kcal: 400, protein: 85,
        at: prior.millisecondsSinceEpoch ~/ 1000)));
    final app = AppState.forTesting()..user = {'protein_target': 100};
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(openGoals: true), app: app);
    final card = t.widget<GoalTrajectory>(find.byType(GoalTrajectory));
    expect(card.current, '85 g');
    expect(card.target, '100 g');
    expect(card.rate, contains('15 g/day below'));
    expect(card.rateDown, isNull);
  });

  testWidgets('a weekly protein correction reopens the original dated entry', (t) async {
    final now = DateTime.now();
    final prior = DateTime(now.year, now.month, now.day - 1, 19);
    final entry = _e('prior', 'Soup', date: dayLabelOf(prior), kcal: 400,
        at: prior.millisecondsSinceEpoch ~/ 1000);
    await t.runAsync(() => NutritionDb.put(db, entry));
    final app = AppState.forTesting()..user = {'protein_target': 100};
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(openGoals: true), app: app);
    final fix = find.text('Add the numbers to an occasion');
    await t.ensureVisible(fix);
    await t.tap(fix);
    await _settle(t);
    final selected = t.widget<LogFoodSheet>(find.byType(LogFoodSheet)).entry!;
    expect((selected.id, selected.date), (entry.id, entry.date));
  });

  testWidgets('invalid targets keep typed values for correction in the same form', (t) async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(openGoals: true), app: app);
    await t.tap(find.text('Set a target'));
    await t.pumpAndSettle();
    final energy = _field('DAILY ENERGY (KCAL)');
    final protein = _field('DAILY PROTEIN (G)');
    await t.enterText(energy, '2100');
    await t.enterText(protein, 'typo');
    await t.tap(find.text('Save'));
    await t.pump();
    expect(find.textContaining('is not a number'), findsOneWidget);
    expect(t.widget<TextField>(energy).controller!.text, '2100');
    expect(app.user?['kcal_target'], isNull);
    await t.enterText(protein, '110');
    await t.tap(find.text('Save'));
    await _settle(t);
    expect(find.text('Save'), findsNothing);
    expect((app.user?['kcal_target'], app.user?['protein_target']), (2100.0, 110.0));
  });

  testWidgets('a meal can be logged at a chosen time', (t) async {
    await _pump(t, const LogFoodSheet(meal: 'breakfast'));
    await t.tap(find.text('Time'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.keyboard_outlined));
    await t.pumpAndSettle();
    final inputs = find.descendant(
        of: find.byType(Dialog), matching: find.byType(TextField));
    await t.enterText(inputs.at(0), '07');
    await t.enterText(inputs.at(1), '15');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('07:15'), findsOneWidget);

    await t.tap(find.text('Save meal'));
    await _settle(t);
    final e = (await t.runAsync(
        () => NutritionDb.entriesForDay(db, todayLabel())))!.single;
    final at = DateTime.fromMillisecondsSinceEpoch(e.atTs! * 1000);
    expect((at.hour, at.minute), (7, 15));
    expect(dayLabelOf(at), todayLabel());
  });

  testWidgets('an entry is edited from the Today tab, not just deleted',
      (t) async {
    final n = DateTime.now();
    final noon =
        DateTime(n.year, n.month, n.day, 12, 30).millisecondsSinceEpoch ~/ 1000;
    await t.runAsync(() => NutritionDb.put(
        db, _e('f1', 'Chocolate bar', kcal: 120, protein: 2, at: noon)));
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(), app: app);

    await t.tap(find.text('Chocolate bar'));
    await t.pumpAndSettle();
    expect(find.text('Edit this entry'), findsOneWidget);
    await t.enterText(_field('ENERGY (KCAL)'), '480');
    await t.tap(find.descendant(
        of: find.byType(LogFoodSheet), matching: find.text('Dinner')));
    await t.pump();
    await t.ensureVisible(find.text('Save'));
    await t.tap(find.text('Save'));
    await _settle(t);

    final rows = (await t.runAsync(
        () => NutritionDb.entriesForDay(db, todayLabel())))!;
    expect(rows, hasLength(1));
    final e = rows.single;
    expect(e.id, 'f1');
    expect(e.kcal, 480);
    expect(e.meal, 'dinner');
    expect(e.atTs, noon, reason: 'an untouched time stays what it was');
    expect((e.sodiumMg, e.note), (400, 'kept'),
        reason: 'fields the form does not show survive an edit');
    expect(find.text('480'), findsOneWidget, reason: "today's total follows");
  });

  testWidgets('automatic targets reach Today and switching back restores manual goals', (t) async {
    await t.runAsync(() => NutritionDb.put(db, _e('a', 'Eggs', kcal: 200, protein: 30)));
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.user = {'age': 30, 'height_cm': 180, 'weight_kg': 80, 'sex': 'm', 'protein_target': 100};
    await _pump(t, const NutritionScreen(), app: app);
    expect(find.text('30 / 100 g'), findsOneWidget);
    await t.tap(find.text('Goals'));
    await t.pumpAndSettle();
    await t.tap(find.byType(SwitchListTile));
    await _settle(t);
    expect(find.text('Moderate'), findsNothing);
    await t.tap(find.text('How these targets are calculated'));
    await t.pumpAndSettle();
    await t.tap(find.text('Moderate'));
    await _settle(t);
    expect(find.textContaining('2,897 kcal'), findsOneWidget);
    await t.tap(find.text('Today'));
    await t.pumpAndSettle();
    expect(find.text('30 / 128 g'), findsOneWidget);
    await t.tap(find.text('Goals'));
    await t.pumpAndSettle();
    await t.tap(find.byType(SwitchListTile));
    await _settle(t);
    await t.tap(find.text('Today'));
    await t.pumpAndSettle();
    expect(find.text('30 / 100 g'), findsOneWidget);
  });

  testWidgets('manual adjustment from calculated goals takes effect only on save', (t) async {
    final app = AppState.forTesting()
      ..user = {'weight_kg': 80, 'growth_goals': true, 'protein_target': 100};
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(openGoals: true), app: app);
    final adjust = find.text('Adjust manually');
    await t.tap(adjust);
    await t.pumpAndSettle();
    expect(find.text('Saving switches to manual targets.'), findsOneWidget);
    final protein = _field('DAILY PROTEIN (G)');
    await t.enterText(protein, '110');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect((app.user!['growth_goals'], app.user!['protein_target']), (true, 100));
    await t.tap(adjust);
    await t.pumpAndSettle();
    await t.enterText(protein, '110');
    await t.tap(find.text('Save'));
    await _settle(t);
    expect((app.user!['growth_goals'], app.user!['protein_target']), (false, 110.0));
  });

  testWidgets('protein without a target distinguishes unknown, zero and lower bound', (t) async {
    await t.runAsync(() => NutritionDb.put(db, _e('bare', 'Toast', kcal: 200)));
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    await _pump(t, const NutritionScreen(), app: app);
    // Unknown protein is a dash on the calorie card, never "0 g".
    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('0 g'), findsNothing);
    await t.runAsync(() => NutritionDb.update(db, _e('bare', 'Toast', kcal: 200, protein: 0)));
    app.bumpInsights();
    await _settle(t);
    expect(find.text('0 g'), findsOneWidget);
    await t.runAsync(() async {
      await NutritionDb.put(db, _e('known', 'Beans', protein: 12.8));
      await NutritionDb.put(db, _e('missing', 'Soup'));
    });
    app.bumpInsights();
    await _settle(t);
    // 12.8 g known plus an unknown: a floor, rounded down.
    expect(find.text('≥ 12 g'), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);
  });

  testWidgets("today's protein is shown against the target", (t) async {
    await t.runAsync(() async {
      await NutritionDb.put(db, _e('a', 'Eggs', kcal: 200, protein: 30));
      await NutritionDb.put(db, _e('b', 'Yoghurt', kcal: 100, protein: 15));
    });
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.user = {'protein_target': 120};
    await _pump(t, const NutritionScreen(), app: app);

    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('45 / 120 g'), findsOneWidget);
  });

  // A failed write used to be rethrown into a fire-and-forget onTap: it only
  // reached the global error log, the sheet sat there unchanged, and a save
  // that never happened looked like one that did.
  testWidgets('a meal that fails to save says so and keeps the sheet open',
      (t) async {
    await _pump(t, const LogFoodSheet(meal: 'lunch'));
    await t.runAsync(() => db.execute('DROP TABLE food_entry'));

    await t.tap(find.text('Save meal'));
    await _settle(t);

    expect(find.text('Not saved — the meal is still here. Try again.'),
        findsOneWidget);
    expect(find.byType(LogFoodSheet), findsOneWidget);
  });

  testWidgets('a meal that fails to remove says so and keeps the sheet open',
      (t) async {
    final e = _e('f1', 'Chocolate bar', kcal: 120);
    await t.runAsync(() => NutritionDb.put(db, e));
    await _pump(t, LogFoodSheet(entry: e));
    await t.runAsync(() => db.execute('DROP TABLE food_entry'));

    await t.ensureVisible(find.text('Remove this entry'));
    await t.tap(find.text('Remove this entry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Remove'));
    await _settle(t);

    expect(find.text('Not removed — the meal is still there. Try again.'),
        findsOneWidget);
    expect(find.byType(LogFoodSheet), findsOneWidget);
  });
}
