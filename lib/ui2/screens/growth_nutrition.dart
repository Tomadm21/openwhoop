import 'package:openstrap_analytics/onehz.dart' show Calories;

import '../../data/nutrition_store.dart';
import '../../data/day_label.dart';

enum EnergyBasis { insufficient, band, whoop, profile, foodTrend }

typedef GrowthNutrition = ({
  int? kcal,
  int? protein,
  int? fat,
  int? carbs,
  EnergyBasis basis,
  int? trendAdjustment,
});

double? _positive(Object? value) =>
    value is num && value.isFinite && value > 0 ? value.toDouble() : null;

double _average(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

bool _usableEnergy(NutritionDay day) =>
    day.countsTowardAverages &&
    day.kcal.complete &&
    _positive(day.kcal.value) != null;

/// Starting targets for an adult. These are suggestions, never food entries.
/// Recompute from observations, so opening the screen cannot compound a change.
GrowthNutrition growthNutrition({
  required Map<String, dynamic> profile,
  required NutritionWindow window,
  required Map<String, double> weights,
  required Map<String, double> burned,
  required Map<String, double> worn,
  List<double> whoopEnergy = const [],
  required String today,
}) {
  final age = _positive(profile['age']);
  final recentDays = window.days.reversed.take(7);
  final weight =
      recentDays.map((d) => _positive(weights[d.date])).nonNulls.firstOrNull ??
      _positive(profile['weight_kg']);
  final adult = age != null && age >= 18;
  final protein = adult && weight != null ? (weight * 1.6).round() : null;
  final closed = window.days.where((d) => d.date.compareTo(today) < 0).toList();
  double? energy;
  int? trendAdjustment;
  var basis = EnergyBasis.insufficient;
  if (adult && closed.length >= 21) {
    final period = closed.sublist(closed.length - 21);
    final weeks = [
      for (final i in [0, 7, 14]) period.sublist(i, i + 7),
    ];
    List<double> masses(List<NutritionDay> week) => [
      for (final d in week)
        if (_positive(weights[d.date]) case final double kg) kg,
    ];
    final first = masses(weeks.first);
    final last = masses(weeks.last);
    if (first.length >= 4 &&
        last.length >= 4 &&
        weeks.every((w) => w.where(_usableEnergy).length >= 6)) {
      final weeklyChange = (_average(last) / _average(first) - 1) / 2;
      if (weeklyChange.abs() <= 0.01) {
        final intake = _average([
          for (final d in period.where(_usableEnergy)) d.kcal.value!,
        ]);
        trendAdjustment = weeklyChange < 0.001
            ? 100
            : weeklyChange > 0.003
            ? -100
            : 0;
        energy = intake + trendAdjustment;
        basis = EnergyBasis.foodTrend;
      }
    }
  }
  if (adult && energy == null) {
    final days = [
      for (final e in burned.entries)
        if (e.key.compareTo(today) < 0 &&
            (worn[e.key] ?? 0) >= kWholeDayWornMin &&
            _positive(e.value) != null)
          e.value,
    ];
    if (days.length >= 3) {
      energy = _average(days) * 1.05;
      basis = EnergyBasis.band;
    } else if (whoopEnergy.length >= 7) {
      final sorted = [...whoopEnergy]..sort();
      final median =
          (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) / 2;
      energy = median * 1.05;
      basis = EnergyBasis.whoop;
    } else {
      final height = _positive(profile['height_cm']);
      final factor = profile['growth_activity'];
      final sex = profile['sex'];
      if (weight != null &&
          height != null &&
          [1.35, 1.55, 1.75].contains(factor) &&
          ['m', 'f', 'male', 'female'].contains(sex)) {
        final basal = Calories.mifflinBmrKcalDay(
          weight,
          height,
          age,
          (sex == 'm' || sex == 'male') ? 'male' : 'female',
        );
        energy = basal * (factor as num) * 1.05;
        basis = EnergyBasis.profile;
      }
    }
  }
  final kcal = energy != null && energy > 0 ? energy.round() : null;
  final fat = kcal == null ? null : (kcal * 0.25 / 9).round();
  final remaining = kcal == null || fat == null || protein == null
      ? null
      : kcal - fat * 9 - protein * 4;
  return (
    trendAdjustment: trendAdjustment,
    kcal: kcal,
    protein: protein,
    fat: fat,
    carbs: remaining != null && remaining > 0 ? (remaining / 4).round() : null,
    basis: kcal == null ? EnergyBasis.insufficient : basis,
  );
}

typedef EnergyReview = ({
  String from,
  String through,
  int? suggested,
  int foodDays,
  int? eaten,
  int beforeDays,
  double? beforeKg,
  int afterDays,
  double? afterKg,
});

/// Replay the trend-only proposal as if the last seven closed days were
/// still unknown. No today's profile weight, wearable fallback or saved
/// target is used to reconstruct the earlier decision.
EnergyReview? reviewGrowthEnergy({
  required NutritionWindow window,
  required Map<String, double> weights,
  required Object? age,
  required String today,
}) {
  final years = _positive(age);
  if (years == null || years < 18) return null;
  final days = window.days.where((d) => d.date.compareTo(today) < 0).toList();
  if (days.length < 28) return null;
  final last = days.sublist(days.length - 28);
  for (final (i, day) in last.indexed) {
    if (day.date != dayLabelBefore(today, 28 - i)) return null;
  }
  final start = last[21].date;
  final proposal = growthNutrition(
    profile: {'age': years},
    window: NutritionWindow(last.sublist(0, 21)),
    weights: {for (final day in last.take(21)) day.date: ?weights[day.date]},
    burned: const {},
    worn: const {},
    today: start,
  );
  List<double> masses(int offset) => [
    for (final day in last.skip(offset).take(7)) ?_positive(weights[day.date]),
  ];
  final before = masses(14), after = masses(21);
  final intake = NutritionWindow(
    last.skip(21).where(_usableEnergy).toList(),
  ).meanKcal;
  return (
    from: start,
    through: last.last.date,
    suggested: proposal.basis == EnergyBasis.foodTrend ? proposal.kcal : null,
    foodDays: intake.days,
    eaten: intake.days >= 6 ? intake.value?.round() : null,
    beforeDays: before.length,
    beforeKg: before.length >= 4 ? _average(before) : null,
    afterDays: after.length,
    afterKg: after.length >= 4 ? _average(after) : null,
  );
}
