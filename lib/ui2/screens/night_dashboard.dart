import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/band_reading.dart';
import '../../data/day_label.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/decimal_text.dart';
import '../../models/metric.dart';
import '../../state/prefs.dart';
import '../ui2.dart';

/// Both Health and Today read the same RMSSD field, including its confidence.
Metric nightHrv(Object? raw) {
  if (raw is! Map || raw['rmssd'] is! num) return Metric.empty;
  return Metric.parse({...raw, 'value': raw['rmssd'], 'unit': 'ms'});
}

enum NightSignal { resting, hrv, resp, oxygen, temperature, stress }

typedef NightTile = ({
  NightSignal signal,
  String name,
  String reading,
  String note,
  IconData icon,
  Color color,
  String? detail,
  bool importRange,
});

/// Only use one day's readings. Temperature deviation and absolute temperature
/// deliberately have different captions. An optical dip index is never SpO2.
class NightDashboard {
  /// A WHOOP reading is compared exclusively with earlier WHOOP readings.
  /// The range is computed by OpenWhoop, never attributed to the export.
  static Map<String, UsualRange> importedRanges(
    Map<String, Map<String, double>> history,
    String day,
  ) {
    final prior = dayLabelBefore(day, 28);
    final current = history[day];
    if (prior == null || current == null) return const {};
    final days =
        history.keys
            .where((d) => d.compareTo(prior) >= 0 && d.compareTo(day) < 0)
            .toList()
          ..sort();
    final ranges = <String, UsualRange>{};
    for (final key in ['rhr', 'rmssd', 'resp', 'spo2', 'temperature']) {
      final reading = bandReading(key, null, current);
      if (reading == null || reading.value <= 0) continue;
      final values = <double>[];
      for (final date in days) {
        final v = bandReading(key, null, history[date])?.value;
        if (v != null && v > 0) values.add(v);
      }
      final range = UsualRange.priorTo(
        [...values, reading.value],
        nonNegative: true,
        ceiling: key == 'spo2' ? 100 : null,
      );
      if (range != null) ranges[key] = range;
    }
    return ranges;
  }

  final Map<String, dynamic> baselines;
  const NightDashboard({
    this.baselines = const {},
    this.hrv = Metric.empty,
    this.resp = Metric.empty,
    this.stress = Metric.empty,
    this.temperature = Metric.empty,
    this.deviationC,
    this.provisional = false,
  });
  final Metric hrv, resp, stress, temperature;
  final num? deviationC;
  final bool provisional;

  factory NightDashboard.fromToday(Map<String, dynamic> today) {
    final status = today['status'];
    if (status is Map &&
        (status['showing_prior_overnight'] == true ||
            (status['overnight_state'] != null &&
                status['overnight_state'] != 'ready') ||
            (status['overnight_day'] != null &&
                status['overnight_day'] != status['today_day']))) {
      return const NightDashboard();
    }
    final temp = today['skin_temp'];
    return NightDashboard(
      baselines: today['night_baselines'] is Map
          ? (today['night_baselines'] as Map).cast<String, dynamic>()
          : const {},
      hrv: nightHrv(today['hrv']),
      resp: Metric.parse(today['resp']),
      stress: Metric.parse(today['stress']),
      temperature: Metric.parse(temp),
      deviationC: temp is Map && temp['dev_c'] is num
          ? temp['dev_c'] as num
          : null,
      provisional: temp is Map && temp['provisional'] == true,
    );
  }

  List<NightTile> tiles(
    BuildContext context,
    Metric resting,
    Map<String, double> imported, {
    required bool fromExport,
    Map<String, UsualRange> importedRanges = const {},
  }) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final de = locale == 'de';
    final night = de ? 'Letzte Nacht' : 'Last night';
    final missing = de ? 'Keine Angabe' : 'No reading';
    num? usable(Metric m) =>
        !m.isEmpty && m.value?.isFinite == true && m.confidence.isFinite
        ? m.value
        : null;
    String number(num n, int digits) => displayFixed(n, digits, locale: locale);
    String rangeNote(
      String label,
      double value,
      UsualRange? range,
      int digits,
      String unit, {
      bool temperature = false,
    }) {
      if (range == null) return label;
      final delta = value - range.usual;
      return [
        label,
        usualWord(l, range.side(value)),
        usualRangeText(
          l,
          number(range.lo, digits),
          number(range.hi, digits),
          unit,
        ),
        if (temperature)
          '${de ? "Abweichung vom Median" : "Change from median"} · ${delta >= .05 ? "+" : ""}${number(delta.abs() < .05 ? 0 : delta, 1)} °C',
      ].join(' · ');
    }

