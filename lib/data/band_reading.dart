/// Select one reading for one field of a single local calendar day. Source
/// labels describe the score, independent of which table supplied it.
typedef BandReading = ({double value, bool whoop});

BandReading? bandReading(
  String field,
  num? local,
  Map<String, double>? imported, {
  bool localFromWhoop = false,
}) {
  final (min, max) = switch (field) {
    'strain' => (0, 21),
    'restorativePct' || 'performance' || 'consistency' || 'recovery' || 'effPct' || 'spo2' => (0, 100),
    'inBedMin' || 'asleepMin' || 'sleepNeed' => (1, 1440),
    'restorativeMin' ||
    'deepMin' ||
    'lightMin' ||
    'remMin' ||
    'awakeMin' ||
    'sleepDebt' => (0, 1440),
    'cycleAvgHr' || 'cycleMaxHr' || 'rhr' => (1, 250),
    _ => (0, double.infinity),
  };
  bool valid(num? n) => n != null && n.isFinite && n >= min && n <= max;
  if (!localFromWhoop && valid(local)) {
    return (value: local!.toDouble(), whoop: false);
  }
  final v = imported?[field];
  if (valid(v)) return (value: v!, whoop: true);
  if (valid(local)) return (value: local!.toDouble(), whoop: true);
  return null;
}
