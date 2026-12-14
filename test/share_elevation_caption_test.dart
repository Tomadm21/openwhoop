// The poster's elevation caption is built in the user's units, so an imperial
// "+394 ft elevation" has to be translated just like the metric one.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/share.dart'
    show localizedExportCaption, shareStats;
import 'package:openstrap_edge/ui2/activity/poster.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';

void main() {
  testWidgets('both elevation units are translated', (tester) async {
    final r = ActivityResult(
      allActivities.first,
      start: DateTime(2026, 5, 20, 7, 15),
      duration: const Duration(minutes: 45),
    );
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(localizedExportCaption(ctx, r, '+120 m elevation'), '+120 м высоты');
    expect(
      localizedExportCaption(ctx, r, '+394 ft elevation'),
      '+394 фт высоты',
    );
  });
  testWidgets(
    'German posters print grouped loads and label a duration headline',
    (tester) async {
      final start = DateTime(2026, 8, 10);
      Future<void> poster(ActivityResult r) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: Center(child: PosterCard(r))),
          ),
        );
        await tester.pumpAndSettle();
      }

      await poster(
        ActivityResult(
          activityByName('Weight training')!,
          start: start,
          duration: const Duration(minutes: 30),
          strength: StrengthLog([
            LoggedSet('squat', 40, loadKg: 90, at: start),
          ]),
        ),
      );
      expect(find.text('3.600'), findsOneWidget);
      await poster(
        ActivityResult(
          activityByName('Yoga')!,
          start: start,
          duration: const Duration(minutes: 40),
        ),
      );
      expect(find.text('Dauer'), findsOneWidget);
      expect(find.text('40:00'), findsOneWidget);
    },
  );

  test(
    'pool pace uses recorded lengths and abstains for incomplete splits',
    () {
      ActivityResult swim(List<int> splits) => ActivityResult(
        activityByName('Swimming')!,
        start: DateTime(2026, 8, 10),
        duration: const Duration(minutes: 30),
        poolLengthM: 25,
        lapSecs: splits,
      );
      expect(shareStats(swim([45, 55])), contains(('Pace', '0:50 /25 m')));
      expect(shareStats(swim([45, 55])), contains(('Lap time sum', '01:40')));
      for (final splits in [
        <int>[],
        [45, 0],
        [45, -1],
        [1000, 1000],
      ]) {
        final stats = shareStats(swim(splits));
        expect(
          stats.where((s) => s.$1 == 'Pace' || s.$1 == 'Lap time sum'),
          isEmpty,
        );
      }
    },
  );
}
