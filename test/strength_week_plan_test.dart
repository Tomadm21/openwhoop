import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/setup.dart';
import 'package:openstrap_edge/ui2/activity/strength_week_plan.dart';
import 'package:openstrap_edge/ui2/activity/today_session_card.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

final _edit = find.byKey(const ValueKey('strength-week-edit'));
final _apply = find.byKey(const ValueKey('strength-week-apply'));
Finder _day(int day) => find.byKey(ValueKey('strength-week-day-$day'));

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target.hitTestable());
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in {F.head.fontFamily!, F.t2.fontFamily!}) {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/Manrope/Manrope-600.ttf'));
      await loader.load();
    }
    await r2OpenDb('strength_week_plan_test.db');
  });
  tearDownAll(LocalDb.close);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test(
    'no invented weekdays from missing, malformed or partial schedules',
    () async {
      final plan = StrengthWeekPlan(2);
      expect(plan.weekdays, isEmpty);
      for (final bad in [-1, 1, 7, 0x83, 'Mo, Fr']) {
        SharedPreferences.setMockInitialValues({'gym.weekdays.2': bad});
        await Prefs.reload();
        expect(plan.weekdays, isEmpty);
      }
      for (final invalid in [
        {1},
        {1, 3, 5},
        {0, 3},
        {1, 8},
      ]) {
        expect(await plan.save(invalid), isFalse);
      }
      expect(await plan.save({7, 1}), isTrue);
      await Prefs.reload();
      expect(plan.weekdays, {1, 7});
      expect(await plan.save({}), isTrue);
      await Prefs.reload();
      expect(plan.weekdays, isEmpty);
    },
  );

  test(
    'each frequency keeps its own selection and rejects invalid values',
    () async {
      for (var days = 2; days <= 6; days++) {
        StrengthWeekPlan.setFrequency(days);
        expect(StrengthWeekPlan.frequency, days);
        expect(
          await StrengthWeekPlan(
            days,
          ).save({for (var d = 1; d <= days; d++) d}),
          isTrue,
        );
      }
      for (final invalid in [0, 1, 7]) {
        StrengthWeekPlan.setFrequency(invalid);
        expect(StrengthWeekPlan.frequency, 6);
      }
      await Prefs.reload();
      for (var days = 2; days <= 6; days++) {
        expect(StrengthWeekPlan(days).weekdays, {
          for (var d = 1; d <= days; d++) d,
        });
      }
      Prefs.setInt('gym.days', 7);
      expect(StrengthWeekPlan.frequency, 2);
    },
  );

  for (final throws in [true, false]) {
    test(
      'a rejected write restores the previous plan, throws=$throws',
      () async {
        final plan = StrengthWeekPlan(3);
        expect(await plan.save({1, 3, 5}), isTrue);
        final original = SharedPreferencesStorePlatform.instance;
        addTearDown(() => SharedPreferencesStorePlatform.instance = original);
        SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
          original,
          key: 'gym.weekdays.3',
          throws: throws,
        );
        expect(await plan.save({2, 4, 6}), isFalse);
        expect(plan.weekdays, {1, 3, 5});
        await Prefs.reload();
        expect(plan.weekdays, {1, 3, 5});
        expect(await plan.save({2, 4, 6}), isTrue);
        expect(plan.weekdays, {2, 4, 6});
      },
    );
  }

  testWidgets(
    'DE card at 2x previews, applies and cancels without logging or changing lifts',
    (t) async {
      await pumpLiveGuideApp(
        t,
        home: const Scaffold(
          body: SingleChildScrollView(child: TodaySessionCard()),
        ),
        locale: const Locale('de'),
        size: const Size(375, 812),
        textScale: 2,
      );
      final plan = StrengthWeekPlan(2);
      final card = find.byType(TodaySessionCard);
      List<String?> sessionRows() => t
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .where(
            (text) => !t
                .widgetList<Text>(
                  find.descendant(of: _edit, matching: find.byType(Text)),
                )
                .contains(text),
          )
          .map((text) => text.data)
          .toList();
      expect(find.text('0 / 2 erfasst'), findsOneWidget);
      expect(find.text('Woche planen'), findsOneWidget);
      final before = sessionRows();
      expect(before, contains('Langhantelrudern'));
      await _tap(t, _edit);
      expect(find.text('Bisheriger Plan'), findsOneWidget);
      expect(find.text('Vorschau'), findsOneWidget);
      expect(find.text('Keine festen Tage'), findsNWidgets(2));
      expect(t.widget<BigButton>(_apply).onTap, isNull);
      await _tap(t, _day(5));
      expect(t.widget<BigButton>(_apply).onTap, isNull);
      await _tap(t, _day(1));
      expect(find.text('Montag, Freitag'), findsOneWidget);
      expect(plan.weekdays, isEmpty);
      await _tap(t, _apply);
      await Prefs.reload();
      expect(plan.weekdays, {1, 5});
      expect(find.text('Geplant · Mo, Fr'), findsOneWidget);
      expect(sessionRows(), before);
      expect(Prefs.getInt('gym.days', -1), -1);

      await _tap(t, _edit);
      expect(t.widget<HealthChoice>(_day(1)).selected, isTrue);
      await _tap(t, _day(7));
      expect(t.widget<BigButton>(_apply).onTap, isNull);
      await _tap(t, _day(1));
      expect(find.text('Montag, Freitag'), findsOneWidget);
      expect(find.text('Freitag, Sonntag'), findsOneWidget);
      await _tap(t, find.text('Abbrechen'));
      await Prefs.reload();
      expect(plan.weekdays, {1, 5});
      expect(sessionRows(), before);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'EN setup uses the existing frequency and preserves each schedule',
    (t) async {
      await StrengthWeekPlan(2).save({1, 4});
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ActivitySetup(
            activityByName('weight_training')!,
            openGuided: true,
          ),
        ),
      );
      await _tap(t, find.text('Settings'));
      expect(find.text('Planned · Mon, Thu'), findsOneWidget);
      await _tap(t, find.text('3 days/week'));
      expect(find.text('Plan week'), findsOneWidget);
      await _tap(t, _edit);
      for (final day in [6, 2, 4]) {
        await _tap(t, _day(day));
      }
      expect(find.text('Tuesday, Thursday, Saturday'), findsOneWidget);
      expect(StrengthWeekPlan(3).weekdays, isEmpty);
      await _tap(t, _apply);
      expect(StrengthWeekPlan.frequency, 3);
      expect(find.text('Planned · Tue, Thu, Sat'), findsOneWidget);
      await _tap(t, find.text('2 days/week'));
      expect(find.text('Planned · Mon, Thu'), findsOneWidget);
      await _tap(t, _edit);
      await _tap(t, _day(1));
      await _tap(t, _day(4));
      await _tap(t, _apply);
      expect(find.text('Plan week'), findsOneWidget);
      await Prefs.reload();
      expect(StrengthWeekPlan(2).weekdays, isEmpty);
      expect(StrengthWeekPlan(3).weekdays, {2, 4, 6});
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
