// Local audit of the first set in each visit. This is a fixed scenario
// replay, not an inference about what settings the user chose in the past.
import 'dart:io';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Visit {
  final String key;
  final int start, end;
  final sets = <LoggedSet>[];
  _Visit(this.key, this.start, this.end);
}

class _Counts {
  int visits = 0, comparable = 0, proposed = 0, repeated = 0;
  int proposedOnly = 0, repeatedOnly = 0, missingEffort = 0;
  int atLimit = 0, effortKnown = 0;
  final byRule = <String, int>{};

  Map<String, Object> get result => {
    'visits': visits,
    'compared': comparable,
    'proposal_exact': proposed,
    'repeat_exact': repeated,
    'proposal_only': proposedOnly,
    'repeat_only': repeatedOnly,
    'previous_missing_effort': missingEffort,
    'observed_effort_known': effortKnown,
    'observed_rpe_10': atLimit,
    'rules': byRule,
  };

  void compare(_Visit current, _Visit? prior, int count) {
    visits++;
    if (prior == null ||
        prior.end >= current.start ||
        current.start - prior.end > const Duration(days: 28).inSeconds) {
      return;
    }
    final exercise = exerciseByKey(current.key);
    if (exercise == null) return;
    final observed = current.sets.first;
    final last = prior.sets.last;
    if (!validRepSet(observed) || !validRepSet(last)) return;
    final choice = nextSetTarget(
      previous: prior.sets,
      today: const [],
      setCount: count,
      stepKg: exercise.step,
    );
    if (choice.rule == LiftRule.first) return;
    comparable++;
    byRule.update(choice.rule.name, (v) => v + 1, ifAbsent: () => 1);
    if (prior.sets.reversed.take(count).any((s) => s.rpe == null)) {
      missingEffort++;
    }
    if (observed.rpe != null) effortKnown++;
    if (observed.rpe == 10) atLimit++;
    bool exact(double? kg, int reps) =>
        observed.reps == reps &&
        (kg == null
            ? observed.loadKg == null
            : observed.loadKg != null && (kg - observed.loadKg!).abs() < 1e-6);
    final proposal = exact(choice.kg, choice.reps);
    final baseline = exact(last.loadKg, last.reps);
    if (proposal) proposed++;
    if (baseline) repeated++;
    if (proposal && !baseline) proposedOnly++;
    if (!proposal && baseline) repeatedOnly++;
  }
}

/// Reads the production query in a separate read-only connection. No schema
/// migration, app startup, on-open repairs, or printing of individual visits.
Future<Map<String, Object>> replayStrength(File copy) async {
  if (!await copy.exists()) throw ArgumentError('Database copy is missing');
  final db = await databaseFactoryFfi.openDatabase(
    copy.absolute.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  final List<Map<String, Object?>> rows;
  try {
    rows = await LocalDb.recentTrainingSets(
      executor: db,
      sinceDate: DateTime.fromMillisecondsSinceEpoch(0),
    );
  } finally {
    await db.close();
  }
  final visits = <(String, String), _Visit>{};
  for (final row in rows) {
    final id = row['session_id'], key = row['exercise_key'];
    final start = row['session_start'], end = row['session_end'];
    if (id is! String ||
        key is! String ||
        start is! int ||
        end is! int ||
        start <= 0 ||
        end <= start) {
      continue;
    }
    final visit = visits.putIfAbsent((id, key), () => _Visit(key, start, end));
    final rpe = row['rpe'];
    final kg = row['load_kg'];
    visit.sets.add(
      LoggedSet(
        key,
        row['reps'] is int ? row['reps'] as int : 0,
        loadKg: kg == null
            ? null
            : kg is num
            ? kg.toDouble()
            : double.nan,
        rpe: rpe is int && rpe >= 1 && rpe <= 10 ? rpe : null,
        at: DateTime.fromMillisecondsSinceEpoch(end * 1000),
      ),
    );
  }
  // SQL delivers visits by descending end time but sets in ascending sequence.
  // Overlaps cannot supply a complete prior workout at the start of this one.
  final previous = <String, _Visit>{};
  final scenarios = {
    for (final n in [2, 3]) n: _Counts(),
  };
  for (final visit in visits.values.toList().reversed) {
    for (final e in scenarios.entries) {
      e.value.compare(visit, previous[visit.key], e.key);
    }
    previous[visit.key] = visit;
  }
  return {
    'rep_range': RepRange.standard.label,
    'increment': 'catalogue_kg',
    'scenarios': {
      for (final e in scenarios.entries) 'sets_${e.key}': e.value.result,
    },
  };
}
