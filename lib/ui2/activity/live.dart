// The live screens.
//
// Same interaction grammar — one shell, one clock, one pause/stop control —
// with a completely different middle. That difference is the point of the
// file: what the user is asked for depends on what nothing can measure.
//
//   MEASURED    route, journey, power        nothing to type; sensors do it
//   ENTERED     strength                     load, reps, RPE, rest
//               laps                         + LAP, pool length, stroke
//               flow                         pose, hold, breath
//               match                        score
//               interval                     rounds run themselves
//
// Nothing in here invents a measurement. [LiveFeed] is the seam to the band —
// every field nullable, and an absent one renders as a StatusCard rather than
// a zero. Calories are the one derived number, and they are derived from the
// activity's published MET and the user's weight (never from nothing), which
// is why they carry estimated confidence everywhere they appear.

import 'dart:async';
import 'dart:convert';
import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import '../presentation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:lucide_icons_flutter/lucide_icons.dart';

// The permission enum only — a pure value type, no geolocator call from this
// file. The rule this file keeps is no AppState and no LocalDb: the live
// screens describe a session, the caller owns it. Prefs is a synchronous
// key/value façade, not the app.
import '../../gps/gps_source.dart' show GpsPermissionStatus;
import '../../l10n/app_localizations.dart';
import '../../l10n/display_text.dart';
import '../../l10n/decimal_text.dart';
import '../../state/prefs.dart';
import '../../live/live_activity.dart';
import '../../state/units_controller.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../charts.dart';
import '../grammar.dart';
import '../studio.dart';
import '../paint_activity.dart';
import '../theme.dart';
import 'catalogue.dart';
import 'exercise_picker.dart';
import 'ghost.dart';
import 'summary.dart';
import 'growth_plan.dart';
import 'live_set_table.dart';
import 'strength_lift_label.dart';
import 'strength_measure.dart';
import 'personal_lifts.dart' show PersonalLift;
import 'lift_guide.dart';
import 'saved_workout_page.dart' show saveLiveTemplate;
import 'strength_increment.dart';
import 'strength_options.dart';
import 'strength_load_list.dart';
import 'strength_rep_range.dart';
import 'superset.dart';
import 'growth_review.dart';
import 'muscle_soreness.dart';

/// What the band and the phone know right now. Read once per tick.
///
/// There is no `watts`: nothing in this stack measures power (see [Arch]).
class LiveFeed {
  final int? hr;

  /// Spike-suppressed session peak, from the same accumulator the finished
  /// session banks — not `max(hr seen by this screen)`.
  final int? maxHr;
  final int? zone; // 1..5
  final int? calories;
  final double? strain;
  final double? distanceKm;
  final int? steps;
  final List<double> zoneMinutes; // five, Z1..Z5

  /// The stamp on the set [zoneMinutes] is binned with, and the ceiling it is
  /// 100 % of — `LiveWorkoutState.zoneSet`, pinned at session start. Carried so
  /// the summary this screen hands over on stop describes the same anchors the
  /// live bar was drawn against.
  final String? zoneSource;
  final num? zoneMaxHr;

  /// The five lower edges, in bpm, of that same set.
  final List<num>? zoneLowerBpm;

  /// Per-minute mean heart rate for the session so far, DENSE — one slot per
  /// session minute, `null` where the band recorded nothing.
  ///
  /// It has to carry the holes: `ActivityResult.hr` is `List<double?>` and the
  /// painter breaks its line at a null, so a compacted list here drew a band
  /// dropout as continuous and shifted every later reading earlier.
  ///
  /// The average of this IS the session average — a single instantaneous
  /// sample is not.
  final List<double?> hrCurve;
  final List<Offset> route;

  /// The latest GPS fix, or null before the first one. Real coordinates: the
  /// ghost race compares them with an old route, which [route] (normalised for
  /// drawing) can not do.
  final LatLng? position;

  /// Whether a route recorder is actually running and taking fixes. The
  /// catalogue's `gps` flag says an activity DESERVES a route; only this says
  /// one is being recorded.
  final bool gpsActive;

  /// Why no route is being recorded, when the reason is a location permission
  /// the user can still fix. Null when nothing is wrong. Without this a denied
  /// permission simply produced no map and no sentence.
  final GpsPermissionStatus? routeIssue;

  /// What to do about [routeIssue] — re-ask, or open Settings. It rides on the
  /// feed because the feed is the one thing every live screen already has, and
  /// the caller owns which of the two it is.
  final VoidCallback? onFixRoute;

  /// Whether the band is connected right now. An absent heart rate means one
  /// thing when the band is streaming and something else entirely when it
  /// dropped ten minutes ago.
  final bool bandConnected;

  const LiveFeed({
    this.hr,
    this.maxHr,
    this.zone,
    this.calories,
    this.strain,
    this.distanceKm,
    this.steps,
    this.zoneMinutes = const [],
    this.zoneSource,
    this.zoneMaxHr,
    this.zoneLowerBpm,
    this.hrCurve = const [],
    this.route = const [],
    this.position,
    this.gpsActive = false,
    this.routeIssue,
    this.onFixRoute,
    this.bandConnected = false,
  });

  static const none = LiveFeed();

  /// Mean of the per-minute curve — the session's real average heart rate,
  /// null until a full minute has been folded in.
  /// Over the minutes that HAVE a reading. A dropout must not be averaged in
  /// as a zero, and it must not divide by minutes that measured nothing.
  int? get avgHr {
    final v = [for (final x in hrCurve) ?x];
    if (v.isEmpty) return null;
    return (v.reduce((a, b) => a + b) / v.length).round();
  }
}

typedef LiveFeedSource = LiveFeed Function();

/// Ends the session the app started: stops the live engine, persists what the
/// user typed against the session id, and returns the result ENRICHED with
/// whatever the stores now hold (the GPS route, above all).
///
/// It returns a result rather than taking one so this file stays free of
/// `AppState` and `LocalDb` — the live screens describe a session, the caller
/// owns it. A screen built without one still runs; it just does not persist,
/// which is exactly what the widget tests want.
typedef SessionFinish = Future<ActivityResult> Function(ActivityResult draft);

/// Starts a session in the app before the live screen opens. Returns false if
/// the app refused (one is already running).
typedef SessionStart = Future<bool> Function(Activity a);

/// Previous and best set for one exercise — the two references a lifter
/// actually uses. Absent for a lift they have never logged.
class SetHistory {
  final LoggedSet? previous, best;
  final List<LoggedSet> completed;
  const SetHistory({this.previous, this.best, this.completed = const []});
}

/// Everything the activity screens need FROM the app, in one object.
///
/// Picker → setup → live is three constructors deep, and every one of these
/// used to be an optional parameter that no caller passed — which is how the
/// setup screen ended up saying "No band connected" while the band was
/// streaming. One object, threaded once, and a default that is honest about
/// having no app behind it (tests, previews).
class ActivityHost {
  /// The band and phone, read once per tick.
  final LiveFeedSource? feed;

  /// Opens a real session in the app. False means it refused — one is
  /// already running — and the live screen must not open.
  final SessionStart? onStart;

  /// Closes it, persists what was typed, and enriches the result.
  final SessionFinish? onFinish;

  /// Banks the sets logged SO FAR, on every change. A typed set is the one
  /// thing in a session that no sensor can reproduce, so it is written the
  /// moment it exists rather than at finish — the whole log used to live in
  /// widget state until the user pressed stop.
  final void Function(List<LoggedSet> sets)? onSets;

  /// Previous and best set per exercise key, from the user's own log.
  final Map<String, SetHistory> history;
  final Future<GrowthReview> Function()? loadReview;
  final Future<void> Function(String date, Map<MuscleArea, int?> changes)? saveSoreness;

  /// Whether the band is connected right now.
  final bool bandConnected;

  /// Whether a band is paired at all: with one, "not connected" is the
  /// answer; without one, there is no live heart rate to wait for.
  final bool bandPaired;

  /// One buzz on the band, best effort (silent with no band connected).
  final Future<void> Function()? buzz;

  /// Earlier sessions of an activity type that have a stored route, for the
  /// ghost picker. Absent means the feature is not offered.
  final GhostCandidatesLoader? ghostCandidates;

  /// A session's stored route points (the ghost's, or your own after the race).
  final GhostRouteLoader? ghostRoute;

  const ActivityHost({
    this.feed,
    this.onStart,
    this.onFinish,
    this.onSets,
    this.history = const {},
    this.loadReview,
    this.saveSoreness,
    this.bandConnected = false,
    this.bandPaired = true,
    this.buzz,
    this.ghostCandidates,
    this.ghostRoute,
  });

  /// No app behind the screens: they still render, nothing is persisted.
  static const none = ActivityHost();
}

// ══════════════ THE SESSION, ABOVE THE ROUTE ══════════════

/// The clock of [mine] while it is still the live draft (paused or not); null
/// once it is replaced or cleared.
@visibleForTesting
int? Function() ownDraftClock(LiveDraft mine) => () {
      final d = LiveDraft.current;
      return identical(d, mine) ? d!.elapsedSec : null;
    };

/// The running session's own state, held above the screen that draws it.
///
/// The live screen used to own every byte of a session. The header's
/// "Minimise" called `Navigator.maybePop` and an iOS back-swipe did the same,
/// so the sets, laps and score the user had typed died with the route while
/// `AppState.activeWorkout` stayed open — after which the app refused every
/// further workout and offered no way back into the one it was holding.
///
/// The entries live here instead, mirrored into Prefs on every change: a
/// minimised session outlives its route, and a killed process loses the
/// screen rather than the typing. [begin] is called by whoever starts the
/// session (setup), [clear] by whoever ends it. A screen built without a
/// draft — a test, a preview — simply has nothing to restore and nothing to
/// save, which is exactly the old behaviour.
class LiveDraft {
  static const _key = 'live.session_draft';

  /// The catalogue key of the activity being done, so the bar that reopens a
  /// minimised session knows which screen to build.
  final String activityKey;
  /// Null: an unversioned draft saved as false, which only meant "toggle off
  /// at setup" back when a private-by-default activity stayed private anyway.
  final bool? private;
  final double? weightKg;
  final DateTime startedAt;

  /// Interval config chosen on the setup screen — null for every archetype
  /// but [Track.interval], where 45/30/8 used to be a constant nothing let
  /// the user change.
  final int? workSec;
  final int? restSec;
  final int? rounds;

  /// Seconds banked in earlier pauses, and when the current pause began. The
  /// clock is wall time minus these, so it stays true across a long
  /// background spell or a relaunch instead of counting screen-on seconds.
  int pausedSec;
  DateTime? pausedAt;

  /// The archetype's own entries — sets, laps, score. Opaque here: whichever
  /// screen wrote a key is the one that reads it back.
  final Map<String, Object?> data;

  LiveDraft._(this.activityKey,
      {required this.startedAt,
      this.private,
      this.weightKg,
      this.workSec,
      this.restSec,
      this.rounds,
      this.pausedSec = 0,
      this.pausedAt,
      Map<String, Object?>? data})
      : data = data ?? <String, Object?>{};

  static LiveDraft? _current;
  static final _parked = <String, LiveDraft>{};
  static int get parkedCount {
    _loadDrafts();
    return _parked.length;
  }
  static Map<String, LiveDraft> get parked {
    _loadDrafts();
    return Map.unmodifiable(_parked);
  }

  static void _loadDrafts() {
    if (_loaded) return;
    _loaded = true;
    final raw = Prefs.getString(_key, '');
    _current = _decode(raw);
    _parked.clear();
    if (raw.isEmpty) return;
    try {
      final root = jsonDecode(raw);
      final saved = root is Map ? root['parked'] : null;
      if (saved is Map) {
        for (final entry in saved.entries) {
          final draft = _decode(jsonEncode(entry.value));
          if (draft != null && draft.pausedAt != null &&
              draft.data['session_id'] == entry.key) {
            _parked[entry.key as String] = draft;
          }
        }
      }
    } on FormatException {
      // A damaged record must never resume a different workout.
    }
  }

  /// One local-only preference holds the active draft and paused siblings.
  /// A failed switch keeps the old owner, including after a cold launch.
  static Future<bool> switchOwner(String? take, {String? park}) async {
    _loadDrafts();
    final pending = {..._parked};
    final before = _current;
    final next = take == null ? null : pending.remove(take);
    if (take != null && next == null) return false;
    if (park != null) {
      if (before == null || before.pausedAt == null ||
          before.data['session_id'] != park || pending.containsKey(park)) {
        return false;
      }
      pending[park] = before;
    } else if (before != null) {
      return false;
    }
    final encoded = _encode(next, pending);
    if (!await Prefs.setStringAcked(_key, encoded) ||
        !identical(before, _current) || Prefs.getString(_key, '') != encoded) {
      _save();
      return false;
    }
    _parked..clear()..addAll(pending);
    _current = next;
    return true;
  }

  static void forgetParked(String id) {
    _loadDrafts();
    if (_parked.remove(id) != null) _save();
  }

  static void clearAll() {
    _parked.clear();
    _loaded = true;
    _current = null;
    _save();
  }

  static bool _loaded = false;

  /// The session in progress, or null. Read from Prefs once per process, so a
  /// relaunch after a kill still finds a workout that was never finished.
  static LiveDraft? get current {
    _loadDrafts();
    return _current;
  }

  /// Open a draft for a session the app has just accepted.
  static LiveDraft begin(Activity a,
      {bool private = false,
      double? weightKg,
      int? workSec,
      int? restSec,
      int? rounds}) {
    _loadDrafts();
    _current = LiveDraft._(a.typeKey,
        startedAt: DateTime.now(),
        private: private,
        weightKg: weightKg,
        workSec: workSec,
        restSec: restSec,
        rounds: rounds);
    _save();
    return _current!;
  }

  /// Drop the in-memory copy WITHOUT touching what was written. The next read
  /// comes off Prefs again — which is what a relaunch after a kill does, and
  /// the only way to test that the entries actually survive one.
  @visibleForTesting
  static void debugForget() {
    _loaded = false;
    _parked.clear();
    _current = null;
  }

  /// The session is over (or was never really there).
  static void clear() {
    _loadDrafts();
    _current = null;
    _save();
  }

  int get pausedMillis {
    final remainder = data['pause_ms_remainder'];
    return pausedSec * 1000 +
        (remainder is int && remainder >= 0 && remainder < 1000 ? remainder : 0);
  }

  /// Wall-clock seconds this session has been running, pauses removed.
  int get elapsedSec {
    final v = ((pausedAt ?? DateTime.now()).difference(startedAt).inMilliseconds -
        pausedMillis) ~/ 1000;
    return v < 0 ? 0 : v;
  }

  void setPaused(bool on) {
    if (on) {
      pausedAt ??= DateTime.now();
    } else if (pausedAt != null) {
      final now = DateTime.now();
      final delta = now.difference(pausedAt!).inMilliseconds;
      final total = pausedMillis + (delta < 0 ? 0 : delta);
      pausedSec = total ~/ 1000;
      data['pause_ms_remainder'] = total % 1000;
      // Closed spans, kept so the ghost summary can take them out of the
      // route's raw timestamps (the route tracker runs through a pause).
      data['pauses'] = [
        ...(data['pauses'] as List? ?? const []),
        [pausedAt!.millisecondsSinceEpoch, now.millisecondsSinceEpoch],
      ];
      pausedAt = null;
    }
    _save();
  }

  /// Every pause so far as (start, end) epoch ms, the open one ending now.
  List<(int, int)> get pauseSpansMs => [
        for (final v in (data['pauses'] as List? ?? const []))
          if (v is List && v.length == 2)
            ((v[0] as num).toInt(), (v[1] as num).toInt()),
        if (pausedAt != null)
          (pausedAt!.millisecondsSinceEpoch,
              DateTime.now().millisecondsSinceEpoch),
      ];

  /// Record one of the archetype's entries. Written straight through — the
  /// point of the draft is that nothing waits for a "save".
  void put(String key, Object? value) => putAll({key: value});

  void putAll(Map<String, Object?> fields) {
    data.addAll(fields);
    _save();
  }

  static void _save() => Prefs.setString(_key, _encode(_current, _parked));

  static String _encode(LiveDraft? active, Map<String, LiveDraft> parked) {
    if (active == null && parked.isEmpty) return '';
    return jsonEncode({
      if (active != null) ..._record(active),
      if (parked.isNotEmpty) 'parked': parked.map((id, d) => MapEntry(id, _record(d))),
    });
  }

  static Map<String, Object?> _record(LiveDraft d) => {
          'a': d.activityKey,
          'v': 2,
          'private': d.private,
          'weight': d.weightKg,
          'work_sec': d.workSec,
          'rest_sec': d.restSec,
          'rounds': d.rounds,
          'start': d.startedAt.millisecondsSinceEpoch,
          'paused_sec': d.pausedSec,
          'paused_at': d.pausedAt?.millisecondsSinceEpoch,
          'data': d.data,
        };

  static LiveDraft? _decode(String raw) {
    if (raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final key = m['a'];
      final start = m['start'];
      if (key is! String || start is! num) return null;
      return LiveDraft._(
        key,
        startedAt: DateTime.fromMillisecondsSinceEpoch(start.toInt()),
        private: m['v'] == 2
            ? m['private'] == true
            : (m['private'] == true ? true : null),
        weightKg: (m['weight'] as num?)?.toDouble(),
        workSec: (m['work_sec'] as num?)?.toInt(),
        restSec: (m['rest_sec'] as num?)?.toInt(),
        rounds: (m['rounds'] as num?)?.toInt(),
        pausedSec: (m['paused_sec'] as num?)?.toInt() ?? 0,
        pausedAt: (m['paused_at'] as num?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                (m['paused_at'] as num).toInt()),
        data: (m['data'] as Map?)?.cast<String, Object?>(),
      );
    } catch (_) {
      // A draft we cannot read is a draft we do not have.
      return null;
    }
  }
}

