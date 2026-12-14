import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../charts.dart';
import '../grammar.dart';
import '../theme.dart';
import 'home_screen.dart' show weekdayShortName;

/// A Monday-first calendar on which a tap reads the date and its recorded value.
/// The final column may end midweek, so future days remain outside the scale.
class CalendarWeekChart extends StatefulWidget {
  const CalendarWeekChart({
    super.key,
    required this.firstMonday,
    required this.weeks,
    required this.title,
    required this.unit,
    required this.describeValue,
    required this.color,
    required this.footnote,
    this.legend = const [],
    this.showCoverage = false,
  });

  final DateTime firstMonday;
  final List<List<double?>> weeks;
  final String title, unit, footnote;
  final String Function(double?) describeValue;
  final Color color;
  final bool showCoverage;
  final List<(String, Color)> legend;

  @override
  State<CalendarWeekChart> createState() => _CalendarWeekChartState();
}

class _CalendarWeekChartState extends State<CalendarWeekChart> {
  int? _pick;

  @override
  void didUpdateWidget(CalendarWeekChart old) {
    super.didUpdateWidget(old);
    if (widget.firstMonday != old.firstMonday) _pick = null;
  }

  @override
  Widget build(BuildContext context) {
    final weeks = widget.weeks;
    if (weeks.isEmpty || weeks.last.isEmpty) return const SizedBox.shrink();
    final last = (weeks.length - 1) * 7 + weeks.last.length - 1;
    final pick = (_pick ?? last).clamp(0, last);
    final first = widget.firstMonday;
    DateTime date(int i) => DateTime(first.year, first.month, first.day + i);
    final dates = MaterialLocalizations.of(context);
    String reading(int i) =>
        '${dates.formatFullDate(date(i))} · '
        '${widget.describeValue(weeks[i ~/ 7][i % 7])}';
    int dayAt(double v) => (v * last).round().clamp(0, last);
    final p = P.of(context);
    final l = AppLocalizations.of(context);
    final rowHeight = MediaQuery.textScalerOf(
      context,
    ).scale(18).clamp(18.0, double.infinity);
    return ChartFrame(
      title: widget.title,
      unit: widget.unit,
      height: 7 * rowHeight,
      xLabels: [
        dates.formatShortMonthDay(first),
        dates.formatShortMonthDay(date(last)),
      ],
      selectedReading: reading(pick),
      legend: widget.legend,
      footnote: widget.footnote,
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          ExcludeSemantics(
            child: Column(
              children: [
                for (var weekday = 1; weekday <= 7; weekday++)
                  SizedBox(
                    height: rowHeight,
                    child: Center(
                      child: Text(
                        weekdayShortName(weekday, l),
                        style: F.over.copyWith(color: p.ink2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: S.x2),
          Expanded(
            child: Scrubber(
              label: widget.title,
              value: last == 0 ? 0 : pick / last,
              step: last == 0 ? 1 : 1 / last,
              describe: (v) => reading(dayAt(v)),
              positionAt: (fraction) {
                final week = (fraction.dx * weeks.length).floor().clamp(
                  0,
                  weeks.length - 1,
                );
                final day = (fraction.dy * 7).floor().clamp(0, 6);
                // A future cell has no date in this plot. Keep the current reading.
                final next = day < weeks[week].length ? week * 7 + day : pick;
                return last == 0 ? 0 : next / last;
              },
              onChanged: (v) => setState(() => _pick = dayAt(v)),
              child: CustomPaint(
                size: Size.infinite,
                painter: HeatMap(
                  weeks,
                  widget.color,
                  p.ink3,
                  selectedDay: pick,
                  cursor: p.ink,
                  minimumRows: 7,
                  showCoverage: widget.showCoverage,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
