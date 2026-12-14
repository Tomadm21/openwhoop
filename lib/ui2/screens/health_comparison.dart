import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Divider, MaterialLocalizations;
import 'package:provider/provider.dart';

import '../../data/day_label.dart';
import '../../data/local_repository.dart';
import '../../l10n/decimal_text.dart';
import '../../state/app_state.dart';
import '../../state/prefs.dart';
import '../ui2.dart';
import 'home_screen.dart' show denseDays, pointsOf;

enum CompareMeasure {
  age('ref_whoop_age', 'WHOOP Age · Eintrag', 'WHOOP Age · logged', '', 150),
  pace('ref_whoop_pace', 'Alterungstempo · Eintrag', 'Pace of aging · logged', '×', 100),
  lean('ref_lean_kg', 'Magermasse · Eintrag', 'Lean mass · logged', 'kg', 400),
  dayAverage('day_mean_hr', 'Ø Tagespuls', 'Average daily HR', 'bpm', 250),
  strengthTime('strength_minutes', 'Krafttraining', 'Strength training', 'min', 1500),
  zonesAll('zone_total', 'Zonen 1–5', 'Zones 1–5', 'min', 1500),
  zonesLow('zone_easy', 'Zonen 1–3', 'Zones 1–3', 'min', 1500),
  zonesHigh('zone_hard', 'Zonen 4–5', 'Zones 4–5', 'min', 1500),
  zone1('zone_1', 'Zone 1', 'Zone 1', 'min', 1500),
  zone2('zone_2', 'Zone 2', 'Zone 2', 'min', 1500),
  zone3('zone_3', 'Zone 3', 'Zone 3', 'min', 1500),
  zone4('zone_4', 'Zone 4', 'Zone 4', 'min', 1500),
  zone5('zone_5', 'Zone 5', 'Zone 5', 'min', 1500),
  weight('weight_trend_kg', 'Gewichtstrend', 'Weight trend', 'kg', 400),
  whoopPerformance('whoop_performance', 'WHOOP · Schlafleistung', 'WHOOP · Sleep performance', '%', 100),
  whoopDebt('whoop_sleepDebt', 'WHOOP · Schlafdefizit', 'WHOOP · Sleep debt', 'min', 1440),
  whoopConsistency('whoop_consistency', 'WHOOP · Schlafbeständigkeit', 'WHOOP · Sleep consistency', '%', 100),
  whoopBed('whoop_inBedMin', 'WHOOP · Bettzeit', 'WHOOP · Time in bed', 'min', 1440),
  whoopRest('whoop_restorativeMin', 'WHOOP · Tief + REM', 'WHOOP · Deep + REM', 'min', 1440),
  whoopShare('whoop_restorativePct', 'WHOOP · Anteil Tief + REM', 'WHOOP · Deep + REM share', '%', 100),
  whoopAverage('whoop_cycleAvgHr', 'WHOOP · Ø Zykluspuls', 'WHOOP · Cycle average HR', 'bpm', 250),
  whoopMax('whoop_cycleMaxHr', 'WHOOP · Max. Zykluspuls', 'WHOOP · Cycle max HR', 'bpm', 250),
  whoopNeed('whoop_sleepNeed', 'WHOOP · Schlafbedarf', 'WHOOP · Sleep need', 'min', 1440),
  whoopRecovery('whoop_recovery', 'WHOOP · Erholung', 'WHOOP · Recovery', '%', 100),
  whoopStrain('whoop_strain', 'WHOOP · Belastung', 'WHOOP · Strain', '/21', 21),