/// The live screen for [a]. One switch, nine archetypes, six screens — route,
/// journey, power and basic all measure rather than ask, so they share one.
Widget liveFor(
  Activity a, {
  /// Null means the catalogue default. An explicit false wins over a
  /// private-by-default activity: the setup toggle flips either way.
  bool? private,
  double? weightKg,
  ActivityHost host = ActivityHost.none,

  /// Explicit interval config, from the setup screen that just chose it.
  /// Null falls back to [LiveDraft.current] (a resume/minimise, where the
  /// screen that reopens the session never chose anything itself) and then
  /// to the old 45/30/8 defaults.
  Map<String,int>? gymTargets,
  MuscleSoreness? soreness,
  String? extraLift,
  GymFocus? gymFocus,
  bool? gymEasy,
  List<String>? gymPlan,
  int? gymSets,
  int? intervalWorkSec,
  int? intervalRestSec,
  int? intervalRounds,

  /// The setup screen's buzz switch for this session. Null (a resume) reads the
  /// saved preference instead.
  bool? intervalBuzz,

  /// The session to race, chosen on the setup screen. Null falls back to the
  /// draft (a resume), then to no ghost.
  String? ghostId,
}) {
  final p = private ?? a.private;
  final feed = host.feed;
  final history = host.history;
  final onFinish = host.onFinish;
  return switch (archOf(a)) {
    Arch.strength => LiveStrength(a,
        gymTargets: gymTargets ?? _draftGymTargets(LiveDraft.current?.data['gym_targets']),
        soreness: soreness ?? MuscleSoreness.fromDraft(LiveDraft.current?.data['gym_soreness']),
        extraLift: extraLift ?? LiveDraft.current?.data['gym_extra_lift'] as String?,
        gymFocus: gymFocus ?? GymFocus.fromStored(LiveDraft.current?.data['gym_focus']),
        gymEasy: gymEasy ?? (LiveDraft.current?.data['gym_easy'] == true),
        gymPlan: gymPlan,
        gymSets: gymSets ?? LiveDraft.current?.data['gym_sets'] as int?,
        feed: feed,
        weightKg: weightKg,
        history: history,
        private: p,
        onFinish: onFinish,
        onSets: host.onSets),
    Arch.laps => LiveSwim(a,
        feed: feed, weightKg: weightKg, private: p, onFinish: onFinish),
    // MT-08: heat and cold have no poses, so no pose screen either.
    Arch.flow when thermalActivities.contains(a.name) => LiveMeasured(a,
        feed: feed, weightKg: weightKg, private: p, onFinish: onFinish),
    Arch.flow => LiveFlow(a,
        feed: feed, weightKg: weightKg, private: p, onFinish: onFinish),
    Arch.match => LiveMatch(a,
        feed: feed, weightKg: weightKg, private: p, onFinish: onFinish),
    Arch.interval => LiveInterval(a,
        feed: feed,
        weightKg: weightKg,
        private: p,
        onFinish: onFinish,
        buzz: host.buzz,
        workSec: intervalWorkSec ?? LiveDraft.current?.workSec ?? 45,
        restSec: intervalRestSec ?? LiveDraft.current?.restSec ?? 30,
        rounds: intervalRounds ?? LiveDraft.current?.rounds ?? 8,
        buzzOn: intervalBuzz),
    _ => LiveMeasured(a,
        feed: feed,
        weightKg: weightKg,
        private: p,
        onFinish: onFinish,
        buzz: host.buzz,
        ghostRoute: host.ghostRoute,
        ghostId: ghostId ?? LiveDraft.current?.data['ghost_id'] as String?),
  };
}

// ══════════════ THE SHELL ══════════════

class LiveShell extends StatefulWidget {
  final Activity a;
  final String subtitle;
  final bool private;
  final double? weightKg;

  /// The archetype's middle. Rebuilt every tick with elapsed seconds, unless
  /// [bodyFollowsClock] says it has nothing that changes with the clock.
  final Widget Function(BuildContext c, int elapsed) body;

  /// Whether [body] shows anything that moves with the clock or the band.
  /// False builds it once per rebuild of this shell and leaves the 1 Hz tick
  /// alone: a strength session is entirely typed, so ticking redrew a set list
  /// that cannot have changed, once a second, for the length of the workout.
  final bool bodyFollowsClock;

  /// Start at the top when switching between set entry and rest.
  final Key? bodyScrollKey;
  final VoidCallback? onPauseChanged;
  final VoidCallback? onFinishing;

  /// An action pinned above the transport controls, such as choosing the first
  /// strength exercise. It gets no clock: it is rebuilt when the screen
  /// that owns it changes, not on the tick.
  final Widget Function(BuildContext c)? footer;
  final Widget? headerAction;
  final Widget Function(BuildContext, int)? headerClock;

  /// What this session became, built when the user stops it.
  final ActivityResult Function(int elapsed) result;

  /// Hands the finished session to the app to be persisted, and takes back
  /// whatever the stores can add to it. Absent in tests and previews.
  final SessionFinish? onFinish;

  /// A card for the top of the summary, built from the saved result (the
  /// ghost race's comparison). Null for every session without one.
  final Widget? Function(ActivityResult saved, List<(int, int)> pausedMs)?
      summaryExtra;

  const LiveShell(
    this.a, {
    super.key,
    required this.body,
    required this.result,
    this.bodyFollowsClock = true,
    this.bodyScrollKey,
    this.onPauseChanged,
    this.onFinishing,
    this.subtitle = '',
    this.private = false,
    this.weightKg,
    this.footer,
    this.headerAction,
    this.headerClock,
    this.onFinish,
    this.summaryExtra,
  });

  @override
  State<LiveShell> createState() => LiveShellState();
}

class LiveShellState extends State<LiveShell> {
  /// Seeded from the draft, so reopening a minimised session — or relaunching
  /// after a kill — carries on from where the session actually is rather than
  /// from zero.
  ///
  /// A listenable rather than a field behind `setState`: the tick used to
  /// rebuild and re-lay-out this whole screen once a second for the length of
  /// a workout — header, transport controls and all — when the only thing that
  /// moves is the middle.
  late final ValueNotifier<int> clock =
      ValueNotifier<int>(LiveDraft.current?.elapsedSec ?? 0);
  int get elapsed => clock.value;
  bool _pausedWithoutDraft = false;
  bool get paused {
    final draft = LiveDraft.current;
    return draft == null ? _pausedWithoutDraft : draft.pausedAt != null;
  }
  Timer? _t;

  @override
  void initState() {
    super.initState();
    // The session clock is real time, not motion: it runs whether or not the
    // platform wants animation, and it stops in dispose so nothing outlives
    // the screen. With a draft it is READ from wall time rather than counted
    // in ticks — a screen that was backgrounded for ten minutes must not come
    // back ten minutes behind the session it is drawing.
    _t = Timer.periodic(Motion.tick, (_) {
      if (!mounted) return;
      final d = LiveDraft.current;
      if (d != null) {
        clock.value = d.elapsedSec;
      } else if (!paused) {
        clock.value++;
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    clock.dispose();
    super.dispose();
  }

  bool _finishing = false;

  Future<void> finish() async {
    // Stopping twice would stop the app's session twice and save the strength
    // log twice; the second tap must do nothing at all.
    if (_finishing) return;
    _finishing = true;
    widget.onFinishing?.call();
    _t?.cancel();
    final draft = widget.result(elapsed);
    // Read now: the draft is cleared before the summary is built.
    final pausedMs = LiveDraft.current?.pauseSpansMs ?? const <(int, int)>[];
    // The app writes the session, flushes the GPS tail and hands back what it
    // could add. A failure here must still land the user on their summary —
    // losing the screen is worse than losing the enrichment.
    var result = draft;
    // A throw here is `stopWorkout` or the strength write failing, which means
    // the session is NOT in the database. The summary still opens, because
    // losing the screen is worse — but it is told, so it can say so and offer
    // the retry instead of drawing a plausible summary of nothing.
    final onFinish = widget.onFinish;
    final mine = LiveDraft.current;
    Future<ActivityResult> Function()? retrySave;
    try {
      result = await onFinish?.call(draft) ?? draft;
    } catch (_) {
      result = draft;
      // Freeze its clock: left running, a later resume would read hours.
      mine?.setPaused(true);
      // The draft stays: it is the only durable copy of a session that is not
      // in the database. A retry that lands clears it.
      retrySave = onFinish == null
          ? null
          : () async {
              final saved = await onFinish(draft);
              // Only the draft this session owned; a newer session's stays.
              if (identical(LiveDraft.current, mine)) LiveDraft.clear();
              return saved;
            };
    }
    // Saved: the session is over, no draft to reopen and no resume bar.
    if (retrySave == null) LiveDraft.clear();
    if (!mounted) return;
    // Everything under the summary belongs to setting this session up —
    // picker, setup, the live screen itself. Back from a summary used to land
    // on "choose an activity", immediately after finishing one.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        // `justFinished` — TS-09's prompt is asked here and only here. On a
        // failed write `result` is the draft, which carries no session id, so
        // the prompt does not appear over a session that is not in the
        // database.
        builder: (_) => ActivitySummary(result,
            weightKg: widget.weightKg,
            onRetrySave: retrySave,
            ghost: retrySave == null ? widget.summaryExtra?.call(result, pausedMs) : null,
            justFinished: true),
      ),
      (r) => r.isFirst,
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final a = widget.a;
    final pauseAction = paused
        ? l?.activityLiveResumeLabel ?? 'Resume'
        : l?.activityLivePauseLabel ?? 'Pause';
    return Scaffold(
      backgroundColor: p.bg,
      body: StudioFade.safe(accent: C.domMove,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x5),
            child: Row(children: [
              // A real minimise: the session lives on [LiveDraft], not on this
              // route, so leaving the screen — by this chevron, by Android
              // back, or by an iOS edge-swipe — puts it away rather than
              // destroying it. The bar above the tab bar brings it back.
              Pressable(
                semanticLabel: l?.activityLiveMinimiseLabel ?? 'Minimise',
                onTap: () => Navigator.maybePop(c),
                child:
                    HealthIcon(LucideIcons.chevronDown, size: 24, color: p.ink3),
              ),
              Expanded(
                child: widget.headerClock != null
                    ? ValueListenableBuilder<int>(
                        valueListenable: clock,
                        builder: (context, seconds, _) =>
                            widget.headerClock!(context, seconds),
                      )
                    : Column(
                      children: [
                        Text(
                          a.displayName(c).toUpperCase(),
                          style: F.over.copyWith(color: p.ink2),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  if (widget.subtitle.isNotEmpty)
                    Text(widget.subtitle,
                        textAlign: TextAlign.center,
                        style: F.over.copyWith(color: p.ink3),
                        maxLines: bigText(c) ? 2 : 1,
                        overflow: TextOverflow.ellipsis),
                ]),
              ),
              if (widget.private)
                HealthIcon(LucideIcons.lock, size: 18, color: p.ink3),
              if (widget.headerAction != null) widget.headerAction!
              else if (!widget.private) const SizedBox(width: S.x5),
            ]),
          ),
          Expanded(
            // The tick reaches the body and stops there. A body that does not
            // follow the clock is handed through as `child`, which is the same
            // widget instance on every tick — so its whole subtree is skipped
            // rather than rebuilt — and the parts of it that DO move once a
            // second ask for the tick themselves, through [LiveTick].
            child: _LiveClock(
              clock,
              child: Builder(
                builder: (bc) => ValueListenableBuilder<int>(
                  valueListenable: clock,
                  child: widget.bodyFollowsClock
                      ? null
                      : widget.body(bc, clock.value),
                  builder: (bc2, e, child) => ListView(
                    key: widget.bodyScrollKey,
                    padding: const EdgeInsets.fromLTRB(S.x5, 0, S.x5, S.x4),
                    children: [child ?? widget.body(bc2, e)],
                  ),
                ),
              ),
            ),
          ),
          if (widget.footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(S.x5, S.x2, S.x5, 0),
              child: widget.footer!(c),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              bigText(c) ? S.x2 : S.x5, S.x3, bigText(c) ? S.x2 : S.x5, S.x5,
            ),
            child: _sessionActions(c, pauseAction, p),
          ),
        ]),
      ),
    );
  }

  Widget _sessionActions(BuildContext c, String pauseLabel, P p) {
    final l = AppLocalizations.of(c);
    final finishLabel = l?.activityLiveFinishAction ?? 'Finish';
    final pauseButton = _sessionAction(
      c, pauseLabel, paused ? LucideIcons.play : LucideIcons.pause,
      paused ? p.ink : p.card,
      paused ? p.onInk : p.ink,
      () => setState(() {
        final next = !paused;
        _pausedWithoutDraft = next;
        LiveDraft.current?.setPaused(next);
        widget.onPauseChanged?.call();
      }),
    );
    final finishButton = _sessionAction(
      c, finishLabel, LucideIcons.square, p.card, p.on(C.red), finish,
      semanticLabel: l?.activityLiveFinishSessionLabel ?? 'Finish session',
    );
    if (!bigText(c)) {
      return Row(children: [
        Expanded(flex: 5, child: pauseButton),
        const SizedBox(width: S.x2),
        Expanded(flex: 4, child: finishButton),
      ]);
    }
    double buttonWidth(String label) => TextPainter.computeWidth(
      text: TextSpan(text: label, style: F.head),
      textDirection: Directionality.of(c),
      textScaler: MediaQuery.textScalerOf(c),
      locale: Localizations.localeOf(c),
    ).ceilToDouble() + 2 * S.x1;
    return LayoutBuilder(builder: (_, constraints) {
      final finishWidth = buttonWidth(finishLabel);
      if (buttonWidth(pauseLabel) + S.x2 + finishWidth > constraints.maxWidth) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          pauseButton,
          const SizedBox(height: S.x1),
          finishButton,
        ]);
      }
      return Row(children: [
        Expanded(child: pauseButton),
        const SizedBox(width: S.x2),
        SizedBox(width: finishWidth, child: finishButton),
      ]);
    });
  }

  Widget _sessionAction(BuildContext c, String label, IconData icon,
      Color background, Color foreground, VoidCallback onTap, {String? semanticLabel}) {
    return Pressable(
      semanticLabel: semanticLabel ?? label,
      onTap: onTap,
      child: ExcludeSemantics(child: Container(
        constraints: BoxConstraints(minHeight: widget.a.track == Track.sets ? 48 : 60),
        padding: const EdgeInsets.symmetric(horizontal: S.x1, vertical: S.x2),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, borderRadius: widget.a.track == Track.sets ? R.rPill : R.rLg),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: S.x2,
          children: [
            if (!bigText(c)) HealthIcon(icon, size: 20, color: foreground),
            Text(label, textAlign: TextAlign.center, style: F.head.copyWith(color: foreground)),
          ],
        ),
      )),
    );
  }
}

/// The shell's clock, offered to the body without subscribing anyone to it.
/// Looked up with `getInheritedWidgetOfExactType` (see [LiveTick]) rather than
/// depended on, because depending on it is the 1 Hz whole-screen rebuild this
/// exists to avoid.
class _LiveClock extends InheritedWidget {
  final ValueNotifier<int> clock;
  const _LiveClock(this.clock, {required super.child});

  @override
  bool updateShouldNotify(_LiveClock old) => old.clock != clock;
}

/// The one part of a body that does follow the clock, in a body that mostly
/// does not. Outside a [LiveShell] it builds once at zero, which is what a
/// preview or a widget test wants.
class LiveTick extends StatelessWidget {
  final Widget Function(BuildContext c, int elapsed) builder;
  const LiveTick(this.builder, {super.key});

  @override
  Widget build(BuildContext c) {
    final clock = c.getInheritedWidgetOfExactType<_LiveClock>()?.clock;
    return clock == null
        ? builder(c, 0)
        : ValueListenableBuilder<int>(
            valueListenable: clock,
            builder: (bc, e, _) => builder(bc, e));
  }
}

// ══════════════ SHARED PIECES ══════════════

/// The one big number. [F.n48] and no bigger — a display size that only
/// exists on one screen is how seven type steps became forty.
/// Speak a transition. A haptic reaches a wrist and nothing else — the two
/// moments a paced session actually has to announce (rest is over, work
/// begins) were buzz-only, so a screen-reader user driving an interval workout
/// had no signal at all.
void say(BuildContext c, String what) =>
    SemanticsService.sendAnnouncement(View.of(c), what, TextDirection.ltr);

/// [ExcludeSemantics] because it is rebuilt every second for the length of a
/// workout: left in the tree it re-announces itself at 1 Hz, which makes a
/// screen reader unusable for exactly as long as the session lasts. The
/// elapsed time is on the shell's own label; the moments worth hearing are
/// announced explicitly (see [say]).
Widget bigNum(P p, String v, String unit, {
  required String label,
  bool inlineLabel = false,
}) {
  final caption = Text(label, style: F.body.copyWith(color: p.ink2));
  final number = ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(v, style: F.n48.copyWith(color: p.ink)),
          if (unit.isNotEmpty) ...[
            const SizedBox(width: S.x2),
            Text(unit, style: F.t2.copyWith(color: p.ink3)),
          ],
        ],
      ),
    ),
  );
  if (inlineLabel) {
    // The swim distance changes when a lap or pool length changes.
    return Semantics(
      label: '$label, $v $unit',
      excludeSemantics: true,
      // A third distance digit must not wrap onto a new line and move
      // the pool controls under the fixed bottom bar while changing lanes.
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(flex: 2, child: caption),
          const SizedBox(width: S.x2),
          Flexible(flex: 3, child: number),
        ],
      ),
    );
  }
  return Column(children: [caption, const SizedBox(height: S.x2), number]);
}

/// Up to three supporting numbers. A stat with nothing behind it is omitted,
/// never rendered as a dash — and an entirely empty row is no row.
Widget statRow(P p, List<(String, String)> items) {
  if (items.isEmpty) return const SizedBox.shrink();
  return LayoutBuilder(builder: (c, bounds) {
    final stacked = bigText(c) || bounds.maxWidth < 120 * items.length;
    Widget cell((String, String) item) {
      final label = Text(item.$2, style: F.cap.copyWith(color: p.ink2),
          textAlign: stacked ? TextAlign.start : TextAlign.center);
      final value = Text(item.$1, style: F.n24.copyWith(color: p.ink));
      return Semantics(
        container: true,
        excludeSemantics: true,
        label: '${item.$2}, ${item.$1}',
        child: Padding(
          padding: const EdgeInsets.all(S.x1),
          child: stacked
              ? bigText(c)
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      label, const SizedBox(height: S.x1), value,
                    ])
                  : Row(children: [
                      Expanded(child: label), const SizedBox(width: S.x3),
                      Flexible(child: Align(alignment: AlignmentDirectional.centerEnd, child: value)),
                    ])
              : Column(children: [value, const SizedBox(height: S.x1), label]),
        ),
      );
    }
    if (stacked) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final item in items) cell(item),
      ]);
    }
    return Row(children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) Container(width: 1, height: 36, color: p.line),
        Expanded(child: cell(items[i])),
      ],
    ]);
  });
}

Widget counterButton(P p, IconData i, Color col, String label,
        VoidCallback onTap,
        {double size = 56, bool joined = false}) =>
    Pressable(
      semanticLabel: label,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: joined ? double.infinity : size,
        height: size,
        decoration: joined ? null : BoxDecoration(color: p.card2, shape: BoxShape.circle),
        child: HealthIcon(i, size: size * .42, color: col),
      ),
    );

/// The live heart-rate block, or an honest absence.
class LiveHeart extends StatelessWidget {
  final LiveFeed feed;
  const LiveHeart(this.feed, {super.key});

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    if (feed.hr == null) {
      // One card used to cover both, and it told a user whose band had
      // dropped mid-session to adjust the fit of a band that was not there.
      return feed.bandConnected
          ? StatusCard(
              l?.activityLiveNoHrYetTitle ?? 'No heart rate yet',
              l?.activityLiveNoHrYetBody ??
                  'The band is connected but has not reported a beat, so it '
                      'needs to be snug, a finger-width above the wrist bone.',
              icon: LucideIcons.heartPulse,
            )
          : StatusCard(
              l?.activityLiveNoHrTitle ?? 'No heart rate',
              l?.activityLiveNoHrBody ??
                  'The band is not connected, so nothing is arriving for '
                      'this session.',
              icon: LucideIcons.heartPulse,
            );
    }
    final z = feed.zone;
    return Column(children: [
      // A Wrap, not a Row: the beat, its unit and the zone pill fit one line
      // at a normal text size and overflowed the live screen by 64 px at an
      // accessibility one. Two lines is the honest answer; a clipped heart
      // rate on a screen the user is exercising in front of is not.
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: S.x2,
        runSpacing: S.x1,
        children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            HealthIcon(LucideIcons.heart, size: 18, color: p.on(C.red)),
            const SizedBox(width: S.x2),
            Text('${feed.hr}', style: F.n24.copyWith(color: p.ink)),
            const SizedBox(width: S.x1),
            Text(l?.activityLiveBpmUnit ?? 'bpm',
                style: F.cap.copyWith(color: p.ink3)),
          ]),
          if (z != null)
            // The zone's OWN colour, the one the bar underneath paints it in. A
            // fixed green said "zone 5" and "zone 1" in the same breath.
            Pill(l?.activityLiveZoneLabel(z) ?? 'Zone $z',
                ZoneRows.pigment[(z - 1).clamp(0, 4)]),
        ],
      ),
      if (feed.zoneMinutes.length == 5) ...[
        const SizedBox(height: S.x4),
        ZoneRows(feed.zoneMinutes,
            lowerBpm: feed.zoneLowerBpm,
            title: l?.activityLiveTimeInZonesTitle ?? 'Time in zones',
            footnote: feed.zoneMinutes.any((v) => v.isFinite && v > 0)
                ? (l?.activityLiveZoneBarScale ?? 'A full bar marks the longest time in a zone.')
                : null),
      ],
    ]);
  }

}

