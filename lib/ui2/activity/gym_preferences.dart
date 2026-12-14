import 'package:flutter/widgets.dart' show StringCharacters;

import 'catalogue.dart';
import 'muscle_soreness.dart';

enum WorkPosture { unspecified, seated, standing, mixed }

enum DailyActivity { unspecified, light, moderate, strenuous }

enum CoachRule { none, compact, single, backFirst }

enum GymGear {
  barbell('Barbell'),
  dumbbell('Dumbbell'),
  bench('Bench'),
  incline('Incline bench'),
  cable('Cable machine'),
  pullUp('Pull-up bar'),
  legPress('Leg press');

  const GymGear(this.tag);
  final String tag;
}

/// Explicit planning choices only. No inference from the note, journal, job
/// title or wearable. An empty equipment exclusion list means no filter.
class GymPreferences {
  const GymPreferences({
    this.posture = WorkPosture.unspecified,
    this.activity = DailyActivity.unspecified,
    this.unavailable = const {},
    this.avoid = const {},
    this.excluded = const {},
    this.rule = CoachRule.none,
    this.wish = '',
  });

  final WorkPosture posture;
  final DailyActivity activity;
  final Set<GymGear> unavailable;
  final Set<MuscleArea> avoid;
  final Set<String> excluded;
  final CoachRule rule;
  final String wish;
  static const maxWish = 240;

  bool get limitsVolume =>
      activity == DailyActivity.strenuous ||
      rule == CoachRule.compact ||
      rule == CoachRule.single;

  int volume(int sets) {
    if (activity == DailyActivity.strenuous && sets > 1) sets--;
    if (rule == CoachRule.single && sets > 1) return 1;
    if (rule == CoachRule.compact && sets > 2) return 2;
    return sets;
  }

  /// These three guided variants have no equipment tag in the catalogue.
  /// The hip thrust uses a bench and bar, the extension a dumbbell.
  Set<GymGear> missing(String key) {
    if (unavailable.isEmpty) return const {};
    final tags = exerciseByKey(key)?.equipment ?? const <String>[];
    return {
      for (final gear in unavailable)
        if (tags.contains(gear.tag) ||
            key == 'leg_press' && gear == GymGear.legPress ||
            key == 'hip_thrust' &&
                (gear == GymGear.bench || gear == GymGear.barbell) ||
            key == 'overhead_extension' && gear == GymGear.dumbbell)
          gear,
    };
  }

  bool avoids(String key) =>
      excluded.contains(key) ||
      (avoid.isNotEmpty && musclesForLift(key).any(avoid.contains));

  bool allows(String key) => !avoids(key) && missing(key).isEmpty;

  /// Stable partition, preserving the weekly priority within each group.
  List<String> order(Iterable<String> keys) {
    if (rule != CoachRule.backFirst &&
        posture != WorkPosture.seated &&
        posture != WorkPosture.standing) {
      return keys.toList();
    }
    final first = <String>[], rest = <String>[];
    for (final key in keys) {
      final muscles = muscleSetCredits(key);
      final lower =
          muscles[MuscleArea.quads] == 1 ||
          muscles[MuscleArea.glutes] == 1 ||
          muscles[MuscleArea.hamstrings] == 1;
      final priority = rule == CoachRule.backFirst
          ? muscles[MuscleArea.back] == 1
          : posture == WorkPosture.seated
          ? lower
          : !lower;
      (priority ? first : rest).add(key);
    }
    return [...first, ...rest];
  }

  Map<String, Object> toJson() => {
    'posture': posture.name,
    'activity': activity.name,
    'unavailable': unavailable.map((e) => e.name).toList()..sort(),
    'avoid': avoid.map((e) => e.name).toList()..sort(),
    'excluded': excluded.toList()..sort(),
    'rule': rule.name,
    'wish': wish,
  };

  static GymPreferences? parse(Object? raw) {
    if (raw is! Map) return null;
    T? value<T extends Enum>(List<T> options, Object? item) =>
        options.where((v) => v.name == item).firstOrNull;
    Set<T>? selection<T extends Enum>(List<T> options, Object? list) {
      if (list is! List || list.length > options.length) return null;
      final result = {for (final item in list) ?value(options, item)};
      return result.length == list.length ? Set.unmodifiable(result) : null;
    }

    final posture = value(WorkPosture.values, raw['posture']);
    final activity = value(DailyActivity.values, raw['activity']);
    final rule = value(CoachRule.values, raw['rule']);
    final gear = selection(GymGear.values, raw['unavailable']);
    final avoid = selection(MuscleArea.values, raw['avoid']);
    final excluded = raw['excluded'], wish = raw['wish'];
    if (posture == null ||
        activity == null ||
        rule == null ||
        gear == null ||
        avoid == null ||
        excluded is! List ||
        !excluded.every((key) => key is String) ||
        excluded.toSet().length != excluded.length ||
        wish is! String ||
        wish.characters.length > maxWish ||
        (wish.isNotEmpty && rule == CoachRule.none)) {
      return null;
    }
    return GymPreferences(
      posture: posture,
      activity: activity,
      rule: rule,
      unavailable: gear,
      avoid: avoid,
      excluded: Set.unmodifiable(excluded.cast<String>()),
      wish: wish,
    );
  }
}
