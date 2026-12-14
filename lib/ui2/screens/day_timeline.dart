import '../../l10n/presentation_text.dart';
import '../../l10n/display_text.dart';
import '../../l10n/decimal_text.dart';
// DAY TIMELINE — what happened, in the order it happened.
//
// Every screen in this app answers "how much" for one number over many days.
// None of them answered "what was going on around then", which is the question
// somebody asks the moment a line moves: the workout, the nap, the coffee at
// nine, the night the band spent on the charger. The pieces were all on disk
// and all on the same axis already — `getDayTimeline` joins HR, HRV, sleep,
// naps, sessions and events; `getDayWear` holds the off-wrist segments; meals,
// doses and timed journal fields each carry their own clock — and nothing put
// them in one column.
//
// WHAT IT IS NOT. It is not an explanation. Two things next to each other on a
// clock is adjacency, and adjacency is not cause — a timeline is the most
// tempting place in the app to imply otherwise, so the page states the limit
// in the same words the journal findings use and never orders items by
// anything but time.
//
// A THING WITH NO CLOCK DOES NOT GET A PLACE ON ONE. A journal note is stored
// per DAY with no time, and so is a meal logged without one. Placing those
// anywhere on the axis — midnight, noon, the middle — would be inventing the
// one fact the entry is missing. They go in their own block underneath, which
// says what it is.

import 'dart:convert' show jsonDecode;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../ble/adapters/signals.dart' show InputSignal;
import '../../compute/inputs/canonical.dart' show timelineObservations;
import '../../compute/inputs/measurement_inputs.dart'
    show bmiScalesOf, nearWeight;
import '../../compute/profile.dart' show bmiOf;
import '../../data/coverage_resolver.dart' show OwnedSpan, coverageFromJson, spanAt;
import '../../data/day_label.dart' show dayLabelOf, localDayEndSec;
import '../../l10n/date_text.dart';
import '../../data/triathlon_store.dart' show kTriathlonDoubleTapEventId;
import '../../data/db.dart';
import '../../data/journal_fields.dart';
import '../../data/local_repository.dart';
import '../../data/med_store.dart';
import '../../data/nutrition_store.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../state/locale_controller.dart';
import '../activity/catalogue.dart' show activityByName;
import '../profile/devices.dart'
    show DeviceFilter, DeviceOption, signalCandidates;
import '../profile/wearable_numbers.dart' show deviceScoreLabel, observationTitle;
import '../ui2.dart';
import 'home_screen.dart' show clockOfTs, prettyDay, repoOf;
import 'metric_detail.dart' show dayNavLabel, dayNavRow, detailScaffold, pickDay;

/// One thing that happened, at a time it is known to have happened at.
@immutable
class Moment {
  const Moment({
    required this.at,
    required this.title,
    required this.icon,
    this.color,
    this.until,
    this.detail = '',
    this.members = const <int>[],
  });

  /// Epoch seconds. The ONLY sort key — nothing on this page is ranked.
  final int at;

  /// Epoch seconds when this was a span rather than an instant.
  final int? until;

  final String title;
  final String detail;
  final IconData icon;

  /// The accent this line is drawn in, or NULL for a fact about the band
  /// rather than about the person — the charger, the restart, the wrist it was
  /// not on. Those render in muted ink, because a colour is a claim that the
  /// row belongs to a domain and none of them do.
  final Color? color;

  /// Epoch seconds of each event folded into this line, in order, when it is a
  /// run of the same band event (see [kEventRunGapSec]); empty for anything
  /// that stands alone. [MomentRow] opens a run to these.
  final List<int> members;
}

/// Something that was logged for this day and carries no time of day. Kept
/// apart from [Moment] by the type, so it cannot accidentally be placed.
@immutable
class DayNote {
  const DayNote(this.title, this.detail, this.icon);
  final String title, detail;
  final IconData icon;
}

/// Band events worth a line. Everything else the strap emits is about the
/// strap — bonds, flash writes, sync bookkeeping — and belongs on Devices, not
/// in somebody's day.
Map<int, (String, IconData)> _events(AppLocalizations? l) => {
  7: (l?.dayTimelineChargerOn ?? 'On the charger', LucideIcons.batteryCharging),
  8: (l?.dayTimelineChargerOff ?? 'Off the charger', LucideIcons.batteryFull),
  kTriathlonDoubleTapEventId: (l?.dayTimelineDoubleTap ?? 'You double-tapped the band', LucideIcons.hand),
  15: (l?.dayTimelineRestarted ?? 'The band restarted', LucideIcons.rotateCw),
  21: (l?.dayTimelineBatteryPackAttached ?? 'Battery pack attached',
      LucideIcons.batteryCharging),
  22: (l?.dayTimelineBatteryPackRemoved ?? 'Battery pack removed', LucideIcons.battery),
  57: (l?.dayTimelineAlarmWentOff ?? 'Alarm went off', LucideIcons.alarmClock),
};

/// The same band event closer to the last one than this is one run on the
/// timeline (double-taps, restarts, an alarm's snoozes).
const int kEventRunGapSec = 10 * 60;

/// An off-wrist gap shorter than this is a dropout, not an event in a day.
/// Listing every one of them would bury the four that mean something under
/// forty that mean the strap moved.
const int kMinOffWristMin = 15;

String _dur(num? minutes, AppLocalizations? l) {
  if (minutes == null) return '';
  final m = minutes.round();
  return presentationText(l, m < 60 ? '${m}m' : '${m ~/ 60}h ${m % 60}m');
}

String _momentDay(int timestamp) =>
    dayLabelOf(DateTime.fromMillisecondsSinceEpoch(timestamp * 1000));

String _momentEnd(int from, int to, AppLocalizations? l) {
  final day = _momentDay(to);
  final time = day == _momentDay(from)
      ? clockOfTs(to)
      : '${displayDay(day, l)} · ${clockOfTs(to)}';
  return l?.dayTimelineUntil(time) ?? 'until $time';
}