/// Why this session is being recorded without a route, and the one thing that
/// would fix it. The session keeps running either way — a missing map is not a
/// reason to stop a run — but it is named rather than left blank.
Widget? _routeIssueCard(
    BuildContext c, GpsPermissionStatus? issue, VoidCallback? onFix) {
  final l = AppLocalizations.of(c);
  return switch (issue) {
    null => null,
    // Title and action, no body. The body was cut as slop; the AFFORDANCE is
    // not slop — denied is the one branch a user can actually resolve from
    // here, and dropping the whole card left them with a missing map and no
    // way to fix it.
    GpsPermissionStatus.denied => StatusCard(
        l?.activityLiveNoRouteNotAllowedTitle ??
            'No route: location not allowed',
        '',
        fix: l?.activityLiveAllowLocation ?? 'Allow location',
        onFix: onFix,
        icon: LucideIcons.mapPin,
      ),
    GpsPermissionStatus.serviceOff => StatusCard(
        l?.activityLiveNoRouteOffTitle ?? 'No route: location is off',
        l?.activityLiveNoRouteOffBody ??
            'Location services are off on this phone, so no fixes are '
                'arriving.',
        fix: l?.activityLiveTurnOnLocation ?? 'Turn on location',
        onFix: onFix,
        icon: LucideIcons.mapPin,
      ),
    GpsPermissionStatus.deniedForever => StatusCard(
        l?.activityLiveNoRouteNotAllowedTitle ??
            'No route: location not allowed',
        l?.activityLiveDeniedForeverBody ??
            'Location is denied for this app, which only Settings can '
                'change.',
        fix: l?.activityLiveOpenSettings ?? 'Open Settings',
        onFix: onFix,
        icon: LucideIcons.mapPin,
      ),
    // `granted` cannot reach here: it is never stored as an issue.
    _ => StatusCard(
        l?.activityLiveNoRouteFailedTitle ?? 'No route: location failed',
        l?.activityLiveNoRouteFailedBody ??
            'The phone returned an error when asked for a fix.',
        fix: l?.activityLiveTryAgain ?? 'Try again',
        onFix: onFix,
        icon: LucideIcons.mapPin,
      ),
  };
}

/// MET-derived calories for the elapsed time, or the feed's own figure when
/// the band produced one. Null when body weight is unknown — the whole point
/// of the MET formula is that it needs a mass.
int? _kcal(Activity a, LiveFeed feed, double? weightKg, int elapsed) =>
    feed.calories ?? a.kcal(weightKg, (elapsed / 60).round());

/// The distance/pace pair plus the common three-up, in the user's units.
///
/// PACE IS OMITTED, never dashed, when there isn't one yet: at the start of a
/// run a few metres of GPS jitter divided into real elapsed time reads as
/// something like 1000 min/km, which [UnitsController.formatPace] refuses by
/// returning null. A stat that has no value is not drawn.
List<Widget> _distanceStats(BuildContext ctx, P p, LiveFeed f, Activity a,
    double? weightKg, int elapsed) {
  final u = unitsOf(ctx);
  final l = AppLocalizations.of(ctx);
  final km = f.distanceKm;
  final meters = km == null ? null : km * 1000;
  final unit = u?.distanceUnit ?? 'km';
  final pacePerUnit = (meters == null || meters <= 0)
      ? null
      : UnitsController.formatPace(
          elapsed / (u == null ? meters / 1000 : u.distanceValue(meters)));
  return [
    statRow(p, [
      if (km != null)
        (_distanceText(ctx, km), l?.workoutDistanceStatLabel ?? 'Distance'),
      if (pacePerUnit != null) (pacePerUnit, '/$unit'),
      ..._commonStats(ctx, a, f, weightKg, elapsed),
    ].take(3).toList()),
  ];
}

/// "5.24 km" / "3.25 mi" for a distance already known to exist.
String _distanceText(BuildContext c, double km) {
  final u = unitsOf(c);
  final value = u?.distanceValue(km * 1000) ?? km;
  return '${displayFixed(value, 2, locale: AppLocalizations.of(c)?.localeName)} '
      '${u?.distanceUnit ?? 'km'}';
}

String _distanceUnit(BuildContext c) => unitsOf(c)?.distanceUnit ?? 'km';

/// Display text for a swim stroke — [key] stays the canonical English value
/// stored on the session (see [LiveSwim]'s `strokes` and [_baseResult]'s
/// `stroke:`); only what the user reads is translated.
String _strokeLabel(BuildContext c, String key) {
  final l = AppLocalizations.of(c);
  return switch (key) {
    'Free' => l?.activityLiveStrokeFree ?? 'Free',
    'Back' => l?.activityLiveStrokeBack ?? 'Back',
    'Breast' => l?.activityLiveStrokeBreast ?? 'Breast',
    'Fly' => l?.activityLiveStrokeFly ?? 'Fly',
    _ => key,
  };
}

/// Display text for a yoga pose — [key] stays the canonical English value
/// stored in [LiveFlow]'s `poses` and passed to [_baseResult]'s `poses:`.
String _poseLabel(BuildContext c, String key) {
  final l = AppLocalizations.of(c);
  return switch (key) {
    'Mountain' => l?.activityLivePoseMountain ?? 'Mountain',
    'Forward fold' => l?.activityLivePoseForwardFold ?? 'Forward fold',
    'Plank' => l?.activityLivePosePlank ?? 'Plank',
    'Warrior II' => l?.activityLivePoseWarriorTwo ?? 'Warrior II',
    'Triangle' => l?.activityLivePoseTriangle ?? 'Triangle',
    'Chair' => l?.activityLivePoseChair ?? 'Chair',
    'Pigeon' => l?.activityLivePosePigeon ?? 'Pigeon',
    'Bridge' => l?.activityLivePoseBridge ?? 'Bridge',
    "Child's pose" => l?.activityLivePoseChildsPose ?? "Child's pose",
    'Savasana' => l?.activityLivePoseSavasana ?? 'Savasana',
    _ => key,
  };
}

/// The three-up row every live screen ends with.
List<(String, String)> _commonStats(
    BuildContext c, Activity a, LiveFeed feed, double? weightKg, int elapsed) {
  final l = AppLocalizations.of(c);
  final kcal = _kcal(a, feed, weightKg, elapsed);
  return [
    if (kcal != null)
      ('$kcal ${l?.wearableUnitKcal ?? 'kcal'}',
       '${l?.wearableRowCalories ?? 'Calories'} · ${l?.wearableEstimated ?? 'Estimated'}'),
    if (feed.strain != null)
      ('${displayFixed(feed.strain!, 1, locale: l?.localeName)} / 21', l?.wearableRowStrain ?? 'Strain'),
    if (feed.steps != null) ('${feed.steps}', l?.activityLiveStepsUnit ?? 'steps'),
  ];
}

ActivityResult _baseResult(
  Activity a,
  LiveFeed feed,
  double? weightKg,
  int elapsed,
  bool private, {
  StrengthLog strength = StrengthLog.empty,
  List<int> lapSecs = const [],
  int? poolLengthM,
  String? stroke,
  List<IntervalRound> rounds = const [],
  List<String> poses = const [],
  List<(int, int)> gameScore = const [],
}) =>
    ActivityResult(
      a,
      // When the session was really started. Derived from the elapsed clock
      // only without a draft (tests, previews) — and that derivation is wrong
      // for a paused session, which began earlier than `now - elapsed`.
      //
      // `Motion.tick * elapsed` rather than a literal: theme.dart is the only
      // file allowed to spell a Duration, and one second times N seconds is
      // exactly what this is.
      start: LiveDraft.current?.startedAt ??
          DateTime.now().subtract(Motion.tick * elapsed),
      duration: Motion.tick * elapsed,
      private: private,
      // The AVERAGE, from the per-minute curve. This used to be `feed.hr` —
      // the single instantaneous sample that happened to be on screen when
      // the user pressed stop, labelled "Avg HR" on the summary.
      avgHr: feed.avgHr,
      maxHr: feed.maxHr,
      calories: _kcal(a, feed, weightKg, elapsed),
      strain: feed.strain,
      hr: feed.hrCurve,
      zoneMinutes: feed.zoneMinutes,
      zoneSource: feed.zoneSource,
      zoneMaxHr: feed.zoneMaxHr,
      zoneLowerBpm: feed.zoneLowerBpm,
      // The same count the live screen has printed all session, carried onto
      // the summary it hands over to. Null stays null: `stopWorkout` only banks
      // `sessions.steps` when there is one, so an unmeasured session reads the
      // same before and after it is stored.
      steps: feed.steps,
      route: feed.route,
      distanceKm: feed.distanceKm,
      strength: strength,
      lapSecs: lapSecs,
      poolLengthM: poolLengthM,
      stroke: stroke,
      rounds: rounds,
      poses: poses,
      gameScore: gameScore,
    );

// ══════════════ MEASURED — route, journey, power, basic ══════════════

class LiveMeasured extends StatelessWidget {
  final Activity a;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final SessionFinish? onFinish;

  /// Ghost race: the session raced, how to load routes, and the band buzz.
  final String? ghostId;
  final GhostRouteLoader? ghostRoute;
  final Future<void> Function()? buzz;

  const LiveMeasured(this.a,
      {super.key,
      this.feed,
      this.weightKg,
      this.private = false,
      this.onFinish,
      this.ghostId,
      this.ghostRoute,
      this.buzz});

  @override
  Widget build(BuildContext c) {
    return LiveShell(
      a,
      private: private,
      weightKg: weightKg,
      onFinish: onFinish,
      summaryExtra: ghostId == null
          ? null
          : (saved, pausedMs) => saved.sessionId == null
              ? null
              : GhostSummary(
                  ghostId: ghostId!,
                  sessionId: saved.sessionId!,
                  loadRoute: ghostRoute,
                  pausedMs: pausedMs,
                  startMs: saved.start.millisecondsSinceEpoch),
      result: (elapsed) =>
          _baseResult(a, feed?.call() ?? LiveFeed.none, weightKg, elapsed,
              private),
      body: (ctx, elapsed) {
        final p = P.of(ctx);
        final l = AppLocalizations.of(ctx);
        final f = feed?.call() ?? LiveFeed.none;
        final duration = l?.ecgDuration ?? 'Duration';
        final paused = ctx.findAncestorStateOfType<LiveShellState>()!.paused;
        return Column(children: [
          const SizedBox(height: S.x6),
          bigNum(p, clock(elapsed), '', label: paused
              ? l?.activityLivePhasePaused(duration) ?? '$duration · paused'
              : duration),
          // Only once fixes are actually arriving. The catalogue's `gps` flag
          // says a route is WORTH recording, not that one is being recorded —
          // it claimed "GPS ACTIVE" with location denied.
          if (f.gpsActive) ...[
            const SizedBox(height: S.x3),
            Pill(l?.activityLiveRecordingRoute ?? 'Recording route', C.green,
                icon: LucideIcons.mapPin),
          ] else if (_routeIssueCard(ctx, f.routeIssue, f.onFixRoute)
              case final card?) ...[
            const SizedBox(height: S.x4),
            card,
          ],
          if (ghostId != null) ...[
            const SizedBox(height: S.x5),
            GhostLive(
                ghostId: ghostId!,
                loadRoute: ghostRoute,
                elapsedSec: elapsed,
                fix: f.position,
                buzz: buzz,
                buzzOn: Prefs.getBool(Prefs.ghostBuzz, true),
                keep: LiveDraft.current == null
                    ? null
                    : GhostKeep(
                        '$ghostId@${LiveDraft.current!.startedAt.millisecondsSinceEpoch}',
                        // This session only: a replaced or cleared draft ends
                        // the timer; a paused one keeps the race, idles.
                        ownDraftClock(LiveDraft.current!),
                        () => (feed?.call() ?? LiveFeed.none).position,
                        paused: () => LiveDraft.current?.pausedAt != null)),
          ],
          const SizedBox(height: S.x8),
          // The user's own unit system, not km hardcoded. `unitsOf` is null in
          // a golden, and the metric fallback there is what the store holds.
          ..._distanceStats(ctx, p, f, a, weightKg, elapsed),
          const SizedBox(height: S.x8),
          LiveHeart(f),
          if (f.route.length > 1) ...[
            const SizedBox(height: S.x5),
            ChartFrame(
              title: l?.activityLiveRouteSoFarTitle ?? 'Route so far',
              unit: _distanceUnit(ctx),
              height: 150,
              footnote: f.distanceKm == null
                  ? (l?.activityLiveRouteFootnoteNoDistance ??
                      'Start pinned; distance appears once the fixes settle.')
                  : (l?.activityLiveRouteFootnoteWithDistance(
                          _distanceText(ctx, f.distanceKm!)) ??
                      '${_distanceText(ctx, f.distanceKm!)} from the fixes '
                          'recorded so far.'),
              child: ClipRRect(
                borderRadius: R.rLg,
                child: Container(
                  color: p.card2,
                  child: CustomPaint(
                      size: Size.infinite,
                      painter: RouteMap(f.route,
                          slow: p.on(a.color),
                          fast: p.on(a.color),
                          pinStart: p.on(C.green),
                          pinEnd: p.on(C.red),
                          pinInk: p.card)),
                ),
              ),
            ),
          ],
          if (private) ...[
            const SizedBox(height: S.x5),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              HealthIcon(LucideIcons.lock, size: 12, color: p.ink3),
              const SizedBox(width: S.x1),
              Text(l?.activityLivePrivateSession ?? 'Private session',
                  style: F.over.copyWith(color: p.ink3)),
            ]),
          ],
        ]);
      },
    );
  }
}

// ══════════════ STRENGTH — everything here is typed ══════════════

Map<String,int> _draftGymTargets(Object? value) => {
  if (value is Map)
    for (final e in value.entries)
      if (e.key is String && e.value is int && e.value >= 0 && e.value <= 6)
        e.key as String: e.value as int,
};

class LiveStrength extends StatefulWidget {
  final Map<String,int> gymTargets;
  final Activity a;
  final MuscleSoreness soreness;
  final String? extraLift;
  final GymFocus gymFocus;
  final bool gymEasy;
  final List<String>? gymPlan;
  final int? gymSets;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final Map<String, SetHistory> history;
  final SessionFinish? onFinish;

  /// Banks the log on every change. See [ActivityHost.onSets].
  final void Function(List<LoggedSet>)? onSets;

  const LiveStrength(this.a,
      {super.key,
      this.soreness = const MuscleSoreness(),
      this.gymTargets = const {},
      this.extraLift,
      this.gymFocus = GymFocus.balanced,
      this.gymEasy = false,
      this.gymPlan,
      this.gymSets,
      this.feed,
      this.weightKg,
      this.private = false,
      this.history = const {},
      this.onFinish,
      this.onSets});

  @override
  State<LiveStrength> createState() => _LiveStrengthState();
}

Widget strengthStepper(BuildContext c, P p, String label, String value, String unit,
      VoidCallback minus, VoidCallback plus, VoidCallback? edit, {bool paired = false}) {
  final l = AppLocalizations.of(c);
  final title = Text(label, style: F.over.copyWith(color: p.ink3));
  final decrease = counterButton(p, LucideIcons.minus, p.ink,
      l?.activityLiveDecrease(label) ?? '$label down', minus,
      size: S.tap);
  final increase = counterButton(p, LucideIcons.plus, p.ink,
      l?.activityLiveIncrease(label) ?? '$label up', plus,
      size: S.tap);
  final field = Pressable(
    semanticLabel: [label, value, if (unit.isNotEmpty) unit].join(' '),
    onTap: edit,
    child: ExcludeSemantics(child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: S.x1,
      children: [
        Text(value, style: F.n24.copyWith(color: p.ink)),
        if (unit.isNotEmpty && !paired) Text(unit, style: F.subhead.copyWith(color: p.ink2)),
        if (edit != null && !paired) HealthIcon(LucideIcons.pencil, size: 12, color: p.ink3),
      ],
    )),
  );
  final controls = Row(children: [decrease, Expanded(child: field), increase]);
  if (paired) {
    return Column(children: [
      Wrap(alignment: WrapAlignment.center, spacing: S.x1, children: [
        title,
        if (unit.isNotEmpty) Text(unit, style: F.over.copyWith(color: p.ink2)),
      ]),
      controls,
    ]);
  }
  return LayoutBuilder(builder: (_, bounds) {
    final measure = TextPainter(
      text: TextSpan(text: label, style: title.style),
      textDirection: Directionality.of(c),
      textScaler: MediaQuery.textScalerOf(c),
    )..layout();
    final labelWidth = measure.width.ceilToDouble() + S.x2;
    measure.dispose();
    // Keep both tap targets and the editable value together. A long label
    // gets its own line before it would split inside a word.
    final minControls = 2 * S.tap + MediaQuery.textScalerOf(c).scale(74);
    if (bounds.maxWidth < labelWidth + minControls) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, controls]);
    }
    return Row(children: [
      SizedBox(width: labelWidth.clamp(bounds.maxWidth / 3, bounds.maxWidth), child: title),
      Expanded(child: controls),
    ]);
  });
}


class _LiveStrengthState extends State<LiveStrength> {
  /// The exercises this session has touched, in the order they were added.
  final plan = <String>[];
  int index = 0;

  double kg = 40;
  int reps = 8;
  int? holdSec;
  final _chosenSides = <String, LiftSide>{};
  PersonalLift? _personal(String k) => k.startsWith(PersonalLift.prefix)
      ? (PersonalLift.read()?[k]) : null;
  bool get _timed => _personal(key)?.timed == true;
  bool _split(String k) => _personal(k)?.oneSide == true;

  int _count(String k, LiftSide? side) => logged
      .where((s) => s.exerciseKey == k && (side == null || s.side == side)).length;

  LiftSide? get _side {
    if (!_split(key)) return null;
    return _chosenSides[key] ?? (_count(key, LiftSide.left) > _count(key, LiftSide.right)
        ? LiftSide.right : LiftSide.left);
  }

  String _progress(String k, int? goal, bool de) {
    final suffix = goal == null ? '' : ' / $goal';
    if (!_split(k)) return '${_count(k, null)}$suffix';
    return [for (final side in LiftSide.values)
      '${sideLabel(side, de)} ${_count(k, side)}$suffix'].join(' · ');
  }

  void _selectSide(LiftSide side) {
    if (side == _side) return;
    setState(() {
      _chosenSides[key] = side;
      _seedFromHistory();
    });
    _persistPlan();
  }
  /// Null until the lifter picks one; a pre-selected default would be stored
  /// on every set as a self-report nobody gave.
  int? rpe;
  bool bodyweight = false;

  final logged = <LoggedSet>[];

  // Only work sets enter StrengthLog, onSets, progression and round order.
  final warmups = <LoggedSet>[];
  final _workGoals = <String, int>{};

