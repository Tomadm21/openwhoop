import '../compute/inputs/measurement_inputs.dart'
    show weighingChain, weighings;
import 'day_label.dart';
import 'db.dart';
import 'journal_fields.dart';

const int kWeightTrendDays = 180;

/// Use the same calendar window and scale identity chain for the journal,
/// dashboard and comparison, regardless of the visible zoom.
Future<Map<String, double>> readWeightHistory() async {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day - (kWeightTrendDays - 1));
  final rows = await LocalDb.journalMetricsByDay(
    sinceDaysEpoch: dayLabelOf(start),
  );
  var scale = const <({double kg, int atMs})>[];
  try {
    scale = await weighings();
  } catch (_) {
    // Journal entries remain available if the scale cannot be read.
  }
  return weightByDay(
    rows,
    scale,
    nowMs: now.millisecondsSinceEpoch,
    fromMs: start.millisecondsSinceEpoch,
  );
}

/// Per-day weight for the trend: the journal's [manual] value and the scale
/// [scaled] weighings (see `weighings`: flag-on, in band), bucketed by LOCAL
/// day, the day's latest weighing standing for it. When a day has both, the
/// later one wins: the journal's time of day against the weighing's, and a
/// journal value with no time loses to the scale. Days with neither are absent.
/// Scale weighings dated after [nowMs] (a band clock set ahead) are dropped.
/// The chain runs over every weighing in [scaled]; only those at or after
/// [fromMs] are plotted, so the window's start does not decide which readings
/// anchor the chain (and the same data charts the same on every day).
Map<String, double> weightByDay(
  Map<String, Map<String, JournalMetricValue>> manual,
  List<({double kg, int atMs})> scaled, {
  int? nowMs,
  int fromMs = 0,
}) {
  final until = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  bool ok(double v) => v.isFinite && v > 0;
  final out = <String, double>{};
  for (final e in manual.entries) {
    final v = e.value['weight_kg'];
    if (v != null && ok(v.value)) out[e.key] = v.value;
  }
  // A scale weighs whoever steps on it, and banding against TODAY's profile
  // weight would drop a long loss's old readings. So chain instead (see
  // weighingChain): off-band weighings are someone else's unless they persist.
  final chain = weighingChain(scaled.where((w) => ok(w.kg) && w.atMs <= until));
  final at = <String, int>{};
  for (final w in chain) {
    if (w.atMs < fromMs) continue;
    final t = DateTime.fromMillisecondsSinceEpoch(w.atMs);
    final day = dayLabelOf(t);
    if (at[day] != null && at[day]! >= w.atMs) continue;
    final m = t.hour * 60 + t.minute;
    final jm = manual[day]?['weight_kg']?.atMinuteOfDay;
    if (out.containsKey(day) && !at.containsKey(day) && jm != null && jm > m) {
      continue;
    }
    at[day] = w.atMs;
    out[day] = w.kg;
  }
  return out;
}
