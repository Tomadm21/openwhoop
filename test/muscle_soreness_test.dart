import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';

void main() {
  test('scores 1–10 change only exercises involving that muscle', () {
    for (var n = 1; n <= 10; n++) {
      final s = MuscleSoreness(scores: {MuscleArea.chest: n});
      expect(s.target('leg_press', 3, null), 3);
      expect(
        s.target('bench_press', 3, 'bench_press'),
        n <= 3
            ? 4
            : n <= 6
            ? 3
            : n <= 8
            ? 2
            : 0,
      );
    }
    expect(
      musclesForLift('romanian_deadlift'),
      contains(MuscleArea.hamstrings),
    );
    expect(musclesForLift('leg_press'), isNot(contains(MuscleArea.hamstrings)));
    expect(
      MuscleSoreness(
        scores: {MuscleArea.triceps: 10},
      ).target('incline_db_press', 3, null),
      0,
    );
    expect(
      MuscleSoreness(
        scores: {MuscleArea.triceps: 8},
      ).target('triceps_pushdown', 1, null),
      1,
    );
  });

  test(
    'missing, old, legacy and corrupt values never become today’s rating',
    () {
      final key = MuscleArea.chest.field;
      Map<String, JournalMetricValue> score(double n) => {
        key: JournalMetricValue(n),
      };
      const today = '2026-03-30'; // day after DST switch in Berlin
      final days = {
        '2026-03-15': score(10),
        '2026-03-16': score(7),
        '2026-03-23': score(8),
        '2026-03-31': score(10),
        today: {'soreness': const JournalMetricValue(5)},
      };
      final empty = MuscleSoreness.fromJournal(today, days);
      expect(empty.scores, isEmpty);
      expect(empty.actionFor('bench_press'), SorenessAction.usual);
      final recurring = MuscleSoreness.fromJournal(today, {
        ...days,
        today: score(4),
      });
      expect(recurring.target('bench_press', 3, 'bench_press'), 2);
      expect(
        MuscleSoreness.fromJournal(today, {
          ...days,
          '2026-03-16': {},
          today: score(4),
        }).actionFor('bench_press'),
        SorenessAction.hold,
      );
      expect(
        MuscleSoreness.fromDraft(
          recurring.toDraft(),
        ).target('bench_press', 3, null),
        2,
      );
      for (final n in [-1.0, 0.0, 1.5, 11.0, double.nan]) {
        expect(
          MuscleSoreness.fromJournal(today, {today: score(n)}).scores,
          isEmpty,
        );
      }
      expect(MuscleSoreness.fromDraft(null).scores, isEmpty);
    },
  );
}