/// THE JOIN. Pure, so the ordering and the placement rules are testable
/// without a database or a frame.
///
/// [timeline] is `getDayTimeline`, [wear] is `getDayWear`. Everything else is
/// one store each. A source that returned nothing simply contributes nothing —
/// there is no placeholder for a domain the user does not use.
List<Moment> dayMoments({
  required Map<String, dynamic> timeline,
  Map<String, dynamic> wear = const {},
  List<FoodEntry> meals = const [],
  List<({String label, int at})> doses = const [],
  Map<String, JournalMetricValue> journal = const {},
  List<JournalFieldSpec> fields = const [],
  AppLocalizations? l,
}) {
  final out = <Moment>[];
  int? asInt(Object? v) => (v as num?)?.toInt();

  // Sleep. The onset normally sits in the PREVIOUS calendar day — a day's
  // sleep is the night that ended that morning — so it sorts to the top and
  // reads as what it is: you were already asleep when this day started.
  for (final s in (timeline['sleep'] as List?) ?? const []) {
    if (s is! Map) continue;
    final on = asInt(s['onset_ts']), off = asInt(s['wake_ts']);
    if (on == null || off == null) continue;
    out.add(
      Moment(
        at: on,
        until: off,
        title: l?.dayTimelineAsleep ?? 'Asleep',
        detail: '${_momentEnd(on, off, l)} · ${_dur((off - on) / 60, l)}',
        icon: LucideIcons.moon,
        color: C.blue,
      ),
    );
  }

  for (final n in (timeline['naps'] as List?) ?? const []) {
    if (n is! Map) continue;
    final on = asInt(n['start']), off = asInt(n['end']);
    if (on == null) continue;
    out.add(
      Moment(
        at: on,
        until: off,
        title: l?.dayTimelineNap ?? 'Nap',
        detail: [
          if (off != null) _momentEnd(on, off, l),
          if (n['duration_min'] is num) _dur(n['duration_min'] as num, l),
        ].join(' · '),
        icon: LucideIcons.bedDouble,
        color: C.indigo,
      ),
    );
  }

  for (final s in (timeline['sessions'] as List?) ?? const []) {
    if (s is! Map) continue;
    final on = asInt(s['start_ts']);
    if (on == null) continue;
    final type = s['type']?.toString();
    final act = activityByName(type);
    final bits = <String>[
      if (asInt(s['end_ts']) case final end?) _momentEnd(on, end, l),
      if (s['duration_min'] != null) _dur(s['duration_min'] as num?, l),
      if (s['avg_hr'] != null) presentationText(l, '${s['avg_hr']} bpm avg').replaceAll(' bpm', '\u00a0bpm'),
    ];
    out.add(
      Moment(
        at: on,
        until: asInt(s['end_ts']),
        title:
            act?.localizedName(l) ??
          (type == null
              ? (l?.dayTimelineWorkout ?? 'Workout')
              : type.replaceAll('_', ' ')),
      detail: bits.join(' · '),
      icon: act?.icon ?? LucideIcons.dumbbell,
      color: act?.color ?? C.orange,
    ));
  }

  // Wear segments mark gaps in the band's records. They do not say why
  // the band stopped recording.
  for (final w in (wear['segments'] as List?) ?? const []) {
    if (w is! Map || w['on'] != false) continue;
    final on = asInt(w['start']), off = asInt(w['end']);
    final len = (w['len_min'] as num?) ?? (on != null && off != null ? (off - on) / 60 : null);
    if (on == null || len == null || len < kMinOffWristMin) continue;
    out.add(
      Moment(
        at: on,
        until: off,
        title: l?.dayTimelineBandOffWrist ?? 'Gap in band readings',
        detail: [if (off != null) _momentEnd(on, off, l), _dur(len, l)].join(' · '),
        icon: LucideIcons.watch,
      ),
    );
  }

  // The day's extremes. NOT anomalies — the highest and lowest reading a day
  // has is arithmetic, and calling it unusual would be a claim the number does
  // not support. What it is good for is a time to look at.
  final highs = timeline['highs'];
  if (highs is Map) {
    for (final e in [
      ('peak_hr', l?.dayTimelineHighestHr ?? 'Highest heart rate', LucideIcons.trendingUp),
      ('low_hr', l?.dayTimelineLowestHr ?? 'Lowest heart rate', LucideIcons.trendingDown),
    ]) {
      final h = highs[e.$1];
      final t = h is Map ? asInt(h['t']) : null;
      final v = h is Map ? h['v'] as num? : null;
      if (t == null || v == null) continue;
      out.add(Moment(
        at: t,
        title: e.$2,
        detail: '${v.round()}\u00a0${l?.activityLiveBpmUnit ?? 'bpm'}',
        icon: e.$3,
        color: C.red,
      ));
    }
  }

  // Events, de-duplicated: the strap delivers the same (id, ts) up to four
  // times, and a day with the charger on it should not read as four chargers.
  final seen = <String>{};
  final events = _events(l);
  final stream = <(int, int)>[]; // (ts, event id)
  for (final e in (timeline['events'] as List?) ?? const []) {
    if (e is! Map) continue;
    final id = asInt(e['event_id']), t = asInt(e['ts']);
    final def = id == null ? null : events[id];
    if (def == null || t == null || !seen.add('$id/$t')) continue;
    stream.add((t, id!));
  }
  // The same band event again and again (a ball sport sets the firmware's tap
  // detector off on every contact; a boot loop restarts it) is one span
  // carrying the band's own count, not one line per event burying the day.
  // A run is consecutive events of one kind, each under [kEventRunGapSec]
  // after the last; a different visible band event ends it, even at the same
  // second, so a charger that goes on and off is still told in order.
  stream.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    return c != 0 ? c : a.$2.compareTo(b.$2);
  });
  final simultaneous = <int, Set<int>>{};
  for (final e in stream) {
    (simultaneous[e.$1] ??= <int>{}).add(e.$2);
  }
  for (var i = 0; i < stream.length;) {
    final id = stream[i].$2;
    var j = i;
    while (j + 1 < stream.length &&
        stream[j + 1].$2 == id &&
        simultaneous[stream[j].$1]!.length == 1 &&
        simultaneous[stream[j + 1].$1]!.length == 1 &&
        stream[j + 1].$1 - stream[j].$1 < kEventRunGapSec) {
      j++;
    }
    final n = j - i + 1, from = stream[i].$1, to = stream[j].$1;
    final def = events[id]!;
    out.add(Moment(
      at: from,
      until: n > 1 ? to : null,
      title: def.$1,
      detail: n > 1
          ? '${_momentEnd(from, to, l)} · $n×'
          : '',
      icon: def.$2,
      members: n > 1 ? [for (var k = i; k <= j; k++) stream[k].$1] : const [],
    ));
    i = j + 1;
  }

  for (final m in meals) {
    final t = m.atTs;
    if (t == null) continue;
    final kcal = m.kcal;
    out.add(
      Moment(
        at: t,
        title: m.label.isEmpty ? localizedText(l, m.meal) : m.label,
        detail: [
          if (m.meal.isNotEmpty && m.label.isNotEmpty) localizedText(l, m.meal),
          // A bare occasion is complete as a log. It just has no energy on it,
          // and printing "0 kcal" for one is the fabrication this app refuses.
          if (kcal != null) '${kcal.round()} kcal',
        ].join(' · '),
        icon: LucideIcons.utensils,
        color: C.domFood,
      ),
    );
  }

  for (final d in doses) {
    out.add(Moment(
      at: d.at,
      title: d.label,
      detail: l?.dayTimelineDoseTaken ?? 'Dose taken',
      icon: LucideIcons.pill,
      color: C.purple,
    ));
  }

  // Timed journal fields — caffeine and alcohol carry the minute they last
  // landed, which is the sleep-relevant fact about both.
  final dayStart = asInt(timeline['day_start']);
  final specs = {for (final f in fields) f.key: f};
  journal.forEach((key, v) {
    final min = v.atMinuteOfDay;
    if (min == null || dayStart == null) return;
    final (label, reading) = _journalReading(l, key, v.value, specs[key]);
    // A wall-clock minute, so built on the calendar, not added as elapsed
    // seconds: on a 23- or 25-hour day that lands an hour off.
    final d = DateTime.fromMillisecondsSinceEpoch(dayStart * 1000);
    final at =
        DateTime(d.year, d.month, d.day, 0, min).millisecondsSinceEpoch ~/ 1000;
    out.add(
      Moment(
        at: at,
        title: label,
        // "last one at" is the stored meaning, and saying just "at" would turn a
        // total plus one timestamp into a single event that never happened.
        detail:
            '$reading · '
            '${l?.dayTimelineLastEntryTime ?? 'Time of last entry'}',
        icon: LucideIcons.notebookPen,
        color: C.domMind,
      ),
    );
  });

  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// A stored field key identifies a unit only when its definition is known.
(String, String) _journalReading(AppLocalizations? l, String key, double value,
    JournalFieldSpec? spec) {
  final label = spec == null
      ? localizedJournalTag(l, key.replaceAll('_', ' '))
      : spec.custom ? spec.label : localizedText(l, spec.label);
  final n = value == value.roundToDouble()
      ? value.round().toString()
      : displayFixed(value, 1, locale: l?.localeName);
  if (spec == null || (!spec.isRating && spec.unit.isEmpty)) {
    return (label, '$n · ${l?.timelineUnitUnknown ?? 'Unit or scale unknown'}');
  }
  if (spec.isRating) return (label, '$n / ${spec.format(spec.max)}');
  return (label, '$n ${spec.custom ? spec.unit : localizedText(l, spec.unit)}');
}

/// Logged for the day, with no time on it. Same sources, opposite branch.
List<DayNote> dayNotes({
  List<FoodEntry> meals = const [],
  Map<String, JournalMetricValue> journal = const {},
  List<JournalFieldSpec> fields = const [],
  List<Map<String, dynamic>> journalRows = const [],
  AppLocalizations? l,
}) {
  final out = <DayNote>[];
  for (final r in journalRows) {
    final note = (r['note'] as String?)?.trim() ?? '';
    // `tags_json`, not `tags` — the column holds a JSON list and a reader that
    // asked for the wrong name got null and silently dropped every tagged day
    // whose note was empty.
    final tags = <String>[];
    try {
      final j = jsonDecode((r['tags_json'] as String?) ?? '[]');
      if (j is List) tags.addAll([for (final t in j) t.toString()]);
    } catch (_) {/* a malformed row loses its tags, not the note */}
    if (note.isEmpty && tags.isEmpty) continue;
    out.add(
      DayNote(
        note.isEmpty ? (l?.dayTimelineTaggedTitle ?? 'Tagged') : note,
        tags.map((t) => localizedJournalTag(l, t)).join(' · '),
        LucideIcons.notebookPen,
      ),
    );
  }
  final specs = {for (final f in fields) f.key: f};
  journal.forEach((key, v) {
    if (v.atMinuteOfDay != null) return;
    final (label, reading) = _journalReading(l, key, v.value, specs[key]);
    out.add(DayNote(label, reading, LucideIcons.clipboardList));
  });
  for (final m in meals) {
    if (m.atTs != null) continue;
    out.add(
      DayNote(
        m.label.isEmpty ? localizedText(l, m.meal) : m.label,
        [
          if (m.meal.isNotEmpty) localizedText(l, m.meal),
          if (m.kcal != null) '${m.kcal!.round()} kcal',
        ].join(' · '),
        LucideIcons.utensils,
      ),
    );
  }
  return out;
}

