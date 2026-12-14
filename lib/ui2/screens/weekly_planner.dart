import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/date_text.dart';
import '../activity/strength_week_plan.dart';
import '../ui2.dart';
import 'home_screen.dart' show weekdayShortName;
import 'journal_compose.dart' show OsTextField;
import 'weekly_schedule.dart';

extension WeekActivityLabel on WeekActivity {
  String label(bool de) => switch (this) {
    WeekActivity.strength => de ? 'Krafttraining' : 'Strength',
    WeekActivity.cardio => de ? 'Ausdauer' : 'Cardio',
    WeekActivity.mobility => 'Mobility',
    WeekActivity.rest => de ? 'Ruhetag' : 'Rest day',
  };

  IconData get icon => switch (this) {
    WeekActivity.strength => LucideIcons.dumbbell,
    WeekActivity.cardio => LucideIcons.heartPulse,
    WeekActivity.mobility => LucideIcons.personStanding,
    WeekActivity.rest => LucideIcons.moon,
  };
}

String _place(WeekPlace place, bool de) => switch (place) {
  WeekPlace.gym => de ? 'Studio' : 'Gym',
  WeekPlace.home => de ? 'Zu Hause' : 'Home',
  WeekPlace.outdoors => de ? 'Draußen' : 'Outdoors',
};

String sessionDetails(WeekSession session, bool de) => [
  if (session.minutes case final minutes?) '$minutes min',
  if (session.place case final place?) _place(place, de),
].join(' · ');

/// Returns the weekday to select after a successful change.
Future<int?> editWeekSession(
  BuildContext context,
  WeeklySchedule schedule,
  DateTime date, {
  WeekSession? before,
  bool strength = false,
}) => showHealthSheet<int>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  enableDrag: false,
  isDismissible: false,
  builder: (_) => _Editor(schedule, date, before, strength),
);

class _Editor extends StatefulWidget {
  const _Editor(this.schedule, this.date, this.before, this.strength);
  final WeeklySchedule schedule;
  final DateTime date;
  final WeekSession? before;
  final bool strength;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late WeekActivity activity =
      widget.before?.activity ??
      (widget.strength ? WeekActivity.strength : WeekActivity.cardio);
  late int day = widget.date.weekday;
  late WeekPlace place =
      widget.before?.place ??
      (widget.strength ? WeekPlace.gym : WeekPlace.home);
  late int mobility = widget.before?.minutes ?? 5;
  late final duration = TextEditingController(
    text: (widget.before?.minutes ?? (widget.strength ? 45 : 30)).toString(),
  )..addListener(_changed);
  bool removing = false, saving = false, failed = false;

  void _changed() => setState(() => failed = false);

  @override
  void dispose() {
    duration.dispose();
    super.dispose();
  }

  Set<int> get fixed => StrengthWeekPlan(StrengthWeekPlan.frequency).weekdays;

