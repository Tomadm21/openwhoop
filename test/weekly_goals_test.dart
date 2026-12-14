import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/weekly_data.dart';
import 'package:openstrap_edge/ui2/screens/weekly_goals.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';

WeekTargets _goals(int steps) => (
  strength: 4,
  steps: steps,
  protein: 130.0,
  water: 2200.0,
  automatic: false,
  low: 180,
  high: null,
);

WeekDayLog _day(DateTime date, double protein, {bool partial = false}) => (
  date: date,
  strength: false,
  steps: 8000,
  water: null,
  protein: NutrientTotal(protein, 1, partial ? 1 : 0),
  low: null,
  high: null,
  estimatedZones: false,
  recovery: null,
  sleep: null,
  strain: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test(
    'only observed local dates compare, same-day edits replace and partial totals cannot prove misses',
    () async {
      final dates = weekDates(DateTime(2026, 3, 29));
      expect(
        await Future.wait([
          WeekGoalHistory.observe(dates.first, _goals(7100)),
          WeekGoalHistory.observe(dates[2], _goals(9000)),
          WeekGoalHistory.observe(dates.last, _goals(8200)),
          WeekGoalHistory.observe(dates.last, _goals(7300)),
        ]),
        everyElement(isTrue),
      );
      await Prefs.reload();
      final history = WeekGoalHistory.load()!;
      expect(history, {
        '2026-03-23': _goals(7100),
        '2026-03-25': _goals(9000),
        '2026-03-29': _goals(7300),
      });
      final logs = [
        _day(dates.first, 110, partial: true),
        _day(dates[1], 150),
        _day(dates[2], 130, partial: true),
        _day(dates.last, 105),
      ];
      expect(dailyGoalProgress(logs, history, (d) => d.steps, (g) => g.steps), (
        hits: 2,
        compared: 3,
      ));
      expect(
        dailyGoalProgress(
          logs,
          history,
          (d) => d.protein?.value,
          (g) => g.protein,
          protein: true,
        ),
        (hits: 1, compared: 2),
      );
      expect(dailyGoalProgress(logs, history, (d) => d.water, (g) => g.water), (
        hits: 0,
        compared: 0,
      ));
      expect(dailyGoalProgress(logs, null, (d) => d.steps, (g) => g.steps), (
        hits: 0,
        compared: 0,
      ));
    },
  );

  test(
    'recurring journal goals have effective dates across DST, pauses and year boundaries',
    () async {
      final dates = weekDates(DateTime(2026, 10, 25));
      final blank = BehaviorPlan.load()!;
      expect(await blank.save(dates[1], tag: 'Lesen', days: 3), isTrue);
      expect(await blank.save(dates[1], tag: 'stale', days: 4), isFalse);
      final first = BehaviorPlan.load()!;
      expect(await first.save(dates[2], tag: 'LESEN', days: 1), isFalse);
      expect(
        await first.save(dates[2], before: 'Lesen', tag: 'Lesen', days: 5),
        isTrue,
      );
      expect(
        await BehaviorPlan.load()!.save(dates[3], before: 'Lesen'),
        isTrue,
      );
      expect(
        await BehaviorPlan.load()!.save(dates[5], tag: 'Lesen', days: 2),
        isTrue,
      );
      expect(
        await BehaviorPlan.load()!.save(
          DateTime(2027, 1, 1),
          before: 'Lesen',
          tag: 'Spazieren',
          days: 1,
        ),
        isTrue,
      );
      await Prefs.reload();
      final plan = BehaviorPlan.load()!;
      expect(plan.on('2026-10-19'), isEmpty);
      expect(plan.on('2026-10-20'), {'Lesen': 3});
      expect(plan.on('2026-10-21'), {'Lesen': 5});
      expect(plan.on('2026-10-22'), isEmpty);
      expect(plan.on('2026-12-31'), {'Lesen': 2});
      expect(plan.on('2027-01-01'), {'Spazieren': 1});
      final journal = {
        for (final day in dates) dayLabelOf(day): {'Lesen'},
        '2026-10-26': {'Lesen'},
      };
      expect(plan.confirmed('Lesen', dates, dayLabelOf(dates[5]), journal), [
        dates[1],
        dates[2],
        dates[5],
      ]);
      expect(plan.confirmed('Lesen', dates, dayLabelOf(dates.last), journal), [
        dates[1],
        dates[2],
        dates[5],
        dates.last,
      ]);
      expect(
        plan.confirmed('Lesen', dates, dayLabelOf(dates.last), {}),
        isEmpty,
      );
    },
  );

  test(
    'invalid restored goals survive reads and subsequent save attempts',
    () async {
      final now = DateTime(2026, 12, 31);
      final plan = BehaviorPlan.load()!;
      for (final days in [-1, 0, 8]) {
        expect(await plan.save(now, tag: 'Read', days: days), isFalse);
      }
      for (final tag in ['', ' ', 'a\nb', 'a' * 65]) {
        expect(await plan.save(now, tag: tag, days: 3), isFalse);
      }
      for (final bad in [
        true,
        'bad',
        '[]',
        '{"2026-02-31":{}}',
        '{"2026-12-01":{"Read":8}}',
        '{"2026-12-01":{"Read":1.5}}',
      ]) {
        SharedPreferences.setMockInitialValues({
          BehaviorPlan.key: bad,
          WeekGoalHistory.key: bad,
        });
        await Prefs.reload();
        expect(BehaviorPlan.load(), isNull);
        expect(WeekGoalHistory.load(), isNull);
        expect(await plan.save(now, tag: 'Read', days: 3), isFalse);
        expect(await WeekGoalHistory.observe(now, _goals(8000)), isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.get(BehaviorPlan.key), bad);
        expect(prefs.get(WeekGoalHistory.key), bad);
      }
    },
  );

  for (final throws in [true, false]) {
    test(
      'rejected save restores both the preference cache and disk, throws=$throws',
      () async {
        final now = DateTime(2026, 12, 31);
        final original = SharedPreferencesStorePlatform.instance;
        addTearDown(() => SharedPreferencesStorePlatform.instance = original);
        for (final key in [WeekGoalHistory.key, BehaviorPlan.key]) {
          SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
            original,
            key: key,
            throws: throws,
          );
          Future<bool> save() => key == WeekGoalHistory.key
              ? WeekGoalHistory.observe(now, _goals(9000))
              : BehaviorPlan.load()!.save(now, tag: 'Walk', days: 5);
          expect(await save(), isFalse);
          expect(Prefs.getString(key, '{}'), '{}');
          await Prefs.reload();
          expect(Prefs.getString(key, '{}'), '{}');
          expect(await save(), isTrue);
        }
      },
    );
  }
}