// ═══════════════════ the day on one clock ═══════════════════
//
// The picture of the same day the list below is the writing of. One
// destination, two halves: the graph answers WHEN, the list answers WHAT, and
// neither is a second copy of the other.
//
// FOUR LANES, and the count is the design. Heart rate is the spine — it is the
// only thing this band measures all day at a rate worth drawing. Sleep is a
// band across the hours it covers. Workouts are blocks on the top edge.
// Movement is a strip along the floor. Everything else the day holds — meals,
// doses, notes, breathing, temperature, HRV — stays in the list rather than
// getting a lane, because ten labelled lanes is a chart nobody reads twice and
// the things that were left out are all better as a line of text with a time
// on it than as a shape.
//
// GAPS STAY GAPS. The band spends real hours off the wrist, and a line drawn
// across those hours is a measurement of somebody who was not wearing it. A
// minute with nothing in it breaks the curve AND changes the ground behind it,
// so an empty stretch reads as absent rather than as flat.

/// One slot per minute. A sample's index IS its clock time, which is what
/// makes every lane share one axis without any of them being resampled.
const int kDayMinutes = 1440;

/// The day, drawn. All four lanes on one time base, built once.
@immutable
class DayGraph {
  const DayGraph({
    this.hr = const [],
    this.movement = const [],
    this.rest = const [],
    this.work = const [],
    this.dayStart,
  });

  /// Epoch second of slot 0 — local midnight for a whole day, the window's
  /// first minute for a [window]. Null for a graph built without a day.
  final int? dayStart;

  /// Beats per minute, one slot per minute of the day, `null` where nothing
  /// was recorded.
  final List<double?> hr;

  /// Share of each minute spent moving, 0…1, `null` where nothing was
  /// recorded. Note the difference from a zero: 0 is a minute we watched you
  /// sit still, `null` is a minute we were not there for.
  final List<double?> movement;

  /// Asleep and naps, as (from, to) minute of the day.
  final List<(int, int, Color)> rest;

  /// Workouts, same units.
  final List<(int, int, Color)> work;

  int get slots => hr.length > movement.length ? hr.length : movement.length;

  bool get hasCurve => hr.any((v) => v != null);

  /// Minutes [lo, hi) of this graph, re-based so slot 0 is minute [lo]. Spans
  /// are clipped to the window, not dropped — a night that runs past the
  /// window's edge was still a night inside it.
  DayGraph window(int lo, int hi) {
    List<double?> cut(List<double?> l) =>
        l.sublist(lo.clamp(0, l.length), hi.clamp(0, l.length));
    List<(int, int, Color)> clip(List<(int, int, Color)> spans) => [
      for (final (a, b, col) in spans)
        if (b > lo && a < hi) (a.clamp(lo, hi) - lo, b.clamp(lo, hi) - lo, col),
    ];
    return DayGraph(
      hr: cut(hr),
      movement: cut(movement),
      rest: clip(rest),
      work: clip(work),
      dayStart: dayStart == null ? null : dayStart! + lo * 60,
    );
  }

  bool get isEmpty =>
      !hasCurve &&
      rest.isEmpty &&
      work.isEmpty &&
      !movement.any((v) => v != null);

  /// The stretches with nothing measured in them, as (from, to) minutes.
  ///
  /// EVERY lane has to be empty. A minute with movement but no heart rate was
  /// still a minute we were there for, and so was a minute inside a night or a
  /// workout — the span itself is the measurement, even where no curve was
  /// drawn over it. Marking those as unrecorded would put the two claims on
  /// top of each other and let the ground contradict the band.
  List<(int, int)> get unmeasured => gapsWithReadings();

  List<(int, int)> gapsWithReadings({Set<int> recordedMinutes = const {}, int offset = 0}) {
    final n = slots;
    final known = List<bool>.filled(n, false);
    for (final (a, b, _) in [...rest, ...work]) {
      for (var i = a; i < b && i < n; i++) {
        known[i] = true;
      }
    }
    final out = <(int, int)>[];
    int? from;
    for (var i = 0; i < n; i++) {
      final has = known[i] || recordedMinutes.contains(i + offset) ||
          (i < hr.length && hr[i] != null) ||
          (i < movement.length && movement[i] != null);
      if (has) {
        if (from != null) out.add((from, i));
        from = null;
      } else {
        from ??= i;
      }
    }
    if (from != null) out.add((from, n));
    return out;
  }
}

/// THE JOIN, for the picture. Pure, like [dayMoments] — the placement rules
/// are the thing worth testing and they need neither a database nor a frame.
///
/// [timeline] is `getDayTimeline`. Anything it did not carry contributes
/// nothing; there is no placeholder lane for a day with no workouts in it.
DayGraph dayGraph(Map<String, dynamic> timeline, {List<Object?>? hrOverride}) {
  final dayStart = (timeline['day_start'] as num?)?.toInt();
  if (dayStart == null || dayStart <= 0) return const DayGraph();
  // The day's REAL length. A spring-forward day is 23 h and a fall-back day is
  // 25 h, and a flat 1440 would drop the last hour of one of them — the same
  // bug day_label.dart exists to stop everywhere else.
  final end = localDayEndSec((timeline['date'] as String?) ?? '');
  final n = end == null || end <= dayStart
      ? kDayMinutes
      : ((end - dayStart) / 60).round();

  int? slot(Object? ts) {
    final t = (ts as num?)?.toInt();
    if (t == null) return null;
    final m = (t - dayStart) ~/ 60;
    return m < 0 || m >= n ? null : m;
  }

  final hr = List<double?>.filled(n, null);
  for (final e in hrOverride ?? (timeline['hr'] as List?) ?? const []) {
    if (e is! Map) continue;
    final i = slot(e['t']);
    final v = (e['v'] as num?)?.toDouble();
    // hr 0 is the pipeline's "no lock", not a heart that stopped.
    if (i == null || v == null || !v.isFinite || v <= 0) continue;
    hr[i] = v;
  }

  // The activity curve is 5-minute buckets. Each one fills its own five
  // minutes and no more — smearing it wider would put movement in minutes it
  // was never measured over.
  final movement = List<double?>.filled(n, null);
  for (final e in (timeline['activity'] as List?) ?? const []) {
    if (e is! Map) continue;
    final i = slot(e['t']);
    final v = (e['v'] as num?)?.toDouble();
    if (i == null || v == null || !v.isFinite) continue;
    for (var k = i; k < i + 5 && k < n; k++) {
      movement[k] = v;
    }
  }

  /// A span clipped to the day. A night's onset sits in the PREVIOUS calendar
  /// day, so it clips to midnight rather than being dropped — you were already
  /// asleep when this day started, and that is a fact about this day.
  (int, int, Color)? span(Object? from, Object? to, Color col) {
    final a = (from as num?)?.toInt(), b = (to as num?)?.toInt();
    if (a == null || b == null || b <= a) return null;
    final lo = ((a - dayStart) ~/ 60).clamp(0, n);
    final hi = ((b - dayStart) ~/ 60).clamp(0, n);
    return hi <= lo ? null : (lo, hi, col);
  }

  // A nap is asleep. It gets its own name in the list below, where the
  // distinction is worth a word; up here a second blue would be a second key
  // for the same fact.
  final rest = <(int, int, Color)>[
    for (final s in (timeline['sleep'] as List?) ?? const [])
      if (s is Map) ?span(s['onset_ts'], s['wake_ts'], C.blue),
    for (final s in (timeline['naps'] as List?) ?? const [])
      if (s is Map) ?span(s['start'], s['end'], C.blue),
  ];
  // ONE COLOUR FOR EVERY WORKOUT. The list below draws each activity in its
  // own, which is where that distinction is readable; up here it would be four
  // more hues on a chart whose whole job is to be glanced at, and a legend
  // swatch that lied about three quarters of the blocks.
  final work = <(int, int, Color)>[
    for (final s in (timeline['sessions'] as List?) ?? const [])
      if (s is Map) ?span(s['start_ts'], s['end_ts'], C.orange),
  ];

  return DayGraph(
      hr: hr, movement: movement, rest: rest, work: work, dayStart: dayStart);
}

