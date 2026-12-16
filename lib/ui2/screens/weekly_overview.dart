import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/band_reading.dart';
import '../../data/day_label.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/date_text.dart';
import '../../l10n/decimal_text.dart';
import '../../state/app_state.dart';
import '../../state/prefs.dart';
import '../activity/strength_week_plan.dart';
import '../ui2.dart';
import 'studio_calendar.dart';
import 'home_screen.dart' show thousands, shortDay, weekdayShortName, hm;
import 'journal_compose.dart' show OsTextField;
import 'metric_detail.dart' show MetricDetail;
import 'mobility_routine.dart';
import 'nutrition_screen.dart';
import 'weekly_behaviors.dart';
import 'weekly_data.dart';
import 'weekly_goals.dart';
import 'weekly_planner.dart';
import 'weekly_schedule.dart';
import 'weekly_share.dart';

Future<void> openWeeklyOverview(BuildContext context, {DateTime? initialDay}) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => _WeekPage(initialDay)));

class _WeekPage extends StatefulWidget {
  const _WeekPage(this.initialDay);
  final DateTime? initialDay;
  @override
  State<_WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends State<_WeekPage>
    with RevisionReload, WidgetsBindingObserver {
  WeeklyData? data;
  bool previous = false, failed = false, historyFailed = false;
  DateTime? historyDay;
  late DateTime anchor;
  late int selected;
  Timer? timer;
  bool get de => Localizations.localeOf(context).languageCode == 'de';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resetDay(widget.initialDay);
  }

