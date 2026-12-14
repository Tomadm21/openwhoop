import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Divider, MaterialLocalizations;
import 'package:provider/provider.dart';

import '../../data/day_label.dart';
import '../../data/local_repository.dart';
import '../../l10n/decimal_text.dart';
import '../../state/app_state.dart';
import '../../state/prefs.dart';
import '../ui2.dart';
import 'health_comparison.dart';
import 'healthspan_entry.dart';
import 'phenotypic_age_screen.dart';

part 'healthspan_trends.dart';

/// Descriptive history of published readings. No age or rate of ageing is
/// inferred. Do not compare across algorithm breaks, or call a partial week
/// a full seven-day average.
typedef WeekSample = ({double? mean, int count, bool changed});

WeekSample sampleWeek(CompareSeries series, int weeksAgo) {
  final end = series.values.length - 7 * weeksAgo;
  if (end < 7 || end > series.values.length) throw RangeError.value(weeksAgo);
  final start = end - 7;
  final measured = series.values
      .getRange(start, end)
      .whereType<double>()
      .where((n) => n.isFinite);
  final changed = series.breaks.any((i) => i > start && i < end);
  final count = measured.length;
  return (
    mean: count == 0 || changed
        ? null
        : measured.reduce((a, b) => a + b) / count,
    count: count,
    changed: changed,
  );
}

double? weekChange(CompareSeries series, int weeksAgo) {
  final boundary = series.values.length - 7 * (weeksAgo + 1);
  if (boundary < 7 || series.breaks.contains(boundary)) return null;
  final current = sampleWeek(series, weeksAgo);
  final prior = sampleWeek(series, weeksAgo + 1);
  if (current.count != 7 ||
      prior.count != 7 ||
      current.mean == null ||
      prior.mean == null) {
    return null;
  }
  return current.mean! - prior.mean!;
}

const _key = 'health.weekly_metrics.v1';
List<CompareMeasure> historyMetrics() {
  const initial = [
    CompareMeasure.steps,
    CompareMeasure.sleep,
    CompareMeasure.resting,
    CompareMeasure.hrv,
    CompareMeasure.efficiency,
  ];
  try {
    final stored = Prefs.getString(_key, '').split(',');
    final valid = {for (final m in CompareMeasure.values) m.key: m};
    final result = <CompareMeasure>{for (final k in stored) ?valid[k]};
    return result.isEmpty ? initial : result.toList();
  } on TypeError {
    return initial;
  }
}

Future<void> showHealthHistory(BuildContext c) {
  final repo = c.read<AppState>().repo;
  return Navigator.of(
    c,
  ).push(CupertinoPageRoute<void>(builder: (_) => _History(repo)));
}

