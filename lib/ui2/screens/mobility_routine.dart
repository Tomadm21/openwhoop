import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../ui2.dart';
import 'weekly_schedule.dart';

typedef _Move = ({String name, String cue});

const _de = <_Move>[
  (
    name: 'Schultern kreisen',
    cue:
        'Steh hüftbreit und lass die Arme hängen. Zieh die Schultern langsam nach oben, dann nach hinten und unten. Lass den Nacken locker.',
  ),
  (
    name: 'Brustkorb drehen',
    cue:
        'Leg die Hände auf die Schultern. Dreh den Brustkorb beim Ausatmen leicht nach links. Kehre zur Mitte zurück und wechsle die Seite. Das Becken bleibt ruhig.',
  ),
  (
    name: 'Zur Seite strecken',
    cue:
        'Hebe den rechten Arm und neige dich etwas nach links. Richte dich auf und wechsle die Seite. Lass beide Füße fest am Boden.',
  ),
  (
    name: 'Hüfte beugen',
    cue:
        'Leg die Hände an die Hüften. Beuge die Knie leicht und schiebe das Gesäß nach hinten. Halte den Rücken lang und richte dich langsam wieder auf.',
  ),
  (
    name: 'Fußgelenke bewegen',
    cue:
        'Halte dich bei Bedarf an einer Wand fest. Hebe beide Fersen langsam an und senke sie wieder. Verlagere das Gewicht leicht zurück und hebe die Zehen.',
  ),
];

const _en = <_Move>[
  (
    name: 'Shoulder rolls',
    cue:
        'Stand with your feet hip-width apart and your arms relaxed. Roll your shoulders slowly up, back and down. Keep your neck relaxed.',
  ),
  (
    name: 'Upper body turns',
    cue:
        'Rest your hands on your shoulders. Exhale as you turn your chest gently to the left. Return to the centre and switch sides. Keep your hips still.',
  ),
  (
    name: 'Side bends',
    cue:
        'Raise your right arm and lean gently to the left. Stand tall again and switch sides. Keep both feet on the floor.',
  ),
  (
    name: 'Hip hinges',
    cue:
        'Place your hands on your hips. Soften your knees and move your hips back. Keep your spine long and slowly return to standing.',
  ),
  (
    name: 'Ankle rocks',
    cue:
        'Hold on to a wall for support if needed. Slowly raise and lower both heels. Shift your weight back a little and lift your toes.',
  ),
];

enum _Answer { comfortable, limited, skip }

/// A guided timer only. A timer ending says nothing about exercise performed.
class MobilityRoutine extends StatefulWidget {
  const MobilityRoutine({super.key, this.minutes = 5})
    : assert(minutes == 5 || minutes == 10 || minutes == 15);
  final int minutes;

  @override
  State<MobilityRoutine> createState() => _MobilityRoutineState();
}