// ═══════════════════ the screen ═══════════════════

class TimelineData {
  const TimelineData({
    this.day,
    this.days = const [],
    this.graph = const DayGraph(),
    this.moments = const [],
    this.notes = const [],
    this.raw,
  });

  final String? day;

  /// Every derived day, newest first — what [DayNav] steers over.
  final List<String> days;

  /// The same day as [moments], drawn.
  final DayGraph graph;
  final List<Moment> moments;
  final List<DayNote> notes;

  /// The raw `getDayTimeline` payload [graph] was built from — retained so a
  /// per-device selection can rebuild [graph] with `dayGraph(raw!,
  /// hrOverride: …)` without a second `getDayTimeline` call (M6 §7.3).
  final Map<String, dynamic>? raw;

  // One decode of each day bundle per load, not one per getter (see
  // LocalRepository.sharingDayReads).
  static Future<TimelineData> load(
    LocalRepository repo, {
    String? want,
    AppLocalizations? l,
  }) =>
      repo.sharingDayReads(() => _read(repo, want, l));

  static Future<TimelineData> _read(
      LocalRepository repo, String? want, AppLocalizations? l) async {
    final days = await repo.availableDays();
    final today = await repo.getToday();
    final day = pickDay(
        days, want, (today['status'] as Map?)?['today_day']?.toString());
    if (day == null) return TimelineData(days: days);

    final timeline = await repo.getDayTimeline(day);
    final wear = await repo.getDayWear(day);
    final fields = await repo.getJournalFields();
    final journal = await repo.getJournalMetrics(day);
    final db = await LocalDb.instance;
    final meals = await NutritionDb.entriesForDay(db, day);
    final notes = await LocalDb.journalRows(sinceDaysEpoch: day);

    // Doses: one row per (medication, slot), and only the ones actually taken
    // carry a clock. A skipped dose is a real fact with no time attached, so it
    // is not on the axis — see the note at the top of this file.
    final defs = {for (final d in await MedDb.defs(db, activeOnly: false)) d.key: d};
    final taken = <({String label, int at})>[];
    (await MedDb.dosesForDay(db, day)).forEach((key, slots) {
      for (final row in slots.values) {
        final ts = (row['taken_ts'] as num?)?.toInt();
        if (ts == null) continue;
        taken.add((label: defs[key]?.label ?? key, at: ts));
      }
    });

    // WHAT OTHER SOURCES SAY about this day (M6). Gated on isNotEmpty being
    // the ONLY behaviour change: zero rows today, on every install, so the
    // list below is empty and this section renders nothing.
    final observations =
        await timelineObservations(await repo.getDayObservations(day),
            date: day);
    // A weighing's BMI is ours, off its weight and the profile's height:
    // only a scale whose flag is on crosses over (rule R6).
    final bmiScales = await bmiScalesOf(observations);
    final profile = bmiScales.isNotEmpty ? await repo.getProfile() : null;
    final heightCm = profile?['height_cm'] as num?;
    final weightKg = profile?['weight_kg'] as num?;

    return TimelineData(
      day: day,
      days: days,
      graph: dayGraph(timeline),
      raw: timeline,
      moments: dayMoments(
        timeline: timeline,
        wear: wear,
        meals: [for (final m in meals) m.sanitised],
        doses: taken,
        journal: journal,
        fields: fields,
        l: l,
      ),
      notes: [
        ...dayNotes(
          meals: [for (final m in meals) m.sanitised],
          journal: journal,
          fields: fields,
          journalRows: [for (final r in notes) if (r['date'] == day) r],
          l: l,
        ),
        // ONE ROW PER OBSERVATION. Attribution always shown and never
        // abbreviated — a vendor number rendered without its source is a
        // number the user will read as ours. No tier, no confidence, no
        // dot — Observation deliberately carries none. A vendorKey renders
        // verbatim ('BioCharge' stays 'BioCharge'; mapping it onto one of
        // our keys is the worst available mistake here).
        // `observation.value` is nullable and an import preserves that, so the
        // value clause is dropped rather than interpolated — a null renders as
        // the literal "null", which reads as a measurement.
        // A device's daily mean is stored unrounded: one decimal at most
        // here. A snake_case name reads as words ('spo2_avg' is 'Spo2 avg'),
        // still the device's own name, never one of ours.
        for (final r in observations) ...[
          DayNote(
            measurementTitle(
                l, (r['vendor_key'] as String?) ?? (r['key'] as String?) ?? ''),
            r['value'] == null
                ? '${r['attribution']}'
                : '${observationValue(r['value'] as num)}${(r['unit'] as String?)?.isNotEmpty == true ? ' ${r['unit']}' : ''} · ${r['attribution']}',
            LucideIcons.tag,
          ),
          if (bmiOf(
                  r['key'] == 'weight' &&
                          bmiScales.contains(r['device_id']) &&
                          r['value'] is num &&
                          nearWeight(r['value'] as num, weightKg)
                      ? r['value'] as num?
                      : null,
                  heightCm)
              case final bmi?)
            DayNote(measurementTitle(l, 'bmi'),
                '${bmi.toStringAsFixed(1)} kg/m² · ${r['attribution']}',
                LucideIcons.tag),
        ],
      ],
    );
  }
}

/// An observation's title: a health measurement's own key (ours, or the
/// scale's impedance) worded; any other name as [observationTitle] reads it.
String measurementTitle(AppLocalizations? l, String name) => switch ((l, name)) {
  (final l?, 'weight') => l.journalComposeWeightLabel,
  (final l?, 'body_temp') => l.phoneImportBodyTemp,
  (final l?, 'impedance') => deviceScoreLabel(l, name),
  (_, 'bmi') => 'BMI',
  _ => observationTitle(name),
};

