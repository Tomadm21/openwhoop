import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/ui2/activity/setup.dart';
import 'package:openstrap_edge/ui2/activity/soreness_sheet.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Soreness sheet restores the visible agenda button after cancel and save', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(402, 874);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    await Prefs.ensureLoaded();

    final scores = <MuscleArea, int>{};
    final host = ActivityHost(
      loadReview: () async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return GrowthReview(
          lifts: const {},
          energy: const NutrientMean(null, 0, 0),
          protein: const NutrientMean(null, 0, 0),
          soreness: MuscleSoreness(scores: Map.of(scores)),
        );
      },
      saveSoreness: (_, changes) async {
        for (final entry in changes.entries) {
          if (entry.value == null) {
            scores.remove(entry.key);
          } else {
            scores[entry.key] = entry.value!;
          }
        }
      },
    );
    final focusTargets = <int>[];
    t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (message) async {
      if (message is Map && message['type'] == 'focus') {
        focusTargets.add(message['nodeId'] as int);
      }
      return null;
    });
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light).copyWith(platform: TargetPlatform.iOS),
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: ActivitySetup(activityByName('weight_training')!, openGuided: true, host: host),
    ));
    await t.pumpAndSettle();
    final title = find.text('Muskelkater heute');
    await t.ensureVisible(title);
    await t.pumpAndSettle();
    for (final action in ['Speichern', 'Abbrechen']) {
      await t.tap(title.hitTestable());
      await t.pumpAndSettle();
      final chest = find.descendant(of: find.byType(SorenessSheet), matching: find.text('Brust'));
      await Scrollable.ensureVisible(t.element(chest), alignment: .5);
      await t.pumpAndSettle();
      t.semantics.tap(find.semantics.byPredicate((node) => node.label == 'Brust'));
      await t.pumpAndSettle();
      final score = find.widgetWithText(ChoiceChip, action == 'Speichern' ? '7 / 10' : '3 / 10');
      await Scrollable.ensureVisible(t.element(score), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(score.hitTestable());
      await t.pumpAndSettle();
      focusTargets.clear();
      await t.tap(find.text(action).hitTestable());
      await t.pumpAndSettle();
      final button = t.getSemantics(find.bySemanticsLabel(RegExp('^Muskelkater heute')));
      expect(button.label, contains('Brust 7/10'));
      expect(focusTargets, isNotEmpty);
      expect(focusTargets.last, button.id);
      expect(title.hitTestable(), findsOneWidget);
      expect(scores, {MuscleArea.chest: 7});
    }
  });
}
