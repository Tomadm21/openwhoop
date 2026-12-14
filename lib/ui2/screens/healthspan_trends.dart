part of 'health_history.dart';

/// Compare two transcriptions on exact calendar dates. The seven extra slots
/// before the visible chart let even its first day use the same rule.
double? referenceChange(CompareSeries series, int index) {
  if (index < 7 ||
      index >= series.values.length ||
      series.breaks.any((i) => i > index - 7 && i <= index)) {
    return null;
  }
  final value = series.values[index], prior = series.values[index - 7];
  return value == null || prior == null || !value.isFinite || !prior.isFinite
      ? null
      : value - prior;
}

class _HealthspanTrends extends StatefulWidget {
  const _HealthspanTrends(this.repo);
  final LocalRepository repo;

  @override
  State<_HealthspanTrends> createState() => _HealthspanTrendsState();
}

class _HealthspanTrendsState extends State<_HealthspanTrends> {
  static const entries = [
    CompareMeasure.age,
    CompareMeasure.pace,
    CompareMeasure.lean,
  ];
  static const factors = [
    CompareMeasure.sleep,
    CompareMeasure.whoopConsistency,
    CompareMeasure.regularity,
    CompareMeasure.steps,
    CompareMeasure.zonesLow,
    CompareMeasure.zonesHigh,
    CompareMeasure.strengthTime,
    CompareMeasure.resting,
    CompareMeasure.vo2,
  ];
  final data = <CompareMeasure, CompareSeries>{};
  final errors = <CompareMeasure>{};
  final selected = <CompareMeasure, int>{};
  final now = DateTime.now();
  bool loading = false;
  bool get de => Localizations.localeOf(context).languageCode == 'de';
  DateTime day(int ago) => DateTime(now.year, now.month, now.day - ago);
  String date(int ago) =>
      MaterialLocalizations.of(context).formatShortDate(day(ago));

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() => loading = true);
    try {
      for (final m in [...entries, ...factors]) {
        if (!mounted) return;
        if (data.containsKey(m)) continue;
        final entry = entries.contains(m);
        final length = entry ? 35 : 14;
        final end = entry ? 0 : 1;
        try {
          final raw = await widget.repo.getChart(
            m.key,
            from: localDayStartSec(dayLabelOf(day(end + length - 1))),
            to: localDayEndSec(dayLabelOf(day(end)))! - 1,
          );
          if (!mounted) return;
          data[m] = compareDays(m, raw, day(end), length);
          errors.remove(m);
        } catch (_) {
          errors.add(m);
        }
        if (mounted) setState(() {});
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit() async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => HealthspanEntry(widget.repo)),
    );
    if (!mounted) return;
    for (final m in entries) {
      data.remove(m);
      selected.remove(m);
    }
    await load();
  }

  Widget card(CompareMeasure m, CompareSeries series) {
    final p = P.of(context);
    final entry = entries.contains(m);
    final offset = entry ? 7 : 0;
    final values = series.values.sublist(offset);
    final last = values.length - 1;
    final cursor = selected[m] ?? values.lastIndexWhere((v) => v != null);
    final breaks = {
      for (final i in series.breaks)
        if (i > offset) i - offset,
    };
    final unit = m == CompareMeasure.age ? (de ? 'Jahre' : 'years') : m.unit;
    final lang = de ? 'de' : 'en';
    final hasAge =
        data[CompareMeasure.age]?.values.skip(7).any((v) => v != null) ?? false;
    final pairWithAge = !entry && hasAge;
    String formatted(double? v, {bool signed = false}) {
      if (v == null) return '—';
      final digits = entry ? 2 : 1;
      final n = displayFixed(v, digits, locale: lang);
      return '${signed && v > 0 ? "+" : ""}$n $unit'.trim();
    }

    int slot(double x) => (x * last).round().clamp(0, last);
    String label(int i) => date(last - i + (entry ? 0 : 1));
    String reading(int i) => '${label(i)} · ${formatted(values[i])}';
    final present = values.whereType<double>();
    final axis = AxisSpec.of(
      present,
      format: (v) => displayFixed(v, entry ? 2 : 1, locale: lang),
    );
    final delta = entry
        ? referenceChange(series, cursor + offset)
        : weekChange(series, 0);
    final style = F.cap.copyWith(color: p.ink2);
    Widget average(int week) {
      final s = sampleWeek(series, week);
      final value = s.changed
          ? (de ? 'Berechnung geändert' : 'Calculation changed')
          : formatted(s.mean);
      return Text(
        'Ø ${date(week * 7 + 7)} – ${date(week * 7 + 1)} · $value · ${s.count}/7 ${de ? "Tage" : "days"}',
        style: style,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: S.x3),
      child: Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ChartFrame(
              key: ValueKey('healthspan-${m.key}'),
              title: m.title(de),
              unit: unit,
              yAxis: axis,
              series: values,
              xLabels: [label(0), label(last)],
              wrapXLabels: true,
              xMarks: [for (final i in breaks) i / last],
              footnote: breaks.isEmpty
                  ? null
                  : (de
                        ? 'Berechnung im Zeitraum geändert'
                        : 'Calculation changed during this period'),
              selectedReading: reading(cursor),
              child: Scrubber(
                label: m.title(de),
                value: cursor / last,
                step: 1 / last,
                describe: (x) => reading(slot(x)),
                onChanged: (x) => setState(() => selected[m] = slot(x)),
                child: CustomPaint(
                  painter: LineChart(
                    values,
                    p.on(entry ? C.blue : C.teal),
                    axis: axis,
                    selectedX: cursor / last,
                    fill: false,
                    dots: true,
                    markGaps: true,
                    breakBefore: breaks,
                  ),
                ),
              ),
            ),
            if (entry)
              Text(
                de
                    ? '${present.length} von 28 Tagen mit Eintrag'
                    : '${present.length} of 28 days logged',
                style: style,
              )
            else ...[
              average(1),
              average(0),
              if (m.detail(de) case final detail?) Text(detail, style: style),
            ],
            const SizedBox(height: S.x2),
            Text(
              '${entry ? (de ? "7-Tage-Änderung" : "7-day change") : (de ? "Änderung des Tagesmittels" : "Change in daily average")} · ${formatted(delta, signed: true)}',
              key: ValueKey('change-${m.key}'),
              style: F.head.copyWith(color: p.ink),
            ),
            LinkRow(
              !pairWithAge
                  ? (de ? 'Tageswerte ansehen' : 'View daily readings')
                  : (de
                        ? 'Mit WHOOP Age vergleichen'
                        : 'Compare with WHOOP Age'),
              key: ValueKey('detail-${m.key}'),
              onTap: () => !pairWithAge
                  ? showHealthComparison(context, first: m)
                  : showHealthComparison(
                      context,
                      preset: (m, CompareMeasure.age),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final hint = F.subhead.copyWith(color: p.ink2);
    List<Widget> charts(List<CompareMeasure> metrics) {
      final missing = <String>[];
      final cards = <Widget>[];
      for (final m in metrics) {
        final series = data[m];
        if (series == null) continue;
        if (series.values
            .skip(entries.contains(m) ? 7 : 0)
            .every((v) => v == null)) {
          missing.add(m.title(de));
        } else {
          cards.add(card(m, series));
        }
      }
      if (missing.isNotEmpty) {
        cards.add(
          Text(
            '${de ? "Ohne Werte im Zeitraum" : "No readings in this period"} · ${missing.join(", ")}',
            style: hint,
          ),
        );
      }
      return cards;
    }

    return appleSubPage(context, 'Healthspan', [
      Text(
        de
            ? 'Deine Einträge der letzten 28 Tage. Tippe auf einen Tag, um ihn mit genau sieben Tagen zuvor zu vergleichen. WHOOP Age und Alterungstempo überträgst du aus WHOOP.'
            : 'Your entries over the last 28 days. Tap a day to compare it with exactly seven days earlier. WHOOP Age and pace of aging are copied from WHOOP.',
        style: hint,
      ),
      LinkRow(
        de
            ? 'Langzeitwerte eintragen oder ändern'
            : 'Enter or edit long-term readings',
        icon: CupertinoIcons.calendar,
        onTap: loading ? null : edit,
      ),
      const SizedBox(height: S.x2),
      const PhenoAgeLink(),
      if (loading) const CupertinoActivityIndicator(),
      if (errors.isNotEmpty)
        LinkRow(
          '${de ? "Ladefehler · Erneut versuchen" : "Load failed · Retry"} · ${errors.map((m) => m.title(de)).join(", ")}',
          onTap: loading ? null : load,
        ),
      ...charts(entries),
      const SizedBox(height: S.x4),
      Text(
        de ? 'Schlaf, Bewegung und Fitness' : 'Sleep, activity and fitness',
        style: F.t2.copyWith(color: p.ink),
      ),
      Text(
        de
            ? 'Die letzten zwei Wochen bis gestern. Ø zählt nur Tage mit Daten. Änderungen erfordern zwei vollständige Wochen mit gleicher Berechnung. Die Verläufe zeigen keinen ursächlichen Einfluss auf WHOOP Age.'
            : 'Two weeks through yesterday. Averages use days with data. Changes require two complete weeks with the same calculation. Trends do not establish an effect on WHOOP Age.',
        style: hint,
      ),
      const SizedBox(height: S.x3),
      ...charts(factors),
    ], allowTitleWrap: true);
  }
}
