import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/screens/growth_nutrition.dart';

void main() {
  LoggedSet lift(int reps, {int? effort = 8, double? kg = 50}) => LoggedSet(
    'bench_press',
    reps,
    rpe: effort,
    loadKg: kg,
    at: DateTime(2026, 12, 1),
  );
  SetTarget next(
    List<LoggedSet> previous, {
    bool easy = false,
    List<LoggedSet> today = const [],
  }) => nextSetTarget(
    previous: previous,
    today: today,
    setCount: 2,
    stepKg: 2.5,
    easy: easy,
  );

  test('alternating plans contain selectable lifts', () {
    expect(nextGymPlan({}), gymA);
    expect(
      nextGymPlan({
        'bench_press': [lift(8)],
      }),
      gymB,
    );
    expect(
      nextGymPlan({
        'lat_pulldown': [lift(8)],
      }),
      gymA,
    );
    for (final k in [...gymA, ...gymB]) {
      expect(exerciseByKey(k), isNotNull);
    }
  });
  test('only completed comparable sets with reserve support progression', () {
    expect(next([]), (reps: 8, kg: null, rule: LiftRule.first));
    expect(next([lift(12), lift(12)]), (
      reps: 8,
      kg: 52.5,
      rule: LiftRule.addLoad,
    ));
    expect(next([lift(10), lift(9)]).reps, 10);
    for (final sets in [
      [lift(12)],
      [lift(12), lift(12, effort: null)],
      [lift(12, kg: 40), lift(12)],
      [lift(12, kg: 10), lift(12, kg: 10)],
    ]) {
      expect(next(sets).rule, LiftRule.repeat);
    }
    expect(next([lift(12), lift(12)], easy: true).rule, LiftRule.repeat);
  });
  test('bad sets cannot seed a load or justify an increase', () {
    for (final bad in [
      lift(12, kg: double.nan),
      lift(12, kg: -1),
      lift(12, kg: 501),
      lift(0),
      lift(201),
      lift(12).copyWith(holdSec: 30),
    ]) {
      expect(next([lift(12), bad]), (reps: 8, kg: null, rule: LiftRule.first));
      expect(next([lift(12)], today: [bad]).kg, isNull);
      expect(next([bad, lift(12)]).rule, LiftRule.repeat);
    }
    for (final other in [
      lift(12, effort: 0),
      lift(12, effort: 11),
      lift(12).copyWith(exerciseKey: 'squat'),
    ]) {
      expect(next([other, lift(12)]).rule, LiftRule.repeat);
    }
    expect(
      nextSetTarget(
        previous: [lift(12)],
        today: [],
        setCount: -1,
        stepKg: 2.5,
      ).rule,
      LiftRule.repeat,
    );
  });

  test('one rep in reserve does not trigger a reduction', () {
    final hard = lift(10, effort: 9);
    expect(next([hard, hard]), (reps: 10, kg: 50.0, rule: LiftRule.repeat));
    expect(next([], today: [hard]).reps, 10);
    final top = lift(12, effort: 9);
    expect(next([top, top]).rule, LiftRule.addLoad);
    expect(next([top, top], easy: true).rule, LiftRule.repeat);
    expect(next([lift(12, effort: 10), top]).rule, LiftRule.repeat);
  });

  test('each priority adds two direct sets to one lift on A and B', () {
    for (final focus in GymFocus.values.where((f) => f != GymFocus.balanced)) {
      for (final plan in [gymA, gymB]) {
        final targets = plan.map((lift) => focus.setsFor(lift, 3));
        expect(targets.where((n) => n == 5), hasLength(1));
        expect(targets.where((n) => n == 3), hasLength(4));
        for (final lift in plan) {
          expect(focus.setsFor(lift, 2), focus.setsFor(lift, 3) - 1);
        }
      }
    }
    expect(GymFocus.fromStored(null), GymFocus.balanced);
    expect(GymFocus.fromStored('unknown'), GymFocus.balanced);
    expect(GymFocus.chest.setsFor('unmapped_exercise', 2), 2);
  });

  test('actual sets today override history, bodyweight stays bodyweight', () {
    expect(next([lift(12), lift(12)], today: [lift(9, effort: 10, kg: null)]), (
      reps: 8,
      kg: null,
      rule: LiftRule.ease,
    ));
  });
  const profile = {
    'age': 30,
    'weight_kg': 80,
    'height_cm': 180,
    'sex': 'm',
    'growth_activity': 1.55,
  };
  const today = '2026-12-22';
  String date(int day) => '2026-12-${day.toString().padLeft(2, '0')}';
  NutritionDay day(int i) => rollupDay(date(i), [
    FoodEntry(
      id: 'd$i',
      date: date(i),
      meal: 'dinner',
      label: 'Daily log',
      kcal: 2500,
      atTs: DateTime(2026, 12, i, 19).millisecondsSinceEpoch ~/ 1000,
    ),
  ], today: today);
  GrowthNutrition goals({
    Map<String, dynamic> user = profile,
    List<NutritionDay> days = const [],
    Map<String, double> weights = const {},
    Map<String, double> burned = const {},
    Map<String, double> worn = const {},
  }) => growthNutrition(
    profile: user,
    window: NutritionWindow(days),
    weights: weights,
    burned: burned,
    worn: worn,
    today: today,
  );

  test('first-day estimate requires supplied activity and adult profile', () {
    final g = goals();
    expect(g.basis, EnergyBasis.profile);
    expect(g.protein, 128);
    expect(g.kcal, (1780 * 1.55 * 1.05).round());
    expect(
      (g.fat! * 9 + g.protein! * 4 + g.carbs! * 4 - g.kcal!).abs(),
      lessThanOrEqualTo(2),
    );
    expect(goals(user: {'age': 30, 'weight_kg': 80}).kcal, isNull);
    expect(goals(user: {...profile, 'age': 17}).protein, isNull);
  });
  test('wear estimate excludes ongoing and short days', () {
    final burn = {
      date(18): 2400.0,
      date(19): 2400.0,
      date(20): 2400.0,
      today: 300.0,
    };
    final wear = {for (final k in burn.keys) k: 1440.0};
    expect(
      goals(burned: burn, worn: {...wear, date(18): 1379.0}).basis,
      EnergyBasis.profile,
    );
    expect(goals(burned: burn, worn: wear).kcal, 2520);
  });
  test('three weeks of confirmed intake and weights can calibrate kcal', () {
    final days = [for (var i = 1; i <= 21; i++) day(i)];
    final weights = {for (var i = 1; i <= 21; i++) date(i): 80.0};
    expect(goals(days: days, weights: weights).kcal, 2600);
    expect(
      goals(
        days: days,
        weights: {...weights, for (var i = 15; i <= 21; i++) date(i): 80.8},
      ).kcal,
      2400,
    );
    expect(
      goals(days: days, weights: {date(1): 80.0}).basis,
      EnergyBasis.profile,
    );
    expect(
      goals(days: days.sublist(1), weights: weights).basis,
      EnergyBasis.profile,
    );
  });
}
