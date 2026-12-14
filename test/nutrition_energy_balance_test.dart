// The weekly energy balance subtracted today's running burn from a mean of
// whole days eaten, so a maintenance week read as a large surplus every
// morning. These pin that both sides now come from the same whole days.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/ui2/screens/nutrition_screen.dart';
import 'package:openstrap_edge/ui2/screens/growth_nutrition.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';

FoodEntry _entry(String date, double? kcal, int hour) {
  final p = date.split('-').map(int.parse).toList();
  return FoodEntry(
    id: '$date-$hour',
    date: date,
    meal: hour < 11 ? 'breakfast' : 'dinner',
    label: 'Something',
    atTs: DateTime(p[0], p[1], p[2], hour).millisecondsSinceEpoch ~/ 1000,
    kcal: kcal,
  );
}

/// A complete day: two occasions, the second in the evening.
NutritionDay _complete(String date, double kcal, String today) => rollupDay(
      date,
      [_entry(date, kcal / 2, 8), _entry(date, kcal / 2, 20)],
      today: today,
    );

void main() {
  const today = '2026-08-15';

  EnergyReview? review({double kg = 81, int count=7, int age=30, double kcal=2300, bool gap=false}) {
    String label(int i) => dayLabelBefore(today,28-i)!;
    return reviewGrowthEnergy(
      today:today, age:age,
      window:NutritionWindow([
        for(var i=0;i<28;i++)
          if(!gap || i!=11)
            if (i<21+count) _complete(label(i),i<21?2500:kcal,today)
            else rollupDay(label(i),[],today:today),
        _complete(today,9999,today),
      ]),
      weights:{for(var i=0;i<21+count;i++) label(i):i<21?80.0:kg, today:120},
    );
  }

  test('trend replay only uses the 21 earlier dates and gates both later means',(){
    final base=review()!;
    expect(base.suggested,2600);
    expect(base.eaten,2300);
    expect(base.beforeKg,80);
    expect(base.afterKg,81);
    expect(base.through,'2026-08-14');
    expect(base.from,'2026-08-08');
    expect(review(kg:72,kcal:3000)!.suggested,base.suggested);
    expect(review(count:5)!.eaten,isNull);
    expect(review(count:3)!.afterKg,isNull);
    expect(review(count:3)!.suggested,base.suggested);
    expect(review(gap:true),isNull);
    expect(review(age:17),isNull);
  });
  for(final de in [true,false]){
    testWidgets('energy review names coverage and missing means de=$de',(t) async {
      t.view.devicePixelRatio=1;
      t.view.physicalSize=const Size(375,812);
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        locale:Locale(de?'de':'en'),
        localizationsDelegates:AppLocalizations.localizationsDelegates,
        supportedLocales:AppLocalizations.supportedLocales,
        theme:buildTheme(Brightness.light),
        builder:(c,child)=>MediaQuery(data:MediaQuery.of(c).copyWith(textScaler:TextScaler.linear(de?2:1)),child:child!),
        home:Scaffold(body:SingleChildScrollView(child:EnergyReviewCard(review(count:3)!))),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text(de?'Kalorien im Rückblick':'Calorie review'));
      await t.pumpAndSettle();
      expect(find.text('—'),findsNWidgets(2));
      expect(find.textContaining('3/7'),findsNWidgets(2));
      expect(find.text(de?'2.600 kcal':'2,600 kcal'),findsOneWidget);
      expect(t.takeException(),isNull);
    });
  }

  testWidgets('expenditure estimates qualify complete and lower-bound balances', (t) async {
    Future<void> showDay(Metric burn, List<FoodEntry> entries) async {
      await t.pumpWidget(MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: DayEnergyCard(
          day: rollupDay(today, entries, today: today), burned: burn,
        )),
      ));
      await t.pumpAndSettle();
    }
    const estimate = Metric(value: 2350, confidence: .6, tier: MetricTier.estimate);
    final known = _entry(today, 420, 8);
    await showDay(estimate, [known, _entry(today, null, 18)]);
    expect(find.text('Bei 1 von 2 Mahlzeiten fehlt die Energieangabe.'), findsOneWidget);
    expect(find.text('Geschätzter Verbrauch'), findsOneWidget);
    expect(find.text('Geschätzte Mindestbilanz'), findsOneWidget);
    expect(find.text('2.350 kcal'), findsOneWidget);
    expect(find.text('-1.930 kcal'), findsOneWidget);
    await showDay(estimate, [known]);
    expect(find.textContaining('fehlt die Energieangabe'), findsNothing);
    expect(find.text('Geschätzte Bilanz'), findsOneWidget);
    expect(find.text('Geschätzte Mindestbilanz'), findsNothing);
    await showDay(const Metric(value: 2350, confidence: 1, tier: MetricTier.high), [known]);
    expect(find.text('BILANZ'), findsOneWidget);
    expect(find.text('Geschätzter Verbrauch'), findsNothing);
    await showDay(estimate, [_entry(today, null, 8)]);
    expect(find.text('Geschätzter Verbrauch'), findsOneWidget);
    expect(find.textContaining('Bilanz'), findsNothing);
    await showDay(const Metric(value: 2350, confidence: 0, tier: MetricTier.estimate), [known]);
    expect(find.text('2.350 kcal'), findsNothing);
    expect(find.textContaining('Bilanz'), findsNothing);
  });

  test('today\'s running burn never enters the weekly balance', () {
    final w = NutritionWindow([
      _complete('2026-08-13', 2300, today),
      _complete('2026-08-14', 2300, today),
      // Today is in progress, with breakfast logged and 621 kcal burned by
      // 08:00. The old card subtracted exactly this figure.
      rollupDay(today, [_entry(today, 500, 8)], today: today),
    ]);
    final b = weeklyEnergyBalance(w, {
      '2026-08-13': 2350,
      '2026-08-14': 2250,
      today: 621,
    }, _worn(['2026-08-13', '2026-08-14', today]))!;
    expect(b.days, 2);
    expect(b.eaten, 2300);
    expect(b.burned, 2300);
    expect(b.balance, 0);
  });

  test('a counted day with no derived burn drops out of BOTH sides', () {
    final w = NutritionWindow([
      _complete('2026-08-12', 3000, today),
      _complete('2026-08-13', 2000, today),
    ]);
    final b = weeklyEnergyBalance(
        w, {'2026-08-13': 2200}, _worn(['2026-08-12', '2026-08-13']))!;
    expect(b.days, 1);
    expect(b.eaten, 2000);
    expect(b.burned, 2200);
    expect(b.balance, -200);
  });

  test('no day with both figures is an absence, not a zero balance', () {
    final w = NutritionWindow([
      _complete('2026-08-14', 2300, today),
      rollupDay(today, [_entry(today, 500, 8)], today: today),
    ]);
    expect(weeklyEnergyBalance(w, {today: 621}, _worn([today])), isNull);
    expect(weeklyEnergyBalance(w, const {}, const {}), isNull);
  });

  test('a day the band was off for hours drops out of both sides', () {
    final w = NutritionWindow([
      _complete('2026-08-13', 2300, today),
      _complete('2026-08-14', 2300, today),
    ]);
    // 14th: worn 12 h, so its burn holds half a basal day.
    final b = weeklyEnergyBalance(
      w,
      {'2026-08-13': 2300, '2026-08-14': 1400},
      {'2026-08-13': 1440, '2026-08-14': 720},
    )!;
    expect(b.days, 1);
    expect(b.balance, 0);
    // No wear figure at all is not a whole day either.
    expect(weeklyEnergyBalance(w, {'2026-08-14': 1400}, const {}), isNull);
  });
}

Map<String, double> _worn(List<String> days) => {for (final d in days) d: 1440};
