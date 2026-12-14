import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/screens/load_growth_review.dart';

void main() {
  final now = DateTime(2026, 12, 6);
  List<LiftVisit> visits(
    List<int> reps, {
    List<int>? effort,
    List<double>? loads,
    int sets = 3,
  }) => [
    for (final (i, rep) in reps.indexed)
      (
        day: DateTime(2026, 12, 6 - 7 * (3 - i)),
        first: (reps: rep, kg: loads?[i] ?? 50.0, effort: effort?[i] ?? 8),
        hardSets: sets,
        sameLoadReps: rep * sets,
      ),
  ];
  final flat = reviewVisits(visits([10, 10, 10, 10]), now);
  final down = reviewVisits(visits([12, 12, 10, 10]), now);
  GrowthReview review({
    Map<String, LiftReview>? lifts,
    int days = 6,
    double protein = 130,
    double energy = 2600,
    DayFeeling? feeling = DayFeeling.recovered,
    int? adjustment,
    int? readiness,
  }) => GrowthReview(
    lifts: lifts ?? {'bench_press': flat},
    energy: NutrientMean(energy, days, 0),
    protein: NutrientMean(protein, days, 0),
    kcalGoal: 2600,
    proteinGoal: 128,
    journalFeeling: feeling,
    trendAdjustment: adjustment,
    readiness: readiness,
  );
  CoachMove move(GrowthReview r, {DayFeeling? feeling}) =>
      r.advice(gymA, GymFocus.balanced, 3, feeling).move;

  test('two four-week windows can retain a tolerated higher dose with improving performance', () {
    final history = <LiftVisit>[
      for (final ago in [54, 44, 32, 24, 16, 8, 1])
        (day: now.subtract(Duration(days:ago)), first: (kg: ago >= 28 ? 50.0 : ago <= 8 ? 55.0 : 52.5, reps:10, effort:8),
         hardSets: ago >= 28 ? 3 : 4, sameLoadReps: ago >= 28 ? 30 : 40),
    ];
    final r = reviewVisits(history,now);
    expect(r.dose, (oldDays:3,newDays:4,oldMean:3.0,newMean:4.0,improving:true));
    expect(move(review(lifts:{'bench_press':r})),CoachMove.retainSet);
    expect(move(review(lifts:{'bench_press':r},readiness:20)),isNot(CoachMove.retainSet));
    expect(move(review(lifts:{'bench_press':r},protein:80)),CoachMove.nutrition);
    expect(reviewVisits(history.sublist(2),now).dose,isNull);
  });

  test(
    'consistent changes across both pairs, effort and load confounds abstain',
    () {
      expect(
        reviewVisits(visits([10, 9, 11, 12]), now).trend,
        LiftTrend.rising,
      );
      expect(down.trend, LiftTrend.falling);
      expect(flat.trend, LiftTrend.level);
      expect(
        reviewVisits([
          for (final (i, v) in flat.visits.indexed)
            (
              day: v.day,
              first: v.first,
              hardSets: v.hardSets,
              sameLoadReps: 30 + i,
            ),
        ], now).trend,
        LiftTrend.unclear,
      );
      expect(
        reviewVisits(
          visits([10, 10, 10, 10], loads: [50, 50, 52.5, 52.5]),
          now,
        ).trend,
        LiftTrend.rising,
      );
      expect(
        reviewVisits(
          visits([10, 10, 9, 9], loads: [50, 50, 52.5, 52.5]),
          now,
        ).trend,
        LiftTrend.unclear,
      );
      expect(
        reviewVisits(
          visits([10, 10, 11, 11], effort: [8, 8, 10, 10]),
          now,
        ).trend,
        LiftTrend.unclear,
      );
      expect(
        reviewVisits(
          visits([10, 10, 10, 10]),
          now.add(const Duration(days: 15)),
        ).trend,
        LiftTrend.unclear,
      );
      expect(
        reviewVisits([
          for (final v in visits([10, 10, 10, 10]))
            (day: now, first: v.first, hardSets: 3, sameLoadReps: 30),
        ], now).visits.length,
        1,
      );
    },
  );
  test('database rows retain first qualifying set per session in order', () {
    final end = now.millisecondsSinceEpoch ~/ 1000;
    Map<String, Object?> row(String id, int? effort, double? kg, int reps) => {
      'exercise_key': 'bench_press',
      'session_id': id,
      'session_end': end,
      'reps': reps,
      'load_kg': kg,
      'rpe': effort,
    };
    final result = reviewTrainingRows([
      row('a', 6, 20, 8),
      row('a', null, 50, 10),
      row('a', 8, 50, 9),
      row('a', 9, 55, 8),
      row('b', 8, 80, 2),
      row('c', 8, null, 8),
    ], now);
    expect(result['bench_press']!.visits.single.first, (
      kg: 50.0,
      reps: 9,
      effort: 8,
    ));
    expect(result['bench_press']!.visits.single.hardSets, 2);
  });
  test(
    'one bounded volume trial requires comparable plateau, coverage, recovery and completed volume',
    () {
      final r = review();
      expect(r.advice(gymA, GymFocus.balanced, 3, null), (
        move: CoachMove.trialSet,
        lift: 'bench_press',
      ));
      expect(move(review(days: 4)), CoachMove.reviewLift);
      expect(move(review(feeling: null)), CoachMove.reviewLift);
      expect(move(review(readiness: 28)), CoachMove.reviewLift);
      expect(
        move(
          review(
            lifts: {
              'bench_press': reviewVisits(
                visits([10, 10, 10, 10], sets: 2),
                now,
              ),
            },
          ),
        ),
        CoachMove.reviewLift,
      );
      expect(
        move(
          review(
            lifts: {
              'bench_press': reviewVisits(
                visits([10, 10, 10, 10], sets: 4),
                now,
              ),
            },
          ),
        ),
        CoachMove.reviewLift,
      );
      expect(move(review(adjustment: -100)), CoachMove.reviewLift);
      expect(move(review(lifts: {})), CoachMove.baseline);
    },
  );
  test(
    'under-recovery or sustained multi-lift decline can reduce training; a band value alone cannot',
    () {
      final falling = {'bench_press': down, 'barbell_row': down};
      expect(move(review(lifts: falling, readiness: 27)), CoachMove.lighter);
      expect(move(review(lifts: falling)), CoachMove.hold);
      expect(move(review(lifts: {}, readiness: 27)), CoachMove.baseline);
      expect(move(review(), feeling: DayFeeling.tired), CoachMove.lighter);
    },
  );
  test(
    'full food/weight records redirect a plateau to nutrition; partial logs never imply a deficit',
    () {
      expect(move(review(protein: 90)), CoachMove.nutrition);
      expect(move(review(energy: 2250)), CoachMove.nutrition);
      expect(move(review(adjustment: 100)), CoachMove.nutrition);
      expect(
        move(review(energy: 900, protein: 20, days: 2)),
        CoachMove.reviewLift,
      );
    },
  );
}
