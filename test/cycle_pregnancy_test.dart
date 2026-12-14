import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/cycle_pregnancy.dart';
import 'package:openstrap_edge/ui2/screens/cycle_screen.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';

class _RefuseRemoval extends FailingPreferencesStore {
  _RefuseRemoval(super.delegate) : super(key: pregnancyStartKey);

  @override
  Future<bool> remove(String key) async => false;
}

Widget _frame(
  Future<CycleData> Function() read, {
  String language = 'en',
  double scale = 1,
}) => MaterialApp(
  theme: buildTheme(Brightness.light).copyWith(platform: TargetPlatform.iOS),
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [CycleTab(loader: read)],
    ),
  ),
);

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('counts completed local calendar days through DST and leap day', () {
    final spring = pregnancyCalendar('2026-03-28', DateTime(2026, 3, 30))!;
    expect((spring.weeks, spring.days), (0, 2));
    final autumn = pregnancyCalendar('2026-10-24', DateTime(2026, 10, 26, 23))!;
    expect((autumn.weeks, autumn.days), (0, 2));
    final leap = pregnancyCalendar('2024-02-29', DateTime(2024, 3, 8))!;
    expect((leap.weeks, leap.days), (1, 1));
  });

  test('calendar boundaries do not invent progress or a new cycle', () {
    final now = DateTime(2026, 12, 12);
    for (final (days, phase) in [
      (0, 1), (97, 1), (98, 2), (195, 2), (196, 3), (293, 3), (294, null),
    ]) {
      final start = dayLabelBefore(dayLabelOf(now), days)!;
      final calendar = pregnancyCalendar(start, now)!;
      expect(calendar.weeks * 7 + calendar.days, days);
      expect(calendar.trimester, phase);
    }
    for (final label in ['', '2026-02-30', '2026-1-2', '2026-12-13']) {
      expect(pregnancyCalendar(label, now), isNull);
    }
  });

  testWidgets('explicit choice, cancel, activate, edit and delete only the date',
      (t) async {
    SharedPreferences.setMockInitialValues({'untouched': true});
    final prefs = await SharedPreferences.getInstance();
    var reads = 0;
    await t.pumpWidget(_frame(() async {
      reads++;
      return const CycleData(
        enabled: true,
        cycleDay: 15,
        predictedNext: '2026-12-23',
        gapN: 1,
      );
    }));
    await t.pumpAndSettle();
    final prediction = find.textContaining('NEXT PERIOD');
    expect(prediction, findsOneWidget);
    await _tap(t, 'Set up pregnancy mode');
    expect(
      t.widget<CupertinoButton>(find.widgetWithText(CupertinoButton, 'Activate'))
          .onPressed,
      isNull,
    );
    await _tap(t, 'Choose start date');
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
    await _tap(t, 'Done');
    await _tap(t, 'Cancel');
    expect(prefs.getKeys(), {'untouched'});
    expect(prediction, findsOneWidget);

    await _tap(t, 'Set up pregnancy mode');
    await _tap(t, 'Choose start date');
    await _tap(t, 'Done');
    await _tap(t, 'Activate');
    expect(prefs.getKeys(), {pregnancyStartKey, 'untouched'});
    expect(prefs.getString(pregnancyStartKey), todayLabel());
    expect(prediction, findsNothing);
    expect(find.text('Across your cycles'), findsNothing);
    expect(find.text('0 weeks and 0 days'), findsOneWidget);
    expect(find.text('First trimester'), findsOneWidget);
    expect(reads, 1);

    await _tap(t, 'Change start date');
    await _tap(t, 'Choose start date');
    final picker = t.widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker));
    final past = dayLabelBefore(todayLabel(), 200)!;
    picker.onDateTimeChanged(DateTime.parse(past));
    await _tap(t, 'Done');
    await _tap(t, 'Save');
    expect(prefs.getString(pregnancyStartKey), past);
    expect(find.text('Third trimester'), findsOneWidget);
    expect(find.textContaining('during birth'), findsOneWidget);
    await _tap(t, 'Return to cycle view');
    await _tap(t, 'Cancel');
    expect(prefs.getString(pregnancyStartKey), past);
    expect(prediction, findsNothing);
    await _tap(t, 'Return to cycle view');
    await _tap(t, 'Delete date');
    expect(prefs.getKeys(), {'untouched'});
    expect(prediction, findsOneWidget);
    expect(reads, 2);
  });

  testWidgets('tracking can stay off, no opt-in from opening setup', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_frame(() async => const CycleData()));
    await t.pumpAndSettle();
    expect(find.text('Cycle tracking is off'), findsOneWidget);
    await _tap(t, 'Set up pregnancy mode');
    await _tap(t, 'Cancel');
    expect(await readPregnancyStart(), isNull);
    expect(find.text('Cycle tracking is off'), findsOneWidget);
  });

  testWidgets('a saved date bypasses cycle reads, German with 2x text', (t) async {
    t.view.physicalSize = const Size(375, 812);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      pregnancyStartKey: dayLabelBefore(todayLabel(), 99)!,
    });
    var reads = 0;
    await t.pumpWidget(_frame(() async {
      reads++;
      return const CycleData();
    }, language: 'de', scale: 2));
    await t.pumpAndSettle();
    expect(reads, 0);
    expect(find.text('14 Wochen und 1 Tag'), findsOneWidget);
    expect(find.text('2. Trimester'), findsOneWidget);
    expect(find.textContaining('welche Bewegung'), findsOneWidget);
    await _tap(t, 'Startdatum ändern');
    expect(find.text('Startdatum wählen'), findsOneWidget);
    await _tap(t, 'Abbrechen');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a refused deletion keeps the calendar until a verified retry',
      (t) async {
    final today = todayLabel();
    SharedPreferences.setMockInitialValues({pregnancyStartKey: today});
    final store = SharedPreferencesStorePlatform.instance;
    addTearDown(() => SharedPreferencesStorePlatform.instance = store);
    SharedPreferencesStorePlatform.instance = _RefuseRemoval(store);
    var reads = 0;
    await t.pumpWidget(_frame(() async {
      reads++;
      return const CycleData();
    }));
    await t.pumpAndSettle();
    await _tap(t, 'Return to cycle view');
    await _tap(t, 'Delete date');
    expect(await readPregnancyStart(), today);
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(reads, 0);

    // A failure reported after the removal landed still means it is gone.
    SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
      store,
      key: pregnancyStartKey,
    );
    await _tap(t, 'Return to cycle view');
    await _tap(t, 'Delete date');
    expect(await readPregnancyStart(), isNull);
    expect(find.textContaining('Could not save'), findsNothing);
    expect(reads, 1);
  });

  for (final value in <Object>['2026-02-31', '2999-01-01', 42]) {
    testWidgets('invalid stored value $value allows repair without predictions',
        (t) async {
      SharedPreferences.setMockInitialValues({pregnancyStartKey: value});
      var reads = 0;
      await t.pumpWidget(_frame(() async {
        reads++;
        return const CycleData();
      }));
      await t.pumpAndSettle();
      expect(reads, 0);
      expect(find.textContaining('Check your start date'), findsOneWidget);
      expect(find.textContaining('trimester'), findsNothing);
      expect(find.text('Change start date'), findsOneWidget);
      await _tap(t, 'Return to cycle view');
      await _tap(t, 'Delete date');
      expect(reads, 1);
      expect(await readPregnancyStart(), isNull);
    });
  }
}
