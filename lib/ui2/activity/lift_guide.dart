import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Divider;
import '../../l10n/app_localizations.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../theme.dart';
import 'catalogue.dart';
import 'lift_model.dart';
import 'lift_pose.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart' show areaName;

/// Original cues for the exact core movements, never guessed from similar
/// names, equipment or muscles in another exercise.
const _cues = <String, (String, String, String, String)>{
  'bench_press': (
    'Leg dich mit den Augen unter die Stange. Stell die Füße fest auf und zieh die Schulterblätter zusammen. Nutze eine geeignete Sicherung.',
    'Senke die Stange kontrolliert zur Brust. Halte die Handgelenke über den Ellbogen und drücke die Stange wieder hoch.',
    'Lie with your eyes under the bar. Plant your feet, draw your shoulder blades together and use appropriate safeties.',
    'Lower the bar towards your chest with control. Keep wrists over elbows and press back up.',
  ),
  'incline_db_press': (
    'Stell die Bank leicht schräg. Halte je eine Hantel neben der oberen Brust, die Unterarme senkrecht.',
    'Drücke beide Hanteln nach oben. Senke sie langsam, solange die Schultern stabil auf der Bank bleiben.',
    'Set a low incline. Hold a dumbbell at either side of your upper chest with vertical forearms.',
    'Press both weights upwards. Lower slowly while keeping your shoulders supported by the bench.',
  ),
  'cable_fly': (
    'Stell dich im Schrittstand zwischen die Kabelzüge auf Brusthöhe. Halte die Ellbogen leicht gebeugt.',
    'Führe die Hände in einem weiten Bogen vor der Brust zusammen. Öffne die Arme langsam mit gleichbleibendem Ellbogenwinkel.',
    'Set the pulleys at chest height. Stand between them with one foot forward and elbows slightly bent.',
    'Bring your hands together in a wide arc in front of your chest. Open slowly while keeping the elbow angle steady.',
  ),
  'push_up': (
    'Setze die Hände etwas weiter als schulterbreit auf. Halte Kopf, Rumpf und Beine in einer Linie.',
    'Beuge die Arme und senke den ganzen Körper gleichmäßig. Drücke den Boden weg, ohne die Hüfte absinken zu lassen.',
    'Place hands just wider than your shoulders. Keep your head, trunk and legs in line.',
    'Bend your arms to lower your whole body evenly. Push the floor away without letting your hips sag.',
  ),
  'overhead_press': (
    'Halte die Stange vor den Schultern. Spanne den Rumpf an und halte die Unterarme senkrecht.',
    'Drücke die Stange dicht am Gesicht vorbei nach oben. Bleib aufrecht und führe sie kontrolliert zurück.',
    'Hold the bar in front of your shoulders. Brace your trunk and keep your forearms vertical.',
    'Press upwards close to the face. Stay upright and lower the bar under control.',
  ),
  'triceps_pushdown': (
    'Stell dich vor den hohen Kabelzug. Lass die Oberarme dicht am Rumpf.',
    'Strecke die Ellbogen gegen den Widerstand. Führe die Hände langsam zurück, ohne die Schultern mitzubewegen.',
    'Face the high pulley. Keep your upper arms beside your torso.',
    'Extend your elbows against the resistance. Return slowly without moving your shoulders.',
  ),
  'overhead_extension': (
    'Halte eine Kurzhantel mit beiden Händen über dem Kopf. Stabilisiere den Rumpf und richte die Oberarme nach oben.',
    'Beuge die Ellbogen und senke das Gewicht hinter den Kopf. Strecke die Arme, ohne den Rücken zu überstrecken.',
    'Hold one dumbbell overhead with both hands. Brace your trunk and point your upper arms upwards.',
    'Bend the elbows to lower the weight behind your head. Extend your arms without arching your back.',
  ),
  'barbell_row': (
    'Beuge die Knie leicht und schiebe die Hüfte zurück. Halte die Stange mit langen Armen unter den Schultern.',
    'Ziehe die Ellbogen nach hinten und die Stange zum Bauch. Senke sie langsam, ohne den Oberkörper aufzurichten.',
    'Bend the knees slightly and hinge at the hips. Let the bar hang below your shoulders.',
    'Draw your elbows back and the bar towards your abdomen. Lower slowly without lifting your torso.',
  ),
  'lat_pulldown': (
    'Stelle das Polster so ein, dass es die Oberschenkel von oben sichert. Greife die Stange etwas weiter als schulterbreit.',
    'Ziehe die Ellbogen nach unten und die Stange zur oberen Brust. Lass die Arme kontrolliert wieder lang werden.',
    'Adjust the pad so it holds your thighs down. Grip the bar slightly wider than your shoulders.',
    'Pull your elbows down and the bar towards your upper chest. Let your arms extend again with control.',
  ),
  'pull_up': (
    'Greife eine stabile Stange im Obergriff. Halte den Rumpf ruhig und die Schultern aktiv.',
    'Ziehe die Ellbogen zu den Rippen und bringe das Kinn ohne Schwung über die Stange. Senke dich langsam.',
    'Take an overhand grip on a secure bar. Keep your trunk still and shoulders engaged.',
    'Draw your elbows to your ribs and bring your chin over the bar without swinging. Lower slowly.',
  ),
  'barbell_curl': (
    'Stehe aufrecht und halte die Stange im Untergriff. Lass die Oberarme am Rumpf.',
    'Beuge die Ellbogen ohne Schwung. Senke die Stange kontrolliert und halte die Handgelenke gerade.',
    'Stand tall with an underhand grip. Keep your upper arms beside your trunk.',
    'Bend your elbows without swinging. Lower under control, keeping your wrists straight.',
  ),
  'back_squat': (
    'Lege die Stange auf dem oberen Rücken ab, unterhalb des Nackens. Stell die Sicherungen ein und spanne den Rumpf an.',
    'Beuge Knie und Hüfte gemeinsam. Halte die Füße ganz am Boden und die Knie in Richtung der Zehen. Drücke dich wieder hoch.',
    'Rest the bar across your upper back below the neck. Set the safeties and brace your trunk.',
    'Bend hips and knees together. Keep the whole foot planted and knees tracking over toes. Push back up.',
  ),
  'front_squat': (
    'Lege die Stange auf den vorderen Schultern ab. Stell die Sicherungen ein und richte die Ellbogen nach vorn.',
    'Beuge Knie und Hüfte mit aufrechtem Oberkörper. Halte die Ellbogen oben und drücke dich über den ganzen Fuß hoch.',
    'Rest the bar on the fronts of your shoulders. Set the safeties and point the elbows forwards.',
    'Bend your knees and hips with an upright torso. Keep your elbows high and press through the whole foot to stand.',
  ),
  'deadlift': (
    'Stelle die Füße unter die Stange. Beuge Hüfte und Knie und greife die Stange neben den Beinen. Spanne den Rumpf an.',
    'Drücke die Füße in den Boden und strecke Knie und Hüfte. Führe die Stange nah am Körper. Setze sie kontrolliert ab.',
    'Stand with your feet under the bar. Bend hips and knees, grip just outside your legs and brace your trunk.',
    'Push through your feet and extend knees and hips. Keep the bar close. Lower it to the floor under control.',
  ),
  'romanian_deadlift': (
    'Stehe mit dem Gewicht vor den Oberschenkeln. Beuge die Knie leicht und halte den Rücken lang.',
    'Schiebe die Hüfte zurück und führe das Gewicht dicht an den Beinen entlang. Kehre um, bevor der Rücken rund wird.',
    'Stand with the weight at your thighs. Soften your knees and keep a long spine.',
    'Move your hips back, keeping the weight close to your legs. Reverse before your back starts to round.',
  ),
  'hip_thrust': (
    'Stütze den oberen Rücken an einer stabilen Bank ab. Stelle die Füße flach auf und polstere die Stange in der Hüftbeuge.',
    'Hebe das Becken, bis Oberschenkel und Rumpf eine Linie bilden. Senke es langsam, ohne ins Hohlkreuz zu gehen.',
    'Support your upper back on a stable bench. Plant both feet and pad the bar across your hip crease.',
    'Lift your hips until thighs and torso line up. Lower slowly without arching your back.',
  ),
  'leg_press': (
    'Lehne Rücken und Becken an das Polster. Stelle beide Füße etwa hüftbreit auf die Platte.',
    'Senke die Platte nur so weit, wie das Becken aufliegt. Drücke sie mit beiden Füßen weg, ohne die Knie durchzuschlagen.',
    'Keep your back and pelvis against the pad. Place both feet about hip-width apart on the platform.',
    'Lower only while your pelvis remains supported. Push through both feet without locking the knees.',
  ),
  'plank': (
    'Stütze dich auf Unterarme und Zehen. Platziere die Ellbogen unter den Schultern.',
    'Halte Kopf, Rumpf und Beine in einer Linie. Atme ruhig weiter. Beende die Position, wenn die Hüfte absinkt.',
    'Rest on your forearms and toes. Position elbows under shoulders.',
    'Keep your head, trunk and legs in line. Breathe steadily. Stop the hold if your hips start to sag.',
  ),
  'hanging_leg_raise': (
    'Hänge mit aktivem Schultergürtel an einer stabilen Stange. Halte den Körper ruhig.',
    'Hebe die Beine ohne Schwung vor den Körper. Senke sie langsam. Beuge die Knie, wenn die gestreckte Variante zu schwer ist.',
    'Hang from a secure bar with shoulders engaged. Keep your body still.',
    'Raise your legs in front without swinging. Lower slowly. Bend your knees if straight legs are too challenging.',
  ),
};

