import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../ai/journal_ai.dart' show kJournalPresetTags;
import '../../data/day_label.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/display_text.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import 'home_screen.dart' show shortDay, weekdayShortName;
import 'journal_compose.dart' show OsTextField;
import 'weekly_data.dart';
import 'weekly_goals.dart';

class WeeklyBehaviors extends StatefulWidget {
  const WeeklyBehaviors({
    super.key,
    required this.week,
    required this.date,
    required this.today,
    required this.previous,
    required this.reload,
  });

  final WeeklyData week;
  final DateTime date, today;
  final bool previous;
  final Future<void> Function() reload;

  @override
  State<WeeklyBehaviors> createState() => _WeeklyBehaviorsState();
}

class _WeeklyBehaviorsState extends State<WeeklyBehaviors> {
  bool busy = false, failed = false;

  Future<void> _edit(BehaviorPlan plan, [String? tag]) async {
    final saved = await showHealthSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      builder: (_) => _BehaviorEditor(plan, dayLabelOf(widget.today), tag),
    );
    if (mounted && saved == true) await widget.reload();
  }

  Future<void> _mark(String tag, String date, bool add) async {
    final repo = context.read<AppState>().repo;
    if (busy || repo == null || date.compareTo(todayLabel()) > 0) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await repo.patchJournalEntry(
        date,
        add: add ? {tag} : const {},
        remove: add ? const {} : {tag},
      );
      if (mounted) await widget.reload();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final l = AppLocalizations.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final w = widget.week;
    final plan = w.behaviors;
    final journal = w.journal;
    final previous = widget.previous;
    final date = dayLabelOf(widget.date);
    final week = w.days.map((d) => d.date).toList();
    final through = dayLabelOf(previous ? week.last : widget.today);
    final goals = plan?.on(through);
    if (previous && goals != null && goals.isEmpty) {
      return const SizedBox.shrink();
    }
    final available = date.compareTo(through) <= 0;
    Widget note(String text, {bool error = false}) =>
        Text(text, style: F.cap.copyWith(color: error ? p.on(C.red) : p.ink2));

    Widget goal(String tag, int target) {
      final label = journalTagText(context, tag);
      final dates = plan!.confirmed(tag, week, through, journal ?? const {});
      final count = dates.length;
      final done = journal?[date]?.contains(tag) == true;
      final active = plan.on(date).containsKey(tag);
      final day = shortDay(date, l);
      final progress =
          '${journal == null ? "—" : count} / $target ${de ? "Tage" : "days"}';
      final action = done
          ? (de ? 'Markierung entfernen' : 'Unmark')
          : (de ? 'Im Journal markieren' : 'Mark in journal');
      final summary = [
        if (dates.isNotEmpty)
          dates.map((d) => weekdayShortName(d.weekday, l)).join(', '),
        if (journal != null && count == 0)
          de ? 'Noch kein Eintrag' : 'No entries yet',
        if (count >= target) de ? 'Ziel erreicht' : 'Goal met',
        if (!previous && journal != null && count < target)
          de ? 'Noch ${target - count}×' : '${target - count} to go',
      ].join(' · ');
      final title = Wrap(
        spacing: S.x2,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: F.head.copyWith(color: p.ink)),
          Text(progress, style: F.n17.copyWith(color: p.ink)),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (previous)
            title
          else
            Pressable(
              key: ValueKey('behavior-edit-$tag'),
              semanticLabel:
                  '${de ? "Ziel bearbeiten" : "Edit goal"}, $label, $progress',
              onTap: busy ? null : () => _edit(plan, tag),
              child: Row(
                children: [
                  Expanded(child: ExcludeSemantics(child: title)),
                  const SizedBox(width: S.x2),
                  HealthIcon(LucideIcons.pencil, size: 18, color: p.ink2),
                ],
              ),
            ),
          if (summary.isNotEmpty) note(summary),
          if (!previous && available && journal != null)
            if (active)
              Pressable(
                key: ValueKey('behavior-log-$tag'),
                onTap: busy ? null : () => _mark(tag, date, !done),
                child: Row(
                  children: [
                    HealthIcon(
                      done ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: 20,
                      color: p.on(C.domMove),
                    ),
                    const SizedBox(width: S.x2),
                    Expanded(
                      child: Text(
                        '$day · $action',
                        style: F.subhead.copyWith(color: p.on(C.domMove)),
                        semanticsLabel: '$label, $day, $action',
                      ),
                    ),
                  ],
                ),
              )
            else
              note(
                de
                    ? 'Am $day war dieses Ziel nicht aktiv.'
                    : 'This goal was inactive on $day.',
              ),
        ],
      );
    }

    return Section(
      de ? 'Gewohnheiten' : 'Habits',
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (goals == null)
              note(
                de
                    ? 'Ziele konnten nicht gelesen werden.'
                    : 'Could not read goals.',
                error: true,
              )
            else ...[
              for (final (i, entry) in goals.entries.indexed) ...[
                if (i > 0) const Divider(),
                goal(entry.key, entry.value),
              ],
              if (failed)
                note(
                  de
                      ? 'Journal konnte nicht gespeichert werden.'
                      : 'Could not save journal.',
                  error: true,
                ),
              if (goals.isNotEmpty && journal == null)
                note(
                  de
                      ? 'Journal konnte nicht geladen werden.'
                      : 'Could not load journal.',
                  error: true,
                )
              else if (goals.isNotEmpty)
                note(
                  de
                      ? 'Jeder markierte Tag zählt einmal, solange das Ziel aktiv ist.'
                      : 'Each marked day counts once while the goal is active.',
                ),
              if (!previous) ...[
                if (goals.isEmpty)
                  note(
                    de
                        ? 'Wähle eine Gewohnheit und wie oft du sie pro Woche im Journal markieren möchtest.'
                        : 'Choose a habit and how often to mark it in your journal each week.',
                  ),
                const SizedBox(height: S.x2),
                BigButton(
                  de ? 'Ziel hinzufügen' : 'Add goal',
                  key: const ValueKey('behavior-add'),
                  icon: LucideIcons.plus,
                  soft: true,
                  color: C.domMove,
                  onTap: busy ? null : () => _edit(plan!),
                ),
              ],
            ],
            if (goals == null || goals.isNotEmpty && journal == null)
              BigButton(
                de ? 'Erneut versuchen' : 'Try again',
                key: const ValueKey('behavior-retry'),
                soft: true,
                onTap: widget.reload,
              ),
          ],
        ),
      ),
    );
  }
}

