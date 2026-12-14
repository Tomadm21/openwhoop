import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/whoop_coaching_history.dart';
import '../../data/journal_fields.dart';
import '../../data/nutrition_store.dart';
import 'growth_nutrition.dart';

/// Both the nutrition goals and the coaching decision use the same local
/// estimate and qualification rules for intake, weight and band coverage.
Future<
  ({
    NutritionWindow window,
    NutritionWindow week,
    GrowthNutrition? targets,
    EnergyReview? review,
    WhoopCoachingHistory? whoop,
    Map<String, double> burned,
    Map<String, double> worn,
    Map<String, JournalMetricValue> todayJournal,
    Map<String, Map<String, JournalMetricValue>> journal,
  })
>
loadGrowthFood(
  Map<String, dynamic> profile,
  DateTime now, {
  bool coaching = false,
  bool reviewEnergy = false,
}) async {
  final auto = profile['growth_goals'] == true;
  final db = await LocalDb.instance;
  final window = await NutritionDb.window(
    db,
    days: auto
        ? (reviewEnergy ? 29 : 22)
        : coaching
        ? 8
        : 7,
    now: now,
  );
  final week = NutritionWindow(window.days.sublist(window.days.length - 7));
  final dates = week.days.map((d) => d.date).toSet();
  Future<Map<String, double>> series(
    String key, {
    bool measuredOnly = false,
  }) async => {
    for (final r in await LocalDb.metricSeries(
      key,
      measuredOnly: measuredOnly,
      from: week.days.first.date,
    ))
      if (dates.contains(r['date']))
        r['date'] as String: (r['value'] as num).toDouble(),
  };
  final burned = await series('calories_total', measuredOnly: true);
  final worn = await series('worn_min');
  final today = dayLabelOf(now);
  final journal = auto || coaching
      ? await LocalDb.journalMetricsByDay(
          sinceDaysEpoch: coaching && !auto
              ? dayLabelBefore(today, 14)
              : window.days.first.date,
        )
      : <String, Map<String, JournalMetricValue>>{};
  final whoop = auto || coaching
      ? await WhoopCoachingHistory.load(db, now)
      : null;
  final weights = <String, double>{
    for (final entry in journal.entries)
      if (entry.value['weight_kg'] case final w?) entry.key: w.value,
  };
  final targets = auto
      ? growthNutrition(
          profile: profile,
          window: window,
          weights: weights,
          whoopEnergy: whoop?.energyHistory ?? const [],
          burned: burned,
          worn: worn,
          today: today,
        )
      : null;
  return (
    window: window,
    week: week,
    targets: targets,
    review: auto && reviewEnergy
        ? reviewGrowthEnergy(
            window: window,
            weights: weights,
            age: profile['age'],
            today: today,
          )
        : null,
    whoop: whoop,
    burned: burned,
    worn: worn,
    todayJournal: journal[today] ?? const {},
    journal: journal,
  );
}

/// A pending automatic estimate must never expose an old manual target.
double? nutritionTarget(
  Map<String, dynamic> profile,
  GrowthNutrition? targets,
  String key,
) {
  final value = profile['growth_goals'] == true && key != 'water_target_ml'
      ? switch (key) {
          'kcal_target' => targets?.kcal,
          'protein_target' => targets?.protein,
          'carbs_target' => targets?.carbs,
          'fat_target' => targets?.fat,
          _ => null,
        }
      : profile[key];
  if (value is! num || !value.isFinite || value <= 0) return null;
  if (key == 'water_target_ml' &&
      value > kJournalFieldsByKey['water_ml']!.max) {
    return null;
  }
  return value.toDouble();
}