/// A single coaching focus for users already familiar with the set-up.
(String, String) _focus(LiftMotion lift) => switch (lift) {
  LiftMotion.bench => (
    'Schultern auf der Bank lassen. Stange kontrolliert zur Brust und wieder hoch.',
    'Keep shoulders on the bench. Lower to the chest and press back up.',
  ),
  LiftMotion.incline => (
    'Hanteln von der oberen Brust hochdrücken und langsam zurückführen.',
    'Press from the upper chest and lower slowly.',
  ),
  LiftMotion.fly => (
    'Hände im Bogen vor der Brust zusammenführen. Ellbogen leicht gebeugt lassen.',
    'Sweep hands together in front of the chest. Keep a soft bend in the elbows.',
  ),
  LiftMotion.pushUp => (
    'Körper als Einheit senken und hochdrücken. Hüfte stabil halten.',
    'Lower and push up as one unit. Keep hips steady.',
  ),
  LiftMotion.press => (
    'Stange dicht am Gesicht vorbei über den Kopf drücken. Rumpf stabil halten.',
    'Press the bar close past the face to overhead. Keep the trunk steady.',
  ),
  LiftMotion.pushdown => (
    'Oberarme am Körper lassen und die Ellbogen gegen den Kabelzug strecken.',
    'Keep upper arms at your sides and straighten elbows against the cable.',
  ),
  LiftMotion.extension => (
    'Oberarme oben halten. Nur die Ellbogen beugen und wieder strecken.',
    'Keep upper arms up. Bend and straighten only the elbows.',
  ),
  LiftMotion.row => (
    'Vorgebeugt bleiben und die Stange zum Bauch ziehen.',
    'Stay hinged and row the bar to the abdomen.',
  ),
  LiftMotion.pulldown => (
    'Ellbogen nach unten ziehen. Stange vor dem Kopf zur oberen Brust führen.',
    'Draw elbows down. Bring the bar in front of the head to the upper chest.',
  ),
  LiftMotion.pullUp => (
    'Kinn ohne Schwung über die Stange bringen und langsam absenken.',
    'Pull chin above the bar without swinging and lower slowly.',
  ),
  LiftMotion.curl => (
    'Oberarme ruhig halten. Stange ohne Schwung anheben und senken.',
    'Keep upper arms still. Curl and lower without swinging.',
  ),
  LiftMotion.squat => (
    'Stange auf dem oberen Rücken halten. Knie und Hüfte zusammen beugen und strecken.',
    'Keep the bar on the upper back. Bend and extend knees and hips together.',
  ),
  LiftMotion.frontSquat => (
    'Ellbogen vorn und oben halten. Mit aufrechtem Rumpf in die Knie gehen.',
    'Keep elbows forward and high. Squat with an upright torso.',
  ),
  LiftMotion.deadlift => (
    'Vom Boden aus Knie und Hüfte strecken. Stange dicht an den Beinen führen.',
    'Extend knees and hips from the floor. Keep the bar close to the legs.',
  ),
  LiftMotion.romanian => (
    'Hüfte zurückschieben. Knie leicht gebeugt lassen und den Rücken lang halten.',
    'Send hips back. Keep knees soft and spine long.',
  ),
  LiftMotion.thrust => (
    'Becken anheben, bis Rumpf und Oberschenkel eine Linie bilden.',
    'Raise hips until trunk and thighs line up.',
  ),
  LiftMotion.legPress => (
    'Becken am Polster halten. Platte wegdrücken, ohne die Knie durchzuschlagen.',
    'Keep pelvis supported. Press away without locking knees.',
  ),
  LiftMotion.plank => (
    'Ellbogen unter den Schultern halten. Gerade bleiben und ruhig atmen.',
    'Keep elbows below shoulders. Hold a straight line and breathe steadily.',
  ),
  LiftMotion.legRaise => (
    'Aus dem ruhigen Hang die Beine ohne Schwung anheben und senken.',
    'From a steady hang, raise and lower the legs without swinging.',
  ),
};

