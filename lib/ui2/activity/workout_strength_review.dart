import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:openstrap_analytics/edge.dart';

import '../../data/workout_links.dart';
import '../../data/workout_strength_inputs.dart';
import '../../l10n/app_localizations.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../skeleton/guide_plot.dart';
import '../theme.dart';
import 'catalogue.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart' show areaName;
import 'summary.dart' show LoggedSet, StrengthLog;

part 'workout_muscle_map.dart';
part 'workout_local_split.dart';

/// Use the summary's volume and side pairing. Compare complete exercise
/// logs only, so a missing load cannot look like a drop in performance.
class LiftReview {
  final StrengthLog log;
  final List<double> previousKg;
  final bool incomplete;
  final ExerciseWork? work;
  final RelativeLoad? load;
  LiftReview(
    this.log,
    this.previousKg,
    this.incomplete, {
    this.work,
    this.load,
  });

  double? get volumeKg => incomplete ? null : log.volumeKg;
  double? get meanKg => previousKg.isEmpty
      ? null
      : previousKg.reduce((a, b) => a + b) / previousKg.length;

  static Map<String, LiftReview> from(WorkoutStrengthData data) {
    final groups = <String, Map<String, List<LoggedSet>>>{};
    final invalid = <(String, String)>{};
    for (final row in data.rows) {
      final id = row['session_id'] as String;
      final key = row['exercise_key'];
      if (key is! String || key.trim().isEmpty) continue;
      final set = recordedSet(row);
      final sets = (groups[key] ??= {})[id] ??= [];
      if (set == null) {
        invalid.add((key, id));
      } else {
        sets.add(set);
      }
    }
    final result = <String, LiftReview>{};
    for (final entry in groups.entries) {
      final key = entry.key;
      final sets = entry.value[data.logId];
      if (sets == null || sets.isEmpty) continue;
      final current = StrengthLog(sets);
      bool partial(String id, StrengthLog log) =>
          invalid.contains((key, id)) ||
          log.hasUnloadedSets ||
          log.sets.any((s) => s.timed);
      ExerciseWork? work(String id, StrengthLog log) {
        if (invalid.contains((key, id)) ||
            log.isEmpty ||
            !balancedSides(log) ||
            (log.sets.first.side == null) !=
                (current.sets.first.side == null)) {
          return null;
        }
        if (log.sets.every((s) => s.timed && s.loadKg == null)) {
          return (
            unit: WorkUnit.holdSeconds,
            amount: log.holdSeconds.toDouble(),
          );
        }
        if (log.sets.every((s) => !s.timed && s.loadKg == null) &&
            exerciseByKey(key)?.bodyweight == true) {
          return (
            unit: WorkUnit.bodyweightReps,
            amount: log.repCount.toDouble(),
          );
        }
        if (log.sets.any((s) => s.timed || (s.loadKg ?? 0) <= 0)) return null;
        return (unit: WorkUnit.kgReps, amount: log.volumeKg!);
      }

      final history = <double>[];
      final previousWork = <ExerciseWork>[];
      for (final prior in entry.value.entries) {
        if (prior.key == data.logId) continue;
        final log = StrengthLog(prior.value);
        final kg = log.volumeKg;
        if (!partial(prior.key, log) && kg != null) history.add(kg);
        final amount = work(prior.key, log);
        if (amount != null) previousWork.add(amount);
      }
      final amount = work(data.logId!, current);
      result[key] = LiftReview(
        current,
        history,
        partial(data.logId!, current),
        work: amount,
        load: relativeLoad(amount, previousWork),
      );
    }
    return result;
  }
}

