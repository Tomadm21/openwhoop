import 'day_label.dart';

/// Period starts eligible for both the prediction and the history charts.
List<DateTime> loggedCycleStarts(
  List<Map<String, dynamic>> logs, {
  required String throughDay,
}) {
  final starts = <DateTime>[];
  for (final entry in logs) {
    final label = entry['date'];
    if (entry['kind'] != 'start' ||
        label is! String ||
        label.compareTo(throughDay) > 0) {
      continue;
    }
    final date = DateTime.tryParse(label);
    if (date != null && dayLabelOf(date) == label) starts.add(date);
  }
  return starts..sort();
}