Widget liftThumbnail(BuildContext context, String key, {double size = 44}) {
  final motion = LiftMotion.byKey[key];
  return SizedBox.square(dimension:size,child:motion==null
    ? Icon(CupertinoIcons.sportscourt, size:20, color:P.of(context).ink2)
    : RepaintBoundary(child:CustomPaint(painter:LiftModelPainter(
      motion,LiftView.oblique,const AlwaysStoppedAnimation(.28),P.of(context)))));
}

bool hasLiftGuide(String key) =>
    _cues.containsKey(key) && LiftMotion.byKey.containsKey(key);

Future<void> showLiftGuide(BuildContext context, String key) async {
  final lift = LiftMotion.byKey[key];
  if (lift == null || !hasLiftGuide(key)) return;
  await showHealthSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: sheetMotion(context),
    builder: (_) => _Guide(lift),
  );
}

class _Guide extends StatefulWidget {
  const _Guide(this.initial);
  final LiftMotion initial;

  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> with SingleTickerProviderStateMixin {
  late LiftMotion lift = widget.initial;
  late final clock = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() {});
    });
  static const _trainerKey = 'gym.trainer.v1';
  late LiftTrainer trainer = LiftTrainer.values.firstWhere(
    (t) => t.name == Prefs.getString(_trainerKey, ''),
    orElse: () => LiftTrainer.alex,
  );
  int viewIndex = 0;
  bool concise = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Motion.enabled(context) || ModalRoute.isCurrentOf(context) == false) {
      clock.stop();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  void _play() {
    if (!Motion.enabled(context)) return;
    setState(() {
      if (clock.isAnimating) {
        clock.stop();
      } else {
        clock.duration = motion(context, Motion.slow * 16);
        clock.forward(from: clock.isCompleted ? 0 : clock.value);
      }
    });
  }

  Future<void> _chooseTrainer(bool de, LiftView view) async {
    if (clock.isAnimating) setState(() => clock.stop());
    final frozen = AlwaysStoppedAnimation(clock.value);
    final choice = await showHealthSheet<LiftTrainer>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (c) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  de ? '3D-Trainer auswählen' : 'Choose a 3D trainer',
                  style: F.t2.copyWith(color: p.ink),
                ),
                const SizedBox(height: S.x3),
                Surface(
                  child: Column(
                    children: [
                      for (final option in LiftTrainer.values) ...[
                        if (option.index != 0)
                          Divider(color: p.line, height: 1),
                        Semantics(
                          selected: option == trainer,
                          child: Pressable(
                            key: ValueKey('trainer-${option.name}'),
                            onTap: () => Navigator.pop(c, option),
                            child: Row(
                              children: [
                                CustomPaint(
                                  size: const Size(88, 112),
                                  painter: LiftModelPainter(
                                    lift,
                                    view,
                                    frozen,
                                    p,
                                    trainer: option,
                                  ),
                                ),
                                const SizedBox(width: S.x2),
                                Expanded(
                                  child: Text(
                                    option.label(de),
                                    style: F.head.copyWith(color: p.ink),
                                  ),
                                ),
                                if (trainer == option)
                                  Icon(
                                    CupertinoIcons.check_mark,
                                    color: p.on(C.blue),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                CupertinoButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(de ? 'Abbrechen' : 'Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null || choice == trainer) return;
    Prefs.setString(_trainerKey, choice.name);
    setState(() => trainer = choice);
  }

  Future<void> _choose(String language) async {
    final de = language == 'de';
    final choice = await showHealthSheet<LiftMotion>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (c) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  de ? 'Anleitungen' : 'Exercise guides',
                  style: F.t2.copyWith(color: p.ink),
                ),
                Text(
                  de
                      ? 'Nur zur Ansicht. Dein Training bleibt unverändert.'
                      : 'Preview only. Your workout stays unchanged.',
                  style: F.body.copyWith(color: p.ink2),
                ),
                for (final m in LiftMotion.values)
                  Semantics(
                    selected: lift == m,
                    child: Pressable(
                      key: ValueKey('lift-preview-${m.key}'),
                      onTap: () => Navigator.pop(c, m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: S.x3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                exerciseByKey(m.key)!.labelFor(language),
                                style: F.head.copyWith(color: p.ink),
                              ),
                            ),
                            if (lift == m)
                              Icon(CupertinoIcons.check_mark, color: p.ink),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null || lift == choice) return;
    setState(() {
      clock.reset();
      lift = choice;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final de = language == 'de';
    final l = AppLocalizations.of(context);
    final key = lift.key;
    final name = exerciseByKey(key)!.labelFor(language);
    final areas = musclesForLift(key).map((a) => areaName(a, l)).join(' · ');
    final cues = _cues[key]!;
    final focus = _focus(lift);
    final hold = lift == LiftMotion.plank;
    final angles = LiftView.forLift(lift);
    final view = angles[viewIndex];
    final views = [
      for (final angle in angles)
        switch (angle) {
          LiftView.oblique => de ? 'Schräg' : 'Angle',
          LiftView.side => de ? 'Seite' : 'Side',
          LiftView.front => de ? 'Vorn' : 'Front',
          LiftView.above => de ? 'Oben' : 'Above',
        },
    ];
    final playing = clock.isAnimating;
    final paused = clock.value > 0 && !clock.isCompleted;
    final playLabel = playing
        ? 'Pause'
        : paused
        ? (de ? 'Fortsetzen' : 'Resume')
        : (de ? 'Abspielen' : 'Play');
    bool atPosition(int i) =>
        !playing && (clock.value == i / 4 || i == 0 && clock.isCompleted);
    return SafeArea(
      child: SingleChildScrollView(
        key: ValueKey(lift),
        padding: const EdgeInsets.all(S.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pressable(
              key: const ValueKey('lift-guides'),
              onTap: () => _choose(language),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      de ? 'Anleitungen' : 'Exercise guides',
                      style: F.subhead.copyWith(color: p.on(C.blue)),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_down,
                    color: p.on(C.blue),
                    size: 18,
                  ),
                ],
              ),
            ),
            if (lift != widget.initial)
              Text(
                de
                    ? 'Vorschau · Training unverändert'
                    : 'Preview · Workout unchanged',
                style: F.cap.copyWith(color: p.ink2),
              ),
            Semantics(
              header: true,
              child: Text(name, style: F.t1.copyWith(color: p.ink)),
            ),
            if (areas.isNotEmpty)
              Text(
                '${de ? 'Muskeln' : 'Muscles'} · $areas',
                style: F.subhead.copyWith(color: p.ink2),
              ),
            const SizedBox(height: S.x3),
            DecoratedBox(
              decoration: BoxDecoration(color: p.card2, borderRadius: R.rLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    image: true,
                    label:
                        '${de ? '3D-Modell' : '3D model'} · $name · ${views[viewIndex]}',
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('lift-model'),
                        size: const Size.fromHeight(240),
                        painter: LiftModelPainter(
                          lift,
                          view,
                          clock,
                          p,
                          trainer: trainer,
                        ),
                      ),
                    ),
                  ),
                  if (hold)
                    Padding(
                      padding: const EdgeInsets.only(bottom: S.x3),
                      child: Text(
                        de ? 'Position halten' : 'Hold position',
                        textAlign: TextAlign.center,
                        style: F.subhead.copyWith(color: p.ink),
                      ),
                    )
                  else
                    Wrap(
                      alignment: WrapAlignment.spaceEvenly,
                      children: [
                        if (Motion.enabled(context))
                          Pressable(
                            key: const ValueKey('lift-play'),
                            onTap: _play,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  playing
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  color: p.ink,
                                  size: 16,
                                ),
                                const SizedBox(width: S.x1),
                                Flexible(
                                  child: Text(
                                    playLabel,
                                    style: F.subhead.copyWith(color: p.ink),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final (i, label)
                            in (de
                                    ? ['Start', 'Mitte', 'Ende']
                                    : ['Start', 'Middle', 'End pose'])
                                .indexed)
                          Semantics(
                            selected: atPosition(i),
                            child: Pressable(
                              key: ValueKey('lift-position-$i'),
                              onTap: () => setState(() => clock.value = i / 4),
                              child: Text(
                                label,
                                style: F.cap.copyWith(
                                  color: p.on(C.blue),
                                  fontWeight: atPosition(i)
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  decoration: atPosition(i)
                                      ? TextDecoration.underline
                                      : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: S.x2),
            SubTabs(views, viewIndex, (i) => setState(() => viewIndex = i)),
            Pressable(
              key: const ValueKey('choose-trainer'),
              onTap: () => _chooseTrainer(de, view),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.person_crop_circle,
                    size: 20,
                    color: p.on(C.blue),
                  ),
                  const SizedBox(width: S.x2),
                  Expanded(
                    child: Text(
                      '${de ? "3D-Trainer" : "3D trainer"} · ${trainer.label(de)}',
                      style: F.subhead.copyWith(color: p.ink),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_forward,
                    size: 16,
                    color: p.chevron,
                  ),
                ],
              ),
            ),
            const SizedBox(height: S.x4),
            SubTabs(
              de ? ['Schritte', 'Kurzform'] : ['Steps', 'Quick cue'],
              concise ? 1 : 0,
              (i) => setState(() => concise = i == 1),
            ),
            if (concise) ...[
              const SizedBox(height: S.x3),
              Text(
                de ? focus.$1 : focus.$2,
                style: F.body.copyWith(color: p.ink),
              ),
            ] else
              for (final (label, text) in [
                (de ? 'Ausgangsposition' : 'Set-up', de ? cues.$1 : cues.$3),
                (de ? 'Ausführung' : 'Movement', de ? cues.$2 : cues.$4),
              ]) ...[
                const SizedBox(height: S.x4),
                Text(label, style: F.head.copyWith(color: p.ink)),
                const SizedBox(height: S.x1),
                Text(text, style: F.body.copyWith(color: p.ink)),
              ],
            const SizedBox(height: S.x4),
            Text(
              de
                  ? 'Bleib im schmerzfreien Bewegungsbereich. Lass dir eine ungewohnte Übung vor Ort zeigen.'
                  : 'Stay in a pain-free range. Ask for an in-person demonstration of unfamiliar movements.',
              style: F.subhead.copyWith(color: p.ink2),
            ),
            const SizedBox(height: S.x3),
            BigButton(
              de ? 'Fertig' : 'Done',
              monochrome: true,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
