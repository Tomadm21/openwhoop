import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/live_set_table.dart';
import 'package:openstrap_edge/ui2/activity/strength_lift_label.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    addTearDown(LiveDraft.clear);
  });
  Finder keyed(String key) => find.byKey(ValueKey(key));

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'DE set entry and exercise list at ${scale}x in $brightness',
        (t) async {
          t.view
            ..physicalSize = Size(scale == 1 ? 390 : 320, 844)
            ..devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final writes = <List<LoggedSet>>[];
          final activity = activityByName('weight_training')!;
          final previous = LoggedSet(
            'bench_press',
            10,
            loadKg: 50,
            rpe: 9,
            at: DateTime(2026, 12, 1),
          );
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(brightness),
              locale: const Locale('de'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: LiveStrength(
                activity,
                gymPlan: const ['bench_press', 'leg_press'],
                gymSets: 3,
                history: {
                  'bench_press': SetHistory(
                    previous: previous,
                    completed: [previous],
                  ),
                },
                onSets: writes.add,
              ),
            ),
          );
          await t.pumpAndSettle();
          final table = find.byType(LiveSetTable);
          final panel = keyed('strength-stepper-panel');
          final entry = t.widget<LiveSetTable>(table);
          expect(entry.confirmed, isEmpty);
          expect(keyed('planned-set-2'), findsOneWidget);
          if (scale == 1) {
            expect(
              t.getBottomLeft(table).dy,
              lessThanOrEqualTo(t.getTopLeft(panel).dy),
            );
            expect(keyed('strength-position'), findsOneWidget);
            expect(find.text('1/2'), findsOneWidget);
            await t.pump(const Duration(seconds: 1));
            expect(t.widget<LiveSetTable>(table), same(entry));
          } else {
            expect(
              t.getBottomLeft(panel).dy,
              lessThanOrEqualTo(t.getTopLeft(table).dy),
            );
          }
          final increment = find.bySemanticsLabel('WIEDERHOLUNGEN erhöhen');
          await Scrollable.ensureVisible(t.element(increment), alignment: .5);
          await t.pumpAndSettle();
          expect(t.getSize(increment).shortestSide, greaterThanOrEqualTo(44));
          await t.tap(increment.hitTestable());
          await t.pumpAndSettle();
          expect(
            t.widget<LiveSetTable>(table).draft!.reps,
            entry.draft!.reps + 1,
          );
          await t.tap(keyed('live-exercise-list').hitTestable());
          await t.pumpAndSettle();
          final leg = keyed('jump-leg_press');
          await Scrollable.ensureVisible(t.element(leg), alignment: .5);
          await t.pumpAndSettle();
          await t.tap(leg.hitTestable());
          await t.pumpAndSettle();
          expect(find.text('Beinpresse'), findsOneWidget);
          expect(t.widget<LiveSetTable>(table).confirmed, isEmpty);
          expect(writes, isEmpty);
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  test('unmapped lifts have no guessed primary muscle', () {
    expect(primaryLiftLabel('unknown_bench_press', null), isNull);
    expect(primaryLiftLabel('bench_press', null), 'Chest');
  });
}