    NightTile vital(
      NightSignal signal,
      String key,
      Metric metric,
      String label,
      String unit,
      int digits,
      IconData icon,
      Color color,
      String detail, {
      bool importedOnly = false,
    }) {
      final local = usable(metric);
      final v = bandReading(
        key,
        local != null && local > 0 ? local : null,
        imported,
        localFromWhoop:
            fromExport || metric.inputsUsed.contains('whoop_export'),
      );
      final valid = v != null && v.value > 0;
      return (
        signal: signal,
        importRange: valid && v.whoop && importedRanges.containsKey(key),
        name: label,
        icon: icon,
        color: color,
        reading: valid ? '${number(v.value, digits)} $unit' : '—',
        note: !valid
            ? missing
            : v.whoop
            ? rangeNote(
                'WHOOP · Import',
                v.value,
                importedRanges[key],
                digits,
                unit,
              )
            : rangeNote(
                night,
                v.value,
                usualRangeFor(detail, const [], baselines),
                digits,
                unit,
              ),
        detail: valid && !v.whoop && !importedOnly ? detail : null,
      );
    }

    final temp = usable(temperature);
    final delta = deviationC;
    final inC = delta != null && delta.isFinite;
    final absolute = bandReading('temperature', null, imported)?.value;
    final score = usable(stress);
    return [
      vital(
        NightSignal.resting,
        'rhr',
        resting,
        l?.healthRowRestingHr ?? 'Resting HR',
        'bpm',
        0,
        LucideIcons.heart,
        C.red,
        'resting_hr',
      ),
      vital(
        NightSignal.hrv,
        'rmssd',
        hrv,
        l?.healthRowHrv ?? 'HRV',
        'ms',
        0,
        LucideIcons.activity,
        C.green,
        'hrv',
      ),
      vital(
        NightSignal.resp,
        'resp',
        resp,
        l?.healthRowRespRate ?? 'Respiratory rate',
        '/min',
        1,
        LucideIcons.wind,
        C.teal,
        'resp_rate',
      ),
      vital(
        NightSignal.oxygen,
        'spo2',
        Metric.empty,
        'SpO₂',
        '%',
        1,
        LucideIcons.droplet,
        C.blue,
        'spo2',
        importedOnly: true,
      ),
      (
        signal: NightSignal.temperature,
        importRange:
            temp == null &&
            absolute != null &&
            importedRanges.containsKey('temperature'),
        icon: LucideIcons.thermometer,
        color: C.orange,
        name: l?.healthRowSkinTemp ?? 'Skin temperature',
        reading: temp != null
            ? (inC ? '${number(delta, 1)} °C' : '${number(temp, 1)} σ')
            : absolute != null && absolute > 0
            ? '${number(absolute, 1)} °C'
            : '—',
        note: temp != null
            ? [
                de ? 'Abweichung' : 'Deviation',
                if (provisional) de ? 'vorläufig' : 'provisional',
              ].join(' · ')
            : absolute != null && absolute > 0
            ? rangeNote(
                'WHOOP · Import',
                absolute,
                importedRanges['temperature'],
                1,
                '°C',
                temperature: true,
              )
            : missing,
        detail: temp == null ? null : 'skin_temp',
      ),
      (
        signal: NightSignal.stress,
        importRange: false,
        icon: LucideIcons.brain,
        color: C.purple,
        name: de ? 'Nachtstress' : 'Overnight stress',
        reading: score != null && score >= 0 && score <= 100
            ? '${score.round()} / 100'
            : '—',
        note: score == null || score < 0 || score > 100
            ? missing
            : de
            ? 'Schätzung aus Schlagabständen'
            : 'Estimate from beat intervals',
        detail: score != null && score >= 0 && score <= 100 ? 'stress' : null,
      ),
    ];
  }
}

