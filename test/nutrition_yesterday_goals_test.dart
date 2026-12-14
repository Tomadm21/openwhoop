import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/yesterday_meal.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart' show GoalTrajectory;
import 'package:openstrap_edge/ui2/screens/journal_compose.dart'
    show OsTextField;
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

// SQLite completes on a real isolate. Wait for the actual rebuild before
// allowing the test binding to dispose the database between cases.
Future<void> _waitFor(WidgetTester t, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await settleLiveGuide(t, frames: 2);
  }
  expect(ready(), isTrue);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(target), alignment: .5);
    await settleLiveGuide(t);
  }
  expect(target.hitTestable(), findsOneWidget);
  await t.tap(target);
  await settleLiveGuide(t, frames: 14);
}

Future<void> _tab(WidgetTester t, String label) async {
  final tab = find.semantics.byPredicate(
    (node) =>
        node.label == label &&
        node.getSemanticsData().hasAction(SemanticsAction.tap),
  );
  for (var i = 0; i < 6 && tab.evaluate().isEmpty; i++) {
    await t.drag(find.byType(NutritionScreen), const Offset(0, 400));
    await settleLiveGuide(t);
  }
  t.semantics.tap(tab);
  await settleLiveGuide(t);
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is OsTextField && w.label == label),
  matching: find.byType(EditableText),
);

Future<void> _enter(WidgetTester t, String label, String value) async {
  final field = _field(label);
  await _tap(t, field);
  await t.enterText(field, value);
  await t.pump();
}