  recovery('recovery', 'Erholung', 'Recovery', '/100', 100),
  strain('strain', 'Belastung', 'Strain', '/21', 21),
  sleep('sleep', 'Schlaf', 'Sleep', 'min', 1500),
  resting('resting_hr', 'Ruhepuls', 'Resting HR', 'bpm', null),
  hrv('hrv', 'HRV', 'HRV', 'ms', null),
  steps('steps', 'Schritte', 'Steps', '', null),
  efficiency('efficiency', 'Schlafeffizienz', 'Sleep efficiency', '%', 100),
  deep('deep', 'Tiefschlaf', 'Deep sleep', 'min', 1500),
  rem('rem', 'REM-Schlaf', 'REM sleep', 'min', 1500),
  light('light', 'Leichtschlaf', 'Light sleep', 'min', 1500),
  resp('resp_rate', 'Atemfrequenz', 'Respiratory rate', '/min', null),
  stress('stress', 'Nachtstress', 'Night stress', '/100', 100),
  need('sleep_need_min', 'Schlafbedarf', 'Sleep need', 'min', 1500),
  naps('nap_min', 'Nickerchen', 'Naps', 'min', 1500),
  awakenings('awakenings', 'Aufwachphasen', 'Awakenings', '', null),
  longest(
    'longest_sleep_min',
    'Längste Schlafphase ohne Unterbrechung',
    'Longest uninterrupted sleep',
    'min',
    1500,
  ),
  latency('sol_min', 'Einschlafdauer', 'Sleep latency', 'min', 1500),
  gaps(
    'unobserved_min',
    'Messlücken im Schlaf',
    'Gaps during sleep',
    'min',
    1500,
  ),
  wear('wear', 'Tragedauer', 'Wear time', 'min', 1500),
  active('active_min', 'Aktive Minuten', 'Active minutes', 'min', 1500),
  peak(
    'hr_ceiling_bpm',
    'Beobachtete Pulsobergrenze',
    'Observed HR ceiling',
    'bpm',
    null,
  ),
  regularity(
    'sleep_pair_sri',
    'Schlafregelmäßigkeit',
    'Sleep regularity',
    'SRI',
    100,
  ),
  window('sleep_window_min', 'Schlaffenster', 'Sleep window', 'min', 1500),
  workoutHr(
    'workout_avg_hr',
    'Ø Trainingspuls',
    'Average workout HR',
    'bpm',
    null,
  ),
  vo2(
    'vo2max_estimate',
    'VO₂max (geschätzt)',
    'VO₂max (estimated)',
    'ml/kg/min',
    null,
  ),
  intake('food_kcal', 'Energieaufnahme', 'Energy intake', 'kcal', null),
  protein('food_protein_g', 'Eiweiß', 'Protein', 'g', null),
  carbs('food_carbs_g', 'Kohlenhydrate', 'Carbohydrates', 'g', null),
  fat('food_fat_g', 'Fett', 'Fat', 'g', null),
  fibre('food_fibre_g', 'Ballaststoffe', 'Fibre', 'g', null),
  water('water_ml', 'Wasser', 'Water', 'ml', null),
  energy(
    'calories_total',
    'Energieverbrauch (geschätzt)',
    'Energy expenditure (estimated)',
    'kcal',
    null,
  );

