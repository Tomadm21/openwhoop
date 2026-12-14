import '../../data/band_reading.dart';
import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/journal_fields.dart';
import '../../data/local_repository.dart';
import '../../data/nutrition_store.dart';
import '../../state/app_state.dart';
import '../activity/day_strain.dart' show dayZoneMinutes;
import '../activity/growth_band.dart';
import '../activity/growth_week.dart';
import '../activity/strength_week_plan.dart';
import 'growth_food_data.dart';
import 'weekly_goals.dart';

/// Construct local dates, including weeks with a daylight saving transition.
List<DateTime> weekDates(DateTime time, {bool previous = false}) {
  final t = time.toLocal();
  return [
    for (var i = 1; i <= 7; i++)
      DateTime(t.year, t.month, t.day - t.weekday + i - (previous ? 7 : 0)),
  ];
}

typedef WeekDayLog = ({
  DateTime date,
  bool strength,
  int? steps,
  NutrientTotal? protein,
  double? water,
  int? low,
  int? high,
  bool estimatedZones,
  BandReading? recovery,
  BandReading? sleep,
  BandReading? strain,
});

typedef WeeklyData = ({
  List<WeekDayLog> days,
  int? stepGoal,
  double? proteinGoal,
  double? waterGoal,
  bool automatic,
  bool bandFailed,
  Map<String, WeekTargets>? targets,
  BehaviorPlan? behaviors,
  Map<String, Set<String>>? journal,
});

/// Only the current local day can take targets from the live profile.
Future<WeeklyData> readWeeklyData(
  AppState app,
  DateTime now, {
  bool previous = false,
  DateTime? historyDay,
}) async {
  final repo = app.repo;
  final profile = {...?app.user};
  if (historyDay != null && historyDay.isBefore(weekDates(now).first)) {
    previous = true;
  } else {
    historyDay = null;
  }
  final dates = historyDay == null ? weekDates(now, previous: previous) : weekDates(historyDay);
  final today = dayLabelOf(now);
  final from = dayLabelOf(dates.first);
  final end = previous
      ? DateTime(dates.last.year, dates.last.month, dates.last.day, 23, 59, 59)
      : now;
  final food = await loadGrowthFood(profile, end, coaching: true);
  final strength = await GrowthWeek.load(
    end,
    completedThrough: now,
    importedDays: previous ? null : food.whoop?.strengthDays,
  );
  final meals = food.week;
  final byDate = {for (final d in meals.days) d.date: d};
  Future<Map<String, num>> history(String key) async => {
    for (final row in await LocalDb.metricSeries(
      key,
      from: from,
      limit: 7,
      measuredOnly: true,
    ))
      row['date'] as String: row['value'] as num,
  };
  final recovery = await history('readiness');
  final sleep = await history('tst_min');
  GrowthBand? band;
  var failed = false;
  if (!previous && repo != null) {
    try {
      band = GrowthBand.fromToday(await repo.getToday(), today);
    } catch (_) {
      failed = true;
    }
  }
  final days = <WeekDayLog>[];
  for (final d in dates) {
    final date = dayLabelOf(d);
    final current = date == today;
    final future = date.compareTo(today) > 0;
    final imported = future ? null : food.whoop?.days[date];
    Map<String, dynamic> activity = const {};
    if (!future && repo != null) {
      try {
        final response = await repo.getDayStrain(date);
        if (response['served_date'] == date) activity = response;
      } catch (_) {
        failed = true;
      }
    }
    final zones = dayZoneMinutes(activity['zones']);
    final steps = current
        ? (band?.activity == true ? GrowthBand.value(band!.data.steps) : null)
        : activity['steps'];
    final water = future ? null : food.journal[date]?['water_ml']?.value;
    final rawStrain = activity['strain'];
    days.add((
      date: d,
      strength: strength.loggedDates.contains(date),
      steps: steps is num && steps.isFinite && steps >= 0
          ? steps.round()
          : null,
      protein: future ? null : byDate[date]?.protein,
      water:
          water != null &&
              water.isFinite &&
              water >= 0 &&
              water <= kJournalFieldsByKey['water_ml']!.max
          ? water
          : null,
      low: zones == null ? null : zones[0] + zones[1] + zones[2],
      high: zones == null ? null : zones[3] + zones[4],
      estimatedZones: zones != null && activity['zone_source'] == 'tanaka',
      recovery: future
          ? null
          : current
          ? growthBandReading(band, imported, 'recovery')
          : bandReading('recovery', recovery[date], imported),
      sleep: future
          ? null
          : current
          ? growthBandReading(band, imported, 'asleepMin')
          : bandReading('asleepMin', sleep[date], imported),
      strain: current
          ? growthBandReading(band, imported, 'strain')
          : bandReading(
              'strain',
              rawStrain is num ? rawStrain : null,
              imported,
              localFromWhoop: activity['strain_source'] == 'whoop_export',
            ),
    ));
  }
  final rawGoal =
      band?.data.stepGoal ?? profile['step_goal'] ?? kDefaultStepGoal;
  final saved = WeekGoalHistory.load();
  final targets = <String, WeekTargets>{
    for (final date in dates.map(dayLabelOf))
      if (date.compareTo(today) <= 0 && saved?[date] != null)
        date: saved![date]!,
  };
  if (!previous) {
    targets[today] = (
      strength: StrengthWeekPlan.frequency,
      steps: rawGoal is int && rawGoal >= 500 && rawGoal <= 100000
          ? rawGoal
          : null,
      protein: nutritionTarget(profile, food.targets, 'protein_target'),
      water: nutritionTarget(profile, food.targets, 'water_target_ml'),
      automatic: profile['growth_goals'] == true,
      low: zoneGoal(false),
      high: zoneGoal(true),
    );
  }
  final latest = targets.values.lastOrNull;
  final behaviors = BehaviorPlan.load();
  final through = previous ? dayLabelOf(dates.last) : today;
  Map<String, Set<String>>? journal;
  if (repo != null && behaviors?.on(through).isNotEmpty == true) {
    try {
      final rows = await repo.getJournal();
      journal = {
        for (final row in rows)
          if (row['date'] is String)
            row['date'] as String: (row['tags'] as List).cast<String>().toSet(),
      };
    } catch (_) {
      // A failed journal read must not turn into zero confirmed days.
      journal = null;
    }
  }
  return (
    days: days,
    stepGoal: latest?.steps,
    proteinGoal: latest?.protein,
    waterGoal: latest?.water,
    automatic: latest?.automatic ?? false,
    bandFailed: failed,
    targets: saved == null ? null : targets,
    behaviors: behaviors,
    journal: journal,
  );
}