  bool get guided => widget.gymSets != null;
  int? _goal(String k) {
    if (guided && widget.soreness.actionFor(k) == SorenessAction.rest) return 0;
    if (_workGoals.containsKey(k)) return _workGoals[k];
    if (!guided) return null;
    return widget.gymTargets[k] ?? widget.soreness.target(
        k, widget.gymFocus.setsFor(k, widget.gymSets!), widget.extraLift);
  }
  int get plannedSets => _goal(key)!;
  bool _pending(String k) {
    final goal = _goal(k);
    if (goal == null) return true;
    if (_split(k)) return LiftSide.values.any((s) => _count(k, s) < goal);
    return _count(k, null) < goal;
  }
  List<List<String>> groups = [];
  List<String>? get _group => groups.where((g) => g.contains(key)).firstOrNull;
  List<String> get _available => [
    for (final k in plan)
      if ((_group?.contains(k) == true ||
          !groups.any((g) => g.contains(k)) && _pending(k))) k,
  ];

  Future<void> _editGroup() async {
    final current = key;
    final before = _group;
    final next = await chooseSuperset(context,
        current: current, available: _available, initial: before ?? const []);
    if (!mounted || next == null || key != current) return;
    setState(() {
      groups.remove(before);
      if (next.isNotEmpty) groups.add(next);
    });
    _persistPlan();
  }
  bool needsLoad = false;
  LiftRule rule = LiftRule.first;
  int get restTarget => guided ? 120 : 90;

  /// A listenable rather than a field behind `setState`, for the same reason
  /// [LiveShellState.clock] is one: the countdown ticks once a second for a
  /// minute and a half between sets, and putting it behind `setState` rebuilt
  /// this state, and with it the whole [LiveShell] — header, transport,
  /// footer, body — when only the countdown had changed.
  ///
  /// `setState` still runs at the ZERO CROSSING, where the screen genuinely
  /// changes shape: the rest controls disappear and the body goes back to the
  /// entry pad.
  final restLeft = ValueNotifier<int>(0);
  late final LiveDraft? _session;
  bool _ending = false;
  int? _restEnds;

  Map<String, Object?> _panel(BuildContext c) {
    final de = Localizations.localeOf(c).languageCode == 'de';
    final paused = _session?.pausedAt != null;
    final empty = plan.isEmpty;
    final side = empty ? null : _side;
    final n = empty ? 0 : _count(key, side) + 1;
    final goal = empty ? null : _goal(key);
    final timed = !empty && _timed;
    final muscle = empty ? null : primaryLiftLabel(key, AppLocalizations.of(c));
    final title = empty ? widget.a.displayName(c) :
        def?.labelFor(Localizations.localeOf(c).languageCode) ?? key;
    final load = empty || needsLoad && !bodyweight ? '—' :
        bodyweight ? (de ? 'KGW' : 'BW') : _fmt(kg, _units);
    return {
      'exercise': String.fromCharCodes(title.runes.take(64)),
      'muscle': [
        ?muscle,
        if (side != null) sideLabel(side, de),
      ].join(' · '),
      'set': empty ? '—' : goal == null || n > goal ? '$n' : '$n/$goal',
      'amount': empty ? '—' : timed ? holdSec?.toString() ?? '—' : '$reps',
      'amountLabel': timed ? 'SEC' : de ? 'WDH' : 'REPS',
      'load': load,
      'unit': bodyweight ? (de ? 'Körper' : 'Body') : (_units?.weightUnit ?? 'kg').toUpperCase(),
      'effort': empty ? '—' : rpe?.toString() ?? '—',
      'paused': paused,
      'restUntilMs': restLeft.value > 0 ? _restEnds : null,
      'canLog': !empty && !paused && (goal == null || n <= goal) &&
          (!needsLoad || bodyweight) && (!timed || holdSec != null),
      'german': de,
    };
  }

  Future<void> _publishStrength() async {
    final draft = _session;
    if (!mounted || _ending || widget.private || draft == null || draft.private == true ||
        !identical(LiveDraft.current, draft)) {
      return;
    }
    final frame = _panel(context);
    final lift = plan.isEmpty ? null : key;
    final sequence = logged.length;
    final intendedLoad = kg;
    final intendedSide = plan.isEmpty ? null : _side;
    await LiveActivity.strength(this, frame, (action) async {
      if (!mounted || _ending || !identical(LiveDraft.current, draft) ||
          ModalRoute.of(context)?.isCurrent != true ||
          lift != (plan.isEmpty ? null : key) || sequence != logged.length ||
          intendedLoad != kg || intendedSide != (plan.isEmpty ? null : _side)) {
        return false;
      }
      if (action == 'edit') {
        if (plan.isEmpty) {
          unawaited(addExercise());
        } else if (restLeft.value == 0 && draft.pausedAt == null) {
          if (_timed && holdSec == null) {
            _editSeconds(context);
          } else if (bodyweight) {
            _timed ? _editSeconds(context) : _editReps(context);
          } else {
            _editWeight(context, _units);
          }
        }
        return true;
      }
      if (draft.pausedAt != null || frame['canLog'] != true ||
          !mapEquals(frame, _panel(context))) {
        return false;
      }
      final end = _restEnds;
      if (restLeft.value > 0 && (end == null || end > DateTime.now().millisecondsSinceEpoch)) {
        await _publishStrength();
        return false;
      }
      _rest?.cancel();
      restLeft.value = 0;
      logSet();
      // A locked phone may not deliver another Flutter frame.
      await _publishStrength();
      return logged.length == sequence + 1;
    });
  }
  Timer? _rest;

  @override
  void initState() {
    super.initState();
    _session = LiveDraft.current;
    _restore();
    // An explicitly empty restored plan means the last lift was removed.
    if (plan.isEmpty && widget.gymPlan != null &&
        LiveDraft.current?.data['exercise_plan'] is! List) {
      plan.addAll(widget.gymPlan!);
    }
  }

