import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/day_label.dart';
import '../../data/step_calibration.dart';
import '../../data/workout_links.dart';
import '../../data/workout_comparison.dart';
import '../../l10n/decimal_text.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/date_text.dart';
import '../../state/clock_format.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../revision.dart';
import '../screens/log_workout.dart' show bumpInsights;
import '../theme.dart';
import 'catalogue.dart';
import 'workout_split_editor.dart';
import 'workout_strength_review.dart';

/// Kept outside ActivityResult: neither sharing nor editing sets should
/// include data from another session.
class WorkoutAttachmentCard extends StatefulWidget {
  WorkoutAttachmentCard(this.id, {required this.private})
    : super(key: ValueKey((id, private)));

  final String id;
  final bool private;

  @override
  State<WorkoutAttachmentCard> createState() => _WorkoutAttachmentCardState();
}

class _WorkoutAttachmentCardState extends State<WorkoutAttachmentCard>
    with RevisionReload {
  static const _store = WorkoutLinks();
  late Future<WorkoutAttachment?> _load = _store.read(widget.id);
  bool _busy = false;
  Future<WorkoutComparison?>? _comparison;
  bool _strengthOpen = false;
  Future<WorkoutStrengthData?>? _strength;

  bool get de => Localizations.localeOf(context).languageCode == 'de';

  @override
  void reload() => setState(() {
    _load = _store.read(widget.id);
    _strength = null;
    if (_comparison != null) _comparison = WorkoutComparison.read(widget.id);
  });

  Future<void> _act(Future<bool?> Function() edit) async {
    if (_busy) return;
    setState(() => _busy = true);
    bool? saved;
    try {
      saved = await edit();
    } catch (_) {
      saved = false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || saved == null) return;
    if (saved) {
      final previous = _load;
      bumpInsights(context);
      if (identical(previous, _load)) reload();
    } else {
      reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            de
                ? 'Änderung fehlgeschlagen. Prüfe die Aktivität und versuche es erneut.'
                : 'Change failed. Check the activity and try again.',
          ),
        ),
      );
    }
  }

  String _when(WorkoutWindow w) {
    final start = DateTime.fromMillisecondsSinceEpoch(w.start * 1000);
    final end = DateTime.fromMillisecondsSinceEpoch(w.end * 1000);
    final next = dayLabelOf(start) != dayLabelOf(end)
        ? '${displayDate(context, end)} '
        : '';
    return '${displayDate(context, start)} · ${formatClockOf(start)}–$next${formatClockOf(end)}';
  }

  String _location(int? code) {
    final l = AppLocalizations.of(context);
    return switch (code) {
      Wearing.wrist => l?.devicesWornWrist ?? 'Wrist',
      Wearing.bicep => l?.devicesWornBicep ?? 'Upper arm',
      Wearing.other => l?.devicesWornOther ?? 'Somewhere else',
      _ => de ? 'Keine Angabe' : 'Not specified',
    };
  }

  String _sets(int n) =>
      '$n ${AppLocalizations.of(context)?.activitySummarySetUnit(n) ?? (n == 1 ? 'set' : 'sets')}';

  Widget _preview(StrengthPreview log) {
    final p = P.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_when(log.window)} · ${_sets(log.count)}',
          style: F.body.copyWith(color: p.ink),
        ),
        for (final entry in log.exercises.entries)
          Text(
            '${exerciseByKey(entry.key)?.labelFor(language) ?? (de ? 'Übung' : 'Exercise')} · ${_sets(entry.value)}',
            style: F.cap.copyWith(color: p.ink2, height: 1.5),
          ),
      ],
    );
  }

  Future<T?> _sheet<T>(
    String title,
    List<Widget> Function(BuildContext) body,
  ) => showHealthSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: sheetMotion(context),
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: F.t2.copyWith(color: P.of(c).ink)),
            const SizedBox(height: S.x3),
            if (mounted) ...body(c),
            const SizedBox(height: S.x2),
            BigButton(
              MaterialLocalizations.of(c).cancelButtonLabel,
              soft: true,
              onTap: () => Navigator.pop(c),
            ),
          ],
        ),
      ),
    ),
  );

  Future<bool?> _wearing(WorkoutAttachment a) async {
    final choice = await _sheet<int>(
      de ? 'Trageort bei dieser Aktivität' : 'Band placement for this activity',
      (c) => [
        for (final code in [...Wearing.known, null])
          Semantics(
            selected: code == a.wearing,
            child: Pressable(
              key: ValueKey('wearing-${code ?? 0}'),
              onTap: () => Navigator.pop(c, code ?? 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _location(code),
                      style: F.body.copyWith(color: P.of(c).ink),
                    ),
                  ),
                  if (code == a.wearing)
                    HealthIcon(LucideIcons.check, color: P.of(c).ink),
                ],
              ),
            ),
          ),
      ],
    );
    if (!mounted || choice == null || choice == (a.wearing ?? 0)) return null;
    return _store.setWearing(a, choice == 0 ? null : choice);
  }

  Future<bool?> _choose(WorkoutAttachment a) async {
    final logs = await _store.choices(a);
    if (!mounted) return null;
    final p = P.of(context);
    final selected = await _sheet<StrengthPreview>(
      de ? 'Kraftprotokoll auswählen' : 'Choose a strength log',
      (c) => [
        Text(
          logs.isEmpty
              ? (de
                    ? 'Kein freies Kraftprotokoll für diesen Tag oder Zeitraum.'
                    : 'No available strength log for this day or time window.')
              : (de
                    ? 'Wähle das Protokoll derselben Einheit für die Vorschau.'
                    : 'Choose the log from the same workout to preview it.'),
          style: F.body.copyWith(color: p.ink2),
        ),
        for (final log in logs) ...[
          Divider(color: p.line, height: S.x5),
          Pressable(
            key: ValueKey('strength-choice-${log.window.id}'),
            onTap: () => Navigator.pop(c, log),
            child: Row(
              children: [
                Expanded(child: _preview(log)),
                HealthIcon(LucideIcons.chevronRight, color: p.ink3),
              ],
            ),
          ),
        ],
      ],
    );
    if (!mounted || selected == null) return null;
    // A privacy change while the picker was open must not carry a cached
    // preview into the confirmation sheet.
    final current = await _store.choices(a);
    if (!mounted) return null;
    if (!current.any((entry) => entry.matches(selected))) return false;
    final confirmed = await _sheet<bool>(
      de ? 'Vorschau' : 'Preview',
      (c) => [
        Text(
          de ? 'Aufzeichnung' : 'Recording',
          style: F.head.copyWith(color: p.ink),
        ),
        Text(_when(a.window), style: F.body.copyWith(color: p.ink2)),
        Divider(color: p.line, height: S.x5),
        Text(
          de ? 'Kraftprotokoll' : 'Strength log',
          style: F.head.copyWith(color: p.ink),
        ),
        _preview(selected),
        const SizedBox(height: S.x4),
        Text(
          de
              ? 'Beide Einträge bleiben erhalten. Im Verlauf zählt nur die Aufzeichnung für die Wochenlast. Die Sätze bleiben im Kraftprotokoll.'
              : 'Both entries stay in history. Only the recording counts toward weekly load. Sets stay in the strength log.',
          style: F.body.copyWith(color: p.ink2),
        ),
        const SizedBox(height: S.x4),
        BigButton(
          de ? 'Verknüpfen' : 'Link',
          key: const ValueKey('strength-link'),
          onTap: () => Navigator.pop(c, true),
        ),
      ],
    );
    if (!mounted || confirmed != true) return null;
    return _store.link(a, selected);
  }

  Future<bool?> _unlink(WorkoutAttachment a) async {
    final confirmed = await _sheet<bool>(
      de ? 'Verknüpfung lösen?' : 'Unlink strength log?',
      (c) => [
        Text(
          de
              ? 'Beide Originale bleiben erhalten und zählen wieder einzeln.'
              : 'Both original entries are kept and count separately again.',
          style: F.body.copyWith(color: P.of(c).ink2),
        ),
        const SizedBox(height: S.x4),
        BigButton(
          de ? 'Lösen' : 'Unlink',
          key: const ValueKey('strength-confirm-unlink'),
          onTap: () => Navigator.pop(c, true),
        ),
      ],
    );
    if (!mounted || confirmed != true) return null;
    return _store.unlink(a);
  }

  Future<bool?> _editSplit(WorkoutAttachment a) async {
    final change = await showHealthSheet<SplitChange>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (_) => WorkoutSplitEditor(a),
    );
    if (!mounted || change == null) return null;
    return _store.setSplit(a, change.value);
  }

  Widget _strengthTile(P p, WorkoutAttachment a) {
    final split = a.split;
    return ExpansionTile(
      key: const ValueKey('workout-strength'),
      initiallyExpanded: _strengthOpen,
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text(
        de ? 'Kraft und Bewegung' : 'Strength and movement',
        style: F.head.copyWith(color: p.ink),
      ),
      subtitle: Text(
        split == null
            ? (de ? 'Relative Last und Anteile' : 'Relative load and shares')
            : 'WHOOP (${de ? "manuell" : "manual"}) · ${de ? "Muskulär" : "Muscular"} ${split.muscular} % · ${de ? "Ausdauer" : "Cardio"} ${split.cardio} %',
        style: F.cap.copyWith(color: p.ink2),
      ),
      onExpansionChanged: (open) => setState(() {
        _strengthOpen = open;
        if (!open) _strength = null;
      }),
      children: [
        if (_strengthOpen) ...[
          if (split != null) ...[
            ClipRRect(
              borderRadius: R.rSm,
              child: SizedBox(
                height: 10,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (split.muscular > 0)
                      Expanded(
                        flex: split.muscular,
                        child: ColoredBox(color: p.on(C.purple)),
                      ),
                    if (split.cardio > 0)
                      Expanded(
                        flex: split.cardio,
                        child: ColoredBox(color: p.on(C.blue)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: S.x2),
          ],
          Text(
            split != null
                ? (de
                      ? 'WHOOP-Schätzung · manuell übernommen'
                      : 'WHOOP estimate · entered manually')
                : a.hasSplitEntry
                ? (de
                      ? 'Unvollständige oder ungültige WHOOP-Angabe.'
                      : 'Incomplete or invalid WHOOP entry.')
                : (de
                      ? 'Keine Muskel- und Ausdaueranteile angegeben.'
                      : 'No muscular and cardio shares entered.'),
            style: F.cap.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x2),
          BigButton(
            a.hasSplitEntry
                ? (de ? 'Anteile bearbeiten' : 'Edit shares')
                : (de ? 'Aus WHOOP übernehmen' : 'Enter from WHOOP'),
            key: const ValueKey('split-edit'),
            soft: true,
            onTap: _busy ? null : () => _act(() => _editSplit(a)),
          ),
          Divider(color: p.line, height: S.x5),
          FutureBuilder<WorkoutStrengthData?>(
            future: _strength ??= _store.strength(a),
            builder: (context, result) {
              if (result.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator.adaptive(),
                );
              }
              final data = result.data;
              if (data == null) {
                return StatusCard(
                  de ? 'Trainingsdaten' : 'Workout data',
                  de
                      ? 'Daten konnten nicht geladen werden.'
                      : 'Could not load data.',
                  fix: de ? 'Erneut versuchen' : 'Try again',
                  onFix: reload,
                );
              }
              return WorkoutStrengthReview(data, entered: split);
            },
          ),
        ],
      ],
    );
  }

  Widget _progress(P p) {
    final locale = Localizations.localeOf(context).languageCode;
    return ExpansionTile(
      key: const ValueKey('activity-comparison'),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(
        de ? '30-Tage-Vergleich' : '30-day comparison',
        style: F.head.copyWith(color: p.ink),
      ),
      onExpansionChanged: (open) => setState(() {
        _comparison = open ? WorkoutComparison.read(widget.id) : null;
      }),
      children: [
        if (_comparison != null)
          FutureBuilder<WorkoutComparison?>(
            future: _comparison,
            builder: (c, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const CircularProgressIndicator.adaptive();
              }
              final result = snapshot.data;
              if (snapshot.hasError) {
                return LinkRow(
                  de ? 'Erneut versuchen' : 'Try again',
                  onTap: reload,
                );
              }
              if (result == null) return const SizedBox.shrink();
              final count = result.count, goal = result.milestone;
              final source = switch (result.source) {
                'whoop' => 'WHOOP',
                'manual' => de ? 'Manuell' : 'Manual',
                'auto' => de ? 'Automatisch erkannt' : 'Auto-detected',
                'live' => de ? 'Live-Aufzeichnung' : 'Live recording',
                null || '' => '—',
                final name => name,
              };
              Widget value(String key, String title, String unit) {
                final stat = result.stats[key]!;
                String number(double? v) => v == null
                    ? '—'
                    : '${displayFixed(v, key == "strain" || key == "whoop_zone0_min" ? 1 : 0, locale: locale)} $unit'
                          .trim();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.x2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: F.subhead.copyWith(color: p.ink2)),
                      Text(
                        '${number(stat.current)} · Ø ${number(stat.mean)} (n = ${stat.samples})',
                        style: F.body.copyWith(color: p.ink),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    de
                        ? 'Meilenstein · $count von $goal'
                        : 'Milestone · $count of $goal',
                    style: F.head.copyWith(color: p.ink),
                  ),
                  const SizedBox(height: S.x1),
                  Text(
                    de
                        ? 'Abgeschlossene Einheiten dieser Sportart bis zu diesem Training.'
                        : 'Completed sessions of this activity through this workout.',
                    style: F.cap.copyWith(color: p.ink2),
                  ),
                  const SizedBox(height: S.x3),
                  Text(
                    de
                        ? 'Diese Einheit und der Durchschnitt der 30 Vortage. Gleiche Sportart und Quelle. Die Anzahl gilt je Wert.'
                        : 'This session and the average of the previous 30 days. Same activity and source. Counts are per reading.',
                    style: F.subhead.copyWith(color: p.ink2),
                  ),
                  Text(
                    '${de ? "Quelle" : "Source"} · $source',
                    style: F.cap.copyWith(color: p.ink2),
                  ),
                  value('duration_min', de ? 'Dauer' : 'Duration', 'min'),
                  if (result.stats['whoop_zone0_min'] case final zero?)
                    if (zero.current != null || zero.samples > 0)
                      value('whoop_zone0_min', 'WHOOP · Zone 0', 'min'),
                  value('calories', de ? 'Kalorien' : 'Calories', 'kcal'),
                  value(
                    'avg_hr',
                    de ? 'Mittlerer Puls' : 'Average heart rate',
                    'bpm',
                  ),
                  value(
                    'max_hr',
                    de ? 'Höchster Puls' : 'Peak heart rate',
                    'bpm',
                  ),
                  value('strain', de ? 'Belastung' : 'Strain', '/ 21'),
                ],
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    return FutureBuilder<WorkoutAttachment?>(
      future: _load,
      builder: (c, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        if (snapshot.hasError) {
          return StatusCard(
            de ? 'Aktivitätsdetails' : 'Activity details',
            de
                ? 'Details konnten nicht geladen werden.'
                : 'Unable to load details.',
            fix: de ? 'Erneut versuchen' : 'Try again',
            onFix: reload,
          );
        }
        final a = snapshot.data;
        if (a == null) return const SizedBox.shrink();
        final showLog = !widget.private && (a.canChoose || a.canUnlink);
        return Padding(
          padding: const EdgeInsets.only(top: S.x4),
          child: Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Pressable(
                  key: const ValueKey('activity-wearing'),
                  onTap: _busy ? null : () => _act(() => _wearing(a)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              de ? 'Trageort' : 'Band placement',
                              style: F.head.copyWith(color: p.ink),
                            ),
                            Text(
                              _location(a.wearing),
                              style: F.body.copyWith(color: p.ink2),
                            ),
                          ],
                        ),
                      ),
                      HealthIcon(LucideIcons.chevronRight, color: p.ink3),
                    ],
                  ),
                ),
                if (!widget.private && a.canCompare) ...[
                  Divider(color: p.line, height: S.x5),
                  _progress(p),
                  Divider(color: p.line, height: S.x5),
                  _strengthTile(p, a),
                ],
                if (showLog) ...[
                  Divider(color: p.line, height: S.x5),
                  if (a.preview case final log?) ...[
                    Text(
                      de ? 'Verknüpftes Kraftprotokoll' : 'Linked strength log',
                      style: F.head.copyWith(color: p.ink),
                    ),
                    _preview(log),
                  ] else if (a.recording case final w?) ...[
                    Text(
                      de ? 'Verknüpfte Aufzeichnung' : 'Linked recording',
                      style: F.head.copyWith(color: p.ink),
                    ),
                    Text(_when(w), style: F.body.copyWith(color: p.ink2)),
                  ] else if (a.canUnlink)
                    Text(
                      de ? 'Verknüpfung nicht verfügbar.' : 'Link unavailable.',
                      style: F.body.copyWith(color: p.ink2),
                    ),
                  if (a.canUnlink) const SizedBox(height: S.x3),
                  BigButton(
                    a.canChoose
                        ? (de
                              ? 'Kraftprotokoll auswählen'
                              : 'Choose strength log')
                        : (de ? 'Verknüpfung lösen' : 'Unlink strength log'),
                    soft: true,
                    key: ValueKey(
                      a.canChoose ? 'strength-choose' : 'strength-unlink',
                    ),
                    onTap: _busy
                        ? null
                        : () =>
                              _act(() => a.canChoose ? _choose(a) : _unlink(a)),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
