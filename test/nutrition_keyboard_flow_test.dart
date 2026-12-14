import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart'
    show BigButton, HealthChoice, Pressable;
import 'package:openstrap_edge/ui2/screens/journal_compose.dart'
    show OsTextField;
import 'package:openstrap_edge/ui2/screens/log_food.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:openstrap_edge/ui2/system_controls.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _height = 812.0;
const _inset = 320.0;
Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is OsTextField && w.label == label),
  matching: find.byType(EditableText),
);

Future<void> _shot(WidgetTester t, GlobalKey key, String name) async {
  final out = Platform.environment['NUTRITION_FLOW_IMAGES'];
  if (out == null) return;
  await t.runAsync(() async {
    await Directory(out).create(recursive: true);
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$out/$name.png').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

Future<void> _tap(WidgetTester t, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(target), alignment: .5);
    await settleLiveGuide(t);
  }
  expect(target.hitTestable(), findsOneWidget);
  await t.tap(target);
  await settleLiveGuide(t, frames: 16);
}

Future<void> _tab(WidgetTester t, String label) async {
  final segment = find.semantics.byPredicate(
    (node) =>
        node.label == label &&
        node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
  );
  final page = find.byType(NutritionScreen);
  for (var i = 0; i < 4 && segment.evaluate().isEmpty; i++) {
    await t.drag(page, const Offset(0, 400));
    await settleLiveGuide(t);
  }
  t.semantics.tap(segment);
  await settleLiveGuide(t, frames: 16);
}

Finder _action(String label) =>
    find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);

Future<void> _type(WidgetTester t, Finder field, String value) async {
  await _tap(t, field);
  t.view.viewInsets = const FakeViewPadding(bottom: _inset);
  expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue);
  await t.enterText(field, value);
  await settleLiveGuide(t);
  expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue);
}

Future<void> _keyboardClosed(WidgetTester t) async {
  t.view.resetViewInsets();
  await settleLiveGuide(t, frames: 20);
}

