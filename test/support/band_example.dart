import 'package:openstrap_analytics/edge.dart';
import 'package:openstrap_edge/data/band_stress.dart';
import 'package:openstrap_edge/data/day_label.dart';

/// Synthetic pulses for widget tests and the local screenshot gallery only.
Future<BandDay> exampleBandDay(String day) async {
  final start = localDayStartSec(day)!;
  final levels = [
    for (final range in [22, 44, 90, 160, 230])
      restingWindow(
        List.generate(300, (i) => 1000.0 * i),
        List.generate(300, (i) => 1000.0 + range * ((i % 21) - 10) / 20),
        0,
      ),
  ];
  final points = <BandWindow>[
    for (var i = 0; i < 190; i++)
      (
        start: start + i * 300,
        value: i >= 98 && i < 111
            ? null
            : levels[(i ~/ 7 + i ~/ 17 + i % 3) % levels.length],
      ),
  ];
  final night = points.take(90).toList();
  return BandDay(
    points,
    night,
    EdgeSleep(
      seconds: 27000,
      observed: night.where((w) => w.value != null).length * 300,
      high: night.where((w) => w.value?.level == 'high').length * 300,
      needMin: 480,
      asleepMin: 420,
      efficiency: 420 / 450,
      pairSri: 82,
    ),
  );
}
