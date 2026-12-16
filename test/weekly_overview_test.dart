import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/screens/growth_food_data.dart';
import 'package:openstrap_edge/ui2/screens/weekly_data.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:openstrap_edge/ui2/screens/metric_detail.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

class _Repo extends GuideFakeRepo {
  bool stale = false, fail = false;
  @override
  Future<Map<String, dynamic>> getDayStrain(String date) async {
    if (fail) throw StateError('offline');
    return {
      ...await super.getDayStrain(date),
      'steps': 9400,
      'served_date': stale ? dayLabelBefore(date, 1) : date,
    };
  }

  @override
  Future<Map<String, dynamic>> getToday() async => {
    ...await super.getToday(),
    'status': {
      'today_day': todayLabel(),
      'overnight_day': todayLabel(),
      'overnight_state': 'ready',
    },
    'sleep': {'duration_min': 430},
    'step_goal': 7000,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('weekly_overview_test.db');
  });
  tearDownAll(LocalDb.close);
  test(
    'a Sunday workout finishing on Monday appears once in its start week',
    () async {
      final db = await LocalDb.instance;
      final start =
          DateTime(2026, 3, 29, 23, 55).millisecondsSinceEpoch ~/ 1000;
      for (final source in ['whoop', 'manual']) {
        await db.insert('sessions', {
          'id': source,
          'start_ts': start,
          'end_ts': start + 600,
          'type': 'weight_training',
          'status': 'done',
          'source': source,
          'private': 0,
          'created_at': start,
        });
      }
      await LocalDb.saveStrengthSets('manual', [
        {'exercise_key': 'bench_press', 'reps': 10, 'rpe': 8, 'set_index': 1},
      ]);
      final before = DateTime(2026, 3, 29, 23, 59, 59);
      final after = DateTime(2026, 3, 30, 1);
      expect((await GrowthWeek.load(before)).loggedDays, 0);
      final last = await GrowthWeek.load(before, completedThrough: after);
      expect(last.loggedDates, {'2026-03-29'});
      expect(last.done, isNotEmpty);
      expect((await GrowthWeek.load(after)).loggedDays, 0);
    },
  );
  test(
    'local weeks cross DST and year boundaries, completed days use session start',
    () {
      for (final now in [
        DateTime(2026, 3, 29, 15),
        DateTime(2026, 10, 25, 11),
        DateTime(2027, 1, 1),
      ]) {
        final dates = weekDates(now);
        expect(dates.first.weekday, 1);
        expect(dates.last.weekday, 7);
        expect(dates.map(dayLabelOf).toSet().length, 7);
        expect(
          weekDates(now, previous: true).last,
          DateTime(dates.first.year, dates.first.month, dates.first.day - 1),
        );
        final start =
            dates[1]
                .subtract(const Duration(minutes: 10))
                .millisecondsSinceEpoch ~/
            1000;
        final row = {
          'session_start': start,
          'session_end': start + 1200,
          'reps': 7,
        };
        final result = GrowthWeek.fromRows(
          [
            row,
            row,
            {
              ...row,
              'session_start': start - 86400,
              'session_end': start - 86000,
            },
          ],
          now,
          importedDays: {dayLabelOf(dates.first), '2020-01-01', '2099-12-01'},
        );
        expect(result.loggedDates, {dayLabelOf(dates.first)});
        expect(result.loggedDays, 1);
      }
    },
  );
  test(
    'zero is evidence, incomplete and malformed zones never make a total',
    () {
      const bins = {'z1': 1, 'z2': 0, 'z3': 2, 'z4': 0, 'z5': 0};
      for (final v in [null, double.nan, double.infinity, -1, 1.5, '1']) {
        expect(dayZoneMinutes({...bins, 'z2': v}), isNull);
      }
      expect(dayZoneMinutes(bins), [1, 0, 2, 0, 0]);
      expect(weekProgress([null, -2, double.nan], 4), (
        hits: null,
        logged: 0,
        total: null,
      ));
      expect(weekProgress([null, 0, 3, 9], 3), (hits: 2, logged: 3, total: 12));
      expect(weekProgress([0], null), (hits: null, logged: 1, total: 0));
    },
  );
  test(
    'automatic goals never leak stale manual values and water remains independent',
    () {
      const profile = {
        'growth_goals': true,
        'protein_target': 160,
        'water_target_ml': 2200,
      };
      expect(nutritionTarget(profile, null, 'protein_target'), isNull);
      expect(nutritionTarget(profile, null, 'water_target_ml'), 2200);
      expect(
        nutritionTarget({'water_target_ml': 6001}, null, 'water_target_ml'),
        isNull,
      );
      expect(
        nutritionTarget({'protein_target': 160}, null, 'protein_target'),
        160,
      );
    },
  );
  test(
    'rejects stale zones, retains current steps and incomplete protein while offline',
    () async {
      final repo = _Repo()..stale = true;
      final app = AppState.forTesting()..repo = repo;
      addTearDown(app.dispose);
      final db = await LocalDb.instance;
      for (final id in ['p1', 'p2']) {
        await NutritionDb.put(
          db,
          FoodEntry(
            id: id,
            date: todayLabel(),
            meal: 'breakfast',
            label: 'Müsli',
            atTs: localDayStartSec(todayLabel())! + 3600,
            proteinG: id == 'p1' ? 34.5 : null,
            kcal: 120,
          ),
        );
      }
      final now = DateTime.now();
      final w = await readWeeklyData(app, now);
      expect(w.days.every((d) => d.low == null && d.high == null), isTrue);
      final today = w.days[now.weekday - 1];
      expect(w.days.where((d) => d.strain != null), [today]);
      expect(today.strain?.value, 9.4);
      expect(today.steps, 6842);
      expect(w.stepGoal, 7000);
      expect(today.protein!.isFloor, isTrue);
      expect(today.protein!.value, 34.5);
      repo.fail = true;
      expect((await readWeeklyData(app, now)).bandFailed, isTrue);
      repo.fail = false;
      repo.stale = false;
      final previous = await readWeeklyData(app, now, previous: true);
      expect(
        previous.days.every(
          (d) =>
              d.steps == 9400 &&
              d.low == 141 &&
              d.high == 17 &&
              d.protein?.value == null,
        ),
        isTrue,
      );
    },
  );
  test('a month selection reads that week and never supplies current goals', () async {
    final app = AppState.forTesting()..repo = _Repo();
    addTearDown(app.dispose);
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    final old = DateTime(2024, 2, 29);
    final history = await readWeeklyData(app, DateTime.now(), historyDay: old);
    expect(history.days.map((d) => d.date), weekDates(old));
    expect(history.days[3].date, old);
    expect(history.targets, isEmpty);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Heute opens both weeks, updates zone goals only after confirmation at ${scale}x',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          repo: _Repo(),
          locale: const Locale('de'),
          textScale: scale,
          size: const Size(375, 812),
        );
        try {
          Prefs.setInt('week.zone13', 0);
          Future<void> tap(Finder f) async {
            await Scrollable.ensureVisible(t.element(f), alignment: .5);
            await settleLiveGuide(t);
            await t.tap(f.hitTestable());
            await settleLiveGuide(t);
          }

          final open = find.text('Meine Woche');
          await t.scrollUntilVisible(
            open,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tap(open);
          await settleLiveGuide(t, frames: 18);
          expect(find.text('≈ 6.842'), findsOneWidget);
          expect(find.text('141 / 17 min'), findsOneWidget);
          await tap(find.text('Schrittkarte ansehen'));
          expect(find.text('Schrittkarte teilen'), findsOneWidget);
          expect(find.text('≈ 6842'), findsOneWidget);
          Navigator.of(t.element(find.text('Schrittkarte teilen'))).pop();
          await settleLiveGuide(t);
          await tap(find.text('Vorwoche'));
          await settleLiveGuide(t);
          expect(find.text('TAGESMITTEL'), findsOneWidget);
          expect(find.text('987 min'), findsOneWidget);
          await tap(find.byKey(const ValueKey('week-day-0')));
          expect(find.text('≈ 9.400'), findsOneWidget);
          await tap(find.text('Diese Woche'));
          await settleLiveGuide(t);
          await tap(find.text('Zonen 1–3'));
          await t.enterText(find.byType(EditableText).last, '150');
          await t.pump();
          expect(find.text('— → 150 min'), findsOneWidget);
          await tap(find.text('Abbrechen'));
          expect(Prefs.getInt('week.zone13', 0), 0);
          await tap(find.text('Zonen 1–3'));
          await t.enterText(find.byType(EditableText).last, '10081');
          await t.pump();
          expect(find.textContaining('oder leer lassen'), findsOneWidget);
          await t.enterText(find.byType(EditableText).last, '150');
          await t.pump();
          await tap(find.text('Übernehmen'));
          expect(Prefs.getInt('week.zone13', 0), 150);
          expect(find.textContaining(' / 150 min'), findsOneWidget);
          await tap(find.text('Zonen 1–3'));
          await t.enterText(find.byType(EditableText).last, '');
          await t.pump();
          await tap(find.text('Ziel entfernen'));
          expect(Prefs.getInt('week.zone13', 0), 0);
          await tap(find.text('Protein').last);
          await settleLiveGuide(t);
          expect(
            t.widget<NutritionScreen>(find.byType(NutritionScreen)).openGoals,
            isTrue,
          );
          app.navigator.pop();
          await settleLiveGuide(t, frames: 18);
          await tap(find.text('Schritte').last);
          await settleLiveGuide(t);
          expect(
            t.widget<MetricDetail>(find.byType(MetricDetail)).metricKey,
            'steps',
          );
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
        }
      },
    );
  }
}
