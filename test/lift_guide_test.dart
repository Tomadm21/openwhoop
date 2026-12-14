import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_plan.dart';
import 'package:openstrap_edge/ui2/activity/lift_guide.dart';
import 'package:openstrap_edge/ui2/activity/strength_agenda.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart' show LoggedSet;

import 'strength_options_test.dart' show mount, tap, keyed, activity;
import 'support/bundled_fonts.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    LiveDraft.begin(activity);
    addTearDown(LiveDraft.clear);
  });
  test('all plan movements and alternatives have exact instructions', () {
    for (final k in {
      ...gymA,
      ...gymB,
      ...gymAlternatives.values,
      for (final e in exerciseLibrary.take(coreExerciseCount)) e.key,
    }) {
      expect(hasLiftGuide(k), isTrue, reason: k);
    }
    expect(hasLiftGuide('custom_bench_press'), isFalse);
  });
  for (final de in [true, false]) {
    testWidgets(
      'technique from the live session and agenda, de=$de',
      (t) async {
        final draft = LiveDraft.current;
        final writes = <List<LoggedSet>>[];
        final done = de ? 'Fertig' : 'Done';
        final heading = de ? 'Ausgangsposition' : 'Set-up';
        await mount(t, writes, lang: de ? 'de' : 'en', scale: de ? 2 : 1);
        await tap(t, keyed('live-exercise-options'));
        await tap(t, keyed('live-lift-guide'));
        expect(find.text(heading), findsOneWidget);
        expect(
          find.textContaining(de ? 'Schulterblätter' : 'shoulder blades'),
          findsOneWidget,
        );
        await tap(t, find.text(done).last);
        expect(LiveDraft.current, same(draft));
        expect(writes, isEmpty);
        final context = t.element(find.byType(LiveStrength));
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(
              body: SafeArea(
                child: SingleChildScrollView(
                  child: StrengthAgenda(
                    targets: {'leg_press': 2},
                    adjusted: {},
                    history: {},
                    loading: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await tap(t, keyed('guide-leg_press'));
        expect(find.text(heading), findsOneWidget);
        expect(find.textContaining(de ? 'Becken' : 'pelvis'), findsWidgets);
        await tap(t, find.text(done).last);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
