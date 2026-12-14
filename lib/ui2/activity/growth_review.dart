import '../../data/day_label.dart';
import '../../data/nutrition_store.dart';
import '../../data/whoop_coaching_history.dart';
import 'growth_plan.dart';
import 'growth_week.dart';
import 'growth_band.dart';
import 'muscle_soreness.dart';

enum LiftTrend { unclear, rising, level, falling }

enum DayFeeling { recovered, tired }

enum CoachMove {
  baseline,
  lighter,
  nutrition,
  progress,
  trialSet,
  retainSet,
  reviewLift,
  hold,
  bandHold,
}

typedef WorkSet = ({int reps, double kg, int effort});
typedef LiftVisit = ({
  DateTime day,
  WorkSet first,
  int hardSets,
  int? sameLoadReps,
});
typedef DoseComparison = ({
  int oldDays,
  int newDays,
  double oldMean,
  double newMean,
  bool improving,
});
typedef LiftReview = ({
  LiftTrend trend,
  List<LiftVisit> visits,
  DoseComparison? dose,
});

bool _better(WorkSet a, WorkSet b) =>
    a.kg >= b.kg &&
    a.reps >= b.reps &&
    a.effort <= b.effort &&
    (a.kg > b.kg || a.reps > b.reps);

DoseComparison? _compareDose(List<LiftVisit> visits, DateTime now) {
  final old = visits
      .where((v) => calendarDaysBetween(v.day, now) >= 28)
      .toList();
  final recent = visits.skip(old.length).toList();
  bool covered(List<LiftVisit> period) =>
      period.length >= 2 &&
      calendarDaysBetween(period.first.day, period.last.day) >= 7;
  if (!covered(old) ||
      !covered(recent) ||
      calendarDaysBetween(recent.last.day, now) > 14) {
    return null;
  }
  double average(List<LiftVisit> period) =>
      period.fold<int>(0, (n, v) => n + v.hardSets) / period.length;
  final improving = recent.reversed
      .take(2)
      .every(
        (a) => old.reversed.take(2).every((b) => _better(a.first, b.first)),
      );
  return (
    oldDays: old.length,
    newDays: recent.length,
    oldMean: average(old),
    newMean: average(recent),
    improving: improving,
  );
}

typedef SessionAdvice = ({CoachMove move, String? lift});

/// Compare the first qualifying set on four distinct dates, oldest first.
/// Equal or lower effort for a gain, equal or higher for a decline. Mixed
/// reps/load/effort changes have no defensible ordering here.
LiftReview reviewVisits(List<LiftVisit> history, DateTime now) {
  final dates = <String, LiftVisit>{};
  for (final v in history) {
    final age = calendarDaysBetween(v.day, now);
    if (age >= 0 && age < 56) dates.putIfAbsent(dayLabelOf(v.day), () => v);
  }
  final visits = dates.values.toList()..sort((a, b) => a.day.compareTo(b.day));
  final last = visits.reversed
      .where((v) => calendarDaysBetween(v.day, now) < 42)
      .take(4)
      .toList()
      .reversed
      .toList();
  var trend = LiftTrend.unclear;
  if (last.length == 4 &&
      calendarDaysBetween(last.first.day, last.last.day) >= 14 &&
      calendarDaysBetween(last.last.day, now) <= 14) {
    final old = last.take(2).map((v) => v.first);
    final recent = last.skip(2).map((v) => v.first);
    if (recent.every((a) => old.every((b) => _better(a, b)))) {
      trend = LiftTrend.rising;
    } else if (recent.every((a) => old.every((b) => _better(b, a)))) {
      trend = LiftTrend.falling;
    } else if (last.first.sameLoadReps != null &&
        last.every(
          (v) =>
              v.first == last.first.first &&
              v.sameLoadReps == last.first.sameLoadReps &&
              v.hardSets == last.first.hardSets,
        )) {
      trend = LiftTrend.level;
    }
  }
  return (trend: trend, visits: last, dose: _compareDose(visits, now));
}

class GrowthReview {
  final Map<String, LiftReview> lifts;
  final GrowthWeek? week;
  final GrowthBand? band;
  final WhoopCoachingHistory? whoop;
  bool get shortNight {
    final imported = whoop?.days[whoop?.today];
    final sleep = growthBandReading(band, imported, 'asleepMin');
    final need = growthBandReading(band, imported, 'sleepNeed');
    if (sleep != null &&
        need != null &&
        (need.whoop || band?.recentHistory == true)) {
      return sleep.value < .8 * need.value;
    }
    return whoop?.shortNight == true && sleep?.whoop == true;
  }

