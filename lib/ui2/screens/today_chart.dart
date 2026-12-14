import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialLocalizations;
import 'package:provider/provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/decimal_text.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import 'dashboard_layout.dart';
import 'health_comparison.dart';

/// Mounted lazily by Today's sliver list. A scroll back to the card keeps
/// the selected day. A dashboard refresh replaces even an in-flight read.
class TodayChartCard extends StatefulWidget {
  const TodayChartCard({
    super.key,
    required this.chart,
    required this.day,
    required this.refresh,
    this.accent = C.blue,
    this.statistics = false,
    this.onLogFood,
  });

  final TodayChart chart;
  final String day;
  final int refresh;
  final Color accent;
  final bool statistics;
  final VoidCallback? onLogFood;

  @override
  State<TodayChartCard> createState() => _TodayChartCardState();
}

class _TodayChartCardState extends State<TodayChartCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late Future<CompareSeries> _series = _load();
  int _behind = 0;

  Future<CompareSeries> _load() async {
    final repo = context.read<AppState>().repo;
    if (repo == null) throw StateError('Unavailable');
    final chart = widget.chart;
    final end = DateTime.parse(widget.day);
    final start = DateTime(end.year, end.month, end.day - chart.days + 1);
    final data = await repo.getChart(
      chart.measure.key,
      from: start.millisecondsSinceEpoch ~/ 1000,
    );
    return compareDays(chart.measure, data, end, chart.days);
  }

  @override
  void didUpdateWidget(TodayChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.day != oldWidget.day ||
        widget.chart.measure != oldWidget.chart.measure ||
        widget.chart.days != oldWidget.chart.days) {
      _behind = 0;
      _series = _load();
    } else if (widget.refresh != oldWidget.refresh) {
      _series = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    final m = widget.chart.measure;
    final days = widget.chart.days;
    final title = m.title(de);
    final stats = widget.statistics;
    final weeklyBars =
        stats &&
        days == 7 &&
        const {
          CompareMeasure.steps,
          CompareMeasure.intake,
          CompareMeasure.protein,
          CompareMeasure.carbs,
          CompareMeasure.fat,
          CompareMeasure.water,
        }.contains(m);
    final compare = de ? '$title vergleichen' : 'Compare $title';
    final compareAction = Pressable(
      key: ValueKey('compare-${widget.chart.id}'),
      semanticLabel: compare,
      onTap: () => showHealthComparison(context, first: m),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                de ? 'Vergleichen' : 'Compare',
                style: F.cap.copyWith(
                  color: p.on(widget.accent),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            HealthIcon(
              LucideIcons.chevronRight,
              size: 16,
              color: p.on(widget.accent),
            ),
          ],
        ),
      ),
    );
    final period = de ? '$days Tage' : '$days days';
    return Padding(
      padding: EdgeInsets.only(top: stats ? S.x2 : S.x3),
      child: Surface(
        elevation: 0,
        pad: stats
            ? const EdgeInsets.fromLTRB(S.x4, S.x4, S.x4, S.x2)
            : const EdgeInsets.all(S.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<CompareSeries>(
              future: _series,
              builder: (context, snapshot) {
                final ready = snapshot.connectionState == ConnectionState.done;
                final series = ready ? snapshot.data : null;
                if (series == null) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '$title · $period',
                        style: F.head.copyWith(color: p.ink),
                      ),
                      const SizedBox(height: S.x2),
                      if (ready && snapshot.hasError)
                        CupertinoButton(
                          key: ValueKey('retry-${widget.chart.id}'),
                          onPressed: () => setState(() {
                            _series = _load();
                          }),
                          child: Text(
                            de
                                ? 'Laden fehlgeschlagen · Erneut versuchen'
                                : 'Load failed · Retry',
                            textAlign: TextAlign.center,
                          ),
                        )
                      else
                        const CupertinoActivityIndicator(),
                      if (stats) compareAction,
                    ],
                  );
                }
                final values = series.values;
                final present = values.whereType<double>();
                final axis = AxisSpec.of(
                  present,
                  format: axisFixedOrInt,
                  floor: weeklyBars ? 0 : null,
                );
                final end = DateTime.parse(widget.day);
                final last = days - 1;
                final selected = last - _behind;
                final dates = MaterialLocalizations.of(context);
                DateTime date(int i) =>
                    DateTime(end.year, end.month, end.day - last + i);
                int slot(double x) => (x * last).round().clamp(0, last);
                String reading(int i) {
                  final v = values[i];
                  final decimals = m.decimals;
                  final value = v == null
                      ? '—'
                      : '${displayFixed(v, decimals, locale: de ? "de" : "en")} ${m.unit}'
                            .trim();
                  return '${dates.formatShortDate(date(i))} · $value';
                }

                final notes = [
                  if (axis != null)
                    de
                        ? '${present.length} von $days Tagen mit Daten'
                        : '${present.length} of $days days with data',
                  if (axis != null && series.breaks.isNotEmpty)
                    de
                        ? 'Berechnung im Zeitraum geändert'
                        : 'Calculation changed within this period',
                  ?m.detail(de),
                ];
                final chart = ChartFrame(
                  height: stats && !bigText(context) ? 84 : 120,
                  title: '$title · $period',
                  unit: m.unit,
                  series: values,
                  yAxis: axis,
                  empty: axis == null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (stats) ...[
                              HealthIcon(
                                LucideIcons.chartColumn,
                                size: 32,
                                color: p.on(widget.accent),
                              ),
                              const SizedBox(height: S.x2),
                            ],
                            Text(
                              de
                                  ? 'Keine Werte im Zeitraum'
                                  : 'No readings in this period',
                              textAlign: TextAlign.center,
                              style: F.body.copyWith(color: p.ink2),
                            ),
                            if (widget.onLogFood != null) ...[
                              const SizedBox(height: S.x3),
                              BigButton(
                                de ? 'Mahlzeit eintragen' : 'Log food',
                                onTap: widget.onLogFood,
                              ),
                            ],
                          ],
                        )
                      : null,
                  centerXLabels:
                      weeklyBars &&
                      !bigText(context) &&
                      MediaQuery.sizeOf(context).width >= 350,
                  xLabels: [
                    if (axis != null &&
                        weeklyBars &&
                        !bigText(context) &&
                        MediaQuery.sizeOf(context).width >= 350)
                      for (var i = 0; i < days; i++)
                        '${dates.narrowWeekdays[date(i).weekday % 7]}\n${date(i).day}'
                    else if (axis != null) ...[
                      dates.formatShortMonthDay(date(0)),
                      dates.formatShortMonthDay(end),
                    ],
                  ],
                  wrapXLabels: true,
                  selectedReading: axis == null || stats
                      ? null
                      : reading(selected),
                  xMarks: [
                    if (axis != null)
                      for (final i in series.breaks)
                        weeklyBars ? i / days : i / last,
                  ],
                  footnote: notes.isEmpty ? null : notes.join('\n'),
                  child: Scrubber(
                    label: title,
                    value: selected / last,
                    step: 1 / last,
                    // Hit the whole bucket. Slider steps still address consecutive days.
                    positionAt: weeklyBars
                        ? (point) =>
                              (point.dx * days).floor().clamp(0, last) / last
                        : null,
                    describe: (x) => reading(slot(x)),
                    onChanged: (x) => setState(() => _behind = last - slot(x)),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: weeklyBars
                            ? Bars(values, p.on(widget.accent), axis: axis)
                            : LineChart(
                                values,
                                p.on(widget.accent),
                                axis: axis,
                                fill: false,
                                dots: days == 7,
                                dotInk: stats ? p.card : null,
                                markGaps: true,
                                breakBefore: series.breaks,
                                selectedX: selected / last,
                              ),
                        // Keep all bars legible. The underline also locates an
                        // empty selected bucket without drawing a fake bar.
                        child: weeklyBars
                            ? Align(
                                alignment: Alignment(
                                  2 * selected / last - 1,
                                  1,
                                ),
                                child: FractionallySizedBox(
                                  widthFactor: 1 / days,
                                  child: Transform.translate(
                                    offset: const Offset(0, 3),
                                    child: ColoredBox(
                                      color: p.ink,
                                      child: const SizedBox(height: 2),
                                    ),
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                );
                if (!stats) return chart;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    chart,
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: S.x2,
                      children: [
                        if (axis != null)
                          ExcludeSemantics(
                            child: Text(
                              reading(selected),
                              style: F.subhead.copyWith(color: p.ink),
                            ),
                          ),
                        compareAction,
                      ],
                    ),
                  ],
                );
              },
            ),
            if (!stats)
              CupertinoButton(
                key: ValueKey('compare-${widget.chart.id}'),
                padding: EdgeInsets.zero,
                onPressed: () => showHealthComparison(context, first: m),
                child: Text(
                  de ? 'Vergleichen' : 'Compare',
                  semanticsLabel: de ? '$title vergleichen' : 'Compare $title',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
