import 'package:openstrap_analytics/onehz.dart' as ana;
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/screens/cycle_screen.dart';

// Five period starts, 26 / 28 / 30 / 32 days apart, as of 8 December.
const reviewCycle = CycleData(
  enabled: true,
  asOfDay: '2026-12-08',
  reproState: 'cycling',
  phase: 'luteal',
  cycleDay: 23,
  medianLength: 29,
  gapN: 4,
  predictedNext: '2026-12-15',
  predictedFrom: '2026-12-13',
  predictedTo: '2026-12-17',
  daysUntilNext: 7,
  logs: [
    {'date': '2026-07-23', 'kind': 'start'},
    {'date': '2026-08-18', 'kind': 'start'},
    {'date': '2026-09-15', 'kind': 'start'},
    {'date': '2026-10-15', 'kind': 'start'},
    {'date': '2026-11-16', 'kind': 'start'},
  ],
);

DayStrainData reviewDayStrain() {
  final hr = [
    for (var m = 0; m < 720; m++)
      if (m >= 250 && m < 335) 162.0 + m % 10 else if (m < 160) 92.0 else 74.0,
  ];
  final values = ana.strainCurveFromSeries(
    hr,
    restingHr: 55,
    maxHr: 190,
    quietHrr: .16,
    sex: ana.Sex.male,
  )!;
  final score = ana.strainScoreFromSeries(
    hr,
    restingHr: 55,
    maxHr: 190,
    quietHrr: .16,
    sex: ana.Sex.male,
    quietSettled: true,
  );
  final curve = List<double?>.filled(1440, null);
  const zoneEdges = [90, 110, 130, 150, 170];
  final zones = List.filled(5, 0);
  for (var m = 0; m < hr.length; m++) {
    // A real gap in the trace separates the two blocks of synthetic readings.
    curve[420 + m + (m < 360 ? 0 : 20)] = values[m];
    final zone = zoneEdges.lastIndexWhere((edge) => hr[m] >= edge);
    if (zone >= 0) zones[zone]++;
  }
  final worn = hr.length + 15; // Includes 15 minutes without a waking HR value.
  return DayStrainData(
    day: DateTime(2026, 5, 20),
    strain: score.value,
    curve: curve,
    peakHr: hr.reduce((a, b) => a > b ? a : b).round(),
    maxHrUsed: 190,
    zoneSource: 'manual',
    zoneLowerBpm: zoneEdges,
    zoneMin: zones,
    wornMin: worn,
    coveragePct: (100 * worn / curve.length).round(),
  );
}