/// A stored observation's value: whole, or to one decimal.
String observationValue(num v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

class DayTimelineScreen extends StatefulWidget {
  const DayTimelineScreen({super.key, this.day, this.data});

  /// The day to open. Null means the newest derived one.
  final String? day;
  final TimelineData? data;

  @override
  State<DayTimelineScreen> createState() => _DayTimelineScreenState();
}

class _DayTimelineScreenState extends State<DayTimelineScreen> {
  TimelineData? _d;
  bool _loading = true;
  String? _day;

  /// The last read threw. Without it a failed day step drew the previous
  /// day's timeline under the new date, and a failed first read drew an empty
  /// day.
  bool _failed = false;

  /// The devices that could serve `hr` on this screen — registry-only, no
  /// query. Empty on every single-device install, which keeps the filter row
  /// absent (M6 §7.3).
  List<DeviceOption> _candidates = const [];

  /// The device whose own curve [_d]'s graph is drawn from, or null for the
  /// merged one. Cleared on every day change — a device selection is about
  /// the day on screen.
  String? _device;
  bool _deviceBounded = false;
  String? _deviceOldest;

  // `TimelineData` bakes `AppLocalizations` strings into `moments`/`notes` at
  // load time (see `TimelineData.load`), so a language switch while this
  // screen is alive would otherwise leave it showing the old locale until
  // something else (a day change, a revision bump) happens to reload it.
  // Sentinel so the system-default locale (`code == null`) is not mistaken
  // for "never seen yet" on the first pass.
  static const Object _localeUnset = Object();
  Object? _seenLocale = _localeUnset;

  /// Bumped on every `_load()` call so an OLDER one that resolves after a
  /// NEWER one (a locale change firing while a day-nav load is still in
  /// flight) can tell it lost the race and must not overwrite fresher data.
  int _loadToken = 0;

  /// The same guard for the per-device chart read, which awaits on its own.
  /// Bumped by `_load()` too, so a day change also invalidates a device
  /// request still in flight — otherwise the older response landed last and
  /// rebuilt `_d` from the PREVIOUS day's raw.
  int _deviceToken = 0;

  @override
  void initState() {
    super.initState();
    _day = widget.day;
    if (widget.data != null) {
      _d = widget.data;
      _loading = false;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // `code` alone misses a SYSTEM locale change while it is null (no
    // in-app override) — see the same fix in RevisionReload.
    final Object localeKey;
    try {
      final code = context.watch<LocaleController>().code;
      localeKey = code ?? Localizations.localeOf(context);
    } catch (_) {
      return;
    }
    if (identical(_seenLocale, _localeUnset)) {
      _seenLocale = localeKey;
    } else if (_seenLocale != localeKey && widget.data == null) {
      _seenLocale = localeKey;
      _load();
    }
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    _deviceToken++;
    final repo = repoOf(context);
    if (repo == null) {
      if (mounted && token == _loadToken) setState(() => _loading = false);
      return;
    }
    final l = AppLocalizations.of(context);
    try {
      final d = await TimelineData.load(repo, want: _day, l: l);
      // A device's own HR curve needs HR of either cadence: a ring's 5-minute
      // history draws as well as a band's 1 Hz stream.
      final candidates = mounted
          ? _anyHrCandidates(context, context.read<AppState>())
          : const <DeviceOption>[];
      if (mounted && token == _loadToken) {
        setState(() => (
          _d = d,
          _candidates = candidates,
          _device = null,
          // Cleared WITH `_device`. Left behind, the bounded-history message
          // and its oldest-day marker outlived the selection that produced
          // them and rendered against no selected device at all.
          _deviceBounded = false,
          _deviceOldest = null,
          _loading = false,
          _failed = false,
        ));
      }
    } catch (_) {
      if (mounted && token == _loadToken) {
        setState(() => (_loading = false, _failed = true));
      }
    }
  }

  Future<void> _selectDevice(String? id) async {
    final token = ++_deviceToken;
    final d = _d;
    final day = _day ?? d?.day;
    if (d?.raw == null || day == null) return;
    if (id == null) {
      setState(() {
        _device = null;
        _deviceBounded = false;
        _deviceOldest = null;
        _d = TimelineData(
          day: d!.day,
          days: d.days,
          graph: dayGraph(d.raw!),
          moments: d.moments,
          notes: d.notes,
          raw: d.raw,
        );
      });
      return;
    }
    final repo = repoOf(context);
    if (repo == null) return;
    final Map<String, Object?> c;
    try {
      c = await repo.getDeviceChart('hr', deviceId: id, date: day);
    } catch (_) {
      // A failed read leaves the graph and the selection exactly as they were:
      // the alternative is an empty chart under a device pill, which claims
      // that device recorded nothing.
      return;
    }
    // A newer selection (another device, or a day change through `_load`)
    // started while this read was in flight, so this answer is about a
    // timeline that is no longer on screen.
    if (!mounted || token != _deviceToken) return;
    final bounded = c['bounded'] == true;
    setState(() {
      _device = id;
      _deviceBounded = bounded;
      _deviceOldest = c['oldest'] as String?;
      _d = TimelineData(
        day: d!.day,
        days: d.days,
        graph: bounded
            ? const DayGraph()
            : dayGraph(d.raw!, hrOverride: c['points'] as List?),
        moments: d.moments,
        notes: d.notes,
        raw: d.raw,
      );
    });
  }

  void _goDay(String day) {
    setState(() {
      _day = day;
      _loading = true;
      _failed = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext c) {
    final d = _d ?? const TimelineData();
    final l = AppLocalizations.of(c);
    return detailScaffold(c, l?.dayTimelineTitle ?? 'Breakdown of your day',
        allowTitleWrap: true,
        sub: d.day != null && d.days.length < 2
            ? (bigText(c) ? displayDay(d.day, l) : dayNavLabel(d.day, l))
            : l?.dayTimelineSub ?? 'MIDNIGHT TO MIDNIGHT', [
      ...dayNavRow(_day ?? d.day, d.days, _goDay),
      if (_loading) ...[
        const SizedBox(height: S.x8),
        const Center(child: CircularProgressIndicator.adaptive()),
      ] else if (_failed) ...[
        const SizedBox(height: S.x2),
        StatusCard(
          (_day ?? d.day) == null
              ? (l?.wellnessLoadFailedTitle ?? 'This could not be read')
              : (l?.homeDayLoadFailedTitle(prettyDay(_day ?? d.day, l)) ??
                  '${prettyDay(_day ?? d.day, l)} could not be read'),
          l?.homeLoadFailedBody ??
              'The stored day failed to load. Nothing was deleted — this is a '
                  'read that went wrong, not missing data.',
          fix: l?.homeTryAgain ?? 'Try again',
          icon: LucideIcons.databaseZap,
          onFix: () {
            setState(() => (_loading = true, _failed = false));
            _load();
          },
        ),
      ] else ...[
        if (_candidates.length >= 2) ...[
          const SizedBox(height: S.x2),
          DeviceFilter(
            options: _candidates,
            selected: _device,
            onSelect: _selectDevice,
          ),
          if (_deviceBounded)
            Padding(
              padding: const EdgeInsets.only(top: S.x2),
              child: Text(
                l?.dayTimelineDeviceBounded(_deviceOldest ?? '') ??
                    'Per-device detail is kept for recent days only. Before '
                        '${_deviceOldest ?? ''} we know which device recorded, '
                        'not what it said.',
                style: F.over.copyWith(color: P.of(c).ink3),
              ),
            ),
          const SizedBox(height: S.x2),
        ],
        ...timelineBody(c, d, fineDetail: _device == null && widget.data == null),
      ],
    ]);
  }
}

String _gapTimes(int from, int to, AppLocalizations? l, {bool repeated = false}) {
  final first = DateTime.fromMillisecondsSinceEpoch(from * 1000);
  final end = DateTime.fromMillisecondsSinceEpoch(to * 1000);
  final showZone = repeated || first.timeZoneOffset != end.timeZoneOffset;
  final startTime = clockOfTs(from) + (showZone ? ' ${first.timeZoneName}' : '');
  final endTime = clockOfTs(to) + (showZone ? ' ${end.timeZoneName}' : '');
  final endDay = dayLabelOf(end);
  return dayLabelOf(first) == endDay
      ? '$startTime–$endTime'
      : '$startTime – ${displayDay(endDay, l)} $endTime';
}

/// The graph, or nothing.
///
/// NOTHING when there is no heart-rate curve: the curve is what the y axis is
/// for, and a frame with an axis and no line under it reads as a measurement
/// of zero. A day like that is entirely carried by the list underneath, which
/// is the right shape for it — a handful of things that happened, in order.
///
/// [zoomed] draws a window of the day: clock-time x labels, and a frame that
/// says "no heart rate here" instead of vanishing, so the zoom control under
/// it stays reachable. [fine] is a per-second curve over the same window,
/// drawn instead of the per-minute one when the raw rows still exist.
Widget? dayGraphCard(BuildContext c, DayGraph g,
    {bool zoomed = false, List<double?>? fine, String? footnote, List<(int, int)>? gaps}) {
  if (!g.hasCurve && !zoomed) return null;
  final p = P.of(c);
  final l = AppLocalizations.of(c);
  final n = g.slots;
  double at(int m) => n <= 0 ? 0 : m / n;
  final curve = fine ?? g.hr;
  final axis = AxisSpec.of([for (final v in curve) ?v], ticks: 3);
  if (axis == null && !zoomed) return null;
  final start = g.dayStart;
  final midnight = start == null ? null : DateTime.fromMillisecondsSinceEpoch(start * 1000);
  final wholeDay = !zoomed && !bigText(c) && n == kDayMinutes &&
      midnight?.hour == 0 && midnight?.minute == 0;

  final asleep = p.on(C.blue), workout = p.on(C.orange);
  final missing = gaps ?? g.unmeasured;
  return Surface(
    child: ChartFrame(
      title: l?.dayTimelineHeartRateTitle ?? 'Heart rate',
      unit: 'bpm',
      height: axis == null ? 80 : 200,
      yAxis: axis,
      // Three, and only three, because ChartFrame lays the first flush left,
      // the last flush right and the rest centred — which puts a middle label
      // exactly on the middle of the plot and a five-label row 5 % out.
      xLabels: start == null
          ? const []
          : wholeDay
              ? [
                  l?.dayTimelineMidnight ?? 'Midnight',
                  l?.dayTimelineNoon ?? 'Noon',
                  l?.dayTimelineMidnight ?? 'Midnight',
                ]
              : [
                  clockOfTs(start),
                  clockOfTs(start + n * 30),
                  clockOfTs(start + n * 60),
                ],
      footnote: footnote,
      empty: axis == null
          ? NoData(
              message: l?.dayTimelineZoomNoHr ?? 'No heart rate in this stretch')
          : null,
      legend: [
        if (g.rest.isNotEmpty) (l?.dayTimelineAsleep ?? 'Asleep', asleep),
        if (g.work.isNotEmpty) (l?.dayTimelineWorkout ?? 'Workout', workout),
        if (g.movement.any((v) => v != null))
          (l?.dayTimelineMoving ?? 'Moving', p.on(C.domMove)),
        if (missing.isNotEmpty && axis != null)
          (
            [
              l?.dayTimelineNotRecorded ?? 'Not recorded',
              if (!zoomed && start != null && missing.length == 1)
                _gapTimes(start + missing.single.$1 * 60, start + missing.single.$2 * 60, l),
            ].join(' · '),
            p.card2,
          ),
      ],
      series: curve,
      child: Stack(children: [
        Positioned.fill(
          child: CustomPaint(
            size: Size.infinite,
            painter: DayLanes(
              p: p,
              gaps: [for (final (a, b) in missing) (at(a), at(b))],
              rest: [
                for (final (a, b, _) in g.rest) (at(a), at(b), asleep),
              ],
              work: [
                for (final (a, b, _) in g.work) (at(a), at(b), workout),
              ],
              movement: g.movement,
            ),
          ),
        ),
        Positioned.fill(
          child: CustomPaint(
            size: Size.infinite,
            // No fill under the line: the area would swallow the bands behind
            // it, and the bands are the half of this picture the curve cannot
            // say on its own.
            painter: !zoomed && axis != null
                ? RangeOverview(curve, axis, p.on(C.red))
                : LineChart(curve, p.on(C.red), fill: false, axis: axis),
          ),
        ),
      ],
    ),
    ),
  );
}

/// Per-second rows longer than this are not fetched: the chart is a few
/// hundred pixels wide, and past two hours a second-by-second line is drawn
/// at the same density as the stored per-minute one.
const int kFineWindowMinutes = 120;

/// [rows] (`rec_ts`, `hr`, `device_id`) as one slot per second of
/// [fromSec, toSec), `null` where nothing was recorded. hr 0 is "no lock",
/// never a reading. [owners] is the day's stored HR ownership: a second some
/// device owns takes only that device's row, the same pick the stored curve
/// made, so two devices on one second never race for the slot.
List<double?> perSecondHr(
    List<Map<String, Object?>> rows, int fromSec, int toSec,
    {List<OwnedSpan> owners = const []}) {
  final out = List<double?>.filled(toSec > fromSec ? toSec - fromSec : 0, null);
  for (final r in rows) {
    final t = (r['rec_ts'] as num?)?.toInt();
    final v = (r['hr'] as num?)?.toDouble();
    if (t == null || v == null || !v.isFinite || v <= 0) continue;
    final owner = owners.isEmpty ? null : spanAt(owners, t)?.deviceId;
    if (owner != null &&
        owner != ((r['device_id'] as String?) ?? LocalDb.kPrimaryDeviceId)) {
      continue;
    }
    final i = t - fromSec;
    if (i >= 0 && i < out.length) out[i] = v;
  }
  return out;
}

/// The day chart plus a range control under it. The whole day is the stored
/// per-minute curve, which is kept for every derived day. Zoomed to two hours
/// or less it re-reads the band's per-second rows — those are pruned a few
/// days behind the newest sync, so on an older day it says it is still
/// showing minutes rather than pretending to more detail.
class _DayGraphZoom extends StatefulWidget {
  const _DayGraphZoom(this.graph,
      {super.key, this.fineDetail = true, this.owners = const []});

  final DayGraph graph;
  final bool fineDetail;

  /// The day's HR ownership spans, empty on a one-device day.
  final List<OwnedSpan> owners;

  @override
  State<_DayGraphZoom> createState() => _ZoomState();
}

class _ZoomState extends State<_DayGraphZoom> {
  RangeValues? _range;
  TimeOfDay? _selectedClock;
  List<int> _selectedSlots = const [];
  List<double?>? _fine;

  /// Set once a fine read for the current range came back empty.
  bool _fineMissing = false;
  int _token = 0;

  @override
  void didUpdateWidget(_DayGraphZoom old) {
    super.didUpdateWidget(old);
    if (!identical(old.graph, widget.graph) ||
        old.fineDetail != widget.fineDetail) {
      _range = null;
      _selectedClock = null;
      _selectedSlots = const [];
      _fine = null;
      _fineMissing = false;
      _token++;
    }
  }

  (int, int) _bounds() {
    final n = widget.graph.slots;
    final r = _range;
    if (r == null) return (0, n);
    return (r.start.round().clamp(0, n), r.end.round().clamp(0, n));
  }

  Future<void> _chooseMinute() async {
    final graph = widget.graph;
    final start = graph.dayStart!;
    final (lo, hi) = _bounds();
    DateTime at(int i) => DateTime.fromMillisecondsSinceEpoch((start + i * 60) * 1000);
    final selected = await pickTime(
      context: context,
      initialTime: _selectedClock ?? TimeOfDay.fromDateTime(at((lo + hi) ~/ 2)),
      helpText: AppLocalizations.of(context)?.timelineJumpTime ?? 'Go to time',
    );
    if (!mounted || selected == null || !identical(widget.graph, graph)) return;
    // Use real slots: clocks can repeat or skip an hour on a DST transition.
    final slots = [
      for (var i = 0; i < graph.slots; i++)
        if (TimeOfDay.fromDateTime(at(i)) == selected) i,
    ];
    setState(() {
      _token++;
      _selectedClock = selected;
      _selectedSlots = slots;
      _fine = null;
      _fineMissing = false;
      _range = slots.isEmpty ? null : RangeValues(
        (slots.first - 30).clamp(0, graph.slots).toDouble(),
        (slots.last + 30).clamp(0, graph.slots).toDouble(),
      );
    });
    if (slots.isNotEmpty) await _readFine();
  }

  Future<void> _readFine() async {
    final token = ++_token;
    final (lo, hi) = _bounds();
    final start = widget.graph.dayStart;
    if (!widget.fineDetail ||
        start == null ||
        hi - lo > kFineWindowMinutes ||
        hi <= lo) {
      return;
    }
    final from = start + lo * 60, to = start + hi * 60;
    List<double?>? fine;
    try {
      final db = await LocalDb.instance;
      final rows = await db.rawQuery(
        'SELECT rec_ts, hr, device_id FROM decoded_onehz '
        'WHERE rec_ts >= ? AND rec_ts < ? AND hr > 0 AND ${derivableSourceSql()} '
        'ORDER BY rec_ts ASC',
        [from, to],
      );
      final s = perSecondHr(rows, from, to, owners: widget.owners);
      if (s.any((v) => v != null)) fine = s;
    } catch (_) {
      // No per-second rows is the same answer as pruned ones: minutes it is.
    }
    if (!mounted || token != _token) return;
    setState(() {
      _fine = fine;
      _fineMissing = fine == null;
    });
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final n = widget.graph.slots;
    final (lo, hi) = _bounds();
    final zoomed = lo > 0 || hi < n;
    final g = zoomed ? widget.graph.window(lo, hi) : widget.graph;
    final String note;
    if (_fine != null) {
      note = l?.dayTimelineZoomPerSecond ??
          'Every second the band recorded. Second-by-second readings are kept '
              'for recent days only.';
    } else if (_fineMissing || (zoomed && !widget.fineDetail)) {
      note = l?.dayTimelineZoomPerMinuteOnly ??
          '1-minute averages. No second-by-second readings are shown for this interval.';
    } else if (!zoomed && widget.graph.dayStart != null) {
      note = l?.timelineClockOverview ??
          'Each mark spans the minute averages in that interval. Choose a time to read one minute.';
    } else if (!zoomed) {
      note = l?.timelineRangeOverview ??
          'The marks span the minute averages recorded in each interval. Drag the handles to see the individual readings.';
    } else {
      note = l?.dayTimelineZoomPerMinute ??
          '1-minute averages. Drag the handles to zoom; two hours or less '
              'shows every second while it is still kept.';
    }
    // Fresh second-level samples can exist where the stored minute series has
    // no aggregate. Never describe a minute with a sample as a recording gap.
    final seconds = _fine;
    final recorded = <int>{
      if (seconds != null)
        for (var i = 0; i < seconds.length; i++)
          if (seconds[i] != null) lo + i ~/ 60,
    };
    final card = dayGraphCard(c, g, zoomed: zoomed, fine: seconds,
        gaps: g.gapsWithReadings(recordedMinutes: recorded, offset: lo),
        footnote: (g.hasCurve || seconds != null) ? note : null);
    final selectedGaps = _selectedSlots.isEmpty ? const <(int, int)>[] :
        widget.graph.gapsWithReadings(recordedMinutes: recorded);
    if (card == null || n < 2) return card ?? const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.graph.dayStart case final start?) ...[
          Align(alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _chooseMinute,
              icon: const HealthIcon(LucideIcons.heartPulse, size: 18),
              label: Text('${l?.dayTimelineHeartRateTitle ?? 'Heart rate'} · ${l?.timelineJumpTime ?? 'Go to time'}'),
            )),
          if (_selectedClock case final clock?) ...[
            if (_selectedSlots.isEmpty)
              Text('${clock.format(c)} · ${l?.dayTimelineNotRecorded ?? 'Not recorded'}',
                  style: F.body.copyWith(color: p.ink)),
            for (final slot in _selectedSlots)
              Builder(builder: (_) {
                final ts = start + slot * 60;
                final zone = _selectedSlots.length > 1
                    ? ' ${DateTime.fromMillisecondsSinceEpoch(ts * 1000).timeZoneName}' : '';
                final hr = slot < widget.graph.hr.length ? widget.graph.hr[slot] : null;
                final mean = hr != null && hr.isFinite && hr > 0 ? hr.round() : null;
                final average = '${l?.investigateMean ?? 'Mean'} · 1 ${l?.supplementMinb6c935 ?? 'min'}';
                final reading = mean != null ? '$mean bpm' : recorded.contains(slot)
                    ? '$average · —' : l?.dayTimelineNotRecorded ?? 'Not recorded';
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${clockOfTs(ts)}$zone · $reading',
                      style: F.body.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
                  if (mean == null)
                    for (final (from, to) in selectedGaps)
                      if (from <= slot && slot < to && to - from > 1)
                        Text('${l?.timelineRecordingGap ?? 'Recording gap'} · '
                            '${_gapTimes(start + from * 60, start + to * 60, l, repeated: _selectedSlots.length > 1)}',
                            style: F.cap.copyWith(color: p.ink2)),
                  if (mean != null)
                    Text(average,
                        style: F.cap.copyWith(color: p.ink2)),
                ]);
              }),
          ],
        ],
        // A selected minute and its measured gap bounds already describe a
        // wholly empty window. Keep the range control available for zooming out.
        if (_selectedSlots.isEmpty || !g.isEmpty || seconds != null) card,
        RangeSlider(
          values: RangeValues(lo.toDouble(), hi.toDouble()),
          min: 0,
          max: n.toDouble(),
          // Quarter-hour steps: fine enough to land on a workout, coarse
          // enough that a thumb can hit a two-hour window.
          divisions: n ~/ 15 > 0 ? n ~/ 15 : null,
          activeColor: p.on(C.red),
          labels: widget.graph.dayStart == null
              ? null
              : RangeLabels(
                  clockOfTs(widget.graph.dayStart! + lo * 60),
                  clockOfTs(widget.graph.dayStart! + hi * 60),
                ),
          semanticFormatterCallback: (v) => widget.graph.dayStart == null
              ? '${v.round()}'
              : clockOfTs(widget.graph.dayStart! + v.round() * 60),
          onChanged: (r) {
            if (r.end - r.start < 15) return;
            _token++;
            setState(() {
              _range = r;
              _selectedClock = null;
              _selectedSlots = const [];
              _fine = null;
              _fineMissing = false;
            });
          },
          onChangeEnd: (_) => _readFine(),
        ),
      ],
    );
  }
}