class WorkoutStrengthReview extends StatelessWidget {
  const WorkoutStrengthReview(this.data, {this.entered, super.key});
  final WhoopSplit? entered;
  final WorkoutStrengthData data;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final de = locale == 'de';
    final l = AppLocalizations.of(context);
    final units = unitsOf(context);
    final number = NumberFormat('#,##0.##', locale);
    String volume(double? kg) => kg == null
        ? '—'
        : '${number.format(units?.weightValue(kg) ?? kg)} ${units?.weightUnit ?? "kg"}';
    Widget title(String text) =>
        Text(text, style: F.head.copyWith(color: p.ink));
    Widget note(String text) =>
        Text(text, style: F.cap.copyWith(color: p.ink2, height: 1.4));
    Widget bar(double fraction, Color color) => ExcludeSemantics(
      child: ClipRRect(
        borderRadius: R.rSm,
        child: ColoredBox(
          color: p.segTrack,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: fraction,
            child: Container(height: 7, color: p.on(color)),
          ),
        ),
      ),
    );
    final lifts = LiftReview.from(data);
    final muscles = <MuscleArea, double>{};
    var unknown = 0;
    for (final e in lifts.entries) {
      final n = e.value.log.setCount;
      final credits = muscleSetCredits(e.key);
      if (credits.isEmpty) unknown += n;
      for (final m in credits.entries) {
        muscles[m.key] = (muscles[m.key] ?? 0) + m.value * n;
      }
    }
    final sorted = muscles.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    Widget exercise(String key, LiftReview lift) {
      final count = lift.log.setCount;
      final name =
          exerciseByKey(key)?.labelFor(locale) ??
          (de ? 'Unbekannte Übung' : 'Unknown exercise');
      final now = lift.volumeKg, mean = lift.meanKg;
      final top = math.max(now ?? 0.0, mean ?? 0.0);
      final load = lift.load;
      String ratio(double value) =>
          value < .01 ? '< ${number.format(.01)}' : number.format(value);
      final ref = load == null
          ? null
          : switch (lift.work!.unit) {
              WorkUnit.kgReps => volume(load.reference),
              WorkUnit.bodyweightReps =>
                '${number.format(load.reference)} ${de ? "Wdh." : "reps"}',
              WorkUnit.holdSeconds => '${number.format(load.reference)} s',
            };
      return Padding(
        padding: const EdgeInsets.only(top: S.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$name · $count ${l?.activitySummarySetUnit(count) ?? (count == 1 ? "set" : "sets")}',
              style: F.body.copyWith(color: p.ink),
            ),
            if (load != null) ...[
              Text(
                '${ratio(load.ratio)} × ${de ? "übliche Arbeit" : "usual work"}',
                key: ValueKey('relative-work-$key'),
                style: F.head.copyWith(color: p.on(C.purple)),
              ),
              note('Median · $ref · n = ${load.count}'),
            ] else
              note(de ? 'Relative Last · —' : 'Relative load · —'),
            if (lift.log.holdSeconds > 0) note('${lift.log.holdSeconds} s'),
            if (lift.log.repCount > 0) ...[
              note(
                '${lift.log.repCount} ${de ? "Wdh." : "reps"} · ${de ? "Volumen" : "Volume"} ${volume(now)}',
              ),
              if (now != null && top > 0) bar(now / top, C.purple),
              note('Ø ${volume(mean)} · n = ${lift.previousKg.length}'),
              if (mean != null && top > 0) bar(mean / top, C.blue),
            ],
          ],
        ),
      );
    }

    final covered = data.motion.fold(0, (n, b) => n + b.covered);
    final duration = data.motion.fold(0, (n, b) => n + b.seconds);
    final peaks = data.motion.map((b) => b.maxDynamicG).whereType<double>();
    final g = NumberFormat('0.####', locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LocalSplit(data.calibration, entered),
        Divider(color: p.line, height: S.x5),
        if (lifts.isNotEmpty) ...[
          title(de ? 'Relative Last je Übung' : 'Relative load per exercise'),
          note(
            de
                ? '1 × entspricht deinem Median aus mindestens zwei Einheiten der 30 Vortage. Je nach Übung zählen Volumen, Wiederholungen mit Körpergewicht oder Haltezeit ohne Zusatzlast.'
                : '1 × is your median from at least two sessions in the previous 30 days. The comparison uses volume, bodyweight reps or unloaded hold time.',
          ),
          note(
            de
                ? 'Gewicht × Wiederholungen je Übung. Ø aus den 30 Vortagen, n = Einheiten. Nur vollständig erfasste Gewichte. Seitenpaare zählen als ein Satz.'
                : 'Weight × reps per exercise. Average over the previous 30 days, n = sessions. Only fully logged weights. Paired sides count as one set.',
          ),
          for (final e in lifts.entries) exercise(e.key, e.value),
          Divider(color: p.line, height: S.x5),
          title(de ? 'Sätze je Muskelgruppe' : 'Sets by muscle group'),
          note(
            de
                ? 'Zuordnung laut Übungskatalog. Hauptmuskeln zählen voll, Hilfsmuskeln halb. Ein Satz kann mehrere Gruppen erreichen.'
                : 'Based on the exercise catalogue. Main muscles count fully and assisting muscles count half. One set may involve several groups.',
          ),
          if (sorted.isNotEmpty) ...[
            const SizedBox(height: S.x3),
            ExcludeSemantics(
              child: SizedBox(
                height: 190,
                child: CustomPaint(
                  key: const ValueKey('workout-muscle-map'),
                  painter: _MuscleMap(muscles, sorted.first.value, p),
                ),
              ),
            ),
            Text(
              de ? 'Vorne  ·  Hinten' : 'Front  ·  Back',
              textAlign: TextAlign.center,
              style: F.cap.copyWith(color: p.ink2),
            ),
            note(
              de
                  ? 'Je kräftiger die Farbe, desto mehr zugeordnete Sätze.'
                  : 'Deeper colour indicates more assigned sets.',
            ),
          ],
          for (final m in sorted) ...[
            const SizedBox(height: S.x2),
            Text(
              '${areaName(m.key, l)} · ${number.format(m.value)}',
              style: F.body.copyWith(color: p.ink),
            ),
            bar(m.value / sorted.first.value, C.teal),
          ],
          if (unknown > 0)
            note(
              de
                  ? 'Sätze ohne Zuordnung · $unknown'
                  : 'Unmapped sets · $unknown',
            ),
        ] else
          note(
            de
                ? 'Keine gültigen Sätze für diese Aktivität.'
                : 'No valid sets for this activity.',
          ),
        Divider(color: p.line, height: S.x5),
        title(de ? 'Bewegung · Hauptband' : 'Movement · primary band'),
        if (covered == 0)
          note(
            de
                ? 'Keine Beschleunigungsdaten für diesen Zeitraum gespeichert.'
                : 'No acceleration data stored for this time window.',
          )
        else ...[
          note(
            de
                ? 'Beschleunigungsdaten in $covered von $duration Sekunden. Die Balken zeigen die Abdeckung von Start bis Ende.'
                : 'Acceleration recorded in $covered of $duration seconds. Bars show coverage from start to finish.',
          ),
          const SizedBox(height: S.x2),
          SizedBox(
            height: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, b) in data.motion.indexed)
                  Expanded(
                    child: Semantics(
                      label: de
                          ? 'Abschnitt ${i + 1} · ${b.covered} von ${b.seconds} Sekunden'
                          : 'Interval ${i + 1} · ${b.covered} of ${b.seconds} seconds',
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        color: p.segTrack,
                        child: FractionallySizedBox(
                          alignment: Alignment.bottomCenter,
                          heightFactor: b.covered / b.seconds,
                          child: ColoredBox(color: p.on(C.blue)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (peaks.isNotEmpty)
            note(
              '${de ? "Höchste gespeicherte dynamische Beschleunigung" : "Highest recorded dynamic acceleration"} · ${g.format(peaks.reduce(math.max))} g',
            ),
        ],
        note(
          de
              ? 'Aus Bewegung und Sätzen lässt sich hier keine Muskelbelastung ablesen.'
              : 'Movement and sets do not measure muscular strain here.',
        ),
      ],
    );
  }
}
