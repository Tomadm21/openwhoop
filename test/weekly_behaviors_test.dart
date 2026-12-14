import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/weekly_data.dart';
import 'package:openstrap_edge/ui2/screens/weekly_goals.dart';
import 'package:openstrap_edge/ui2/screens/weekly_overview.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

class _Repo extends GuideFakeRepo {
  bool failRead = false, failWrite = false;
  final entries = <String, Map<String, dynamic>>{};

  @override
  Future<List<Map<String, dynamic>>> getJournal({String range = '30d'}) async {
    if (failRead) throw StateError('unavailable');
    return entries.values.toList();
  }

  @override
  Future<void> postJournal(String date, List<String> tags, String note) async {
    if (failWrite) throw StateError('unavailable');
    entries[date] = {'date': date, 'tags': tags, 'note': note};
  }

  @override
  Future<Map<String, dynamic>> getDayStrain(String date) async => {
    ...await super.getDayStrain(date),
    'served_date': date,
    'steps': 8100,
  };

  @override
  Future<Map<String, dynamic>> getToday() async => {
    ...await super.getToday(),
    'step_goal': 9500,
  };
}

Finder _key(String name) => find.byKey(ValueKey(name));

Future<void> _tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await settleLiveGuide(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('weekly_behaviors_test.db');
  });
  tearDownAll(LocalDb.close);

  for (final de in [true, false]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '${de ? "DE" : "EN"} ${scale}x edit habits, patch only selected tag and review recorded goals',
        (t) async {
          final now = DateTime.now();
          final last = weekDates(now, previous: true);
          final monday = dayLabelOf(last.first);
          final today = dayLabelOf(now);
          final repo = _Repo();
          await repo.postJournal(monday, ['Read', 'Read'], 'Monday');
          await repo.postJournal(today, ['social'], 'Keep me');
          final app = await pumpLiveGuideApp(
            t,
            repo: repo,
            locale: Locale(de ? 'de' : 'en'),
            textScale: scale,
            size: const Size(375, 812),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => openWeeklyOverview(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          );
          try {
            await Prefs.reload();
            final missing = await readWeeklyData(
              app.state,
              now,
              previous: true,
            );
            expect(missing.stepGoal, isNull);
            expect(missing.proteinGoal, isNull);
            expect(missing.waterGoal, isNull);
            expect(missing.targets, isEmpty);
            expect(
              await WeekGoalHistory.observe(last.first, (
                steps: 8000,
                water: 2200.0,
                protein: 120.0,
                automatic: false,
                strength: 5,
                low: 250,
                high: null,
              )),
              isTrue,
            );
            expect(await Prefs.setIntAcked('week.zone13', 90), isTrue);
            expect(
              await BehaviorPlan.load()!.save(last.first, tag: 'Read', days: 2),
              isTrue,
            );
            await t.tap(find.text('Open'));
            await settleLiveGuide(t, frames: 18);
            expect(WeekGoalHistory.load()![today]?.steps, 9500);
            expect(WeekGoalHistory.load()![today]?.low, 90);
            expect(find.text('0 / 2 ${de ? "Tage" : "days"}'), findsOneWidget);
            final add = _key('behavior-add');
            final save = _key('behavior-save');
            final name = find.descendant(
              of: _key('behavior-name'),
              matching: find.byType(EditableText),
            );
            await _tap(t, add);
            expect(t.widget<BigButton>(save).onTap, isNull);
            await t.enterText(name, 'read');
            await t.pump();
            expect(t.widget<BigButton>(save).onTap, isNull);
            await t.enterText(name, 'Bouldern');
            await t.pump();
            await _tap(t, _key('behavior-days-4'));
            expect(find.textContaining('Bouldern · 4×'), findsOneWidget);
            expect(BehaviorPlan.load()!.on(today), {'Read': 2});
            await _tap(t, save);
            expect(BehaviorPlan.load()!.on(today), {'Read': 2, 'Bouldern': 4});
            final mark = _key('behavior-log-Bouldern');
            repo.failWrite = true;
            await _tap(t, mark);
            expect(
              find.text(
                de
                    ? 'Journal konnte nicht gespeichert werden.'
                    : 'Could not save journal.',
              ),
              findsOneWidget,
            );
            expect(repo.entries[today]!['tags'], ['social']);
            repo.failWrite = false;
            await _tap(t, mark);
            expect(repo.entries[today]!['tags'], ['social', 'Bouldern']);
            expect(repo.entries[today]!['note'], 'Keep me');
            expect(find.text('1 / 4 ${de ? "Tage" : "days"}'), findsOneWidget);
            await _tap(t, mark);
            expect(repo.entries[today]!['tags'], ['social']);
            await _tap(t, mark);
            await _tap(t, _key('behavior-edit-Read'));
            await _tap(t, _key('behavior-days-6'));
            await _tap(t, save);
            expect(BehaviorPlan.load()!.on(today)['Read'], 6);
            await _tap(t, _key('behavior-edit-Bouldern'));
            await _tap(t, _key('behavior-remove'));
            await _tap(t, find.text(de ? 'Abbrechen' : 'Cancel'));
            expect(BehaviorPlan.load()!.on(today)['Bouldern'], 4);
            await _tap(t, _key('behavior-edit-Bouldern'));
            await _tap(t, _key('behavior-remove'));
            await _tap(t, save);
            expect(mark, findsNothing);
            expect(repo.entries[today]!['tags'], contains('Bouldern'));
            await _tap(t, find.text(de ? 'Vorwoche' : 'Last week'));
            await settleLiveGuide(t);
            expect(add, findsNothing);
            expect(_key('behavior-edit-Read'), findsNothing);
            expect(_key('behavior-log-Read'), findsNothing);
            expect(find.text('1 / 2 ${de ? "Tage" : "days"}'), findsOneWidget);
            expect(find.text('987 / 250 min'), findsOneWidget);
            expect(find.text('0 / 5'), findsOneWidget);
            expect(
              find.textContaining(de ? '1 / 1× erreicht' : '1 / 1 hits'),
              findsOneWidget,
            );
            await _tap(t, _key('week-day-0'));
            expect(
              find.text(de ? 'Tagesziel · 8.000' : 'Daily goal · 8,000'),
              findsOneWidget,
            );
            await _tap(t, _key('week-day-1'));
            expect(
              find.textContaining(de ? 'Tagesziel ·' : 'Daily goal ·'),
              findsNothing,
            );
            expect(WeekGoalHistory.load()!.keys, [monday, today]);
            repo.failRead = true;
            await _tap(t, find.text(de ? 'Diese Woche' : 'This week'));
            await settleLiveGuide(t);
            expect(find.text('— / 6 ${de ? "Tage" : "days"}'), findsOneWidget);
            expect(_key('behavior-log-Read'), findsNothing);
            repo.failRead = false;
            await _tap(t, _key('behavior-retry'));
            expect(_key('behavior-log-Read'), findsOneWidget);
            expect(t.takeException(), isNull);
          } finally {
            await t.pumpWidget(const SizedBox());
            app.dispose();
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }
  }
}
