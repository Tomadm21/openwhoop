import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/growth_cycle.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/growth_week.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/ui2/activity/strength_measure.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const personal = GymPreferences(
    posture: WorkPosture.standing,
    activity: DailyActivity.strenuous,
    unavailable: {GymGear.bench},
    avoid: {MuscleArea.biceps},
    excluded: {'leg_press'},
    rule: CoachRule.compact,
    wish: 'Kurze Einheiten vor der Arbeit',
  );
  const plan = GymProgram(preferences: personal);
  const week = GrowthWeek(0, 7, 0, {});
  final now = DateTime(2026, 10, 26, 12);

  test(
    'old cycle, complete preferences and undo share one acknowledged write',
    () async {
      SharedPreferences.setMockInitialValues({
        GymProgramStore.key:
            '{"current":{"goal":"build","split":"fullBody","swaps":[],"reduced":[]}}',
      });
      await Prefs.reload();
      final store = GymProgramStore.read();
      expect(store.current.template(true), gymA);
      expect(await store.apply(plan), isTrue);
      await Prefs.reload();
      final restored = GymProgramStore.read();
      expect(restored.current.toJson(), plan.toJson());
      expect(nextGymPlan({}), ['cable_fly', 'romanian_deadlift']);
      expect(
        nextGymPlan({
          'bench_press': [LoggedSet('bench_press', 8, at: now)],
        }),
        ['incline_db_press', 'triceps_pushdown', 'back_squat'],
      );
      expect(await restored.undo(), isTrue);
      await Prefs.reload();
      expect(nextGymPlan({}), gymA);
      expect(GymProgramStore.read().previous, isNull);
    },
  );

  test('reject malformed choices or an empty program as a unit', () {
    for (final invalid in [
      null,
      {...personal.toJson(), 'posture': 'unknown'},
      {
        ...personal.toJson(),
        'unavailable': ['made_up'],
      },
      {
        ...personal.toJson(),
        'avoid': ['back', 'back'],
      },
      {
        ...personal.toJson(),
        'excluded': ['unknown'],
      },
      {...personal.toJson(), 'rule': 'none'},
      {...personal.toJson(), 'wish': 'x' * 241},
      {
        ...personal.toJson(),
        'excluded': [...gymA, ...gymB],
      },
    ]) {
      expect(
        GymProgram.parse({...plan.toJson(), 'preferences': invalid}),
        isNull,
      );
    }
  });

  test(
    'equipment substitutions respect exclusions, helpers and later suggestions',
    () {
      const prefs = GymPreferences(
        unavailable: {
          GymGear.barbell,
          GymGear.cable,
          GymGear.legPress,
          GymGear.incline,
        },
        avoid: {MuscleArea.biceps},
        excluded: {'overhead_extension'},
      );
      const one = GymProgram(preferences: prefs);
      expect(one.template(true), isEmpty);
      expect(one.template(false), ['push_up']);
      expect(nextGymPlan({}, program: one), ['push_up']);
      expect(
        nextGymPlan({
          'push_up': [LoggedSet('push_up', 10, at: now)],
        }, program: one),
        ['push_up'],
      );
      final prescribed = prescribeGymWeek(
        week,
        ['push_up'],
        GymFocus.chest,
        2,
        program: one,
      );
      expect(prescribed.goal[MuscleArea.chest], 6);
      expect(prescribed.limits, {'push_up': 3});
      expect(prefs.allows('pull_up'), isFalse);
      expect(one.target('bench_press', GymFocus.chest, 2), 0);
      const review = GrowthCycle([], {
        'push_up': (trend: LiftTrend.level, visits: [], dose: null),
        'bench_press': (trend: LiftTrend.falling, visits: [], dose: null),
      });
      expect(review.suggest(one, GymFocus.chest, 2).toJson(), one.toJson());
    },
  );

  test(
    'work posture and coach priority survive weekly sorting without overriding caps',
    () {
      const previous = GrowthWeek(1, 6, 0, {MuscleArea.back: 20});
      const seated = GymProgram(
        preferences: GymPreferences(posture: WorkPosture.seated),
      );
      expect(seated.template(true).take(2), ['leg_press', 'romanian_deadlift']);
      const priority = GymProgram(
        preferences: GymPreferences(
          posture: WorkPosture.seated,
          rule: CoachRule.backFirst,
        ),
      );
      final ordered = prescribeGymWeek(
        previous,
        priority.template(true),
        GymFocus.chest,
        2,
        program: priority,
      );
      expect(ordered.limits.keys.first, 'barbell_row');
      expect(ordered.limits['barbell_row'], 0);
      expect(
        activeGymLifts(
          priority.template(true),
          ordered,
          const MuscleSoreness(),
        ),
        isNot(contains('barbell_row')),
      );
      const heavy = GymProgram(
        preferences: GymPreferences(activity: DailyActivity.strenuous),
      );
      const short = GymProgram(
        preferences: GymPreferences(rule: CoachRule.compact),
      );
      expect(heavy.target('bench_press', GymFocus.chest, 2), 4);
      expect(heavy.target('bench_press', GymFocus.balanced, 6, easy: true), 1);
      expect(short.target('bench_press', GymFocus.chest, 2), 2);
      expect(plan.target('cable_fly', GymFocus.chest, 2), 2);
    },
  );

  test(
    'manual reductions follow the coach limit and soreness respects weekly caps',
    () {
      const compact = GymProgram(
        preferences: GymPreferences(rule: CoachRule.compact),
        reduced: {'bench_press'},
      );
      const pain = MuscleSoreness(scores: {MuscleArea.chest: 7});
      const recurrent = MuscleSoreness(
        scores: {MuscleArea.chest: 4},
        recurrent: {MuscleArea.chest},
      );
      const standard = GymProgram();
      expect(compact.target('bench_press', GymFocus.chest, 2), 1);
      expect(
        compact.sessionTarget(
          'bench_press',
          GymFocus.chest,
          2,
          soreness: const MuscleSoreness(),
          extra: 'bench_press',
        ),
        1,
      );
      for (final soreness in [pain, recurrent]) {
        expect(
          standard.sessionTarget(
            'bench_press',
            GymFocus.balanced,
            2,
            soreness: soreness,
            week: const WeekPrescription(1, {}, {'bench_press': 2}),
          ),
          2,
        );
        expect(
          standard.sessionTarget(
            'bench_press',
            GymFocus.balanced,
            2,
            soreness: soreness,
            week: const WeekPrescription(1, {}, {'bench_press': 0}),
          ),
          0,
        );
        expect(
          plan.sessionTarget(
            'bench_press',
            GymFocus.balanced,
            2,
            soreness: soreness,
          ),
          0,
        );
      }
    },
  );

  test(
    'timed work counts once and left/right pairs never cross exercises or sessions',
    () {
      final ts = now.millisecondsSinceEpoch ~/ 1000;
      Map<String, Object?> row(
        String id,
        String key, {
        LiftSide? side,
        int? seconds,
        int? reps,
      }) => {
        'session_id': id,
        'session_start': ts - 300,
        'session_end': ts,
        'exercise_key': key,
        'note': side?.marker,
        'hold_sec': seconds,
        'reps': reps ?? (seconds == null ? 8 : 0),
        'rpe': 8,
        'load_kg': 10.0,
      };
      final cycle = GrowthCycle.fromRows(now, [
        row('a', 'plank', seconds: 45),
        row('a', 'plank', seconds: -1),
        row('a', 'plank', seconds: 45, reps: 8),
        row('a', 'custom_one', side: LiftSide.left),
        row('a', 'custom_one', side: LiftSide.right),
        row('a', 'custom_one', side: LiftSide.left),
        row('a', 'custom_two', side: LiftSide.right),
        row('b', 'custom_one', side: LiftSide.right),
      ]);
      expect(cycle.weeks.last.sets, 5);
      expect(cycle.weeks.last.loggedDays, 1);
      expect(cycle.lifts, isEmpty);
    },
  );
}
