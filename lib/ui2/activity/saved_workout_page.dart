import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialLocalizations;

import '../../data/day_label.dart';
import '../grammar.dart';
import '../theme.dart';
import 'catalogue.dart';
import 'exercise_picker.dart';
import 'live.dart';
import 'saved_workouts.dart';
import 'strength_options.dart' show maxWorkSets;

bool _german(BuildContext c) => Localizations.localeOf(c).languageCode == 'de';

String _exercise(BuildContext c, String key) =>
    exerciseByKey(key)?.labelFor(Localizations.localeOf(c).languageCode) ??
    (_german(c) ? 'Übung nicht verfügbar' : 'Exercise unavailable');

class SavedWorkoutEntry extends StatelessWidget {
  const SavedWorkoutEntry({
    super.key,
    required this.host,
    this.tile = false,
    required this.activeId,
    required this.discard,
    this.weightKg,
  });

  final bool tile;
  final ActivityHost Function() host;
  final String? Function() activeId;
  final Future<void> Function(String) discard;
  final double? weightKg;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final label = _german(context) ? 'Gespeicherte Einheiten' : 'Saved workouts';
    void open() => Navigator.of(context).push(CupertinoPageRoute<void>(
      builder: (_) => _WorkoutPage(this),
    ));
    if (tile) return actionShortcut(context, CupertinoIcons.bookmark_fill, label, open);
    return Surface(
      elevation: 0,
      semanticLabel: label,
      onTap: open,
      child: Row(children: [
        Icon(CupertinoIcons.bookmark, color: p.ink),
        const SizedBox(width: S.x3),
        Expanded(child: Text(label, style: F.body.copyWith(color: p.ink))),
        Icon(CupertinoIcons.chevron_forward, size: 14, color: p.chevron),
      ]),
    );
  }
}

class _WorkoutPage extends StatefulWidget {
  const _WorkoutPage(this.entry);
  final SavedWorkoutEntry entry;

  @override
  State<_WorkoutPage> createState() => _WorkoutPageState();
}

enum _Action { edit, copy, delete, up, down, replace }