  UnitsController? _units;
  bool? _imperial;
  bool _editedTarget = false;
  bool _editedLoad = false;
  StrengthIncrement get _increment =>
      StrengthIncrement(key, def?.step ?? 2.5, _units);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _units = unitsOf(context);
    final imperial = _units?.isImperial ?? false;
    if (_imperial == null) {
      _seedFromHistory();
    } else if (_imperial != imperial && plan.isNotEmpty) {
      _refreshEquipment();
    }
    _imperial = imperial;
  }

  @override
  void dispose() {
    LiveActivity.detachStrength(this);
    _rest?.cancel();
    restLeft.dispose();
    super.dispose();
  }

  /// Plan and sets written before this screen was rebuilt — the session was
  /// minimised, or the process was killed and relaunched.
  void _restore() {
    final draft = LiveDraft.current;
    if (draft == null) return;
    final savedPlan = draft.data['exercise_plan'];
    if (savedPlan is List) {
      for (final value in savedPlan) {
        if (value is String && value.isNotEmpty && !plan.contains(value)) {
          plan.add(value);
        }
      }
    }
    final saved = draft.data['sets'];
    if (saved is List) {
      for (final e in saved) {
        if (e is! Map) continue;
        final k = e['k'];
        if (k is! String) continue;
        logged.add(LoggedSet(
          k,
          (e['reps'] as num?)?.toInt() ?? 0,
          loadKg: (e['kg'] as num?)?.toDouble(),
          rpe: (e['rpe'] as num?)?.toInt(),
          restSec: (e['rest'] as num?)?.toInt(),
          holdSec: (e['hold'] as num?)?.toInt(),
          note: (e['note'] as String?) ?? '',
          at: DateTime.fromMillisecondsSinceEpoch(
              (e['at'] as num?)?.toInt() ?? 0),
        ));
        if (!plan.contains(k)) plan.add(k);
      }
    }
    if (plan.isEmpty) return;
    final sides = draft.data['exercise_sides'];
    if (sides is Map) {
      for (final lift in plan) {
        final selected = LiftSide.values.where((s) => s.name == sides[lift]).firstOrNull;
        if (selected != null && _split(lift)) _chosenSides[lift] = selected;
      }
    }
    final goals = draft.data['work_goals'];
    if (goals is Map) {
      for (final lift in plan) {
        final n = goals[lift];
        if (n is int && n >= 1 && n <= maxWorkSets) _workGoals[lift] = n;
      }
    }
    final savedWarmups = draft.data['warmup_sets'];
    if (savedWarmups is List) {
      for (final row in savedWarmups) {
        if (row is! Map || !row.containsKey('kg')) continue;
        final lift = row['k'];
        final count = row['reps'];
        final hold = row['hold'];
        final load = row['kg'];
        final at = row['at'];
        if (lift is! String || !plan.contains(lift) ||
            count is! int || hold != null && hold is! int || !validWorkAmount(count, hold) ||
            load != null && (load is! num || !strengthLoadInRange(load.toDouble(), null)) ||
            at is! int || at < 0 || at > 8640000000000000) {
          continue;
        }
        warmups.add(LoggedSet(lift, count, loadKg: (load as num?)?.toDouble(),
            holdSec: hold, note: row['note'] is String ? row['note'] as String : '',
            at: DateTime.fromMillisecondsSinceEpoch(at)));
      }
    }
    groups = validSupersets(draft.data['supersets'], plan);
    final until = draft.data['strength_rest_until'];
    if (groups.isNotEmpty && logged.isNotEmpty && until is int) {
      final seconds = ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      if (seconds > 0 && seconds <= 86400) _startRest(seconds);
    }
    final savedIndex = (draft.data['exercise_index'] as num?)?.toInt();
    if (savedIndex != null && savedIndex >= 0 && savedIndex < plan.length) {
      index = savedIndex;
    } else if (logged.isNotEmpty) {
      index = plan.indexOf(logged.last.exerciseKey);
    }
  }

  /// Write the log through — to the draft, so minimising cannot lose it, and
  /// to the app, which banks it against the open session row. Called on every
  /// change, including the empty replacement after removing the last lift.
  void _persist() {
    _persistPlan(sets: [
      for (final s in logged)
        {
          'k': s.exerciseKey,
          'reps': s.reps,
          'kg': s.loadKg,
          'rpe': s.rpe,
          'rest': s.restSec,
          'hold': s.holdSec,
          'note': s.note,
          'at': s.at.millisecondsSinceEpoch,
        },
    ]);
    widget.onSets?.call(List.of(logged));
  }

  void _persistPlan({List<Map<String, Object?>>? sets}) {
    groups = validSupersets(groups, plan);
    // Keep the set, next exercise and round break in the same draft snapshot.
    LiveDraft.current?.putAll({
      'sets': ?sets,
      'exercise_plan': List<String>.of(plan),
      'exercise_index': index,
      'exercise_sides': {for (final k in plan) k: ?_chosenSides[k]?.name},
      'supersets': groups,
      'work_goals': {for (final k in plan) k: ?_workGoals[k]},
      'warmup_sets': [
        for (final s in warmups)
          {'k': s.exerciseKey, 'reps': s.reps, 'kg': s.loadKg,
           'hold': ?s.holdSec, if (s.note.isNotEmpty) 'note': s.note,
           'at': s.at.millisecondsSinceEpoch},
      ],
      'strength_rest_until': restLeft.value > 0 && logged.isNotEmpty &&
              groups.any((g) => g.contains(logged.last.exerciseKey))
          ? DateTime.now().millisecondsSinceEpoch + restLeft.value * 1000
          : null,
    });
  }

  String get key => plan[index];
  ExerciseDef? get def => exerciseByKey(key);
  List<LoggedSet> get setsHere =>
      [for (final s in logged) if (s.exerciseKey == key) s];
  StrengthLog get log => StrengthLog(logged);

  void _applyTarget() {
    if (_timed) {
      _seedFreeLoad();
      return;
    }
    final side = _side;
    final previous = widget.history[key]?.completed
        .where((s) => s.side == side).toList() ?? const <LoggedSet>[];
    final step = _increment.progressionStep(previous.lastOrNull?.loadKg);
    // The global kg cap and the display-unit cap differ slightly in lb.
    final inRange = previous.isEmpty || previous.last.loadKg == null ||
        strengthLoadInRange(previous.last.loadKg! + step, _units);
    final target = nextSetTarget(
      previous: previous,
      today: setsHere.where((s) => s.side == side).toList(),
      easy: widget.gymEasy ||
          widget.soreness.actionFor(key) != SorenessAction.usual,
      setCount: plannedSets,
      range: repRangeFor(key),
      stepKg: inRange ? step : 0,
    );
    if (target.kg != null && !_increment.offers(target.kg!)) {
      // A load used in another gym is not evidence that it is available here.
      rule = LiftRule.first;
      reps = repRangeFor(key).min;
      needsLoad = true;
      bodyweight = false;
      kg = 0;
      return;
    }
    rule = target.rule;
    reps = target.reps;
    bodyweight = target.kg == null &&
        (rule != LiftRule.first || def?.bodyweight == true);
    needsLoad = target.kg == null;
    kg = target.kg ?? 0;
  }

  void _seedFromHistory() {
    if (plan.isEmpty) return;
    _editedTarget = _editedLoad = false;
    rpe = null;
    if (guided) {
      _applyTarget();
      return;
    }
    _seedFreeLoad();
  }

  void _seedFreeLoad() {
    final side = _side;
    final timed = _timed;
    final hist = widget.history[key];
    bool matches(LoggedSet s) => s.side == side &&
        (timed ? validTimedSet(s) : validRepSet(s));
    final prev = setsHere.where(matches).lastOrNull ??
        (hist?.previous != null && matches(hist!.previous!)
          ? hist.previous : hist?.completed.where(matches).lastOrNull);
    holdSec = timed ? prev?.holdSec : null;
    if (_personal(key) != null) {
      // Never use a different side's working load or its repetition count.
      reps = prev?.reps ?? (timed ? 0 : 8);
      bodyweight = prev == null ? def?.bodyweight ?? false : prev.loadKg == null;
      needsLoad = prev?.loadKg == null || !_increment.offers(prev!.loadKg!);
      kg = needsLoad ? 0 : prev!.loadKg!;
      return;
    }
    bodyweight = prev == null ? def?.bodyweight ?? false : prev.loadKg == null;
    // Never carry another exercise's working weight into a new lift.
    needsLoad = bodyweight ||
        (prev == null && (logged.isNotEmpty || needsLoad || _increment.profile.isNotEmpty));
    if (!bodyweight && !_increment.offers(prev?.loadKg ?? kg)) {
      needsLoad = true;
      kg = 0;
      reps = prev?.reps ?? 8;
      return;
    }
    if (prev != null || needsLoad) {
      kg = prev?.loadKg ?? 0;
      reps = prev?.reps ?? 8;
    }
  }

  void logSet() {
    if (plan.isEmpty) return;
    if (_timed && holdSec == null) {
      _editSeconds(context);
      return;
    }
    if (needsLoad && !bodyweight) {
      _editWeight(context, _units);
      return;
    }
    HapticFeedback.mediumImpact();
    final now = DateTime.now();
    // The rest ACTUALLY taken before this set, not the 90 s target — the
    // target is what the timer counted down, the gap is what happened.
    final prior = logged.isEmpty ? null : logged.last.at;
    final side = _side;
    setState(() {
      logged.add(LoggedSet(key, _timed ? 0 : reps,
          holdSec: _timed ? holdSec : null,
          note: side?.marker ?? '',
          loadKg: bodyweight ? null : kg,
          rpe: rpe,
          restSec: prior == null ? null : now.difference(prior).inSeconds,
          at: now));
      // A self-report belongs to the set it was given for.
      rpe = null;
      _editedTarget = _editedLoad = false;
    });
    if (side != null) {
      _chosenSides.remove(key);
      // Finish the other side before a superset advances or rest begins.
      if (_count(key, LiftSide.left) != _count(key, LiftSide.right)) {
        _seedFromHistory();
        _persist();
        return;
      }
    }
    final group = _group;
    var rest = true;
    if (group != null) {
      final step = afterSuperset(group: group, current: key,
          plan: plan, pending: _pending);
      index = plan.indexOf(step.next);
      rest = step.rest;
      _seedFromHistory();
    } else if (guided || side != null || _workGoals.containsKey(key)) {
      if (!_pending(key)) {
        for (var i = 1; i < plan.length; i++) {
          final slot = (index + i) % plan.length;
          if (_pending(plan[slot])) {
            index = slot;
            break;
          }
        }
      }
      _seedFromHistory();
    }
    if (rest) _startRest(restTarget);
    _persist();
  }

  void _startRest(int seconds) {
    restLeft.value = seconds;
    _rest?.cancel();
    final started = DateTime.now();
    _restEnds = started.millisecondsSinceEpoch + seconds * 1000;
    var elapsed = 0;
    _rest = Timer.periodic(Motion.tick, (t) {
      if (!mounted) return;
      final now = max(elapsed, max(t.tick, DateTime.now().difference(started).inSeconds));
      restLeft.value = max(0, restLeft.value - (now - elapsed));
      elapsed = now;
      if (restLeft.value <= 0) {
        t.cancel();
        // The one tick the shell has to see — see [restLeft].
        setState(() {});
        HapticFeedback.mediumImpact();
        // A buzz is not a message. The rest-over moment was reachable only by
        // feeling the watch, or by watching a number nobody was told to watch.
        say(context,
            AppLocalizations.of(context)?.activityLiveRestOverAnnounce ??
                'Rest over');
      }
    });
  }

  void goExercise(int i) {
    if (i < 0 || i >= plan.length) return;
    _rest?.cancel();
    restLeft.value = 0;
    setState(() => index = i);
    _persistPlan();
    _seedFromHistory();
  }

  Future<void> addExercise() async {
    final picked = await showExercisePicker(
      context,
      mode: plan.isEmpty ? ExercisePickMode.choose : ExercisePickMode.add,
      selectedKeys: plan.toSet(),
      recentKeys: _recentKeys,
    );
    if (!mounted || picked == null) return;
    _rest?.cancel();
    restLeft.value = 0;
    setState(() {
      if (!plan.contains(picked)) plan.add(picked);
      index = plan.indexOf(picked);
    });
    _persistPlan();
    _seedFromHistory();
  }

  /// Replace an empty slot; once it has sets, switch/add instead so logged
  /// sets keep their exercise.
  Future<void> changeExercise() async {
    if (plan.isEmpty) return addExercise();
    final oldIndex = index;
    final mayReplace = setsHere.isEmpty &&
        !warmups.any((s) => s.exerciseKey == key);
    final picked = await showExercisePicker(
      context,
      mode: ExercisePickMode.change,
      selectedKeys: plan.toSet(),
      recentKeys: _recentKeys,
    );
    if (!mounted || picked == null || picked == plan[oldIndex]) return;
    _rest?.cancel();
    restLeft.value = 0;
    setState(() {
      final existing = plan.indexOf(picked);
      if (mayReplace) {
        _workGoals.remove(plan[oldIndex]);
        _chosenSides.remove(plan[oldIndex]);
        if (existing < 0) {
          plan[oldIndex] = picked;
          index = oldIndex;
        } else {
          plan.removeAt(oldIndex);
          index = plan.indexOf(picked);
        }
      } else {
        if (existing < 0) plan.add(picked);
        index = plan.indexOf(picked);
      }
    });
    _persistPlan();
    _seedFromHistory();
  }

  Future<void> _removeExercise(String name) async {
    final lift = key;
    final draft = LiveDraft.current;
    final confirmed = await confirmExerciseRemoval(context, name,
        split: _split(lift),
        work: workSetCount(setsHere),
        warmups: workSetCount(warmups.where((s) => s.exerciseKey == lift)));
    if (!mounted || !confirmed || plan.isEmpty || key != lift ||
        !identical(draft, LiveDraft.current)) {
      return;
    }
    setState(() {
      _rest?.cancel();
      restLeft.value = 0;
      logged.removeWhere((s) => s.exerciseKey == lift);
      warmups.removeWhere((s) => s.exerciseKey == lift);
      _workGoals.remove(lift);
      _chosenSides.remove(lift);
      plan.removeAt(index);
      groups = [for (final g in groups) g.where((k) => k != lift).toList()];
      index = plan.isEmpty ? 0 : min(index, plan.length - 1);
      needsLoad = true;
      _seedFromHistory();
    });
    _persist();
  }

  List<String> get _recentKeys {
    final entries = widget.history.entries.toList()
      ..sort((a, b) {
        final aa = a.value.previous?.at.millisecondsSinceEpoch ?? 0;
        final bb = b.value.previous?.at.millisecondsSinceEpoch ?? 0;
        return bb.compareTo(aa);
      });
    return [for (final entry in entries) entry.key];
  }

  // Dismiss the menu before presenting an editor. The callbacks use the
  // session context, never a sheet context that is being disposed.
  Future<void> _menu(String title, List<Widget> Function(BuildContext) rows) async {
    final action = await showHealthSheet<VoidCallback>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) {
        final p = P.of(sheet);
        return SafeArea(top: false, child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(S.x4, 0, S.x4, S.x4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(title, style: F.t2.copyWith(color: p.ink))),
              Pressable(
                semanticLabel: MaterialLocalizations.of(sheet).closeButtonLabel,
                onTap: () => Navigator.pop(sheet),
                child: Container(
                  height: 32, width: 32,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p.card2),
                  child: HealthIcon(LucideIcons.x, color: p.ink2, size: 17),
                ),
              ),
            ]),
            const SizedBox(height: S.x2),
            ...rows(sheet),
          ]),
        ));
      },
    );
    if (mounted && action != null) action();
  }

  Widget _option(BuildContext sheet, String id, IconData icon, String label,
      VoidCallback action, {String? detail, bool danger = false}) {
    final p = P.of(sheet);
    return ListTile(
      key: ValueKey(id),
      contentPadding: const EdgeInsets.symmetric(horizontal: S.x2),
      shape: const RoundedSuperellipseBorder(borderRadius: R.rMd),
      leading: HealthIcon(icon, color: danger ? p.on(C.red) : p.ink2, size: 20),
      title: Text(label, style: F.head.copyWith(color: danger ? p.on(C.red) : p.ink)),
      subtitle: detail == null ? null : Text(detail, style: F.subhead.copyWith(color: p.ink2, fontWeight: FontWeight.w400)),
      trailing: danger ? null : HealthIcon(LucideIcons.chevronRight, color: p.ink3, size: 16),
      onTap: () => Navigator.pop<VoidCallback>(sheet, action),
    );
  }

  void _exerciseList() {
    final language = Localizations.localeOf(context).languageCode;
    final de = language == 'de';
    final l = AppLocalizations.of(context);
    Widget lift(BuildContext sheet, int i) {
      final k = plan[i];
      final complete = !_pending(k);
      final goal = _goal(k);
      final progress = _progress(k, goal, de);
      final p = P.of(sheet);
      final current = i == index;
      final muscle = primaryLiftLabel(k, l);
      final name = exerciseByKey(k)?.labelFor(language) ?? k;
      final detail = [
        if (current) de ? 'Aktuell' : 'Current',
        if (goal == 0) de ? 'Ruhetag' : 'Rest today'
        else de ? 'Sätze · $progress' : 'Sets · $progress',
      ].join(' · ');
      return Padding(
        padding: const EdgeInsets.only(bottom: S.x2),
        child: Semantics(selected: current, child: Pressable(
          key: ValueKey('jump-$k'),
          semanticLabel: [name, ?muscle, detail].join(', '),
          onTap: () => Navigator.pop<VoidCallback>(sheet, () {
            if (index != i) goExercise(i);
          }),
          child: ExcludeSemantics(child: Container(
            padding: const EdgeInsets.all(S.x3),
            decoration: BoxDecoration(
              gradient: p.panel, borderRadius: R.rLg,
              border: Border.all(color: current ? p.on(C.domMove) : p.cardEdge)),
            child: Row(children: [
              if (!bigText(sheet) && hasLiftGuide(k)) ...[
                liftThumbnail(sheet, k, size: 52),
                const SizedBox(width: S.x3),
              ],
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (muscle != null) Text(muscle, style: F.cap.copyWith(color: p.ink2)),
                Text(name, style: F.head.copyWith(color: current ? p.on(C.domMove) : p.ink)),
                Text(detail, style: F.cap.copyWith(color: p.ink2)),
              ])),
              const SizedBox(width: S.x2),
              HealthIcon(current ? LucideIcons.circleDot :
                  goal != null && goal > 0 && complete ? LucideIcons.circleCheck :
                  LucideIcons.chevronRight, color: current ? p.on(C.domMove) : p.ink2, size: 20),
            ]),
          )),
        )),
      );
    }
    _menu(de ? 'Übungen' : 'Exercises', (sheet) => [
      for (var i = 0; i < plan.length; i++) lift(sheet, i),
      const Divider(),
      _option(sheet, 'live-add-exercise', LucideIcons.circlePlus,
        l?.activityLiveAddExerciseTitle ?? 'Add exercise', addExercise),
      if (plan.any((k) => _goal(k) != 0))
        _option(sheet, 'live-save-template', LucideIcons.bookmark,
          de ? 'Als neue Vorlage sichern' : 'Save as new template',
          () => saveLiveTemplate(context, {for (final k in plan) k: _goal(k)})),
    ]);
  }

  Widget _quickAction(BuildContext sheet, String id, IconData icon, String label, VoidCallback action) {
    final p = P.of(sheet);
    return Pressable(
      key: ValueKey(id),
      onTap: () => Navigator.pop<VoidCallback>(sheet, action),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: S.x2, vertical: S.x3),
        decoration: BoxDecoration(color: p.card2, borderRadius: R.rMd),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          HealthIcon(icon, color: p.on(C.domMove), size: 21),
          const SizedBox(height: S.x2),
          Text(label, textAlign: TextAlign.center, style: F.subhead.copyWith(color: p.ink)),
        ]),
      ),
    );
  }

  void _exerciseOptions(String name) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final step = _increment;
    final equipment = step.profile;
    final available = step.available;
    final group = _group;
    final goal = _goal(key);
    Widget section(BuildContext sheet, String title) => Padding(
      padding: const EdgeInsets.fromLTRB(S.x2, S.x4, S.x2, S.x1),
      child: Align(alignment: AlignmentDirectional.centerStart,
        child: Semantics(header: true, child: Text(title,
          style: F.over.copyWith(color: P.of(sheet).ink2)))),
    );
    _menu(name, (sheet) => [
      if (hasLiftGuide(key) && !bigText(sheet))
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _quickAction(sheet, 'live-lift-guide', LucideIcons.info,
            de ? 'Anleitung' : 'Technique', () => showLiftGuide(context, key))),
          const SizedBox(width: S.x3),
          Expanded(child: _quickAction(sheet, 'live-change-exercise', LucideIcons.arrowLeftRight,
            AppLocalizations.of(context)?.activityLiveChangeExercise ?? 'Change exercise', changeExercise)),
        ]))
      else ...[
        if (hasLiftGuide(key))
          _option(sheet, 'live-lift-guide', LucideIcons.info,
            de ? 'Anleitung' : 'Technique', () => showLiftGuide(context, key)),
        _option(sheet, 'live-change-exercise', LucideIcons.arrowLeftRight,
          AppLocalizations.of(context)?.activityLiveChangeExercise ?? 'Change exercise', changeExercise),
      ],
      if (goal != 0 || step.kg > 0 || group != null)
        section(sheet, de ? 'EINSTELLUNGEN' : 'SETTINGS'),
      if (goal != 0)
        _option(sheet, 'options-goal', LucideIcons.listChecks,
          _split(key) ? (de ? 'Satzziel je Seite' : 'Set goal per side')
              : de ? 'Satzziel' : 'Set goal',
          () => _editGoal(name), detail: goal?.toString()),
      if (guided && !_timed)
        _option(sheet, 'options-range', LucideIcons.repeat2,
          de ? 'Wiederholungen' : 'Rep range', () => _editRepRange(context, name),
          detail: repRangeFor(key).label),
      if (group != null || _pending(key) && _available.length > 1)
        _option(sheet, 'create-superset', LucideIcons.link,
          group != null ? (de ? 'Supersatz bearbeiten' : 'Edit superset')
              : (de ? 'Supersatz anlegen' : 'Create superset'), _editGroup),
      if (step.kg > 0) ...[
        const Divider(),
        _option(sheet, 'equipment-profile', LucideIcons.dumbbell,
          de ? 'Gerät' : 'Equipment', () => _chooseEquipment(name),
          detail: equipment.isEmpty ? (de ? 'Standard' : 'Default') : equipment),
        _option(sheet, 'available-weights', LucideIcons.list,
          de ? 'Verfügbare Gewichte' : 'Available weights',
          () => _chooseLoads(context, equipment.isEmpty ? name : '$name · $equipment'),
          detail: available.isNotEmpty ? '${available.length} (${step.unit})'
            : de ? 'Einzelwerte oder Bereich, z. B. 5–20/2,5' : 'Individual loads or range, e.g. 5–20/2.5'),
      ],
      section(sheet, de ? 'AKTIONEN' : 'ACTIONS'),
      _option(sheet, 'remove-exercise', LucideIcons.trash2,
          de ? 'Übung entfernen' : 'Remove exercise', () => _removeExercise(name), danger: true),
    ]);
  }

  // Keep the entry controls scrollable in landscape and at accessibility
  // sizes where two fixed rows would take most of the available height.
  bool _pinSetAction(BuildContext c) {
    final usable = MediaQuery.sizeOf(c).height - MediaQuery.viewPaddingOf(c).vertical;
    final scale = MediaQuery.textScalerOf(c).scale(17) / 17;
    return usable >= 500 && scale <= 2 && usable >= 300 * scale;
  }

  Widget _setAction(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final language = Localizations.localeOf(c).languageCode;
    final exercise = def?.labelFor(language) ?? key;
    final de = language == 'de';
    return Row(children: [
          Pressable(
            key: const ValueKey('live-exercise-options'),
            semanticLabel: de ? 'Übungsoptionen' : 'Exercise options',
            onTap: () => _exerciseOptions(exercise),
            child: Container(
              height: 52, width: 52,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.card),
              child: HealthIcon(LucideIcons.settings, size: 23, color: p.ink),
            ),
          ),
          const SizedBox(width: S.x2),
          Expanded(child: BigButton(
            _timed && holdSec == null
                ? (de ? 'Dauer eingeben' : 'Enter duration')
                : needsLoad && !bodyweight
                ? (l?.growthChooseWeight ?? 'Choose working weight')
                : l?.activityLiveLogSet ?? 'Log set',
            icon: bigText(c) ? null : LucideIcons.plus,
            monochrome: true,
            onTap: logSet)),
        ]);
  }

  // The segments indicate the selected exercise, never completion. A user
  // can jump ahead without recording a single working set.
  Widget _positionClock(BuildContext c, int elapsed) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final position = l?.activityLiveExerciseOf(index + 1, plan.length) ??
        'Exercise ${index + 1} of ${plan.length}';
    return Semantics(
      key: const ValueKey('strength-position'),
      label: '${widget.a.displayName(c)}, $position',
      excludeSemantics: true,
      child: Center(child: Container(
        constraints: const BoxConstraints(maxWidth: 168),
        padding: const EdgeInsets.symmetric(horizontal: S.x3, vertical: 5),
        decoration: BoxDecoration(color: p.inset, borderRadius: R.rPill,
            border: Border.all(color: p.cardEdge)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: FittedBox(fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(clock(elapsed), style: F.n17.copyWith(color: p.ink)))),
            const SizedBox(width: S.x2),
            Text('${index + 1}/${plan.length}', style: F.cap.copyWith(color: p.ink2,
                fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
          if (plan.length > 1 && plan.length <= 18) ...[
            const SizedBox(height: S.x1),
            Row(children: [
              for (var i = 0; i < plan.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(child: Container(height: 3, decoration: BoxDecoration(
                    borderRadius: R.rPill, color: i == index ? p.ink : p.track))),
              ],
            ]),
          ],
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    if (_session != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _publishStrength());
    }
    return LiveShell(
      widget.a,
      onPauseChanged: _publishStrength,
      onFinishing: () { _ending = true; LiveActivity.detachStrength(this); },
      bodyScrollKey: ValueKey((restLeft.value > 0, index)),
      private: widget.private,
      weightKg: widget.weightKg,
      onFinish: widget.onFinish,
      result: (elapsed) => _baseResult(widget.a,
          widget.feed?.call() ?? LiveFeed.none, widget.weightKg, elapsed,
          widget.private,
          strength: log),
      headerClock: plan.isEmpty || bigText(c) || restLeft.value > 0
          ? null : _positionClock,
      headerAction: plan.isEmpty || restLeft.value > 0 ? null : Pressable(
        key: const ValueKey('live-exercise-list'),
        semanticLabel: Localizations.localeOf(c).languageCode == 'de' ? 'Übungsliste' : 'Exercise list',
        onTap: _exerciseList,
        child: Container(width: 38, height: 38, decoration: BoxDecoration(
          shape: BoxShape.circle, color: P.of(c).inset,
          border: Border.all(color: P.of(c).cardEdge)),
          child: HealthIcon(LucideIcons.list, size: 21, color: P.of(c).ink)) ,
      ),
      footer: plan.isEmpty
          ? (_) => BigButton(
              l?.activityExercisePickerChooseTitle ?? 'Choose exercise',
              icon: LucideIcons.search, monochrome: true, onTap: addExercise)
          : restLeft.value > 0 || !_pinSetAction(c) ? null : _setAction,
      bodyFollowsClock: false,
      body: (ctx, _) => _body(ctx),
    );
  }

  Widget _restActions(BuildContext c) {
    final l = AppLocalizations.of(c);
    final skip = BigButton(l?.activityLiveSkipRest ?? 'Skip rest',
        monochrome: true, onTap: () {
      _rest?.cancel();
      restLeft.value = 0;
      _persistPlan();
      setState(() {});
    });
    final extend = BigButton('+30\u00a0s', monochrome: true, soft: true,
        onTap: () {
          restLeft.value += 30;
          _restEnds = DateTime.now().millisecondsSinceEpoch + restLeft.value * 1000;
          _persistPlan();
          unawaited(_publishStrength());
        });
    return LayoutBuilder(builder: (_, bounds) {
      double buttonWidth(BigButton button) {
        final text = TextPainter(
          text: TextSpan(text: button.label, style: F.head),
          textDirection: Directionality.of(c),
          textScaler: MediaQuery.textScalerOf(c),
        )..layout();
        final width = text.width.ceilToDouble() + S.x12;
        text.dispose();
        return width;
      }

      final extendWidth = buttonWidth(extend);
      if (extendWidth + S.x2 + buttonWidth(skip) > bounds.maxWidth) {
        return Column(children: [extend, const SizedBox(height: S.x1), skip]);
      }
      return Row(children: [
        SizedBox(width: extendWidth, child: extend),
        const SizedBox(width: S.x2),
        Expanded(child: skip),
      ]);
    });
  }

  Widget _body(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final u = unitsOf(c);
    final heart = LiveTick((_, _) {
      final feed = widget.feed?.call() ?? LiveFeed.none;
      if (feed.hr == null && !feed.bandConnected) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: S.x4),
        child: LiveHeart(feed),
      );
    });
    if (plan.isEmpty) {
      return Column(children: [
        StatusCard(
          l?.activityExercisePickerChooseTitle ?? 'Choose exercise',
          l?.activityLiveChooseExerciseBody ??
              'Pick the first exercise before logging a set.',
          icon: LucideIcons.dumbbell,
        ),
        heart,
      ]);
    }
    final resting = restLeft.value > 0;
    final historyKey = resting ? logged.last.exerciseKey : key;
    final rawHistory = widget.history[historyKey];
    final historySide = resting ? logged.last.side : _side;
    final hist = rawHistory == null ? null : SetHistory(
      previous: rawHistory.previous?.side == historySide
          ? rawHistory.previous
          : rawHistory.completed.where((s) => s.side == historySide).lastOrNull,
      // All-time load ties are broken by reps. That is not a time record.
      best: rawHistory.best?.side == historySide && rawHistory.best?.timed == false
          ? rawHistory.best : null,
    );
    final exercise =
        def?.labelFor(Localizations.localeOf(c).languageCode) ?? key;
    final currentSets = setsHere;
    final side = _side;
    final de = Localizations.localeOf(c).languageCode == 'de';
    final number = currentSets.where((s) => s.side == side).length + 1;
    final setLabel = [
      l?.activityLiveSetNumber(number) ?? 'Set $number',
      if (side != null) sideLabel(side, de),
    ].join(' · ');
    final previous = Pressable(
      semanticLabel: l?.activityLivePreviousExercise ?? 'Previous exercise',
      onTap: index == 0 ? null : () => goExercise(index - 1),
      child: HealthIcon(LucideIcons.chevronLeft,
          size: 20, color: index == 0 ? p.line : p.ink3),
    );
    final next = Pressable(
      semanticLabel: l?.activityLiveNextExercise ?? 'Next exercise',
      onTap: index == plan.length - 1 ? null : () => goExercise(index + 1),
      child: HealthIcon(LucideIcons.chevronRight,
          size: 20, color: index == plan.length - 1 ? p.line : p.ink3),
    );
    final position = Text(
        l?.activityLiveExerciseOf(index + 1, plan.length) ??
            'EXERCISE ${index + 1} OF ${plan.length}',
        textAlign: TextAlign.center, style: F.over.copyWith(color: p.ink3));
    final stacked = bigText(c) && !resting;
    final muscle = resting ? null : primaryLiftLabel(key, l);
    final selector = Pressable(
      semanticLabel: l?.activityLiveChangeExercise ?? 'Change exercise',
      onTap: changeExercise,
      child: resting
          ? Text(l?.activityLiveChangeExercise ?? 'Change exercise',
              style: F.cap.copyWith(color: p.ink),
              textAlign: TextAlign.center)
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (!stacked && hasLiftGuide(key) &&
                  MediaQuery.sizeOf(c).width >= MediaQuery.textScalerOf(c).scale(350)) ...[
                liftThumbnail(c, key, size: 54),
                const SizedBox(width: S.x2),
              ],
              Flexible(child: Column(
                crossAxisAlignment: stacked ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  if (muscle != null) Text(muscle, style: F.cap.copyWith(color: p.ink2)),
                  Text(exercise, textAlign: stacked ? TextAlign.center : TextAlign.start,
                    style: (stacked ? F.head : F.t2).copyWith(color: p.ink, fontWeight: FontWeight.w800)),
                ],
              )),
              const SizedBox(width: S.x1),
              HealthIcon(LucideIcons.chevronsUpDown, size: 15, color: p.ink3),
            ]),
    );
    final exerciseNavigation = Column(children: [
      Row(children: [previous, Expanded(child: stacked ? position : selector), next]),
      if (stacked) selector,
    ]);
    String formatLoad(double value) =>
        '${_fmt(value, u)} ${uiText(c, u?.weightUnit ?? 'kg')}';
    final range = repRangeFor(key);
    final goal = _goal(key);
    final step = _increment;
    final available = step.available;
    final warmupsHere = warmups.where((s) => s.exerciseKey == key).toList();
    final goalLabel = !guided ? '' : _timed
        ? (de ? '$plannedSets Arbeitssätze · Sekunden' : '$plannedSets working sets · seconds')
        : range == RepRange.standard
        ? l?.growthSetGoal(plannedSets) ?? '$plannedSets working sets · 8–12 reps'
        : de ? '$plannedSets Arbeitssätze · ${range.label} Wiederholungen'
            : '$plannedSets working sets · ${range.label} reps';
    final group = _group;
    // Keep effort and both editable amounts within reach on short screens.
    // Longer logs and side-by-side histories stay below the input controls.
    final viewport = MediaQuery.sizeOf(c);
    final tableFirst = guided && side == null && group == null &&
        viewport.height - MediaQuery.viewPaddingOf(c).vertical >= 730 &&
        viewport.width >= 370 && MediaQuery.textScalerOf(c).scale(17) <= 17 &&
        warmupsHere.length + max(goal ?? 0, currentSets.length + 1) <= 3;
    final table = LiveSetTable(
          confirmed: currentSets,
          timed: _timed,
          draftHoldSec: _timed ? holdSec : null,
          draftSide: side,
          onEdit: (i) => _editLoggedSet(c, currentSets[i], u, setNumber: setNumberFor(currentSets, i)),
          formatLoad: formatLoad,
          goal: goal,
          warmups: warmupsHere,
          onEditWarmup: (i) => _warmup(exercise, warmupsHere[i]),
          draft: (
            load: needsLoad || bodyweight ? null : kg,
            bodyweight: bodyweight,
            reps: reps,
            rpe: rpe,
          ),
          increment: step.kg > 0 && available.isEmpty
              ? formatLoad(step.kg) : null,
          onIncrement: () => _editIncrement(c),
        );
    final exerciseControls = Column(children: [
      if (!resting) ...[
        exerciseNavigation,
        if (group != null)
          Pressable(
            key: const ValueKey('edit-superset'),
            onTap: _editGroup,
            child: Text(
              '${de ? "Supersatz" : "Superset"} · ${group.indexOf(key)+1}/${group.length} · ${group.map((k) => exerciseByKey(k)?.labelFor(Localizations.localeOf(c).languageCode) ?? k).join(" → ")}',
              textAlign: TextAlign.center, style: F.cap.copyWith(color: p.ink)),
          ),
        Text(setLabel,
          style: F.head.copyWith(
              color: p.on(C.domMove),
              fontFeatures: const [FontFeature.tabularFigures()])),
      ],
      if (guided && _timed)
        Text(goalLabel, textAlign: TextAlign.center, style: F.subhead.copyWith(color: p.ink2))
      else if (guided)
        Pressable(
          semanticLabel: goalLabel,
          onTap: () => _editRepRange(c, exercise),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x2),
            decoration: BoxDecoration(color: p.card2, borderRadius: R.rPill),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
            HealthIcon(LucideIcons.repeat2, size: 15, color: p.on(C.domMove)),
            const SizedBox(width: S.x2),
            Flexible(child: Text(
                de ? '$plannedSets ${plannedSets == 1 ? "Arbeitssatz" : "Arbeitssätze"} · ${range.label} Wdh.' : goalLabel,
                textAlign: TextAlign.center, style: F.subhead.copyWith(color: p.ink2, fontWeight: FontWeight.w400))),
            const SizedBox(width: S.x1),
            HealthIcon(LucideIcons.chevronsUpDown, size: 15, color: p.ink3),
          ])),
        ),
      const SizedBox(height: S.x2),
      if (!resting) ...[
        if (side != null)
          Wrap(alignment: WrapAlignment.center, spacing: S.x2, runSpacing: S.x1,
            children: [
              for (final option in LiftSide.values)
                HealthChoice(
                  key: ValueKey('set-side-${option.name}'),
                  selected: side == option,
                  label: Text(sideLabel(option, de)),
                  onSelected: (_) => _selectSide(option),
                ),
            ]),
        if (tableFirst) ...[table, const SizedBox(height: S.x3)],
        ..._entry(p, c),
        const SizedBox(height: S.x3),
        if (!_pinSetAction(c)) _setAction(c),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: S.x4,
          children: [
            Pressable(
              key: const ValueKey('add-warmup'),
              onTap: () => _warmup(exercise),
              child: Text(de ? 'Aufwärmsatz' : 'Warm-up set',
                  style: F.subhead.copyWith(color: p.ink)),
            ),
            if (goal != 0)
              Pressable(
                key: const ValueKey('edit-set-goal'),
                onTap: () => _editGoal(exercise),
                child: Text([
                  if (side != null) de ? 'Satzziel je Seite' : 'Set goal per side'
                  else de ? 'Satzziel' : 'Set goal',
                  if (side != null) _progress(key, goal, de)
                  else if (goal != null) '${currentSets.length}/$goal',
                ].join(' · '), style: F.subhead.copyWith(color: p.ink)),
              ),
          ],
        ),
        const SizedBox(height: S.x2),
        if (!tableFirst) ...[
          Divider(height: 1, color: p.line),
          table,
        ],
      ],
    ]);
    final recommendation = guided
        ? Text(
            plannedSets == 0
                ? (l?.soreRest ?? 'Rest this exercise today')
                : !_pending(key)
                    ? (l?.growthComplete ??
                        'Set target reached. Finish or add another set.')
                    : _timed
                        ? (de ? 'Erfasse die tatsächlich gehaltene Zeit in Sekunden.'
                            : 'Log the actual duration in seconds.')
                    : switch (rule) {
                        LiftRule.first => l?.growthFirst ??
                            'Choose a load that leaves about two reps in reserve.',
                        LiftRule.repeat => l?.growthRepeat ??
                            'Repeat the last set. Adjust to what you actually lift.',
                        LiftRule.addLoad when range != RepRange.standard => de
                            ? 'Alle Zielsätze mit ${range.max} Wiederholungen und Reserve geschafft. Probiere die nächste Gewichtsstufe.'
                            : 'All target sets reached ${range.max} reps with reserve. Try the next load.',
                        LiftRule.addLoad => l?.growthAddLoad ??
                            'All sets reached 12 with reserve. Try the next load.',
                        LiftRule.addRep => l?.growthAddRep ??
                            'Your last session left room for another rep.',
                        LiftRule.ease => l?.growthEase ??
                            'Last set was very hard. Aim one rep lower or reduce the load.',
                      },
            textAlign: TextAlign.center,
            style: F.body.copyWith(color: p.ink2))
        : null;
    final planActions = <Widget>[
      if (recommendation != null && !resting) ...[
        const SizedBox(height: S.x3),
        recommendation,
        const SizedBox(height: S.x3),
      ],
      if (resting && hasLiftGuide(key))
        Pressable(
          key: const ValueKey('live-lift-guide'),
          onTap: () => showLiftGuide(c, key),
          child: Text(de ? 'Anleitung · $exercise' : 'Technique · $exercise',
              textAlign: TextAlign.center, style: F.subhead.copyWith(color: p.ink)),
        ),
      if (resting)
        Pressable(
        onTap: addExercise,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          HealthIcon(LucideIcons.plus, size: 15, color: p.ink),
          const SizedBox(width: S.x1),
          Flexible(child: Text(l?.activityLiveAddExerciseTitle ?? 'Add exercise',
              style: F.cap.copyWith(
                  color: p.ink, fontWeight: FontWeight.w600))),
        ]),
      ),
      if (resting && plan.any((k) => _goal(k) != 0))
        Pressable(
          key: const ValueKey('live-save-template'),
          onTap: () => saveLiveTemplate(c, {for (final k in plan) k: _goal(k)}),
          child: Text(de ? 'Als neue Vorlage sichern' : 'Save as new template',
              textAlign: TextAlign.center, style: F.subhead.copyWith(color: p.ink)),
        ),
      const SizedBox(height: S.x4),
    ];
    final volume = log.volumeKg;
    final sessionCount = l?.activityLiveSetsCountSubtitle(log.setCount) ??
        '${log.setCount} ${log.setCount == 1 ? 'SET' : 'SETS'}';
    final historySets = resting
        ? logged.where((s) => s.exerciseKey == historyKey).toList()
        : currentSets;
    final history = <Widget>[
      if (logged.isNotEmpty) ...[
        Wrap(spacing: S.x3, runSpacing: S.x1, children: [
          if (volume != null)
            Text('${l?.activitySummaryTotalVolume ?? 'Total volume'} '
                '${grouped(u?.weightValue(volume) ?? volume)} ${uiText(c, u?.weightUnit ?? 'kg')}',
                style: F.body.copyWith(color: p.ink)),
          if (log.repCount > 0)
            Text(l?.activityLiveRepsOnly(log.repCount) ?? '${log.repCount} reps',
                style: F.body.copyWith(color: p.ink)),
          if (log.holdSeconds > 0)
            Text('${de ? "Satzdauer gesamt" : "Total set time"} ${log.holdSeconds} s',
                style: F.body.copyWith(color: p.ink)),
        ]),
        const SizedBox(height: S.x3),
      ],
      if (resting && historySets.isNotEmpty) ...[
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            exerciseByKey(historyKey)?.labelFor(
                    Localizations.localeOf(c).languageCode) ?? historyKey,
            style: F.over.copyWith(color: p.ink3),
          ),
        ),
        const SizedBox(height: S.x3),
        Surface(
          pad: const EdgeInsets.symmetric(horizontal: S.x4),
          child: LiveSetTable(
            confirmed: historySets,
            formatLoad: formatLoad,
            onEdit: (i) =>
                _editLoggedSet(c, historySets[i], u, setNumber: setNumberFor(historySets, i)),
          ),
        ),
        const SizedBox(height: S.x5),
      ],
      if (hist?.previous != null || hist?.best != null)
        Row(children: [
          if (hist?.previous case final previous?)
            Expanded(
                child: _ref(c, p, l?.activityLivePreviousLabel ?? 'Previous',
                    previous)),
          if (hist?.previous != null && hist?.best != null)
            const SizedBox(width: S.x3),
          if (hist?.best case final best?)
            Expanded(
                child: _ref(c, p, l?.activityLiveBestLabel ?? 'Best', best,
                    gold: true)),
        ]),
    ];
    return Column(children: [
      if (resting) ...[
        Surface(child: _restCard(p, c)),
        const SizedBox(height: S.x3),
        Surface(
          pad: EdgeInsets.zero,
          child: ExpansionTile(
            title: Text(l?.activityLiveNextLabel ?? 'UP NEXT',
                style: F.over.copyWith(color: p.ink2)),
            subtitle: Text('$exercise · $setLabel', style: F.head.copyWith(color: p.ink)),
            childrenPadding: const EdgeInsets.all(S.x3),
            children: [
              if (recommendation != null) ...[recommendation, const SizedBox(height: S.x2)],
              exerciseControls,
              exerciseNavigation,
              ...planActions,
            ],
          ),
        ),
        const SizedBox(height: S.x2),
        ExpansionTile(
          title: Text(sessionCount, style: F.over.copyWith(color: p.ink2)),
          children: history,
        ),
      ] else ...[
        Surface(child: exerciseControls),
        ...planActions,
        if (logged.isNotEmpty)
          Text(sessionCount, style: F.over.copyWith(color: p.ink2)),
        ...history,
      ],
      heart,
      if (_session != null && !widget.private)
        ValueListenableBuilder<bool>(
          valueListenable: LiveActivity.unavailable,
          builder: (_, unavailable, _) => unavailable
              ? TextButton(onPressed: LiveActivity.openSettings, child: Text(de
                  ? 'Keine Live-Anzeige · iOS-Einstellungen öffnen'
                  : 'Live Activity unavailable · Open iOS settings'))
              : const SizedBox.shrink(),
        ),
    ]);
  }

  List<Widget> _entry(P p, BuildContext c) {
    final l = AppLocalizations.of(c);
    final u = unitsOf(c);
    final weightLabel = l?.activityLiveWeightLabel ?? 'WEIGHT';
    final timed = _timed;
    final repsLabel = timed
        ? secondsLabel(Localizations.localeOf(c).languageCode == 'de').toUpperCase()
        : l?.activityLiveRepsLabel ?? 'REPS';
    final amount = timed ? holdSec?.toString() ?? '—' : '$reps';
    final weight = bodyweight ? (l?.activityLiveBwAbbrev ?? 'BW')
        : needsLoad ? '—' : _fmt(kg, u);
    final unit = bodyweight ? '' : uiText(c, u?.weightUnit ?? 'kg');
    return [
      LayoutBuilder(builder: (context, bounds) {
        // Keep both fields and both steppers aligned. Units, translated
        // labels and Dynamic Type must fit without breaking a number.
        final column = (bounds.maxWidth - 1) / 2;
        double width(String text, TextStyle style) => TextPainter.computeWidth(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
        );
        final fieldWidth = column - 2 * S.tap;
        final paired = !bigText(context) && fieldWidth >= S.tap &&
            width(weightLabel, F.over) + width(unit, F.over) + S.x2 <= column &&
            width(repsLabel, F.over) <= column &&
            width(weight, F.n24) + S.x1 <= fieldWidth &&
            width(amount, F.n24) + S.x1 <= fieldWidth;
        final load = strengthStepper(c, p, weightLabel, weight, unit,
          () => _stepLoad(c, false), () => _stepLoad(c, true), () => _editWeight(c, u), paired: paired);
        final count = strengthStepper(c, p, repsLabel, amount, '',
          () => _stepAmount(c, -1), () => _stepAmount(c, 1),
          () => timed ? _editSeconds(c) : _editReps(c), paired: paired);
        return Container(
          key: const ValueKey('strength-stepper-panel'),
          padding: const EdgeInsets.symmetric(vertical: S.x2),
          decoration: BoxDecoration(color: p.card2, borderRadius: R.rMd),
          child: paired
              ? Row(children: [
                  Expanded(child: count),
                  SizedBox(height: S.tap, child: VerticalDivider(width: 1, color: p.line)),
                  Expanded(child: load),
                ])
              : Column(children: [
                  count, Divider(height: S.x2, color: p.line), load,
                ]),
        );
      }),
      Align(
        alignment: Alignment.center,
        child: Pressable(
          onTap: () => setState(() {
            _editedTarget = _editedLoad = true;
            bodyweight = !bodyweight;
          }),
          child: Text(
              bodyweight
                  ? (l?.activityLiveBodyweightExcludedNote ??
                      'Bodyweight — left out of volume')
                  : (l?.activityLiveLogAsBodyweight ?? 'Log as bodyweight'),
              style: F.cap.copyWith(color: p.ink2)),
        ),
      ),
      const StrengthRpeHelp(),
      StrengthRpePicker(value: rpe, onChanged: (v) => setState(() => rpe = v)),
    ];
  }

  Widget _restCard(P p, BuildContext c) {
    final l = AppLocalizations.of(c);
    final u = unitsOf(c);
    final last = logged.last;
    final exercise = exerciseByKey(last.exerciseKey)
            ?.labelFor(Localizations.localeOf(c).languageCode) ??
        last.exerciseKey;
    final number = logged.where((s) => s.exerciseKey == last.exerciseKey && s.side == last.side).length;
    final setLabel = l?.activityLiveSetNumber(number) ?? 'Set $number';
    final load = last.loadKg;
    final label = last.timed || last.side != null
        ? setAmount(last, Localizations.localeOf(c).languageCode == 'de',
            (kg) => '${_fmt(kg, u)} ${uiText(c, u?.weightUnit ?? 'kg')}')
        : load == null
        ? l?.activityLiveRepsLoggedBodyweight(last.reps) ?? '${last.reps} reps logged'
        : l?.presentationWeightRepsLogged(_fmt(load, u),
                uiText(c, u?.weightUnit ?? 'kg'), last.reps) ??
            '${_fmt(load, u)} ${u?.weightUnit ?? 'kg'} × ${last.reps} logged';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$exercise · $setLabel', style: F.t2.copyWith(color: p.ink)),
      const SizedBox(height: S.x1),
      Text(label, style: F.body.copyWith(color: p.ink)),
      Text('RPE ${last.rpe ?? '—'}', style: F.body.copyWith(color: p.ink2)),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => _editLoggedSet(c, last, u, setNumber: number),
          icon: HealthIcon(LucideIcons.pencil, size: 15, color: p.ink),
          label: Text(l?.editLoggedSet(number) ?? 'Edit set $number',
              style: F.body.copyWith(color: p.ink)),
        ),
      ),
      Divider(color: p.line),
      const SizedBox(height: S.x2),
      Text(l?.activityLiveRestingHeader ?? 'RESTING', textAlign: TextAlign.center,
          style: F.over.copyWith(color: p.on(C.domMove))),
      ValueListenableBuilder<int>(
        valueListenable: restLeft,
        builder: (_, seconds, _) =>
            Text(clock(seconds), textAlign: TextAlign.center, style: F.n34.copyWith(color: p.ink)),
      ),
      const SizedBox(height: S.x2),
      _restActions(c),
    ]);
  }

  Future<void> _editLoggedSet(
      BuildContext c, LoggedSet targetSet, UnitsController? u,
      {int setNumber = 1}) async {
    final editingRestSet = restLeft.value > 0 && identical(targetSet, logged.last);
    final res = await showEditSetDialog(
      c,
      set: targetSet,
      setIndex: setNumber,
      units: u,
    );
    if (!mounted || res == null) return;
    setState(() {
      if (res.deleted) {
        if (editingRestSet) {
          _rest?.cancel();
          restLeft.value = 0;
          index = plan.indexOf(targetSet.exerciseKey);
        }
        logged.remove(targetSet);
      } else {
        final idx = logged.indexOf(targetSet);
        final isLatest = idx >= 0 && idx == logged.length - 1;
        if (idx >= 0) {
          logged[idx] = targetSet.copyWith(
            loadKg: res.loadKg,
            clearLoadKg: res.loadKg == null,
            reps: res.reps,
            holdSec: res.holdSec,
            rpe: res.rpe,
            clearRpe: res.rpe == null,
          );
        }
        if (isLatest && !guided && !_editedTarget &&
            targetSet.exerciseKey == key && targetSet.side == _side) {
          holdSec = res.holdSec;
          kg = res.loadKg ?? 0;
          bodyweight = needsLoad = res.loadKg == null;
          reps = res.reps;
        }
      }
      if (res.deleted && (_timed || _split(key))) {
        _chosenSides.remove(key);
        _seedFromHistory();
      } else if (guided && !_editedTarget) {
        _applyTarget();
      }
    });
    _persist();
  }

  Future<void> _editGoal(String exercise) async {
    final lift = key;
    final de = Localizations.localeOf(context).languageCode == 'de';
    final choice = await chooseWorkSets(context,
        _split(lift) ? '$exercise · ${de ? 'je Seite' : 'per side'}' : exercise,
        _goal(lift));
    if (!mounted || key != lift || choice == null) return;
    setState(() {
      if (choice == 0) {
        _workGoals.remove(lift);
      } else {
        _workGoals[lift] = choice;
      }
      if (guided && !_editedTarget) _applyTarget();
    });
    _persistPlan();
  }

  Future<void> _warmup(String exercise, [LoggedSet? initial]) async {
    final lift = key;
    final side = initial == null ? _side : initial.side;
    final title = side == null ? exercise
        : '$exercise · ${sideLabel(side, Localizations.localeOf(context).languageCode == 'de')}';
    final result = await editWarmup(context, title, _increment,
        bodyweight: bodyweight, initial: initial, timed: initial?.timed ?? _timed);
    if (!mounted || key != lift || result == null) return;
    setState(() {
      if (result.deleted) {
        warmups.remove(initial);
      } else if (initial == null) {
        warmups.add(LoggedSet(lift, result.reps,
            holdSec: result.holdSec, note: side?.marker ?? '',
            loadKg: result.loadKg, at: DateTime.now()));
      } else {
        final i = warmups.indexOf(initial);
        if (i >= 0) {
          warmups[i] = initial.copyWith(reps: result.reps, holdSec: result.holdSec,
              loadKg: result.loadKg, clearLoadKg: result.loadKg == null);
        }
      }
    });
    _persistPlan();
  }

  Future<void> _chooseEquipment(String exercise) async {
    final step = _increment;
    final selected = await chooseEquipment(context, exercise, step);
    if (!mounted || key != step.exercise || selected == null) return;
    if (!Prefs.loaded) await Prefs.ensureLoaded();
    if (!mounted || key != step.exercise || selected == step.profile) return;
    final saved = await step.selectProfile(selected,
        create: selected.isNotEmpty && !step.profiles.contains(selected));
    if (!mounted || key != step.exercise) return;
    if (!saved) {
      _limitHint(context, Localizations.localeOf(context).languageCode == 'de'
          ? 'Gerät konnte nicht gespeichert werden.'
          : 'Could not save equipment.');
      return;
    }
    setState(_refreshEquipment);
  }

  Future<void> _editRepRange(BuildContext c, String name) async {
    final lift = key;
    final initial = repRangeFor(lift);
    final choice = await chooseRepRange(c, name, initial);
    if (!mounted || choice == null || choice == initial || key != lift) return;
    if (!Prefs.loaded) await Prefs.ensureLoaded();
    if (!mounted || key != lift) return;
    final saved = await saveRepRange(lift, choice);
    if (!mounted || key != lift) return;
    setState(() {
      if (!_editedTarget) _applyTarget();
    });
    if (!saved) {
      _limitHint(context, Localizations.localeOf(context).languageCode == 'de'
          ? 'Wiederholungsbereich konnte nicht dauerhaft gespeichert werden.'
          : 'Could not save this rep range for future workouts.');
    }
  }

  Future<void> _chooseLoads(BuildContext c, String name) async {
    final step = _increment;
    final changed = await editLoadList(c, step, name);
    if (!mounted || !changed || key != step.exercise) return;
    setState(_refreshEquipment);
  }

  void _refreshEquipment() {
    // A rep edit does not turn a suggested weight into a manual override.
    if (_editedLoad) return;
    final manualReps = _editedTarget ? reps : null;
    final manualHold = _editedTarget ? holdSec : null;
    if (guided) {
      _applyTarget();
    } else {
      _seedFreeLoad();
    }
    if (manualReps != null) reps = manualReps;
    if (manualHold != null) holdSec = manualHold;
  }

  Future<void> _editIncrement(BuildContext c) async {
    final step = _increment;
    final de = Localizations.localeOf(c).languageCode == 'de';
    final standard = _fmt(step.defaultKg, _units);
    final title = de ? 'Gewichtsschritt' : 'Weight increment';
    final exercise = def?.labelFor(Localizations.localeOf(c).languageCode) ?? key;
    final result = await _numberDialog<double>(
      c,
      title: exercise,
      fieldLabel: title,
      initial: _fmt(step.kg, _units),
      decimal: true,
      suffix: step.unit,
      reset: (label: '${de ? 'Standard' : 'Default'} ($standard ${step.unit})',
          value: step.defaultKg),
      check: (text) {
        final value = step.parse(text);
        if (value != null) return (value: value, error: null);
        return (value: null, error: step.imperial
            ? (de ? '0,5–1100 lb in 0,5er-Schritten' : '0.5–1100 lb in half pounds')
            : (de ? '0,01–500 kg, bis zu zwei Nachkommastellen' : '0.01–500 kg, up to two decimals'));
      },
    );
    if (!mounted || result == null || step.exercise != key) return;
    if (!Prefs.loaded) await Prefs.ensureLoaded();
    if (!mounted || step.exercise != key) return;
    final saved = await step.save(result);
    if (!mounted || step.exercise != key) return;
    setState(() {
      if (guided && !_editedTarget) _applyTarget();
    });
    if (!saved) {
      _limitHint(context, de
          ? 'Gewichtsschritt konnte nicht dauerhaft gespeichert werden.'
          : 'Could not save this weight increment for future sessions.');
    }
  }

  void _stepLoad(BuildContext c, bool increase) {
    if (bodyweight || _increment.kg == 0) {
      _editWeight(c, _units);
      return;
    }
    final next = _increment.step(kg, increase: increase);
    if (increase ? next <= kg : next >= kg) {
      final choices = _increment.available;
      _limitHint(c, choices.isEmpty ? strengthLoadRangeText(c, _units)
          : '${_fmt(choices.first, _units)}–${_fmt(choices.last, _units)} ${_increment.unit}');
      return;
    }
    setState(() {
      _editedTarget = _editedLoad = true;
      kg = next;
      needsLoad = false;
    });
  }

  void _stepAmount(BuildContext c, int delta) {
    if (_timed) {
      final next = ((holdSec ?? 0) + delta).clamp(1, kMaxHoldSec);
      if (next == holdSec || holdSec == null && delta < 0) {
        _limitHint(c, secondsRange(Localizations.localeOf(c).languageCode == 'de'));
        return;
      }
      setState(() {
        _editedTarget = true;
        holdSec = next;
      });
      return;
    }
    final next = (reps + delta).clamp(1, kMaxStrengthReps);
    if (next == reps) _limitHint(c, uiText(c, 'Must be 1–200 reps'));
    setState(() {
      _editedTarget = true;
      reps = next;
    });
  }

  void _limitHint(BuildContext c, String msg) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.maybeOf(c)
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  /// One text-field dialog for both weight and reps. [check] returns the value
  /// to accept or an error to show under the field (never a silent clamp).
  Future<T?> _numberDialog<T>(
    BuildContext c, {
    required String title,
    required String initial,
    required bool decimal,
    String? suffix,
    String? hint,
    String? fieldLabel,
    ({String label, T value})? reset,
    required ({T? value, String? error}) Function(String text) check,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    String? errorText;
    final picked = await showHealthDialog<T>(
      context: c,
      builder: (dc) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submit() {
            final r = check(ctrl.text.trim());
            if (r.error != null) {
              setDialogState(() => errorText = r.error);
              return;
            }
            Navigator.of(dc).pop(r.value);
          }

          return healthAlert(
            backgroundColor: p.card,
            title: Text(title, style: F.head.copyWith(color: p.ink)),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: decimal
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.number,
              style: F.body.copyWith(color: p.ink),
              cursorColor: p.ink,
              decoration: InputDecoration(
                labelText: suffix == null ? title : '${fieldLabel ?? title} ($suffix)',
                labelStyle: F.over.copyWith(color: p.ink3),
                hintText: hint,
                hintStyle: F.body.copyWith(color: p.ink3),
                suffixText: suffix,
                suffixStyle: F.body.copyWith(color: p.ink3),
                errorText: errorText,
                errorMaxLines: 4,
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: p.line),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: p.ink),
                ),
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              if (reset != null)
                TextButton(
                  onPressed: () => Navigator.of(dc).pop(reset.value),
                  child: Text(reset.label, style: F.body.copyWith(color: p.ink2)),
                ),
              TextButton(
                onPressed: () => Navigator.of(dc).pop(),
                child: Text(
                  l?.actionCancel ?? 'Cancel',
                  style: F.body.copyWith(color: p.ink2),
                ),
              ),
              TextButton(
                onPressed: submit,
                child: Text(
                  l?.actionDone ?? 'Done',
                  style: F.body.copyWith(
                    color: p.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    // Not disposed: the dialog's exit animation still builds the field after
    // this returns, and a bare controller holds nothing once the field is gone.
    return picked;
  }

  Future<void> _editWeight(BuildContext c, UnitsController? u) async {
    final currentText = bodyweight || needsLoad ? '' : _fmt(kg, u);
    final picked = await _numberDialog<double>(
      c,
      title: AppLocalizations.of(c)?.activityLiveWeightLabel ?? 'Weight',
      initial: currentText,
      decimal: true,
      suffix: u?.weightUnit ?? 'kg',
      hint: (u?.isImperial ?? false) ? '135' : '60',
      check: (text) {
        if (text.isEmpty) return (value: null, error: uiText(c, 'Enter a value'));
        if (text == currentText) return (value: kg, error: null);
        final parsed = u != null ? u.weightToKg(text) : parseTypedNumber(text);
        if (parsed == null) {
          return (value: null, error: uiText(c, 'Invalid number'));
        }
        if (!strengthLoadInRange(parsed, u)) {
          return (value: null, error: strengthLoadRangeText(c, u));
        }
        return (value: parsed, error: null);
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _editedTarget = _editedLoad = true;
      needsLoad = false;
      kg = picked;
      bodyweight = false;
    });
  }

  Future<void> _editSeconds(BuildContext c) async {
    final de = Localizations.localeOf(c).languageCode == 'de';
    final picked = await _numberDialog<int>(
      c,
      title: secondsLabel(de),
      initial: holdSec?.toString() ?? '',
      decimal: false,
      check: (text) {
        final n = int.tryParse(text, radix: 10);
        if (n == null || n < 1 || n > kMaxHoldSec) {
          return (value: null, error: secondsRange(de));
        }
        return (value: n, error: null);
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _editedTarget = true;
      holdSec = picked;
    });
  }

  Future<void> _editReps(BuildContext c) async {
    final picked = await _numberDialog<int>(
      c,
      title: AppLocalizations.of(c)?.activityLiveRepsLabel ?? 'Reps',
      initial: '$reps',
      decimal: false,
      check: (text) {
        final n = int.tryParse(text);
        if (n == null || n < 1 || n > kMaxStrengthReps) {
          return (value: null, error: uiText(c, 'Must be 1–200 reps'));
        }
        return (value: n, error: null);
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _editedTarget = true;
      reps = picked;
    });
  }

  Widget _ref(BuildContext c, P p, String label, LoggedSet s,
      {bool gold = false}) {
    final l = AppLocalizations.of(c);
    final u = unitsOf(c);
    return Surface(
        pad: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x3),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (gold) ...[
              HealthIcon(LucideIcons.trophy, size: 12, color: p.ink),
              const SizedBox(width: S.x1),
            ],
            Text(label.toUpperCase(),
                style: F.over
                    .copyWith(color: gold ? p.ink : p.ink3)),
          ]),
          const SizedBox(height: S.x2),
          Text(
            s.timed || s.side != null
                ? setAmount(s, Localizations.localeOf(c).languageCode == 'de',
                    (kg) => '${_fmt(kg, u)} ${uiText(c, u?.weightUnit ?? 'kg')}')
                : s.loadKg == null
                ? (l?.activityLiveRepsOnly(s.reps) ?? '${s.reps} reps')
                : '${_fmt(s.loadKg!, u)} ${uiText(c, u?.weightUnit ?? 'kg')} × ${s.reps}',
              style: F.cap
                  .copyWith(color: p.ink, fontWeight: FontWeight.w600)),
        ]),
      );
  }

  /// [d] is always in kg (storage unit); [u] converts + rounds for display
  /// the same way its edit-field does. Null [u] (a golden, or no unit
  /// context) shows metric untouched.
  String _fmt(double d, [UnitsController? u]) {
    final imperial = u?.isImperial ?? false;
    final v = imperial ? roundLbHalf(u!.weightValue(d)) : (u?.weightValue(d) ?? d);
    return formatStrengthWeight(v);
  }
}

