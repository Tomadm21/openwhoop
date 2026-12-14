import '../../data/day_label.dart';
import '../../data/journal_fields.dart';
import 'catalogue.dart';

import 'personal_lifts.dart' show MuscleArea;

export 'personal_lifts.dart' show MuscleArea;

enum SorenessAction { usual, hold, reduce, rest }

const _groups = <String, MuscleArea>{
  'chest': MuscleArea.chest,
  'back': MuscleArea.back,
  'lats': MuscleArea.back,
  'trapezius': MuscleArea.back,
  'shoulders': MuscleArea.shoulders,
  'biceps': MuscleArea.biceps,
  'brachialis': MuscleArea.biceps,
  'triceps': MuscleArea.triceps,
  'quads': MuscleArea.quads,
  'hamstrings': MuscleArea.hamstrings,
  'glutes': MuscleArea.glutes,
  'soleus': MuscleArea.calves,
  'calves': MuscleArea.calves,
  'core': MuscleArea.core,
  'abs': MuscleArea.core,
  'obliquus externus abdominis': MuscleArea.core,
};

/// Core lifts use the broad "legs" tag. For these lifts distinguish the knee
/// extensors from the posterior chain before consulting the catalogue tags.
Map<MuscleArea, double> muscleSetCredits(String key) {
  final lift = exerciseByKey(key);
  if (lift == null) return {};
  final credits = <MuscleArea, double>{};
  for (final tag in lift.secondaryMuscles) {
    final area = _groups[tag.toLowerCase()];
    if (area != null) credits[area] = .5;
  }
  for (final (index, tag) in lift.primaryMuscles.indexed) {
    final area = _groups[tag.toLowerCase()];
    if (area != null) {
      // Core rows list the main mover first and helpers afterwards. Imported
      // rows already distinguish multiple primary muscles from secondary ones.
      credits[area] = lift.fromWger || index == 0 ? 1 : .5;
    }
  }
  switch (key) {
    case 'back_squat':
    case 'front_squat':
    case 'leg_press':
      credits[MuscleArea.quads] = 1;
    case 'romanian_deadlift':
    case 'deadlift':
      credits[MuscleArea.hamstrings] = 1;
    case 'hip_thrust':
      credits[MuscleArea.hamstrings] = .5;
  }
  return credits;
}

Set<MuscleArea> musclesForLift(String key) =>
    muscleSetCredits(key).keys.toSet();

int? _rating(Object? value) =>
    value is num &&
        value.isFinite &&
        value >= 1 &&
        value <= 10 &&
        value == value.toInt()
    ? value.toInt()
    : null;

class MuscleSoreness {
  final Map<MuscleArea, int> scores;
  final Set<MuscleArea> recurrent;
  const MuscleSoreness({this.scores = const {}, this.recurrent = const {}});

  factory MuscleSoreness.fromJournal(
    String today,
    Map<String, Map<String, JournalMetricValue>> days,
  ) {
    final middle = dayLabelBefore(today, 7)!;
    final start = dayLabelBefore(today, 14)!;
    final recent = <MuscleArea>{};
    final earlier = <MuscleArea>{};
    for (final e in days.entries) {
      if (e.key.compareTo(start) < 0 || e.key.compareTo(today) >= 0) continue;
      for (final area in MuscleArea.values) {
        if ((_rating(e.value[area.field]?.value) ?? 0) >= 7) {
          (e.key.compareTo(middle) >= 0 ? recent : earlier).add(area);
        }
      }
    }
    return MuscleSoreness(
      scores: {
        for (final a in MuscleArea.values)
          a: ?_rating(days[today]?[a.field]?.value),
      },
      recurrent: recent.intersection(earlier),
    );
  }

  /// A live workout keeps its pre-session check-in through a midnight or restart.
  Map<String, Object?> toDraft() => {
    'scores': {for (final e in scores.entries) e.key.name: e.value},
    'recurrent': [for (final a in recurrent) a.name],
  };
  factory MuscleSoreness.fromDraft(Object? raw) {
    if (raw is! Map) return const MuscleSoreness();
    final values = raw['scores'];
    final past = raw['recurrent'];
    return MuscleSoreness(
      scores: {
        if (values is Map)
          for (final a in MuscleArea.values) a: ?_rating(values[a.name]),
      },
      recurrent: {
        if (past is List)
          for (final a in MuscleArea.values)
            if (past.contains(a.name)) a,
      },
    );
  }

  SorenessAction actionFor(String key) {
    var result = SorenessAction.usual;
    for (final area in musclesForLift(key)) {
      final score = scores[area];
      if (score == null || score < 4) continue;
      if (score >= 9) return SorenessAction.rest;
      if (score >= 7 || recurrent.contains(area)) {
        result = SorenessAction.reduce;
      } else if (result == SorenessAction.usual) {
        result = SorenessAction.hold;
      }
    }
    return result;
  }

  int target(String key, int base, String? extra) => switch (actionFor(key)) {
    SorenessAction.rest => 0,
    SorenessAction.reduce => base > 1 ? base - 1 : 1,
    SorenessAction.hold => base,
    SorenessAction.usual => base + (key == extra ? 1 : 0),
  };
}
