import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/food_history.dart';
import 'package:openstrap_edge/data/food_templates.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/off_lookup.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart' show BigButton;
import 'package:openstrap_edge/ui2/screens/food_capture.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart'
    show OsTextField;
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _day = '2025-03-10';
const _camera = MethodChannel('openstrap/food_capture');

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is OsTextField && w.label == label),
  matching: find.byType(EditableText),
);

Future<void> _tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.dragUntilVisible(
      f,
      find.descendant(
        of: find.byType(LogFoodSheet),
        matching: find.byType(CustomScrollView),
      ),
      const Offset(0, -180),
      maxIteration: 12,
    );
    await t.pumpAndSettle();
  }
  if (f.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(f), alignment: .5);
    await t.pumpAndSettle();
  }
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await settleLiveGuide(t, frames: 10);
}

Future<AppLocalizations> _open(
  WidgetTester t,
  bool de,
  double scale, {
  FoodEntry? entry,
}) async {
  await pumpLiveGuideApp(
    t,
    locale: Locale(de ? 'de' : 'en'),
    size: const Size(375, 812),
    textScale: scale,
    brightness: scale == 2 ? Brightness.dark : Brightness.light,
    home: Scaffold(
      body: Builder(
        builder: (c) => TextButton(
          onPressed: () =>
              LogFoodSheet.show(c, date: _day, meal: 'dinner', entry: entry),
          child: const Text('Open'),
        ),
      ),
    ),
  );
  await _tap(t, find.text('Open'));
  return AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('compound quantities preserve dimensions and explicit counts', () {
    expect(parseFoodPortions('2 Eier mit einer Scheibe Brot,½ EL Öl'), [
      (name: 'Eier', amount: 2.0, unit: 'piece'),
      (name: 'Brot', amount: 1.0, unit: 'slice'),
      (name: 'Öl', amount: .5, unit: 'tbsp'),
    ]);
    expect(
      parseFoodPortions('0,25 l Milch+2 × 125g Joghurt;eine halbe Banane'),
      [
        (name: 'Milch', amount: 250.0, unit: 'ml'),
        (name: 'Joghurt', amount: 250.0, unit: 'g'),
        (name: 'Banane', amount: .5, unit: 'piece'),
      ],
    );
    expect(
      parseFoodPortions('1 1/2 cups of oats with half an apple\nOil 1 tsp'),
      [
        (name: 'oats', amount: 1.5, unit: 'cup'),
        (name: 'apple', amount: .5, unit: 'piece'),
        (name: 'Oil', amount: 1.0, unit: 'tsp'),
      ],
    );
    expect(parseFoodPortions('2x0.5 kg rice').single.amount, 1000);
    expect(foodUnitLabel('piece', 2, de: true), 'Stück');
    expect(foodUnitLabel('slice', 2, de: false), 'slices');
    for (final bad in [
      '0×30g oats',
      '1/0 cup milk',
      '1,000 g Brot',
      '1 oz milk',
      '2 Eier mit Brot',
      '10 g Milch 20 g',
      '20 kcal Brot',
      '1 g flour + 2.5',
      'ein bisschen Öl',
      '3 apples;',
      '1 cup salt + -1 g rice',
    ]) {
      expect(parseFoodPortions(bad), isEmpty, reason: bad);
    }
  });

  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('food-capture-mci-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'capture.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/capture.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<List<FoodEntry>> logged(WidgetTester t) async =>
      (await t.runAsync(() => NutritionDb.entriesForDay(db, _day)))!;

  test(
    'history needs a confirmed exact match, one identity and one unit',
    () async {
      Future<void> put(
        String id, {
        String label = 'MÜSLI',
        String unit = 'g',
        double? amount = 80,
        String? key,
        bool confirmed = true,
        String date = _day,
        int at = 100,
      }) => NutritionDb.put(
        db,
        FoodEntry(
          id: id,
          date: date,
          meal: 'lunch',
          label: label,
          quantity: amount,
          unit: unit,
          confirmed: confirmed,
          foodKey: key,
          atTs: at,
        ),
      );
      Future<Object?> suggestion() =>
          confirmedFoodPortion(db, name: ' Müsli ', date: _day, atTs: 200);
      await put('a', confirmed: false);
      await put('b', label: 'Bio Müsli');
      await put('c', amount: 0);
      await put('d', at: 201);
      await put('e', date: '2025-03-11');
      await put('f', amount: null);
      expect(await suggestion(), isNull);
      await put('g', at: 150, amount: 55);
      await put('h', at: 120, amount: 40);
      expect(await suggestion(), (amount: 55.0, unit: 'g', date: _day));
      await put('i', unit: 'ml');
      expect(await suggestion(), isNull);
      await NutritionDb.delete(db, 'i');
      await put('j', key: 'other');
      expect(await suggestion(), isNull);
    },
  );

  testWidgets(
    'ingredient list retains invalid lines and writes only the reviewed batch',
    (t) async {
      await _open(t, true, 2);
      await _tap(t, _key('food-list'));
      final input = _field('Zutatenliste');
      final review = find.byWidgetPredicate(
        (w) => w is BigButton && w.label == 'Mengen prüfen',
      );
      await t.enterText(input, '2 Eier\nBrot');
      await t.pump();
      expect(t.widget<BigButton>(review).onTap, isNull);
      await t.enterText(input, '2 Eier\n1 Scheibe Brot');
      await t.pump();
      await _tap(t, find.text('Mengen prüfen'));
      await _tap(t, find.text('Eingabe bearbeiten'));
      expect(await logged(t), isEmpty);
      expect(
        t.widget<EditableText>(input).controller.text,
        '2 Eier\n1 Scheibe Brot',
      );
      await _tap(t, find.text('Mengen prüfen'));
      await _tap(t, _key('confirm-portions'));
      final rows = await logged(t);
      expect(
        rows.map((e) => (e.label, e.quantity, e.unit)),
        unorderedEquals([('Eier', 2.0, 'piece'), ('Brot', 1.0, 'slice')]),
      );
      expect(
        rows.every((e) => e.confirmed && e.kcal == null && e.meal == 'dinner'),
        isTrue,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'manual amount preserves typed nutrients and clears on a new name',
    (t) async {
      final l = await _open(t, false, 1);
      final name = _field(l.nutritionFoodName);
      await t.enterText(name, 'Tea');
      await t.pump();
      await t.enterText(_field('${l.logFoodEnergyLabel} (kcal)'), '12');
      await t.pump();
      Future<void> amount() async {
        await _tap(t, _key('food-quantity'));
        await _tap(t, _key('food-unit-ml'));
        await t.enterText(_field('Amount eaten'), '125.25');
        await t.pump();
        await _tap(t, find.text('Use amount'));
      }

      await amount();
      expect(find.text('125.25 ml · Edit'), findsOneWidget);
      await t.enterText(name, 'Tea with milk');
      await t.pump();
      expect(find.text('Amount and unit'), findsOneWidget);
      await amount();
      await _tap(t, find.text(l.nutritionSaveMeal));
      final row = (await logged(t)).single;
      expect(
        (row.quantity, row.unit, row.kcal, row.proteinG),
        (125.25, 'ml', 12, null),
      );
      expect((row.source, row.confirmed), (FoodSource.manual, true));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  testWidgets(
    'barcode and personal food use the same portion, retaining precision and manual edits',
    (t) async {
      const code = '1234567890123';
      const product = OffProduct(
        barcode: code,
        label: 'Oats',
        kcal: 368,
        proteinG: 13,
        carbsG: 61,
        fatG: 6.2,
        fibreG: 8.1,
        sugarG: 1.3,
        sodiumMg: 8,
      );
      const entry = FoodEntry(
        id: 'a',
        date: _day,
        meal: 'dinner',
        label: 'Oats',
        source: FoodSource.barcode,
        foodKey: code,
        quantity: 100,
        kcal: 368,
        proteinG: 13,
        carbsG: 61,
        fatG: 6.2,
        fibreG: 8.1,
        sugarG: 1.3,
        sodiumMg: 8,
        confirmed: true,
      );
      await t.runAsync(() async {
        await NutritionDb.putFoodDef(db, product.toDefRow());
        await NutritionDb.put(db, entry);
      });
      final l = await _open(t, true, 1, entry: entry);
      final portion = _field('${l.logFoodPortionLabel} (g)');
      await _tap(t, portion);
      await t.enterText(portion, '56');
      await _tap(t, find.text(l.actionSave));
      final row = (await logged(t)).single;
      final personal = FoodTemplate(
        id: 'oats',
        label: entry.label,
        unit: 'g',
        yieldAmount: 100,
        ingredients: [FoodIngredient(entry)],
      ).forMeal(amount: 56, date: _day, meal: 'dinner', atTs: null);
      for (final key in [
        'kcal',
        'protein_g',
        'carbs_g',
        'fat_g',
        'fibre_g',
        'sugar_g',
        'sat_fat_g',
        'sodium_mg',
      ]) {
        expect(row.toRow(0)[key], personal.toRow(0)[key], reason: key);
      }
      expect(row.kcal, closeTo(206.08, 1e-8));
      expect(row.proteinG, closeTo(7.28, 1e-8));
      expect(row.sodiumMg, closeTo(4.48, 1e-8));
      expect(row.satFatG, isNull);
      await t.pumpWidget(const SizedBox());
      await _open(t, true, 1, entry: row);
      final energy = _field('${l.logFoodEnergyLabel} (kcal)');
      await _tap(t, energy);
      await t.enterText(energy, '201');
      await _tap(t, portion);
      t.widget<EditableText>(portion).controller.selection =
          const TextSelection.collapsed(offset: 0);
      await t.pump();
      await _tap(t, find.text(l.actionSave));
      final edited = (await logged(t)).single;
      expect(edited.kcal, 201);
      expect(edited.proteinG, row.proteinG);
      expect(edited.sodiumMg, row.sodiumMg);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final de in [true, false]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'photo amount requires review and save ${de ? 'de' : 'en'} ${scale}x',
        (t) async {
          final history = scale == 2;
          final name = de ? 'Banane' : 'Banana';
          if (history) {
            await t.runAsync(
              () => NutritionDb.put(
                db,
                FoodEntry(
                  id: 'prior',
                  date: '2025-03-09',
                  meal: 'snack',
                  label: name,
                  quantity: 75.5,
                  kcal: 400,
                  proteinG: 99,
                  confirmed: true,
                ),
              ),
            );
          }
          messenger.setMockMethodCallHandler(_camera, (call) async {
            expect(call.method, 'suggestNames');
            expect(call.arguments, isNull);
            return {
              'labels': ['banana'],
            };
          });
          addTearDown(() => messenger.setMockMethodCallHandler(_camera, null));
          final l = await _open(t, de, scale);
          await _tap(t, _key('food-camera'));
          await _tap(t, find.text(name));
          await _tap(t, _key('food-quantity'));
          final use = de ? 'Menge übernehmen' : 'Use amount';
          final apply = find.byWidgetPredicate(
            (w) => w is BigButton && w.label == use,
          );
          expect(t.widget<BigButton>(apply).onTap, isNull);
          final previous = _key('food-use-history-amount');
          if (history) {
            await _tap(t, previous);
            final input = _field(de ? 'Verzehrte Menge' : 'Amount eaten');
            expect(t.widget<EditableText>(input).controller.text, '75.5');
            await t.enterText(input, '60');
          } else {
            expect(previous, findsNothing);
            await _tap(t, _key('food-reference-true'));
            await t.enterText(
              _field(de ? 'Bezugsmenge (g)' : 'Reference amount (g)'),
              '125',
            );
            final fraction = _field(
              de ? 'Anzahl oder Anteil' : 'Count or fraction',
            );
            await t.enterText(fraction, '-2');
            await t.pump();
            expect(t.widget<BigButton>(apply).onTap, isNull);
            await t.enterText(fraction, de ? '0,5' : '0.5');
          }
          await t.pump();
          await _tap(t, find.text(use));
          expect(await logged(t), isEmpty);
          await _tap(t, find.text(l.nutritionSaveMeal));
          final row = (await logged(t)).single;
          expect((row.quantity, row.unit), (history ? 60.0 : 62.5, 'g'));
          expect(
            (row.source, row.confirmed, row.label),
            (FoodSource.photo, true, name),
          );
          expect((row.kcal, row.proteinG, row.foodKey), (null, null, null));
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }

    testWidgets(
      'barcode report is opt-in and correction is local ${de ? 'de 2x' : 'en 1x'}',
      (t) async {
        const code = '1234567890123';
        const product = OffProduct(barcode: code, label: 'Product', kcal: 100);
        const entry = FoodEntry(
          id: 'original',
          date: _day,
          meal: 'dinner',
          label: 'Private label',
          source: FoodSource.barcode,
          foodKey: code,
          quantity: 50,
          kcal: 50,
          sodiumMg: 20,
          note: 'Private note',
          confirmed: true,
        );
        await t.runAsync(() async {
          await NutritionDb.putFoodDef(db, product.toDefRow());
          await NutritionDb.put(db, entry);
        });
        final copies = <String>[];
        final l = await _open(t, de, de ? 2 : 1, entry: entry);
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copies.add(call.arguments['text'] as String);
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await _tap(t, _key('food-report-barcode'));
        final reason = de ? 'Falsche Nährwerte' : 'Incorrect nutrients';
        await _tap(t, find.text(reason));
        expect(copies, isEmpty);
        await _tap(t, find.text(de ? 'Entwurf kopieren' : 'Copy draft'));
        expect(copies, ['Open Food Facts · $code · $reason']);
        await _tap(
          t,
          find.text(
            de ? 'Werte leeren und korrigieren' : 'Clear values and correct',
          ),
        );
        expect((await logged(t)).single.foodKey, code);
        expect(_key('food-report-barcode'), findsNothing);
        final energy = _field('${l.logFoodEnergyLabel} (kcal)');
        await _tap(t, energy);
        expect(t.widget<EditableText>(energy).controller.text, isEmpty);
        await t.enterText(energy, '42');
        await _tap(t, find.text(l.actionSave));
        final row = (await logged(t)).single;
        expect(
          (row.id, row.source, row.note),
          (entry.id, FoodSource.manual, entry.note),
        );
        expect(
          (row.foodKey, row.quantity, row.kcal, row.sodiumMg),
          (null, null, 42, null),
        );
        final cached = await t.runAsync(() => NutritionDb.foodDef(db, code));
        expect(cached?['kcal_100'], 100);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