/// The page's body, given loaded data. Split out so the gallery can build every
/// state of it without a repository.
///
/// [fineDetail] allows the zoomed chart to read per-second rows; off while a
/// single device is selected, because those rows are not split by device.
List<Widget> timelineBody(BuildContext c, TimelineData d,
    {bool fineDetail = true}) {
  if (d.moments.length >= 4) {
    return [_IndexedTimeline(d, fineDetail: fineDetail, key: ValueKey(d.day))];
  }
  return _timelineSections(c, d, fineDetail);
}

class _IndexedTimeline extends StatefulWidget {
  const _IndexedTimeline(this.data, {required this.fineDetail, super.key});
  final TimelineData data;
  final bool fineDetail;

  @override
  State<_IndexedTimeline> createState() => _IndexedTimelineState();
}

class _IndexedTimelineState extends State<_IndexedTimeline> {
  final _anchors = <Moment, GlobalKey>{};

  Future<void> _jump() async {
    final byDay = <String, List<int>>{};
    final momentsByMinute = <int, List<Moment>>{};
    for (final m in widget.data.moments) {
      (momentsByMinute[m.at ~/ 60] ??= []).add(m);
    }
    for (final minute in momentsByMinute.keys.toList()..sort()) {
      (byDay[_momentDay(minute * 60)] ??= []).add(minute);
    }
    final l = AppLocalizations.of(context);
    DateTime local(int minute) => DateTime.fromMillisecondsSinceEpoch(minute * 60000);
    final hours = <(String, int, Duration), List<int>>{};
    final offsets = <(String, int), Set<Duration>>{};
    for (final day in byDay.entries) {
      for (final minute in day.value) {
        final time = local(minute);
        (hours[(day.key, time.hour, time.timeZoneOffset)] ??= []).add(minute);
        (offsets[(day.key, time.hour)] ??= {}).add(time.timeZoneOffset);
      }
    }
    String label(String day, int minute) {
      final time = local(minute);
      final repeated = offsets[(day, time.hour)]!.length > 1;
      return '${clockOfTs(minute * 60)}${repeated ? ' ${time.timeZoneName}' : ''}';
    }
    // For a busy day, pick the hour first. DST can give two hours the same name.
    List<int>? selectedHour;
    var query = '';
    final busy = byDay.values.any((day) => day.length > 24);
    bool matches(Moment m) => m.title.toLowerCase().contains(query);
    final moment = await showHealthSheet<Moment>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, update) =>
        SafeArea(top: false, child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(S.x4, 0, S.x4, S.x4 + MediaQuery.viewInsetsOf(sheet).bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(l?.timelineJumpTime ?? 'Go to time',
                  style: F.head.copyWith(color: P.of(sheet).ink))),
              CloseButton(onPressed: () => Navigator.pop(sheet)),
            ]),
            if (busy)
              TextField(
                decoration: InputDecoration(labelText: MaterialLocalizations.of(sheet).searchFieldLabel),
                onChanged: (v) => update(() {
                  query = v.trim().toLowerCase();
                  selectedHour = null;
                }),
              ),
            if (selectedHour != null)
              BackButton(onPressed: () => update(() => selectedHour = null)),
            for (final day in byDay.entries)
              if ((selectedHour == null || day.value.contains(selectedHour!.first)) &&
                  day.value.any((minute) => momentsByMinute[minute]!.any(matches))) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.x2),
                  child: Semantics(header: true, child: Text(displayDay(day.key, l),
                      style: F.cap.copyWith(color: P.of(sheet).ink2))),
                ),
                Wrap(spacing: S.x2, runSpacing: S.x1, children: [
                  if (day.value.length > 24 && selectedHour == null && query.isEmpty)
                    for (final hour in hours.entries.where((e) => e.key.$1 == day.key))
                      ActionChip(label: Text(hour.value.length == 1
                          ? label(day.key, hour.value.first)
                          : '${label(day.key, hour.value.first)} – ${clockOfTs(hour.value.last * 60)}'),
                        onPressed: () => update(() => selectedHour = hour.value)),
                  if (day.value.length <= 24 || selectedHour != null || query.isNotEmpty)
                    for (final minute in selectedHour ?? day.value)
                      for (final m in momentsByMinute[minute]!.where(matches))
                        OutlinedButton(
                          onPressed: () => Navigator.pop(sheet, m),
                          style: OutlinedButton.styleFrom(
                            alignment: AlignmentDirectional.centerStart,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x2),
                            shape: const RoundedRectangleBorder(borderRadius: R.rMd),
                          ),
                          child: Wrap(spacing: S.x2, children: [
                            Text(label(day.key, minute)),
                            Text(m.title, style: TextStyle(color: P.of(sheet).ink)),
                          ]),
                        ),
                ]),
              ],
          ]),
        )),
      ),
    );
    if (!mounted || moment == null) return;
    // A background reload can replace the Moment instances while the sheet
    // is open. Only land on a row that still represents the chosen event.
    final current = _anchors.containsKey(moment) ? moment : _anchors.keys
        .where((m) => m.at == moment.at && m.title == moment.title).firstOrNull;
    final target = _anchors[current]?.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(target, duration: motion(context, Motion.base));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jump = l?.timelineJumpTime ?? 'Go to time';
    final largeType = MediaQuery.textScalerOf(context).scale(1) > 2;
    final moments = widget.data.moments.toSet();
    _anchors.removeWhere((m, _) => !moments.contains(m));
    for (final m in moments) {
      _anchors.putIfAbsent(m, () => GlobalKey());
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const HealthIcon(LucideIcons.clock, size: 18),
          label: Text(largeType ? l?.logFoodTimeLabel ?? 'Time' : jump,
              semanticsLabel: jump),
          onPressed: _jump,
        )),
      ..._timelineSections(context, widget.data, widget.fineDetail, anchors: _anchors),
    ]);
  }
}