class _MobilityRoutineState extends State<MobilityRoutine>
    with WidgetsBindingObserver {
  late int minutes = widget.minutes;
  int? elapsed;
  // A self-report belongs to this visit only. Unanswered movements must not
  // be treated as comfortable or counted as completed exercise.
  List<_Answer>? checked;
  List<_Answer>? draft;

  Widget _check(BuildContext context, List<_Move> moves, bool de) {
    final p = P.of(context);
    final answers = draft!;
    final i = answers.length;
    final done = i == moves.length;
    final included = answers.where((a) => a == _Answer.comfortable).length;
    String label(_Answer a) => switch (a) {
      _Answer.comfortable => de ? 'Angenehm' : 'Comfortable',
      _Answer.limited => de ? 'Eingeschränkt' : 'Limited',
      _Answer.skip => de ? 'Überspringen' : 'Skip',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(
            done
                ? (de ? 'Deine Auswahl' : 'Your selection')
                : '${i + 1} / ${moves.length} · ${moves[i].name}',
            style: F.t1.copyWith(color: p.ink),
          ),
        ),
        const SizedBox(height: S.x3),
        if (!done) ...[
          Text(
            de
                ? 'Probiere die Bewegung langsam aus. Bei Schmerzen oder Schwindel sofort aufhören.'
                : 'Try the movement slowly. Stop immediately if you feel pain or dizziness.',
            style: F.body.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x4),
          Surface(
            child: Text(moves[i].cue, style: F.body.copyWith(color: p.ink)),
          ),
          const SizedBox(height: S.x4),
          Text(
            de
                ? 'Wie fühlt sich die Bewegung an?'
                : 'How does the movement feel?',
            style: F.head.copyWith(color: p.ink),
          ),
          for (final a in _Answer.values) ...[
            const SizedBox(height: S.x2),
            BigButton(
              label(a),
              key: ValueKey('check-${a.name}'),
              color: C.domMove,
              soft: true,
              onTap: () => setState(() => answers.add(a)),
            ),
          ],
        ] else ...[
          Text(
            de
                ? 'Nur angenehme Bewegungen kommen in die Routine. Deine Angaben bleiben nur bis zum Verlassen dieser Seite erhalten.'
                : 'Only comfortable movements are included. Your answers are cleared when you leave this page.',
            style: F.body.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x3),
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (j, answer) in answers.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: S.x2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          moves[j].name,
                          style: F.head.copyWith(color: p.ink),
                        ),
                        Text(
                          label(answer),
                          style: F.body.copyWith(color: p.ink2),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: S.x4),
          if (included == 0)
            Text(
              de
                  ? 'Keine Bewegung ausgewählt. Pausiere heute.'
                  : 'No movements selected. Take a break today.',
              style: F.body.copyWith(color: p.ink),
            )
          else
            BigButton(
              de ? 'Auswahl übernehmen' : 'Use selection',
              key: const ValueKey('check-apply'),
              color: C.domMove,
              onTap: () => setState(() {
                checked = answers;
                draft = null;
              }),
            ),
        ],
        if (i > 0)
          Pressable(
            onTap: () => setState(answers.removeLast),
            child: Text(
              de ? 'Zurück' : 'Back',
              style: F.body.copyWith(color: p.on(C.domMove)),
            ),
          ),
        Pressable(
          onTap: () => setState(() => draft = null),
          child: Text(
            de ? 'Abbrechen' : 'Cancel',
            style: F.body.copyWith(color: p.ink2),
          ),
        ),
      ],
    );
  }

  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && timer != null) {
      setState(_stop);
    }
  }

  void _stop() {
    timer?.cancel();
    timer = null;
  }

  @override
  void dispose() {
    _stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int get _duration =>
      minutes ~/
      _de.length *
      (checked?.where((a) => a == _Answer.comfortable).length ?? _de.length);

  void _toggle() {
    if (timer != null) {
      setState(_stop);
      return;
    }
    setState(() {
      elapsed ??= 0;
      final start = elapsed!;
      timer = Timer.periodic(Motion.tick, (tick) {
        setState(() {
          // A delayed callback can cover several ticks.
          elapsed = start + tick.tick;
          if (elapsed! >= _duration * 60) _stop();
        });
      });
    });
  }

  void _next() {
    final running = timer != null;
    setState(() {
      _stop();
      elapsed = ((elapsed! ~/ 60) + 1) * 60;
    });
    if (running && elapsed! < _duration * 60) _toggle();
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final all = de ? _de : _en;
    final moves = [
      for (final (i, m) in all.indexed)
        if (checked == null || checked![i] == _Answer.comfortable) m,
    ];
    final duration = _duration;
    final seconds = elapsed ?? 0;
    final index = seconds ~/ 60;
    final move = moves[index % moves.length];
    final remaining = 60 - seconds % 60;
    final ink = p.on(C.domMove);
    final secondary = F.subhead.copyWith(color: p.ink2);
    final running = timer != null;
    final done = index >= duration;
    final next = index + 1 < duration
        ? moves[(index + 1) % moves.length]
        : null;
    return Scaffold(
      body: StudioFade.safe(accent: C.domRecovery,
        child: Column(
          children: [
            const NavBar('Mobility', allowTitleWrap: true),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey((draft?.length, elapsed == null ? -1 : index)),
                padding: const EdgeInsets.all(S.x4),
                child: draft != null
                    ? _check(context, all, de)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (elapsed == null) ...[
                            Text(
                              de
                                  ? 'Bewegung nach dem Sitzen'
                                  : 'Move after sitting',
                              style: F.t1.copyWith(color: p.ink),
                            ),
                            const SizedBox(height: S.x2),
                            Text(
                              checked != null
                                  ? (de
                                        ? 'Eine Minute pro ausgewählter Bewegung. Stoppe bei Schmerzen oder Schwindel.'
                                        : 'One minute per selected move. Stop if you feel pain or dizziness.')
                                  : de
                                  ? 'Fünf Übungen im Stehen, je eine Minute. Du brauchst keine Geräte. Bewege dich ruhig und nur so weit, wie es angenehm ist. Stoppe bei Schmerzen oder Schwindel.'
                                  : 'Five standing moves, one minute each. No equipment needed. Move slowly through a comfortable range. Stop if you feel pain or dizziness.',
                              style: F.body.copyWith(color: p.ink),
                            ),
                            const SizedBox(height: S.x4),
                            BigButton(
                              de ? 'Beweglichkeitscheck' : 'Mobility check',
                              soft: true,
                              color: C.domMove,
                              key: const ValueKey('mobility-check'),
                              onTap: () => setState(() => draft = []),
                            ),
                            if (checked == null)
                              Padding(
                                padding: const EdgeInsets.only(top: S.x2),
                                child: Text(
                                  de
                                      ? 'Selbsteinschätzung für diese Routine. Du wählst aus, welche Bewegungen angenehm sind.'
                                      : 'Self-check for this routine. Choose the movements that feel comfortable.',
                                  style: secondary,
                                ),
                              )
                            else
                              Pressable(
                                onTap: () => setState(() => checked = null),
                                child: Text(
                                  de
                                      ? 'Alle Bewegungen anzeigen'
                                      : 'Show all movements',
                                  style: F.body.copyWith(color: ink),
                                ),
                              ),
                            const SizedBox(height: S.x4),
                            Wrap(
                              spacing: S.x2,
                              runSpacing: S.x2,
                              children: [
                                for (final n in WeeklySchedule.mobilityMinutes)
                                  HealthChoice(
                                    label: Text(
                                      '${n ~/ all.length * moves.length} min',
                                    ),
                                    selected: minutes == n,
                                    onSelected: (_) =>
                                        setState(() => minutes = n),
                                  ),
                              ],
                            ),
                            const SizedBox(height: S.x2),
                            Text(
                              minutes == all.length
                                  ? (de ? '1 Runde' : '1 round')
                                  : '${minutes ~/ all.length} ${de ? "Runden" : "rounds"}',
                              style: secondary,
                            ),
                            const SizedBox(height: S.x4),
                            Surface(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final (i, item) in moves.indexed)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: S.x1,
                                      ),
                                      child: Text(
                                        '${i + 1}. ${item.name}',
                                        style: F.body.copyWith(color: p.ink),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: S.x4),
                            Text(
                              de
                                  ? 'Nur Anleitung mit Timer. Es wird kein Training gespeichert.'
                                  : 'Guided timer only. No workout will be saved.',
                              style: secondary,
                            ),
                          ] else if (done) ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                de ? 'Routine beendet' : 'Routine ended',
                                style: F.t1.copyWith(color: p.ink),
                              ),
                            ),
                            const SizedBox(height: S.x2),
                            Text(
                              de
                                  ? 'Kein Training gespeichert.'
                                  : 'No workout saved.',
                              style: secondary,
                            ),
                          ] else ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                '${de ? "Übung" : "Move"} ${index + 1} / $duration · ${move.name}',
                                style: F.t2.copyWith(color: p.ink),
                              ),
                            ),
                            const SizedBox(height: S.x3),
                            Surface(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, "0")}',
                                    semanticsLabel: de
                                        ? 'Noch $remaining Sekunden'
                                        : '$remaining seconds left',
                                    style: F.n48.copyWith(color: ink),
                                  ),
                                  if (!running)
                                    Text(
                                      de ? 'Pausiert' : 'Paused',
                                      style: secondary,
                                    ),
                                  const SizedBox(height: S.x3),
                                  Text(
                                    move.cue,
                                    style: F.body.copyWith(color: p.ink),
                                  ),
                                ],
                              ),
                            ),
                            if (next != null) ...[
                              const SizedBox(height: S.x3),
                              Text(
                                '${de ? "Danach" : "Up next"} · ${next.name}',
                                style: secondary,
                              ),
                            ],
                          ],
                          const SizedBox(height: S.x4),
                          if (done)
                            BigButton(
                              de ? 'Fertig' : 'Done',
                              color: C.domMove,
                              onTap: () => Navigator.pop(context),
                            )
                          else ...[
                            BigButton(
                              elapsed == null
                                  ? (de ? 'Routine starten' : 'Start routine')
                                  : running
                                  ? 'Pause'
                                  : (de ? 'Fortsetzen' : 'Resume'),
                              key: const ValueKey('mobility-toggle'),
                              icon: running
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              color: C.domMove,
                              onTap: _toggle,
                            ),
                            if (elapsed != null)
                              Pressable(
                                key: const ValueKey('mobility-skip'),
                                onTap: _next,
                                child: Text(
                                  de ? 'Überspringen' : 'Skip',
                                  style: F.body.copyWith(color: ink),
                                ),
                              ),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
