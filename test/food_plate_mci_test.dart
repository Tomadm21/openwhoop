import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoAlertDialog;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart' show BigButton;
import 'package:openstrap_edge/ui2/screens/journal_compose.dart'
    show OsTextField;
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _day = '2025-03-10';
const _camera = MethodChannel('openstrap/food_capture');

// Synthetic 100 × 100 image, two rectangles (40 × 60 and 20 × 60).
final _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAGQAAABkCAIAAAD/gAIDAAAAsElEQVR42u3cQQ0AIAwEwZrDE96qBQMEEVjgUeAzyQq4jICLNYcOCwSwYMGCBQsWAliwYMGCBQsBLFiwYMGChaAMK3v70r1VsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggULFixYsGDBggXLcQ8sWLBgwRIsWLBgwYIlWLBgwYIFS7BgPWoDJZonqcOxmjIAAAAASUVORK5CYII=',
);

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
  await settleLiveGuide(t, frames: 10);
}

Future<void> _mark(WidgetTester t, List<Offset> marks) async {
  final image = _key('food-plate-image');
  await Scrollable.ensureVisible(t.element(image), alignment: .5);
  await t.pumpAndSettle();
  final rect = t.getRect(image);
  for (final p in marks) {
    await t.tapAt(rect.topLeft + Offset(rect.width * p.dx, rect.height * p.dy));
    await t.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('food-plate-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'plate.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/plate.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<List<FoodEntry>> logged(WidgetTester t) async =>
      (await t.runAsync(() => NutritionDb.entriesForDay(db, _day)))!;

  Future<AppLocalizations> open(WidgetTester t, {required bool de}) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_camera, (call) async {
      expect(call.method, 'suggestNames');
      expect(call.arguments, isNull);
      return {
        'preview': _picture,
        if (de) 'labels': ['bread'],
        if (de) 'amountText': ['Netto 500 g', 'Protein 5 g'],
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_camera, null));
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
    final l = AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
    await _tap(t, _key('food-smart-search'));
    await _tap(t, _key('food-camera'));
    if (de) {
      await _tap(t, find.text('Brot'));
      expect(_key('food-use-label-0'), findsOneWidget);
      expect(_key('food-use-label-1'), findsNothing);
    } else {
      await _tap(t, find.text('Enter a name'));
      final dialog = find.byType(CupertinoAlertDialog);
      await t.enterText(
        find.descendant(of: dialog, matching: find.byType(EditableText)),
        'Bread',
      );
      await _tap(
        t,
        find.descendant(of: dialog, matching: find.text('Continue')),
      );
    }
    await _tap(t, _key('food-mark-photo'));
    expect(find.byType(FoodPlatePortionPage), findsOneWidget);
    expect(_key('food-plate-image'), findsOneWidget);
    return l;
  }

  testWidgets(
    'DE 2x compares outlines, requires confirmation, saves one marked estimate',
    (t) async {
      final l = await open(t, de: true);
      final review = _key('food-plate-review');
      expect(t.widget<BigButton>(review).onTap, isNull);
      await _mark(t, const [
        Offset(.1, .2),
        Offset(.5, .2),
        Offset(.5, .8),
        Offset(.1, .8),
      ]);
      await _tap(t, _key('food-plate-eaten'));
      await _mark(t, const [
        Offset(.6, .2),
        Offset(.8, .2),
        Offset(.8, .8),
        Offset(.6, .8),
      ]);
      final grams = _field('Gewicht der Referenz (g)');
      expect(t.widget<EditableText>(grams).controller.text, isEmpty);
      await t.enterText(grams, '120');
      await t.pump();
      expect(t.widget<BigButton>(review).onTap, isNull);
      await _tap(t, _key('food-plate-comparable'));
      expect(find.textContaining('≈ 60 g'), findsOneWidget);
      await t.enterText(grams, '-1');
      await t.pump();
      expect(t.widget<BigButton>(review).onTap, isNull);
      await t.enterText(grams, '120,0');
      await t.pump();
      await _tap(t, review);
      expect(
        t.widget<EditableText>(_field('Verzehrte Menge')).controller.text,
        '60',
      );
      expect(find.textContaining('Aus dem Foto geschätzt'), findsOneWidget);
      await _tap(t, find.text('Menge übernehmen'));
      expect(await logged(t), isEmpty);
      await _tap(t, find.text(l.nutritionSaveMeal));
      final row = (await logged(t)).single;
      expect((row.quantity, row.unit, row.label), (60, 'g', 'Brot'));
      expect(
        (row.source, row.confirmed, row.meal),
        (FoodSource.photo, true, 'dinner'),
      );
      expect(row.note, 'Portion per Flächenvergleich geschätzt.');
      expect(
        (row.kcal, row.proteinG, row.carbsG, row.fatG, row.foodKey),
        (null, null, null, null, null),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'EN 1x without recognition counts pieces, supports undo and manual correction',
    (t) async {
      final l = await open(t, de: false);
      await _tap(t, _key('food-plate-pieces'));
      await _mark(t, const [Offset(.3, .5), Offset(.7, .5), Offset(.9, .9)]);
      expect(find.text('3 pieces'), findsOneWidget);
      await _tap(t, _key('food-plate-undo'));
      expect(find.text('2 pieces'), findsOneWidget);
      await _tap(t, _key('food-plate-review'));
      final field = _field('Amount eaten');
      expect(t.widget<EditableText>(field).controller.text, '2');
      await _tap(t, _key('food-unit-g'));
      expect(t.widget<EditableText>(field).controller.text, isEmpty);
      await _tap(t, _key('food-unit-piece'));
      await t.enterText(field, '1.5');
      await t.pump();
      await _tap(t, find.text('Use amount'));
      expect(await logged(t), isEmpty);
      await _tap(t, find.text(l.nutritionSaveMeal));
      final row = (await logged(t)).single;
      expect((row.quantity, row.unit, row.label), (1.5, 'piece', 'Bread'));
      expect(
        (row.kcal, row.proteinG, row.note, row.foodKey),
        (null, null, '', null),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
