import 'dart:convert';

import 'day_label.dart';
import '../l10n/decimal_text.dart';
import '../state/prefs.dart';

/// All labels and durations come from the person transcribing WHOOP. A point
/// without an explicit duration does not describe the gap to the next point.
enum StressContext { sleep, activity, rest }

enum StressBand { low, medium, high }

typedef StressEntry = ({
  int minute,
  double value,
  StressContext? context,
  int? minutes,
  StressBand? band,
});

String stressClock(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

class StressDay {
  final String day;
  final String csv;
  final List<StressEntry> entries;

  /// Reported for the night ending on [day], independent of calendar-day rows.
  final double? highSleepPercent;

  StressDay._(this.day, this.csv, this.entries, this.highSleepPercent);

  static double? _number(String raw) =>
      RegExp(r'^\d{1,3}([.,]\d{1,2})?$').hasMatch(raw)
      ? parseTypedNumber(raw)
      : null;

  /// Optional trailing columns. Empty or "-" means unknown. Reject the entire
  /// draft on error, retaining the line number without logging health values.
  static StressDay parse(
    String day,
    String csv,
    String highSleep, {
    DateTime? now,
  }) {
    final date = DateTime.tryParse(day);
    if (date == null ||
        dayLabelOf(date) != day ||
        now != null && day.compareTo(todayLabel(now)) > 0) {
      throw const FormatException('date');
    }
    final high = _number(highSleep.trim());
    if (highSleep.trim().isNotEmpty && (high == null || high > 100)) {
      throw const FormatException('sleep');
    }
    final entries = <StressEntry>[];
    final lines = const LineSplitter().convert(csv);
    final dayMinutes = localDayLengthSec(day)! ~/ 60;
    final repeated = dayMinutes - 24 * 60;
    for (final (index, line) in lines.indexed) {
      if (line.trim().isEmpty) continue;
      Never invalid() => throw FormatException('row', null, index + 1);
      final fields = line
          .split(';')
          .map((s) => s.trim().toLowerCase())
          .toList();
      if (fields.length < 2 ||
          fields.length > 5 ||
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(fields[0])) {
        invalid();
      }
      String? field(int i) =>
          i >= fields.length || fields[i].isEmpty || fields[i] == '-'
          ? null
          : fields[i];
      final minute =
          int.parse(fields[0].substring(0, 2)) * 60 +
          int.parse(fields[0].substring(3));
      final value = _number(fields[1]);
      final context = StressContext.values.asNameMap()[field(2)];
      final duration = field(3);
      final minutes = duration == null
          ? null
          : int.tryParse(duration, radix: 10);
      final band = StressBand.values.asNameMap()[field(4)];
      final end = minute + (minutes ?? 0);
      if (value == null ||
          value > 3 ||
          field(2) != null && context == null ||
          field(4) != null && band == null ||
          duration != null &&
              (minutes == null || minutes <= 0 || minutes > 1440) ||
          end > 1440) {
        invalid();
      }
      if (entries.isNotEmpty) {
        final last = entries.last;
        if (minute <= last.minute ||
            minute < last.minute + (last.minutes ?? 0)) {
          invalid();
        }
      }
      // A wall-clock label cannot distinguish two occurrences of 02:15.
      // Refuse ambiguous/nonexistent minutes and spans across a clock change.
      DateTime local(int m) => DateTime(date.year, date.month, date.day, 0, m);
      final start = local(minute);
      bool ambiguous(DateTime time) =>
          repeated > 0 &&
          [
            time.add(Duration(minutes: repeated)),
            time.subtract(Duration(minutes: repeated)),
          ].any((t) => t.hour == time.hour && t.minute == time.minute);
      final last = local(minutes == null ? minute : end - 1);
      if (start.hour * 60 + start.minute != minute ||
          ambiguous(start) ||
          ambiguous(last) ||
          last.timeZoneOffset != start.timeZoneOffset ||
          last.hour * 60 + last.minute !=
              (minutes == null ? minute : end - 1) ||
          now != null &&
              start.add(Duration(minutes: minutes ?? 0)).isAfter(now)) {
        invalid();
      }
      entries.add((
        minute: minute,
        value: value,
        context: context,
        minutes: minutes,
        band: band,
      ));
    }
    return StressDay._(day, csv.trim(), List.unmodifiable(entries), high);
  }

  List<StressEntry> filtered(StressContext? filter) => filter == null
      ? entries
      : entries.where((e) => e.context == filter).toList();
}

int? stressMinutes(Iterable<StressEntry> rows) {
  int? sum;
  for (final row in rows) {
    if (row.minutes case final n?) sum = (sum ?? 0) + n;
  }
  return sum;
}

/// One local string for backup. Only decode the selected day and the eight
/// comparison days into entries. A stale editor cannot overwrite another save.
class WhoopStressLog {
  static const key = 'whoop.stress.v1';
  final String _source;
  final Map<String, dynamic> _days;
  final Map<String, StressDay> _parsed = {};
  WhoopStressLog._(this._source, this._days);

  static WhoopStressLog load() {
    if (!Prefs.loaded) throw StateError('Storage unavailable');
    final source = Prefs.getString(key, '{}');
    return WhoopStressLog._(source, jsonDecode(source) as Map<String, dynamic>);
  }

  StressDay read(String day) => _parsed.putIfAbsent(day, () => _decodeDay(day));

  StressDay _decodeDay(String day) {
    if (!_days.containsKey(day)) return StressDay.parse(day, '', '');
    final row = _days[day] as Map<String, dynamic>;
    if (row.length != 2 ||
        row['csv'] is! String ||
        !row.containsKey('high') ||
        row['high'] != null && row['high'] is! num) {
      throw const FormatException('stored day');
    }
    return StressDay.parse(
      day,
      row['csv'] as String,
      row['high']?.toString() ?? '',
    );
  }

  /// One observation per earlier weekday at the same local time, from an
  /// exact point or an explicitly recorded interval. No nearest-neighbour fill.
  List<double> references(String day, StressEntry selected) {
    final values = <double>[];
    for (var week = 1; week <= 8; week++) {
      final label = dayLabelBefore(day, week * 7)!;
      if (!_days.containsKey(label)) continue;
      for (final e in read(label).entries) {
        if (e.minute > selected.minute) break;
        if (e.context == selected.context &&
            (e.minute == selected.minute ||
                selected.minute < e.minute + (e.minutes ?? 0))) {
          values.add(e.value);
          break;
        }
      }
    }
    return values..sort();
  }

  Future<bool> save(StressDay draft) async {
    try {
      final current = load();
      if (current._source != _source) return false;
      current.read(draft.day);
      final checked = StressDay.parse(
        draft.day,
        draft.csv,
        draft.highSleepPercent?.toString() ?? '',
        now: DateTime.now(),
      );
      if (checked.entries.isEmpty && checked.highSleepPercent == null) {
        current._days.remove(checked.day);
      } else {
        current._days[checked.day] = {
          'csv': checked.csv,
          'high': checked.highSleepPercent,
        };
      }
      final updated = jsonEncode(current._days);
      if (await Prefs.setStringAcked(key, updated)) return true;
      if (Prefs.getString(key, '{}') == updated) {
        await Prefs.setStringAcked(key, _source);
      }
    } catch (_) {
      return false;
    }
    return false;
  }
}
