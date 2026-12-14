import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../../l10n/app_localizations.dart';
import '../grammar.dart' show HealthChoice;
import 'catalogue.dart' show exerciseByKey;
import 'growth_review.dart' show DayFeeling;
import 'muscle_soreness.dart';

String areaName(MuscleArea area, AppLocalizations? l) => switch (area) {
  MuscleArea.chest => l?.gymChest ?? 'Chest',
  MuscleArea.back => l?.gymBack ?? 'Back',
  MuscleArea.quads => l?.gymQuads ?? 'Front thighs',
  MuscleArea.biceps => l?.soreBiceps ?? 'Biceps',
  MuscleArea.triceps => l?.soreTriceps ?? 'Triceps',
  MuscleArea.hamstrings => l?.soreHamstrings ?? 'Back thighs',
  MuscleArea.shoulders => l?.soreShoulders ?? 'Shoulders',
  MuscleArea.glutes => l?.soreGlutes ?? 'Glutes',
  MuscleArea.calves => l?.soreCalves ?? 'Calves',
  MuscleArea.core => l?.soreCore ?? 'Core',
};

class SorenessSheet extends StatefulWidget {
  final Map<MuscleArea, int> initial;
  final Future<void> Function(Map<MuscleArea, int?>) onSave;
  final List<String> plan;
  final Set<MuscleArea> recurrent;
  final DayFeeling? initialFeeling, journalFeeling;
  final ValueChanged<DayFeeling?>? onFeeling;
  const SorenessSheet({
    super.key,
    required this.initial,
    required this.onSave,
    this.plan = const [],
    this.recurrent = const {},
    this.initialFeeling,
    this.journalFeeling,
    this.onFeeling,
  });
  @override
  State<SorenessSheet> createState() => _SorenessSheetState();
}

class _SorenessSheetState extends State<SorenessSheet> {
  late final values = {...widget.initial};
  late DayFeeling? feeling = widget.initialFeeling;
  bool busy = false;
  bool failed = false;
  MuscleArea? expanded;

  Future<void> _save() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final changes = {
        for (final a in MuscleArea.values)
          if (values[a] != widget.initial[a]) a: values[a],
      };
      if (changes.isNotEmpty) await widget.onSave(changes);
      if (!mounted) return;
      if (feeling != widget.initialFeeling) widget.onFeeling?.call(feeling);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final soreness = MuscleSoreness(
      scores: values,
      recurrent: widget.recurrent,
    );
    final actions = OverflowBar(
      alignment: MainAxisAlignment.end,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 8,
      children: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(l?.actionSave ?? 'Save'),
        ),
      ],
    );
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(),
        if (failed)
          Semantics(
            liveRegion: true,
            child: Text(
              l?.journalComposeSaveFailed ?? 'Could not save. Please retry.',
            ),
          ),
        actions,
      ],
    );
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        child: FractionallySizedBox(
          heightFactor: .82,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // When large actions would crowd the list, scroll them with it.
                final pinActions =
                    constraints.maxHeight >
                    80 + MediaQuery.textScalerOf(context).scale(140);
                // A short, fixed set of areas. Keep focus targets mounted
                // while the check-in and ratings expand at larger text sizes.
                final list = SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l?.soreTitle ?? 'Muscle soreness today',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l?.soreScale ??
                            '1 = none · 10 = very strong. Rate only the areas you want to record.',
                      ),
                      TextButton(
                        key: const ValueKey('checkin-skip'),
                        onPressed: busy
                            ? null
                            : () => Navigator.pop(context, false),
                        child: Text(
                          de
                              ? 'Überspringen und später anpassen'
                              : 'Skip and adjust later',
                        ),
                      ),
                      if (widget.onFeeling != null)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          key: const ValueKey('checkin-wellness'),
                          title: Text(
                            l?.bodyCoachFeeling ??
                                'How recovered do you feel today?',
                          ),
                          subtitle: Text(switch (feeling ??
                              widget.journalFeeling) {
                            DayFeeling.tired =>
                              l?.bodyCoachTired ?? 'Under-recovered',
                            DayFeeling.recovered =>
                              l?.bodyCoachFit ?? 'Recovered',
                            null => l?.soreUnset ?? 'Unrated',
                          }),
                          children: [
                            Text(
                              de
                                  ? 'Nur für diese Einheit. Ohne Auswahl gilt der Tagebucheintrag, falls vorhanden.'
                                  : 'For this workout only. With no selection, the journal entry applies if available.',
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final value in DayFeeling.values)
                                  HealthChoice(
                                    key: ValueKey('checkin-${value.name}'),
                                    label: Text(
                                      value == DayFeeling.tired
                                          ? l?.bodyCoachTired ??
                                                'Under-recovered'
                                          : l?.bodyCoachFit ?? 'Recovered',
                                    ),
                                    selected: feeling == value,
                                    onSelected: busy
                                        ? null
                                        : (selected) => setState(() {
                                            feeling = selected ? value : null;
                                          }),
                                  ),
                              ],
                            ),
                            if ((feeling ?? widget.journalFeeling) ==
                                DayFeeling.tired)
                              Text(
                                de
                                    ? 'Der Coach schlägt einen Satz weniger pro Übung und eine Pause bei Steigerungen vor.'
                                    : 'The coach suggests one fewer set per exercise and pausing progression.',
                              ),
                          ],
                        ),
                      for (final area in MuscleArea.values)
                        _RatingRow(
                          key: ValueKey(area.name),
                          name: areaName(area, l),
                          unrated: l?.soreUnset ?? 'Unrated',
                          score: values[area],
                          expanded: expanded == area,
                          enabled: !busy,
                          onToggle: () => setState(() {
                            expanded = expanded == area ? null : area;
                          }),
                          onSelected: (score) => setState(() {
                            if (score == null) {
                              values.remove(area);
                            } else {
                              values[area] = score;
                            }
                            expanded = null;
                          }),
                        ),
                      if (values.values.any((score) => score >= 4) && l != null)
                        Text(l.soreRule),
                      for (final key in widget.plan)
                        if (soreness.actionFor(key) != SorenessAction.usual)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              exerciseByKey(key)?.labelFor(de ? 'de' : 'en') ??
                                  key,
                            ),
                            subtitle: Text(switch (soreness.actionFor(key)) {
                              SorenessAction.hold =>
                                de ? 'Keine Steigerung' : 'Pause progression',
                              SorenessAction.reduce =>
                                de
                                    ? 'Ein Satz weniger, mindestens einer'
                                    : 'One fewer set, minimum one',
                              SorenessAction.rest =>
                                l?.soreRest ?? 'Rest today',
                              SorenessAction.usual => '',
                            }),
                          ),
                      if (!pinActions) footer,
                    ],
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: list),
                    if (pinActions) footer,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RatingRow extends StatefulWidget {
  const _RatingRow({
    super.key,
    required this.name,
    required this.unrated,
    required this.score,
    required this.expanded,
    required this.enabled,
    required this.onToggle,
    required this.onSelected,
  });

  final String name, unrated;
  final int? score;
  final bool expanded, enabled;
  final VoidCallback onToggle;
  final ValueChanged<int?> onSelected;

  @override
  State<_RatingRow> createState() => _RatingRowState();
}

