// Today's strength session as a hero card (MCI layout, Apple styling): the
// planned lifts with their sets, the week's progress and a preview.
// Only the reviewed setup starts recording. The plan is the SAME computation the Today
// dashboard's plan card runs (nextGymPlan → prescribe → activeGymLifts), so
// the two never name different lifts.
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../l10n/app_localizations.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../revision.dart';
import '../screens/workout_screen.dart' show loadSetHistory, openGrowthPlan;
import '../theme.dart';
import '../studio.dart';
import '../screens/weekly_schedule.dart';
import 'catalogue.dart' show exerciseByKey;
import 'growth_plan.dart';
import 'growth_cycle_page.dart';
import 'lift_guide.dart';
import 'summary.dart' show LoggedSet;
import 'growth_cycle.dart';
import 'growth_week.dart';
import 'muscle_soreness.dart';
import 'strength_week_plan.dart';

Widget trainingStatusButton(BuildContext c) => ListenableBuilder(
  listenable: StrengthWeekPlan.changes,
  builder: (context, _) {
    final p = P.of(c);
    final de = Localizations.localeOf(c).languageCode == 'de';
    final status = StrengthWeekPlan.status;
    final paused = status != TrainingStatus.active;
    return Pressable(
      key: const ValueKey('training-status'),
      semanticLabel:
          '${de ? "Trainingsstatus" : "Training status"}, ${status.label(de)}',
      onTap: () => editTrainingStatus(c),
      child: Container(
        decoration: BoxDecoration(
          color: p.inset,
          borderRadius: R.rPill,
          border: Border.all(color: p.cardEdge),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HealthIcon(
              LucideIcons.activity,
              size: 15,
              color: p.on(paused ? C.domMove : C.domFood),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                status.label(de),
                style: F.subhead.copyWith(color: p.ink2),
              ),
            ),
            const SizedBox(width: 4),
            HealthIcon(LucideIcons.chevronDown, size: 15, color: p.chevron),
          ],
        ),
      ),
    );
  },
);

class TodaySessionCard extends StatefulWidget {
  const TodaySessionCard({
    super.key,
    this.weightKg,
    this.onOverview,
    this.refresh = 0,
    this.statusInHeader = false,
  });
  final VoidCallback? onOverview;
  final int refresh;
  final bool statusInHeader;
  final double? weightKg;

  @override
  State<TodaySessionCard> createState() => _TodaySessionCardState();
}

