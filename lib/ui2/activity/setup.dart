// Set the session up, then start it.
//
// One screen, and only the decisions this activity can honour: the GPS row is
// not offered to an indoor bike. The privacy toggle is offered to everything
// and defaults on for the entries that carry `private` — same posture Apple
// Health takes, and the copy says exactly what it does.
//
// THERE IS NO GOAL PICKER. There used to be — Open / Time / Distance /
// Calories, with a minutes stepper under Time — and not one of the four
// reached the session: `LiveDraft` has no goal field, no live screen mentions
// a target, and nothing alerts when one is met. Its only real effect was that
// the calorie line quoted '45 min', a duration the user had not chosen and
// could not see anywhere else on the screen. A control that changes nothing is
// not a simpler control, it is a promise. The estimate is a RATE now, on the
// same thirty-minute basis the picker's rows use, so the two screens compare.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../presentation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/decimal_text.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../revision.dart';
import '../theme.dart';
import 'catalogue.dart';
import 'ghost.dart';
import 'exercise_picker.dart';
import 'live.dart';
import 'growth_plan.dart';
import 'growth_cycle.dart';
import 'growth_cycle_page.dart';
import 'growth_week.dart';
import 'growth_week_card.dart';
import 'growth_review.dart';
import 'growth_review_card.dart';
import 'strength_agenda.dart';
import 'strength_week_plan.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart';
import '../../data/day_label.dart';
import '../screens/nutrition_screen.dart';
import 'summary.dart' show Arch, archOf;

/// The window the calorie estimate is quoted over — the same one
/// [ActivityRow] uses in the picker, so a row and this screen agree.
const _estimateMin = 30;

class ActivitySetup extends StatefulWidget {
  final Activity a;
  final double? weightKg;
  final bool openGuided;

  /// The app behind the screen — the feed, the session lifecycle, the band's
  /// real connection state and the user's own lifting history.
  final ActivityHost host;

  const ActivitySetup(
    this.a, {
    super.key,
    this.weightKg,
    this.host = ActivityHost.none,
    this.openGuided = false,
  });

  @override
  State<ActivitySetup> createState() => _ActivitySetupState();
}

/// The plans people actually run, as (work s, rest s, rounds).
const kIntervalPresets = <(int, int, int)>[
  (20, 10, 8), // the 4-minute classic
  (30, 30, 10),
  (60, 60, 10),
  (240, 180, 4), // four long efforts
];

/// A stored "work,rest,rounds", or null for anything the steppers could not
/// have produced (so a corrupt or hand-edited value never opens a 0 s phase).
(int, int, int)? parseIntervalPlan(String s) {
  final p = s.split(',').map(int.tryParse).toList();
  if (p.length != 3 || p.contains(null)) return null;
  final (w, r, n) = (p[0]!, p[1]!, p[2]!);
  return w >= 5 && w <= 999 && r >= 5 && r <= 999 && n >= 1 && n <= 99
      ? (w, r, n)
      : null;
}

class _ActivitySetupState extends State<ActivitySetup> with RevisionReload {
  @override
  bool get revisionReloads => widget.host.loadReview != null && widget.a.typeKey == 'weight_training';