Future<LiveGuideApp> _mount(
  WidgetTester t, {
  bool goals = false,
  double scale = 1,
  Locale locale = const Locale('de'),
}) async {
  final app = await pumpLiveGuideApp(
    t,
    home: Scaffold(body: NutritionScreen(openGoals: goals)),
    repo: GuideFakeRepo(),
    locale: locale,
    textScale: scale,
    size: const Size(375, 812),
  );
  await _waitFor(
    t,
    () => find
        .byType(goals ? SwitchListTile : CalorieSummaryCard)
        .evaluate()
        .isNotEmpty,
  );
  return app;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Database db;
  late String today, yesterday;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('nutrition-yesterday-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'yesterday.db';
    db = await LocalDb.instance;
    today = todayLabel();
    yesterday = dayLabelBefore(today, 1)!;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/yesterday.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<void> seed() async {
    for (final (id, grams) in [('one', 50.5), ('two', 25.0)]) {
      await NutritionDb.put(
        db,
        FoodEntry(
          id: id,
          date: yesterday,
          meal: 'breakfast',
          label: 'Müsli',
          atTs: localDayStartSec(yesterday)! + 7200,
          quantity: grams,
          foodKey: '123',
          proteinG: 8.125,
          fatG: 0,
          calciumMg: 12.52,
          source: FoodSource.barcode,
          confirmed: true,
          note: 'Gestern',
        ),
      );
    }
    await NutritionDb.put(
      db,
      FoodEntry(id: 'existing', date: today, meal: 'breakfast', label: 'Brot'),
    );
  }

  testWidgets('food month opens a read-only day outside the rolling window', (t) async {
    final old = dayLabelBefore(today, 18)!;
    await t.runAsync(() => NutritionDb.put(db, FoodEntry(
      id: 'old', date: old, meal: 'lunch', label: 'Ratatouille', kcal: 160)));
    final app = await _mount(t);
    try {
      await _tap(t, find.byKey(const ValueKey('calendar-toggle')));
      final target = find.byKey(ValueKey('food-date-$old'));
      if (target.evaluate().isEmpty) {
        await _tap(t, find.byKey(const ValueKey('calendar-month--1')));
      }
      await _waitFor(t, () => find.byKey(ValueKey('calendar-check-$old')).evaluate().isNotEmpty);
      await _tap(t, target);
      await _waitFor(t, () => find.text('Ratatouille').evaluate().isNotEmpty);
      expect(find.byKey(const ValueKey('nutrition-add-meal')).hitTestable(), findsNothing);
      expect((await t.runAsync(() => NutritionDb.entriesForDay(db, today)))!, isEmpty);
    } finally {
      await t.pumpWidget(const SizedBox());
      app.dispose();
    }
  });

  testWidgets(
    'calendar, goals, camera and dictation respect the selected entry context',
    (t) async {
      await t.runAsync(seed);
      var calls = 0;
      const channel = MethodChannel('openstrap/food_capture');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final app = await _mount(t);
      try {
        final monday = DateTime.parse(today).weekday == 1;
        if (!monday) {
          await _tap(t, find.byKey(ValueKey('food-date-$yesterday')));
          expect(find.text('Müsli'), findsNWidgets(2));
          expect(
            find.byKey(const ValueKey('nutrition-add-meal')).hitTestable(),
            findsNothing,
          );
          app.navigator.pop();
          await settleLiveGuide(t);
        }
        for (final start in [FoodStart.camera, FoodStart.dictate]) {
          await _tap(t, find.byKey(ValueKey('nutrition-${start.name}')));
          final form = t.widget<LogFoodSheet>(find.byType(LogFoodSheet));
          expect(form.start, start);
          expect(form.date, today);
          expect(calls, 1);
          app.navigator.pop();
          await settleLiveGuide(t);
        }
        await _tap(t, find.byKey(const ValueKey('meal-breakfast-history')));
        expect(
          t.widget<LogFoodSheet>(find.byType(LogFoodSheet)).meal,
          'breakfast',
        );
        expect(find.text('Zuletzt'), findsOneWidget);
        app.navigator.pop();
        await settleLiveGuide(t);
        await _tap(t, find.text('Kalorienberechnung optimieren'));
        expect(find.byType(SwitchListTile), findsWidgets);
        expect(
          (await t.runAsync(
            () => NutritionDb.entriesForDay(db, today),
          ))!.single.label,
          'Brot',
        );
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test(
    'local calendar selection, repeated portions and stale previews',
    () async {
      await seed();
      await NutritionDb.put(
        db,
        FoodEntry(id: 'other', date: yesterday, meal: 'dinner', label: 'Soup'),
      );
      final week = await NutritionDb.window(db);
      final preview = yesterdayMeal(week, today, 'breakfast');
      expect(preview.map((e) => e.quantity), unorderedEquals([50.5, 25.0]));
      expect(yesterdayMeal(week, today, 'lunch'), isEmpty);
      expect(yesterdayMeal(week, today, 'dinner').single.id, 'other');
      expect(
        await addYesterdayMeal(
          db,
          yesterdayMeal(week, dayLabelBefore(today, -1)!, 'breakfast'),
        ),
        isFalse,
      );
      await db.update(
        'food_entry',
        {'quantity': 18},
        where: 'id = ?',
        whereArgs: ['two'],
      );
      expect(await addYesterdayMeal(db, preview), isFalse);
      expect(
        (await NutritionDb.entriesForDay(db, today)).single.id,
        'existing',
      );
    },
  );

  test(
    'a failed second insert leaves no partial meal and can be retried',
    () async {
      await seed();
      final preview = yesterdayMeal(
        await NutritionDb.window(db),
        today,
        'breakfast',
      );
      await db.execute('''
      CREATE TEMP TRIGGER fail_second BEFORE INSERT ON food_entry
      WHEN NEW.source = 'repeat' AND EXISTS (SELECT 1 FROM food_entry WHERE source = 'repeat')
      BEGIN SELECT RAISE(ABORT, 'second insert failed'); END
    ''');
      await expectLater(
        addYesterdayMeal(db, preview),
        throwsA(isA<DatabaseException>()),
      );
      expect(
        (await NutritionDb.entriesForDay(db, today)).single.id,
        'existing',
      );
      await db.execute('DROP TRIGGER fail_second');
      expect(await addYesterdayMeal(db, preview), isTrue);
      expect(await NutritionDb.entriesForDay(db, today), hasLength(3));
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'preview, cancel and double tap append one exact meal at ${scale}x',
      (t) async {
        await t.runAsync(seed);
        await _mount(t, scale: scale);
        final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
        final copy = find.text('Von gestern übernehmen');
        expect(copy, findsOneWidget);
        await _tap(t, copy);
        expect(find.text('Frühstück · Gestern'), findsOneWidget);
        expect(find.text('Müsli'), findsNWidgets(2));
        expect(find.textContaining('50,5 g'), findsOneWidget);
        expect(find.textContaining('8,125 g'), findsNWidgets(2));
        await _tap(t, find.text(l.actionCancel));
        Future<List<FoodEntry>> read() async =>
            (await t.runAsync(() => NutritionDb.entriesForDay(db, today)))!;
        expect((await read()).single.id, 'existing');
        await _tap(t, copy);
        final confirm = find.text('Für heute hinzufügen').hitTestable();
        final point = t.getCenter(confirm);
        await t.tapAt(point);
        await t.tapAt(point);
        await settleLiveGuide(t, frames: 22);
        await _waitFor(
          t,
          () =>
              find.text('Müsli').evaluate().length == 2 &&
              find.text('Für heute hinzufügen').evaluate().isEmpty,
        );
        final entries = await read();
        expect(entries.map((e) => e.id).toSet(), hasLength(3));
        final copies = entries.where((e) => e.id != 'existing');
        expect(copies.map((e) => e.quantity), unorderedEquals([50.5, 25.0]));
        for (final e in copies) {
          expect(
            (e.meal, e.foodKey, e.atTs, e.note),
            ('breakfast', '123', null, ''),
          );
          expect((e.source, e.confirmed), (FoodSource.repeat, true));
          expect(
            (e.proteinG, e.carbsG, e.fatG, e.calciumMg, e.kcal),
            (8.125, null, 0, 12.52, null),
          );
        }
        expect(find.text('Müsli'), findsNWidgets(2));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'weekly macros use their own data and water editing retains automatic goals',
    (t) async {
      final now = DateTime.now();
      final dinner = DateTime(now.year, now.month, now.day - 1, 19);
      await t.runAsync(
        () => NutritionDb.put(
          db,
          FoodEntry(
            id: 'dinner',
            meal: 'dinner',
            label: 'Pasta',
            date: yesterday,
            atTs: dinner.millisecondsSinceEpoch ~/ 1000,
            kcal: 400,
            proteinG: 18,
            carbsG: 45,
            fatG: 12,
          ),
        ),
      );
      final app = await _mount(t, goals: true, locale: const Locale('en'));
      app.state.user = {'carbs_target': 200, 'fat_target': 70};
      app.state.bumpInsights();
      await settleLiveGuide(t, frames: 18);
      await _waitFor(
        t,
        () => find.byType(GoalTrajectory).evaluate().length == 2,
      );
      final goals = t.widgetList<GoalTrajectory>(find.byType(GoalTrajectory));
      expect(goals.map((goal) => (goal.current, goal.target)), [
        ('45 g', '200 g'),
        ('12 g', '70 g'),
      ]);
      await _tap(t, find.byType(SwitchListTile));
      await _tap(t, find.text('Edit water goal'));
      expect(find.byType(OsTextField), findsOneWidget);
      await _enter(t, 'Daily water (ml)', '2000');
      await _tap(t, find.text('Save'));
      expect(app.state.user?['growth_goals'], isTrue);
      expect(app.state.user?['water_target_ml'], 2000);
      expect(app.state.user?['carbs_target'], 200);
      expect(app.state.user?['fat_target'], 70);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'optional goals validate, re-open, show unknowns and clear independently',
    (t) async {
      await t.runAsync(() async {
        await NutritionDb.put(
          db,
          FoodEntry(
            id: 'one',
            date: today,
            meal: 'lunch',
            label: 'Reis',
            carbsG: 30.75,
          ),
        );
        await NutritionDb.put(
          db,
          FoodEntry(id: 'two', date: today, meal: 'lunch', label: 'Suppe'),
        );
      });
      final app = await _mount(t, goals: true);
      final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
      await _tap(t, find.text(l.nutritionSetTargetFix));
      const carbs = 'Kohlenhydrate pro Tag (g)';
      const fat = 'Fett pro Tag (g)';
      const water = 'Wasser pro Tag (ml)';
      await _enter(t, carbs, '210,5');
      await _enter(t, fat, '65');
      await _enter(t, water, '6001');
      await _tap(t, find.text(l.actionSave));
      expect(app.state.user?['carbs_target'], isNull);
      expect(t.widget<EditableText>(_field(carbs)).controller.text, '210,5');
      await _enter(t, water, '2250');
      await _tap(t, find.text(l.actionSave));
      final profile = app.state.user!;
      expect(
        (
          profile['carbs_target'],
          profile['fat_target'],
          profile['water_target_ml'],
        ),
        (210.5, 65, 2250),
      );
      expect(
        t.widget<GoalTrajectory>(find.byType(GoalTrajectory)).current,
        '—',
      );
      await _tab(t, l.nutritionTabToday);
      expect(find.text('≥ 30 / 210,5 g'), findsOneWidget);
      expect(find.text('— / 65 g'), findsOneWidget);
      expect(find.text('Ziel 2.250 ml'), findsOneWidget);
      await _tab(t, l.nutritionTabGoals);
      await _tap(t, find.text(l.nutritionEditAction));
      expect(t.widget<EditableText>(_field(water)).controller.text, '2250');
      await _enter(t, fat, '');
      await _tap(t, find.text(l.actionSave));
      expect(app.state.user?['fat_target'], isNull);
      expect(app.state.user?['carbs_target'], 210.5);
      expect(app.state.user?['water_target_ml'], 2250);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
