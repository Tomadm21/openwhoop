import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/whoop_stress_log.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const day = '2024-01-08';
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test('only explicit intervals count, no implicit labels or sleep score', () {
    final data = StressDay.parse(
      day,
      '00:00;0;sleep;7;low\n00:07;2,81;sleep;;high\n'
          '10:00;3;activity;15;high\n11:00;1.4;rest;8;medium\n14:00;2',
      '',
    );
    expect(data.highSleepPercent, isNull);
    expect(stressMinutes(data.filtered(null)), 30);
    expect(stressMinutes(data.filtered(StressContext.sleep)), 7);
    expect(stressMinutes(data.filtered(StressContext.activity)), 15);
    expect(stressMinutes(data.filtered(StressContext.rest)), 8);
    expect(
      stressMinutes(data.entries.where((r) => r.band == StressBand.high)),
      15,
    );
    expect(stressMinutes([data.entries.last]), isNull);
    expect(data.entries.last.context, isNull);
    expect(data.entries.last.band, isNull);
    expect(data.entries.first.value, 0);
    expect(data.entries[1].value, 2.81);
    expect(StressDay.parse(day, '', '0').highSleepPercent, 0);
    expect(StressDay.parse(day, '', '100').entries, isEmpty);
  });

  test('malformed, future, overlapping or cross-day drafts fail as a unit', () {
    for (final row in [
      '24:00;0',
      '02:60;3',
      '10:00;3.01',
      '10:00;-1',
      '10:00;NaN',
      '10:00;0;unknown',
      '10:00;3;;;maybe',
      '10:00;1;;0',
      '23:59;1;;2',
      '10:00;1;;2\n10:01;0',
      '10:00;2\n10:00;1',
      '10:00;3\n09:00;2',
      '10:00;1;rest;1;low;extra',
    ]) {
      expect(
        () => StressDay.parse(day, '00:00;0\n$row', ''),
        throwsFormatException,
        reason: row,
      );
    }
    for (final high in ['-1', 'Infinity', '100.1', 'abc']) {
      expect(() => StressDay.parse(day, '', high), throwsFormatException);
    }
    expect(() => StressDay.parse('2024-02-31', '', '1'), throwsFormatException);
    final noon = DateTime(2024, 1, 8, 12);
    expect(
      () => StressDay.parse(day, '12:01;1', '', now: noon),
      throwsFormatException,
    );
    expect(
      () => StressDay.parse(day, '11:59;1;;2', '', now: noon),
      throwsFormatException,
    );
    expect(
      () => StressDay.parse('2024-01-09', '', '4', now: noon),
      throwsFormatException,
    );
    expect(stressMinutes(StressDay.parse(day, '23:59;0;;1', '').entries), 1);
  });

  test(
    'weekday sample requires a matching minute and context in the prior eight weeks',
    () async {
      for (final (back, row) in [
        (1, '10:00;0;rest'),
        (7, '10:00;1;rest'),
        (14, '09:58;2;rest;3'),
        (21, '09:59;3;rest;1'),
        (28, '10:01;3;rest'),
        (35, '10:00;3;activity'),
        (56, '10:00;1,5;rest'),
        (63, '10:00;3;rest'),
      ]) {
        expect(
          await WhoopStressLog.load().save(
            StressDay.parse(dayLabelBefore(day, back)!, row, ''),
          ),
          isTrue,
        );
      }
      final row = StressDay.parse(day, '10:00;1.75;rest', '').entries.single;
      expect(WhoopStressLog.load().references(day, row), [1, 1.5, 2]);
    },
  );

  test(
    'failed or stale saves preserve the date and explicit sleep value',
    () async {
      final stale = WhoopStressLog.load();
      expect(await stale.save(StressDay.parse(day, '12:00;0', '7,5')), isTrue);
      final clear = StressDay.parse(day, '', '');
      expect(await stale.save(clear), isFalse);
      final original = SharedPreferencesStorePlatform.instance;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
        original,
        key: WhoopStressLog.key,
      );
      expect(await WhoopStressLog.load().save(clear), isFalse);
      expect(WhoopStressLog.load().read(day).highSleepPercent, 7.5);
      await Prefs.reload();
      expect(WhoopStressLog.load().read(day).entries.single.value, 0);
      expect(await WhoopStressLog.load().save(clear), isTrue);
      expect(WhoopStressLog.load().read(day).highSleepPercent, isNull);
      expect(WhoopStressLog.load().read(day).entries, isEmpty);
    },
  );

  test('bad restore cannot be overwritten with a blank day', () async {
    const bad = '{"2024-01-08":{"csv":"11:00;4","high":0}}';
    await Prefs.setStringAcked(WhoopStressLog.key, bad);
    final log = WhoopStressLog.load();
    expect(() => log.read(day), throwsFormatException);
    expect(await log.save(StressDay.parse(day, '', '')), isFalse);
    expect(Prefs.getString(WhoopStressLog.key, ''), bad);
  });
}