/// A partial protein total proves a hit only once its lower bound reaches
/// that day's target. Missing targets and unknown outcomes stay out.
({int hits, int compared}) dailyGoalProgress(
  List<WeekDayLog> days,
  Map<String, WeekTargets>? targets,
  num? Function(WeekDayLog day) value,
  num? Function(WeekTargets goals) goal, {
  bool protein = false,
}) {
  var hits = 0, compared = 0;
  for (final d in days) {
    final snapshot = targets?[dayLabelOf(d.date)];
    final v = value(d);
    if (snapshot == null || v == null || !v.isFinite || v < 0) continue;
    final target = goal(snapshot);
    if (target == null || !target.isFinite || target <= 0) continue;
    if (v >= target) {
      hits++;
    } else if (protein && d.protein?.complete != true) {
      continue;
    }
    compared++;
  }
  return (hits: hits, compared: compared);
}

/// Count confirmed hits only. A partial food total can prove a hit but never
/// a miss. An empty series has no numerator, even for an active goal.
({int? hits, int logged, num? total}) weekProgress(
  Iterable<num?> values,
  num? target,
) {
  final known = values
      .whereType<num>()
      .where((v) => v.isFinite && v >= 0)
      .toList();
  return (
    hits: known.isEmpty || target == null || !target.isFinite || target <= 0
        ? null
        : known.where((v) => v >= target).length,
    logged: known.length,
    total: known.isEmpty ? null : known.reduce((a, b) => a + b),
  );
}
