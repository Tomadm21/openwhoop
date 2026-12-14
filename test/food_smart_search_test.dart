import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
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
  if (f.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(f), alignment: .5);
    await t.pumpAndSettle();
  }
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await settleLiveGuide(t, frames: 14);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('printed units remain separate from consumption and nutrient lines', () {
    for (final (raw, amount, unit, name) in [
      ('4 x 125 g', 125, 'g', null),
      ('2 Stück à 45 g', 45, 'g', null),
      ('3 pieces of 60 g', 60, 'g', null),
      ('Joghurt 4 × 125 g', 125, 'g', 'Joghurt'),
      ('Nettofüllmenge: 0,75 l ℮', 750, 'ml', null),
      ('Serving size (35 g)', 35, 'g', null),
      ('250g Müsli', 250, 'g', 'Müsli'),
      ('2 Eier', 2, 'piece', 'Eier'),
      ('6 Stück', 6, 'piece', null),
      ('3 pcs', 3, 'piece', null),
      ('1 portion', 1, 'portion', null),
      ('12 slices', 12, 'slice', null),
      ('Portionsgröße 125,5 ml', 125.5, 'ml', null),
      ('Net Wt. 1.5 kg', 1500, 'g', null),
    ]) {
      final result = parseFoodLabelAmount(raw)!;
      expect(
        (result.line, result.amount, result.unit, result.name),
        (raw, amount, unit, name),
        reason: raw,
      );
    }
    for (final bad in [
      '100 g',
      'per 100 g',
      'je 100 ml',
      'pro 100g',
      'Protein 5 g',
      '8 g Eiweiß',
      'davon Zucker 1g',
      'Fat 12 g',
      '0 × 45 g',
      '1,000 g',
      '0 ml',
      '10-20 g',
      '20 kcal',
      '2 tablets',
      'about 60 g',
      'Joghurt 120g 130g',
      '2 x 0g',
      '99 g - 125 g',
      '~100 g',
      '300 g / 2',
      '1.5 pieces',
      '-12 g',
      '1 000 g',
      '12g Protein',
      '100 g je Portion',
      'Protein: 12 g',
    ]) {
      expect(parseFoodLabelAmount(bad), isNull, reason: bad);
    }
    final labels = foodLabelAmounts([
      'Netto 500 g',
      'Protein',
      '12 g',
      '4 x 125 g',
      '100g',
      'je 100 g',
      '5 Stück',
      '5 Stück',
    ]);
    expect(labels.map((v) => v.amount), [500, 125, 5]);
    expect(
      foodSuggestions({
        'text': [
          'Energie 220 kcal',
          '2 Eier',
          '6 Stück',
          'Skyr 500g',
          'Protein 12 g',
        ],
      }, de: true),
      ['Eier', 'Skyr'],
    );
  });

  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('food-search-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'smart.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/smart.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<List<FoodEntry>> logged(WidgetTester t) async =>
      (await t.runAsync(() => NutritionDb.entriesForDay(db, _day)))!;

  Future<AppLocalizations> open(WidgetTester t, bool de) async {
    await pumpLiveGuideApp(
      t,
      locale: Locale(de ? 'de' : 'en'),
      size: const Size(375, 812),
      textScale: de ? 2 : 1,
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => LogFoodSheet.show(c, date: _day, meal: 'dinner'),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await _tap(t, find.text('Open'));
    await _tap(t, _key('food-smart-search'));
    return AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
  }

  for (final de in [true, false]) {
    testWidgets(
      'review OCR, edit and save once ${de ? 'de 2x' : 'en 1x'}',
      (t) async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(_camera, (call) async {
          expect(call.method, 'suggestNames');
          return {
            'labels': [de ? 'yogurt' : 'egg'],
            'text': ['Protein 15 g', '240 kcal', 'Netto 450 g'],
            'amountText': [
              de ? '4 × 125 g' : '6 pieces',
              'Protein 15 g',
              '240 kcal',
            ],
          };
        });
        addTearDown(() => messenger.setMockMethodCallHandler(_camera, null));
        final l = await open(t, de);
        await _tap(t, _key('food-camera'));
        final name = de ? 'Joghurt' : 'Egg';
        await _tap(t, find.text(name));
        expect(_key('food-use-label-1'), findsNothing);
        final use = de ? 'Menge übernehmen' : 'Use amount';
        final apply = find.byWidgetPredicate(
          (w) => w is BigButton && w.label == use,
        );
        expect(t.widget<BigButton>(apply).onTap, isNull);
        await _tap(t, _key('food-use-label-0'));
        if (de) {
          expect(t.widget<BigButton>(apply).onTap, isNull);
          final measure = _field('Bezugsmenge (g)');
          expect(t.widget<EditableText>(measure).controller.text, '125');
          await t.enterText(measure, '120');
          await t.enterText(_field('Anzahl oder Anteil'), '0,5');
        } else {
          final count = _field('Amount eaten');
          expect(t.widget<EditableText>(count).controller.text, '6');
          await t.enterText(count, '2');
        }
        await t.pumpAndSettle();
        await _tap(t, find.text(use));
        expect(await logged(t), isEmpty);
        await _tap(t, find.text(l.nutritionSaveMeal));
        final row = (await logged(t)).single;
        expect((row.quantity, row.unit), de ? (60, 'g') : (2, 'piece'));
        expect(
          (row.label, row.source, row.confirmed),
          (name, FoodSource.photo, true),
        );
        expect((row.kcal, row.proteinG, row.foodKey), (null, null, null));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'create menu and editable search text never save on selection',
    (t) async {
      final l = await open(t, false);
      await _tap(t, _key('food-create'));
      expect(find.text('New recipe'), findsOneWidget);
      expect(find.text('New food'), findsOneWidget);
      await _tap(t, find.text('Quick entry'));
      await _tap(t, _key('food-smart-search'));
      await t.enterText(_field(l.logFoodSearchLabel), '2 eggs');
      await settleLiveGuide(t, frames: 12);
      await _tap(t, _key('food-use-search'));
      expect(
        t.widget<EditableText>(_field(l.nutritionFoodName)).controller.text,
        '2 eggs',
      );
      expect(_key('review-portions'), findsOneWidget);
      expect(await logged(t), isEmpty);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
