import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'support/app_state_workout_harness.dart' show PlatformSpies;
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('parallel_workout_ui_test.db');
  });
  tearDownAll(LocalDb.close);
  for (final (language, scale) in [('de', 2.0), ('en', 1.0), ('de', 1.0), ('en', 2.0)]) {
    testWidgets(
      'mini player pauses and restores a workout $language $scale',
      (t) async {
        final spies = PlatformSpies();
        addTearDown(spies.dispose);
        LiveDraft.clearAll();
        final app = await pumpLiveGuideApp(
          t,
          locale: Locale(language),
          textScale: scale,
          size: const Size(375, 812),
        );
        try {
          await Prefs.reload();
          final id = 'swim-$language';
          app.state.startWorkout(workoutId: id, type: 'swimming');
          LiveDraft.begin(activityByName('swimming')!).put('lap_at', [12]);
          await settleLiveGuide(t);
          Future<void> tap(Finder f) async {
            await Scrollable.ensureVisible(t.element(f), alignment: .5);
            await settleLiveGuide(t, frames: 4);
            await t.tap(f.hitTestable());
            await settleLiveGuide(t, frames: 12);
          }

          await tap(find.byKey(const ValueKey('switch-workout')));
          await tap(find.byKey(const ValueKey('park-workout')));
          expect(app.state.activeWorkout, isNull);
          expect(LiveDraft.parked.keys, [id]);
          await tap(
            find.text(
              language == 'de'
                  ? 'Pausierte Einheiten (1)'
                  : 'Paused workouts (1)',
            ),
          );
          await tap(find.byKey(ValueKey('resume-workout-$id')));
          expect(app.state.activeWorkout?.workoutId, id);
          expect(LiveDraft.parked, isEmpty);
          expect(LiveDraft.current?.data['lap_at'], [12]);
          expect(LiveDraft.current?.pausedAt, isNull);
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox());
          app.dispose();
          LiveDraft.clearAll();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
