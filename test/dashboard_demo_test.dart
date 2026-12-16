import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/onboarding/demo.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('Offline dashboard tour in $locale', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DashboardDemo(),
        ),
      );
      await tester.pumpAndSettle();
      final language = locale.languageCode == 'de' ? 'de' : 'en';
      for (final screen in ['today', 'activity', 'nutrition', 'statistics']) {
        final image = find.image(
          AssetImage('docs/brand/dashboard/$language-$screen.png'),
        );
        expect(image, findsOneWidget);
        if (screen != 'statistics') {
          await tester.drag(find.byType(TabBarView), const Offset(-650, 0));
          await tester.pumpAndSettle();
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
