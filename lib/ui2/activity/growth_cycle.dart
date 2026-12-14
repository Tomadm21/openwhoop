import '../../data/band_reading.dart';
import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/whoop_coaching_history.dart';
import '../screens/load_growth_review.dart' show reviewTrainingRows;
import 'growth_plan.dart';
import 'growth_review.dart';
import 'growth_week.dart';
import 'muscle_soreness.dart';
import 'strength_measure.dart';
import 'summary.dart' show kMaxStrengthKg;

extension GymVolume on GymProgram {
  int regularTarget(String key, GymFocus focus, int days) =>
      preferences.allows(key)
      ? sets(key, preferences.volume(focus.setsFor(key, base(days))))
      : 0;

  int target(
    String key,
    GymFocus focus,
    int days, {
    bool easy = false,
    DateTime? on,
  }) {
    final regular = regularTarget(key, focus, days);
    return regular > 1 && (easy || lighterWeek(on)) ? regular - 1 : regular;
  }

  /// Daily changes refer to the regular prescription, not the remaining
  /// weekly allowance. Never turn a blocked exercise back into a single set.
  int sessionTarget(
    String key,
    GymFocus focus,
    int days, {
    required MuscleSoreness soreness,
    WeekPrescription? week,
    bool easy = false,
    String? extra,
  }) {
    final normal = target(key, focus, days);
    final limit = week?.limits[key] ?? normal;
    if (normal <= 0 || limit <= 0) return 0;
    final adjusted = soreness.target(
      key,
      easy ? target(key, focus, days, easy: true) : normal,
      limit < normal || preferences.limitsVolume || easy || lighterWeek()
          ? null
          : extra,
    );
    return limit < normal ? adjusted.clamp(0, limit) : adjusted;
  }
}

/// All entry points use the existing weekly cap, with the other half of the
/// selected split and the exact per-lift volume shown in the preview.
WeekPrescription prescribeGymWeek(
  GrowthWeek week,
  List<String> template,
  GymFocus focus,
  int days, {
  GymProgram? program,
}) {
  final plan = program ?? GymProgramStore.read().current;
  final allowed = template.where(plan.preferences.allows).toList();
  final other = plan.template(
    !plan.slots(true).contains(plan.slotFor(allowed.firstOrNull ?? '')),
  );
  final result = week.prescribe(
    allowed,
    focus,
    days,
    alternate: other.isEmpty ? allowed : other,
    target: (key) => plan.target(key, focus, days),
  );
  return WeekPrescription(result.remainingDays, result.goal, {
    for (final key in plan.preferences.order(result.limits.keys))
      key: result.limits[key]!,
  }, direct: result.direct);
}

/// Same projection for the preview, the training card and guided setup.
/// Only setup's explicit one-session swaps/additions are applied afterwards.
class GymSession {
  GymSession(
    this.program, this.focus, this.days, this.template, {
    this.review,
    GrowthWeek? week,
    MuscleSoreness? soreness,
    DayFeeling? feeling,
    bool applyAdvice = true,
    bool? easyOverride,
  }) {
    final history = review?.week ?? week;
    this.soreness = review?.soreness ?? soreness ?? const MuscleSoreness();
    prescription = history == null ? null :
        prescribeGymWeek(history, template, focus, days, program: program);
    final active = activeGymLifts(template, prescription, this.soreness);
    final base = program.base(days);
    advice = review?.advice(active, focus, base, feeling, capped: {
      for (final k in active)
        if (program.preferences.limitsVolume ||
            program.goal != GymGoal.build ||
            program.reduced.contains(program.slotFor(k)) ||
            (prescription?.limits[k] ?? focus.setsFor(k, base)) < focus.setsFor(k, base))
          k,
    });
    easy = program.lighterWeek() ||
        (easyOverride ?? (applyAdvice && advice?.move == CoachMove.lighter));
    extra = !easy && applyAdvice &&
        (advice?.move == CoachMove.trialSet || advice?.move == CoachMove.retainSet)
        ? advice?.lift : null;
  }