  const CompareMeasure(this.key, this.de, this.en, this.unit, this.limit);
  final String key, de, en, unit;
  final int? limit;
  int get decimals => switch (this) {
    pace => 2,
    age || lean || weight || strain || resp || vo2 || whoopStrain || whoopShare => 1,
    _ => 0,
  };
  String title(bool german) => german ? de : en;
  String? detail(bool de) => switch (this) {
    age || pace || lean => de
        ? 'Manuell übertragene Werte aus Gesundheit → Langzeitgesundheit → Langzeitwerte.'
        : 'Manually entered in Health → Long-term health → Long-term readings.',
    _ when key.startsWith('zone_') => de
        ? 'Tagesminuten mit den damaligen Pulsgrenzen. Diese können geschätzt sein. Nur vollständige Zonendaten.'
        : 'Daily minutes using the zone boundaries at the time, which may be estimated. Complete splits only.',
    strengthTime => de
        ? 'Protokollierte Minuten abgeschlossener Krafttrainings am Starttag. Private Einheiten sind ausgeblendet.'
        : 'Recorded minutes of completed strength workouts on their start day. Private sessions are excluded.',
    weight => de
        ? 'Geglätteter Verlauf aus Journal und Waage. Tage ohne Messwert bleiben frei.'
        : 'Smoothed journal and scale trend. Days without readings stay empty.',
    whoopShare || whoopRest => de
        ? 'Tief- und REM-Schlaf derselben Nacht im WHOOP-Import. Der Anteil bezieht sich auf die Schlafdauer.'
        : 'Deep and REM sleep from one night in the WHOOP export. Share refers to time asleep.',
    _ when key.startsWith('whoop_') => de
        ? 'Originalwert aus deinem WHOOP-Import. Ohne passenden Export bleibt der Wert offen.'
        : 'Original value from your WHOOP export. Empty without a matching import.',
    intake || protein || carbs || fat || fibre =>
      de
          ? 'Nur abgeschlossene Tage mit Eintrag ab 17 Uhr und vollständigen Angaben zu Kalorien und diesem Wert.'
          : 'Past days only, with an entry at or after 5 pm and complete calories and nutrient values.',
    water =>
      de
          ? 'Im Journal eingetragene Trinkmenge.'
          : 'Water logged in the journal.',
    regularity =>
      de
          ? 'Vergleich mit der Vornacht auf der SRI-Skala von −100 bis 100. Nur für ausreichend erfasste Nachtpaare.'
          : 'Compared with the previous night on the −100 to 100 SRI scale. Only sufficiently observed pairs are included.',
    window =>
      de
          ? 'Vom Einschlafen bis zum Aufwachen, inklusive Wachphasen.'
          : 'Sleep onset to waking, including awake periods.',
    workoutHr || vo2 =>
      de
          ? 'Letzte abgeschlossene, nicht private Einheit mit diesem Wert pro Starttag.'
          : 'Last completed, non-private session with this value per start day.',
    _ => null,
  };

  bool valid(double v) =>
      v.isFinite &&
      v >= (this == regularity || this == pace ? -100 : 0) &&
      (limit == null || v <= limit!) &&
      (v != 0 ||
          !const {
            age, lean, dayAverage, weight, whoopAverage, whoopMax, whoopBed, whoopNeed,
            resting,
            resp,
            hrv,
            need,
            energy,
            peak,
            vo2,
            workoutHr,
            window,
          }.contains(this));
}

