import 'package:flutter/cupertino.dart';

import '../../l10n/decimal_text.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../theme.dart';
import 'strength_increment.dart';
import 'summary.dart';
import 'strength_measure.dart';

/// Manual targets apply to one workout, including free training. A missing
/// override keeps the coach's original plan (or an open-ended free session).
const maxWorkSets = 99;

Future<bool> confirmExerciseRemoval(
  BuildContext context,
  String exercise, {
  required int work,
  required int warmups,
  required bool split,
}) async {
  final de = _de(context);
  final p = P.of(context);
  final scope = split
      ? (de ? 'Alle Einträge beider Seiten werden entfernt.' : 'All entries for both sides will be removed.')
      : '';
  return await showHealthDialog<bool>(
    context: context,
    builder: (c) => healthAlert(
      backgroundColor: p.card,
      title: Text(de ? 'Übung entfernen?' : 'Remove exercise?',
          style: F.head.copyWith(color: p.ink)),
      content: SingleChildScrollView(child: Text(
        de
            ? '„$exercise“ aus diesem Training entfernen?\nArbeitssätze: $work · Aufwärmsätze: $warmups\n${split ? '$scope ' : ''}Deine Vorlagen und frühere Trainings bleiben erhalten.'
            : 'Remove “$exercise” from this workout?\nWorking sets: $work · Warm-ups: $warmups\n${split ? '$scope ' : ''}Templates and past workouts stay unchanged.',
        style: F.body.copyWith(color: p.ink2),
      )),
      actions: [
        CupertinoButton(
          key: const ValueKey('cancel-remove-exercise'),
          onPressed: () => Navigator.pop(c, false),
          child: Text(de ? 'Abbrechen' : 'Cancel', style: F.body.copyWith(color: p.ink)),
        ),
        CupertinoButton(
          key: const ValueKey('confirm-remove-exercise'),
          onPressed: () => Navigator.pop(c, true),
          child: Text(de ? 'Entfernen' : 'Remove', style: F.head.copyWith(color: p.on(C.red))),
        ),
      ],
    ),
  ) ?? false;
}

Future<int?> chooseWorkSets(BuildContext context, String exercise, int? goal) =>
    _sheet<int>(context, _GoalEditor(exercise, goal));

Future<EditSetResult?> editWarmup(
  BuildContext context,
  String exercise,
  StrengthIncrement step, {
  required bool bodyweight,
  LoggedSet? initial,
  bool timed = false,
}) => _sheet<EditSetResult>(
  context,
  _WarmupEditor(exercise, step, bodyweight, initial, timed),
);

Future<String?> chooseEquipment(BuildContext context, String exercise,
    StrengthIncrement step) => _sheet<String>(context, _EquipmentEditor(exercise, step));

Future<T?> _sheet<T>(BuildContext context, Widget editor) => showHealthSheet<T>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  sheetAnimationStyle: sheetMotion(context),
  builder: (c) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        S.x4, S.x4, S.x4, MediaQuery.viewInsetsOf(c).bottom + S.x4,
      ),
      child: editor,
    ),
  ),
);

bool _de(BuildContext c) => Localizations.localeOf(c).languageCode == 'de';

Widget _form(BuildContext c, String title, String hint, List<Widget> children) {
  final p = P.of(c);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: F.t2.copyWith(color: p.ink)),
      const SizedBox(height: S.x2),
      Text(hint, style: F.subhead.copyWith(color: p.ink2)),
      const SizedBox(height: S.x3),
      ...children,
      CupertinoButton(
        onPressed: () => Navigator.pop(c),
        child: Text(_de(c) ? 'Abbrechen' : 'Cancel', style: F.body.copyWith(color: p.ink2)),
      ),
    ],
  );
}

Widget _input(BuildContext c, String id, String label,
    TextEditingController controller, TextInputType type) {
  final p = P.of(c);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: F.head.copyWith(color: p.ink)),
      const SizedBox(height: S.x1),
      Semantics(
        label: label,
        child: CupertinoTextField(
          key: ValueKey(id),
          controller: controller,
          keyboardType: type,
          style: F.body.copyWith(color: p.ink),
          padding: const EdgeInsets.all(S.x3),
          decoration: BoxDecoration(color: p.card2, borderRadius: R.rMd),
        ),
      ),
      const SizedBox(height: S.x3),
    ],
  );
}

