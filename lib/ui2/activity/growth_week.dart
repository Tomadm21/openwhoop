import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../data/whoop_coaching_history.dart';
import 'growth_plan.dart';
import 'muscle_soreness.dart';
import 'strength_measure.dart';

/// Local Monday–Sunday, based on finished visible sessions. Days are distinct
/// even for two workouts on the same day. Unrated sets never become hard sets.
class GrowthWeek {
  final int loggedDays;
  final Set<String> loggedDates;
  final int calendarDaysLeft;
  final int uncounted;
  final Map<MuscleArea, double> done;
  const GrowthWeek(
    this.loggedDays,
    this.calendarDaysLeft,
    this.uncounted,
    this.done, {
    this.loggedDates = const {},
  });

  static Future<GrowthWeek> load(
    DateTime now, {
    Set<String>? importedDays,
    DateTime? completedThrough,
  }) async {
    final local = now.toLocal();
    return GrowthWeek.fromRows(
      await LocalDb.recentTrainingSets(
        sinceDate: DateTime(
          local.year,
          local.month,
          local.day - local.weekday + 1,
        ),
        through: completedThrough ?? local,
      ),
      local,
      completedThrough: completedThrough,
      importedDays:
          importedDays ??
          await WhoopCoachingHistory.strengthDaysSince(
            await LocalDb.instance,
            local,
            completedThrough: completedThrough,
          ),
    );
  }

  factory GrowthWeek.fromRows(
    List<Map<String, Object?>> rows,
    DateTime now, {
    Set<String> importedDays = const {},
    DateTime? completedThrough,
  }) {
    final local = now.toLocal();
    final monday = DateTime(
      local.year,
      local.month,
      local.day - local.weekday + 1,
    );
    final from = dayLabelOf(monday), through = dayLabelOf(local);
    final days = importedDays
        .where((d) => d.compareTo(from) >= 0 && d.compareTo(through) <= 0)
        .toSet();
    final done = <MuscleArea, double>{};
    final hardSets = <Object, WorkSetCounter>{};
    final unknownSets = <Object, WorkSetCounter>{};
    var uncounted = 0;
    for (final row in rows) {
      final end = row['session_end'];
      final reps = row['reps'];
      if (end is! int || !validWorkAmount(reps, row['hold_sec'])) continue;
      // Match v_sessions even for an overnight workout in two sources.
      final start = row['session_start'] ?? end;
      if (start is! int ||
          start > end ||
          end > (completedThrough ?? local).millisecondsSinceEpoch ~/ 1000) {
        continue;
      }
      final date = DateTime.fromMillisecondsSinceEpoch(start * 1000);
      if (date.isBefore(monday) || date.isAfter(now)) continue;
      days.add(dayLabelOf(date));
      final effort = row['rpe'];
      final key = row['exercise_key'];
      if (effort is int && effort >= 1 && effort < 7) continue;
      final credits = key is String
          ? muscleSetCredits(key)
          : const <MuscleArea, double>{};
      if (effort is! int || effort < 7 || effort > 10 || credits.isEmpty) {
        if (key is! String || (unknownSets[row['session_id'] ?? end] ??= WorkSetCounter())
            .add(key, storedSide(key, row['note']))) {
          uncounted++;
        }
        continue;
      }
      if (key is! String || !(hardSets[row['session_id'] ?? end] ??= WorkSetCounter())
          .add(key, storedSide(key, row['note']))) {
        continue;
      }
      for (final e in credits.entries) {
        done.update(e.key, (n) => n + e.value, ifAbsent: () => e.value);
      }
    }
    return GrowthWeek(
      days.length,
      8 - local.weekday,
      uncounted,
      done,
      loggedDates: Set.unmodifiable(days),
    );
  }

  /// The weekly budget comes from the user's templates and focus. Reserve each
  /// remaining session's share. A late start never concentrates missed days.
  WeekPrescription prescribe(List<String> next, GymFocus focus, int days, {
    List<String>? alternate,
    int Function(String)? target,
  }) {
    final base = days == 2 ? 3 : 2;
    final left = (days - loggedDays).clamp(0, calendarDaysLeft);
    final direct = <MuscleArea, int>{};
    final goal = <MuscleArea, double>{};
    final outstanding = <MuscleArea, double>{};
    final other = alternate ?? (next.first == gymA.first ? gymB : gymA);
    for (var i = 0; i < days; i++) {
      final offset = i - loggedDays;
      final template = offset.isEven ? next : other;
      for (final key in template) {
        final count = target?.call(key) ?? focus.setsFor(key, base);
        for (final e in muscleSetCredits(key).entries) {
          if (e.value == 1) {
            direct.update(e.key, (n) => n + count, ifAbsent: () => count);
          }
          final dose = e.value * count;
          goal.update(e.key, (n) => n + dose, ifAbsent: () => dose);
          if (offset >= 0 && offset < left) {
            outstanding.update(e.key, (n) => n + dose, ifAbsent: () => dose);
          }
        }
      }
    }
    final limits = <String, int>{};
    final coverage = <String, double>{};
    for (final key in next) {
      final normal = target?.call(key) ?? focus.setsFor(key, base);
      var limit = normal;
      var mostCovered = 0.0;
      for (final muscle in muscleSetCredits(
        key,
      ).entries.where((e) => e.value == 1)) {
        final planned = goal[muscle.key] ?? 0;
        if (planned <= 0) continue;
        final fraction = (done[muscle.key] ?? 0) / planned;
        if (fraction > mostCovered) mostCovered = fraction;
        final remaining = outstanding[muscle.key];
        if (remaining == null || remaining <= 0) continue;
        final budget = goal[muscle.key]! - (done[muscle.key] ?? 0);
        final share = (normal * budget / remaining).round().clamp(0, normal);
        if (share < limit) limit = share;
      }
      limits[key] = left == 0 ? 0 : limit;
      coverage[key] = mostCovered;
    }
    final order = [...next];
    if (uncounted == 0 && done.isNotEmpty) {
      order.sort((a, b) {
        final priority =
            (focus.lifts.contains(b) ? 1 : 0) -
            (focus.lifts.contains(a) ? 1 : 0);
        if (priority != 0) return priority;
        final byCoverage = coverage[a]!.compareTo(coverage[b]!);
        return byCoverage == 0
            ? next.indexOf(a).compareTo(next.indexOf(b))
            : byCoverage;
      });
    }
    return WeekPrescription(left, goal, {for (final k in order) k: limits[k]!},
        direct: direct);
  }
}

class WeekPrescription {
  final int remainingDays;
  final Map<MuscleArea, double> goal;
  final Map<String, int> limits;
  final Map<MuscleArea, int> direct;
  const WeekPrescription(this.remainingDays, this.goal, this.limits,
      {this.direct = const {}});
}

/// Applies the same weekly cap and current rest decision on the dashboard
/// preview and the session that it opens.
List<String> activeGymLifts(
  List<String> template,
  WeekPrescription? week,
  MuscleSoreness soreness,
) => (week?.limits.keys ?? template)
    .where(
      (key) =>
          week?.limits[key] != 0 &&
          soreness.actionFor(key) != SorenessAction.rest,
    )
    .toList();
