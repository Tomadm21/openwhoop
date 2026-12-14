import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/data/med_store.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart' show OsTextField;
import 'package:openstrap_edge/ui2/screens/nutrition_macros.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_overview.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

class _WaterRepo extends GuideFakeRepo {
  Map<String, JournalMetricValue> values = {'weight_kg': JournalMetricValue(70)};

  @override
  Future<Map<String, JournalMetricValue>> getJournalMetrics(String date) async =>
      values;

  @override
  Future<void> postJournalMetrics(
    String date,
    Map<String, JournalMetricValue> fields,
  ) async {
    values = fields;
  }
}

Future<void> _waitFor(WidgetTester t, Finder f) async {
  for (var i = 0; i < 80 && f.evaluate().isEmpty; i++) {
    await settleLiveGuide(t, frames: 2);
  }
  expect(f, findsOneWidget);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await _waitFor(t, f);
  if (f.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(t.element(f), alignment: .5);
    await settleLiveGuide(t);
  }
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await settleLiveGuide(t, frames: 12);
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is OsTextField && w.label == label),
  matching: find.byType(EditableText),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('presets only split explicit energy and lose their label on edits', () {
    for (final profile in MacroProfile.values) {
      for (final bad in <double?>[null, -1, 0, double.nan, double.infinity]) {
        expect(profile.preview(bad), isNull);
      }
      if (profile == MacroProfile.custom) {
        expect(profile.preview(2000), isNull);
        continue;
      }
      expect(profile.protein + profile.carbs + profile.fat, 100);
      final grams = profile.preview(2125)!;
      final total = 4 * (grams['protein_target']! + grams['carbs_target']!) +
          9 * grams['fat_target']!;
      expect(total, closeTo(2125, .86));
      final values = {'kcal_target': 2125.0, ...grams};
      expect(MacroProfile.resolve(profile.name, values), profile);
      values['fat_target'] = values['fat_target']! + 1;
      expect(MacroProfile.resolve(profile.name, values), MacroProfile.custom);
    }
    expect(MacroProfile.balanced.preview(2000), {
      'protein_target': 100,
      'carbs_target': 250,
      'fat_target': 66.7,
    });
  });

  test('no salt imputation, invalid values do not hide known zero or floors', () {
    final entries = [
      FoodEntry(
        id: 'a', date: todayLabel(), meal: 'lunch', label: 'A',
        sugarG: 0, fibreG: 4, satFatG: double.nan, sodiumMg: 400,
      ),
      FoodEntry(
        id: 'b', date: todayLabel(), meal: 'snack', label: 'B',
        sugarG: 0, fibreG: -1,
      ),
    ];
    expect(ExtraNutrient.sugar.total(entries).complete, isTrue);
    expect(ExtraNutrient.sugar.total(entries).value, 0);
    expect(ExtraNutrient.fibre.total(entries).isFloor, isTrue);
    expect(ExtraNutrient.fibre.total(entries).value, 4);
    expect(ExtraNutrient.satFat.total(entries).value, isNull);
    expect(ExtraNutrient.sodium.total(entries).value, 400);
    expect(ExtraNutrient.salt.total(entries).value, isNull);
    expect(ExtraNutrient.selected([]), isEmpty);
    expect(glassSize(-10), 250);
    expect(glassSize(330), 330);
  });

  late Directory dir;
  late Database db;
  setUpAll(() async {
    await loadFonts();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('nutrition-mci-');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  setUp(() async {
    LocalDb.dbName = 'nutrition-mci.db';
    db = await LocalDb.instance;
  });
  tearDown(() async {
    await LocalDb.close();
    await databaseFactory.deleteDatabase('${dir.path}/nutrition-mci.db');
  });
  tearDownAll(() => dir.delete(recursive: true));

  testWidgets('DE 2x preview is a draft, grams remain editable', (t) async {
    final app = await pumpLiveGuideApp(
      t,
      home: const Scaffold(body: NutritionScreen(openGoals: true)),
      textScale: 2,
      locale: const Locale('de'),
      size: const Size(375, 812),
    );
    final l = AppLocalizations.of(t.element(find.byType(NutritionScreen)))!;
    final open = find.text(l.nutritionSetTargetFix);
    final energy = _field('${l.nutritionDailyEnergy} (kcal)');
    final protein = _field('${l.nutritionDailyProtein} (g)');
    Future<void> preview() async {
      await _tap(t, open);
      await _tap(t, energy);
      await t.enterText(energy, '2000');
      await t.pump();
      await _tap(t, find.text('Makroprofil · Benutzerdefiniert'));
      expect(find.textContaining('Kohlenhydrate 50 % · 250 g'), findsOneWidget);
      await _tap(t, find.text('Ausgewogen'));
      expect(t.widget<EditableText>(protein).controller.text, '100');
      expect(t.widget<EditableText>(_field('Fett pro Tag (g)')).controller.text, '66,7');
      expect(app.state.user?['macro_profile'], isNull);
    }
    await preview();
    await t.binding.handlePopRoute();
    await settleLiveGuide(t);
    expect(app.state.user?['kcal_target'], isNull);
    await preview();
    await _tap(t, protein);
    await t.enterText(protein, '111');
    await t.pump();
    expect(find.text('Makroprofil · Benutzerdefiniert'), findsOneWidget);
    await _tap(t, find.text(l.actionSave));
    expect(app.state.user?['protein_target'], 111);
    expect(app.state.user?['fat_target'], 66.7);
    expect(app.state.user?['macro_profile'], 'custom');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('daily settings persist and water still edits the journal', (t) async {
    final repo = _WaterRepo();
    final app = await pumpLiveGuideApp(
      t,
      home: const Scaffold(body: NutritionScreen()),
      repo: repo,
      locale: const Locale('de'),
    );
    await _tap(t, find.text('Glasgröße · 250 ml'));
    await _tap(t, find.text('330 ml'));
    await _tap(t, find.descendant(
      of: find.byType(NutritionSettings),
      matching: find.byType(CupertinoSwitch),
    ).first);
    final l = AppLocalizations.of(t.element(find.byType(NutritionSettings)))!;
    await _tap(t, find.text(l.actionSave));
    await _waitFor(t, find.text('Glasgröße · 330 ml'));
    expect(app.state.user?['nutrition_nutrients'], ['fibre', 'satFat', 'sodium']);
    expect(app.state.user?['water_glass_ml'], 330);
    expect(find.text('Zucker'), findsNothing);
    await t.ensureVisible(find.text(l.nutritionWaterLabel));
    await settleLiveGuide(t);
    await _tap(t, find.bySemanticsLabel('Wasser hinzufügen, 330 Milliliter'));
    expect(repo.values['water_ml']?.value, 330);
    expect(repo.values['weight_kg']?.value, 70);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('supplement decisions share Wellness history and isolate medication', (t) async {
    const med = MedDef(key: 'custom_a', label: 'A');
    await t.runAsync(() => MedDb.putDef(db, med));
    await pumpLiveGuideApp(t, home: const Scaffold(body: NutritionScreen()));
    await _tap(t, find.text('Supplements'));
    final name = _field('Supplement name');
    await _tap(t, name);
    await t.enterText(name, 'A');
    await t.pump();
    await _tap(t, find.text('Add supplement'));
    await _waitFor(t, find.text('Mark taken'));
    final defs = (await t.runAsync(() => MedDb.defs(db)))!;
    final item = defs.singleWhere((d) => d.kind == 'supplement');
    expect(item.key, isNot(med.key));
    expect(defs.singleWhere((d) => d.key == med.key).kind, 'medication');
    Future<DoseState> state() async {
      final day = todayLabel();
      final doses = (await t.runAsync(() => MedDb.dosesForDay(db, day)))!;
      expect(doses[med.key], isNull);
      return slotsForDay([item], day, doses, now: DateTime.now()).single.state;
    }
    await _tap(t, find.text('Mark taken'));
    await _waitFor(t, find.text('Undo entry'));
    expect(await state(), DoseState.taken);
    await _tap(t, find.text('Skip'));
    await _waitFor(t, find.textContaining('· Skipped'));
    expect(await state(), DoseState.skipped);
    await _tap(t, find.text('Undo entry'));
    await _waitFor(t, find.textContaining('· Not logged'));
    expect(await state(), isNot(anyOf(DoseState.skipped, DoseState.taken)));
    await _tap(t, find.text('Mark taken'));
    await _waitFor(t, find.text('Undo entry'));
    await _tap(t, find.text('Remove from list'));
    await _tap(t, find.text('Remove'));
    final active = (await t.runAsync(() => MedDb.defs(db)))!;
    expect(active.single.key, med.key);
    expect(await state(), DoseState.taken);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
