import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/lift_guide.dart';
import 'package:openstrap_edge/ui2/activity/lift_model.dart';
import 'package:openstrap_edge/ui2/activity/lift_pose.dart';
import 'package:openstrap_edge/ui2/theme.dart';

import 'support/bundled_fonts.dart';

Finder keyed(String key) => find.byKey(ValueKey(key));
LiftModelPainter model(WidgetTester t) =>
    t.widget<CustomPaint>(keyed('lift-model')).painter! as LiftModelPainter;

Future<void> tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

Future<ValueNotifier<bool>> open(
  WidgetTester t,
  String lang,
  double scale, {
  bool reduce = false,
}) async {
  t.view
    ..physicalSize = const Size(375, 812)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final reduced = ValueNotifier(reduce);
  addTearDown(reduced.dispose);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(
        scale == 1 ? Brightness.light : Brightness.dark,
      ).copyWith(platform: TargetPlatform.iOS),
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: reduced,
        builder: (context, disabled, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: disabled,
          ),
          child: child!,
        ),
      ),
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showLiftGuide(c, 'bench_press'),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
  return reduced;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets('trainer preview preserves the pose and choice across guides', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({'gym.trainer.v1': 'unknown'});
    await Prefs.reload();
    await open(t, 'de', 2, reduce: true);
    expect(model(t).trainer, LiftTrainer.alex);
    await tap(t, keyed('lift-position-2'));
    await tap(t, keyed('choose-trainer'));
    await tap(t, find.text('Abbrechen'));
    expect(model(t).trainer, LiftTrainer.alex);
    await tap(t, keyed('choose-trainer'));
    await tap(t, keyed('trainer-kim'));
    expect(model(t).trainer, LiftTrainer.kim);
    expect(model(t).phase, closeTo(1, .001));
    await tap(t, find.text('Fertig'));
    await Prefs.reload();
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(model(t).trainer, LiftTrainer.kim);
    await tap(t, keyed('choose-trainer'));
    await tap(t, keyed('trainer-sam'));
    expect(model(t).trainer, LiftTrainer.sam);
    expect(t.takeException(), isNull);
  });

  test('only exact core keys have models and cues', () {
    expect(
      LiftMotion.byKey.keys,
      unorderedEquals(
        exerciseLibrary.take(coreExerciseCount).map((e) => e.key),
      ),
    );
    for (final m in LiftMotion.values) {
      expect(hasLiftGuide(m.key), isTrue);
      expect(hasLiftGuide('custom_${m.key}'), isFalse);
    }
    expect(hasLiftGuide(exerciseLibrary[coreExerciseCount].key), isFalse);
  });

  test('each model paints opaque geometry in all three views', () async {
    for (final m in LiftMotion.values) {
      for (final view in LiftView.forLift(m)) {
        final recorder = ui.PictureRecorder();
        final painter = LiftModelPainter(
          m,
          view,
          const AlwaysStoppedAnimation(.25),
          const P(false),
        );
        painter.paint(Canvas(recorder), const Size(176, 120));
        final picture = recorder.endRecording();
        final image = await picture.toImage(176, 120);
        picture.dispose();
        final rgba = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        var solid = 0;
        for (var i = 3; i < rgba.length; i += 4) {
          if (rgba[i] > 200) solid++;
        }
        expect(solid, greaterThan(100), reason: '${m.key} $view');
      }
    }
  });

  for (final lang in ['de', 'en']) {
    final de = lang == 'de';
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'exact guide, views, quick cue and static hold $lang $scale',
        (t) async {
          await open(t, lang, scale, reduce: true);
          expect(model(t).lift, LiftMotion.bench);
          expect(
            find.textContaining(de ? 'Muskeln · Brust' : 'Muscles · Chest'),
            findsOneWidget,
          );
          expect(keyed('lift-play'), findsNothing);
          await tap(t, keyed('lift-position-2'));
          expect(model(t).phase, closeTo(1, .001));
          await tap(t, find.text(de ? 'Seite' : 'Side'));
          expect(model(t).view, LiftView.side);
          expect(model(t).phase, closeTo(1, .001));
          await tap(t, find.text(de ? 'Kurzform' : 'Quick cue'));
          expect(
            find.textContaining(
              de ? 'Schultern auf der Bank' : 'Keep shoulders',
            ),
            findsOneWidget,
          );
          expect(find.text(de ? 'Ausgangsposition' : 'Set-up'), findsNothing);
          await tap(t, find.text(de ? 'Schritte' : 'Steps'));
          expect(find.text(de ? 'Ausgangsposition' : 'Set-up'), findsOneWidget);
          await tap(t, keyed('lift-guides'));
          await tap(t, keyed('lift-preview-plank'));
          expect(model(t).lift, LiftMotion.plank);
          expect(model(t).phase, 0);
          expect(
            find.text(de ? 'Position halten' : 'Hold position'),
            findsOneWidget,
          );
          expect(
            find.textContaining(de ? 'Schulterblätter' : 'shoulder blades'),
            findsNothing,
          );
          expect(keyed('lift-position-2'), findsNothing);
          await tap(t, find.text(de ? 'Fertig' : 'Done'));
          expect(keyed('lift-model'), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('pause freezes the pose and Reduce Motion interrupts playback', (
    t,
  ) async {
    final reduced = await open(t, 'en', 1);
    Future<void> toggle() async {
      await t.tap(keyed('lift-play').hitTestable());
      await t.pump();
    }

    await toggle();
    await t.pump(const Duration(milliseconds: 925));
    await toggle();
    final paused = model(t).phase;
    expect(paused, inExclusiveRange(.01, .99));
    expect(find.text('Resume'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(model(t).phase, paused);
    await toggle();
    await t.pump(const Duration(milliseconds: 430));
    expect(model(t).phase, greaterThan(paused));
    reduced.value = true;
    await t.pump();
    final still = model(t).phase;
    expect(keyed('lift-play'), findsNothing);
    await t.pump(const Duration(seconds: 1));
    expect(model(t).phase, still);
    await tap(t, keyed('lift-position-0'));
    expect(model(t).phase, 0);
    reduced.value = false;
    await t.pumpAndSettle();
    await toggle();
    await t.pumpAndSettle();
    expect(model(t).phase, 0);
    expect(find.text('Play'), findsOneWidget);
    await tap(t, find.text('Done'));
    expect(t.takeException(), isNull);
  });
}