/// Single selection applies immediately. Multiple selection keeps the order
/// of taps and writes only when the user confirms the complete draft.
Future<List<CompareMeasure>?> chooseMeasures(
  BuildContext context,
  List<CompareMeasure> current, {
  Future<bool> Function(List<CompareMeasure>)? apply,
}) {
  final draft = [...current];
  final multiple = apply != null;
  final de = Localizations.localeOf(context).languageCode == 'de';
  final groups = [
    (
      de ? 'Körper & Erholung' : 'Body & recovery',
      const [
        CompareMeasure.recovery,
        CompareMeasure.resting,
        CompareMeasure.hrv,
        CompareMeasure.resp,
        CompareMeasure.stress,
        CompareMeasure.peak,
        CompareMeasure.wear,
        CompareMeasure.weight,
        CompareMeasure.age, CompareMeasure.pace, CompareMeasure.lean,
      ],
    ),
    (
      de ? 'Aktivität' : 'Activity',
      const [
        CompareMeasure.strain,
        CompareMeasure.steps,
        CompareMeasure.active,
        CompareMeasure.energy,
        CompareMeasure.dayAverage,
        CompareMeasure.strengthTime,
        CompareMeasure.zonesAll,
        CompareMeasure.zonesLow,
        CompareMeasure.zonesHigh,
        CompareMeasure.zone1,
        CompareMeasure.zone2,
        CompareMeasure.zone3,
        CompareMeasure.zone4,
        CompareMeasure.zone5,
        CompareMeasure.workoutHr,
        CompareMeasure.vo2,
      ],
    ),
    (
      de ? 'Ernährung' : 'Nutrition',
      const [
        CompareMeasure.intake,
        CompareMeasure.protein,
        CompareMeasure.carbs,
        CompareMeasure.fat,
        CompareMeasure.fibre,
        CompareMeasure.water,
      ],
    ),
    (
      de ? 'Schlaf' : 'Sleep',
      const [
        CompareMeasure.sleep,
        CompareMeasure.need,
        CompareMeasure.window,
        CompareMeasure.regularity,
        CompareMeasure.efficiency,
        CompareMeasure.deep,
        CompareMeasure.rem,
        CompareMeasure.light,
        CompareMeasure.naps,
        CompareMeasure.awakenings,
        CompareMeasure.longest,
        CompareMeasure.latency,
        CompareMeasure.gaps,
      ],
    ),
    (
      de ? 'WHOOP-Import' : 'WHOOP export',
      const [
        CompareMeasure.whoopPerformance,
        CompareMeasure.whoopDebt,
        CompareMeasure.whoopConsistency,
        CompareMeasure.whoopBed,
        CompareMeasure.whoopRest,
        CompareMeasure.whoopShare,
        CompareMeasure.whoopAverage,
        CompareMeasure.whoopMax,
        CompareMeasure.whoopNeed,
        CompareMeasure.whoopRecovery,
        CompareMeasure.whoopStrain,
      ],
    ),
  ];
  assert(
    groups.expand((e) => e.$2).toSet().length == CompareMeasure.values.length,
  );
  String normalize(String s) => s.trim().toLowerCase().replaceAll('₂', '2');
  var query = '';
  var busy = false, failed = false;
  return showHealthSheet<List<CompareMeasure>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: P.of(context).bg,
    builder: (_) => StatefulBuilder(
      builder: (c, redraw) {
        final p = P.of(c);
        final matches = [
          for (final (name, all) in groups)
            (
              name,
              all
                  .where(
                    (m) =>
                        normalize('${m.de} ${m.en} ${m.unit}').contains(query),
                  )
                  .toList(),
            ),
        ]..removeWhere((group) => group.$2.isEmpty);
        Widget row(CompareMeasure m) {
          final index = draft.indexOf(m);
          final selected = index >= 0;
          return Semantics(
            selected: selected,
            child: Pressable(
              key: ValueKey('${multiple ? "history" : "measure"}-${m.key}'),
              onTap: busy
                  ? null
                  : () {
                      if (!multiple) {
                        Navigator.pop(c, [m]);
                        return;
                      }
                      redraw(() {
                        if (!draft.remove(m)) draft.add(m);
                      });
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: S.x3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        m.title(de),
                        style: F.body.copyWith(color: p.ink),
                      ),
                    ),
                    const SizedBox(width: S.x2),
                    if (multiple && selected)
                      Text(
                        '${index + 1} ',
                        style: F.head.copyWith(color: p.on(C.blue)),
                      ),
                    if (multiple || selected)
                      Icon(
                        multiple
                            ? (selected
                                  ? CupertinoIcons.check_mark_circled_solid
                                  : CupertinoIcons.circle)
                            : CupertinoIcons.check_mark,
                        color: selected ? p.on(C.blue) : p.ink3,
                        size: 22,
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              S.x4,
              0,
              S.x4,
              MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final compact = bounds.maxHeight < 420;
                final search = CupertinoSearchTextField(
                  key: const ValueKey('measure-search'),
                  placeholder: de ? 'Wert suchen' : 'Search metrics',
                  style: F.body.copyWith(color: p.ink),
                  padding: const EdgeInsets.symmetric(
                    horizontal: S.x2,
                    vertical: S.x3,
                  ),
                  onChanged: (v) => redraw(() => query = normalize(v)),
                );
                final close = toolbarButton(
                  c,
                  label: de ? 'Abbrechen' : 'Cancel',
                  symbol: 'xmark',
                  onTap: () => Navigator.pop(c),
                  fallback: Icon(CupertinoIcons.xmark, size: 18, color: p.ink),
                );
                final header = [
                  if (!compact)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            multiple
                                ? (de ? 'Werte auswählen' : 'Select metrics')
                                : (de ? 'Wert auswählen' : 'Choose metric'),
                            style: (bigText(c) ? F.head : F.t2).copyWith(
                              color: p.ink,
                            ),
                          ),
                        ),
                        if (bigText(c)) ...[
                          const SizedBox(width: S.x2),
                          if (!busy) close,
                        ] else
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: busy ? null : () => Navigator.pop(c),
                            child: Text(
                              de ? 'Abbrechen' : 'Cancel',
                              style: F.subhead.copyWith(color: p.on(C.blue)),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: S.x2),
                  Row(
                    children: [
                      Expanded(child: search),
                      if (compact && !busy) ...[
                        const SizedBox(width: S.x2),
                        close,
                      ],
                    ],
                  ),
                ];
                final footer = [
                  if (failed)
                    Text(
                      de ? 'Speichern fehlgeschlagen' : 'Could not save',
                      style: F.body.copyWith(color: p.on(C.red)),
                    ),
                  if (multiple) ...[
                    const SizedBox(height: S.x3),
                    BigButton(
                      de ? 'Übernehmen' : 'Apply',
                      busy: busy,
                      onTap: busy || draft.isEmpty
                          ? null
                          : () async {
                              redraw(() => busy = true);
                              var ok = false;
                              try {
                                ok = await apply(List.unmodifiable(draft));
                              } catch (_) {
                                ok = false;
                              }
                              if (!c.mounted) return;
                              if (ok) {
                                Navigator.pop(c, draft);
                              } else {
                                redraw(() {
                                  busy = false;
                                  failed = true;
                                });
                              }
                            },
                    ),
                  ],
                  const SizedBox(height: S.x2),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...header,
                    Expanded(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (multiple)
                              Padding(
                                padding: const EdgeInsets.only(top: S.x2),
                                child: Text(
                                  de
                                      ? 'Die Reihenfolge folgt deiner Auswahl.'
                                      : 'Metrics appear in selection order.',
                                  style: F.cap.copyWith(color: p.ink2),
                                ),
                              ),
                            if (matches.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: S.x6,
                                ),
                                child: Text(
                                  de ? 'Keine passenden Werte' : 'No matches',
                                  style: F.body.copyWith(color: p.ink2),
                                ),
                              ),
                            for (final (name, items) in matches)
                              Section(
                                name,
                                Surface(
                                  pad: const EdgeInsets.symmetric(
                                    horizontal: S.x4,
                                  ),
                                  child: Column(
                                    children: [
                                      for (final (i, m) in items.indexed) ...[
                                        if (i > 0)
                                          Divider(color: p.line, height: 1),
                                        row(m),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            if (compact) ...footer,
                          ],
                        ),
                      ),
                    ),
                    if (!compact) ...footer,
                  ],
                );
              },
            ),
          ),
        );
      },
    ),
  );
}

