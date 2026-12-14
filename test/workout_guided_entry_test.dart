import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/setup.dart';
import 'package:openstrap_edge/ui2/activity/strength_agenda.dart';
import 'package:openstrap_edge/ui2/screens/workout_screen.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Flutter tests substitute Ahem for the iOS system face. Exercise the
    // layout with the app's bundled proportional font.
    final font = FontLoader(F.head.fontFamily!)
      ..addFont(rootBundle.load('assets/fonts/Manrope/Manrope-600.ttf'));
    await font.load();
    await r2OpenDb('workout_guided_entry_test.db');
  });
  tearDownAll(LocalDb.close);
  testWidgets(
    'German iPhone offers the guided workout first, even in free training mode',
    (t) async {
      final app = await pumpLiveGuideApp(
        t,
        home: const Scaffold(body: WorkoutScreen()),
        locale: const Locale('de'),
        size: const Size(375, 812),
        textScale: 1.3,
      );
      try {
        Prefs.setBool('gym.guided', false);
        final l = AppLocalizations.of(t.element(find.byType(WorkoutScreen)))!;
        final plan = find.text(l.growthPlan).hitTestable();
        final picker = find.text(l.workoutStartSessionLabel);
        expect(plan, findsOneWidget);
        // Calendar and cycle preview precede the shortcuts at large text.
        // Verify both order and actual reachability after scrolling.
        if (picker.evaluate().isEmpty) {
          await t.scrollUntilVisible(
            picker,
            150,
            scrollable: find.bySubtype<Scrollable>().first,
          );
        }
        expect(
          t.getTopLeft(find.text(l.growthPlan)).dy,
          lessThan(t.getTopLeft(picker).dy),
        );
        await Scrollable.ensureVisible(t.element(picker), alignment: .5);
        await settleLiveGuide(t);
        expect(picker.hitTestable(), findsOneWidget);
        await Scrollable.ensureVisible(
          t.element(find.text(l.growthPlan)),
          alignment: .5,
        );
        await settleLiveGuide(t);
        await t.tap(plan);
        await settleLiveGuide(t, frames: 14);
        expect(
          t.widget<ActivitySetup>(find.byType(ActivitySetup)).openGuided,
          isTrue,
        );
        expect(find.byType(StrengthAgenda), findsOneWidget);
        const name = 'Langhantelrudern';
        final paragraph = t.renderObject<RenderParagraph>(find.text(name));
        expect(
          paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: name.length),
          ),
          hasLength(1),
        );
        expect(find.text(l.strengthStart).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        app.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