  final GymProgram program;
  final GymFocus focus;
  final int days;
  final List<String> template;
  final GrowthReview? review;
  late final MuscleSoreness soreness;
  late final WeekPrescription? prescription;
  late final SessionAdvice? advice;
  late final bool easy;
  late final String? extra;

  late final Map<String, int> targets = {
    for (final key in prescription?.limits.keys ?? template)
      key: program.sessionTarget(key, focus, days,
          soreness: soreness, week: prescription, easy: easy, extra: extra),
  };
}

enum GymChange { plateau, decline, shorter, familiar }

typedef CycleWeek = ({
  String from,
  String through,
  int loggedDays,
  int sets,
  int nights,
  int whoopNights,
  int? meanMinutes,
});

class GrowthCycle {
  const GrowthCycle(this.weeks, this.lifts, {this.recentSets = const {}});
  // Confirmed repetition sets per local training day, newest first. This
  // describes logged volume only, never effort, ability or a missed target.
  final Map<String, List<int>> recentSets;
  final List<CycleWeek> weeks;
  final Map<String, LiftReview> lifts;

  static Future<GrowthCycle> load(DateTime now) async {
    final local = now.toLocal();
    final start = DateTime(local.year, local.month, local.day - 41);
    final from = dayLabelOf(start), today = dayLabelOf(local);
    final db = await LocalDb.instance;
    final rows = await LocalDb.recentTrainingSets(
      sinceDate: start,
      through: local,
    );
    final days = await db.rawQuery(
      '''
      SELECT DISTINCT date FROM v_sessions
      WHERE source='whoop' AND status='done'
        AND type IN ('weight_training','strength','powerlifting','weightlifting','strength_trainer')
        AND start_ts BETWEEN ? AND ? AND end_ts BETWEEN start_ts AND ?
    ''',
      [
        localDayStartSec(from),
        local.millisecondsSinceEpoch ~/ 1000,
        local.millisecondsSinceEpoch ~/ 1000,
      ],
    );
    final sleep = await LocalDb.metricSeries(
      'tst_min',
      measuredOnly: true,
      from: from,
    );
    final imported = await WhoopCoachingHistory.dailyValues(db, from, today);
    return GrowthCycle.fromRows(
      local,
      rows,
      strengthDays: {for (final row in days) row['date'] as String},
      localSleep: {
        for (final row in sleep) row['date'] as String: row['value'] as num,
      },
      imported: imported,
    );
  }

