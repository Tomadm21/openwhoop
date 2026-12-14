import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/food_history.dart';
import 'package:openstrap_edge/data/food_templates.dart';
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart';
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _oats = FoodEntry(
  id: 'a',
  label: 'Müsli',
  meal: 'breakfast',
  date: '2025-03-19',
  quantity: 75,
  kcal: 250,
  proteinG: 8,
  carbsG: 40,
  fatG: 0,
  sugarG: 3,
  satFatG: 0,
  sodiumMg: 9,
  ironMg: 0.125,
  calciumMg: 12,
  confirmed: true,
  note: 'Private note',
  atTs: 123,
);
const _fruit = FoodEntry(
  id: 'b',
  label: 'Apfel',
  meal: 'snack',
  date: '2025-03-18',
  proteinG: 2,
  fatG: 0,
  sugarG: 5,
  sodiumMg: 3,
  calciumMg: 10,
);
FoodTemplate _recipe({double yieldAmount = 2}) => FoodTemplate(
  id: 'bowl',
  label: 'Bowl',
  yieldAmount: yieldAmount,
  ingredients: [FoodIngredient(_oats, factor: .5), FoodIngredient(_fruit)],
);
FoodEntry _serve(FoodTemplate recipe, double amount) => recipe.forMeal(
  amount: amount,
  date: '2025-04-04',
  meal: 'dinner',
  atTs: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    final system = File('/System/Library/Fonts/SFNS.ttf');
    if (system.existsSync()) {
      final bytes = ByteData.sublistView(await system.readAsBytes());
      for (final family in [
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF Pro Text',
        '.SF Pro Display',
        'Roboto',
      ]) {
        await (FontLoader(family)..addFont(Future.value(bytes))).load();
      }
    }
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('food-templates-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LocalDb.dbName = 'templates.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/templates.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  test(
    'all portions available even after a later entry with the same label',
    () async {
      await NutritionDb.put(db, _oats);
      await db.insert('food_entry', {
        ..._oats.toRow(2),
        'id': 'z',
        'date': '2025-03-20',
        'quantity': 25,
      });
      await NutritionDb.put(db, _fruit);
      final choices = await recipePortions(db, limit: 3, query: 'MÜSLI');
      expect(choices.map((e) => e.quantity), [25, 75]);
      expect((await recipePortions(db, limit: 1)).single.id, 'z');
    },
  );

  test(
    'snapshot, portion, unknowns, real zero and deletion independent of log',
    () async {
      await NutritionDb.put(db, _oats);
      await FoodLibrary.save(_recipe());
      await NutritionDb.delete(db, _oats.id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final saved = (await FoodLibrary.load()).single;
      expect(saved.encode(), isNot(contains('Private note')));
      expect(saved.encode(), isNot(contains(_oats.date)));
      expect(saved.ingredients.first.food.quantity, 75);
      expect(saved.ingredients.last.food.quantity, isNull);
      final entry = _serve(saved, .5);
      expect(
        (
          entry.quantity,
          entry.unit,
          entry.foodKey,
          entry.meal,
          entry.note,
          entry.atTs,
        ),
        (.5, 'portion', 'recipe:v1:bowl', 'dinner', '', null),
      );
      expect(
        (entry.kcal, entry.proteinG, entry.fatG, entry.carbsG, entry.fibreG),
        (null, 1.5, 0, null, null),
      );
      expect(
        (
          entry.sugarG,
          entry.satFatG,
          entry.sodiumMg,
          entry.calciumMg,
          entry.ironMg,
        ),
        (1.625, null, 1.875, 4, null),
      );
      expect(isVerified(entry.source), isFalse);
      await NutritionDb.put(db, entry);
      await FoodLibrary.save(_recipe(yieldAmount: 4));
      expect(_serve((await FoodLibrary.load()).single, 1).proteinG, 1.5);
      await FoodLibrary.remove(saved.id);
      expect(await FoodLibrary.load(), isEmpty);
      expect(
        (await NutritionDb.entriesForDay(db, entry.date)).single.proteinG,
        1.5,
      );
    },
  );

  test(
    'personal food is independent of logging and preserves precision',
    () async {
      final item = FoodTemplate(
        id: 'mine',
        label: _oats.label,
        unit: 'g',
        yieldAmount: 75,
        ingredients: [FoodIngredient(_oats)],
      );
      await FoodLibrary.save(item);
      final portion = _serve((await FoodLibrary.load()).single, 37.5);
      expect(
        (
          portion.quantity,
          portion.unit,
          portion.kcal,
          portion.ironMg,
          portion.fibreG,
          portion.foodKey,
        ),
        (37.5, 'g', 125, .0625, null, 'personal:v1:mine'),
      );
      expect(await db.query('food_entry'), isEmpty);
    },
  );

  test('reject invalid amounts and never promote unconfirmed photos', () {
    for (final n in [0.0, -1.0, double.nan, double.infinity]) {
      expect(() => FoodIngredient(_oats, factor: n), throwsFormatException);
      expect(() => _recipe(yieldAmount: n), throwsFormatException);
      expect(() => _serve(_recipe(), n), throwsFormatException);
    }
    final photo = FoodEntry.fromRow({
      ..._oats.toRow(1),
      'source': 'photo',
      'confirmed': 0,
    });
    final recipe = FoodTemplate(
      id: 'p',
      label: 'Photo',
      yieldAmount: 1,
      ingredients: [FoodIngredient(photo)],
    );
    final copy = _serve(FoodTemplate.decode(recipe.encode()), 1);
    expect((copy.kcal, copy.proteinG, copy.fatG), (null, null, null));
  });

  test('an unreadable restore is not silently overwritten', () async {
    SharedPreferences.setMockInitialValues({
      foodTemplatesKey: ['bad'],
    });
    await expectLater(FoodLibrary.save(_recipe()), throwsFormatException);
    expect(
      (await SharedPreferences.getInstance()).getStringList(foodTemplatesKey),
      ['bad'],
    );
  });

  for (final de in [true, false]) {
    testWidgets(
      'save and reuse through LogFoodSheet ${de ? "de 2x" : "en 1x"}',
      (t) async {
        await t.runAsync(() async {
          await NutritionDb.put(db, _oats);
          await NutritionDb.put(db, _fruit);
        });
        await pumpLiveGuideApp(
          t,
          locale: Locale(de ? 'de' : 'en'),
          textScale: de ? 2 : 1,
          size: const Size(375, 812),
          repo: LocalRepositoryImpl(getProfileMap: () => {}),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () =>
                    LogFoodSheet.show(c, date: '2025-04-04', meal: 'dinner'),
                child: const Text('Open'),
              ),
            ),
          ),
        );

        Future<void> tap(String label) async {
          final target = find.text(label);
          if (target.evaluate().isEmpty &&
              find.byType(LogFoodSheet).evaluate().isNotEmpty) {
            await t.dragUntilVisible(
              target,
              find.descendant(
                of: find.byType(LogFoodSheet),
                matching: find.byType(CustomScrollView),
              ),
              const Offset(0, -180),
              maxIteration: 10,
            );
            await settleLiveGuide(t);
          }
          await Scrollable.ensureVisible(t.element(target), alignment: .5);
          await t.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          await t.tap(target);
          await settleLiveGuide(t, frames: 10);
        }

        Future<void> enter(String label, String value) async {
          final field = find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is OsTextField && w.label == label,
            ),
            matching: find.byType(EditableText),
          );
          await Scrollable.ensureVisible(t.element(field), alignment: .5);
          await t.pumpAndSettle();
          await t.enterText(field, value);
          await t.pump();
        }

        await tap('Open');
        final l = AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
        await tap(de ? 'Rezepte & eigene Lebensmittel' : 'Recipes & my foods');
        await tap(de ? 'Neues Rezept' : 'New recipe');
        await enter('Name', 'Bowl');
        await enter(
          de
              ? 'Ergibt wie viele Portionen?'
              : 'How many servings does it make?',
          '2',
        );
        await tap(de ? 'Zutat hinzufügen' : 'Add ingredient');
        await tap('Müsli');
        await enter(
          de ? 'Anteil von Müsli' : 'Share of Müsli',
          de ? '0,5' : '0.5',
        );
        await tap(de ? 'Zutat hinzufügen' : 'Add ingredient');
        await tap('Apfel');
        expect(
          find.text('${l.logFoodEnergyLabel} · ${l.logFoodUnknownHint}'),
          findsOneWidget,
        );
        expect(find.text('${l.logFoodProteinLabel} · 3 g'), findsOneWidget);
        await tap(l.actionSave);
        expect((await t.runAsync(() => db.query('food_entry')))!, hasLength(2));
        await tap('Bowl');
        await enter(
          de ? 'Gegessene Portionen' : 'Servings eaten',
          de ? '0,5' : '0.5',
        );
        expect(
          find.text('${l.logFoodProteinLabel} · ${de ? "1,5" : "1.5"} g'),
          findsOneWidget,
        );
        await tap(de ? 'Eintragen' : 'Log food');
        expect(find.byType(LogFoodSheet), findsNothing);
        final logged = (await t.runAsync(
          () => NutritionDb.entriesForDay(db, '2025-04-04'),
        ))!.single;
        expect(
          (
            logged.meal,
            logged.quantity,
            logged.kcal,
            logged.proteinG,
            logged.fatG,
          ),
          ('dinner', .5, null, 1.5, 0),
        );
        expect(
          dayLabelOf(DateTime.fromMillisecondsSinceEpoch(logged.atTs! * 1000)),
          '2025-04-04',
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
