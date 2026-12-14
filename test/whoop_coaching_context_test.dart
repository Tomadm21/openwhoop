import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/whoop_coaching_history.dart';
import 'package:openstrap_edge/import/whoop_import.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/screens/growth_nutrition.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'German export informs coaching across a measured day and repeat imports',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues({});
      final tmp = Directory.systemTemp.createTempSync('whoop-context-');
      await databaseFactory.setDatabasesPath(tmp.path);
      addTearDown(() async {
        await LocalDb.close();
        tmp.deleteSync(recursive: true);
      });
      final now = DateTime(2026, 12, 10, 19);
      final today = dayLabelOf(now);
      final db = await LocalDb.instance;
      await LocalDb.putDayResult(
        dayId: today,
        algoVersion: 1,
        payloadJson: '{"scalars":{"strain":4}}',
        windowJson: '{}',
        source: 'band',
        series: {'strain': 4},
      );
      final oldDay = dayLabelBefore(today, 1)!;
      await LocalDb.putDayResult(
        dayId: oldDay,
        algoVersion: kAlgoVersion,
        payloadJson: '{"scalars":{"steps":945}}',
        windowJson: '{}',
        source: 'band',
        series: {'steps': 945},
      );
      File csv(String name, String contents) =>
          File('${tmp.path}/$name.csv')..writeAsStringSync(contents);
      final daily = csv(
        'zyklen',
        [
          'Startzeit des Zyklus,Beginn des Aufwachens,Tagesbelastung,Erholungswert %,Verbrannte Energie (cal),Schlafdauer (Min.),Durchschnittliche HF (Schläge pro Minute),Max HF (Schläge pro Minute),Schlafleistung %,Schlafdefizit (Min.),Schlafbeständigkeit %,Deep (SWS) duration (min),REM duration (min)',
          for (var i = 1; i <= 10; i++)
            '2026-12-${i.toString().padLeft(2, '0')} 01:00:00,2026-12-${i.toString().padLeft(2, '0')} 07:00:00,${i == 10 ? 19 : 8},${i == 10 ? 28 : 70},${i == 10 ? 400 : 2400},400,65,161,84,0,72,80,100',
        ].join('\n'),
      );
      final workout = csv(
        'sport',
        'Startzeit des Trainings,Endzeit des Trainings,Name der Aktivität,Durchschnittliche HF (Schläge pro Minute),Max HF (Schläge pro Minute),Dauer (Min.),HF-Zone 1 %,HF-Zone 2 %,HF-Zone 3 %,HF-Zone 4 %,HF-Zone 5 %\n2026-12-10 14:00:00,2026-12-10 15:00:00,Gewichtheben,137,176,50,10,20,30,20,10',
      );
      final journal = csv(
        'log',
        'Startzeit des Zyklus,Fragetext,Beantwortet mit Ja,Anmerkungen\n2026-12-10 01:00:00,Hattest du Muskelkater?,true,Beine',
      );
      for (var i = 0; i < 2; i++) {
        final r = await WhoopImporter.importFiles([
          journal.path,
          workout.path,
          daily.path,
        ]);
        expect(r.skippedExistingDays, 2);
        expect(r.journalDays, 1);
        expect(r.workouts, i == 0 ? 1 : 0);
      }
      final workoutRow = (await db.query('sessions', where: "source = 'whoop'")).single;
      expect(workoutRow['avg_hr'], 137);
      expect(workoutRow['whoop_zone0_min'], isNull);
      expect(workoutRow['zone_min_json'], '[5.0,10.0,15.0,10.0,5.0]');
      final h = await WhoopCoachingHistory.load(db, now);
      expect(h.strain, 19);
      expect(h.lowRecovery, isTrue);
      expect(h.highLoad, isTrue);
      expect(h.reportedSore, isTrue);
      expect(h.journal.single.note, 'Beine');
      final repo = LocalRepositoryImpl(getProfileMap: () => {});
      for (final (key, value) in [
        ('cycleAvgHr', 65), ('cycleMaxHr', 161), ('performance', 84),
        ('sleepDebt', 0), ('consistency', 72), ('restorativeMin', 180),
        ('restorativePct', 45), ('recovery', 28), ('strain', 19),
      ]) {
        final series = await repo.getChart('whoop_$key', from: localDayStartSec(today),
            to: now.millisecondsSinceEpoch ~/ 1000);
        expect((series['points'] as List).single['v'], value, reason: key);
      }
      expect((await repo.getChart('whoop_inBedMin'))['points'], isEmpty);
      expect((await repo.getDayStrain(today))['strain'], 4);
      final mixed = await repo.getDayStrain(oldDay);
      expect(mixed['strain'], 8);
      expect(mixed['strain_source'], 'whoop_export');
      expect(mixed['steps'], 945);
      final s = await LocalDb.metricSeries('strain', measuredOnly: true);
      expect(s.single['value'], 4);
      final review = GrowthReview(
        lifts: const {},
        energy: const NutrientMean(null, 0, 0),
        protein: const NutrientMean(null, 0, 0),
        whoop: h,
      );
      expect(
        review.advice(gymA, GymFocus.balanced, 3, null).move,
        CoachMove.bandHold,
      );
      final week = GrowthWeek.fromRows(
        [
          {
            'session_end': now.millisecondsSinceEpoch ~/ 1000,
            'reps': 8,
            'rpe': 8,
            'exercise_key': 'bench_press',
          },
        ],
        now,
        importedDays: h.strengthDays,
      );
      expect(week.loggedDays, 1);
      expect(week.done, isNotEmpty);
      final plan = growthNutrition(
        profile: {'age': 30},
        window: NutritionWindow([]),
        weights: {},
        burned: {},
        worn: {},
        whoopEnergy: h.energyHistory,
        today: today,
      );
      expect((plan.kcal, plan.basis), (2520, EnergyBasis.whoop));
      final later = await WhoopCoachingHistory.load(db, DateTime(2027, 2, 1));
      expect(later.journal, isNotEmpty);
      expect(later.reportedSore, isFalse);
      expect(later.strain, isNull);
      expect(later.energyHistory, isEmpty);
    },
  );
}