Future<_Action?> _menu(BuildContext context, String title,
    Map<_Action, String> actions) {
  final cancel = _german(context) ? 'Abbrechen' : 'Cancel';
  return showCupertinoModalPopup<_Action>(
    context: context,
    builder: (c) => CupertinoActionSheet(
      title: Text(title),
      actions: [
        for (final e in actions.entries)
          CupertinoActionSheetAction(
            isDestructiveAction: e.key == _Action.delete,
            onPressed: () => Navigator.pop(c, e.key),
            child: Text(e.value),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(c),
        child: Text(cancel),
      ),
    ),
  );
}

Future<bool> _confirm(BuildContext context, String title, String detail,
    String action) async {
  final cancel = _german(context) ? 'Abbrechen' : 'Cancel';
  return await showCupertinoDialog<bool>(
    context: context,
    builder: (c) => CupertinoAlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(c, false),
          child: Text(cancel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  ) == true;
}

class _WorkoutPageState extends State<_WorkoutPage> {
  WorkoutLibrary? library = WorkoutLibrary.read();
  late final AppLifecycleListener _lifecycle;
  bool busy = false;
  bool showEarlier = false;
  bool get de => _german(context);
  SavedWorkoutEntry get entry => widget.entry;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () {
      if (!busy) _reload();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _reload() => setState(() => library = WorkoutLibrary.read());

  Future<void> _error(String message) => showCupertinoDialog<void>(
    context: context,
    builder: (c) => CupertinoAlertDialog(
      title: Text(_german(c) ? 'Training' : 'Workout'),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(c),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          library = WorkoutLibrary.read();
        });
      }
    }
  }

  Future<void> _edit({SavedWorkout? item, LiveDraft? draft}) async {
    await Navigator.of(context).push(CupertinoPageRoute<void>(
      builder: (_) => _Editor(library!, item, draft),
    ));
  }

  Future<void> _actions(SavedWorkout item) async {
    final template = item.day == null;
    final delete = template
        ? (de ? 'Vorlage löschen' : 'Delete template')
        : (de ? 'Tageskarte entfernen' : 'Remove day card');
    final action = await _menu(context, item.name, {
      if (template && item.available)
        _Action.copy: de ? 'Für heute hinzufügen' : 'Add to today',
      _Action.edit: template
          ? (de ? 'Vorlage bearbeiten' : 'Edit template')
          : (de ? 'Tageskarte bearbeiten' : 'Edit day card'),
      _Action.delete: delete,
    });
    if (!mounted || action == null) return;
    if (action == _Action.edit) return _edit(item: item);
    if (action == _Action.copy) {
      if (await library!.addToday(item) == null && mounted) {
        await _error(_writeError);
      }
      return;
    }
    final detail = template
        ? (de ? 'Alle Tageskarten und Trainings bleiben erhalten.'
            : 'All day cards and workouts will be kept.')
        : (de ? 'Nur diese Karte wird entfernt. Vorlagen und Trainings bleiben erhalten.'
            : 'Only this card will be removed. Templates and workouts will be kept.');
    if (await _confirm(context, '${item.name} · $delete?', detail, delete) &&
        mounted && !await library!.remove(item) && mounted) {
      await _error(_writeError);
    }
  }

  String get _writeError => de
      ? 'Änderung nicht gespeichert. Prüfe die Einheiten und versuche es erneut.'
      : 'Change not saved. Check your workouts and try again.';

  bool _owns(LiveDraft draft) => identical(draft, LiveDraft.current) &&
      draft.activityKey == 'weight_training' &&
      draft.data['saved_card_id'] is int &&
      draft.data['session_id'] is String &&
      draft.data['session_id'] == entry.activeId();

  Future<void> _discard(LiveDraft draft) async {
    final action = de ? 'Versuch verwerfen' : 'Discard attempt';
    if (!await _confirm(context, '$action?',
        de ? 'Das laufende Training und seine Sätze werden gelöscht. Tageskarten und Vorlagen bleiben erhalten.'
            : 'The running workout and its sets will be deleted. Day cards and templates will be kept.',
        action) || !mounted) {
      return;
    }
    // A finish or another start while the alert was open invalidates consent.
    if (!_owns(draft)) {
      return _error(de ? 'Das Training hat sich geändert.' : 'The workout changed.');
    }
    try {
      await entry.discard(draft.data['session_id'] as String);
    } catch (_) {
      if (mounted) {
        await _error(de ? 'Löschen fehlgeschlagen. Prüfe den Verlauf.'
            : 'Could not delete the attempt. Check your history.');
      }
    }
  }

  Future<void> _openLive(LiveDraft draft, ActivityHost host) async {
    if (!_owns(draft)) {
      return _error(de ? 'Das Training hat sich geändert.' : 'The workout changed.');
    }
    final activity = activityByName(draft.activityKey)!;
    await Navigator.of(context).push(CupertinoPageRoute<void>(
      builder: (_) => liveFor(activity, host: host,
          weightKg: draft.weightKg, private: draft.private),
    ));
  }

  Future<void> _start(SavedWorkout item) async {
    final host = entry.host();
    final start = host.onStart;
    final activity = activityByName('weight_training')!;
    bool free() => entry.activeId() == null && LiveDraft.current == null;
    if (!free() || start == null || !library!.current || !item.available) {
      return _error(de ? 'Start nicht möglich. Prüfe das laufende Training und die Vorlage.'
          : 'Cannot start. Check the current workout and template.');
    }
    final card = item.day == null ? await library!.addToday(item) : item;
    if (!mounted) return;
    if (card == null) return _error(_writeError);
    bool started = false;
    try {
      started = card.day == todayLabel() && free() && await start(activity);
    } catch (_) {
      if (mounted) {
        await _error(de ? 'Start fehlgeschlagen. Prüfe, ob das Training läuft.'
            : 'Could not confirm the start. Check whether a workout is running.');
      }
      return;
    }
    if (!started) {
      if (mounted) {
        await _error(de ? 'Training nicht gestartet. Die Tageskarte bleibt erhalten.'
            : 'Workout did not start. The day card is still available.');
      }
      return;
    }
    if (LiveDraft.current != null) {
      if (mounted) {
        await _error(de ? 'Das Training hat sich geändert.' : 'The workout changed.');
      }
      return;
    }
    final id = entry.activeId();
    if (id == null) {
      if (mounted) await _error(de ? 'Kein aktives Training.' : 'No active workout.');
      return;
    }
    // Same draft fields as ActivitySetup. LiveStrength restores these on
    // initial open and on resume, without mutating either saved snapshot.
    final draft = LiveDraft.begin(activity, private: activity.private,
        weightKg: entry.weightKg)..putAll({
      'session_id': id,
      'saved_card_id': card.id,
      'saved_card_name': card.name,
      'exercise_plan': card.targets.keys.toList(),
      // The guided decoder accepts up to six sets. Larger manual goals
      // use the same override that the live set editor restores.
      'gym_targets': {for (final e in card.targets.entries)
        if (e.value <= 6) e.key: e.value},
      'work_goals': {for (final e in card.targets.entries)
        if (e.value > 6) e.key: e.value},
      'gym_sets': 3,
    });
    if (mounted) await _openLive(draft, host);
  }

  Widget _card(SavedWorkout item, String today, bool canStart) {
    final p = P.of(context);
    final template = item.day == null;
    final menu = de ? 'Optionen für ${item.name}' : 'Options for ${item.name}';
    final date = item.day == null ? null :
        MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(item.day!));
    return Padding(
      padding: const EdgeInsets.only(bottom: S.x3),
      child: Surface(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(item.name, style: F.head.copyWith(color: p.ink))),
            Semantics(
              label: menu,
              child: CupertinoButton(
                key: ValueKey('saved-menu-${item.id}'),
                padding: EdgeInsets.zero,
                onPressed: busy ? null : () => _run(() => _actions(item)),
                child: Icon(CupertinoIcons.ellipsis_circle, color: p.ink),
              ),
            ),
          ]),
          Text(template ? 'Version ${item.version}'
              : '$date · ${de ? 'Aus Vorlage' : 'From template'} v${item.sourceVersion}',
              style: F.cap.copyWith(color: p.ink2)),
          const SizedBox(height: S.x2),
          for (final e in item.targets.entries)
            Text('${e.value} × ${_exercise(context, e.key)}',
                style: F.body.copyWith(color: p.ink)),
          if (item.available && (template || item.day == today)) ...[
            const SizedBox(height: S.x3),
            BigButton(
              template
                  ? (de ? 'Für heute hinzufügen und starten' : 'Add to today and start')
                  : (de ? 'Training starten' : 'Start workout'),
              key: ValueKey('saved-start-${item.id}'),
              monochrome: true,
              soft: template,
              onTap: busy || !canStart ? null : () => _run(() => _start(item)),
            ),
          ],
        ],
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final book = library;
    final today = todayLabel();
    final draft = LiveDraft.current;
    final free = entry.activeId() == null && draft == null;
    final items = book?.entries ?? const <SavedWorkout>[];
    final earlier = items.where((e) => e.day != null && e.day != today);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: S.x3),
      child: Text(text, style: F.t2.copyWith(color: p.ink)),
    );
    return appleSubPage(context, de ? 'Meine Einheiten' : 'My workouts', [
      if (draft != null && _owns(draft)) ...[
        heading(de ? 'Laufender Versuch' : 'Current attempt'),
        Surface(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${draft.data['saved_card_name'] ?? ''}',
              style: F.head.copyWith(color: p.ink)),
          const SizedBox(height: S.x3),
          BigButton(de ? 'Fortsetzen' : 'Resume', monochrome: true,
              onTap: busy ? null : () => _run(() => _openLive(draft, entry.host()))),
          if (book != null)
            CupertinoButton(
              onPressed: busy ? null : () => _run(() => _edit(draft: draft)),
              child: Text(de ? 'Als neue Vorlage sichern' : 'Save as new template',
                  textAlign: TextAlign.center),
            ),
          CupertinoButton(
            onPressed: busy ? null : () => _run(() => _discard(draft)),
            child: Text(de ? 'Versuch verwerfen' : 'Discard attempt',
                textAlign: TextAlign.center, style: const TextStyle(color: CupertinoColors.systemRed)),
          ),
        ])),
      ] else if (!free)
        Text(de ? 'Schließe zuerst das offene Training ab.'
            : 'Finish the open workout first.', style: F.body.copyWith(color: p.ink2)),
      if (book == null) ...[
        Text(de ? 'Einheiten konnten nicht geladen werden.'
            : 'Could not load saved workouts.', style: F.body.copyWith(color: p.ink)),
        CupertinoButton(onPressed: _reload,
            child: Text(de ? 'Erneut versuchen' : 'Retry')),
      ] else ...[
        if (items.any((e) => e.day == today)) ...[
          heading(de ? 'Heute zusätzlich' : 'Added today'),
          for (final item in items.where((e) => e.day == today))
            _card(item, today, free),
        ],
        heading(de ? 'Vorlagen' : 'Templates'),
        BigButton(de ? 'Neue Vorlage' : 'New template', icon: CupertinoIcons.plus,
            monochrome: true, onTap: busy ? null : () => _run(() => _edit())),
        const SizedBox(height: S.x3),
        if (items.every((e) => e.day != null))
          Text(de ? 'Stelle dein Krafttraining aus Übungen und Satzzielen zusammen.'
              : 'Build a strength workout with exercises and set targets.',
              style: F.body.copyWith(color: p.ink2)),
        for (final item in items.where((e) => e.day == null))
          _card(item, today, free),
        if (earlier.isNotEmpty)
          CupertinoButton(
            onPressed: () => setState(() => showEarlier = !showEarlier),
            child: Text(de ? 'Andere Tage (${earlier.length})' : 'Other days (${earlier.length})'),
          ),
        if (showEarlier)
          for (final item in earlier) _card(item, today, free),
      ],
    ], accent: C.domMove, allowTitleWrap: true);
  }
}

