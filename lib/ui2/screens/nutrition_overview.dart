import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/journal_fields.dart';
import '../../data/nutrition_store.dart';
import '../../l10n/app_localizations.dart';
import '../ui2.dart';

enum ExtraNutrient {
  sugar('Zucker', 'Sugar'),
  fibre('Ballaststoffe', 'Fibre'),
  satFat('Gesättigte Fettsäuren', 'Saturated fat'),
  sodium('Natrium', 'Sodium'),
  salt('Salz', 'Salt');

  const ExtraNutrient(this.de, this.en);
  final String de, en;

  static Set<ExtraNutrient> selected(Object? stored) => {
    for (final n in values)
      if (stored is List ? stored.contains(n.name) : n != salt) n,
  };

  NutrientTotal total(List<FoodEntry> entries) {
    var known = 0;
    var sum = 0.0;
    for (final e in entries) {
      final value = switch (this) {
        sugar => e.sugarG,
        fibre => e.fibreG,
        satFat => e.satFatG,
        sodium => e.sodiumMg,
        // FoodEntry has no independent salt field. Sodium is not salt.
        salt => null,
      };
      if (value == null || !value.isFinite || value < 0) continue;
      known++;
      sum += value;
    }
    return NutrientTotal(
      known == 0 ? null : sum,
      known,
      entries.length - known,
    );
  }
}

const glassSizes = [100, 150, 200, 250, 300, 330, 400, 500, 750, 1000];

double glassSize(Object? stored) => stored is num && glassSizes.contains(stored)
    ? stored.toDouble()
    : kJournalFieldsByKey['water_ml']!.step;

class NutrientOverview extends StatelessWidget {
  const NutrientOverview({
    super.key,
    required this.entries,
    required this.selected,
    required this.onEdit,
  });

  final List<FoodEntry> entries;
  final Set<ExtraNutrient> selected;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final de = locale.languageCode == 'de';
    final p = P.of(context);
    final fmt = NumberFormat.decimalPattern(locale.toString());
    String amount(ExtraNutrient n) {
      final total = n.total(entries);
      final value = total.value;
      if (value == null || !value.isFinite) return '—';
      final unit = n == ExtraNutrient.sodium ? 'mg' : 'g';
      // A lower bound must not round up past the known amount.
      final display = total.isFloor && value < 1e12
          ? (value * 1000).floor() / 1000
          : value;
      if (value > 0 && display < .001) {
        return total.isFloor ? '> 0 $unit' : '< ${fmt.format(.001)} $unit';
      }
      return '${total.isFloor ? "≥ " : ""}${fmt.format(display)} $unit';
    }