class _BehaviorEditor extends StatefulWidget {
  const _BehaviorEditor(this.plan, this.date, this.tag);
  final BehaviorPlan plan;
  final String date;
  final String? tag;

  @override
  State<_BehaviorEditor> createState() => _BehaviorEditorState();
}

class _BehaviorEditorState extends State<_BehaviorEditor> {
  late final goals = widget.plan.on(widget.date);
  late int days = goals[widget.tag] ?? 3;
  late final TextEditingController name;
  bool initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    final old = widget.tag;
    name = TextEditingController(
      text: old == null ? '' : journalTagText(context, old),
    )..addListener(_changed);
  }

  bool removing = false, saving = false, failed = false;

  void _changed() => setState(() => failed = false);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save(String tag) async {
    if (saving) return;
    setState(() => saving = true);
    final now = DateTime.now();
    final saved =
        dayLabelOf(now) == widget.date &&
        await widget.plan.save(
          now,
          before: widget.tag,
          tag: removing ? null : tag,
          days: removing ? null : days,
        );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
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
    final p = P.of(context);
    final old = widget.tag;
    final raw = name.text.trim();
    final tag =
        kJournalPresetTags
            .where(
              (key) =>
                  key == raw.toLowerCase() ||
                  journalTagText(context, key).toLowerCase() ==
                      raw.toLowerCase(),
            )
            .firstOrNull ??
        raw;
    final valid = BehaviorPlan.validTag(tag);
    final duplicate = widget.plan.duplicate(widget.date, tag, old);
    final changed = tag != old || days != goals[old];
    final canSave = removing || valid && !duplicate && changed;
    String summary(String key, int n) =>
        '${journalTagText(context, key)} · $n× ${de ? "pro Woche" : "per week"}';
    Widget note(String text, {bool error = false}) =>
        Text(text, style: F.body.copyWith(color: error ? p.on(C.red) : p.ink));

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
              Text(
                old == null
                    ? (de ? 'Neue Gewohnheit' : 'New habit')
                    : (de ? 'Ziel bearbeiten' : 'Edit goal'),
                style: F.t2.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x3),
              if (old != null) ...[
                note(
                  '${de ? "Bisher" : "Current"} · ${summary(old, goals[old]!)}',
                ),
                const SizedBox(height: S.x2),
              ],
              if (!removing) ...[
                AbsorbPointer(
                  absorbing: saving,
                  child: OsTextField(
                    key: const ValueKey('behavior-name'),
                    controller: name,
                    label: de ? 'Journal-Stichwort' : 'Journal tag',
                    hint: de ? 'z. B. Lesen' : 'e.g. Reading',
                  ),
                ),
                const SizedBox(height: S.x2),
                Wrap(
                  spacing: S.x2,
                  runSpacing: S.x2,
                  children: [
                    for (final preset in ['sauna', 'social', 'rest day'])
                      HealthChoice(
                        label: Text(journalTagText(context, preset)),
                        selected: tag == preset,
                        onSelected: saving
                            ? null
                            : (_) =>
                                  name.text = journalTagText(context, preset),
                      ),
                  ],
                ),
                const SizedBox(height: S.x3),
                note(de ? 'Tage pro Woche' : 'Days per week'),
                const SizedBox(height: S.x2),
                Wrap(
                  spacing: S.x2,
                  runSpacing: S.x2,
                  children: [
                    for (var n = 1; n <= 7; n++)
                      HealthChoice(
                        key: ValueKey('behavior-days-$n'),
                        label: Text('$n'),
                        selected: days == n,
                        onSelected: saving
                            ? null
                            : (_) => setState(() => days = n),
                      ),
                  ],
                ),
                const SizedBox(height: S.x3),
                if (duplicate)
                  note(
                    de
                        ? 'Dieses Ziel gibt es schon.'
                        : 'This goal already exists.',
                    error: true,
                  )
                else if (valid)
                  note(
                    '${de ? "Ab heute" : "From today"} · ${summary(tag, days)}',
                  )
                else
                  note(
                    de
                        ? 'Gib ein Stichwort mit 1 bis 64 Zeichen ein.'
                        : 'Enter a tag of 1 to 64 characters.',
                  ),
              ],
              if (removing || old != null && old != tag)
                note(
                  de
                      ? 'Bisherige Journal-Einträge bleiben unverändert.'
                      : 'Existing journal entries stay unchanged.',
                ),
              if (failed)
                note(
                  de
                      ? 'Speichern fehlgeschlagen. Öffne das Ziel erneut.'
                      : 'Could not save. Reopen the goal.',
                  error: true,
                ),
              const SizedBox(height: S.x3),
              BigButton(
                removing
                    ? (de ? 'Entfernen bestätigen' : 'Confirm removal')
                    : (de ? 'Übernehmen' : 'Apply'),
                key: const ValueKey('behavior-save'),
                color: removing ? C.red : C.domMove,
                busy: saving,
                onTap: saving || !canSave ? null : () => _save(tag),
              ),
              if (old != null && !removing)
                Pressable(
                  key: const ValueKey('behavior-remove'),
                  onTap: saving ? null : () => setState(() => removing = true),
                  child: Center(
                    child: Text(
                      de ? 'Ziel entfernen' : 'Remove goal',
                      style: F.body.copyWith(color: p.on(C.red)),
                    ),
                  ),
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