typedef MeasurePair = (CompareMeasure, CompareMeasure);
const _pref = 'home.comparison.v1';
MeasurePair chosenPair() {
  try {
    final parts = Prefs.getString(_pref, '').split(',');
    if (parts.length == 2 && parts.first != parts.last) {
      CompareMeasure? parse(String s) =>
          CompareMeasure.values.where((e) => e.key == s).firstOrNull;
      final a = parse(parts.first), b = parse(parts.last);
      if (a != null && b != null) return (a, b);
    }
  } on TypeError {
    // Older or incompatible preferences have no bearing on the readings.
  }
  return (CompareMeasure.recovery, CompareMeasure.strain);
}

typedef CompareSeries = ({List<double?> values, Set<int> breaks});
CompareSeries compareDays(
  CompareMeasure metric,
  Map<String, dynamic> chart,
  DateTime through,
  int count,
) {
  final points = chart['points'];
  final changes = chart['algo_breaks'];
  bool time(Object? t) =>
      t is num && t.isFinite && t >= 0 && t <= 8640000000000;
  final filtered = pointsOf({
    'points': [
      if (points is List)
        for (final point in points)
          if (point is Map &&
              time(point['t']) &&
              point['v'] is num &&
              metric.valid((point['v'] as num).toDouble()))
            point,
    ],
  });
  final breaks = <int>{};
  if (changes is List) {
    for (final item in changes) {
      if (item is! Map || !time(item['t'])) continue;
      final d = DateTime.fromMillisecondsSinceEpoch(
        (item['t'] as num).round() * 1000,
      );
      final index = count - 1 - calendarDaysBetween(d, through);
      if (index > 0 && index < count) breaks.add(index);
    }
  }
  return (values: denseDays(filtered, count, asOf: through), breaks: breaks);
}