  @override
  void reload() { if (!_starting) _refreshReview(); }
  int _strengthPage = 0;
  late bool _guided = widget.openGuided || Prefs.getBool('gym.guided', true);
  bool? _easyOverride;
  DayFeeling? _feeling;
  bool _applyAdvice = true;
  GrowthReview? _review;
  bool _reviewFailed = false;
  Timer? _midnight;
  void _scheduleMidnight() {
    final now = DateTime.now();
    _midnight = Timer(DateTime(now.year,now.month,now.day+1).difference(now), () {
      _feeling = null;
      _easyOverride = null;
      reload();
      _scheduleMidnight();
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }
  MuscleSoreness get _soreness => _review?.soreness ?? const MuscleSoreness();
  GymProgram _program = GymProgramStore.read().current;
  GymSession _project(GymProgram program) => GymSession(
    program, _focus, _days,
    nextGymPlan({
      for (final e in widget.host.history.entries) e.key: e.value.completed,
    }, program: program),
    review: _review,
    feeling: _feeling,
    easyOverride: _easyOverride,
    applyAdvice: _applyAdvice,
  );
  WeekPrescription? get _week => _project(_program).prescription;

  Future<void> _editProgram() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => GrowthCyclePage(
        days: _days,
        focus: _focus,
        weightKg: widget.weightKg,
        session: _project,
        hasSessionEdits: _swaps.isNotEmpty || _additions.isNotEmpty,
        history: {for (final e in widget.host.history.entries) e.key: e.value.completed},
      ),
    ));
    if (!mounted || saved != true) return;
    setState(() {
      _resetEdits();
      _program = GymProgramStore.read().current;
      _strengthPage = 0;
    });
  }
  // Only the confirmed session gets these edits. Keep the original slots for
  // weekly caps, including a slot that becomes a rest after a new check-in.
  final _swaps = <String, String>{};
  final _additions = <String>[];
  void _resetEdits() {
    _swaps.clear();
    _additions.clear();
  }

  Map<String,int> get _targets {
    final base = _baseTargets;
    final result = <String,int>{};
    for (final entry in base.entries) {
      final swap = _swaps[entry.key];
      if (swap == null || entry.value == 0) {
        result[entry.key] = entry.value;
      } else {
        // Cap by both the original slot and the new lift. A sore muscle
        // shared by both exercises must only reduce the target once.
        result[swap] = _program.sessionTarget(swap, _focus, _days, soreness: _soreness, easy: _easy).clamp(0, entry.value);
      }
    }
    final restDay = base.values.every((n) => n == 0);
    for (final key in _additions) {
      result[key] = restDay ? 0 : _soreness.target(key, 1, null);
    }
    return result;
  }

  Future<void> _pickLift([String? old]) async {
    final picked = await showExercisePicker(context,
      mode: old == null ? ExercisePickMode.add : ExercisePickMode.change,
      selectedKeys: _targets.keys.toSet(),
      recentKeys: widget.host.history.keys.toList(),
    );
    if (!mounted || picked == null || old == picked || _starting) return;
    final slot = _swaps.entries.where((e) => e.value == old).firstOrNull?.key ?? old;
    final de = Localizations.localeOf(context).languageCode == 'de';
    if (!_program.preferences.allows(picked)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        de ? 'Diese Übung ist im Trainingsplan ausgeschlossen. Prüfe Geräte und Beschwerden.'
           : 'Your plan excludes this exercise. Check equipment and areas to avoid.',
      )));
      return;
    }
    final rest = _soreness.actionFor(picked) == SorenessAction.rest;
    if (rest || _targets.containsKey(picked) ||
        (_baseTargets.containsKey(picked) && picked != slot)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        rest ? (de ? 'Diese Übung pausiert heute.' : 'Rest this exercise today.')
             : (de ? 'Diese Übung ist bereits im Plan.' : 'Already in the plan.'),
      )));
      return;
    }
    setState(() {
      if (slot == null) {
        _additions.add(picked);
      } else if (_additions.contains(slot)) {
        _additions[_additions.indexOf(slot)] = picked;
      } else if (slot == picked) {
        _swaps.remove(slot);
      } else {
        _swaps[slot] = picked;
      }
    });
  }

  Map<String,int> get _baseTargets => _project(_program).targets;
  SessionAdvice? get _advice => _project(_program).advice;
  bool get _easy => _project(_program).easy;
  String? get _extraLift => _project(_program).extra;

  Future<void> _refreshReview() async {
    final load = widget.host.loadReview;
    if (load == null || widget.a.typeKey != 'weight_training') return;
    final read = beginRead(#review);
    setState(() { _reviewFailed = false; _review = null; });
    try {
      final result = await load();
      if (stillNewest(#review, read)) setState(() => _review = result);
    } catch (_) {
      if (stillNewest(#review, read)) setState(() => _reviewFailed = true);
    }
  }

  final _sorenessTile = GlobalKey();
  final _sorenessTitle = GlobalKey();

  Future<void> _editSoreness() async {
    final save = widget.host.saveSoreness;
    if (save == null) return;
    final date = todayLabel();
    if (_review?.checkInDate != null && _review!.checkInDate != date) {
      await _refreshReview();
      if (!mounted || _review == null) return;
    }
    ModalRoute<dynamic>? sheet;
    final result = await showHealthSheet<bool>(
      context: context, isScrollControlled: true, isDismissible: false, enableDrag: false,
      builder: (context) {
        sheet = ModalRoute.of(context);
        return SorenessSheet(
          initial: _soreness.scores,
          plan: _targets.keys.toList(),
          recurrent: _soreness.recurrent,
          initialFeeling: _feeling,
          journalFeeling: _review?.journalFeeling,
          onFeeling: (v) {
            if (!mounted || todayLabel() != date) return;
            setState(() {
              _feeling = v;
              _easyOverride = null;
            });
          },
          onSave: (changes) => save(date, changes),
        );
      },
    );
    if (mounted && result == true) await _refreshReview();
    await sheet?.completed;
    // The agenda changes height when a saved rating adjusts the workout.
    // Wait for both the route and the refreshed layout before targeting it.
    await WidgetsBinding.instance.endOfFrame;
    final target = _sorenessTile.currentContext ?? _sorenessTitle.currentContext;
    if (target == null || !target.mounted) return;
    if (ModalRoute.isCurrentOf(target) != true) return;
    await Scrollable.ensureVisible(target, alignment: .5);
    await WidgetsBinding.instance.endOfFrame;
    final focusTarget = _sorenessTitle.currentContext ?? _sorenessTile.currentContext;
    if (focusTarget != null && focusTarget.mounted && ModalRoute.isCurrentOf(focusTarget) == true) {
      focusTarget.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
    }
  }

  Future<void> _nutrition() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const NutritionScreen(page: true, openGoals: true)));
    if (mounted) await _refreshReview();
  }
  GymFocus _focus = GymFocus.fromStored(Prefs.getString('gym.focus', 'balanced'));
  String _focusName(GymFocus focus, AppLocalizations? l) => switch (focus) {
    GymFocus.balanced => l?.gymBalanced ?? 'Balanced',
    GymFocus.chest => l?.gymChest ?? 'Chest',
    GymFocus.back => l?.gymBack ?? 'Back',
    GymFocus.quads => l?.gymQuads ?? 'Front thighs',
  };
  String _weeklyFocusText(AppLocalizations? l, bool de) {
    final muscle = switch (_focus) {
      GymFocus.chest => MuscleArea.chest,
      GymFocus.back => MuscleArea.back,
      GymFocus.quads => MuscleArea.quads,
      GymFocus.balanced => null,
    };
    if (muscle == null) {
      return de ? 'Keine Muskelgruppe erhält zusätzliche Sätze.' : 'No extra sets for a priority muscle.';
    }
    // A regular week is a plan. It can be shown before any history is available.
    final budget = _week ?? prescribeGymWeek(
      const GrowthWeek(0, 7, 0, {}), _plan, _focus, _days, program: _program,
    );
    final count = budget.direct[muscle] ?? 0;
    final label = _focusName(_focus, l);
    return l?.gymFocusWeek(label, count) ?? '$label · $count direct working sets per regular week.';
  }

  int _days = StrengthWeekPlan.frequency;
  bool get _usePlan => widget.a.typeKey == 'weight_training' && _guided && !StrengthWeekPlan.paused;
  List<String> get _plan => nextGymPlan({
    for (final e in widget.host.history.entries) e.key: e.value.completed,
  }, program: _program);
  int get _sets => (_program.base(_days) - (_easy ? 1 : 0)).clamp(1, 5);
  late bool private = widget.a.private;

  // Interval config — only read for Track.interval. Defaults match the old
  // hardcoded 45/30/8 CrossFit assumption, which every interval activity
  // (Jump rope, Kettlebell, HIIT, Circuit training too) used to be stuck
  // with regardless of what it actually was.
  int _workSec = 45;
  int _restSec = 30;
  int _rounds = 8;

  /// The past run to race, when the user picked one (route activities only).
  GhostCandidate? _ghost;
  bool _ghostBuzz = Prefs.getBool(Prefs.ghostBuzz, true);

  /// Only a measured, routed activity can race a ghost, and only when the
  /// host can read old routes.
  bool get _canGhost =>
      widget.a.gps &&
      (archOf(widget.a) == Arch.route || archOf(widget.a) == Arch.journey) &&
      widget.host.ghostCandidates != null;

  Future<void> _pickGhost() async {
    final load = widget.host.ghostCandidates;
    if (load == null) return;
    final r = await pickGhost(context,
        typeKey: widget.a.typeKey, load: load, selectedId: _ghost?.id);
    if (r != null && mounted) setState(() => _ghost = r.picked);
  }

  /// Buzz the band at every work/rest change (see [Prefs.intervalBuzz]).
  bool _buzz = Prefs.getBool(Prefs.intervalBuzz, true);

  @override
  void initState() {
    super.initState();
    if (revisionReloads) _scheduleMidnight();
    _refreshReview();
    // Open where the last interval session left off.
    final last = parseIntervalPlan(Prefs.getString(Prefs.intervalLast, ''));
    if (last != null) {
      _workSec = last.$1;
      _restSec = last.$2;
      _rounds = last.$3;
    }
  }

  bool _starting = false;
  bool _refused = false;

  /// Open the session in the app FIRST, then the screen. The screen used to
  /// be pushed on its own, so a "live" workout ran its own clock while the
  /// app recorded nothing and `sessions` gained no row.
  Future<void> _start() async {
    if (_starting) return;
    if (_usePlan && _review?.checkInDate != null && _review!.checkInDate != todayLabel()) {
      await _refreshReview();
      return;
    }
    final targets = _usePlan ? _targets : null;
    final plan = targets?.entries.where((e) => e.value > 0).map((e) => e.key).toList();
    if (plan != null && plan.isEmpty) return;
    setState(() => _starting = true);
    // Freeze exactly the preview visible at the tap, even if a read finishes
    // while the host is opening the session.
    final sets = _sets;
    final advisedExtra = _extraLift;
    final extra = _swaps.containsKey(advisedExtra) ? null : advisedExtra;
    final holdProgression = _easy || (_applyAdvice && {CoachMove.hold, CoachMove.bandHold}.contains(_advice?.move));
    final usePlan = _usePlan;
    final focus = _focus;
    final soreness = _soreness;
    final start = widget.host.onStart;
    final ok = start == null || await start(widget.a);
    if (!mounted) return;
    setState(() {
      _starting = false;
      _refused = !ok;
    });
    if (!ok) return;
    final interval = widget.a.track == Track.interval;
    if (interval) {
      Prefs.setString(Prefs.intervalLast, '$_workSec,$_restSec,$_rounds');
    }
    // The draft opens with the session, not with the screen: everything the
    // user types from here belongs to the session, and has to survive the
    // screen being minimised or the process being killed.
    if (start != null) {
      LiveDraft.begin(widget.a,
          private: private,
          weightKg: widget.weightKg,
          workSec: interval ? _workSec : null,
          restSec: interval ? _restSec : null,
          rounds: interval ? _rounds : null);
      if (usePlan) {
        LiveDraft.current?.put('gym_sets', sets);
        LiveDraft.current?.put('gym_targets', targets);
        LiveDraft.current?.put('gym_focus', focus.name);
        LiveDraft.current?.put('gym_easy', holdProgression);
        LiveDraft.current?.put('gym_soreness', soreness.toDraft());
        if (extra != null) LiveDraft.current?.put('gym_extra_lift', extra);
        LiveDraft.current?.put('exercise_plan', plan);
      }
      if (_ghost != null) LiveDraft.current?.put('ghost_id', _ghost!.id);
    }
    await Navigator.of(context).pushReplacement(MaterialPageRoute(
      // Passed straight through too, not just via the draft above: a caller
      // with no `host.onStart` (the design gallery preview) skips the draft
      // entirely, and without this the interval picked here would be
      // silently discarded in favour of 45/30/8.
      builder: (_) => liveFor(widget.a,
          private: private,
          weightKg: widget.weightKg,
          host: widget.host,
          soreness: soreness,
          gymTargets: targets,
          extraLift: extra,
          gymFocus: focus,
          gymEasy: usePlan && holdProgression,
          gymPlan: plan,
          gymSets: usePlan ? sets : null,
          intervalWorkSec: interval ? _workSec : null,
          intervalRestSec: interval ? _restSec : null,
          intervalRounds: interval ? _rounds : null,
          intervalBuzz: interval ? _buzz : null,
          ghostId: _ghost?.id),
    ));
  }

  /// Back into the session that is already running. The refusal used to be a
  /// dead end: "finish that one first", with no way to reach the one screen
  /// that can finish it.
  void _resume() {
    final d = LiveDraft.current;
    final a = d == null ? null : activityByName(d.activityKey);
    if (a == null) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => liveFor(a,
          private: d!.private, weightKg: d.weightKg, host: widget.host),
    ));
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final a = widget.a;
    final est = a.kcal(widget.weightKg, _estimateMin);
    final met = a.met;
    final relativeCost = met == null ? null : displayFixed(met,
        met == met.roundToDouble() ? 0 : 1, locale: l?.localeName);

    if (_usePlan) return _strengthSetup(c,p,l);
    final startButton = BigButton(l?.activitySetupStart ?? 'Start',
        icon: LucideIcons.play, monochrome: true, onTap: _starting ? null : _start);
    return appleSubPage(
      c,
      a.displayName(c),
      [
                  Center(
                    child: Column(
                      children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                          color: p.card2, shape: BoxShape.circle),
                      child: HealthIcon(a.icon, size: 38, color: p.ink),
                    ),
                        const SizedBox(height: S.x4),
                        Text(
                          a.displayName(c),
                          style: F.t2.copyWith(color: p.ink),
                        ),
                        const SizedBox(height: S.x1),
                    Text(_trackLabel(a.track, l),
                        textAlign: TextAlign.center,
                        style: F.cap.copyWith(color: p.ink3)),
                  ]),
                ),
                const SizedBox(height: S.x8),
                Surface(
                  pad: const EdgeInsets.symmetric(horizontal: S.x4),
                  child: Column(children: [
                    if (a.typeKey == 'weight_training') ...[
                      _guidedToggle(p,l),
                    ],
                    if (a.gps) ...[
                      // No tick. Nothing here has asked for location yet, and
                      // an unconditional green check claimed a fix that a
                      // permission dialog had not even been shown for.
                      _row(
                          p,
                          LucideIcons.mapPin,
                          l?.activitySetupRouteLabel ?? 'Route',
                          l?.activitySetupRouteDetail ??
                              'Recorded if location is available, and kept '
                                  'on this phone',
                          null),
                      Divider(color: p.line, height: 1),
                    ],
                    if (_canGhost) ...[
                      Pressable(
                        semanticLabel: _ghost == null
                            ? (l?.ghostRaceRowTitle ?? 'Race a ghost')
                            : (l?.ghostRaceRowChosen(
                                    ghostCandidateLabel(c, _ghost!)) ??
                                'Ghost: ${ghostCandidateLabel(c, _ghost!)}'),
                        onTap: _pickGhost,
                        child: _row(
                            p,
                            LucideIcons.ghost,
                            l?.ghostRaceRowTitle ?? 'Race a ghost',
                            _ghost == null
                                ? (l?.ghostRaceRowDetail ??
                                    'Race a past run on the same route')
                                : (l?.ghostRaceRowChosen(
                                        ghostCandidateLabel(c, _ghost!)) ??
                                    'Ghost: ${ghostCandidateLabel(c, _ghost!)}'),
                            _ghost == null ? null : true),
                      ),
                      if (_ghost != null)
                        _toggle(
                            p,
                            LucideIcons.watch,
                            l?.ghostBuzzLabel ?? 'Buzz when the lead changes',
                            l?.ghostBuzzDetail ??
                                'Your band, only when you pull clearly ahead '
                                    'or fall behind',
                            _ghostBuzz,
                            () => setState(() {
                                  _ghostBuzz = !_ghostBuzz;
                                  Prefs.setBool(Prefs.ghostBuzz, _ghostBuzz);
                                }),
                            l),
                      Divider(color: p.line, height: 1),
                    ],
                    ..._recordingOptions(p,l),
                  ]),
                ),
                if (a.track == Track.interval) ...[
                  const SizedBox(height: S.x4),
                  Surface(
                    pad: const EdgeInsets.symmetric(
                        horizontal: S.x4, vertical: S.x2),
                    child: Column(children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: S.x3),
                        child: Wrap(spacing: S.x2, runSpacing: S.x2, children: [
                          for (final (w, r, n) in kIntervalPresets)
                            _preset(
                                p,
                                '${w}s / ${r}s × $n',
                                _workSec == w && _restSec == r && _rounds == n,
                                () => setState(() {
                                      _workSec = w;
                                      _restSec = r;
                                      _rounds = n;
                                    })),
                        ]),
                      ),
                      Divider(color: p.line, height: 1),
                      _stepper(
                          p,
                          l,
                          l?.activitySetupWorkLabel ?? 'Work',
                          '${_workSec}s',
                          () => setState(
                              () => _workSec = (_workSec - 5).clamp(5, 999)),
                          () => setState(
                              () => _workSec = (_workSec + 5).clamp(5, 999))),
                      Divider(color: p.line, height: 1),
                      _stepper(
                          p,
                          l,
                          l?.activitySetupRestLabel ?? 'Rest',
                          '${_restSec}s',
                          () => setState(
                              () => _restSec = (_restSec - 5).clamp(5, 999)),
                          () => setState(
                              () => _restSec = (_restSec + 5).clamp(5, 999))),
                      Divider(color: p.line, height: 1),
                      _stepper(
                          p,
                          l,
                          l?.activitySetupRoundsLabel ?? 'Rounds',
                          '$_rounds',
                          () => setState(
                              () => _rounds = (_rounds - 1).clamp(1, 99)),
                          () => setState(
                              () => _rounds = (_rounds + 1).clamp(1, 99))),
                      Divider(color: p.line, height: 1),
                      _toggle(
                          p,
                          LucideIcons.watch,
                          l?.activitySetupBandBuzzLabel ?? 'Buzz my band',
                          l?.activitySetupBandBuzzDetail ??
                              'At every work and rest change',
                          _buzz,
                          () => setState(() {
                                _buzz = !_buzz;
                                Prefs.setBool(Prefs.intervalBuzz, _buzz);
                              }),
                          l),
                    ]),
                  ),
                ],
                const SizedBox(height: S.x4),
                Surface(
                  elevation: 0,
                  color: p.card2,
                  child: Row(children: [
                    Expanded(
                      child: Text(
                          relativeCost == null
                              ? (l?.activitySetupNoMetEstimate ??
                                  'No estimate up front: this activity has no published effort level. Calories come from heart rate once your profile and heart-rate range are known.')
                              : est == null
                                  ? (l?.activitySetupCaloriesNeedWeight ??
                                      'Calories need your weight.')
                                  : (l?.activitySetupCalorieEstimate(
                                          est,
                                          _estimateMin,
                                          relativeCost) ??
                                      'About $est kcal per $_estimateMin min, from the activity\'s effort level ($relativeCost× resting) and your weight.'),
                          style: F.cap.copyWith(color: p.ink3, height: 1.5)),
                    ),
                  ]),
                ),
                if (_refused) _resumeNotice(l),
                const SizedBox(height: S.x8),
                startButton,
      ],
      accent: C.domMove,
    );
  }

  Widget _guidedToggle(P p, AppLocalizations? l) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    if (StrengthWeekPlan.paused) {
      return Pressable(
        key: const ValueKey('setup-training-status'),
        onTap: () async {
          if (await editTrainingStatus(context) == true && mounted) {
            setState(() => _strengthPage = 0);
          }
        },
        child: _row(p, LucideIcons.pause,
          de ? 'Kraftplan pausiert' : 'Strength plan paused',
          de ? 'Freies Training · Status ändern' : 'Free training · Change status',
          null),
      );
    }
    return _toggle(
    p,
    LucideIcons.dumbbell,
    l?.growthPlan ?? 'Muscle growth plan',
    '${goalLabel(_program.goal, de)} · ${splitLabel(_program.split, de)}',
    _guided,
    () {
      setState(() {
        _guided = !_guided;
        _strengthPage = 0;
      });
      Prefs.setBool('gym.guided', _guided);
    },
    l,
  );
  }

  List<Widget> _recordingOptions(P p, AppLocalizations? l) => [
    _row(
      p,
      LucideIcons.heartPulse,
      l?.activitySetupHeartRateLabel ?? 'Heart rate',
      widget.host.bandConnected
          ? (l?.activitySetupBandConnected ?? 'Band connected')
          : widget.host.bandPaired
          ? (l?.activitySetupNoBandConnected ?? 'No band connected')
          : (l?.activitySetupNoLiveHr ?? 'No live heart rate'),
      widget.host.bandConnected,
    ),
    Divider(color: p.line, height: 1),
    _toggle(
      p,
      LucideIcons.lock,
      l?.activitySetupPrivateLabel ?? 'Private session',
      l?.activitySetupPrivateDetail ?? 'Hidden from summaries and exports',
      private,
      () => setState(() => private = !private),
      l,
    ),
  ];

  Widget _resumeNotice(AppLocalizations? l) => StatusCard(
    l?.activitySetupSessionRunningTitle ?? 'A session is already running',
    l?.activitySetupSessionRunningBody ?? 'Only one can be live at a time.',
    fix: LiveDraft.current == null
        ? ''
        : (l?.activitySetupOpenRunningSession ?? 'Open the running session'),
    onFix: LiveDraft.current == null ? null : _resume,
    icon: LucideIcons.circleAlert,
  );

  Widget _strengthSetup(BuildContext c, P p, AppLocalizations? l) {
    final targets = _targets;
    final de = Localizations.localeOf(c).languageCode == 'de';
    final showAddLabel = MediaQuery.sizeOf(c).width >= 375 &&
        MediaQuery.textScalerOf(c).scale(17) <= 18;
    final cycle = Surface(
      elevation: 0,
      onTap: _starting ? null : _editProgram,
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(de ? 'Trainingsplan anpassen' : 'Adjust training plan', style: F.head.copyWith(color: p.ink)),
          Text('${goalLabel(_program.goal, de)} · ${splitLabel(_program.split, de)}', style: F.subhead.copyWith(color: p.ink2)),
          if (_program.cycleWeek() case final number?)
            Text(phaseLabel(number, de), style: F.subhead.copyWith(color: p.ink2)),
        ])),
        const HealthIcon(LucideIcons.chevronRight, size: 18),
      ]),
    );
    final week = _week;
    final emptyPlan = targets.values.every((n) => n == 0);
    final loading =
        widget.host.loadReview != null && _review == null && !_reviewFailed;
    final pages = {
      0: l?.strengthTodayTab ?? 'Today',
      if (widget.host.loadReview != null) 1: l?.bodyCoachTitle ?? 'Coach',
      2: l?.actionSettings ?? 'Settings',
    };
    final adjusted = {
      if (week != null)
        for (final e in targets.entries)
          if (week.limits.containsKey(e.key) && week.limits[e.key]! < _program.target(e.key, _focus, _days) &&
              e.value == week.limits[e.key])
            e.key,
    };
    return appleSubPage(
      c,
      l?.growthPlan ?? 'Muscle growth plan',
      [
        SubTabs(
          pages.values.toList(),
          pages.keys.toList().indexOf(_strengthPage),
          (i) => setState(() => _strengthPage = pages.keys.elementAt(i)),
          color: C.purple,
        ),
        const SizedBox(height: S.x4),
        KeyedSubtree(
          key: ValueKey(_strengthPage),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
                  if (_refused) _resumeNotice(l),
                  if (_strengthPage == 0)
                    // Keep the opener laid out while the agenda changes height.
                    // Each section still needs its own accessibility element.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (_program.cycleWeek() case final weekNumber?)
                          Text(phaseLabel(weekNumber, de), style: F.head.copyWith(color: p.ink)),
                        if (_swaps.isNotEmpty || _additions.isNotEmpty)
                          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            Text(de ? 'Nur diese Einheit' : 'This workout only', style: F.subhead.copyWith(color: p.ink2)),
                            Pressable(key: const ValueKey('reset-session-edits'),
                              onTap: _starting ? null : () => setState(_resetEdits),
                              child: Text(de ? 'Zurücksetzen' : 'Reset', style: F.head.copyWith(color: p.ink))),
                          ]),
                        StrengthAgenda(
                          onSwap: _starting ? null : _pickLift,
                          targets: targets,
                          adjusted: adjusted,
                          history: widget.host.history,
                          loading: loading,
                        ),
                        if (_reviewFailed)
                          ListTile(
                            title: Text(
                              l?.bodyCoachError ??
                                  'Could not load your review. Your regular plan is available.',
                            ),
                            trailing: IconButton(
                              tooltip: l?.homeTryAgain ?? 'Try again',
                              icon: const HealthIcon(Icons.refresh),
                              onPressed: _refreshReview,
                            ),
                          ),
                        if (widget.host.saveSoreness != null)
                          ListTile(
                            key: _sorenessTile,
                            contentPadding: EdgeInsets.zero,
                            leading: HealthIcon(
                              LucideIcons.activity,
                              color: p.ink,
                            ),
                            title: Text(l?.soreTitle ?? 'Muscle soreness today', key: _sorenessTitle),
                            subtitle: _soreness.scores.isEmpty && _feeling == null
                                ? null
                                : Text(
                                    [
                                      if (_feeling == DayFeeling.tired)
                                        l?.bodyCoachTired ?? 'Under-recovered',
                                      if (_feeling == DayFeeling.recovered)
                                        l?.bodyCoachFit ?? 'Recovered',
                                      for (final e in _soreness.scores.entries)
                                        '${areaName(e.key, l)} ${e.value}/10',
                                    ].join(' · '),
                                  ),
                            trailing: const HealthIcon(
                              LucideIcons.chevronRight,
                              size: 18,
                            ),
                            onTap: _review == null || _starting
                                ? null
                                : _editSoreness,
                          ),
                      ].map((section) => Semantics(container: true, child: section)).toList(),
                    ),
                  if (_strengthPage == 1) ...[
                    cycle,
                    GrowthReviewCard(
                      review: _review,
                      advice: _advice,
                      plan: _plan,
                      failed: _reviewFailed,
                      onRetry: _refreshReview,
                      onNutrition: _nutrition,
                      feeling: _feeling,
                      applied: _applyAdvice,
                      onFeeling: (v) => setState(() {
                        _feeling = v;
                        _easyOverride = null;
                      }),
                      onApply: (v) => setState(() {
                        _applyAdvice = v;
                        _easyOverride = null;
                      }),
                    ),
                    if (_review?.week case final history?)
                      GrowthWeekCard(
                        history: history,
                        plan: week!,
                        review: _review!,
                      ),
                    if (_soreness.scores.values.any((n) => n >= 4))
                      Text(
                        l?.soreRule ??
                            'Sore areas change the affected lifts only.',
                      ),
                  ],
                  if (_strengthPage == 2) ...[
                    cycle,
                    const SizedBox(height: S.x3),
                    Text(de ? 'Trainingstage' : 'Training days',
                      style: F.head.copyWith(color: p.ink)),
                    Wrap(
                      spacing: S.x2,
                      children: [
                        for (final d in [2, 3, 4, 5, 6])
                          HealthChoice(
                            label: Text(l?.growthDays(d) ?? '$d days/week'),
                            selected: _days == d,
                            onSelected: (_) {
                              setState(() { _days = d; _resetEdits(); });
                              StrengthWeekPlan.setFrequency(d);
                            },
                          ),
                      ],
                    ),
                    strengthWeekButton(
                      c,
                      days: _days,
                      onSaved: () => setState(() {}),
                    ),
                    const SizedBox(height: S.x3),
                    Text(l?.gymFocus ?? 'Muscle priority',
                      style: F.head.copyWith(color: p.ink)),
                    Wrap(
                      spacing: S.x2,
                      children: [
                        for (final focus in GymFocus.values)
                          HealthChoice(
                            label: Text(_focusName(focus, l)),
                            selected: _focus == focus,
                            onSelected: (_) {
                              setState(() { _focus = focus; _resetEdits(); });
                              Prefs.setString('gym.focus', focus.name);
                            },
                          ),
                      ],
                    ),
                    Text(
                      _weeklyFocusText(l, de),
                      style: F.body.copyWith(color: p.ink2),
                    ),
                    if (_program.lighterWeek())
                      Text(de ? 'Leichtere Woche aktiv. Die Phasen kannst du im Trainingsplan ändern.'
                          : 'Lighter week active. Change phases in your training plan.',
                          style: F.body.copyWith(color: p.ink2))
                    else _toggle(
                      p,
                      LucideIcons.batteryLow,
                      l?.growthEasy ?? 'Lighter session today',
                      l?.growthEasyDetail ??
                          'One fewer set per lift, no increase today',
                      _easy,
                      () => setState(() {
                        final next = !_easy;
                        if (_advice?.move == CoachMove.lighter) {
                          _applyAdvice = next;
                        }
                        _easyOverride = next;
                      }),
                      l,
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(l?.gymEvidence ?? 'Why these targets?'),
                      children: [
                        SelectableText(
                          l?.gymEvidenceBody ??
                              'Weekly volume and effort guide this plan. ACSM 2026 · PMID 41843416.',
                          style: F.body.copyWith(color: p.ink2),
                        ),
                      ],
                    ),
                    _guidedToggle(p, l),
                    ..._recordingOptions(p, l),
                  ],
            ],
          ),
        ),
      ],
      sub: widget.a.displayName(c),
      allowTitleWrap: true,
      accent: C.domMove,
      bottomBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.x4, S.x2, S.x4, S.x2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emptyPlan)
                Text(
                  week?.remainingDays == 0
                      ? (l?.weekRest ??
                            'Weekly target reached. Next planned session next week.')
                      : (l?.weekEmpty ??
                            'No working sets scheduled today.'),
                ),
              Row(children: [
                if (!emptyPlan && !loading && _strengthPage == 0) ...[
                  Pressable(
                    key: const ValueKey('add-session-exercise'),
                    semanticLabel: l?.activityLiveAddExerciseTitle ?? 'Add exercise',
                    onTap: _starting ? null : () => _pickLift(),
                    child: showAddLabel
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            HealthIcon(LucideIcons.circlePlus, size: 21, color: p.ink),
                            const SizedBox(width: S.x1),
                            Text(l?.wellnessAdd ?? 'Add', style: F.head.copyWith(color: p.ink)),
                          ])
                        : HealthIcon(LucideIcons.circlePlus, size: 28, color: p.ink),
                  ),
                  const SizedBox(width: S.x3),
                ],
                Expanded(child: BigButton(
                  l?.strengthStart ?? 'Start workout',
                  icon: LucideIcons.play,
                  monochrome: true,
                  onTap: _starting || loading || emptyPlan ? null : _start,
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  /// What this session will actually produce. Distance and pace are promised
  /// only where a route can be recorded — a treadmill was being sold "distance
  /// and pace" that nothing in this app can measure indoors.
  String _trackLabel(Track t, AppLocalizations? l) => switch (t) {
        Track.sets =>
          l?.activitySetupTrackSets ?? 'Sets, reps and load — logged by you',
        Track.distance when widget.a.gps =>
          l?.activitySetupTrackDistanceGps ?? 'Distance, pace and heart rate',
        Track.distance || Track.duration =>
          l?.activitySetupTrackTime ?? 'Time and heart rate',
        Track.interval =>
          l?.activitySetupTrackInterval ?? 'Rounds and heart rate',
        Track.stillness =>
          l?.activitySetupTrackStillness ?? 'Time, breathing and heart rate',
      };

  /// [on] null means "not known yet" — no glyph at all, rather than a tick
  /// or a cross, both of which are claims.
  Widget _row(P p, IconData i, String n, String s, bool? on) => Padding(
        padding: const EdgeInsets.symmetric(vertical: S.x3),
        child: Row(children: [
          HealthIcon(i, size: 17, color: p.ink2),
          const SizedBox(width: S.x3),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n, style: F.body.copyWith(color: p.ink)),
                  Text(s, style: F.over.copyWith(color: p.ink3)),
                ]),
          ),
          if (on != null)
            HealthIcon(on ? LucideIcons.circleCheck : LucideIcons.circleSlash,
                size: 20, color: on ? p.on(C.blue) : p.line),
        ]),
      );

  Widget _preset(P p, String label, bool on, VoidCallback onTap) => Pressable(
        semanticLabel: label,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: S.x3),
          alignment: Alignment.center,
          decoration: selectionDecoration(p, on),
          child: Text(label,
              style: F.cap.copyWith(color: on ? p.on(C.blue) : p.ink)),
        ),
      );

  Widget _stepper(P p, AppLocalizations? l, String label, String value,
          VoidCallback down, VoidCallback up) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: S.x3),
        child: Row(children: [
          Expanded(child: Text(label, style: F.body.copyWith(color: p.ink))),
          counterButton(p, LucideIcons.minus, p.ink2,
              l?.activityLiveDecrease(label) ?? '$label down', down,
              size: 32),
          SizedBox(
              width: 56,
              child: Text(value,
                  textAlign: TextAlign.center,
                  style: F.body.copyWith(color: p.ink))),
          counterButton(p, LucideIcons.plus, p.ink,
              l?.activityLiveIncrease(label) ?? '$label up', up,
              size: 32),
        ]),
      );

  Widget _toggle(P p, IconData i, String n, String s, bool on,
          VoidCallback onTap, AppLocalizations? l) =>
      Pressable(
        semanticLabel:
            '$n, ${on ? (l?.stateOn ?? 'On') : (l?.stateOff ?? 'Off')}',
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: S.x3),
          child: Row(children: [
            HealthIcon(i, size: 17, color: p.ink2),
            const SizedBox(width: S.x3),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n, style: F.body.copyWith(color: p.ink)),
                    Text(s, style: F.over.copyWith(color: p.ink3)),
                  ]),
            ),
            ExcludeSemantics(child: IgnorePointer(
              child: Switch.adaptive(value: on, onChanged: (_) => onTap()),
            )),
          ]),
        ),
      );
}