  void _resetDay([DateTime? initial]) {
    timer?.cancel();
    anchor = DateTime.now();
    timer = Timer(
      DateTime(anchor.year, anchor.month, anchor.day + 1).difference(anchor),
      () => _resetDay(),
    );
    final dates = weekDates(anchor);
    if (initial != null && !initial.isAfter(dates.last)) {
      selected = initial.weekday - 1;
      previous = initial.isBefore(dates.first);
      historyDay = previous ? initial : null;
    } else {
      historyDay = null;
      selected = anchor.weekday - 1;
    }
    data = null;
    reload();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resetDay();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final request = beginRead(#week);
    if (failed || data == null) setState(() => failed = false);
    try {
      final now = DateTime.now();
      final result = await readWeeklyData(
        context.read<AppState>(),
        now,
        previous: previous,
        historyDay: historyDay,
      );
      if (!stillNewest(#week, request)) return;
      if (dayLabelOf(now) != todayLabel() || dayLabelOf(anchor) != dayLabelOf(now)) {
        _resetDay();
        return;
      }
      final current = result.targets?[dayLabelOf(now)];
      final saved = result.targets != null && (previous ||
          current != null && await WeekGoalHistory.observe(now, current));
      if (stillNewest(#week, request)) {
        setState(() {
          data = result;
          historyFailed = !saved;
        });
      }
    } catch (_) {
      if (stillNewest(#week, request)) setState(() => failed = true);
    }
  }

  Future<void> _edit(Widget page) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) reload();
  }

  Future<void> _zone(bool high) async {
    final saved = await showHealthSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      builder: (_) => _ZoneEditor(high),
    );
    if (mounted && saved == true) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final w = data;
    final retry = BigButton(
      de ? 'Erneut versuchen' : 'Try again',
      onTap: reload,
      soft: true,
      color: C.blue,
    );
    return appleSubPage(context, de ? 'Meine Woche' : 'My week', [
      if (w != null && !failed) _dates(w),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppleSegmented(
            items: [
              if (historyDay != null && historyDay!.isBefore(weekDates(anchor, previous: true).first))
                de ? 'Frühere Woche' : 'Earlier week'
              else de ? 'Vorwoche' : 'Last week',
              de ? 'Diese Woche' : 'This week',
            ],
            index: previous ? 0 : 1,
            onTap: (i) {
              if (previous == (i == 0)) return;
              historyDay = null;
              previous = i == 0;
              data = null;
              reload();
            },
          ),
          const SizedBox(height: S.x4),
          if (failed) ...[
            Text(
              de
                  ? 'Woche konnte nicht geladen werden.'
                  : 'Could not load the week.',
              style: F.body.copyWith(color: p.ink),
            ),
            retry,
          ] else if (w == null)
            const Center(child: CircularProgressIndicator())
          else ...[
            _calendar(w),
            if (w.bandFailed) ...[
              Text(
                de
                    ? 'Einige Banddaten konnten nicht geladen werden.'
                    : 'Some wearable data could not be loaded.',
                style: F.cap.copyWith(color: p.ink2),
              ),
              retry,
            ],
            if (historyFailed) ...[
              Text(
                de ? 'Zielverlauf nicht verfügbar. Prüfe den Speicher.'
                   : 'Goal history unavailable. Check storage.',
                style: F.cap.copyWith(color: p.on(C.red)),
              ),
              retry,
            ],
            _day(w.days[selected], w.targets?[dayLabelOf(w.days[selected].date)]),
            WeeklyBehaviors(
              key: ValueKey(dayLabelOf(w.days.first.date)),
              week: w,
              date: w.days[selected].date,
              today: anchor,
              previous: previous,
              reload: reload,
            ),
            _progress(w),
            if (w.days.any((d) => d.steps != null)) ...[
              const SizedBox(height: S.x4),
              BigButton(de ? 'Schrittkarte ansehen' : 'Preview step card',
                soft: true, icon: LucideIcons.share2,
                onTap: () => previewStepCard(context, w.days)),
            ],
          ],
        ],
      ),
    ], allowTitleWrap: true);
  }

  Future<void> _plan(
    WeeklySchedule schedule,
    DateTime date, {
    WeekSession? before,
    bool strength = false,
  }) async {
    final day = await editWeekSession(
      context, schedule, date,
      before: before,
      strength: strength,
    );
    if (mounted && day != null) setState(() => selected = day - 1);
  }

  Widget _dates(WeeklyData w) {
    final current = weekDates(anchor);
    final fixed = StrengthWeekPlan(StrengthWeekPlan.frequency).weekdays;
    final schedule = WeeklySchedule.load();
    return calendarHeader(studioCalendar(
          selected: w.days[selected].date, last: current.last,
          dayKey: (d) => ValueKey('week-day-${calendarDaysBetween(w.days.first.date, d)}'),
          marks: (d) => !d.isBefore(current.first) && !d.isAfter(current.last)
              ? plannedMarks(context, d, fixed, schedule) : const [],
          onDay: (d) {
            setState(() => selected = d.weekday - 1);
            if (DateUtils.isSameDay(d, w.days[selected].date)) return;
            previous = d.isBefore(current.first);
            historyDay = previous ? d : null;
            data = null;
            reload();
          },
        ));
  }

  Widget _calendar(WeeklyData w) {
    final l = AppLocalizations.of(context);
    final plan = StrengthWeekPlan(StrengthWeekPlan.frequency);
    final fixed = previous ? <int>{} : plan.weekdays;
    final schedule = previous ? null : WeeklySchedule.load();
    final n = w.days.where((d) => d.strength).length;
    final last = w.targets?.entries.lastOrNull;
    final strength = previous ? last?.value.strength : plan.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: S.x3),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _line(
                de ? 'Krafttage' : 'Strength days',
                strength == null ? '$n' : '$n / $strength',
                C.domMove,
                note: previous
                    ? last == null
                        ? (de ? 'Keine Wochenziele gespeichert.' : 'No weekly goals recorded.')
                        : '${de ? "Wochenziele vom" : "Weekly goals as of"} ${shortDay(last.key, l)}'
                    : null,
              ),
              if (!previous)
                strengthWeekButton(
                  context,
                  days: plan.days,
                  onSaved: () => setState(() {}),
                ),
              if (schedule != null && (fixed.isNotEmpty || schedule.entries.any((e) => e.weekday != null)))
                _line(
                  de ? 'Einheiten verschieben' : 'Move sessions',
                  '', C.domMove,
                  edit: () async {
                    final target = await moveWeekSession(context, schedule, plan);
                    if (mounted && target != null) setState(() => selected = target - 1);
                  },
                ),
              if (schedule != null)
                _line(
                  de ? 'Alle Krafttage' : 'All strength days',
                  schedule.strength == null
                      ? (de ? 'Dauer und Ort' : 'Duration and location')
                      : sessionDetails(schedule.strength!, de),
                  C.domMove,
                  edit: () => _plan(
                    schedule, w.days[selected].date,
                    before: schedule.strength, strength: true,
                  ),
                ),
            ],
          ),
        ),
        if (!previous) _appointments(w.days[selected].date, schedule, fixed),
      ],
    );
  }

  Widget _appointments(DateTime date, WeeklySchedule? schedule, Set<int> fixed) {
    final p = P.of(context);
    final day = localizedDate(
      date,
      Localizations.localeOf(context).languageCode,
      pattern: 'EEEE',
    );
    final entries = schedule?.onDay(date.weekday) ?? const <WeekSession>[];
    final mobility = entries.where((s) => s.activity == WeekActivity.mobility).firstOrNull;
    final overlaps = schedule?.entries
        .where((s) => s.activity == WeekActivity.rest && fixed.contains(s.weekday))
        .map((s) => weekdayShortName(s.weekday!, AppLocalizations.of(context)))
        .join(', ');
    return Section(
      de ? 'Jeden $day' : 'Every $day',
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (schedule == null)
              Text(
                de ? 'Wochenplan konnte nicht gelesen werden.' : 'Could not read the schedule.',
                style: F.body.copyWith(color: p.on(C.red)),
              )
            else ...[
              if (overlaps != null && overlaps.isNotEmpty)
                Text(
                  de
                      ? '$overlaps · Krafttraining und Ruhetag überschneiden sich. Verschiebe einen der Termine.'
                      : '$overlaps · Strength and rest overlap. Move one of these sessions.',
                  style: F.body.copyWith(color: p.on(C.red)),
                ),
              for (final session in entries)
                _line(
                  session.activity.label(de),
                  sessionDetails(session, de),
                  C.domMove,
                  edit: () => _plan(schedule, date, before: session),
                ),
              Pressable(
                key: const ValueKey('week-session-add'),
                onTap: () => _plan(schedule, date),
                child: Row(
                  children: [
                    HealthIcon(LucideIcons.plus, size: 18, color: p.on(C.domMove)),
                    const SizedBox(width: S.x2),
                    Expanded(
                      child: Text(
                        de ? 'Einheit oder Ruhetag planen' : 'Plan a session or rest day',
                        style: F.body.copyWith(color: p.on(C.domMove)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(),
            BigButton(
              de ? 'Mobility-Routine öffnen' : 'Open mobility routine',
              key: const ValueKey('week-mobility'),
              icon: LucideIcons.personStanding,
              color: C.domMove,
              soft: true,
              onTap: () => _edit(MobilityRoutine(minutes: mobility?.minutes ?? 5)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(
    String name,
    String value,
    Color color, {
    String? note,
    VoidCallback? edit,
  }) {
    final p = P.of(context);
    final line = Padding(
      padding: const EdgeInsets.symmetric(vertical: S.x1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: S.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(name, style: F.body.copyWith(color: p.ink)),
              Text(value, style: F.n17.copyWith(color: color == C.red ? p.on(C.red) : p.ink)),
            ],
          ),
          if (note != null) Text(note, style: F.cap.copyWith(color: p.ink2)),
        ],
      ),
    );
    return edit == null
        ? line
        : Pressable(
            onTap: edit,
            child: Row(
              children: [
                Expanded(child: line),
                const SizedBox(width: S.x2),
                HealthIcon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: p.chevron,
                ),
              ],
            ),
          );
  }

  Widget _day(WeekDayLog d, WeekTargets? targets) {
    final l = AppLocalizations.of(context);
    final label = dayLabelOf(d.date);
    final future = label.compareTo(dayLabelOf(anchor)) > 0;
    final title = label == dayLabelOf(anchor)
        ? (de ? 'Heute' : 'Today')
        : MaterialLocalizations.of(context).formatFullDate(d.date);
    final fixed =
        !previous &&
        StrengthWeekPlan(
          StrengthWeekPlan.frequency,
        ).weekdays.contains(d.date.weekday);
    String reading(BandReading? b, String Function(double) format) =>
        b == null ? '—' : '${format(b.value)}${b.whoop ? ' · WHOOP' : ''}';
    final protein = d.protein;
    String? target(num? value, String unit) => value == null
        ? null
        : '${de ? "Tagesziel" : "Daily goal"} · ${thousands(value)} $unit'.trim();
    return Section(
      title,
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (d.strength || fixed || future)
              _line(
                de ? 'Krafttraining' : 'Strength',
                d.strength
                    ? (de ? 'Abgeschlossen' : 'Completed')
                    : fixed
                    ? (de ? 'Geplant' : 'Planned')
                    : (de ? 'Kein fester Termin' : 'No scheduled session'),
                C.domMove,
              ),
            if (!future) ...[
              _line(
                de ? 'Erholung' : 'Recovery',
                reading(d.recovery, (v) => '${v.round()} / 100'),
                C.green,
              ),
              _line(
                de ? 'Schlaf' : 'Sleep',
                reading(d.sleep, (v) => hm(v, l)),
                C.domSleep,
              ),
              _line(
                de ? 'Belastung' : 'Strain',
                reading(d.strain, (v) => '${displayFixed(v, 1)} / 21'),
                C.blue,
              ),
              _line(
                de ? 'Schritte' : 'Steps',
                d.steps == null ? '—' : '≈ ${thousands(d.steps)}',
                C.green,
                note: target(targets?.steps, ''),
              ),
              _line(
                'Protein',
                protein?.value == null
                    ? '—'
                    : '${protein!.isFloor ? "≥ " : ""}${protein.isFloor ? protein.value!.floor() : protein.value!.round()} g',
                C.domFood,
                note: target(targets?.protein, 'g'),
              ),
              _line(
                de ? 'Wasser' : 'Water',
                d.water == null ? '—' : '${d.water!.round()} ml',
                C.blue,
                note: target(targets?.water, 'ml'),
              ),
              _line(
                de ? 'HF-Zonen 1–3 / 4–5' : 'HR zones 1–3 / 4–5',
                d.low == null ? '—' : '${d.low} / ${d.high} min',
                C.domMove,
                note: d.estimatedZones
                    ? (de
                          ? 'Zonengrenzen geschätzt'
                          : 'Estimated zone boundaries')
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _progress(WeeklyData w) {
    final p = P.of(context);
    final last = w.targets?.entries.lastOrNull;
    final asOf = last == null ? null : shortDay(last.key, AppLocalizations.of(context));
    String coverage(int n) => n == 1
        ? (de ? '1 Tag mit Daten' : '1 day with data')
        : (de ? '$n Tage mit Daten' : '$n days with data');
    Widget goal(
      String name,
      num? Function(WeekDayLog) value,
      num? Function(WeekTargets) recorded,
      num? target,
      String unit,
      Color color,
      VoidCallback edit, {
      bool protein = false,
    }) {
      final comparison = dailyGoalProgress(w.days, w.targets, value, recorded, protein: protein);
      final s = weekProgress(w.days.map(
        (d) => previous && protein && d.protein?.complete != true ? null : value(d),
      ), null);
      final avg = s.logged == 0
          ? '—'
          : 'Ø ${thousands(s.total! / s.logged)} $unit'.trim();
      final limit = target == null
          ? (de ? 'Ziel festlegen' : 'Set goal')
          : '${thousands(target)} $unit'.trim();
      return _line(
        name,
        previous ? avg : limit,
        color,
        note: [
          if (previous && target != null && asOf != null)
            '${de ? "Ziel vom" : "Goal as of"} $asOf · $limit',
          if (comparison.compared > 0)
            de ? '${comparison.hits} / ${comparison.compared}× erreicht'
               : '${comparison.hits} / ${comparison.compared} hits',
          if (previous && protein)
            de ? 'Vollständige Tage · ${s.logged}' : 'Complete days · ${s.logged}'
          else coverage(s.logged),
        ].join(' · '),
        edit: previous ? null : edit,
      );
    }

    Widget zone(bool high) {
      final goal = previous
          ? (high ? last?.value.high : last?.value.low)
          : zoneGoal(high);
      final s = weekProgress(w.days.map((d) => high ? d.high : d.low), null);
      final total = s.total;
      final left = goal == null || total == null ? null : goal - total;
      final value = '${total ?? "—"}${goal == null ? "" : " / $goal"} min';
      return _line(
        '${de ? "Zonen" : "Zones"} ${high ? "4–5" : "1–3"}',
        value,
        high ? C.red : C.domMove,
        note: [
          if (!previous && goal == null) de ? 'Ziel festlegen' : 'Set goal',
          if (previous && goal != null && asOf != null)
            '${de ? "Ziel vom" : "Goal as of"} $asOf',
          if (left != null && (!previous || left <= 0))
            left > 0
                ? (de ? 'Noch $left min' : '$left min left')
                : (de ? 'Ziel erreicht' : 'Goal met'),
          coverage(s.logged),
        ].join(' · '),
        edit: previous ? null : () => _zone(high),
      );
    }

    void food() => _edit(const NutritionScreen(page: true, openGoals: true));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          de ? 'Herzfrequenz' : 'Heart rate',
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                zone(false),
                const Divider(),
                zone(true),
                if (w.days.any((d) => d.estimatedZones))
                  Text(
                    de
                        ? 'Enthält geschätzte Zonengrenzen.'
                        : 'Includes estimated zone boundaries.',
                    style: F.cap.copyWith(color: p.ink2),
                  ),
              ],
            ),
          ),
        ),
        Section(
          previous
              ? (de ? 'Tagesmittel' : 'Daily averages')
              : (de ? 'Aktuelle Tagesziele' : 'Current daily goals'),
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                goal(
                  de ? 'Schritte' : 'Steps',
                  (d) => d.steps,
                  (g) => g.steps,
                  w.stepGoal,
                  '',
                  C.green,
                  () => _edit(const MetricDetail('steps')),
                ),
                const Divider(),
                goal(
                  w.automatic && !previous ? 'Protein · Auto' : 'Protein',
                  (d) => d.protein?.value,
                  (g) => g.protein,
                  w.proteinGoal,
                  'g',
                  C.domFood,
                  food,
                  protein: true,
                ),
                const Divider(),
                goal(
                  de ? 'Wasser' : 'Water',
                  (d) => d.water,
                  (g) => g.water,
                  w.waterGoal,
                  'ml',
                  C.blue,
                  food,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: S.x2),
        Text(
          previous
              ? (de
                    ? 'Vergleiche nutzen nur das am jeweiligen Tag gespeicherte Ziel. Mittelwerte enthalten nur protokollierte Werte und vollständige Proteinangaben.'
                    : 'Comparisons use only goals recorded on the same day. Averages use logged values and complete protein totals only.')
              : (de
                    ? 'Beim Öffnen dieser Woche wird der heutige Zielstand gespeichert. Nur Tage mit eigenem Zielstand und eindeutigem Ergebnis zählen im Vergleich.'
                    : 'Opening this week records today’s goals. Only days with their own saved goals and a clear result count in comparisons.'),
          style: F.cap.copyWith(color: p.ink2),
        ),
      ],
    );
  }
}

class _ZoneEditor extends StatefulWidget {
  final bool high;
  const _ZoneEditor(this.high);
  @override
  State<_ZoneEditor> createState() => _ZoneEditorState();
}

class _ZoneEditorState extends State<_ZoneEditor> {
  late final old = zoneGoal(widget.high);
  late final input = TextEditingController(text: old?.toString() ?? '');
  bool saving = false, failed = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save(int minutes) async {
    if (saving) return;
    setState(() => saving = true);
    final key = zoneGoalKey(widget.high);
    if (await Prefs.setIntAcked(key, minutes)) {
      if (mounted) Navigator.pop(context, true);
    } else {
      await Prefs.setIntAcked(key, old ?? 0);
      if (mounted) {
        setState(() {
          saving = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    return PopScope(
      canPop: !saving,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            S.x4,
            S.x4,
            S.x4,
            S.x4 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${de ? "Zonen" : "Zones"} ${widget.high ? "4–5" : "1–3"}',
                style: F.t2.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x3),
              AbsorbPointer(
                absorbing: saving,
                child: OsTextField(
                  controller: input,
                  label: de ? 'Minuten pro Woche' : 'Minutes per week',
                  keyboard: TextInputType.number,
                ),
              ),
              const SizedBox(height: S.x3),
              ValueListenableBuilder(
                valueListenable: input,
                builder: (c, v, _) {
                  final raw = v.text.trim();
                  final n = raw.isEmpty ? 0 : int.tryParse(raw);
                  final valid =
                      n != null &&
                      (raw.isEmpty ||
                          RegExp(r'^[0-9]+$').hasMatch(raw) &&
                              n > 0 &&
                              n <= 10080);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        !valid
                            ? (de
                                  ? '1 bis 10.080 Minuten oder leer lassen.'
                                  : 'Enter 1 to 10,080 minutes or leave blank.')
                            : '${old ?? "—"} → ${n == 0 ? "—" : n} min',
                        style: F.body.copyWith(
                          color: valid ? p.ink : p.on(C.red),
                        ),
                      ),
                      if (failed)
                        Text(
                          de ? 'Speichern fehlgeschlagen.' : 'Could not save.',
                          style: F.body.copyWith(color: p.on(C.red)),
                        ),
                      const SizedBox(height: S.x3),
                      BigButton(
                        raw.isEmpty
                            ? (de ? 'Ziel entfernen' : 'Remove goal')
                            : (de ? 'Übernehmen' : 'Apply'),
                        busy: saving,
                        color: C.blue,
                        onTap: !valid || saving || n == (old ?? 0)
                            ? null
                            : () => save(n),
                      ),
                    ],
                  );
                },
              ),
              Pressable(
                onTap: saving ? null : () => Navigator.pop(context),
                child: Center(
                  child: Text(
                    de ? 'Abbrechen' : 'Cancel',
                    style: F.body.copyWith(color: p.on(C.blue)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
