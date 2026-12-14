import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_edge/data/workout_links.dart';
import 'package:openstrap_edge/ui2/activity/strength_measure.dart';
import 'package:openstrap_edge/ui2/activity/workout_strength_review.dart';

StrengthSession _session(
  int start, {
  int duration = 600,
  int? covered = 540,
  double? bpm = 130,
  Map<String, double>? weights = const {'bench_press': 500},
}) => (
  start: start,
  end: start + duration,
  covered: covered,
  bpm: bpm,
  volumeKg: weights,
);

LabelledStrength _pair(int start, int muscular) =>
    (session: _session(start), muscular: muscular, cardio: 100 - muscular);

void main() {
  final target = _session(6000);
  final history = [_pair(0, 60), _pair(900, 64), _pair(1800, 68)];
  test(
    'median of comparable labels, complementary shares and independent holdouts',
    () {
      final result = estimateStrengthSplit(target, [
        ...history,
        _pair(6000, 100),
        _pair(7000, 100),
        _pair(5999, 100),
        (session: _session(2800), muscular: 90, cardio: 11),
        for (final s in [
          _session(2800, bpm: 141),
          _session(3600, covered: 479),
          _session(4400, weights: {'bench_press': 399}),
          _session(5200, weights: {'squat': 500}),
        ])
          (session: s, muscular: 99, cardio: 1),
      ]);
      expect(result.gap, isNull);
      expect(result.matches, 3);
      expect(result.muscular, 64);
      expect(result.cardio, 36);
      expect(result.error, 4);
    },
  );
  test('no percentages with thin, invalid or inconsistent evidence', () {
    for (final s in [
      _session(6000, covered: null),
      _session(6000, covered: 601),
      _session(6000, bpm: double.nan),
      _session(6000, bpm: null),
      _session(6000, duration: 299, covered: 299),
      _session(6000, weights: null),
      _session(6000, weights: {'squat': 0}),
      _session(6000, weights: {'bench_press': double.infinity}),
    ]) {
      final result = estimateStrengthSplit(s, history);
      expect(result.muscular, isNull);
      expect(result.cardio, isNull);
    }
    expect(
      estimateStrengthSplit(target, history.take(2)).gap,
      SplitGap.comparisons,
    );
    expect(
      estimateStrengthSplit(target, [...history, history.first]).matches,
      2,
    );
    final unreliable = estimateStrengthSplit(target, [
      ...history,
      _pair(2700, 5),
    ]);
    expect(unreliable.gap, SplitGap.inconsistent);
    expect(unreliable.muscular, isNull);
    expect(unreliable.error, greaterThan(10));
  });

  test(
    'relative work keeps holds, bodyweight and volume separate and rejects partial logs',
    () {
      Map<String, Object?> set(
        String id,
        String key,
        int n, {
        num? kg,
        bool hold = false,
        LiftSide? side,
      }) => {
        'session_id': id,
        'start_ts': 1000,
        'exercise_key': key,
        if (hold) 'hold_sec': n else 'reps': n,
        'load_kg': kg,
        'side': side?.marker,
      };
      final WorkoutStrengthData data = (
        logId: 'now',
        motion: [],
        calibration: null,
        rows: [
          for (final (id, n) in [('one', 8), ('two', 12), ('now', 15)]) ...[
            set(id, 'bench_press', n, kg: 40),
            set(id, 'push_up', n),
            set(id, 'plank', n, hold: true),
            set(id, 'custom_test', n, kg: 40, side: LiftSide.left),
            if (id != 'now')
              set(id, 'custom_test', n, kg: 40, side: LiftSide.right),
            set(id, 'deadlift', n, kg: 50),
          ],
          set('now', 'deadlift', 3),
          set('bad', 'bench_press', 120, kg: 40),
          set('bad', 'bench_press', 1, kg: 501),
          set('other', 'push_up', 22, kg: 12),
          set('other', 'plank', 90, hold: true, kg: 10),
        ],
      );
      final lifts = LiftReview.from(data);
      expect(lifts['bench_press']!.load, (
        reference: 400.0,
        ratio: 1.5,
        count: 2,
      ));
      expect(lifts['push_up']!.work!.unit, WorkUnit.bodyweightReps);
      expect(lifts['plank']!.work!.unit, WorkUnit.holdSeconds);
      expect(lifts['plank']!.load!.ratio, 1.5);
      expect(lifts['push_up']!.load!.count, 2);
      expect(lifts['custom_test']!.load, isNull);
      expect(lifts['deadlift']!.load, isNull);
      expect(
        relativeLoad(lifts['push_up']!.work, [
          lifts['plank']!.work!,
          lifts['push_up']!.work!,
        ]),
        isNull,
      );
    },
  );
}