Future<LiveGuideApp> _mount(WidgetTester t, GlobalKey key) async {
  final app = await pumpLiveGuideApp(
    t,
    home: const Scaffold(body: NutritionScreen()),
    captureKey: key,
    locale: const Locale('de'),
    textScale: 1.3,
    size: const Size(375, _height),
    repo: LocalRepositoryImpl(getProfileMap: () => {}),
  );
  await settleLiveGuide(t, frames: 22);
  return app;
}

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
    dir = await Directory.systemTemp.createTemp('nutrition-keyboard-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'keyboard.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/keyboard.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  testWidgets(
    'protein-only meal and daily goal save, cancel and reopen with keyboard',
    (t) async {
      final key = GlobalKey();
      final app = await _mount(t, key);
      final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
      await _shot(t, key, '01-heute');
      expect(l.nutritionLogFood, 'Mahlzeit eintragen');
      // Today lists every meal slot with its own add row (MCI layout).
      await _tap(t, find.text(l.nutritionMealSnacks));
      expect(
        find.descendant(
          of: find.byType(LogFoodSheet),
          matching: find.text(l.nutritionLogFood),
        ),
        findsOneWidget,
      );
      final save = find.text(l.nutritionSaveMeal);
      expect(
        t
            .element(save)
            .getInheritedWidgetOfExactType<SystemControls>()
            ?.allowPlatformViews,
        isFalse,
      );
      expect(save.hitTestable(), findsOneWidget);
      await _shot(t, key, '02-schnellmahlzeit');
      await _type(t, _field(l.nutritionFoodName), 'Testquark');
      final protein = _field('${l.logFoodProteinLabel} (g)');
      await _type(t, protein, '24');
      expect(find.text(l.logFoodScanBarcode), findsNothing);
      debugPrint(
        'Maße bei Tastaturbeginn y=${_height - _inset}. '
        'Eiweiß ${t.getRect(protein)}, Speichern ${t.getRect(save)}.',
      );
      final mealAction = find.widgetWithText(BigButton, l.nutritionSaveMeal);
      expect(mealAction, findsOneWidget);
      expect(mealAction.hitTestable(), findsOneWidget);
      expect(protein.hitTestable(), findsOneWidget);
      expect(
        find.text('${l.logFoodProteinLabel} (g)').hitTestable(),
        findsOneWidget,
      );
      expect(
        t.getRect(protein).bottom,
        lessThanOrEqualTo(t.getRect(mealAction).top),
      );
      expect(t.getRect(mealAction).bottom, lessThanOrEqualTo(_height - _inset));
      await _shot(t, key, '03-eiweiss-tastatur');
      final press = await t.startGesture(t.getCenter(save));
      await t.pump(const Duration(milliseconds: 100));
      expect(
        t.widget<EditableText>(protein).focusNode.hasFocus,
        isTrue,
        reason: 'The keyboard must stay open until the save tap is released.',
      );
      await press.up();
      await settleLiveGuide(t, frames: 16);
      await _keyboardClosed(t);
      Future<FoodEntry> entry() async => (await t.runAsync(
        () => NutritionDb.entriesForDay(db, todayLabel()),
      ))!.single;
      final first = await entry();
      expect(
        (first.label, first.proteinG, first.kcal),
        ('Testquark', 24, null),
      );
      // The calorie card states the grams; with no goal there is no "of".
      expect(find.text('24 g'), findsOneWidget);
      await _shot(t, key, '04-ohne-ziel');
      await _tab(t, l.nutritionTabGoals);
      await _shot(t, key, '07a-ziele');
      final setGoal = find.text(l.nutritionSetTargetFix);
      expect(
        setGoal,
        findsOneWidget,
        reason: t
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join(' | '),
      );
      await _tap(t, setGoal);
      final proteinTarget = _field('${l.nutritionDailyProtein} (g)');
      expect(find.text('Kein Ziel'), findsNWidgets(2));
      await _shot(t, key, '07-ziele-leer');
      await _type(t, proteinTarget, '110');
      await _tap(t, _action(l.actionCancel));
      await _keyboardClosed(t);
      expect(app.state.user?['protein_target'], isNull);
      await _tap(t, setGoal);
      expect(t.widget<EditableText>(proteinTarget).controller.text, isEmpty);
      await _type(t, proteinTarget, '120');
      await _shot(t, key, '08-ziel-tastatur');
      final saveTarget = find.text(l.actionSave);
      expect(
        t
            .element(saveTarget)
            .getInheritedWidgetOfExactType<SystemControls>()
            ?.allowPlatformViews,
        isFalse,
      );
      expect(saveTarget.hitTestable(), findsOneWidget);
      expect(t.getRect(saveTarget).bottom, lessThanOrEqualTo(_height - _inset));
      await t.tap(saveTarget);
      await _keyboardClosed(t);
      expect(app.state.user?['protein_target'], 120);
      await _tab(t, l.nutritionTabToday);
      final left = find.text('24 / 120 g');
      await Scrollable.ensureVisible(t.element(left), alignment: .5);
      await settleLiveGuide(t);
      expect(left.hitTestable(), findsOneWidget);
      await _shot(t, key, '09-mit-ziel');
      await _tab(t, l.nutritionTabGoals);
      await _tap(t, find.text(l.nutritionEditAction));
      expect(t.widget<EditableText>(proteinTarget).controller.text, '120');
      await _shot(t, key, '10-ziel-wieder-geoeffnet');
      await _type(t, proteinTarget, '130');
      await _tap(t, _action(l.actionCancel));
      await _keyboardClosed(t);
      expect(app.state.user?['protein_target'], 120);
      await _tap(t, find.text(l.nutritionEditAction));
      expect(t.widget<EditableText>(proteinTarget).controller.text, '120');
      await _type(t, proteinTarget, '130');
      await _tap(t, saveTarget);
      await _keyboardClosed(t);
      await _tab(t, l.nutritionTabToday);
      expect(find.text('24 / 130 g'), findsOneWidget);
      final row = find.widgetWithText(FoodRow, 'Testquark');
      await _tap(t, row);
      expect(t.widget<EditableText>(protein).controller.text, '24');
      await _type(t, protein, '31');
      await _shot(t, key, '05-mahlzeit-korrektur');
      await _tap(t, _action(l.logFoodClose));
      await _keyboardClosed(t);
      expect((await entry()).proteinG, 24);
      await _tap(t, row);
      expect(t.widget<EditableText>(protein).controller.text, '24');
      await _type(t, protein, '28');
      await _tap(t, find.text(l.actionSave));
      await _keyboardClosed(t);
      final edited = await entry();
      expect((edited.id, edited.proteinG, edited.kcal), (first.id, 28, null));
      await _tap(t, row);
      expect(t.widget<EditableText>(protein).controller.text, '28');
      await _shot(t, key, '06-mahlzeit-wieder-geoeffnet');
      await _tap(t, _action(l.logFoodClose));
      await _tap(t, find.text(l.nutritionMealBreakfast));
      await _tap(t, save);
      final breakfast = find.widgetWithText(FoodRow, l.logFoodBreakfast);
      expect(find.text(l.logFoodBreakfast), findsOneWidget);
      expect(
        find.descendant(
          of: breakfast,
          matching: find.text(l.logFoodBareOccasion),
        ),
        findsOneWidget,
      );
      await Scrollable.ensureVisible(t.element(breakfast), alignment: .45);
      await settleLiveGuide(t);
      await _shot(t, key, '11-fruehstueck-eine-zeile');
      await _tap(t, breakfast);
      expect(find.text(l.logFoodEditTitle), findsOneWidget);
      expect(
        t.widget<EditableText>(_field(l.nutritionFoodName)).controller.text,
        l.logFoodBreakfast,
      );
      await _tap(t, _action(l.logFoodClose));
      final addBreakfast = find.widgetWithText(TextButton, l.nutritionAddAction);
      expect(
        t.getSemantics(addBreakfast).label,
        '${l.nutritionLogFood} · ${l.logFoodBreakfast}',
      );
      await _tap(t, addBreakfast);
      expect(
        t.widget<EditableText>(_field(l.nutritionFoodName)).controller.text,
        isEmpty,
      );
      expect(
        t
            .widget<HealthChoice>(
              find.widgetWithText(HealthChoice, l.logFoodBreakfast),
            )
            .selected,
        isTrue,
      );
      final name = _field(l.nutritionFoodName);
      await _type(t, name, 'Testapfel');
      await _type(t, protein, '24');
      await _tap(t, save);
      await _keyboardClosed(t);
      final meals = (await t.runAsync(
        () => NutritionDb.entriesForDay(db, todayLabel()),
      ))!;
      final original = meals.singleWhere((e) => e.label == l.logFoodBreakfast);
      final added = meals.singleWhere((e) => e.label == 'Testapfel');
      expect(added.id, isNot(original.id));
      expect((original.proteinG, original.kcal), (null, null));
      expect((added.meal, added.proteinG, added.kcal), ('breakfast', 24, null));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'large keyboard keeps the selected meal above the food name and protein',
    (t) async {
      final key = GlobalKey();
      await pumpLiveGuideApp(
        t,
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => LogFoodSheet.show(c, meal: 'breakfast'),
              child: const Text('Öffnen'),
            ),
          ),
        ),
        captureKey: key,
        locale: const Locale('de'),
        textScale: 2,
        size: const Size(375, _height),
        repo: LocalRepositoryImpl(getProfileMap: () => {}),
      );
      await _tap(t, find.text('Öffnen'));
      final l = AppLocalizations.of(t.element(find.byType(LogFoodSheet)))!;
      expect(find.text(l.nutritionQuickMealHint), findsOneWidget);
      final food = _field(l.nutritionFoodName);
      final protein = _field('${l.logFoodProteinLabel} (g)');
      final selected = find.widgetWithText(TextButton, l.logFoodBreakfast);
      final save = find.text(l.nutritionSaveMeal);
      await _type(t, food, 'Testapfel');
      for (final (field, filename) in [
        (food, '12-name-tastatur-2x'),
        (protein, '13-eiweiss-tastatur-2x'),
      ]) {
        if (field == protein) await _type(t, protein, '24');
        final energy = find.byWidgetPredicate(
          (w) => w is OsTextField && w.label == '${l.logFoodEnergyLabel} (kcal)',
        );
        final hint = find.descendant(
          of: energy,
          matching: find.text(l.logFoodUnknownHint),
        );
        final hintParagraph = t.renderObject<RenderParagraph>(hint);
        expect(hintParagraph.didExceedMaxLines, isFalse);
        expect(
          hintParagraph.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(hintParagraph.size.width + .5),
          reason: 'The full energy placeholder fits inside the field.',
        );
        expect(find.text(l.nutritionQuickMealHint), findsNothing);
        expect(selected.hitTestable(), findsOneWidget);
        expect(field.hitTestable(), findsOneWidget);
        expect(save.hitTestable(), findsOneWidget);
        expect(t.getRect(selected).bottom, lessThan(t.getRect(field).top));
        expect(t.getRect(field).bottom, lessThan(t.getRect(save).top));
        expect(t.getRect(save).bottom, lessThan(_height - _inset));
        final paragraph = t.renderObject<RenderParagraph>(save);
        final bounds = paragraph.getBoxesForSelection(TextSelection(
          baseOffset: 0, extentOffset: l.nutritionSaveMeal.length,
        ));
        expect(bounds, hasLength(1), reason: 'Save fits above the keyboard at 200%.');
        await _shot(t, key, filename);
      }
      await _tap(t, selected);
      expect(t.widget<EditableText>(protein).focusNode.hasFocus, isFalse);
      await _keyboardClosed(t);
      await _tap(t, find.text(l.logFoodLunch));
      expect(
        t
            .widget<HealthChoice>(
              find.widgetWithText(HealthChoice, l.logFoodLunch),
            )
            .selected,
        isTrue,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