Future<void> showHealthComparison(
  BuildContext c, {
  CompareMeasure? first,
  MeasurePair? preset,
}) {
  assert(first == null || preset == null);
  assert(preset == null || preset.$1 != preset.$2);
  final repo = c.read<AppState>().repo;
  return Navigator.of(c).push(
    CupertinoPageRoute<void>(builder: (_) => _Comparison(repo, first, preset)),
  );
}

class _Comparison extends StatefulWidget {
  const _Comparison(this.repo, this.first, this.preset);
  final MeasurePair? preset;
  final CompareMeasure? first;
  final LocalRepository? repo;
  @override
  State<_Comparison> createState() => _ComparisonState();
}

class _ComparisonState extends State<_Comparison> {
  late MeasurePair pair = chosenPair();
  final cache = <CompareMeasure, Map<String, dynamic>>{};
  final failed = <CompareMeasure>{};
  final pending = <CompareMeasure>{};
  final today = DateTime.now();
  int length = 30;
  int behind = 0;
  bool saving = false, saveError = false;
  bool get de => Localizations.localeOf(context).languageCode == 'de';
  DateTime day(int ago) => DateTime(today.year, today.month, today.day - ago);
  String date(int ago) =>
      MaterialLocalizations.of(context).formatShortDate(day(ago));
  @override
  void initState() {
    super.initState();
    // A quick comparison does not overwrite the saved pair until edited.
    if (widget.preset case final initial?) {
      pair = initial;
      behind = 1;
    } else if (widget.first case final metric?) {
      pair = (metric, metric == pair.$2 ? pair.$1 : pair.$2);
    }
    load(pair.$1);
    load(pair.$2);
  }

  Future<void> load(CompareMeasure metric) async {
    if (cache.containsKey(metric) || !pending.add(metric)) return;
    failed.remove(metric);
    try {
      final repo = widget.repo;
      if (repo == null) throw StateError('Unavailable');
      cache[metric] = await repo.getChart(metric.key);
    } catch (_) {
      failed.add(metric);
    } finally {
      pending.remove(metric);
      if (mounted) setState(() {});
    }
  }