// ══════════════ SWIMMING — laps are counted, not measured ══════════════

class LiveSwim extends StatefulWidget {
  final Activity a;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final SessionFinish? onFinish;
  const LiveSwim(this.a,
      {super.key,
      this.feed,
      this.weightKg,
      this.private = false,
      this.onFinish});

  @override
  State<LiveSwim> createState() => _LiveSwimState();
}

class _LiveSwimState extends State<LiveSwim> {
  int poolLen = 25;
  int stroke = 0;
  final lapAt = <int>[]; // elapsed seconds at each lap
  static const strokes = ['Free', 'Back', 'Breast', 'Fly'];
  static const pools = [20, 25, 33, 50];

  /// One lap per tap. A separate counter beside the timestamps is how this
  /// screen and the summary came to report different distances for the same
  /// swim.
  int get laps => lapAt.length;

  /// Seconds per lap, from the taps. The FIRST lap is measured from the start
  /// of the session; taking only the gaps between taps produced one time
  /// fewer than there were laps, and the summary — which counts these — then
  /// reported every swim one lap and one pool length short.
  ///
  /// Real units: the relative bar heights are derived from these on the way to
  /// the painter, not stored instead of them.
  List<int> get lapSecs => [
        for (var i = 0; i < lapAt.length; i++)
          lapAt[i] - (i == 0 ? 0 : lapAt[i - 1]),
      ];

