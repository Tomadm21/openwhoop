import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../ui2.dart';

/// Examples for splitting a user-entered energy budget. These are never
/// observations, automatic growth targets or personalised recommendations.
enum MacroProfile {
  balanced(20, 50, 30, 'Ausgewogen', 'Balanced'),
  lowFat(25, 55, 20, 'Fettarm', 'Low Fat'),
  lowCarb(30, 25, 45, 'Kohlenhydratarm', 'Low Carb'),
  highProtein(35, 40, 25, 'Eiweißreich', 'High Protein'),
  keto(20, 5, 75, 'Keto', 'Keto'),
  custom(0, 0, 0, 'Benutzerdefiniert', 'Custom');

  const MacroProfile(this.protein, this.carbs, this.fat, this.de, this.en);
  final int protein, carbs, fat;
  final String de, en;

  String label(bool german) => german ? de : en;

  Map<String, double>? preview(double? energy) {
    if (this == custom || energy == null || !energy.isFinite || energy <= 0) {
      return null;
    }
    final grams = {
      'protein_target': energy * (protein / 400),
      'carbs_target': energy * (carbs / 400),
      'fat_target': energy * (fat / 900),
    };
    if (grams.values.any((g) => g < .05 || g >= 1e15)) return null;
    return grams.map((k, g) => MapEntry(k, (g * 10).round() / 10));
  }

  /// A saved label is meaningful only while the matching grams are intact.
  static MacroProfile resolve(Object? name, Map<String, double?> values) {
    final profile = valuesByName[name] ?? custom;
    final grams = profile.preview(values['kcal_target']);
    if (grams == null || grams.keys.any((key) => grams[key] != values[key])) {
      return custom;
    }
    return profile;
  }

  static final valuesByName = values.asNameMap();
}

String macroNumber(double n, bool de) {
  final text = n.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  return de ? text.replaceFirst('.', ',') : text;
}

Future<MacroProfile?> chooseMacroProfile(
  BuildContext context,
  double? energy,
  MacroProfile current,
) {
  FocusScope.of(context).unfocus();
  final de = Localizations.localeOf(context).languageCode == 'de';
  final p = P.of(context);
  final valid = MacroProfile.balanced.preview(energy) != null;
  final energyLabel = valid ? '${macroNumber(energy!, de)} kcal' : '—';
  String detail(MacroProfile profile) {
    if (profile == MacroProfile.custom) {
      return de ? 'Eingaben behalten und frei ändern' : 'Keep and edit your entries';
    }
    final grams = profile.preview(energy);
    String share(String label, int percent, String key) {
      final amount = grams == null ? '' : ' · ${macroNumber(grams[key]!, de)} g';
      return '$label $percent %$amount';
    }
    return [
      share(de ? 'Eiweiß' : 'Protein', profile.protein, 'protein_target'),
      share(de ? 'Kohlenhydrate' : 'Carbs', profile.carbs, 'carbs_target'),
      share(de ? 'Fett' : 'Fat', profile.fat, 'fat_target'),
    ].join('\n');
  }

  return showHealthSheet<MacroProfile>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              de ? 'Vorschau · $energyLabel' : 'Preview · $energyLabel',
              style: F.head.copyWith(color: p.ink),
            ),
            const SizedBox(height: S.x2),
            Text(
              de
                  ? 'Beispiele für die Verteilung deiner Zielkalorien. Eiweiß und Kohlenhydrate liefern je 4 kcal/g, Fett 9 kcal/g. Auf 0,1 g gerundet. Die Auswahl ersetzt die drei Grammwerte im Entwurf.'
                  : 'Example splits of your calorie target. Protein and carbs supply 4 kcal/g each, fat 9 kcal/g. Rounded to 0.1 g. Choosing a preset replaces the three gram values in your draft.',
              style: F.cap.copyWith(color: p.ink2),
            ),
            if (!valid)
              Text(
                de ? 'Gib zuerst ein gültiges Kalorienziel ein.' : 'Enter a valid calorie target first.',
                style: F.body.copyWith(color: p.on(C.orange)),
              ),
            for (final profile in MacroProfile.values) ...[
              const SizedBox(height: S.x3),
              Semantics(
                selected: current == profile,
                child: CupertinoButton(
                  padding: const EdgeInsets.all(S.x3),
                  color: current == profile ? p.wash(C.domFood) : p.card2,
                  borderRadius: R.rMd,
                  onPressed: profile == MacroProfile.custom || profile.preview(energy) != null
                      ? () => Navigator.pop(sheet, profile)
                      : null,
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(profile.label(de), style: F.head.copyWith(color: p.ink)),
                        Text(detail(profile), style: F.cap.copyWith(color: p.ink2)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            CupertinoButton(
              onPressed: () => Navigator.pop(sheet),
              child: Text(AppLocalizations.of(context)?.actionCancel ?? 'Cancel'),
            ),
          ],
        ),
      ),
    ),
  );
}