Widget _error(BuildContext c, String message) => Semantics(
  liveRegion: true,
  child: Padding(
    padding: const EdgeInsets.only(bottom: S.x2),
    child: Text(message, style: F.subhead.copyWith(color: P.of(c).on(C.red))),
  ),
);

class _GoalEditor extends StatefulWidget {
  final String exercise;
  final int? goal;
  const _GoalEditor(this.exercise, this.goal);

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final count = TextEditingController(text: widget.goal?.toString() ?? '');
  bool invalid = false;

  @override
  void dispose() {
    count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final de = _de(context);
    return _form(context, widget.exercise,
      de ? 'Das Satzziel gilt für dieses Training. Erfasste Sätze bleiben erhalten.'
         : 'This goal applies to this workout. Logged sets stay unchanged.',
      [
        _input(context, 'work-set-count', de ? 'Arbeitssätze' : 'Working sets',
            count, TextInputType.number),
        if (invalid) _error(context, de ? 'Bitte 1 bis $maxWorkSets eingeben.'
            : 'Enter a number from 1 to $maxWorkSets.'),
        BigButton(de ? 'Übernehmen' : 'Apply', monochrome: true, onTap: () {
          final value = int.tryParse(count.text.trim(), radix: 10);
          if (value == null || value < 1 || value > maxWorkSets) {
            setState(() => invalid = true);
            return;
          }
          Navigator.pop(context, value);
        }),
        if (widget.goal != null)
          CupertinoButton(
            onPressed: () => Navigator.pop(context, 0),
            child: Text(de ? 'Satzziel zurücksetzen' : 'Reset set goal'),
          ),
      ],
    );
  }
}

class _WarmupEditor extends StatefulWidget {
  final String exercise;
  final StrengthIncrement step;
  final bool bodyweight;
  final LoggedSet? initial;
  final bool timed;
  const _WarmupEditor(this.exercise, this.step, this.bodyweight, this.initial, this.timed);

  @override
  State<_WarmupEditor> createState() => _WarmupEditorState();
}

class _WarmupEditorState extends State<_WarmupEditor> {
  late final initial = widget.initial;
  late final initialLoad = initial?.loadKg;
  late final original = initialLoad == null ? '' :
      formatStrengthWeight(initialLoad!, widget.step.units);
  late final load = TextEditingController(text: original);
  late final reps = TextEditingController(text: (initial?.holdSec ?? initial?.reps)?.toString() ?? '');
  late bool bodyweight = initial == null ? widget.bodyweight : initialLoad == null;
  int? get count => int.tryParse(reps.text.trim(), radix: 10);
  String? error;

  @override
  void dispose() {
    load.dispose();
    reps.dispose();
    super.dispose();
  }

  double? get kg {
    final text = load.text.trim();
    if (text == original) return initialLoad;
    final units = widget.step.units;
    return units == null ? parseTypedNumber(text) : units.weightToKg(text);
  }

  void _save() {
    final value = bodyweight ? null : kg;
    final n = count;
    if (!bodyweight && (value == null || !strengthLoadInRange(value, widget.step.units))) {
      setState(() => error = strengthLoadRangeText(context, widget.step.units));
    } else if (n == null || n < 1 || n > (widget.timed ? kMaxHoldSec : kMaxStrengthReps)) {
      setState(() => error = widget.timed ? secondsRange(_de(context)) : _de(context)
          ? 'Bitte 1 bis $kMaxStrengthReps Wiederholungen eingeben.'
          : 'Enter 1 to $kMaxStrengthReps reps.');
    } else {
      Navigator.pop(context, EditSetResult(loadKg: value, reps: widget.timed ? 0 : n, holdSec: widget.timed ? n : null));
    }
  }

