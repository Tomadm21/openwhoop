import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  String language = 'de',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: const ValueKey('count-card'),
                child: SizedBox(width: 320, child: Surface(child: child)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Both families the card draws with: the count and the caption.
    for (final family in {F.n24.fontFamily!, F.cap.fontFamily!}) {
      final loader = FontLoader(family);
      for (final weight in [400, 700]) {
        loader.addFont(
          rootBundle.load('assets/fonts/Manrope/Manrope-$weight.ttf'),
        );
      }
      await loader.load();
    }
  });

  for (final (key, have, total) in [
    ('consistency', 18, 24),
    ('consistency_none', 0, 7),
    ('consistency_full', 7, 7),
  ]) {
    testWidgets('$key shows recorded nights and announces the count once', (
      tester,
    ) async {
      await _show(tester, galleryCases()[key]!);
      final count = '$have von $total Nächten';
      const caption = 'Schlaf vollständig aufgezeichnet';
      expect(find.text(count), findsOneWidget);
      expect(find.text(caption), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(Consistency)).label,
        '$count. $caption',
      );
      expect(find.bySemanticsLabel(caption), findsNothing);
      final segments = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(Consistency),
          matching: find.byType(Container),
        ),
      );
      final p = P.of(tester.element(find.byType(Consistency)));
      expect(
        segments.map((segment) => (segment.decoration as BoxDecoration).color),
        [
          for (var i = 0; i < total; i++)
            i < have ? p.on(C.domHealth) : p.track,
        ],
      );
      await expectLater(
        find.byKey(const ValueKey('count-card')),
        matchesGoldenFile('goldens/consistency/$key.png'),
      );
    });
  }

  testWidgets('counts use the unit, inflection and word order of the locale', (
    tester,
  ) async {
    for (final (language, unit, have, total, expected) in [
      ('de', ConsistencyUnit.days, 1, 1, '1 von 1 Tag'),
      ('de', ConsistencyUnit.days, 18, 24, '18 von 24 Tagen'),
      ('de', ConsistencyUnit.nights, 0, 1, '0 von 1 Nacht'),
      ('de', ConsistencyUnit.doses, 1, 1, '1 von 1 Dosis'),
      ('de', ConsistencyUnit.doses, 10, 14, '10 von 14 Dosen'),
      ('de', ConsistencyUnit.dataTypes, 3, 12, '3 von 12 Datenarten'),
      ('en', ConsistencyUnit.dataTypes, 1, 1, '1 of 1 data type'),
      ('fr', ConsistencyUnit.dataTypes, 2, 12, '2 types de données sur 12'),
      ('hi', ConsistencyUnit.dataTypes, 2, 12, '12 में से 2 डेटा प्रकार'),
    ]) {
      await _show(
        tester,
        Consistency(have, total, 'A', C.blue, unit: unit),
        language: language,
      );
      expect(find.text(expected), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(Consistency)).label,
        '$expected. A',
      );
    }
  });
}
