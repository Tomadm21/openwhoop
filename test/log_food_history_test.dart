import 'dart:io';
import 'package:flutter/services.dart';
import 'package:openstrap_edge/ui2/screens/food_capture.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/food_history.dart';
import 'package:openstrap_edge/data/food_templates.dart';
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart' show Pressable;
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart' show OsTextField;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _portion = FoodEntry(
  id: 'a',
  date: '2025-03-10',
  atTs: 123,
  meal: 'lunch',
  label: 'Müsli',
  foodKey: '12345',
  quantity: 75.5,
  proteinG: 8.125,
  carbsG: 20,
  fatG: 0,
  sugarG: 3,
  satFatG: 0,
  sodiumMg: 10,
  calciumMg: 9.16,
  confirmed: true,
  source: FoodSource.barcode,
  note: 'One occasion only',
);

Future<void> _tap(WidgetTester t, Finder target) async {
  // A large font can push the next sliver beyond the sheet's build cache.
  if (target.evaluate().isEmpty) {
    await t.dragUntilVisible(
      target,
      find.descendant(
        of: find.byType(LogFoodSheet),
        matching: find.byType(CustomScrollView),
      ),
      const Offset(0, -180),
      maxIteration: 10,
    );
    await t.pumpAndSettle();
  }
  if (target.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(target), alignment: .5);
    await t.pumpAndSettle();
  }
  expect(target.hitTestable(), findsOneWidget);
  await t.tap(target);
  await settleLiveGuide(t, frames: 12);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('log-food-history-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'history.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/history.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<List<FoodHistoryItem>> items(
    FoodHistoryFilter filter, {
    String query = '',
    int limit = 10,
  }) => foodHistory(db, filter: filter, query: query, limit: limit);
  const recent = FoodHistoryFilter.recent;
  const frequent = FoodHistoryFilter.frequent;
  const favorites = FoodHistoryFilter.favorites;

  Future<void> seed() async {
    await db.insert('food_entry', {
      ..._portion.toRow(1),
      'id': 'z',
      'quantity': 25,
      'kcal': 104,
    });
    await db.insert('food_entry', _portion.toRow(2));
    await db.insert('food_entry', {
      ..._portion.toRow(3),
      'id': 'b',
      'food_key': '67890',
    });
  }

  test(
    'latest portion wins per product, then frequency and deterministic ties',
    () async {
      await seed();
      for (final (id, label) in [
        ('c', 'Öl 50%_'),
        ('d', 'öl 50%_'),
        ('e', ' Öl 50%_ '),
      ]) {
        await db.insert(
          'food_entry',
          FoodEntry(
            id: id,
            date: '2025-03-11',
            meal: 'dinner',
            label: label,
          ).toRow(1),
        );
      }
      expect((await items(recent)).map((r) => r.entry.id), ['b', 'a', 'e']);
      expect((await items(frequent)).map((r) => (r.entry.id, r.count)), [
        ('e', 3),
        ('a', 2),
      ]);
      expect(
        (await items(recent, query: 'öl 50%_', limit: 1)).single.entry.id,
        'e',
      );
      expect(await items(recent, query: '50%a'), isEmpty);
      final latest = (await items(frequent, query: 'MÜSLI')).single.entry;
      expect((latest.quantity, latest.kcal), (75.5, null));
    },
  );

  test(
    'favorites follow the product and leave barcode data and the log alone',
    () async {
      await seed();
      await NutritionDb.putFoodDef(db, {
        'key': '12345',
        'label': 'Müsli',
        'source': 'barcode',
        'created_at': 1,
        'kcal_100': 240,
      });
      final first = (await items(frequent)).single;
      await first.setFavorite(db, true);
      expect((await items(favorites)).single.entry.id, 'a');
      expect((await items(recent)).first.favorite, isFalse);
      await db.insert('food_entry', {
        ..._portion.toRow(4),
        'id': 'new',
        'quantity': 29,
      });
      final saved = (await items(favorites)).single;
      expect(saved.entry.quantity, 29);
      await saved.setFavorite(db, false);
      expect(await items(favorites), isEmpty);
      expect((await NutritionDb.foodDef(db, '12345'))!['kcal_100'], 240);
      expect(await db.query('food_entry'), hasLength(4));
      await saved.setFavorite(db, true);
      await db.delete(
        'food_entry',
        where: 'food_key = ?',
        whereArgs: ['12345'],
      );
      expect(await items(favorites), isEmpty);
    },
  );

  test('unconfirmed photo cannot acquire totals by being repeated', () async {
    await db.insert('food_entry', {
      ..._portion.toRow(1),
      'source': 'photo',
      'confirmed': 0,
      'kcal': 500,
    });
    final row = (await items(recent)).single;
    final copy = row.forMeal(date: todayLabel(), meal: 'snack', atTs: null);
    expect(
      (copy.quantity, copy.proteinG, copy.kcal, copy.confirmed),
      (null, null, null, false),
    );
  });

  test('only explicit unambiguous amounts are separated', () {
    expect(parseFoodPortions('100 Gramm Müsli und 125,5 ml Milch'), [
      (name: 'Müsli', amount: 100.0, unit: 'g'),
      (name: 'Milch', amount: 125.5, unit: 'ml'),
    ]);
    expect(parseFoodPortions('Oats 90g, 1 serving Fruit salad').last,
        (name: 'Fruit salad', amount: 1.0, unit: 'portion'));
    for (final value in ['-1 g Brot', '0 ml Milch', '100 g Brot und Ei',
      '10g Apfel 10g', '1,000 g Brot', '20 kcal Brot', '100 g']) {
      expect(parseFoodPortions(value), isEmpty, reason: value);
    }
  });

  testWidgets('DE reviews all amounts before saving with matching local nutrients', (t) async {
    await pumpLiveGuideApp(t, locale: const Locale('de'), size: const Size(375, 812),
      textScale: 2,
      home: Scaffold(body: Builder(builder: (c) => TextButton(
        onPressed: () => LogFoodSheet.show(c, date: '2025-04-04', meal: 'lunch'),
        child: const Text('Open'),
      ))));
    await FoodLibrary.save(FoodTemplate(id: 'a', label: 'Milch', yieldAmount: 100,
      unit: 'ml', ingredients: [FoodIngredient(const FoodEntry(
        id: 'm', date: '', meal: '', label: 'Milch', quantity: 100, unit: 'ml', kcal: 50))]));
    await _tap(t, find.text('Open'));
    final l = AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
    final name = find.descendant(
      of: find.byWidgetPredicate((w) => w is OsTextField && w.label == l.nutritionFoodName),
      matching: find.byType(EditableText),
    );
    await _tap(t, name);
    await t.enterText(name, '50 g Müsli und 150 ml Milch');
    await t.pumpAndSettle();
    final review = find.byKey(const ValueKey('review-portions'));
    await _tap(t, review);
    await _tap(t, find.text('Eingabe bearbeiten'));
    expect((await t.runAsync(() => db.query('food_entry')))!, isEmpty);
    await _tap(t, review);
    await _tap(t, find.byKey(const ValueKey('confirm-portions')));
    await t.runAsync(() async { await db.query('food_entry'); });
    await settleLiveGuide(t, frames: 18);
    final rows = (await t.runAsync(() => db.query('food_entry', orderBy: 'id')))!.map(FoodEntry.fromRow).toList();
    expect(rows.map((e) => e.label), ['Müsli', 'Milch']);
    expect(rows.map((e) => e.unit), ['g', 'ml']);
    expect(rows.map((e) => e.kcal), [null, 75]);
    expect(rows.every((e) => e.proteinG == null && e.date == '2025-04-04' && e.meal == 'lunch'), isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('camera suggestions are local food names or selected packaging text', () {
    expect(foodSuggestions({
      'labels': ['person', 'dog', 'apple', 'ice_cream'],
      'text': ['Apfel', '12345678', '  Bio   Müsli ', null, ''],
    }, de: true), ['Apfel', 'Eis', 'Bio Müsli']);
  });

  testWidgets('camera cancellation and selection never log or infer nutrients', (t) async {
    const channel = MethodChannel('openstrap/food_capture');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'suggestNames');
      expect(call.arguments, isNull);
      return ++calls == 1 ? null : {'labels': ['banana'], 'text': ['Bio Banane']};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pumpLiveGuideApp(t, locale: const Locale('de'), size: const Size(375, 812),
      home: Scaffold(body: Builder(builder: (c) => TextButton(
        onPressed: () => LogFoodSheet.show(c, date: '2025-04-04'),
        child: const Text('Open'),
      ))));
    await _tap(t, find.text('Open'));
    final camera = find.byKey(const ValueKey('food-camera'));
    await _tap(t, camera);
    expect(find.text('Banane'), findsNothing);
    await _tap(t, camera);
    await _tap(t, find.text('Banane'));
    final fields = t.widgetList<EditableText>(find.byType(EditableText));
    expect(fields.map((f) => f.controller.text).where((v) => v.isNotEmpty), ['Banane']);
    expect((await t.runAsync(() => db.query('food_entry')))!, isEmpty);
    expect(calls, 2);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  for (final de in [false, true]) {
    testWidgets(
      'star, reopen favorites and log one portion (${de ? 'de 2x' : 'en 1x'})',
      (t) async {
        await t.runAsync(seed);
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
        Future<void> openHistory() async {
          await _tap(t, find.text('Open'));
          final l = AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
          if (de) await _tap(t, find.text(l.nutritionBarcodeOrHistory));
          await _tap(t, find.text(l.logFoodAgain));
        }

        await openHistory();
        expect(find.text(de ? 'Zuletzt' : 'Recent'), findsOneWidget);
        await _tap(t, find.text(de ? 'Häufig' : 'Frequent'));
        final row = find.widgetWithText(FoodRow, 'Müsli');
        expect(row, findsOneWidget);
        expect(find.textContaining(de ? '75,5 g' : '75.5 g'), findsOneWidget);
        expect(
          find.textContaining(de ? 'Energie —' : 'Energy —'),
          findsOneWidget,
        );
        final star = find.byWidgetPredicate(
          (w) =>
              w is Pressable &&
              w.semanticLabel ==
                  (de
                      ? 'Müsli zu Favoriten hinzufügen'
                      : 'Add Müsli to favorites'),
        );
        await _tap(t, star);
        expect(find.byType(LogFoodSheet), findsOneWidget);
        expect((await t.runAsync(() => db.query('food_entry')))!, hasLength(3));
        Navigator.of(t.element(row)).pop();
        await settleLiveGuide(t);
        await openHistory();
        await _tap(t, find.text(de ? 'Favoriten' : 'Favorites'));
        expect(row, findsOneWidget);
        await _tap(t, row);
        expect(find.byType(LogFoodSheet), findsNothing);
        final saved = (await t.runAsync(
          () => NutritionDb.entriesForDay(db, '2025-04-04'),
        ))!.single;
        expect(saved.id, isNot(_portion.id));
        expect(
          (saved.meal, saved.source, saved.foodKey, saved.confirmed),
          ('dinner', FoodSource.repeat, '12345', true),
        );
        expect(
          dayLabelOf(DateTime.fromMillisecondsSinceEpoch(saved.atTs! * 1000)),
          '2025-04-04',
        );
        expect(
          (
            saved.quantity,
            saved.unit,
            saved.kcal,
            saved.proteinG,
            saved.carbsG,
            saved.fatG,
            saved.fibreG,
          ),
          (75.5, 'g', null, 8.125, 20, 0, null),
        );
        expect(
          (
            saved.sugarG,
            saved.satFatG,
            saved.sodiumMg,
            saved.ironMg,
            saved.calciumMg,
            saved.note,
          ),
          (3, 0, 10, null, 9.16, ''),
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