  @override
  void initState() {
    super.initState();
    // Laps are counted by hand — nothing can recount them. Restore whatever
    // was tapped before this screen was rebuilt.
    final d = LiveDraft.current;
    if (d == null) return;
    for (final e in (d.data['lap_at'] as List? ?? const [])) {
      if (e is num) lapAt.add(e.toInt());
    }
    poolLen = (d.data['pool'] as num?)?.toInt() ?? poolLen;
    stroke = (d.data['stroke'] as num?)?.toInt() ?? stroke;
  }

  void _persist() {
    final d = LiveDraft.current;
    if (d == null) return;
    d.put('lap_at', List<int>.of(lapAt));
    d.put('pool', poolLen);
    d.put('stroke', stroke);
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    return LiveShell(
      widget.a,
      subtitle: l?.activityLivePoolSubtitle(
              poolLen, _strokeLabel(c, strokes[stroke]).toUpperCase()) ??
          '$poolLen m POOL · ${strokes[stroke].toUpperCase()}',
      private: widget.private,
      weightKg: widget.weightKg,
      onFinish: widget.onFinish,
      result: (elapsed) => _baseResult(widget.a,
          widget.feed?.call() ?? LiveFeed.none, widget.weightKg, elapsed,
          widget.private,
          lapSecs: lapSecs,
          poolLengthM: poolLen,
          stroke: strokes[stroke]),
      body: (ctx, elapsed) {
        final p = P.of(ctx);
        final l = AppLocalizations.of(ctx);
        final f = widget.feed?.call() ?? LiveFeed.none;
        final shell = ctx.findAncestorStateOfType<LiveShellState>()!;
        final secondaryStyle = TextButton.styleFrom(
          textStyle: F.cap.copyWith(fontWeight: FontWeight.w600),
          foregroundColor: p.on(C.blue),
          backgroundColor: p.card2,
          minimumSize: const Size(S.tap, S.tap),
          padding: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x1),
        );
        final secs = lapSecs;
        final measured = secs.where((s) => s > 0).toList();
        final recentStart = max(0, secs.length - 2);
        final gap = bigText(ctx) ? S.x1 : S.x2;
        return Column(children: [
          if (!bigText(ctx)) const SizedBox(height: S.x5),
          bigNum(
            p, '${laps * poolLen}', 'm',
            label: l?.workoutDistanceStatLabel ?? 'Distance',
            inlineLabel: bigText(ctx),
          ),
          if (!bigText(ctx)) SizedBox(height: gap),
          Text(
              l?.activityLiveLapsCount(laps, _strokeLabel(ctx, strokes[stroke])) ??
                  '$laps ${laps == 1 ? 'lap' : 'laps'} · ${strokes[stroke]}',
              style: F.body.copyWith(color: p.ink3)),
          SizedBox(height: bigText(ctx) ? S.x1 : S.x3),
          Semantics(
            button: true,
            enabled: !shell.paused,
            child: Pressable(
              semanticLabel: l?.activityLiveAddALap ?? 'Add a lap',
              onTap: shell.paused ? null : () {
                if (shell.paused) return;
                HapticFeedback.mediumImpact();
                setState(() => lapAt.add(elapsed));
                _persist();
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: shell.paused ? p.card2 : p.ink,
                    borderRadius: R.rPill),
                child: ExcludeSemantics(child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HealthIcon(LucideIcons.plus, size: 22,
                        color: shell.paused ? p.ink3 : p.onInk),
                    const SizedBox(width: S.x2),
                    Flexible(child: Text(l?.activityLiveLapButtonLabel ?? 'LAP',
                        style: F.head.copyWith(color: shell.paused ? p.ink3 : p.onInk))),
                  ],
                )),
              ),
            ),
          ),
          SizedBox(height: gap),
          if (secs.isNotEmpty) ...[
            LapRows(secs, C.blue, firstIndex: recentStart),
            SizedBox(height: gap),
          ],
          Wrap(
            alignment: WrapAlignment.center,
            spacing: S.x2,
            runSpacing: S.x1,
            children: [
              TextButton(
                style: secondaryStyle,
                onPressed: laps == 0 ? null : () {
                  if (lapAt.isEmpty) return;
                  HapticFeedback.selectionClick();
                  setState(() => lapAt.removeLast());
                  _persist();
                },
                child: Text(l?.activityLiveOneLapFewer ?? 'Remove last lap',
                    textAlign: TextAlign.center),
              ),
              TextButton(
                style: secondaryStyle,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => stroke = (stroke + 1) % strokes.length);
                  _persist();
                },
                child: Text(l?.activityLiveChangeStroke ?? 'Change stroke',
                    textAlign: TextAlign.center),
              ),
            ],
          ),
          SizedBox(height: bigText(ctx) ? S.x1 : S.x3),
          Text(l?.activityLivePoolLength ?? 'Pool length for all laps',
              style: F.cap.copyWith(color: p.ink2)),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: S.x1,
            children: [
              for (final len in pools)
                Semantics(
                  selected: poolLen == len,
                  child: Pressable(
                    semanticLabel: l?.activityLiveMetrePoolLabel(len) ?? '$len metre pool',
                    onTap: () {
                      setState(() => poolLen = len);
                      _persist();
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: bigText(ctx) ? S.x1 : S.x2,
                        vertical: S.x2,
                      ),
                      decoration: selectionDecoration(p, poolLen == len),
                      child: ExcludeSemantics(child: Text(
                        '$len ${uiText(ctx, 'm')}',
                        style: F.cap.copyWith(color: poolLen == len ? p.on(C.blue) : p.ink2),
                      )),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: S.x4),
          statRow(p, [
            (clock(elapsed), l?.activityLiveTimeUnit ?? 'time'),
            if (measured.isNotEmpty)
              (clock((measured.reduce((a, b) => a + b) / measured.length).round()),
                  l?.activityLiveAverageLap ?? 'Average lap'),
            ..._commonStats(ctx, widget.a, f, widget.weightKg, elapsed),
          ].take(3).toList()),
          const SizedBox(height: S.x3),
          if (recentStart > 0) LapRows(secs, C.blue, endIndex: recentStart),
          if (measured.isNotEmpty)
            Text(l?.activitySummaryFastest(clock(measured.reduce(min))) ??
                'Fastest ${clock(measured.reduce(min))}',
                style: F.cap.copyWith(color: p.ink3)),
          const SizedBox(height: S.x6),
          const SizedBox(height: S.x5),
          LiveHeart(f),
        ]);
      },
    );
  }
}

// ══════════════ FLOW — poses are stepped, breath is paced ══════════════

class LiveFlow extends StatefulWidget {
  final Activity a;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final SessionFinish? onFinish;
  const LiveFlow(this.a,
      {super.key,
      this.feed,
      this.weightKg,
      this.private = false,
      this.onFinish});

  @override
  State<LiveFlow> createState() => _LiveFlowState();
}