  Future<void> select(bool first) async {
    final old = first ? pair.$1 : pair.$2;
    final selection = await chooseMeasures(context, [old]);
    final pick = selection?.single;
    if (pick == null || pick == old || !mounted) return;
    final other = first ? pair.$2 : pair.$1;
    final next = pick == other
        ? (pair.$2, pair.$1)
        : first
        ? (pick, other)
        : (other, pick);
    setState(() {
      saving = true;
      saveError = false;
      pair = next;
    });
    load(pick);
    var ok = false;
    try {
      ok = await Prefs.setStringAcked(_pref, '${next.$1.key},${next.$2.key}');
    } catch (_) {
      ok = false;
    } finally {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = !ok;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    const periods = [7, 30, 90];
    final selected = length - 1 - behind;
    final frac = selected / (length - 1);
    Widget lane(CompareMeasure m, bool first) {
      final accent = first ? p.on(C.blue) : p.ink;
      final raw = cache[m];
      final series = compareDays(m, raw ?? const {}, today, length);
      final values = series.values;
      final present = values.whereType<double>();
      final axis = AxisSpec.of(present, format: axisFixedOrInt);
      final count = present.length;
      String value(double? v) => v == null
          ? '—'
          : '${displayFixed(v, m.decimals, locale: de ? "de" : "en")} ${m.unit}'
                .trim();
      int slot(double x) => (x * (length - 1)).round().clamp(0, length - 1);
      return Surface(
        elevation: 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pressable(
              key: ValueKey('compare-${first ? "first" : "second"}'),
              onTap: saving ? null : () => select(first),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      m.title(de),
                      style: F.head.copyWith(color: p.ink),
                    ),
                  ),
                  const SizedBox(width: S.x1),
                  Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 16,
                    color: p.on(C.blue),
                  ),
                ],
              ),
            ),
            if (m.detail(de) case final detail?)
              Text(detail, style: F.cap.copyWith(color: p.ink2)),
            if (failed.contains(m))
              CupertinoButton(
                onPressed: () {
                  setState(() {
                    failed.remove(m);
                  });
                  load(m);
                },
                child: Text(
                  de
                      ? 'Laden fehlgeschlagen · Erneut versuchen'
                      : 'Load failed · Retry',
                ),
              )
            else if (raw == null)
              const CupertinoActivityIndicator()
            else ...[
              Text(value(values[selected]), style: F.t1.copyWith(color: p.ink)),
              if (axis == null)
                Text(
                  de ? 'Keine Werte im Zeitraum' : 'No readings in this period',
                  style: F.body.copyWith(color: p.ink2),
                )
              else ...[
                const SizedBox(height: S.x2),
                Scrubber(
                  value: frac,
                  step: 1 / (length - 1),
                  label: m.title(de),
                  describe: (x) =>
                      '${date(length - 1 - slot(x))}, ${value(values[slot(x)])}',
                  onChanged: (x) => setState(() {
                    behind = length - 1 - slot(x);
                  }),
                  child: SizedBox(
                    height: 92,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: LineChart(
                        values,
                        accent,
                        axis: axis,
                        fill: false,
                        selectedX: frac,
                        breakBefore: series.breaks,
                        dots: length == 7,
                        markGaps: true,
                      ),
                    ),
                  ),
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: S.x2,
                  children: [
                    Text(
                      date(length - 1),
                      style: F.cap.copyWith(color: p.ink3),
                    ),
                    Text(date(0), style: F.cap.copyWith(color: p.ink3)),
                  ],
                ),
                const SizedBox(height: S.x2),
                Text(
                  '${de ? "Spanne" : "Range"} ${value(present.reduce((a, b) => a < b ? a : b))} – ${value(present.reduce((a, b) => a > b ? a : b))}',
                  style: F.cap.copyWith(color: p.ink2),
                ),
                Text(
                  de
                      ? '$count von $length Tagen mit Daten'
                      : '$count of $length days with data',
                  style: F.cap.copyWith(color: p.ink2),
                ),
                if (series.breaks.isNotEmpty)
                  Text(
                    de
                        ? 'Berechnung im Zeitraum geändert'
                        : 'Calculation changed within this period',
                    style: F.cap.copyWith(color: p.ink2),
                  ),
              ],
            ],
          ],
        ),
      );
    }

    return appleSubPage(context, de ? 'Werte vergleichen' : 'Compare metrics', [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SubTabs(
            [for (final n in periods) de ? '$n Tage' : '$n days'],
            periods.indexOf(length),
            (i) => setState(() {
              length = periods[i];
              behind = behind.clamp(0, length - 1);
            }),
          ),
          Row(
            children: [
              CupertinoButton(
                onPressed: behind < length - 1
                    ? () => setState(() {
                        behind++;
                      })
                    : null,
                child: Icon(
                  CupertinoIcons.chevron_back,
                  semanticLabel: de ? 'Vorheriger Tag' : 'Previous day',
                ),
              ),
              Expanded(
                child: Text(
                  date(behind),
                  textAlign: TextAlign.center,
                  style: F.head.copyWith(color: p.ink),
                ),
              ),
              CupertinoButton(
                onPressed: behind > 0
                    ? () => setState(() {
                        behind--;
                      })
                    : null,
                child: Icon(
                  CupertinoIcons.chevron_forward,
                  semanticLabel: de ? 'Nächster Tag' : 'Next day',
                ),
              ),
            ],
          ),
          if (saveError)
            Text(
              de
                  ? 'Auswahl konnte nicht gespeichert werden.'
                  : 'Selection could not be saved.',
              style: F.body.copyWith(color: p.on(C.red)),
            ),
          lane(pair.$1, true),
          const SizedBox(height: S.x3),
          lane(pair.$2, false),
          const SizedBox(height: S.x3),
          Text(
            de
                ? 'Lokale Tageswerte mit getrennten Skalen. Tippe auf einen Namen, um den Wert zu wechseln. Ziehe über eine Kurve, um beide am selben Tag zu lesen.'
                : 'Local daily readings on separate scales. Tap a name to change the metric. Drag on either chart to read both on the same day.',
            style: F.cap.copyWith(color: p.ink2),
          ),
        ],
      ),
    ], allowTitleWrap: true);
  }
}
