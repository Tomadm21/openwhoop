// The MCI-style calorie card on Nutrition › Today: what it says with and
// without a goal, and that an unrecorded figure is a dash, never a zero.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:openstrap_edge/ui2/charts.dart';

const _today = '2026-08-15';

Future<void> _show(WidgetTester t, Widget card) => t.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: SingleChildScrollView(child: card)),
    ));

FoodEntry _food({double? kcal, double? protein}) => FoodEntry(
      id: 'e',
      date: _today,
      meal: 'breakfast',
      label: 'Quark',
      kcal: kcal,
      proteinG: protein,
    );

void main() {
  final energyRing = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is Ring);
  testWidgets('no progress against an absent or invalid goal', (t) async {
    for (final goal in <double?>[null, 0, double.infinity]) {
      await _show(t, CalorieSummaryCard(day: rollupDay(_today,
        [_food(kcal: 600, protein: 40)], today: _today), kcalTarget: goal));
      expect(energyRing, findsNothing);
      expect(find.text('600'), findsOneWidget);
      expect(find.text('40 g'), findsOneWidget);
      expect(find.byType(FractionallySizedBox), findsNothing);
    }
  });

  testWidgets('with a goal the ring counts down what is left', (t) async {
    await _show(
      t,
      CalorieSummaryCard(
        day: rollupDay(_today, [_food(kcal: 600, protein: 40)], today: _today),
        kcalTarget: 2400,
        proteinTarget: 160,
      ),
    );
    expect((t.widget<CustomPaint>(energyRing).painter! as Ring).v, .25);
    expect(t.widget<FractionallySizedBox>(find.byType(FractionallySizedBox)).widthFactor, .25);
    expect(find.text('1.800'), findsOneWidget);
    expect(find.text('Übrig'), findsOneWidget);
    expect(find.text('40 / 160 g'), findsOneWidget);
  });

  testWidgets('without a goal it states what was eaten, nothing invented',
      (t) async {
    await _show(
      t,
      CalorieSummaryCard(
        day: rollupDay(_today, [_food(kcal: 600)], today: _today),
      ),
    );
    expect(find.text('600'), findsOneWidget);
    expect(find.text('Gegessen'), findsOneWidget);
    expect(find.text('Übrig'), findsNothing);
    // Protein was not recorded on the one entry: a dash, not "0 g".
    expect(find.text('0 g'), findsNothing);
  });

  testWidgets('a logged day without energy shows a dash, not zero', (t) async {
    await _show(
      t,
      CalorieSummaryCard(
        day: rollupDay(_today, [_food()], today: _today),
        kcalTarget: 2400,
      ),
    );
    expect(find.text('—'), findsWidgets);
    expect(energyRing, findsNothing);
    expect(find.text('2.400'), findsNothing);
  });

  testWidgets('an empty log has no intake, ring or remaining budget', (t) async {
    for (final day in [null, rollupDay(_today, [], today: _today)]) {
      await _show(t, CalorieSummaryCard(day: day, kcalTarget: 2400));
      expect(find.text('Noch nichts eingetragen'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(4));
      expect(find.text('Übrig'), findsNothing);
      expect(find.text('0 g'), findsNothing);
      expect(energyRing, findsNothing);
    }
    await _show(t, CalorieSummaryCard(day: rollupDay(_today,
        [_food(kcal: 0, protein: 0)], today: _today)));
    expect(find.text('0'), findsOneWidget);
    expect(find.text('0 g'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
  });
}