  Future<void> _save(WeekSession? after) async {
    if (saving) return;
    setState(() => saving = true);
    final ok = await widget.schedule.save(
      before: widget.before,
      after: after,
      fixed: fixed,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, after?.weekday ?? widget.date.weekday);
    } else {
      setState(() {
        saving = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final de = locale == 'de';
    final l = AppLocalizations.of(context);
    final old = widget.before;
    final rest = activity == WeekActivity.rest;
    final raw = duration.text.trim();
    final WeekSession draft = (
      activity: activity,
      weekday: widget.strength ? null : day,
      minutes: switch (activity) {
        WeekActivity.rest => null,
        WeekActivity.mobility => mobility,
        _ => RegExp(r'^[0-9]{1,4}$').hasMatch(raw) ? int.tryParse(raw) : null,
      },
      place: rest ? null : place,
    );
    final conflict = widget.schedule.conflict(
      draft,
      replacing: old,
      fixed: fixed,
    );
    String weekday(int n) {
      final d = widget.date;
      return localizedDate(
        DateTime(d.year, d.month, d.day - d.weekday + n),
        locale,
        pattern: 'EEEE',
      );
    }

    String summary(WeekSession session) => [
      if (session.weekday case final n?) weekday(n),
      session.activity.label(de),
      if (session.minutes != null) sessionDetails(session, de),
    ].join(' · ');
    final preview = switch (conflict) {
      ScheduleConflict.duplicate =>
        de
            ? 'Diese Einheit ist an dem Tag schon geplant.'
            : 'This session is already planned for that day.',
      ScheduleConflict.restDay =>
        de
            ? 'Halte den Ruhetag frei. Verschiebe zuerst die andere Einheit oder wähle einen anderen Tag.'
            : 'Keep rest days free. Move the other session first or pick another day.',
      ScheduleConflict.invalid =>
        de
            ? 'Gib eine Dauer von 1 bis 1.440 Minuten ein.'
            : 'Enter a duration of 1 to 1,440 minutes.',
      null => summary(draft),
    };
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: S.x3, bottom: S.x2),
      child: Text(text, style: F.subhead.copyWith(color: p.ink2)),
    );
    Widget choices<T>(
      String prefix,
      Iterable<T> items,
      T selected,
      Widget Function(T) title,
      ValueChanged<T> change,
    ) => Wrap(
      spacing: S.x2,
      runSpacing: S.x2,
      children: [
        for (final item in items)
          HealthChoice(
            key: ValueKey('week-$prefix-$item'),
            label: title(item),
            selected: selected == item,
            onSelected: saving
                ? null
                : (_) => setState(() {
                    failed = false;
                    change(item);
                  }),
          ),
      ],
    );
    return PopScope(
      canPop: !saving,
      child: SafeArea(
        top: false,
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
              Semantics(
                header: true,
                child: Text(
                  widget.strength
                      ? (de ? 'Alle Krafttage' : 'All strength days')
                      : old == null
                      ? (de ? 'Einheit planen' : 'Plan a session')
                      : old.activity.label(de),
                  style: F.t2.copyWith(color: p.ink),
                ),
              ),
              if (old != null) ...[
                label(de ? 'Bisher' : 'Current'),
                Text(summary(old), style: F.body.copyWith(color: p.ink)),
              ],
              if (!removing) ...[
                if (old == null && !widget.strength) ...[
                  label(de ? 'Aktivität' : 'Activity'),
                  choices(
                    'activity',
                    const [
                      WeekActivity.cardio,
                      WeekActivity.mobility,
                      WeekActivity.rest,
                    ],
                    activity,
                    (v) => Text(v.label(de)),
                    (v) => activity = v,
                  ),
                ],
                if (!widget.strength) ...[
                  label(
                    old == null
                        ? (de ? 'Jede Woche am' : 'Repeat weekly on')
                        : (de ? 'Verschieben auf' : 'Move to'),
                  ),
                  choices(
                    'move',
                    const [1, 2, 3, 4, 5, 6, 7],
                    day,
                    (v) => Text(
                      weekdayShortName(v, l),
                      semanticsLabel: weekday(v),
                    ),
                    (v) => day = v,
                  ),
                ],
                if (!rest) ...[
                  if (activity == WeekActivity.mobility) ...[
                    label(de ? 'Geführte Routine' : 'Guided routine'),
                    choices(
                      'duration',
                      WeeklySchedule.mobilityMinutes,
                      mobility,
                      (v) => Text('$v min'),
                      (v) => mobility = v,
                    ),
                  ] else ...[
                    const SizedBox(height: S.x3),
                    AbsorbPointer(
                      absorbing: saving,
                      child: OsTextField(
                        controller: duration,
                        label: de ? 'Dauer in Minuten' : 'Duration in minutes',
                        keyboard: TextInputType.number,
                      ),
                    ),
                  ],
                  label(de ? 'Ort' : 'Location'),
                  choices(
                    'place',
                    WeekPlace.values,
                    place,
                    (v) => Text(_place(v, de)),
                    (v) => place = v,
                  ),
                ],
                label(de ? 'Vorschau · Jede Woche' : 'Preview · Every week'),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    preview,
                    style: F.head.copyWith(
                      color: p.on(conflict == null ? C.domMove : C.red),
                    ),
                  ),
                ),
              ] else
                label(
                  widget.strength
                      ? (de
                            ? 'Dauer und Ort für alle Krafttage entfernen?'
                            : 'Remove duration and location for all strength days?')
                      : (de
                            ? 'Diesen wöchentlichen Termin entfernen?'
                            : 'Remove this weekly session?'),
                ),
              if (failed)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l?.journalComposeSaveFailed ??
                        'Could not save. Please retry.',
                    style: F.body.copyWith(color: p.on(C.red)),
                  ),
                ),
              const SizedBox(height: S.x4),
              BigButton(
                removing
                    ? (de ? 'Entfernen' : 'Remove')
                    : (de ? 'Übernehmen' : 'Apply'),
                key: const ValueKey('week-session-save'),
                busy: saving,
                color: removing ? C.red : C.domMove,
                onTap: saving || !removing && (conflict != null || draft == old)
                    ? null
                    : () => _save(removing ? null : draft),
              ),
              if (old != null && !removing)
                Pressable(
                  key: const ValueKey('week-session-remove'),
                  onTap: saving
                      ? null
                      : () => setState(() {
                          failed = false;
                          removing = true;
                        }),
                  child: Text(
                    de ? 'Aus Plan entfernen' : 'Remove from plan',
                    style: F.body.copyWith(color: p.on(C.red)),
                  ),
                ),
              Pressable(
                onTap: saving ? null : () => Navigator.pop(context),
                child: Text(
                  l?.actionCancel ?? 'Cancel',
                  style: F.body.copyWith(color: p.on(C.blue)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single move changes exactly one existing preference. The preview never
/// changes logged workouts, session templates or the other recurring days.
Future<int?> moveWeekSession(
  BuildContext context,
  WeeklySchedule schedule,
  StrengthWeekPlan plan,
) => showHealthSheet<int>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  enableDrag: false,
  isDismissible: false,
  builder: (_) => _MoveSession(schedule, plan),
);

class _MoveSession extends StatefulWidget {
  const _MoveSession(this.schedule, this.plan);
  final WeeklySchedule schedule;
  final StrengthWeekPlan plan;

  @override
  State<_MoveSession> createState() => _MoveSessionState();
}

class _MoveSessionState extends State<_MoveSession> {
  late final fixed = widget.plan.weekdays;
  WeekSession? selected;
  int? target;
  bool saving = false, failed = false;

  WeekSession moved(WeekSession item, int to) => (
    activity: item.activity,
    weekday: to,
    minutes: item.minutes,
    place: item.place,
  );

  bool allowed(WeekSession item, int to) {
    if (item.weekday == to) return false;
    if (item.activity == WeekActivity.strength) {
      return !fixed.contains(to) &&
          !widget.schedule
              .onDay(to)
              .any((a) => a.activity == WeekActivity.rest);
    }
    return widget.schedule.conflict(
          moved(item, to),
          replacing: item,
          fixed: fixed,
        ) ==
        null;
  }

  void preview(WeekSession item, [int? to]) {
    if (saving) return;
    setState(() {
      selected = item;
      target = to;
      failed = false;
    });
  }

  Future<void> save() async {
    final item = selected, to = target;
    if (saving || item == null || to == null || !allowed(item, to)) return;
    setState(() => saving = true);
    final current = WeeklySchedule.load();
    final unchanged =
        current != null &&
        current.entries.length == widget.schedule.entries.length &&
        current.entries.toSet().containsAll(widget.schedule.entries) &&
        StrengthWeekPlan.frequency == widget.plan.days &&
        widget.plan.weekdays.length == fixed.length &&
        widget.plan.weekdays.containsAll(fixed);
    final ok =
        unchanged &&
        (item.activity == WeekActivity.strength
            ? await widget.plan.save(
                {...fixed}
                  ..remove(item.weekday)
                  ..add(to),
              )
            : await widget.schedule.save(
                before: item,
                after: moved(item, to),
                fixed: fixed,
              ));
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, to);
    } else {
      setState(() {
        saving = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final l = AppLocalizations.of(context);
    final p = P.of(context);
    final item = selected, to = target;
    String day(int number) => weekdayShortName(number, l);
    final hint = de
        ? 'Halte eine Einheit gedrückt und ziehe sie auf einen Tag. Oder tippe erst auf die Einheit und dann auf den Wochentag. Die Änderung gilt jede Woche.'
        : 'Hold a session and drag it onto a day. Or tap a session and then the weekday. Changes repeat every week.';
    Widget chip(WeekSession s) {
      final label = s.activity.label(de);
      return LongPressDraggable<WeekSession>(
        data: s,
        maxSimultaneousDrags: saving ? 0 : 1,
        feedback: Material(
          color: p.card,
          borderRadius: R.rMd,
          elevation: 3,
          child: Padding(
            padding: const EdgeInsets.all(S.x3),
            child: Text(label, style: F.body.copyWith(color: p.ink)),
          ),
        ),
        child: Semantics(
          selected: s == item,
          child: Pressable(
            key: ValueKey('move-${s.activity.name}-${s.weekday}'),
            semanticLabel: '${day(s.weekday!)} · $label',
            onTap: saving ? null : () => preview(s),
            child: Row(
              children: [
                HealthIcon(
                  s == item
                      ? LucideIcons.circleCheck
                      : LucideIcons.gripVertical,
                  size: 18,
                  color: s == item ? p.on(C.blue) : p.ink3,
                ),
                const SizedBox(width: S.x2),
                Expanded(
                  child: Text(
                    label,
                    style: F.body.copyWith(
                      color: s == item ? p.on(C.blue) : p.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget row(int n) {
      final available = item != null && allowed(item, n);
      return DragTarget<WeekSession>(
        onWillAcceptWithDetails: (d) => !saving && allowed(d.data, n),
        onAcceptWithDetails: (d) => preview(d.data, n),
        builder: (_, candidates, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: candidates.isNotEmpty || to == n ? p.card2 : null,
            borderRadius: R.rMd,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: Pressable(
                  key: ValueKey('move-to-$n'),
                  semanticLabel: de
                      ? 'Verschieben auf ${day(n)}'
                      : 'Move to ${day(n)}',
                  onTap: !saving && available ? () => preview(item, n) : null,
                  child: Text(
                    day(n),
                    style: F.subhead.copyWith(
                      color: available ? p.on(C.blue) : p.ink2,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    if (fixed.contains(n))
                      chip((
                        activity: WeekActivity.strength,
                        weekday: n,
                        minutes: widget.schedule.strength?.minutes,
                        place: widget.schedule.strength?.place,
                      )),
                    for (final s in widget.schedule.onDay(n)) chip(s),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return PopScope(
      canPop: !saving,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(S.x5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                de ? 'Einheiten verschieben' : 'Move sessions',
                style: F.t2.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x2),
              Text(hint, style: F.subhead.copyWith(color: p.ink2)),
              const SizedBox(height: S.x3),
              for (var n = 1; n <= 7; n++) ...[
                row(n),
                if (n < 7) Divider(height: 1, color: p.line),
              ],
              const SizedBox(height: S.x3),
              if (item != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    to == null
                        ? ([
                                for (var i = 1; i <= 7; i++) allowed(item, i),
                              ].contains(true)
                              ? (de
                                    ? 'Wähle einen freien Wochentag.'
                                    : 'Select an available weekday.')
                              : (de
                                    ? 'Kein freier Tag. Verschiebe zuerst einen anderen Termin.'
                                    : 'No day available. Move another session first.'))
                        : '${item.activity.label(de)} · ${day(item.weekday!)} → ${day(to)}',
                    style: F.head.copyWith(color: p.ink),
                  ),
                ),
              if (failed)
                Text(
                  de
                      ? 'Speichern fehlgeschlagen. Öffne den Plan erneut.'
                      : 'Could not save. Reopen your plan.',
                ),
              const SizedBox(height: S.x2),
              BigButton(
                de ? 'Übernehmen' : 'Apply',
                key: const ValueKey('move-apply'),
                monochrome: true,
                busy: saving,
                onTap: saving || to == null ? null : save,
              ),
              const SizedBox(height: S.x2),
              BigButton(
                l?.actionCancel ?? 'Cancel',
                key: const ValueKey('move-cancel'),
                monochrome: true,
                soft: true,
                onTap: saving ? null : () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