  void _step(bool increase) {
    final current = load.text.trim().isEmpty ? 0.0 : kg;
    if (current == null || !strengthLoadInRange(current, widget.step.units)) return;
    final next = widget.step.step(current, increase: increase);
    if (current != next) {
      load.text = formatStrengthWeight(next, widget.step.units);
      setState(() => error = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = _de(context);
    final p = P.of(context);
    final step = widget.step;
    return _form(context,
      '${de ? "Aufwärmsatz" : "Warm-up set"} · ${widget.exercise}',
      de ? 'Nur im laufenden Training sichtbar. Zählt weder zum Satzziel noch zum Volumen oder zur Steigerung.'
         : 'Visible only during this workout. Excluded from the set goal, volume and progression.',
      [
        MergeSemantics(
          child: Row(children: [
            Expanded(child: Text(de ? 'Körpergewicht' : 'Bodyweight',
                style: F.body.copyWith(color: p.ink))),
            CupertinoSwitch(
              value: bodyweight,
              onChanged: (v) => setState(() {
                bodyweight = v;
                error = null;
              }),
            ),
          ]),
        ),
        if (!bodyweight) ...[
          _input(context, 'warmup-weight', '${de ? "Gewicht" : "Weight"} (${step.unit})',
              load, const TextInputType.numberWithOptions(decimal: true)),
          if (step.kg > 0) Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final up in [false, true])
                CupertinoButton(
                  onPressed: () => _step(up),
                  child: Icon(up ? CupertinoIcons.plus : CupertinoIcons.minus,
                    semanticLabel: up ? (de ? 'Mehr Gewicht' : 'Increase weight')
                        : (de ? 'Weniger Gewicht' : 'Decrease weight')),
                ),
            ],
          ),
        ],
        _input(context, widget.timed ? 'warmup-seconds' : 'warmup-reps',
            widget.timed ? secondsLabel(de) : de ? 'Wiederholungen' : 'Reps', reps, TextInputType.number),
        if (error != null) _error(context, error!),
        BigButton(initial != null ? (de ? 'Speichern' : 'Save')
            : (de ? 'Aufwärmsatz erfassen' : 'Log warm-up'),
            monochrome: true, onTap: _save),
        if (initial != null)
          CupertinoButton(
            onPressed: () => Navigator.pop(context, const EditSetResult.delete()),
            child: Text(de ? 'Aufwärmsatz löschen' : 'Delete warm-up',
                style: F.body.copyWith(color: p.on(C.red))),
          ),
      ],
    );
  }
}

class _EquipmentEditor extends StatefulWidget {
  final String exercise;
  final StrengthIncrement step;
  const _EquipmentEditor(this.exercise, this.step);

  @override
  State<_EquipmentEditor> createState() => _EquipmentEditorState();
}

class _EquipmentEditorState extends State<_EquipmentEditor> {
  final name = TextEditingController();
  bool invalid = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final de = _de(context);
    final p = P.of(context);
    final step = widget.step;
    final current = step.profile;
    return _form(context, widget.exercise,
      de ? 'Jedes Gerät hat eigene Gewichte und Schritte für kg und lb. Du kannst sie nach der Auswahl anpassen.'
         : 'Each machine has its own weights and increments for kg and lb. Set them after selecting a profile.',
      [
        for (final profile in ['', ...step.profiles])
          Semantics(
            selected: profile == current,
            child: Pressable(
              key: ValueKey('equipment-$profile'),
              onTap: () => Navigator.pop(context, profile),
              child: Row(children: [
                Expanded(child: Text(profile.isEmpty ? (de ? 'Standard' : 'Default') : profile,
                    style: F.body.copyWith(color: p.ink))),
                if (profile == current)
                  Icon(CupertinoIcons.check_mark, color: p.ink),
              ]),
            ),
          ),
        const SizedBox(height: S.x3),
        _input(context, 'equipment-name', de ? 'Neues Gerät' : 'New equipment',
            name, TextInputType.text),
        if (invalid) _error(context, de
            ? 'Wähle einen freien Namen mit 1–60 Zeichen.'
            : 'Use a unique name with 1–60 characters.'),
        BigButton(de ? 'Gerät hinzufügen' : 'Add equipment',
          monochrome: true, onTap: () {
            final profile = name.text.trim();
            if (!step.canCreate(profile)) {
              setState(() => invalid = true);
              return;
            }
            Navigator.pop(context, profile);
          }),
      ],
    );
  }
}