List<Widget> _timelineSections(BuildContext c, TimelineData d, bool fineDetail,
    {Map<Moment, GlobalKey>? anchors}) {
  final p = P.of(c);
  final l = AppLocalizations.of(c);
  final graph = d.graph.hasCurve
      ? _DayGraphZoom(d.graph,
          fineDetail: fineDetail,
          owners: coverageFromJson(d.raw?['hr_owner']),
          key: ValueKey(d.day))
      : null;
  final events = d.moments.isEmpty ? null : Surface(
    pad: const EdgeInsets.fromLTRB(S.x4, S.x2, S.x4, S.x2),
    child: Column(children: momentRows(c, d.moments, anchors: anchors)),
  );
  return [
    ?graph,
    if (events != null)
      graph == null
          ? events
          : Section(l?.dayTimelineWhatHappenedSection ?? 'What happened', events),
    if (events == null && d.notes.isEmpty && graph == null)
      StatusCard(
        l?.dayTimelineNothingRecordedTitle ?? 'No timeline entries',
        displayDay(d.day, l),
        icon: LucideIcons.circleSlash,
      ),
    if (d.moments.length > 1) ...[
      const SizedBox(height: S.x4),
      Text(
        l?.dayTimelinePatternsNote ??
            'Event order alone cannot establish cause.',
        style: F.over.copyWith(color: p.ink3, height: 1.5),
      ),
    ],
    if (d.notes.isNotEmpty) ...[
      if (events != null || graph != null) const SizedBox(height: S.x3),
      _UntimedEntries(d.notes,
          initiallyOpen: events == null, key: ValueKey((d.day, 'notes'))),
    ],
  ];
}

