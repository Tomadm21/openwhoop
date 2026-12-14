import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/date_text.dart';
import '../charts.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../grammar.dart';
import '../presentation.dart';
import '../studio.dart' show StudioTabs;
import '../theme.dart';
import 'catalogue.dart';
import 'lift_guide.dart' show liftThumbnail;
import 'strength_lift_label.dart';
import 'summary.dart';
import 'strength_measure.dart';

/// One exercise in one finished workout. The order of sets is the log order.
class ExerciseSession {
  const ExerciseSession(this.id, this.end, this.sets);

  final String id;
  final DateTime end;
  final List<LoggedSet> sets;

  /// Keep the repetitions attached to the set that actually carried the load.
  /// With no weighted set, show the longest bodyweight set in the readout.
  LoggedSet? get top {
    final holds = sets.where(validTimedSet);
    if (holds.isNotEmpty) {
      return holds.reduce((a, b) => a.holdSec! >= b.holdSec! ? a : b);
    }
    final valid = sets.where(validRepSet).toList();
    if (valid.isEmpty) return null;
    return StrengthLog(valid).topSet ??
        valid.reduce((a, b) => a.reps >= b.reps ? a : b);
  }
}

class ExerciseHistory extends StatefulWidget {
  const ExerciseHistory({
    super.key,
    required this.sessions,
    required this.onRetry,
    this.loadRange,
    this.openSession,
  });

  /// Most recent first. Null means the read failed.
  final Map<String, List<ExerciseSession>>? sessions;
  final VoidCallback onRetry;

  /// Only sessions available in the workout list can open a full summary.
  final VoidCallback? Function(String id)? openSession;
  final Future<Map<String, List<ExerciseSession>>> Function(int days)?
  loadRange;

  @override
  State<ExerciseHistory> createState() => _ExerciseHistoryState();
}

class _ExerciseHistoryState extends State<ExerciseHistory> {
  String? _exercise;
  LiftSide? _side;
  bool _sideChosen = false;
  bool _estimate = false;
  String? _session;
  int _days = 28;
  Future<Map<String, List<ExerciseSession>>>? _expanded;