class _RatingRowState extends State<_RatingRow> {
  final headingFocus = FocusNode();
  final headingLabel = GlobalKey();

  @override
  void dispose() {
    headingFocus.dispose();
    super.dispose();
  }

  void _reveal({bool returnFocus = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Scrollable.ensureVisible(context, alignment: .35);
      if (!returnFocus) return;
      await WidgetsBinding.instance.endOfFrame;
      if (mounted &&
          !widget.expanded &&
          ModalRoute.isCurrentOf(context) == true) {
        headingLabel.currentContext?.findRenderObject()?.sendSemanticsEvent(
          const FocusSemanticEvent(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = widget.score == null
        ? widget.unrated
        : '${widget.score} / 10';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          focusNode: headingFocus,
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.onSurface,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(vertical: 6),
            shape: const RoundedRectangleBorder(),
          ),
          onPressed: widget.enabled
              ? () {
                  widget.onToggle();
                  if (!widget.expanded) _reveal();
                }
              : null,
          child: Semantics(
            key: headingLabel,
            label: widget.name,
            value: value,
            expanded: widget.expanded,
            excludeSemantics: true,
            child: Row(
              children: [
                Expanded(
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(widget.name, style: theme.textTheme.titleMedium),
                      Text(
                        value,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  widget.expanded ? Icons.expand_less : Icons.expand_more,
                  color: theme.colorScheme.onSurface,
                ),
              ],
            ),
          ),
        ),
        if (widget.expanded)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final score in <int?>[
                  null,
                  for (var n = 1; n <= 10; n++) n,
                ])
                  ChoiceChip(
                    label: Text(score == null ? widget.unrated : '$score / 10'),
                    selected: score == widget.score,
                    showCheckmark: true,
                    onSelected: widget.enabled
                        ? (_) {
                            // Bring the heading back into the viewport before
                            // the list discards the expanded options below it.
                            Scrollable.ensureVisible(context);
                            widget.onSelected(score);
                            headingFocus.requestFocus();
                            _reveal(returnFocus: true);
                          }
                        : null,
                  ),
              ],
            ),
          ),
        const Divider(),
      ],
    );
  }
}