final _pinRevision = ValueNotifier<int>(0);
Listenable get nightPinChanges => _pinRevision;

const _pinKey = 'home.night.pinned.v1';
Set<NightSignal> pinnedNightSignals() {
  final names = Prefs.getString(_pinKey, 'hrv').split(',');
  return {
    for (final name in names)
      for (final signal in NightSignal.values)
        if (signal != NightSignal.resting && signal.name == name) signal,
  };
}

String monitorTitle(BuildContext c) =>
    Localizations.localeOf(c).languageCode == 'de'
    ? 'Gesundheitsmonitor'
    : 'Health monitor';

Future<Set<NightSignal>?> editNightSignals(
  BuildContext context,
  List<NightTile> tiles,
  Set<NightSignal> current,
) async {
  final draft = {...current};
  final de = Localizations.localeOf(context).languageCode == 'de';
  final selected = await showHealthSheet<Set<NightSignal>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: sheetMotion(context),
    builder: (s) => StatefulBuilder(
      builder: (c, redraw) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(monitorTitle(c), style: F.head.copyWith(color: p.ink)),
                const SizedBox(height: S.x2),
                Text(
                  de
                      ? 'Wähle die Werte für Heute. Die Reihenfolge folgt deiner Auswahl. Der Ruhepuls ist fest angeheftet.'
                      : 'Choose readings for Today. Readings appear in selection order. Resting heart rate is pinned.',
                  style: F.subhead.copyWith(color: p.ink2),
                ),
                if (tiles.any((t) => t.importRange))
                  Text(
                    de
                        ? 'OpenWhoop vergleicht importierte Werte mit mindestens 14 Messungen der vorherigen 28 Tage aus WHOOP.'
                        : 'OpenWhoop compares imported readings with at least 14 WHOOP readings from the preceding 28 days.',
                    style: F.cap.copyWith(color: p.ink2),
                  ),
                const SizedBox(height: S.x3),
                Surface(
                  pad: const EdgeInsets.symmetric(horizontal: S.x3),
                  child: Column(
                    children: [
                      for (final (index, tile) in tiles.indexed) ...[
                        if (index > 0) Divider(color: p.line, height: 1),
                        Builder(
                          builder: (c) {
                            final fixed = tile.signal == NightSignal.resting;
                            final active = fixed || draft.contains(tile.signal);
                            final row = Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: S.x3,
                              ),
                              child: Row(
                                children: [
                                  HealthIcon(tile.icon, color: p.ink),
                                  const SizedBox(width: S.x3),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tile.name,
                                          style: F.body.copyWith(color: p.ink),
                                        ),
                                        Text(
                                          tile.reading,
                                          style: F.head.copyWith(color: p.ink),
                                        ),
                                        Text(
                                          tile.note,
                                          style: F.cap.copyWith(color: p.ink2),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!fixed)
                                    HealthIcon(
                                      active
                                          ? LucideIcons.circleCheck
                                          : LucideIcons.circle,
                                      color: active ? p.on(C.blue) : p.ink3,
                                    ),
                                ],
                              ),
                            );
                            if (fixed) return row;
                            return Semantics(
                              toggled: active,
                              child: Pressable(
                                semanticLabel: [
                                  tile.name,
                                  tile.reading,
                                  tile.note,
                                ].join(', '),
                                onTap: () => redraw(() {
                                  if (!draft.remove(tile.signal)) {
                                    draft.add(tile.signal);
                                  }
                                }),
                                child: ExcludeSemantics(child: row),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: S.x3),
                FilledButton(
                  onPressed: () => Navigator.pop(c, draft),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, S.tap),
                  ),
                  child: Text(de ? 'Übernehmen' : 'Apply'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, S.tap),
                  ),
                  child: Text(de ? 'Abbrechen' : 'Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (selected != null) {
    Prefs.setString(_pinKey, selected.map((e) => e.name).join(','));
    _pinRevision.value++;
  }
  return selected;
}
