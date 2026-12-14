import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/wellness_screen.dart';
import 'package:openstrap_edge/ui2/screens/whoop_stress.dart';
import 'package:openstrap_edge/ui2/screens/whoop_stress_log.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

class _Repo extends GuideFakeRepo {
  @override
  Future<Map<String, dynamic>> getDayStress(String date) async => {
    'stress': {'score': 73},
  };
  @override
  Future<Map<String, dynamic>> getDayHeart(String date) async => {};
  @override
  Future<List<JournalFieldSpec>> getJournalFields() async => [];
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f.hitTestable());
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('whoop_stress_screen_test.db');
    final db = await LocalDb.instance;
    for (final (field, value) in [('performance', 81), ('effPct', 101)]) {
      await db.insert('whoop_context', {
        'field': field,
        'date': todayLabel(),
        'value': value,
      });
    }
  });
  tearDownAll(LocalDb.close);

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Wellness → manual WHOOP point, filters, independent export at $scale',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          home: const WellnessScreen(),
          repo: _Repo(),
          locale: const Locale('de'),
          textScale: scale,
          size: const Size(375, 812),
        );
        try {
          await Prefs.reload();
          final link = find.text('WHOOP-Stress · 0–3');
          await t.scrollUntilVisible(
            link,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await _tap(t, link);
          expect(find.byType(WhoopStressScreen), findsOneWidget);
          expect(
            find.text('Keine Einträge für diese Auswahl.'),
            findsOneWidget,
          );
          final previous = find.byKey(const ValueKey('stress-previous-day'));
          final next = find.byKey(const ValueKey('stress-next-day'));
          expect(t.widget<IconButton>(next).onPressed, isNull);
          final draft = StressDay.parse(
            dayLabelBefore(todayLabel(), 1)!,
            '12:00;0.4;sleep;10;low\n13:00;2;rest;20;high\n14:00;1.4;;10',
            '',
          );
          expect(await WhoopStressLog.load().save(draft), isTrue);
          await _tap(t, previous);
          double share(String band) => t
              .widget<FractionallySizedBox>(
                find.byKey(ValueKey('stress-duration-$band')),
              )
              .widthFactor!;
          expect(share('low'), .25);
          expect(share('high'), .5);
          expect(share('null'), .25);
          await _tap(t, find.text('Schlaf'));
          expect(share('low'), 1);
          await _tap(t, find.text('Ganzer Tag'));
          await _tap(t, next);
          await _tap(t, find.text('WHOOP-Werte eintragen oder ändern'));
          final inputs = find.byType(EditableText);
          await t.enterText(inputs.first, '4,5');
          await t.enterText(inputs.last, '00:00;3.1');
          await _tap(t, find.text('Speichern'));
          expect(find.textContaining('Zeile 1 prüfen'), findsOneWidget);
          expect(
            WhoopStressLog.load().read(todayLabel()).highSleepPercent,
            isNull,
          );
          await t.enterText(inputs.last, '00:00;0,35;sleep;;low');
          await _tap(t, find.text('Speichern'));
          expect(find.text('00:00 · 0,35'), findsOneWidget);
          expect(find.textContaining('Abgedeckt · —'), findsOneWidget);
          expect(find.text('Auswahl · 1 Wert'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('stress-duration-low')),
            findsNothing,
          );
          await _tap(t, find.text('1 h'));
          expect(find.text('01:00'), findsOneWidget);
          await _tap(t, find.text('Aktivität'));
          expect(
            find.text('Keine Einträge für diese Auswahl.'),
            findsOneWidget,
          );
          await _tap(t, find.text('Schlaf'));
          expect(find.text('00:00 · 0,35'), findsOneWidget);
          await t.scrollUntilVisible(
            find.textContaining('Nacht bis '),
            280,
            scrollable: find.byType(Scrollable).first,
          );
          await settleLiveGuide(t);
          expect(find.text('4,5 %'), findsOneWidget);
          expect(find.text('Schlafleistung · 81 %'), findsOneWidget);
          expect(find.text('Effizienz · —'), findsOneWidget);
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
