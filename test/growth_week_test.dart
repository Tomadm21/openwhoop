import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/activity/growth_band.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';

void main() {
  test('weekly targets apply to both halves of a custom split', () {
    final plan = GrowthWeek(0, 7, 0, {}).prescribe(
      ['bench_press', 'leg_press'],
      GymFocus.balanced,
      5,
      alternate: ['push_up'],
      target: (key) => switch (key) {
        'bench_press' => 3,
        'push_up' => 1,
        _ => 0,
      },
    );
    expect(plan.goal[MuscleArea.chest], 11);
    expect(plan.direct[MuscleArea.chest], 11);
    expect(plan.direct[MuscleArea.triceps], isNull);
    expect(plan.limits, {'bench_press': 3, 'leg_press': 0});
    expect(plan.remainingDays, 5);
  });

  test(
    'weekly work includes assisting and bodyweight sets and respects calendar boundaries',
    () {
      final now = DateTime(2026, 3, 29, 18);
      Map<String, Object?> row(int day, String key, int? rpe) => {
        'session_end':
            DateTime(2026, 3, day, 10).millisecondsSinceEpoch ~/ 1000,
        'exercise_key': key,
        'rpe': rpe,
        'reps': 10,
      };
      final history = GrowthWeek.fromRows([
        row(22, 'bench_press', 8),
        row(30, 'bench_press', 8),
        for (var i = 0; i < 6; i++) row(23, 'push_up', 8),
        row(23, 'barbell_curl', null),
        row(23, 'unknown', 9),
        row(23, 'barbell_row', 5),
      ], now);
      expect(history.loggedDays, 1);
      expect(history.uncounted, 2);
      expect(history.done[MuscleArea.chest], 6);
      expect(history.done[MuscleArea.triceps], 3);
      expect(history.done[MuscleArea.biceps], isNull);
      final plan = history.prescribe(gymB, GymFocus.balanced, 2);
      expect(plan.remainingDays, 1);
      expect(plan.limits['incline_db_press'], 0);
      expect(plan.limits['triceps_pushdown'], 2);
      expect(plan.limits['back_squat'], 3);
      expect(history.prescribe(gymB, GymFocus.balanced, 3).remainingDays, 1);
      expect(
        GrowthWeek.fromRows([
          row(23, 'bench_press', 8),
        ], DateTime(2026, 3, 30)).done,
        isEmpty,
      );
    },
  );

  test(
    'planned frequency, priority and coverage change today’s lift order and limits',
    () {
      final history = GrowthWeek(1, 4, 0, {MuscleArea.quads: 5});
      final plan = history.prescribe(gymA, GymFocus.balanced, 2);
      expect(plan.limits.keys.first, 'bench_press');
      expect(plan.limits['leg_press'], 1);
      expect(
        history.prescribe(gymA, GymFocus.quads, 2).limits.keys.first,
        'leg_press',
      );
      expect(
        history.prescribe(gymA, GymFocus.quads, 2).goal[MuscleArea.quads],
        10,
      );
      final full = GrowthWeek(
        2,
        3,
        0,
        {},
      ).prescribe(gymA, GymFocus.balanced, 2);
      expect(full.limits.values, everyElement(0));
    },
  );

  const day = '2026-03-29';
  final payload = <String, dynamic>{
    'crossday_date': day,
    'status': {
      'today_day': day,
      'overnight_day': day,
      'overnight_state': 'ready',
      'activity_day': day,
    },
    'daily': {'readiness': 55, 'strain': 12},
    'coach': {
      'strain_target': {'high': 10},
    },
    'sleep': {'duration_min': 330, 'need_min': 480},
    'hrv': {'rmssd': 32, 'baseline': 50, 'confidence': .9},
    'nocturnal': {'sleeping_hr_avg': 62, 'elevated': true},
    'anomaly': {'date': '2026-03-28', 'flagged': true},
  };
  test(
    'current sleep and daily load can pause progression; one band value cannot',
    () {
      final band = GrowthBand.fromToday(payload, day);
      expect(band.aboveStrain, isTrue);
      expect(band.shortNight, isTrue);
      expect(band.lowAutonomicRecovery, isFalse);
      expect(band.unusualNight, isFalse);
      final review = GrowthReview(
        lifts: {},
        energy: const NutrientMean(null, 0, 0),
        protein: const NutrientMean(null, 0, 0),
        band: band,
        readiness: band.readiness,
      );
      expect(
        review.advice(gymA, GymFocus.balanced, 3, null).move,
        CoachMove.bandHold,
      );
      expect(
        GrowthBand.fromToday({...payload, 'sleep': {}}, day).holdProgression,
        isFalse,
      );
      expect(
        GrowthBand.fromToday({
          ...payload,
          'daily': {},
        }, day).lowAutonomicRecovery,
        isTrue,
      );
    },
  );

  test(
    'only recent measured multi-day load and recovery can hold progression',
    () {
      final signals = {
        ...payload,
        'daily': {},
        'sleep': {},
        'hrv': {},
        'nocturnal': {},
        'overreaching': {
          'value': {'both_point_same_way': true},
          'confidence': .8,
        },
        'load': {
          'value': {'ctl': 30, 'atl': 48},
          'confidence': .8,
        },
      };
      final band = GrowthBand.fromToday(signals, day);
      expect(band.holdProgression, isTrue);
      expect(band.acute, 48);
      final stale = GrowthBand.fromToday({
        ...signals,
        'crossday_date': '2026-03-26',
      }, day);
      expect(stale.acute, isNull);
      expect(stale.limitExtra, isFalse);
    },
  );
  test('provisional, prior-night, stale and missing measurements abstain', () {
    for (final status in [
      {
        'today_day': day,
        'overnight_state': 'building',
        'showing_prior_overnight': true,
      },
      {
        'today_day': '2026-03-28',
        'overnight_state': 'ready',
        'overnight_day': '2026-03-28',
      },
      <String, dynamic>{},
    ]) {
      final band = GrowthBand.fromToday({...payload, 'status': status}, day);
      expect(band.readiness, isNull);
      expect(band.limitExtra, isFalse);
    }
    final band = GrowthBand.fromToday({
      ...payload,
      'daily': {
        'readiness': {'value': 10, 'confidence': 0},
      },
      'sleep': {},
      'hrv': {},
      'coach': {},
      'anomaly': {},
    }, day);
    expect(band.readiness, isNull);
    expect(band.limitExtra, isFalse);
  });
}
