import 'package:flutter/material.dart';

import '../charts.dart';
import '../grammar.dart';
import '../theme.dart';
import 'home_screen.dart' show clockOfTs;

/// Signals sampled on one clock, with a named scale beside each trace.
/// The shared gutter keeps a given time at the same x position in every lane.
class NightSignalCharts extends StatelessWidget {
  const NightSignalCharts({
    super.key,
    required this.title,
    required this.series,
    required this.labels,
    required this.axes,
    required this.startTs,
    required this.endTs,
    this.selectedX,
    this.describe,
    this.onChanged,
  });

  final String title;
  final List<List<double?>> series;
  final List<(String, Color)> labels;
  final List<AxisSpec> axes;
  final int startTs, endTs;
  final double? selectedX;
  final String Function(double)? describe;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final times = [
      clockOfTs(startTs),
      clockOfTs(startTs + (endTs - startTs) ~/ 2),
      clockOfTs(endTs),
    ];
    final ticks = [for (final a in axes) ...a.tickValues.map(a.format)];
    final firstLength = series.isEmpty ? 0 : series.first.length;
    Widget plot(int i) {
      final child = CustomPaint(
        size: Size.infinite,
        painter: NightStack(
          [series[i]],
          [labels[i].$2],
          axes: [axes[i]],
          edgeToEdge: true,
          selectedX: selectedX,
          cursor: p.ink,
        ),
      );
      if (onChanged == null || describe == null) return child;
      return Scrubber(
        label: i == 0 ? title : labels[i].$1,
        value: selectedX,
        onChanged: onChanged!,
        describe: describe!,
        child: child,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: F.head.copyWith(color: p.ink)),
        for (var i = 0; i < series.length; i++)
          if (series[i].length == firstLength) ...[
            const SizedBox(height: S.x3),
            ChartFrame(
              title: labels[i].$1,
              unit: '',
              height: MediaQuery.textScalerOf(
                context,
              ).scale(30).clamp(52.0, double.infinity),
              yAxis: axes[i],
              sharedGutterLabels: ticks,
              xLabels: times,
              wrapXLabels: true,
              child: plot(i),
            ),
          ],
      ],
    );
  }
}