  @override
  void didUpdateWidget(ExerciseHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sessions, widget.sessions) ||
        oldWidget.loadRange != widget.loadRange) {
      // A privacy edit or a completed session invalidates every date range.
      if (widget.loadRange == null) _days = 28;
      _expanded = _days == 28 || widget.sessions == null
          ? null
          : widget.loadRange!(_days);
    }
  }

  String _range(int days, bool de) => days == 0
      ? (de ? 'Gesamt' : 'All time')
      : (de ? '$days Tage' : '$days days');

  Future<void> _chooseRange(bool de) async {
    final days = await showHealthSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (c) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  de ? 'Zeitraum' : 'Date range',
                  style: F.t2.copyWith(color: p.ink),
                ),
                for (final n in [7, 28, 90, 365, 0])
                  Semantics(
                    selected: _days == n,
                    child: Pressable(
                      onTap: () => Navigator.pop(c, n),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _range(n, de),
                              style: F.body.copyWith(color: p.ink),
                            ),
                          ),
                          if (_days == n)
                            HealthIcon(
                              LucideIcons.check,
                              color: p.ink,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || days == null || days == _days || widget.loadRange == null) {
      return;
    }
    setState(() {
      _session = null;
      _days = days;
      _expanded = days == 28 || widget.sessions == null
          ? null
          : widget.loadRange!(days);
    });
  }

  Future<void> _choose(
    List<String> keys,
    String current,
    String language,
    Map<String, List<ExerciseSession>> data,
  ) async {
    final de = language == 'de';
    final names = {for (final key in keys) key: _name(key, language)};
    var query = '';
    final choice = await showHealthSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final p = P.of(c);
          final matches = keys.where((key) =>
              names[key]!.toLowerCase().contains(query)).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
              child: ListView(
                shrinkWrap: true,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(S.x4),
                children: [
                  Row(children: [
                    Expanded(child: Text(de ? 'Übung wählen' : 'Choose exercise',
                        style: F.t2.copyWith(color: p.ink))),
                    Pressable(
                      semanticLabel: MaterialLocalizations.of(c).closeButtonLabel,
                      onTap: () => Navigator.pop(c),
                      child: HealthIcon(LucideIcons.x, color: p.ink2),
                    ),
                  ]),
                  if (keys.length > 5) ...[
                    const SizedBox(height: S.x2),
                    TextField(
                      key: const ValueKey('history-exercise-search'),
                      onChanged: (v) => update(() => query = v.trim().toLowerCase()),
                      style: F.body.copyWith(color: p.ink),
                      decoration: InputDecoration(
                        labelText: de ? 'Übung suchen' : 'Search exercises',
                        prefixIcon: HealthIcon(LucideIcons.search, color: p.ink2),
                      ),
                    ),
                  ],
                  const SizedBox(height: S.x3),
                  if (matches.isEmpty)
                    Text(de ? 'Keine Übung gefunden' : 'No matching exercise',
                        style: F.body.copyWith(color: p.ink2)),
                  for (final key in matches) ...[
                    Semantics(
                      selected: key == current,
                      child: Pressable(
                        key: ValueKey('history-choose-$key'),
                        onTap: () => Navigator.pop(c, key),
                        child: _ExerciseHeading(
                          exercise: key,
                          name: names[key]!,
                          detail: _visits(data[key]!.length, de),
                          icon: key == current ? LucideIcons.check : null,
                        ),
                      ),
                    ),
                    if (key != matches.last) Divider(color: p.line, height: S.x3),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || choice == null || choice == current) return;
    setState(() {
      _exercise = choice;
      _estimate = false;
      _sideChosen = false;
      _session = null;
    });
  }

  String _visits(int n, bool de) => de
      ? (n == 1 ? '1 Training' : '$n Trainings')
      : (n == 1 ? '1 workout' : '$n workouts');

  String _name(String key, String language) =>
      exerciseByKey(key)?.labelFor(language) ?? key;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final de = language == 'de';
    final title = de ? 'Übungsverlauf' : 'Exercise history';
    Widget section(Widget child) => Section(
      title,
      child,
      action: widget.loadRange == null ? null : _range(_days, de),
      onAction: () => _chooseRange(de),
    );
    final future = _expanded;
    if (future == null) return section(_content(widget.sessions, language));
    return section(
      FutureBuilder<Map<String, List<ExerciseSession>>>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Surface(
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return _content(snap.data, language);
        },
      ),
    );
  }

  Widget _content(Map<String, List<ExerciseSession>>? data, String language) {
    final de = language == 'de';
    final units = unitsOf(context);
    final unit = units?.weightUnit ?? 'kg';
    if (data == null) {
      return StatusCard(
        de ? 'Sätze konnten nicht geladen werden' : 'Could not load sets',
        de
            ? 'Dein Verlauf ist gerade nicht verfügbar.'
            : 'Your history is currently unavailable.',
        icon: LucideIcons.triangleAlert,
        fix: de ? 'Erneut versuchen' : 'Try again',
        onFix: _expanded == null
            ? widget.onRetry
            : () => setState(() {
                _expanded = widget.loadRange!(_days);
              }),
      );
    }
    final keys = data.keys
        .where((k) => k.trim().isNotEmpty && data[k]!.isNotEmpty)
        .toList();
    final p = P.of(context);
    final muted = F.cap.copyWith(color: p.ink2);
    if (keys.isEmpty) {
      return Surface(
        child: Text(
          de
              ? 'Keine Sätze mit Wiederholungen oder Zeitangabe im gewählten Zeitraum. Beende ein Krafttraining mit protokollierten Sätzen. Private Trainings bleiben ausgeblendet.'
              : 'No sets with reps or duration in this period. Finish a strength workout with logged sets. Private workouts stay hidden.',
          style: F.body.copyWith(color: p.ink2),
        ),
      );
    }

    final key = keys.contains(_exercise) ? _exercise! : keys.first;
    final name = _name(key, language);
    final sessions = data[key]!.reversed.toList();
    final n = sessions.length;
    final selected = sessions.indexWhere((s) => s.id == _session);
    final index = selected < 0 ? n - 1 : selected;
    final sides = {for (final session in sessions) for (final set in session.sets) set.side};
    final side = _sideChosen && sides.contains(_side)
        ? _side : sessions.last.sets.lastOrNull?.side;
    final tops = [
      for (final session in sessions)
        ExerciseSession(session.id, session.end,
            session.sets.where((set) => set.side == side).toList()).top,
    ];
    // Never draw seconds on a repetitions or weight axis.
    final timed = tops.whereType<LoggedSet>().lastOrNull?.timed ?? false;
    final weighted = !timed && tops.any((set) => set?.loadKg != null && !set!.timed);
    final estimates = [
      for (final top in tops) weighted ? oneRepMax(top) : null,
    ];
    final hasEstimate = estimates.any((v) => v != null);
    final estimate = _estimate && hasEstimate;
    final values = estimate ? [
      for (final value in estimates)
        value == null ? null : units?.weightValue(value) ?? value,
    ] : [
      for (final set in tops)
        set == null || set.timed != timed ? null
            : timed ? set.holdSec!.toDouble()
            : weighted
            ? (set.loadKg == null
                  ? null
                  : units?.weightValue(set.loadKg!) ?? set.loadKg)
            : set.reps.toDouble(),
    ];
    final axis = AxisSpec.of(
      values.whereType<double>(),
      floor: 0,
      format: weighted ? axisFixedOrInt : axisInt,
    );
    final accent = p.on(C.domMove);
    final gap = estimate
        ? (de ? 'Lücken zeigen Trainings ohne passende Schätzung.'
            : 'Gaps mark workouts with no eligible estimate.')
        : weighted
        ? (de
              ? 'Lücken zeigen Trainings ohne gültige Gewichtsangabe, etwa mit Körpergewicht.'
              : 'Gaps mark workouts with no valid weight entry, including bodyweight workouts.')
        : (de
              ? 'Lücken zeigen Trainings ohne gültigen Satz.'
              : 'Gaps mark workouts without a valid set.');
    final reps = de ? 'Wdh.' : 'reps';
    String reading(LoggedSet? set) {
      if (set == null || !(validRepSet(set) || validTimedSet(set))) {
        return de ? 'Ungültiger Satz' : 'Invalid set';
      }
      return setAmount(set, de, (kg) => '${formatStrengthWeight(kg, units)} $unit');
    }

    String highlight(int i) {
      if (tops[i] == null && sides.length > 1 &&
          !sessions[i].sets.any((set) => set.side == side)) {
        return de ? 'Für diese Auswahl ist kein Satz erfasst.'
            : 'No set logged for this selection.';
      }
      if (estimate) {
        final value = values[i];
        if (value == null) return '—';
        return de ? '1RM geschätzt · ${value.round()} $unit'
            : '1RM estimate · ${value.round()} $unit';
      }
      return reading(tops[i]);
    }

    String date(int i) => displayCompactTimestamp(context, sessions[i].end);
    String position(int i) =>
        de ? 'Training ${i + 1} von $n' : 'Workout ${i + 1} of $n';
    int slot(double x) => (x * n).floor().clamp(0, n - 1);
    void select(int i) => setState(() => _session = sessions[i].id);

    Widget arrow(int delta, IconData icon, String label) {
      final target = index + delta;
      final enabled = target >= 0 && target < n;
      return Pressable(
        semanticLabel: enabled ? label : null,
        onTap: enabled ? () => select(target) : null,
        child: HealthIcon(icon, color: enabled ? accent : p.line),
      );
    }

    final current = sessions[index];
    final open = widget.openSession?.call(current.id);
    final selector = _ExerciseHeading(
      exercise: key,
      name: name,
      detail: primaryLiftLabel(key, AppLocalizations.of(context)),
      icon: keys.length > 1 ? LucideIcons.chevronsUpDown : null,
    );
    final count = workSetCount(current.sets);
    final setCount = de
        ? (count == 1 ? '1 Satz' : '$count Sätze')
        : (count == 1 ? '1 set' : '$count sets');
    final showSets = estimate || current.sets.length > 1 || tops[index] == null;
    final dateLine = Wrap(
      spacing: S.x2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(n == 1 ? setCount : position(index),
            style: F.cap.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
        Text(date(index), style: muted),
      ],
    );
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (keys.length > 1)
            Pressable(
              key: const ValueKey('history-exercise-picker'),
              semanticLabel: de ? 'Übung wählen' : 'Choose exercise',
              onTap: () => _choose(keys, key, language, data),
              child: selector,
            )
          else
            selector,
          const SizedBox(height: S.x2),
          if (sides.length > 1)
            Wrap(spacing: S.x2, runSpacing: S.x1, children: [
              for (final option in [...LiftSide.values, null])
                if (sides.contains(option))
                  HealthChoice(
                    key: ValueKey('history-side-${option?.name}'),
                    label: Text(option == null
                        ? (de ? 'Ohne Seite' : 'Unspecified')
                        : sideLabel(option, de)),
                    selected: side == option,
                    onSelected: (_) => setState(() {
                      _side = option;
                      _sideChosen = true;
                    }),
                  ),
            ]),
          if (hasEstimate)
            StudioTabs(
              de ? ['Gewicht', '1RM geschätzt'] : ['Weight', '1RM estimate'],
              estimate ? 1 : 0,
              (i) => setState(() => _estimate = i == 1),
              accent: C.domMove,
            ),
          Divider(height: S.x3, color: p.line),
          if (n > 1)
            Row(children: [
              Expanded(child: dateLine),
              arrow(-1, LucideIcons.chevronLeft,
                  de ? 'Vorheriges Training' : 'Previous workout'),
              arrow(1, LucideIcons.chevronRight,
                  de ? 'Nächstes Training' : 'Next workout'),
            ])
          else
            dateLine,
          const SizedBox(height: S.x1),
          Text(highlight(index), style: F.n24.copyWith(color: p.ink)),
          if (estimate)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: S.x2),
              child: Text(de
                  ? 'Epley-Schätzung aus dem schwersten Satz bei 2–10 Wiederholungen. Die tatsächliche Maximalkraft kann abweichen.'
                  : 'Epley estimate from the heaviest set with 2–10 reps. Actual maximum strength may differ.',
                  style: muted),
            ),
          if (n > 1 && axis != null) ...[
            const SizedBox(height: S.x3),
            ChartFrame(
              title: estimate ? (de ? 'Geschätzte Maximalkraft' : 'Estimated maximum strength') : timed
                  ? (de ? 'Längster Satz je Training' : 'Longest set per workout')
                  : weighted
                  ? (de
                        ? 'Schwerster Satz je Training'
                        : 'Heaviest set per workout')
                  : (de
                        ? 'Meiste Wiederholungen je Training'
                        : 'Most reps per workout'),
              unit: timed ? 's' : weighted ? unit : reps,
              yAxis: axis,
              height: 108,
              xLabels: [
                for (final s in [sessions.first, sessions.last])
                  MaterialLocalizations.of(context).formatShortMonthDay(s.end),
              ],
              wrapXLabels: true,
              xMarks: [(index + .5) / n],
              footnote: values.contains(null) ? gap : null,
              child: Scrubber(
                label: name,
                step: 1 / n,
                value: (index + .5) / n,
                describe: (x) {
                  final i = slot(x);
                  return '${position(i)}, ${date(i)}, ${highlight(i)}';
                },
                onChanged: (x) => select(slot(x)),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: Bars(values, accent, axis: axis, highlight: index),
                ),
              ),
            ),
          ],
          if (showSets) ...[
            const SizedBox(height: S.x2),
            for (final (i, set) in current.sets.indexed) ...[
              Divider(color: p.line, height: S.x3),
              Text(
                '${de ? 'Satz' : 'Set'} ${setNumberFor(current.sets, i)} · ${reading(set)}',
                style: F.subhead.copyWith(
                  color: identical(set, tops[index]) ? accent : p.ink,
                ),
              ),
            ],
          ],
          if (open != null) ...[
            const SizedBox(height: S.x1),
            Pressable(
              key: const ValueKey('history-open-session'),
              onTap: open,
              child: Row(children: [
                Expanded(child: Text(de ? 'Training ansehen' : 'View workout',
                    style: F.subhead.copyWith(color: p.ink))),
                HealthIcon(LucideIcons.chevronRight, color: p.ink2, size: 18),
              ]),
            ),
          ],
          const SizedBox(height: S.x2),
          Text(de ? 'Ohne private Trainings' : 'Excluding private workouts',
              style: muted),
        ],
      ),
    );
  }
}

class _ExerciseHeading extends StatelessWidget {
  const _ExerciseHeading({
    required this.exercise,
    required this.name,
    this.detail,
    this.icon,
  });

  final String exercise;
  final String name;
  final String? detail;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    return Row(children: [
      ExcludeSemantics(child: liftThumbnail(context, exercise, size: 52)),
      const SizedBox(width: S.x3),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (detail != null) Text(detail!, style: F.cap.copyWith(color: p.ink2)),
            Text(name, style: F.head.copyWith(color: p.ink)),
          ],
        ),
      ),
      if (icon != null) ...[
        const SizedBox(width: S.x2),
        HealthIcon(icon!, color: p.on(C.domMove), size: 18),
      ],
    ]);
  }
}
