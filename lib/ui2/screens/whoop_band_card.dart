import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../data/band_reading.dart';
import '../../l10n/decimal_text.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../ui2.dart';
import 'home_screen.dart' show hm;

/// Imported figures for the selected calendar date. A missing Strain may link
/// to the preceding score, always under the date on which WHOOP reported it.
class BandDayDetails extends StatelessWidget {
  final String day;
  final bool showHeadlines;
  final Map<String, BandReading> selected;
  final Map<String, double> values;
  final ({String date, double strain})? previous;
  final ValueChanged<String> onDay;

  const BandDayDetails({
    super.key,
    required this.day,
    this.showHeadlines = false,
    this.selected = const {},
    required this.values,
    required this.previous,
    required this.onDay,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    String date(String label) => MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.parse(label));
    if (values.isEmpty && selected.isEmpty && previous == null) {
      return const SizedBox.shrink();
    }
    final rows = <(String, String, String)>[];
    void add(String field, String label, String unit, {int decimals = 0}) {
      final reading = selected[field] ?? bandReading(field, null, values);
      if (reading == null) return;
      rows.add((
        label,
        unit == 'min'
            ? _minutes(reading.value, l)
            : '${displayFixed(reading.value, decimals, locale: l?.localeName)}$unit',
        reading.whoop ? 'WHOOP' : 'OpenWhoop',
      ));
    }

    if (showHeadlines) {
      add('recovery', l?.weekRecovery ?? 'Recovery', ' %');
      add('strain', l?.weekStrain ?? 'Strain', ' / 21', decimals: 1);
      add('asleepMin', l?.healthRowSleep ?? 'Sleep', 'min');
      add('rhr', l?.healthRowRestingHr ?? 'Resting HR', ' bpm');
    }
    add('rmssd', l?.healthHeartRateVariability ?? 'Heart rate variability', ' ms');
    add(
      'resp',
      l?.healthRowRespRate ?? 'Respiratory rate',
      ' /min',
      decimals: 1,
    );
    add('spo2', 'SpO₂', ' %', decimals: 1);
    add(
      'temperature',
      l?.healthRowSkinTemp ?? 'Skin temperature',
      ' °C',
      decimals: 1,
    );
    add('caloriesTotal', l?.whoopExpenditure ?? 'Energy expenditure', ' kcal');
    final de = Localizations.localeOf(context).languageCode == 'de';
    add('performance', de ? 'Schlafleistung' : 'Sleep performance', ' %');
    add('consistency', de ? 'Schlafbeständigkeit' : 'Sleep consistency', ' %');
    add('inBedMin', de ? 'Bettzeit' : 'Time in bed', 'min');
    add('cycleAvgHr', de ? 'Ø Zykluspuls' : 'Cycle average HR', ' bpm');
    add('cycleMaxHr', de ? 'Max. Zykluspuls' : 'Cycle max HR', ' bpm');
    add('sleepNeed', l?.weekSleepNeed ?? 'Sleep need', 'min');
    add('sleepDebt', l?.wellnessSleepDebt ?? 'Sleep debt', 'min');
    add('effPct', l?.weekEfficiency ?? 'Sleep efficiency', ' %');
    add('deepMin', l?.sleepDetailStageDeep ?? 'Deep sleep', 'min');
    add('lightMin', l?.sleepDetailStageLight ?? 'Light sleep', 'min');
    add('remMin', l?.sleepDetailStageRem ?? 'REM', 'min');
    add('awakeMin', l?.sleepDetailStageAwake ?? 'Awake', 'min');
    final p = P.of(context);
    final prior = previous;
    final strainLine = prior == null
        ? null
        : l?.whoopLastStrain(displayFixed(prior.strain, 1), date(prior.date)) ??
            'Last WHOOP strain: ${displayFixed(prior.strain, 1)} · ${date(prior.date)}';
    // One grouped card: the prior strain as a list row, the extra readings
    // behind a disclosure row — not a floating link and a bare tile.
    return Surface(
      elevation: 0,
      pad: const EdgeInsets.symmetric(horizontal: S.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (previous case final previous?)
            Pressable(
              onTap: () => onDay(previous.date),
              semanticLabel: strainLine,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: S.tap),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.x3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(strainLine!,
                            style: F.body.copyWith(color: p.ink)),
                      ),
                      HealthIcon(CupertinoIcons.chevron_forward,
                          size: 14, color: p.chevron),
                    ],
                  ),
                ),
              ),
            ),
          if (previous != null && rows.isNotEmpty)
            Divider(height: 1, color: p.line),
          if (rows.isNotEmpty)
            ExpansionTile(
              key: PageStorageKey('band-details-$day'),
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(l?.bandMoreMetrics ?? 'More daily readings',
                  style: F.body.copyWith(color: p.ink)),
              subtitle: Text(rows.take(2).map((row) => row.$1).join(' · '),
                  style: F.cap.copyWith(color: p.ink2)),
              children: [
                for (final (label, value, source) in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: S.x2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: F.body.copyWith(color: p.ink)),
                              Text(source, style: F.cap.copyWith(color: p.ink2)),
                            ],
                          ),
                        ),
                        Text(value, style: F.body.copyWith(color: p.ink2)),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