  /// Six consecutive seven-day windows ending today. Group by local session
  /// start, as in GrowthWeek. Imported sessions never create sets or trends.
  factory GrowthCycle.fromRows(
    DateTime now,
    List<Map<String, Object?>> rows, {
    Set<String> strengthDays = const {},
    Map<String, num> localSleep = const {},
    Map<String, Map<String, double>> imported = const {},
  }) {
    final today = dayLabelOf(now);
    final start = localDayStartSec(dayLabelBefore(today, 41)!)!;
    final sets = <String, int>{};
    final counters = <String, WorkSetCounter>{};
    final valid = <Map<String, Object?>>[];
    final counts = <String, Map<String, int>>{};
    final recentStart = dayLabelBefore(today, 27)!;
    final fresh = dayLabelBefore(today, 14)!;
    for (final row in rows) {
      final begin = row['session_start'], end = row['session_end'];
      final key = row['exercise_key'], session = row['session_id'];
      final weight = row['load_kg'];
      if (begin is! int ||
          end is! int ||
          begin < start ||
          end < begin ||
          end > now.millisecondsSinceEpoch ~/ 1000 ||
          key is! String ||
          session is! String ||
          !validWorkAmount(row['reps'], row['hold_sec']) ||
          weight != null &&
              (weight is! num ||
                  !weight.isFinite ||
                  weight < 0 ||
                  weight > kMaxStrengthKg)) {
        continue;
      }
      final date = dayLabelOf(
        DateTime.fromMillisecondsSinceEpoch(begin * 1000),
      );
      final side = storedSide(key, row['note']);
      final counter = counters.putIfAbsent(session, WorkSetCounter.new);
      if (counter.add(key, side)) sets[date] = (sets[date] ?? 0) + 1;
      // Only comparable repetition sets contribute to a lift trend.
      if (side == null && (row['hold_sec'] ?? 0) == 0) {
        valid.add(row);
        if (date.compareTo(recentStart) >= 0) {
          final byDate = counts[key] ??= {};
          byDate[date] = (byDate[date] ?? 0) + 1;
        }
      }
    }
    final weeks = <CycleWeek>[];
    for (var back = 41; back >= 6; back -= 7) {
      var days = 0, count = 0, nights = 0, whoop = 0;
      var minutes = 0.0;
      for (var i = 0; i < 7; i++) {
        final date = dayLabelBefore(today, back - i)!;
        if (strengthDays.contains(date) || sets.containsKey(date)) days++;
        count += sets[date] ?? 0;
        final night = bandReading(
          'asleepMin',
          localSleep[date],
          imported[date],
        );
        if (night == null) continue;
        nights++;
        if (night.whoop) whoop++;
        minutes += night.value;
      }
      weeks.add((
        from: dayLabelBefore(today, back)!,
        through: dayLabelBefore(today, back - 6)!,
        loggedDays: days,
        sets: count,
        nights: nights,
        whoopNights: whoop,
        meanMinutes: nights == 0 ? null : (minutes / nights).round(),
      ));
    }
    final recent = <String, List<int>>{};
    for (final entry in counts.entries) {
      final dates = entry.value.keys.toList()..sort((a, b) => b.compareTo(a));
      if (dates.first.compareTo(fresh) < 0) continue;
      recent[entry.key] = [for (final date in dates) entry.value[date]!];
    }
    return GrowthCycle(weeks, reviewTrainingRows(valid, now.toLocal()),
        recentSets: recent);
  }

  /// Keep the strict trend test separate from matching an existing routine.
  /// Two shorter logs are a reason to offer a smaller plan, never a diagnosis
  /// of falling performance. Do not extrapolate lighter weeks or raise volume.
  Map<String, GymChange> changes(GymProgram active, GymFocus focus, int days) {
    final changes = <String, GymChange>{};
    for (final slot in [...gymA, ...gymB]) {
      final key = active.lift(slot);
      if (!active.preferences.allows(key) || active.reduced.contains(slot)) continue;
      final trend = lifts[key]?.trend;
      final target = active.regularTarget(key, focus, days);
      final alternative = gymAlternatives[slot];
      final canSwap = key == slot && !active.swaps.contains(slot) &&
          alternative != null && active.preferences.allows(alternative);
      final logged = recentSets[key] ?? const <int>[];
      if (trend == LiftTrend.falling && target > 1) {
        changes[slot] = GymChange.decline;
      } else if (trend == LiftTrend.level && canSwap) {
        changes[slot] = GymChange.plateau;
      } else if (trend == null || trend == LiftTrend.unclear) {
        if (logged.isEmpty && canSwap &&
            (recentSets[alternative]?.length ?? 0) >= 2 &&
            lifts[alternative]?.trend != LiftTrend.falling) {
          changes[slot] = GymChange.familiar;
        } else if (logged.length >= 2 && !active.lighterWeek() &&
            logged.take(2).every((count) => count < target)) {
          changes[slot] = GymChange.shorter;
        }
      }
    }
    return changes;
  }

  GymProgram suggest(GymProgram active, GymFocus focus, int days, {
    Set<String> skip = const {},
  }) {
    final swaps = {...active.swaps}, reduced = {...active.reduced};
    for (final e in changes(active, focus, days).entries) {
      if (skip.contains(e.key)) continue;
      if (e.value == GymChange.plateau || e.value == GymChange.familiar) {
        swaps.add(e.key);
      } else {
        reduced.add(e.key);
      }
    }
    return GymProgram(
      goal: active.goal,
      preferences: active.preferences,
      cycleStart: active.cycleStart,
      split: active.split,
      swaps: swaps,
      reduced: reduced,
      bodyFatEstimate: active.bodyFatEstimate,
    );
  }
}