  bool get lowRecovery =>
      band?.lowAutonomicRecovery == true ||
      (band?.readiness == null && whoop?.lowRecovery == true);

  bool get _highLoad => band?.aboveStrain == true || whoop?.highLoad == true;
  bool get _limitedRecovery => shortNight || lowRecovery;
  bool get limitExtra =>
      _highLoad ||
      _limitedRecovery ||
      band?.unusualNight == true ||
      band?.loadAndPulse == true ||
      whoop?.reportedSore == true;
  final MuscleSoreness soreness;
  final String? checkInDate;
  final NutrientMean energy, protein;
  final int? kcalGoal, proteinGoal, trendAdjustment, readiness;
  final DayFeeling? journalFeeling;
  const GrowthReview({
    required this.lifts,
    this.week,
    this.band,
    this.whoop,
    this.soreness = const MuscleSoreness(),
    this.checkInDate,
    required this.energy,
    required this.protein,
    this.kcalGoal,
    this.proteinGoal,
    this.trendAdjustment,
    this.readiness,
    this.journalFeeling,
  });

  bool get foodCovered =>
      energy.days >= 5 &&
      protein.days >= 5 &&
      kcalGoal != null &&
      proteinGoal != null &&
      energy.value != null &&
      protein.value != null;
  bool get lowEnergy =>
      energy.days >= 5 &&
      kcalGoal != null &&
      energy.value != null &&
      energy.value! < kcalGoal! * .95;
  bool get lowProtein =>
      protein.days >= 5 &&
      proteinGoal != null &&
      protein.value != null &&
      protein.value! < proteinGoal! * .9;
  bool get foodGap => lowEnergy || lowProtein || trendAdjustment == 100;

  SessionAdvice advice(
    List<String> plan,
    GymFocus focus,
    int base,
    DayFeeling? checkIn, {
    Set<String> capped = const {},
  }) {
    final feeling = checkIn ?? journalFeeling;
    final falling = lifts.values
        .where((r) => r.trend == LiftTrend.falling)
        .length;
    if (feeling == DayFeeling.tired ||
        (falling >= 2 &&
            ((readiness != null && readiness! < 34) || limitExtra))) {
      return (move: CoachMove.lighter, lift: null);
    }
    if (band?.holdProgression == true || (_highLoad && _limitedRecovery)) {
      return (move: CoachMove.bandHold, lift: null);
    }
    if (falling >= 2) return (move: CoachMove.hold, lift: null);
    if (foodGap) return (move: CoachMove.nutrition, lift: null);
    final ordered = [
      ...plan.where(focus.lifts.contains),
      ...plan.where((k) => !focus.lifts.contains(k)),
    ];
    for (final k in ordered) {
      final r = lifts[k];
      if (r?.trend == LiftTrend.falling) {
        return (move: CoachMove.reviewLift, lift: k);
      }
    }
    for (final k in ordered) {
      final r = lifts[k];
      if (capped.contains(k) ||
          r?.trend != LiftTrend.level ||
          soreness.actionFor(k) != SorenessAction.usual) {
        continue;
      }
      final sets = focus.setsFor(k, base);
      if (foodCovered &&
          feeling == DayFeeling.recovered &&
          !limitExtra &&
          (readiness == null || readiness! >= 34) &&
          trendAdjustment != -100 &&
          sets < 5 &&
          r!.visits.every((v) => v.hardSets == sets)) {
        return (move: CoachMove.trialSet, lift: k);
      }
      return (move: CoachMove.reviewLift, lift: k);
    }
    if (foodCovered &&
        feeling == DayFeeling.recovered &&
        !limitExtra &&
        (readiness == null || readiness! >= 34) &&
        trendAdjustment != -100) {
      for (final k in ordered) {
        final r = lifts[k];
        final dose = r?.dose;
        final baseSets = focus.setsFor(k, base);
        if (!capped.contains(k) &&
            dose != null &&
            dose.improving &&
            dose.oldMean <= baseSets &&
            dose.newMean > dose.oldMean &&
            baseSets < 5 &&
            soreness.actionFor(k) == SorenessAction.usual &&
            r!.visits.reversed
                .take(2)
                .every((v) => v.hardSets == baseSets + 1)) {
          return (move: CoachMove.retainSet, lift: k);
        }
      }
    }
    if (plan.any((k) => lifts[k]?.trend == LiftTrend.rising)) {
      return (move: CoachMove.progress, lift: null);
    }
    return (move: CoachMove.baseline, lift: null);
  }
}