    Widget tile(ExtraNutrient n) {
      final label = de ? n.de : n.en;
      final value = amount(n);
      final icon = switch (n) {
        ExtraNutrient.sugar => LucideIcons.iceCreamCone,
        ExtraNutrient.fibre => LucideIcons.wheat,
        ExtraNutrient.satFat => LucideIcons.sandwich,
        ExtraNutrient.sodium => LucideIcons.flaskConical,
        ExtraNutrient.salt => LucideIcons.droplets,
      };
      return Semantics(
        key: ValueKey('nutrient-${n.name}'),
        container: true,
        excludeSemantics: true,
        label:
            '$label, ${value == '—' ? (de ? 'Keine Angabe' : 'No data') : value}',
        child: Surface(
          elevation: 0,
          pad: const EdgeInsets.all(S.x3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.textScalerOf(context).scale(20) * 2,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HealthIcon(icon, size: 18, color: p.ink),
                    const SizedBox(width: S.x2),
                    Expanded(
                      child: Text(
                        label,
                        style: F.subhead.copyWith(color: p.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: S.x2),
              Text(
                value,
                style: F.n17.copyWith(color: value == '—' ? p.ink2 : p.ink),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selected.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              de ? 'Weitere Nährstoffe' : 'More nutrients',
              style: F.head.copyWith(color: p.ink),
            ),
          ),
          const SizedBox(height: S.x2),
          LayoutBuilder(
            builder: (_, box) {
              final pair =
                  box.maxWidth >= MediaQuery.textScalerOf(context).scale(310);
              return Wrap(
                spacing: S.x2,
                runSpacing: S.x2,
                children: [
                  for (final n in selected)
                    SizedBox(
                      width: pair ? (box.maxWidth - S.x2) / 2 : box.maxWidth,
                      child: tile(n),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: S.x2),
          Text(
            de
                ? '— Keine Angabe · ≥ Mindestens, Angaben fehlen'
                : '— No data · ≥ At least, some values missing',
            style: F.cap.copyWith(color: p.ink2),
          ),
        ],
        if (selected.contains(ExtraNutrient.salt))
          Text(_saltNote(de), style: F.cap.copyWith(color: p.ink2)),
        Pressable(
          onTap: onEdit,
          child: Text(
            de ? 'Tagesübersicht anpassen' : 'Customize daily view',
            textAlign: TextAlign.center,
            style: F.subhead.copyWith(
              color: p.ink,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ],
    );
  }
}

String _saltNote(bool de) => de
    ? 'Salz wird nicht separat erfasst. Natrium ist ein eigener Nährwert.'
    : 'Salt is not recorded separately. Sodium is a distinct nutrient.';

class NutritionSettings extends StatefulWidget {
  const NutritionSettings({
    super.key,
    required this.profile,
    required this.onSave,
  });

  final Map<String, dynamic> profile;
  final Future<void> Function(Map<String, dynamic>) onSave;

  @override
  State<NutritionSettings> createState() => _NutritionSettingsState();
}

class _NutritionSettingsState extends State<NutritionSettings> {
  late final selected = ExtraNutrient.selected(
    widget.profile['nutrition_nutrients'],
  );
  late int glass = glassSize(widget.profile['water_glass_ml']).toInt();
  bool busy = false;
  bool failed = false;

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onSave({
        'nutrition_nutrients': [for (final n in selected) n.name],
        'water_glass_ml': glass,
      });
      if (mounted && ModalRoute.of(context)!.isCurrent) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final l = AppLocalizations.of(context);
    final p = P.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              de ? 'Glasgröße' : 'Glass size',
              style: F.head.copyWith(color: p.ink),
            ),
            const SizedBox(height: S.x2),
            Wrap(
              spacing: S.x2,
              runSpacing: S.x2,
              children: [
                for (final ml in glassSizes)
                  HealthChoice(
                    label: Text('$ml ml'),
                    selected: glass == ml,
                    onSelected: busy ? null : (_) => setState(() => glass = ml),
                  ),
              ],
            ),
            const SizedBox(height: S.x4),
            Text(
              de ? 'Nährstoffe' : 'Nutrients',
              style: F.head.copyWith(color: p.ink),
            ),
            for (final n in ExtraNutrient.values)
              MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.x2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          de ? n.de : n.en,
                          style: F.body.copyWith(color: p.ink),
                        ),
                      ),
                      CupertinoSwitch(
                        value: selected.contains(n),
                        onChanged: busy
                            ? null
                            : (on) => setState(() {
                                if (on) {
                                  selected.add(n);
                                } else {
                                  selected.remove(n);
                                }
                              }),
                      ),
                    ],
                  ),
                ),
              ),
            Text(_saltNote(de), style: F.cap.copyWith(color: p.ink2)),
            if (failed)
              Text(
                l?.journalComposeSaveFailed ?? 'Could not save. Try again.',
                style: F.body.copyWith(color: p.on(C.red)),
              ),
            const SizedBox(height: S.x4),
            BigButton(
              l?.actionSave ?? 'Save',
              color: C.domFood,
              onTap: busy ? null : _save,
            ),
            CupertinoButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: Text(l?.actionCancel ?? 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