String _minutes(num v, AppLocalizations? l) => hm(v, l);

List<Widget> importedSleepRows(BuildContext context, Map<String,double> imported) {
  final l = AppLocalizations.of(context);
  final de = Localizations.localeOf(context).languageCode == 'de';
  return [
    const SizedBox(height: S.x3),
    for (final (field, name) in [
      ('performance', de ? 'Schlafleistung' : 'Sleep performance'),
      ('consistency', de ? 'Schlafbeständigkeit' : 'Sleep consistency'),
      ('effPct', l?.weekEfficiency ?? 'Sleep efficiency'),
    ])
      if (bandReading(field, null, imported) case final r?)
        Text('$name · ${r.value.round()} %'),
    for (final (field, name) in [
      ('sleepNeed', l?.weekSleepNeed ?? 'Sleep need'),
      ('sleepDebt', l?.wellnessSleepDebt ?? 'Sleep debt'),
      ('inBedMin', de ? 'Bettzeit' : 'Time in bed'),
      ('restorativeMin', de ? 'Tief + REM' : 'Deep + REM'),
      ('deepMin', l?.sleepDetailStageDeep ?? 'Deep sleep'),
      ('lightMin', l?.sleepDetailStageLight ?? 'Light sleep'),
      ('remMin', l?.sleepDetailStageRem ?? 'REM'),
    ])
      if (bandReading(field, null, imported) case final r?)
        Text('$name · ${_minutes(r.value, l)}'),
  ];
}

/// All readings in this sheet belong to the same calendar day. Return true
/// when the user asks for the original metric drill-down.
Future<bool?> showRestingHrSource(
  BuildContext context, {
  required String day,
  required int value,
  required String source,
  required int? whoopValue,
  required String? detailAction,
}) {
  final l = AppLocalizations.of(context) ??
      lookupAppLocalizations(const Locale('en'));
  final material = MaterialLocalizations.of(context);
  return showHealthSheet<bool>(
    context: context,
    isScrollControlled: bigText(context),
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.healthRowRestingHr, style: F.head),
            Text(material.formatFullDate(DateTime.parse(day)), style: F.cap),
            const SizedBox(height: S.x4),
            Text('$value bpm', style: F.n24),
            Text(source, style: F.body),
            if (whoopValue != null) ...[
              const SizedBox(height: S.x3),
              Text('$whoopValue bpm', style: F.n24),
              Text(l.investigateSourceImported('WHOOP'), style: F.body),
            ],
            if (detailAction != null)
              TextButton(onPressed: () => Navigator.pop(c, true),
                  child: Text(detailAction)),
            TextButton(onPressed: () => Navigator.pop(c),
                child: Text(material.closeButtonLabel)),
          ],
        ),
      ),
    ),
  );
}
