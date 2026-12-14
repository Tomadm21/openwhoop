import 'dart:convert';

import '../data/day_label.dart';
import '../data/local_repository.dart';
import '../models/payloads.dart' show todayHeadlineOf;
import 'coach_db.dart';

/// Fixed questions, no prompt, tools, HTTP client or chat history. Today's
/// headline follows Home's freshness rules. Only earlier dates use SQL.
enum LocalCoachTopic { recovery, sleep, strain }

class LocalCoachWeek {
  LocalCoachWeek._(this.days, this.todayFailed, this.historyFailed);

  // Newest first, including days without a score.
  final Map<String, Map<LocalCoachTopic, num>> days;
  final bool todayFailed;
  final bool historyFailed;

  static Future<LocalCoachWeek> read(
    LocalRepository repo, {
    DateTime? now,
    Future<String> Function(String) query = CoachDb.runCoachSql,
  }) async {
    final today = todayLabel(now);
    final days = {
      for (var i = 0; i < 7; i++)
        dayLabelBefore(today, i)!: <LocalCoachTopic, num>{},
    };

    Map<LocalCoachTopic, num> values(Object? recovery, Object? sleep, Object? strain) => {
      if (recovery is num && recovery.isFinite && recovery >= 0 && recovery <= 100)
        LocalCoachTopic.recovery: recovery,
      if (sleep is num && sleep.isFinite && sleep > 0 && sleep <= 1500)
        LocalCoachTopic.sleep: sleep,
      if (strain is num && strain.isFinite && strain >= 0 && strain <= 21)
        LocalCoachTopic.strain: strain,
    };

    var todayFailed = false;
    try {
      final h = todayHeadlineOf(await repo.getToday());
      if (h['day'] == today) {
        final settled = h['recovery_state'] == 'final';
        days[today] = values(
          settled ? h['recovery'] : null,
          settled ? h['sleep_min'] : null,
          h['strain'],
        );
      } else {
        todayFailed = true;
      }
    } catch (_) {
      todayFailed = true;
    }

    var historyFailed = false;
    try {
      final result = jsonDecode(await query(
        'SELECT date, readiness, sleep_min, strain FROM v_daily '
        "WHERE date >= '${days.keys.last}' AND date < '$today' "
        'ORDER BY date DESC LIMIT 6',
      ));
      if (result is! Map || result['error'] != null || result['rows'] is! List) {
        throw const FormatException();
      }
      for (final row in result['rows'] as List) {
        if (row is! Map) throw const FormatException();
        final date = row['date'];
        if (date is! String || date == today || !days.containsKey(date)) continue;
        days[date] = values(row['readiness'], row['sleep_min'], row['strain']);
      }
    } catch (_) {
      historyFailed = true;
    }
    return LocalCoachWeek._(days, todayFailed, historyFailed);
  }
}
