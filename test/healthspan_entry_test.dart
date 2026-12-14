import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/healthspan_entry.dart';
import 'package:openstrap_edge/data/local_repository_impl.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/ui2/screens/healthspan_entry.dart';
import 'package:openstrap_edge/ui2/screens/health_history.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('healthspan_entry_test.db');
  });
  tearDownAll(LocalDb.close);
  final repo = LocalRepositoryImpl(getProfileMap: () => null);
  test('signed pace, separate values and conflicting edits', () async {
    expect(ReferenceField.age.parse('0'), isNull);
    expect(ReferenceField.lean.parse('NaN'), isNull);
    expect(ReferenceField.pace.parse('−0,21'), -.21);
    final day = dayLabelBefore(todayLabel(), 7)!;
    await LocalDb.putJournalMetrics(day, {
      'water_ml': const JournalMetricValue(250),
    });
    await saveReferenceValues(repo, day, {}, {
      ReferenceField.age: 35.5,
      ReferenceField.pace: -.21,
    });
    final before = await repo.getJournalMetrics(day);
    expect(before['water_ml']?.value, 250);
    expect(ReferenceField.pace.read(before), -.21);
    expect(
      (await repo.getChart(ReferenceField.pace.key))['points'].single['v'],
      -.21,
    );
    await expectLater(
      saveReferenceValues(repo, day, {}, {ReferenceField.age: 20}),
      throwsStateError,
    );
    await saveReferenceValues(repo, day, before, {ReferenceField.pace: null});
    expect((await repo.getChart(ReferenceField.pace.key))['points'], isEmpty);
    expect(ReferenceField.age.read(await repo.getJournalMetrics(day)), 35.5);
    expect((await repo.getJournalInsights())['numeric_insights'], isEmpty);
  });
  for (final (de, scale) in [(true, 2.0), (false, 1.0)]) {
    testWidgets(
      'health history to entry, save and trend $de $scale',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          locale: Locale(de ? 'de' : 'en'),
          textScale: scale,
          size: const Size(375, 812),
          repo: repo,
          home: Scaffold(
            body: Builder(
              builder: (c) => CupertinoButton(
                onPressed: () => showHealthHistory(c),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        Future<void> tap(Finder f) async {
          await Scrollable.ensureVisible(t.element(f), alignment: .5);
          await settleLiveGuide(t);
          await t.tap(f.hitTestable());
          await settleLiveGuide(t);
        }

        try {
          await t.runAsync(() async {
            final last = dayLabelBefore(todayLabel(), 7)!;
            final values = await repo.getJournalMetrics(last);
            await saveReferenceValues(repo, last, values, {
              ReferenceField.age: 35.5,
            });
          });
          await tap(find.text('Open'));
          await tap(find.byKey(const ValueKey('reference-readings')));
          expect(find.byType(HealthspanEntry), findsOneWidget);
          final age = find.byKey(ValueKey(ReferenceField.age.key));
          if (age.evaluate().isEmpty) {
            await t.scrollUntilVisible(
              age,
              200,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await Scrollable.ensureVisible(t.element(age), alignment: .5);
          await settleLiveGuide(t);
          await t.enterText(age, de ? '34,5' : '34.2');
          await t.pump();
          final save = find.byKey(const ValueKey('reference-save'));
          await tap(save);
          await settleLiveGuide(t, frames: 18);
          expect(find.text(de ? 'Gespeichert' : 'Saved'), findsOneWidget);
          expect(find.textContaining(de ? '-1,00' : '-1.30'), findsOneWidget);
          await tap(find.text(de ? 'Verlauf ansehen' : 'View trend').first);
          expect(find.byKey(const ValueKey('compare-first')), findsOneWidget);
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
