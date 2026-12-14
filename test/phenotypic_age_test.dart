import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/phenotypic_panel.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/health_history.dart';
import 'package:openstrap_edge/ui2/screens/phenotypic_age_screen.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

const _draw = <PhenoInput, PhenoReading>{
  PhenoInput.age: (value: 50.0, unit: 'years'),
  PhenoInput.albumin: (value: 45.0, unit: 'g/L'),
  PhenoInput.creatinine: (value: 88.4, unit: 'µmol/L'),
  PhenoInput.fastingGlucose: (value: 5.0, unit: 'mmol/L'),
  PhenoInput.crp: (value: 0.2, unit: 'mg/dL'),
  PhenoInput.lymphocytes: (value: 30.0, unit: '%'),
  PhenoInput.mcv: (value: 90.0, unit: 'fL'),
  PhenoInput.rdwCv: (value: 13.0, unit: '%'),
  PhenoInput.alkalinePhosphatase: (value: 70.0, unit: 'U/L'),
  PhenoInput.whiteCells: (value: 6.0, unit: '10⁹/L'),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Synthetic fixture, reference computed via the full 120-month CDF and
  // inverse in Levine 2018 Supplement 1, independently of the reduced form.
  test('Levine S1, natural log of mg/dL CRP, equivalent units', () {
    expect(phenotypicAge(_draw), closeTo(43.526357980005415, 1e-10));
    expect(
      phenotypicAge({
        ..._draw,
        PhenoInput.albumin: (value: 4.5, unit: 'g/dL'),
        PhenoInput.creatinine: (value: 1.0, unit: 'mg/dL'),
        PhenoInput.fastingGlucose: (value: 90.091, unit: 'mg/dL'),
        PhenoInput.crp: (value: 2.0, unit: 'mg/L'),
        PhenoInput.whiteCells: (value: 6.0, unit: '10³/µL'),
      }),
      closeTo(43.526357980005415, 1e-10),
    );
    expect(
      phenotypicAge({..._draw, PhenoInput.crp: (value: 2.0, unit: 'mg/dL')}),
      closeTo(45.96263167680168, 1e-10),
    );
  });

  test('all ten inputs are required, finite, positive and unit checked', () {
    for (final f in PhenoInput.values) {
      expect(phenotypicAge(Map.of(_draw)..remove(f)), isNull);
      for (final invalid in [double.nan, double.infinity, -1.0, 0.0, 1e9]) {
        expect(
          phenotypicAge({..._draw, f: (value: invalid, unit: _draw[f]!.unit)}),
          isNull,
        );
      }
      for (final unit in ['', 'unknown']) {
        expect(
          phenotypicAge({..._draw, f: (value: _draw[f]!.value, unit: unit)}),
          isNull,
        );
      }
    }
    expect(
      phenotypicAge({
        ..._draw,
        PhenoInput.lymphocytes: (value: 100.1, unit: '%'),
      }),
      isNull,
    );
    expect(
      phenotypicAge({..._draw, PhenoInput.rdwCv: (value: 13.0, unit: 'fL')}),
      isNull,
    );
    expect(
      phenotypicAge({
        ..._draw,
        PhenoInput.creatinine: (value: 88.4, unit: 'mg/dL'),
      }),
      isNull,
    );
    expect(
      phenotypicAge({
        ..._draw,
        PhenoInput.creatinine: (value: 2000.0, unit: 'µmol/L'),
      }),
      isNull,
    );
  });

  test('individual ages 20–84 only, plausible dated comparisons', () {
    double? age(double n) =>
        phenotypicAge({..._draw, PhenoInput.age: (value: n, unit: 'years')});
    expect(age(20), closeTo(16.775401400401364, 1e-10));
    expect(age(84), closeTo(73.84410877022337, 1e-10));
    for (final n in [19.0, 50.5, 85.0]) {
      expect(age(n), isNull);
    }
    final first = DateTime(2024, 3, 31);
    expect(compatibleDrawAges(first, 49, DateTime(2024, 4), 50), isTrue);
    expect(compatibleDrawAges(first, 49, DateTime(2024, 4), 51), isFalse);
    expect(compatibleDrawAges(first, 49, DateTime(2025, 3, 31), 49), isFalse);
    expect(compatibleDrawAges(first, 49, first, 49), isFalse);
  });

  group('local panels', () {
    setUpAll(() async {
      await loadFonts();
      await r2OpenDb('phenotypic_age_test.db');
    });
    tearDownAll(LocalDb.close);
    setUp(() async {
      final db = await LocalDb.instance;
      await db.delete('lab_result');
      await db.delete('lab_marker_def');
    });

    const day = '2024-03-31';
    Future<void> put(String d, String marker, double value, String unit) =>
        LocalDb.putLabResult(
          marker: marker,
          takenOn: d,
          value: value,
          unit: unit,
          note: 'keep',
        );
    Future<void> save(String d, {double age = 50}) =>
        PhenotypicPanel.empty(d).save(
          {..._draw, PhenoInput.age: (value: age, unit: 'years')},
          highSensitivity: false,
          de: true,
        );

    test(
      'never pool dates, invent a unit or use an unconfirmed draw',
      () async {
        for (final e in _draw.entries) {
          await put(
            e.key == PhenoInput.age ? '2024-04-01' : day,
            e.key.marker,
            e.value.value,
            e.value.unit,
          );
        }
        await put('2024-02-31', 'creatinine', 1, 'mg/dL');
        await put('9999-12-31', 'creatinine', 1, 'mg/dL');
        final split = await PhenotypicPanel.load();
        expect(split, hasLength(2));
        expect(split.last.missing, [PhenoInput.age]);
        expect(split.map((p) => p.estimate), [null, null]);
        await put(day, PhenoInput.age.marker, 50, 'years');
        final panel = (await PhenotypicPanel.load()).last;
        expect(panel.complete, isTrue);
        expect(panel.estimate, isNull);
        await put(day, 'creatinine', 1, '');
        expect((await PhenotypicPanel.load()).last.invalid, [
          PhenoInput.creatinine,
        ]);
        await expectLater(save('9999-12-31'), throwsArgumentError);
      },
    );

    test(
      'atomic raw rows, stale editor, subsequent correction and deletion',
      () async {
        await put(day, 'crp_hs', 2, 'mg/L');
        final before = (await PhenotypicPanel.load()).single;
        final data = {
          ..._draw,
          PhenoInput.crp: before.reading(PhenoInput.crp)!,
        };
        await before.save(data, highSensitivity: true, de: false);
        final panel = (await PhenotypicPanel.load()).single;
        expect(panel.estimate, closeTo(43.52635798, 1e-8));
        final rows = await LocalDb.labResults();
        expect(rows, hasLength(10));
        expect(
          rows.singleWhere((r) => r['marker'] == 'crp_hs')['note'],
          'keep',
        );
        expect(
          rows.singleWhere(
            (r) => r['marker'] == PhenoInput.age.marker,
          )['value'],
          50,
        );
        expect(await LocalDb.labMarkerDefs(), hasLength(7));
        await put(day, 'creatinine', 1.5, 'mg/dL');
        expect((await PhenotypicPanel.load()).single.estimate, isNull);
        await expectLater(
          panel.save(data, highSensitivity: true, de: true),
          throwsStateError,
        );
        expect(
          (await LocalDb.labResults(marker: 'creatinine')).single['value'],
          1.5,
        );
        await put(day, PhenoInput.crp.marker, .2, 'mg/dL');
        expect((await PhenotypicPanel.load()).single.ambiguous, isTrue);
        await LocalDb.deleteLabResult(PhenoInput.albumin.marker, day);
        expect((await PhenotypicPanel.load()).single.estimate, isNull);
      },
    );

    for (final de in [true, false]) {
      testWidgets(
        'empty history to dated entry, de=$de',
        (t) async {
          final locale = Locale(de ? 'de' : 'en');
          await pumpLiveGuideApp(
            t,
            locale: locale,
            textScale: de ? 2 : 1,
            size: const Size(375, 812),
            home: Scaffold(
              body: Builder(
                builder: (c) => CupertinoButton(
                  onPressed: () => showHealthHistory(c),
                  child: const Text('Open'),
                ),
              ),
            ),
          );
          Future<void> tap(Finder f) async {
            if (f.evaluate().isEmpty) {
              await t.scrollUntilVisible(
                f,
                210,
                scrollable: find.byType(Scrollable).first,
              );
            }
            await Scrollable.ensureVisible(t.element(f), alignment: .5);
            await settleLiveGuide(t);
            await t.tap(f.hitTestable());
            await settleLiveGuide(t);
          }

          await tap(find.text('Open'));
          await tap(find.byKey(const ValueKey('healthspan-phenoage')));
          expect(find.byType(PhenoAgeScreen), findsOneWidget);
          expect(find.byKey(const ValueKey('pheno-change')), findsNothing);
          await tap(find.byKey(const ValueKey('pheno-add')));
          await t.tap(
            find.text(lookupAppLocalizations(locale).actionDone).hitTestable(),
          );
          await settleLiveGuide(t);
          final age = find.byKey(const ValueKey('pheno-input-age'));
          expect(t.widget<CupertinoTextField>(age).controller!.text, isEmpty);
          await t.enterText(age, '19');
          await t.pump();
          expect(
            find.textContaining(de ? 'Eingabebereich' : 'Input limits'),
            findsOneWidget,
          );
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );

      testWidgets(
        'dated lab trend and change with a partial newer panel, de=$de',
        (t) async {
          await t.runAsync(() async {
            await save(day, age: 49);
            await save('2025-03-31');
            await put('2025-04-01', 'creatinine', 1, 'mg/dL');
          });
          await pumpLiveGuideApp(
            t,
            locale: Locale(de ? 'de' : 'en'),
            textScale: de ? 2 : 1,
            size: const Size(375, 812),
            home: const PhenoAgeScreen(),
          );
          final delta = find.byKey(const ValueKey('pheno-change'));
          expect(t.widget<Text>(delta).data, contains(de ? '+0,9' : '+0.9'));
          expect(t.widget<ChartFrame>(find.byType(ChartFrame)).series, [
            closeTo(42.63465942735196, 1e-9),
            closeTo(43.526357980005415, 1e-9),
          ]);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }
  });
}