/// Take a snapshot before navigation. Never pass a live session or its
/// contents into the library when only the plan was requested.
Future<void> saveLiveTemplate(BuildContext context, Map<String, int?> goals) async {
  final library = WorkoutLibrary.read();
  if (library == null) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: Text(_german(c) ? 'Vorlagen nicht verfügbar' : 'Templates unavailable'),
        actions: [CupertinoDialogAction(
          onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    return;
  }
  await Navigator.of(context).push(CupertinoPageRoute<void>(
    builder: (_) => _Editor(library, null, null, liveGoals: goals),
  ));
}

class _Editor extends StatefulWidget {
  const _Editor(this.library, this.item, this.draft, {this.liveGoals});
  final Map<String, int?>? liveGoals;
  final WorkoutLibrary library;
  final SavedWorkout? item;
  final LiveDraft? draft;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final name = TextEditingController(text: widget.item?.name);
  late final lifts = [...?widget.item?.targets.entries];
  bool saving = false;
  String? error;
  bool get de => _german(context);

  @override
  void initState() {
    super.initState();
    if (widget.liveGoals case final goals?) {
      for (final e in goals.entries) {
        if (e.value == 0) continue;
        lifts.add(MapEntry(e.key, e.value ?? 1));
      }
      return;
    }
    final data = widget.draft?.data;
    final plan = data?['exercise_plan'];
    final targets = data?['gym_targets'];
    final overrides = data?['work_goals'];
    if (plan is List && targets is Map) {
      // Only carry the ordered plan. The user reviews the targets here.
      // Logged reps, loads, rest timers and feedback stay in the attempt.
      for (final key in plan.whereType<String>().toSet()) {
        final count = (overrides is Map ? overrides[key] : null) ??
            targets[key] ?? data?['gym_sets'];
        if (count is int && count >= 1 && count <= maxWorkSets) {
          lifts.add(MapEntry(key, count));
        }
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _pick([int? index]) async {
    final keys = {for (final e in lifts) e.key};
    final key = await showExercisePicker(context,
        mode: index == null ? ExercisePickMode.add : ExercisePickMode.change,
        selectedKeys: keys);
    if (!mounted || key == null || (index != null && lifts[index].key == key)) {
      return;
    }
    setState(() {
      error = null;
      if (keys.contains(key)) {
        error = de ? 'Diese Übung ist schon enthalten.' : 'Exercise already included.';
      } else if (index == null) {
        lifts.add(MapEntry(key, 3));
      } else {
        lifts[index] = MapEntry(key, lifts[index].value);
      }
    });
  }

  Future<void> _options(int i) async {
    final action = await _menu(context, _exercise(context, lifts[i].key), {
      _Action.replace: de ? 'Übung tauschen' : 'Replace exercise',
      if (i > 0) _Action.up: de ? 'Nach oben' : 'Move up',
      if (i + 1 < lifts.length) _Action.down: de ? 'Nach unten' : 'Move down',
      _Action.delete: de ? 'Übung entfernen' : 'Remove exercise',
    });
    if (!mounted || action == null) return;
    if (action == _Action.replace) return _pick(i);
    setState(() {
      error = null;
      final lift = lifts.removeAt(i);
      if (action == _Action.up) lifts.insert(i - 1, lift);
      if (action == _Action.down) lifts.insert(i + 1, lift);
    });
  }

  Future<void> _save() async {
    if (saving) return;
    setState(() => saving = true);
    final ok = await widget.library.save(name.text, Map.fromEntries(lifts),
        editing: widget.item);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = de ? 'Nicht gespeichert. Prüfe deine Eingaben und versuche es erneut.'
            : 'Could not save. Check the entries and try again.';
      });
    }
  }

  Widget _lift(int i) {
    final p = P.of(context);
    final e = lifts[i];
    final label = _exercise(context, e.key);
    final unit = e.value == 1 ? (de ? 'Satz' : 'set') : (de ? 'Sätze' : 'sets');
    Widget step(int delta, IconData icon, String action) {
      final count = e.value + delta;
      return Semantics(
        label: '$label · $action',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: saving || count < 1 || count > maxWorkSets ? null :
              () => setState(() => lifts[i] = MapEntry(e.key, count)),
          child: Icon(icon),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: S.x3),
      child: Surface(child: Column(children: [
        Row(children: [
          Expanded(child: Text('${i + 1}. $label', style: F.head.copyWith(color: p.ink))),
          Semantics(
            label: de ? 'Optionen für $label' : 'Options for $label',
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: saving ? null : () => _options(i),
              child: const Icon(CupertinoIcons.ellipsis_circle),
            ),
          ),
        ]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          step(-1, CupertinoIcons.minus_circle, de ? 'Ein Satz weniger' : 'Remove one set'),
          Flexible(child: Text('${e.value} $unit', style: F.body.copyWith(color: p.ink),
              textAlign: TextAlign.center)),
          step(1, CupertinoIcons.plus_circle, de ? 'Ein Satz mehr' : 'Add one set'),
        ]),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final item = widget.item;
    final day = item?.day != null;
    final valid = name.text.trim().isNotEmpty && lifts.isNotEmpty &&
        lifts.every((e) => exerciseByKey(e.key) != null);
    final title = day ? (de ? 'Tageskarte' : 'Day card')
        : item == null ? (de ? 'Neue Vorlage' : 'New template')
        : (de ? 'Vorlage ändern' : 'Edit template');
    return appleSubPage(context, title, [
      if (item != null || widget.draft != null || widget.liveGoals != null)
        Padding(
          padding: const EdgeInsets.only(bottom: S.x3),
          child: Text(
            day ? (de ? 'Nur diese Tageskarte ändert sich. Vorlage und laufendes Training bleiben gleich.'
                : 'Only this day card changes. The template and current workout stay the same.')
            : item == null ? (de ? 'Nur Übungen und Satzziele übernehmen. Das Training läuft weiter.'
                : 'Copy exercises and set targets only. Your workout continues.')
            : (de ? 'Version ${item.version + 1} gilt für neue Kopien. Bestehende Tageskarten bleiben gleich.'
                : 'Version ${item.version + 1} applies to new copies. Existing day cards stay the same.'),
            style: F.body.copyWith(color: p.ink2),
          ),
        ),
      if (widget.liveGoals?.containsValue(null) == true)
        Padding(padding: const EdgeInsets.only(bottom: S.x3),
          child: Text(de ? 'Für Übungen ohne Ziel ist ein Satz voreingestellt. Passe die Anzahl vor dem Sichern an.'
              : 'Exercises without a target start at one set. Adjust the count before saving.',
              style: F.body.copyWith(color: p.ink2))),
      if (widget.liveGoals?.containsValue(0) == true)
        Padding(padding: const EdgeInsets.only(bottom: S.x3),
          child: Text(de ? 'Pausierte Übungen sind ausgelassen.'
              : 'Resting exercises are excluded.', style: F.body.copyWith(color: p.ink2))),
      CupertinoTextField(
        controller: name,
        placeholder: de ? 'Name der Einheit' : 'Workout name',
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        maxLength: 80,
        maxLines: null,
        enabled: !saving,
        style: F.body.copyWith(color: p.ink),
        padding: const EdgeInsets.all(S.x4),
        decoration: BoxDecoration(color: p.card, borderRadius: R.rMd),
        onChanged: (_) => setState(() => error = null),
      ),
      for (var i = 0; i < lifts.length; i++) _lift(i),
      const SizedBox(height: S.x3),
      BigButton(de ? 'Übung hinzufügen' : 'Add exercise', icon: CupertinoIcons.plus,
          monochrome: true, soft: true, onTap: saving ? null : () => _pick()),
      if (error != null)
        Semantics(liveRegion: true, child: Text(error!,
            style: F.body.copyWith(color: p.on(C.red)))),
      const SizedBox(height: S.x3),
      BigButton(day ? (de ? 'Tageskarte sichern' : 'Save day card')
          : (de ? 'Vorlage sichern' : 'Save template'),
          monochrome: true, busy: saving, onTap: valid && !saving ? _save : null),
    ], accent: C.domMove, allowTitleWrap: true);
  }
}