/// Local calendar dates group both the gallery sample and the full chronology.
List<Widget> momentRows(BuildContext c, List<Moment> moments, {Map<Moment, GlobalKey>? anchors}) {
  String? previousDay;
  final rows = <Widget>[];
  for (final m in moments) {
    final day = _momentDay(m.at);
    final anchor = anchors?[m];
    final row = MomentRow(m, startsDay: day != previousDay,
        key: m.members.isEmpty ? null : ValueKey((m.title, m.at)));
    previousDay = day;
    rows.add(anchor == null ? row : KeyedSubtree(key: anchor, child: row));
  }
  return rows;
}

class _UntimedEntries extends StatelessWidget {
  const _UntimedEntries(this.notes, {required this.initiallyOpen, super.key});
  final List<DayNote> notes;
  final bool initiallyOpen;

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    return Surface(
      pad: const EdgeInsets.symmetric(horizontal: S.x4),
      child: ExpansionTile(
        initiallyExpanded: initiallyOpen,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: S.x2),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text('${l?.timelineUntimedEntries ?? 'Entries without a time'} (${notes.length})',
            style: F.head.copyWith(color: p.ink)),
        children: [
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: S.x3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HealthIcon(n.icon, size: 17, color: p.ink3),
                  const SizedBox(width: S.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title,
                            style: F.body.copyWith(color: p.ink)),
                        if (n.detail.isNotEmpty)
                          Text(n.detail,
                              style: F.cap.copyWith(color: p.ink2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One line of the day. The time is the left column and everything aligns to
/// it, because the ONE thing this page is ordered by should be the one thing
/// you can scan.
class MomentRow extends StatefulWidget {
  const MomentRow(this.m, {this.startsDay = false, super.key});
  final bool startsDay;
  final Moment m;

  @override
  State<MomentRow> createState() => _MomentRowState();
}

class _MomentRowState extends State<MomentRow> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext c) {
    final m = widget.m, p = P.of(c);
    final stacked = bigText(c);
    final date = DateTime.fromMillisecondsSinceEpoch(m.at * 1000);
    final fullDay = displayDay(dayLabelOf(date), AppLocalizations.of(c));
    final largeType = MediaQuery.textScalerOf(c).scale(1) > 2;
    final shortDay = Text(
      largeType
          ? localizedDate(date, Localizations.localeOf(c).languageCode, pattern: 'Md')
          : MaterialLocalizations.of(c).formatShortMonthDay(date),
      style: F.cap.copyWith(color: p.ink2),
    );
    final clock = Text(clockOfTs(m.at), style: F.n17.copyWith(color: p.ink3));
    final icon = HealthIcon(m.icon, size: 17,
        color: m.color == null ? p.ink3 : p.on(m.color!));
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(m.title, style: F.body.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
        if (m.detail.isNotEmpty)
          Text(m.detail, style: F.cap.copyWith(color: p.ink2, height: 1.4)),
      ],
    );
    final chevron = m.members.isEmpty ? null : HealthIcon(
        _open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
        size: 17, color: p.ink3);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: S.x3),
      child: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Wrap(
                    spacing: S.x2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [clock, shortDay, if (!largeType) icon],
                  ),
                ),
                ?chevron,
              ]),
              const SizedBox(height: S.x1),
              description,
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: MediaQuery.textScalerOf(c).scale(74),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    clock, if (!widget.startsDay) shortDay,
                  ])),
              Padding(padding: const EdgeInsets.only(top: 2), child: icon),
              const SizedBox(width: S.x3),
              Expanded(child: description),
              ?chevron,
            ]),
    );
    final label = [
      '$fullDay, ${clockOfTs(m.at)}, ${m.title}',
      if (m.detail.isNotEmpty) m.detail,
    ].join('. ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.startsDay && !stacked)
          Padding(
            padding: const EdgeInsets.only(top: S.x2),
            child: Semantics(header: true, child: Text(fullDay,
                style: F.cap.copyWith(color: p.ink2, fontWeight: FontWeight.w600))),
          ),
        if (m.members.isEmpty)
          Semantics(header: stacked && widget.startsDay, label: label, excludeSemantics: true, child: row)
        else
          Semantics(
            label: label,
            header: stacked && widget.startsDay,
            button: true,
            expanded: _open,
            onTap: _toggle,
            excludeSemantics: true,
            child: Pressable(onTap: _toggle, child: row),
          ),
        if (_open)
          Padding(
            padding: EdgeInsets.only(
                left: stacked ? 0 : MediaQuery.textScalerOf(c).scale(74),
                bottom: S.x3),
            child: Wrap(
              spacing: S.x4,
              runSpacing: S.x1,
              children: [
                for (final t in m.members)
                  Text(clockOfTs(t), style: F.n17.copyWith(color: p.ink2)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Devices that can draw their own HR curve: those declaring 1 Hz HR, or
/// sparse HR (selectable either way; the reason a device is disabled is kept
/// only when it has neither).
List<DeviceOption> _anyHrCandidates(BuildContext c, AppState app) {
  final dense = signalCandidates(c, app, requires: {InputSignal.hr1Hz});
  final sparse = signalCandidates(c, app, requires: {InputSignal.hrSparse});
  return [
    for (final o in dense)
      o.selectable
          ? o
          : sparse.firstWhere((x) => x.deviceId == o.deviceId && x.selectable,
              orElse: () => o),
  ];
}