class _TodaySessionCardState extends State<TodaySessionCard>
    with RevisionReload {
  // Last loaded plan, process-wide: a re-mounted card (tab switch, guide
  // restart) renders at its full height at once instead of a spinner that
  // then grows, which shifted everything below it.
  static List<(String, int)>? _lastLifts;
  List<(String, int)>? _lifts = _lastLifts;
  Map<String, List<LoggedSet>>? _history;
  GrowthWeek? _week;
  MuscleSoreness _soreness = const MuscleSoreness();
  int? _logged;
  int _soreRegions = 0;

  // The dashboard forwards revisions together with pull-to-refresh.
  @override
  bool get revisionReloads => widget.onOverview == null;

  @override
  void didUpdateWidget(TodaySessionCard old) {
    super.didUpdateWidget(old);
    if (widget.refresh != old.refresh) reload();
  }

  int? _prescribedDays;
  int get _days => StrengthWeekPlan.frequency;
  bool _failed = false, _opening = false;

  @override
  void initState() {
    super.initState();
    StrengthWeekPlan.changes.addListener(_weekChanged);
    GymProgramStore.changes.addListener(reload);
    _load();
  }

  @override
  void dispose() {
    StrengthWeekPlan.changes.removeListener(_weekChanged);
    GymProgramStore.changes.removeListener(reload);
    super.dispose();
  }

  void _weekChanged() {
    setState(() {});
    if (_prescribedDays != _days) reload();
  }

  @override
  void reload() {
    if (!_opening) _load();
  }

  Future<void> _load() async {
    final read = beginRead(#strengthWeek);
    try {
      final now = DateTime.now();
      final date = todayLabel();
      final history = await loadSetHistory();
      final journal = await LocalDb.journalMetricsByDay(
        sinceDaysEpoch: dayLabelBefore(date, 14)!,
      );
      final sore = MuscleSoreness.fromJournal(date, journal);
      final week = await GrowthWeek.load(now);
      final completed = {
        for (final e in history.entries) e.key: e.value.completed,
      };
      final program = GymProgramStore.read().current;
      final template = nextGymPlan(completed, program: program);
      if (!mounted || !stillNewest(#strengthWeek, read)) return;
      final focus = GymFocus.fromStored(
        Prefs.getString('gym.focus', 'balanced'),
      );
      final days = _days;
      final session = GymSession(program, focus, days, template,
          week: week, soreness: sore);
      final lifts = <(String, int)>[
        for (final entry in session.targets.entries)
          if (entry.value > 0 && exerciseByKey(entry.key) != null)
            (entry.key, entry.value),
      ];
      _lastLifts = lifts;
      setState(() {
        _history = completed;
        _week = week;
        _soreness = sore;
        _prescribedDays = days;
        _lifts = lifts;
        _logged = week.loggedDays;
        _soreRegions = sore.scores.length;
        _failed = false;
      });
    } catch (_) {
      if (mounted && stillNewest(#strengthWeek, read)) {
        setState(() {
          _failed = true;
          _history = null;
        });
      }
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await openGrowthPlan(context);
    } finally {
      if (mounted) {
        setState(() => _opening = false);
        _load();
      }
    }
  }

  Future<void> _optimize() async {
    final history = _history;
    if (_opening || history == null) return;
    setState(() => _opening = true);
    try {
      final days = _days;
      final focus = GymFocus.fromStored(Prefs.getString('gym.focus', 'balanced'));
      final week = _week;
      final sore = _soreness;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => GrowthCyclePage(
            days: days,
            focus: focus,
            session: (program) => GymSession(
              program, focus, days, nextGymPlan(history, program: program),
              week: week, soreness: sore,
            ),
            weightKg: widget.weightKg,
            history: history,
          ),
        ),
      );
      if (mounted && saved == true) {
        final de = Localizations.localeOf(context).languageCode == 'de';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(de ? 'Trainingsplan gespeichert' : 'Training plan saved'),
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _opening = false);
        _load();
      }
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final lang = Localizations.localeOf(c).languageCode;
    final de = lang == 'de';
    final large = bigText(c);
    final lifts = _lifts;
    final status = StrengthWeekPlan.status;
    final paused = status != TrainingStatus.active;
    final statusButton = trainingStatusButton(c);
    final week = widget.onOverview == null
        ? strengthWeekButton(c, days: _days)
        : Pressable(
            onTap: widget.onOverview,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HealthIcon(LucideIcons.calendarDays, size: 18, color: p.ink2),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    de ? 'Meine Woche' : 'My week',
                    style: F.subhead.copyWith(color: p.ink2),
                  ),
                ),
              ],
            ),
          );
    final optimize = StudioLink(
      de ? 'Plan optimieren' : 'Optimize plan',
      LucideIcons.chevronRight,
      _opening || _history == null ? null : _optimize,
      key: const ValueKey('training-optimize'),
    );

    final full = widget.onOverview == null;
    final ribbon = full && !large;
    Widget preview(String key, int sets) {
      final guide = hasLiftGuide(key);
      final name = exerciseByKey(key)?.labelFor(lang) ?? key;
      final title = Text(
        name,
        textAlign: ribbon ? TextAlign.center : TextAlign.start,
        style: (ribbon ? F.cap : F.body).copyWith(
          color: p.ink,
          fontWeight: ribbon ? FontWeight.w600 : FontWeight.w400,
        ),
      );
      final setsUnit = sets == 1 && (de || lang == 'en')
          ? (de ? 'Satz' : 'set')
          : l?.activityLiveSetsUnit ?? 'sets';
      final count = Text(
        '$sets $setsUnit',
        style: (ribbon ? F.cap : F.subhead).copyWith(
          fontWeight: FontWeight.w400,
          color: p.ink2,
        ),
      );
      return Pressable(
        key: ValueKey('training-preview-$key'),
        semanticLabel: guide
            ? '${de ? "Anleitung" : "Technique"} · $name, $sets $setsUnit'
            : null,
        onTap: guide ? () => showLiftGuide(c, key) : null,
        child: ExcludeSemantics(
          excluding: guide,
          child: ribbon
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (guide)
                      liftThumbnail(c, key, size: 60)
                    else
                      SizedBox.square(
                        dimension: 60,
                        child: HealthIcon(LucideIcons.dumbbell, color: p.ink2),
                      ),
                    const SizedBox(height: S.x1),
                    // Allow a slight reduction for long compounds. Longer
                    // names still wrap, and large type uses the full rows.
                    LayoutBuilder(builder: (_, bounds) => FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: bounds.maxWidth * 1.12),
                        child: title,
                      ),
                    )),
                    count,
                  ],
                )
              : Row(
                  children: [
                    if (guide) ...[
                      liftThumbnail(c, key),
                      const SizedBox(width: S.x2),
                    ],
                    if (large)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [title, count],
                        ),
                      )
                    else ...[
                      Expanded(child: title),
                      const SizedBox(width: S.x2),
                      count,
                    ],
                    const SizedBox(width: S.x2),
                    SizedBox(
                      width: 18,
                      child: guide
                          ? Icon(
                              CupertinoIcons.chevron_forward,
                              color: p.ink2,
                              size: 14,
                            )
                          : null,
                    ),
                  ],
                ),
        ),
      );
    }

    final today = DateTime.now().weekday;
    final rest =
        WeeklySchedule.load()
                ?.onDay(today)
                .any((s) => s.activity == WeekActivity.rest) ==
            true &&
        !StrengthWeekPlan(_days).weekdays.contains(today);
    final current = GymProgramStore.read().current;
    final planCard = Surface(
      elevation: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      de ? 'Trainingszyklus' : 'Training cycle',
                      style: F.head.copyWith(color: p.ink),
                    ),
                    const SizedBox(height: S.x1),
                    Text(
                      [
                        '${goalLabel(current.goal, de)} · ${splitLabel(current.split, de)}',
                        if (current.cycleWeek() case final number?)
                          phaseLabel(number, de),
                      ].join('\n'),
                      style: F.cap.copyWith(color: p.ink2),
                    ),
                  ],
                ),
              ),
              if (!large) ...[
                const SizedBox(width: 8),
                const StudioIllustration(StudioArt.calendar, size: 84),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [week, optimize],
          ),
        ],
      ),
    );
    // Today is a launch point. The workout tab owns the full exercise strip.
    if (!full &&
        !paused &&
        !rest &&
        !_failed &&
        lifts != null &&
        lifts.isNotEmpty) {
      final action = l?.dashViewPlan ?? 'Open session plan';
      final title = l?.growthPlan ?? 'Muscle growth plan';
      return Surface(
        pad: const EdgeInsets.fromLTRB(S.x3, S.x2, S.x3, S.x1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pressable(
              key: const ValueKey('training-session'),
              onTap: _opening ? null : _open,
              child: Row(
                children: [
                  RowGlyph(
                    HealthIcon(
                      LucideIcons.dumbbell,
                      color: p.on(C.domMove),
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: S.x2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: F.head.copyWith(
                            color: p.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Wrap(
                          spacing: S.x1,
                          children: [
                            Text(
                              de
                                  ? '${lifts.length} Übungen ·'
                                  : '${lifts.length} exercises ·',
                              style: F.cap.copyWith(color: p.ink2),
                            ),
                            Text(action, style: F.cap.copyWith(color: p.ink2)),
                          ],
                        ),
                        if (_soreRegions > 0)
                          Text(
                            '${l?.soreTitle ?? 'Soreness today'} · $_soreRegions',
                            style: F.cap.copyWith(color: p.ink2),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: S.x2),
                  if (_opening)
                    const CircularProgressIndicator.adaptive()
                  else
                    RowGlyph(
                      HealthIcon(
                        LucideIcons.arrowRight,
                        color: p.ink,
                        size: 18,
                      ),
                    ),
                ],
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [week, optimize],
            ),
          ],
        ),
      );
    }
    final session = Surface(
      elevation: 0,
      pad: const EdgeInsets.fromLTRB(S.x4, S.x4, S.x4, S.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (paused) ...[
            if (!widget.statusInHeader)
              Align(alignment: Alignment.centerLeft, child: statusButton),
            Text(
              de ? 'Kraftplan pausiert' : 'Strength plan paused',
              style: F.t2.copyWith(color: p.ink),
            ),
            const SizedBox(height: S.x2),
            Text(
              de
                  ? 'Deine Übungen und Vorlagen bleiben erhalten.'
                  : 'Your exercises and templates are saved.',
              style: F.body.copyWith(color: p.ink2),
            ),
            const SizedBox(height: S.x3),
            BigButton(
              de ? 'Status ändern' : 'Change status',
              monochrome: true,
              onTap: () => editTrainingStatus(c),
            ),
            week,
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Pressable(
                    key: const ValueKey('training-session'),
                    onTap: _opening ? null : _open,
                    child: summaryHeading(
                      c,
                      SystemSymbol(
                        'figure.strengthtraining.traditional',
                        LucideIcons.dumbbell,
                        size: 27,
                        color: p.on(C.domMove),
                      ),
                      l?.growthPlan ?? 'Muscle growth plan',
                      sub: _logged == null || _failed
                          ? null
                          : Wrap(
                              spacing: S.x2,
                              children: [
                                Text(
                                  de
                                      ? '$_logged / $_days erfasst'
                                      : '$_logged / $_days logged',
                                  semanticsLabel: de
                                      ? 'Diese Woche $_logged von $_days Krafttrainingstagen erfasst'
                                      : '$_logged of $_days strength training days logged this week',
                                  style: F.cap.copyWith(color: p.ink3),
                                ),
                                if (lifts != null && lifts.isNotEmpty)
                                  Text(
                                    de
                                        ? '· ${lifts.length} Übungen'
                                        : '· ${lifts.length} exercises',
                                    style: F.cap.copyWith(color: p.ink3),
                                  ),
                                if (_soreRegions > 0)
                                  Text(
                                    '${l?.soreTitle ?? 'Soreness today'} · $_soreRegions',
                                    style: F.cap.copyWith(color: p.ink2),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
            if (!widget.statusInHeader && full)
              Align(alignment: Alignment.centerLeft, child: statusButton),
            const SizedBox(height: S.x2),
            if (_failed)
              TextButton(
                onPressed: reload,
                child: Text(
                  '${l?.homeLoadFailedTitle ?? "Could not load today"} · ${l?.homeTryAgain ?? "Try again"}',
                ),
              )
            else if (lifts == null)
              const Center(child: CircularProgressIndicator.adaptive())
            else if (lifts.isEmpty)
              Text(
                l?.weekEmpty ?? 'No working sets scheduled today.',
                style: F.body.copyWith(color: p.ink2),
              )
            else if (ribbon)
              LayoutBuilder(
                builder: (_, bounds) {
                  final width = (bounds.maxWidth / 3).clamp(104.0, 144.0);
                  return SingleChildScrollView(
                    key: const ValueKey('training-lift-preview'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (key, sets) in lifts)
                          SizedBox(
                            width: width.toDouble(),
                            child: preview(key, sets),
                          ),
                      ],
                    ),
                  );
                },
              )
            else
              for (final (i, (key, sets))
                  in lifts.take(full ? lifts.length : 3).indexed) ...[
                if (i > 0) Divider(color: p.line, height: 1, thickness: .5),
                preview(key, sets),
              ],
            const SizedBox(height: S.x2),
            BigButton(
              l?.dashViewPlan ?? 'Open session plan',
              icon: LucideIcons.arrowRight,
              monochrome: true,
              busy: _opening,
              onTap: _opening ? null : _open,
            ),
            if (!full)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [week, optimize],
              ),
          ],
        ],
      ),
    );

    if (paused) return session;
    if (rest && !_failed) {
      final card = Container(
        padding: const EdgeInsets.all(S.x4),
        decoration: BoxDecoration(
          borderRadius: R.rLg,
          border: Border.all(color: p.cardEdge),
          gradient: RadialGradient(
            center: Alignment.topRight,
            radius: 1,
            colors: [p.dark ? C.nightSky : p.wash(C.blue), p.card],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: p.inset,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.cardEdge),
                  ),
                  child: HealthIcon(
                    LucideIcons.moon,
                    size: 20,
                    color: p.on(C.blueSoft),
                  ),
                ),
                const SizedBox(width: S.x2),
                Expanded(
                  child: Text(
                    de ? 'Ruhetag' : 'Rest day',
                    style: F.head.copyWith(color: p.ink),
                  ),
                ),
              ],
            ),
            if (full && !widget.statusInHeader)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: statusButton,
              ),
            if (full) ...[
              const Center(
                child: StudioIllustration(StudioArt.rest, size: 155),
              ),
              Text(
                de
                    ? 'Heute ist eine Pause geplant.'
                    : 'A break is planned for today.',
                style: F.body.copyWith(color: p.ink2),
              ),
            ],
            const SizedBox(height: S.x3),
            Pressable(
              onTap: _opening ? null : _open,
              child: Container(
                constraints: const BoxConstraints(minHeight: S.tap),
                padding: const EdgeInsets.symmetric(
                  horizontal: S.x4,
                  vertical: S.x2,
                ),
                decoration: BoxDecoration(
                  color: p.inset,
                  borderRadius: R.rPill,
                  border: Border.all(color: p.cardEdge),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        de ? 'Zum nächsten Training' : 'Next session',
                        textAlign: TextAlign.center,
                        style: F.subhead.copyWith(color: p.ink),
                      ),
                    ),
                    const SizedBox(width: S.x2),
                    HealthIcon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: p.ink2,
                    ),
                  ],
                ),
              ),
            ),
            if (!full) week,
          ],
        ),
      );
      if (!full) return card;
      return Column(
        children: [
          planCard,
          const SizedBox(height: S.x4),
          card,
        ],
      );
    }
    return full
        ? Column(
            children: [
              planCard,
              const SizedBox(height: S.x4),
              session,
            ],
          )
        : session;
  }
}