class _History extends StatefulWidget {
  const _History(this.repo);
  final LocalRepository? repo;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  List<CompareMeasure> metrics = historyMetrics();
  final data = <CompareMeasure, CompareSeries>{};
  final errors = <CompareMeasure>{};
  final loading = <CompareMeasure>{};
  final now = DateTime.now();
  int week = 0;
  bool get de => Localizations.localeOf(context).languageCode == 'de';
  DateTime day(int ago) => DateTime(now.year, now.month, now.day - 1 - ago);

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    for (final metric in metrics) {
      if (!mounted) return;
      if (data.containsKey(metric) || !loading.add(metric)) continue;
      try {
        final repo = widget.repo;
        if (repo == null) throw StateError('unavailable');
        final values = await repo.getChart(metric.key);
        if (!mounted) return;
        data[metric] = compareDays(metric, values, day(0), 28);
        errors.remove(metric);
      } catch (_) {
        errors.add(metric);
      } finally {
        loading.remove(metric);
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> openReadings({required bool trends}) async {
    final repo = widget.repo!;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) =>
            trends ? _HealthspanTrends(repo) : HealthspanEntry(repo),
      ),
    );
    if (!mounted) return;
    setState(() => data.removeWhere((m, _) => m.key.startsWith('ref_')));
    await refresh();
  }

  Future<void> configure() async {
    final original = metrics;
    final result = await chooseMeasures(
      context,
      original,
      apply: (draft) async {
        final ok = await Prefs.setStringAcked(
          _key,
          draft.map((m) => m.key).join(','),
        );
        if (!ok) {
          await Prefs.setStringAcked(
            _key,
            original.map((m) => m.key).join(','),
          );
        }
        return ok;
      },
    );
    if (!mounted) return;
    setState(() {
      metrics = result ?? historyMetrics();
    });
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = MaterialLocalizations.of(context);
    String date(int offset) => locale.formatShortDate(day(offset));
    Widget row(CompareMeasure m) {
      final series = data[m];
      final sample = series == null ? null : sampleWeek(series, week);
      final mean = sample?.mean;
      String format(double v) =>
          '${displayFixed(v, m == CompareMeasure.steps
                  ? 0
                  : m == CompareMeasure.pace
                  ? 2
                  : 1, locale: de ? "de" : "en")} ${m.unit}'
              .trim();
      final change = series == null ? null : weekChange(series, week);
      final label = sample == null
          ? '—'
          : sample.changed
          ? (de ? 'Berechnung geändert' : 'Calculation changed')
          : (de ? '${sample.count} von 7 Tagen' : '${sample.count} of 7 days');
      return Pressable(
        onTap: errors.contains(m)
            ? refresh
            : () => showHealthComparison(context, first: m),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: S.x3),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title(de), style: F.head.copyWith(color: p.ink)),
                    if (m.detail(de) case final detail?)
                      Text(detail, style: F.cap.copyWith(color: p.ink2)),
                    if (errors.contains(m))
                      Text(
                        de
                            ? 'Ladefehler · Erneut versuchen'
                            : 'Load failed · Retry',
                        style: F.body.copyWith(color: p.on(C.blue)),
                      )
                    else if (series == null)
                      const CupertinoActivityIndicator()
                    else ...[
                      Text(
                        mean == null ? '—' : format(mean),
                        style: F.t2.copyWith(color: p.ink),
                      ),
                      Text(label, style: F.cap.copyWith(color: p.ink2)),
                      if (change != null)
                        Text(
                          '${change > 0 ? "+" : ""}${format(change)} ${de ? "zur Vorwoche" : "vs prior week"}',
                          style: F.cap.copyWith(color: p.ink2),
                        ),
                    ],
                  ],
                ),
              ),
              if (series != null && !bigText(context))
                appleHealthBars(
                  context,
                  series.values.sublist(21 - week * 7, 28 - week * 7),
                  C.blue,
                ),
              const SizedBox(width: S.x2),
              Icon(CupertinoIcons.chevron_forward, size: 16, color: p.chevron),
            ],
          ),
        ),
      );
    }

    return appleSubPage(context, de ? 'Langzeitgesundheit' : 'Long-term health', [
      Row(
        children: [
          CupertinoButton(
            onPressed: week < 3
                ? () => setState(() {
                    week++;
                  })
                : null,
            child: Icon(
              CupertinoIcons.chevron_back,
              semanticLabel: de ? 'Vorwoche' : 'Previous week',
            ),
          ),
          Expanded(
            child: Text(
              '${date(week * 7 + 6)} – ${date(week * 7)}',
              textAlign: TextAlign.center,
              style: F.head.copyWith(color: p.ink),
            ),
          ),
          CupertinoButton(
            onPressed: week > 0
                ? () => setState(() {
                    week--;
                  })
                : null,
            child: Icon(
              CupertinoIcons.chevron_forward,
              semanticLabel: de ? 'Folgewoche' : 'Next week',
            ),
          ),
        ],
      ),
      LinkRow(
        de
            ? 'Healthspan · Verlauf und Wochenvergleich'
            : 'Healthspan · Trends and weekly changes',
        key: const ValueKey('healthspan-trends'),
        icon: CupertinoIcons.chart_bar,
        onTap: widget.repo == null ? null : () => openReadings(trends: true),
      ),
      const SizedBox(height: S.x2),
      LinkRow(
        de ? 'Langzeitwerte' : 'Long-term readings',
        key: const ValueKey('reference-readings'),
        icon: CupertinoIcons.calendar,
        onTap: widget.repo == null ? null : () => openReadings(trends: false),
      ),
      const SizedBox(height: S.x2),
      const PhenoAgeLink(),
      Section(
        de ? 'Tagesmittel' : 'Daily averages',
        Surface(
          pad: const EdgeInsets.symmetric(horizontal: S.x4),
          child: Column(
            children: [
              for (final (i, metric) in metrics.indexed) ...[
                if (i > 0) Divider(color: p.line, height: 1),
                row(metric),
              ],
            ],
          ),
        ),
        action: de ? 'Bearbeiten' : 'Edit',
        onAction: configure,
      ),
      const SizedBox(height: S.x3),
      Text(
        de
            ? 'Vier Siebentageszeiträume bis gestern. Das Mittel berücksichtigt nur vorhandene lokale Tageswerte. Veränderungen erscheinen nur bei zwei vollständigen Wochen mit gleicher Berechnung.'
            : 'Four seven-day periods ending yesterday. Averages use available local daily readings only. Changes require two complete weeks with the same calculation.',
        style: F.cap.copyWith(color: p.ink2),
      ),
    ], allowTitleWrap: true);
  }
}
