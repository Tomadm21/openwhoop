import 'summary.dart' show LoggedSet, kMaxStrengthKg, validRepSet;

import 'gym_program.dart';

export 'gym_program.dart';

/// Each template contains one direct lift for each optional priority. Only
/// these named lifts receive extra sets; replacements keep the base target.
enum GymFocus {
  balanced({}),
  chest({'bench_press', 'incline_db_press'}),
  back({'barbell_row', 'lat_pulldown'}),
  quads({'leg_press', 'back_squat'});

  const GymFocus(this.lifts);
  final Set<String> lifts;

  int setsFor(String lift, int base) => base + (lifts.contains(lift) ? 2 : 0);

  static GymFocus fromStored(Object? value) =>
      values.where((focus) => focus.name == value).firstOrNull ?? balanced;
}

/// Alternate from the most recently performed template lift. An abandoned
/// session with no confirmed sets does not advance the rotation.
List<String> nextGymPlan(
  Map<String, List<LoggedSet>> history, {
  GymProgram? program,
}) {
  final active = program ?? GymProgramStore.read().current;

  DateTime? latest;
  var lastWasA = false;
  for (final first in [true, false]) {
    // A swap should preserve rotation even when the last confirmed set
    // belonged to the old exercise.
    for (final key in [
      for (final slot in active.slots(first)) ...[slot, ?gymAlternatives[slot]],
    ]) {
      for (final s in history[key] ?? const <LoggedSet>[]) {
        if (latest == null || s.at.isAfter(latest)) {
          latest = s.at;
          lastWasA = first;
        }
      }
    }
  }
  final next = active.template(!lastWasA);
  return next.isEmpty ? active.template(lastWasA) : next;
}

enum RepRange {
  low(5, 8),
  standard(8, 12),
  high(15, 20);

  const RepRange(this.min, this.max);
  final int min, max;
  String get label => '$min–$max';
}

enum LiftRule { first, repeat, addRep, addLoad, ease }

typedef SetTarget = ({int reps, double? kg, LiftRule rule});

SetTarget nextSetTarget({
  required List<LoggedSet> previous,
  required List<LoggedSet> today,
  required int setCount,
  required double stepKg,
  bool easy = false,
  RepRange range = RepRange.standard,
}) {
  // Never prescribe a corrupt last load, or silently reach past a bad
  // latest set to an older, potentially heavier one.
  final last = today.lastOrNull ?? previous.lastOrNull;
  if (last == null || !validRepSet(last)) {
    return (reps: range.min, kg: null, rule: LiftRule.first);
  }
  if (today.isNotEmpty) {
    final s = today.last;
    final hard = s.rpe == 10;
    return (
      reps: (s.reps - (hard ? 1 : 0)).clamp(1, range.max),
      kg: s.loadKg,
      rule: hard ? LiftRule.ease : LiftRule.repeat,
    );
  }
  final s = previous.last;
  // A heavier low-rep set is no evidence for prescribing that load at
  // 15–20 reps. Ask for the working weight again when changing ranges.
  if (range == RepRange.high && s.reps < range.min && s.loadKg != null) {
    return (reps: range.min, kg: null, rule: LiftRule.first);
  }
  final work = previous.reversed.take(setCount > 0 ? setCount : 0).toList();
  final comparable =
      setCount > 0 &&
      !easy &&
      work.length == setCount &&
      work.every(
        (x) =>
            validRepSet(x) &&
            x.exerciseKey == s.exerciseKey &&
            x.loadKg == s.loadKg &&
            x.rpe != null &&
            x.rpe! >= 6 &&
            x.rpe! <= 9,
      );
  final kg = s.loadKg;
  if (comparable &&
      kg != null &&
      kg > 0 &&
      stepKg > 0 &&
      stepKg <= kg * 0.1 &&
      kg + stepKg <= kMaxStrengthKg &&
      work.every((x) => x.reps == range.max)) {
    return (reps: range.min, kg: kg + stepKg, rule: LiftRule.addLoad);
  }
  if (comparable &&
      work.every(
        (x) => x.reps >= range.min && x.reps <= range.max && x.rpe! <= 8,
      ) &&
      s.reps < range.max) {
    return (reps: s.reps + 1, kg: kg, rule: LiftRule.addRep);
  }
  final hard = s.rpe == 10;
  return (
    reps: (s.reps - (hard ? 1 : 0)).clamp(1, range.max),
    kg: kg,
    rule: hard ? LiftRule.ease : LiftRule.repeat,
  );
}
