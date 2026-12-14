import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/exercise_picker.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/ui2/activity/personal_lifts.dart';
import 'package:openstrap_edge/ui2/activity/saved_workouts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/data/db.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.dragUntilVisible(
      f,
      find.byType(ListView),
      const Offset(0, -240),
      maxIteration: 18,
    );
    await t.pumpAndSettle();
  }
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('personal_lifts_test.db');
  });
  tearDownAll(LocalDb.close);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  Future<String?> add() => PersonalLift.add(
    name: 'Proberudern',
    main: MuscleArea.back,
    helpers: {MuscleArea.biceps},
    equipment: 'Kabelzug',
    bodyweight: false,
    oneSide: true,
    multiJoint: true,
  );

  test(
    'archived movements retain labels, volume credit, device and template references',
    () async {
      final id = (await add())!;
      expect(await add(), isNull);
      expect(await WorkoutLibrary.read()!.save('A', {id: 4}), isTrue);
      final original = PersonalLift.read()![id]!;
      expect(original.oneSide && original.multiJoint, isTrue);
      expect(await original.toggleArchive(), isTrue);
      await Prefs.reload();
      expect(await original.toggleArchive(), isFalse);
      expect(PersonalLift.read()![id]!.archived, isTrue);
      expect(exerciseByKey(id)!.label, 'Proberudern');
      expect(exerciseByKey(id)!.equipment, ['Kabelzug']);
      expect(muscleSetCredits(id), {
        MuscleArea.back: 1.0,
        MuscleArea.biceps: .5,
      });
      expect(WorkoutLibrary.read()!.entries.single.available, isTrue);
      expect(await PersonalLift.read()![id]!.toggleArchive(), isTrue);
      expect(PersonalLift.read()![id]!.archived, isFalse);
    },
  );

  test(
    'unknown data remains intact and cannot replace a catalogue movement',
    () async {
      const raw = '[{"id":"leg_press"}]';
      Prefs.setString('gym.personal_lifts.v1', raw);
      expect(await add(), isNull);
      expect(Prefs.getString('gym.personal_lifts.v1', ''), raw);
      expect(exerciseByKey('leg_press')!.labelFor('de'), 'Beinpresse');
    },
  );

  testWidgets(
    'DE 2x creates a custom lift from the picker and searches by equipment',
    (t) async {
      String? selected;
      final app = await pumpLiveGuideApp(
        t,
        locale: const Locale('de'),
        textScale: 2,
        size: const Size(375, 812),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async {
                selected = await showExercisePicker(
                  c,
                  mode: ExercisePickMode.add,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      Finder key(String k) => find.byKey(ValueKey(k));
      try {
        await tap(t, find.text('Open'));
        await tap(t, key('personal-exercises'));
        await t.enterText(key('lift-name'), 'Rudern im Sitzen');
        await t.enterText(key('lift-device'), 'Zugturm 7');
        await tap(t, key('lift-main-back'));
        await tap(t, key('lift-helper-biceps'));
        expect(PersonalLift.read(), isEmpty);
        await tap(t, key('lift-save'));
        expect(selected, startsWith(PersonalLift.prefix));
        final id = selected!;
        expect(exerciseByKey(id)!.label, 'Rudern im Sitzen');
        await tap(t, find.text('Open'));
        await t.enterText(find.byType(TextField), 'Zugturm 7');
        await t.pumpAndSettle();
        await tap(t, find.text('Rudern im Sitzen'));
        expect(selected, id);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
