import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/nutrition_store.dart';
import '../activity/growth_band.dart';
import '../activity/growth_week.dart';
import '../activity/strength_measure.dart';
import '../../state/app_state.dart';
import '../activity/growth_review.dart';
import '../activity/muscle_soreness.dart';
import 'growth_food_data.dart';

/// Input rows come from recentTrainingSets in newest-session, ascending set order.
Map<String, LiftReview> reviewTrainingRows(
  List<Map<String, Object?>> rows,
  DateTime now,
) {
  final visits = <String, Map<String, LiftVisit>>{};
  for (final row in rows) {
    final (key, session, end, reps, load, effort) = (
      row['exercise_key'],
      row['session_id'],
      row['session_end'],
      row['reps'],
      row['load_kg'],
      row['rpe'],
    );
    if (key is! String ||
        // A single trend cannot compare different sides or durations.
        storedSide(key, row['note']) != null ||
        (row['hold_sec'] ?? 0) != 0 ||
        session is! String ||
        end is! int ||
        reps is! int ||
        reps < 1 ||
        reps > 30 ||
        load is! num ||
        !load.isFinite ||
        load <= 0 ||
        effort is! int ||
        effort < 7 ||
        effort > 10) {
      continue;
    }
    final group = visits.putIfAbsent(key, () => {});
    final prior = group[session];
    final first = (reps: reps, kg: load.toDouble(), effort: effort);
    group[session] = (
      day: DateTime.fromMillisecondsSinceEpoch(end * 1000),
      first: prior?.first ?? first,
      hardSets: (prior?.hardSets ?? 0) + 1,
      sameLoadReps: prior == null
          ? reps
          : prior.first.kg == load && prior.sameLoadReps != null
          ? prior.sameLoadReps! + reps
          : null,
    );
  }
  return {
    for (final e in visits.entries)
      e.key: reviewVisits(e.value.values.toList(), now),
  };
}

Future<GrowthReview> loadGrowthReview(AppState app) async {
  final now = DateTime.now();
  final today = dayLabelOf(now);
  final profile = {...?app.user};
  final food = await loadGrowthFood(profile, now, coaching: true);
  final rows = await LocalDb.recentTrainingSets(
    sinceDate: DateTime(now.year, now.month, now.day - 55),
    through: now,
  );
  final weekStart = dayLabelBefore(today, 7)!;
  final closed = NutritionWindow(
    food.window.days
        .where(
          (d) =>
              d.date.compareTo(weekStart) >= 0 && d.date.compareTo(today) < 0,
        )
        .toList(),
  );
  final energy = food.todayJournal['energy']?.value;
  final soreness = MuscleSoreness.fromJournal(today, food.journal);
  final sore = soreness.scores.isEmpty ? food.todayJournal['soreness']?.value : null;
  GrowthBand? band;
  try {
    final payload = await app.repo?.getToday();
    if (payload != null) band = GrowthBand.fromToday(payload, today);
  } catch (_) {
    // The wearable is optional; the training and diary reads can still stand.
  }
  return GrowthReview(
    lifts: reviewTrainingRows(rows, now),
    soreness: soreness,
    checkInDate: today,
    energy: closed.meanKcal,
    protein: closed.meanProtein,
    kcalGoal: nutritionTarget(profile, food.targets, 'kcal_target')?.round(),
    proteinGoal: nutritionTarget(profile, food.targets, 'protein_target')?.round(),
    trendAdjustment: food.targets?.trendAdjustment,
    band: band,
    whoop: food.whoop,
    week: GrowthWeek.fromRows(rows, now, importedDays: food.whoop?.strengthDays ?? const {}),
    readiness: band?.readiness ?? food.whoop?.recovery?.round(),
    journalFeeling:
        (energy != null && energy >= 1 && energy <= 2 ||
            sore != null && sore >= 4 && sore <= 5)
        ? DayFeeling.tired
        : (energy != null &&
              energy >= 3 &&
              energy <= 5 &&
              sore != null &&
              sore >= 1 &&
              sore <= 2)
        ? DayFeeling.recovered
        : null,
  );
}