class _LiveFlowState extends State<LiveFlow>
    with SingleTickerProviderStateMixin {
  static const poses = [
    'Mountain', 'Forward fold', 'Plank', 'Warrior II', 'Triangle',
    'Chair', 'Pigeon', 'Bridge', 'Child\'s pose', 'Savasana',
  ];

  int pose = 0;

  /// The furthest pose this session actually reached.
  ///
  /// The record used to be `poses.sublist(0, pose + 1)` off the LIVE index,
  /// so stepping back to hold Bridge again deleted the two poses after it from
  /// a session in which they were done — and going back to Mountain at the end
  /// recorded '1 poses'.
  int reached = 0;
  int hold = 30;
  Timer? _hold;

  /// The breath ring's phase. Owned here, not by the painter, and it only
  /// runs while the platform allows animation — the ring is a pacer, so with
  /// motion off it simply rests open instead of looping invisibly.
  late final AnimationController breath =
      AnimationController(vsync: this, duration: Motion.breath)
        ..addStatusListener((s) {
          if (!mounted) return;
          if (s == AnimationStatus.completed) breath.reverse();
          if (s == AnimationStatus.dismissed) breath.forward();
        });

  @override
  void initState() {
    super.initState();
    pose = (LiveDraft.current?.data['pose'] as num?)?.toInt() ?? 0;
    reached = (LiveDraft.current?.data['pose_max'] as num?)?.toInt() ?? pose;
    // No `setState`: this body follows the shell's clock, which already
    // rebuilds it once a second, so the wrapper only bought a second rebuild
    // of the same subtree at the same rate.
    //
    // WHICH IS WHY THE PAUSE CHECK IS HERE. A paused session stops advancing
    // `elapsedSec`, so the shell stops repainting — and a hold that kept
    // counting behind a frozen screen would sit there wrong and then jump on
    // resume. It is a pacer for a pose being held; a paused session is not
    // holding anything.
    _hold = Timer.periodic(Motion.tick, (_) {
      if (!mounted || LiveDraft.current?.pausedAt != null) return;
      hold = hold > 0 ? hold - 1 : 30;
    });
  }

  /// Where in the sequence the session is. The hold countdown is not saved —
  /// it is a pacer, and restarting it on resume is honest.
  void _go(int to) {
    setState(() {
      pose = to.clamp(0, poses.length - 1);
      if (pose > reached) reached = pose;
      hold = 30;
    });
    LiveDraft.current?.put('pose', pose);
    LiveDraft.current?.put('pose_max', reached);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Both directions. The gate used to guard only the START, so turning
    // reduced motion on mid-session left the ring looping anyway — and there is
    // no way to turn it back off from inside a yoga flow.
    final on = Motion.enabled(context);
    if (on && !breath.isAnimating) {
      breath.forward();
    } else if (!on && breath.isAnimating) {
      breath.stop();
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    return LiveShell(
      widget.a,
      subtitle: l?.activityLivePoseOf(pose + 1, poses.length) ??
          'POSE ${pose + 1} OF ${poses.length}',
      private: widget.private,
      weightKg: widget.weightKg,
      onFinish: widget.onFinish,
      result: (elapsed) => _baseResult(widget.a,
          widget.feed?.call() ?? LiveFeed.none, widget.weightKg, elapsed,
          widget.private,
          // Never stepped through the sequence = no poses we know of, not
          // one 'Mountain' nobody did.
          poses: reached == 0 ? const [] : poses.sublist(0, reached + 1)),
      body: (ctx, elapsed) {
        final p = P.of(ctx);
        final l = AppLocalizations.of(ctx);
        final f = widget.feed?.call() ?? LiveFeed.none;
        return Column(children: [
          const SizedBox(height: S.x4),
          bigNum(p, clock(elapsed), '', label: l?.ecgDuration ?? 'Duration'),
          SizedBox(height: bigText(ctx) ? S.x2 : S.x6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(S.x3),
            decoration: BoxDecoration(borderRadius: R.rXl, color: p.card2),
            child: Column(children: [
              AnimatedBuilder(
                animation: breath,
                child: HealthIcon(LucideIcons.personStanding,
                    size: 32, color: p.on(C.blue)),
                builder: (_, icon) => CustomPaint(
                  painter: BreathRing(
                      animate(ctx, Curves.easeInOut.transform(breath.value)),
                      p.on(C.blue)),
                  child: SizedBox.square(
                    dimension: bigText(ctx) ? 76 : 104,
                    child: Center(child: icon),
                  ),
                ),
              ),
              Text(_poseLabel(ctx, poses[pose]),
                  textAlign: TextAlign.center, style: F.t2.copyWith(color: p.ink)),
              const SizedBox(height: S.x1),
              Text(l?.activityLiveHoldTime(clock(hold)) ?? 'Hold · ${clock(hold)}',
                  textAlign: TextAlign.center, style: F.cap.copyWith(color: p.on(C.blue))),
            ]),
          ),
          const SizedBox(height: S.x3),
          BigButton(l?.activityLiveNextPose ?? 'Next pose',
              icon: LucideIcons.chevronRight, color: C.teal,
              onTap: () => _go(pose + 1)),
          const SizedBox(height: S.x2),
          BigButton(l?.activityLivePreviousLabel ?? 'Previous',
              icon: LucideIcons.chevronLeft, color: C.teal, soft: true,
              onTap: () => _go(pose - 1)),
          const SizedBox(height: S.x5),
          Row(
            children: List.generate(
                poses.length,
                (i) => Expanded(
                      child: Container(
                        margin: EdgeInsets.only(
                            right: i == poses.length - 1 ? 0 : 3),
                        height: 5,
                        decoration: BoxDecoration(
                            color: i <= pose ? p.on(C.blue) : p.track,
                            borderRadius: R.rPill),
                      ),
                    )),
          ),
          const SizedBox(height: S.x6),
          LiveHeart(f),
        ]);
      },
    );
  }
}

// ══════════════ MATCH — the score is the parameter ══════════════

class LiveMatch extends StatefulWidget {
  final Activity a;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final SessionFinish? onFinish;
  const LiveMatch(this.a,
      {super.key,
      this.feed,
      this.weightKg,
      this.private = false,
      this.onFinish});

  @override
  State<LiveMatch> createState() => _LiveMatchState();
}

class _LiveMatchState extends State<LiveMatch> {
  int me = 0, them = 0;
  final sets = <(int, int)>[];

  @override
  void initState() {
    super.initState();
    // The score is typed, so it restores with the session. Stored flat —
    // [me, them, me, them, …] — because JSON has no tuples.
    final d = LiveDraft.current;
    if (d == null) return;
    final v = [
      for (final e in (d.data['score'] as List? ?? const []))
        if (e is num) e.toInt(),
    ];
    for (var i = 0; i + 1 < v.length; i += 2) {
      sets.add((v[i], v[i + 1]));
    }
    me = (d.data['me'] as num?)?.toInt() ?? 0;
    them = (d.data['them'] as num?)?.toInt() ?? 0;
  }

  /// Change the score and bank it in the same breath.
  void _score(VoidCallback change) {
    setState(change);
    _persist();
  }

  /// Every point and every closed set, the moment it is entered.
  void _persist() {
    final d = LiveDraft.current;
    if (d == null) return;
    d.put('score', [for (final s in sets) ...[s.$1, s.$2]]);
    d.put('me', me);
    d.put('them', them);
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    return LiveShell(
      widget.a,
      subtitle: l?.activityLiveMatchSetSubtitle(sets.length + 1) ??
          'SET ${sets.length + 1}',
      private: widget.private,
      weightKg: widget.weightKg,
      onFinish: widget.onFinish,
      result: (elapsed) => _baseResult(widget.a,
          widget.feed?.call() ?? LiveFeed.none, widget.weightKg, elapsed,
          widget.private,
          gameScore: [...sets, if (me > 0 || them > 0) (me, them)]),
      body: (ctx, elapsed) {
        final p = P.of(ctx);
        final l = AppLocalizations.of(ctx);
        final f = widget.feed?.call() ?? LiveFeed.none;
        return Column(children: [
          const SizedBox(height: S.x4),
          bigNum(p, clock(elapsed), '', label: l?.ecgDuration ?? 'Duration'),
          const SizedBox(height: S.x6),
          Row(children: [
            Expanded(
                child: _side(ctx, p, l?.activityLiveYouLabel ?? 'YOU', me,
                    p.on(C.blue),
                    () => _score(() => me++),
                    () => _score(() => me = (me - 1).clamp(0, 99)))),
            Container(width: 1, height: 120, color: p.line),
            Expanded(
                child: _side(ctx, p, l?.activityLiveOpponentLabel ?? 'OPPONENT',
                    them, p.ink2,
                    () => _score(() => them++),
                    () => _score(() => them = (them - 1).clamp(0, 99)))),
          ]),
          const SizedBox(height: S.x5),
          BigButton(l?.activityLiveEndSet ?? 'End set',
              color: widget.a.color,
              soft: true,
              onTap: () => _score(() {
                    sets.add((me, them));
                    me = 0;
                    them = 0;
                  })),
          const SizedBox(height: S.x5),
          if (sets.isNotEmpty) ...[
            Align(
                alignment: Alignment.centerLeft,
                child: Text(l?.activityLiveSetsListHeader ?? 'SETS',
                    style: F.over.copyWith(color: p.ink3))),
            const SizedBox(height: S.x3),
            Surface(
              pad: const EdgeInsets.symmetric(horizontal: S.x4),
              child: Column(children: [
                for (var i = 0; i < sets.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: S.x3),
                    child: Row(children: [
                      Expanded(
                          child: Text(
                              l?.activityLiveSetNumber(i + 1) ?? 'Set ${i + 1}',
                              style: F.body.copyWith(color: p.ink3))),
                      Text('${sets[i].$1} — ${sets[i].$2}',
                          style: F.n17.copyWith(
                              color: sets[i].$1 > sets[i].$2
                                  ? p.on(C.blue)
                                  : p.ink3)),
                    ]),
                  ),
                  if (i < sets.length - 1) Divider(color: p.line, height: 1),
                ],
              ]),
            ),
            const SizedBox(height: S.x5),
          ],
          LiveHeart(f),
        ]);
      },
    );
  }

  Widget _side(BuildContext c, P p, String label, int v, Color col,
      VoidCallback up, VoidCallback down) {
    final l = AppLocalizations.of(c);
    return Column(children: [
        Text(label, style: F.over.copyWith(color: p.ink3)),
        const SizedBox(height: S.x3),
        Pressable(
          semanticLabel: l?.activityLivePointLabel(label) ?? '$label point',
          onTap: () {
            HapticFeedback.mediumImpact();
            up();
          },
          child: Text('$v', style: F.n48.copyWith(color: col)),
        ),
        const SizedBox(height: S.x3),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          counterButton(p, LucideIcons.minus, p.ink2,
              l?.activityLiveDecrease(label) ?? '$label down', down,
              size: 40),
          const SizedBox(width: S.x3),
          counterButton(p, LucideIcons.plus, col,
              l?.activityLiveIncrease(label) ?? '$label up', up, size: 40),
        ]),
      ]);
  }
}

// ══════════════ INTERVAL — the rounds run themselves ══════════════

class LiveInterval extends StatefulWidget {
  final Activity a;
  final LiveFeedSource? feed;
  final double? weightKg;
  final bool private;
  final SessionFinish? onFinish;

  /// A buzz on the band at every phase change, when [Prefs.intervalBuzz] is on.
  final Future<void> Function()? buzz;

  /// Chosen on the setup screen (defaults match the old hardcoded values —
  /// nothing to migrate for a draft that predates this).
  final int workSec;
  final int restSec;
  final int rounds;

  /// This session's buzz switch, as chosen on setup. Null reads
  /// [Prefs.intervalBuzz], so the choice never depends on storage having saved.
  final bool? buzzOn;
  const LiveInterval(this.a,
      {super.key,
      this.feed,
      this.weightKg,
      this.private = false,
      this.onFinish,
      this.buzz,
      this.workSec = 45,
      this.restSec = 30,
      this.rounds = 8,
      this.buzzOn});

  @override
  State<LiveInterval> createState() => _LiveIntervalState();
}

class _LiveIntervalState extends State<LiveInterval> {
  // ponytail: the round position lives on the draft (written on every phase
  // flip and on dispose), so a minimise resumes where it left off. The
  // countdown does not run while the screen is gone; derive it from the
  // draft's clock if that ever matters.
  /// [widget.rounds] is how many pips the row starts with, NOT a plan the
  /// session runs to: nothing stops this timer at that round, so a session
  /// that keeps going simply grows the row.
  int round = 1;
  late int left;
  bool work = true;
  final _shell = GlobalKey<LiveShellState>();
  final done = <IntervalRound>[];
  Timer? _t;

  /// Heart-rate samples taken during the CURRENT round, so each finished
  /// round carries a real mean rather than the reading that happened to be on
  /// screen when it ended.
  final _roundHr = <int>[];

  @override
  void initState() {
    super.initState();
    left = widget.workSec;
    final saved = LiveDraft.current?.data['interval'];
    if (saved is Map) {
      round = (saved['round'] as num?)?.toInt() ?? round;
      work = saved['work'] != false;
      left = (saved['left'] as num?)?.toInt() ?? left;
      for (final h in (saved['hr'] as List?) ?? const []) {
        if (h is num) _roundHr.add(h.toInt());
      }
      for (final x in (saved['done'] as List?) ?? const []) {
        if (x is! List || x.length < 2) continue;
        done.add(IntervalRound((x[0] as num).toInt(), (x[1] as num).toInt(),
            avgHr: (x.length > 2 ? x[2] as num? : null)?.toInt()));
      }
    }
    _t = Timer.periodic(Motion.tick, (_) {
      if (!mounted) return;
      // PAUSE STOPS THE INTERVAL ENGINE. Without this the countdown kept
      // running while the session was paused: it buzzed and announced
      // "Work"/"Rest" at a phone in your pocket, advanced the round pips, and
      // BANKED IntervalRounds you never performed — so a five-minute pause
      // wrote four rounds of 45 s work into the summary while the elapsed
      // clock, which does subtract pauses, said the session was shorter than
      // the rounds it listed.
      //
      // The heart-rate sample is skipped too: readings taken while you stand
      // still would drag the round's mean down toward resting.
      if (_shell.currentState?.paused == true) return;
      final hr = widget.feed?.call().hr;
      if (hr != null && hr > 0) _roundHr.add(hr);
      setState(() {
        // Flip on the tick that reaches zero: a 45 s phase is 45 ticks, not
        // 45 plus a second parked on 00:00.
        if (--left > 0) return;
        HapticFeedback.mediumImpact();
        // The phone is in a pocket mid-interval: the band is the cue that
        // reaches you. Best effort, never awaited, never an error.
        final buzz = widget.buzz;
        if (buzz != null &&
            (widget.buzzOn ?? Prefs.getBool(Prefs.intervalBuzz, true))) {
          unawaited(buzz().catchError((_) {}));
        }
        final l = AppLocalizations.of(context);
        say(
            context,
            work
                ? (l?.activityLiveRestWord ?? 'Rest')
                : (l?.activityLiveWorkWord ?? 'Work'));
        if (work) {
          work = false;
          left = widget.restSec;
        } else {
          done.add(IntervalRound(widget.workSec, widget.restSec,
              avgHr: _roundHr.isEmpty
                  ? null
                  : (_roundHr.reduce((x, y) => x + y) / _roundHr.length)
                      .round()));
          _roundHr.clear();
          work = true;
          left = widget.workSec;
          // UNCAPPED. `done` is unconditional and the timer never stops at the
          // configured round count, so `if (round < widget.rounds) round++`
          // froze the live counter while the summary counted more — two
          // screens, one session, two round counts. [widget.rounds] is the
          // pip row's floor now, not a limit the session has.
          round++;
        }
      });
      // Phase flips and every fifth second: a kill replays at most 4 s, and
      // the whole draft is not re-encoded and written on every tick.
      if (left % 5 == 0 || left == (work ? widget.workSec : widget.restSec)) {
        _persist();
      }
    });
  }

  void _persist() => LiveDraft.current?.put('interval', {
        'round': round,
        'work': work,
        'left': left,
        'hr': _roundHr,
        'done': [
          for (final x in done) [x.workSec, x.restSec, x.avgHr]
        ],
      });

  @override
  void dispose() {
    _t?.cancel();
    _persist();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    return LiveShell(
      widget.a,
      key: _shell,
      subtitle: l?.activityLiveIntervalSubtitle(widget.workSec, widget.restSec) ??
          '${widget.workSec} S WORK · ${widget.restSec} S REST',
      private: widget.private,
      weightKg: widget.weightKg,
      onFinish: widget.onFinish,
      result: (elapsed) => _baseResult(widget.a,
          widget.feed?.call() ?? LiveFeed.none, widget.weightKg, elapsed,
          widget.private,
          rounds: done),
      body: (ctx, elapsed) {
        final p = P.of(ctx);
        final l = AppLocalizations.of(ctx);
        final f = widget.feed?.call() ?? LiveFeed.none;
        final paused = _shell.currentState!.paused;
        final phase = work
            ? (l?.activityLiveWorkWord ?? 'Work')
            : (l?.activityLiveRestWord ?? 'Rest');
        final phaseInk = paused ? p.ink2 : work ? p.ink : p.on(C.blue);
        // At least [widget.rounds] the row is drawn for, and more once the
        // session has done more. '/ 8' was a denominator nothing enforced.
        final pips = round > widget.rounds ? round : widget.rounds;
        final stats = _commonStats(ctx, widget.a, f, widget.weightKg, elapsed);
        return Column(children: [
          const SizedBox(height: S.x5),
          Text(l?.activityLiveRoundLabel(round) ?? 'ROUND $round',
              style: F.over.copyWith(color: p.ink3)),
          const SizedBox(height: S.x4),
          Text(clock(left), style: F.n48.copyWith(color: phaseInk)),
          const SizedBox(height: S.x2),
          Text(
              paused
                  ? (l?.activityLivePhasePaused(phase) ?? '$phase · paused')
                  : phase.toUpperCase(),
              textAlign: TextAlign.center,
              style: (paused ? F.head : F.t2).copyWith(color: phaseInk)),
          const SizedBox(height: S.x5),
          ClipRRect(
            borderRadius: R.rPill,
            child: LinearProgressIndicator(
                value: left / (work ? widget.workSec : widget.restSec),
                minHeight: 10,
                backgroundColor: p.track,
                valueColor: AlwaysStoppedAnimation(phaseInk)),
          ),
          const SizedBox(height: S.x6),
          Surface(
            child: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.start,
              spacing: S.x3,
              children: [
              Text(l?.activityLiveNextLabel ?? 'NEXT',
                  style: F.over.copyWith(color: p.ink3)),
              Text(
                  work
                      ? (l?.activityLiveNextRest(clock(widget.restSec)) ??
                          'Rest · ${clock(widget.restSec)}')
                      : (l?.activityLiveNextWork(clock(widget.workSec)) ??
                          'Work · ${clock(widget.workSec)}'),
                  style: F.body
                      .copyWith(color: p.ink, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(height: S.x5),
          Row(
            children: List.generate(
                pips,
                (i) => Expanded(
                      child: Container(
                        margin:
                            EdgeInsets.only(right: i == pips - 1 ? 0 : 4),
                        height: 6,
                        decoration: BoxDecoration(
                            color: i < round ? p.on(C.blue) : p.track,
                            borderRadius: R.rPill),
                      ),
                    )),
          ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: S.x6),
            statRow(p, stats),
          ],
          const SizedBox(height: S.x6),
          LiveHeart(f),
        ]);
      },
    );
  }
}
