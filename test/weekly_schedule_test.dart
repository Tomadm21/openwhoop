import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/strength_week_plan.dart';
import 'package:openstrap_edge/ui2/screens/weekly_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';

WeekSession _cardio(int day) => (
  activity: WeekActivity.cardio,
  weekday: day,
  minutes: 25,
  place: WeekPlace.outdoors,
);

const WeekSession _rest = (
  activity: WeekActivity.rest,
  weekday: 7,
  minutes: null,
  place: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test('move, edit and remove preserve the other activities and strength schedules', () async {
    final strength = StrengthWeekPlan(6);
    final fixed = {1, 2, 3, 4, 5, 6};
    expect(await strength.save(fixed), isTrue);
    const WeekSession gym = (
      activity: WeekActivity.strength,
      weekday: null,
      minutes: 50,
      place: WeekPlace.gym,
    );
    const WeekSession mobility = (
      activity: WeekActivity.mobility,
      weekday: 1,
      minutes: 10,
      place: WeekPlace.home,
    );
    for (final entry in [gym, mobility, _cardio(1), _rest]) {
      expect(await WeeklySchedule.load()!.save(after: entry, fixed: fixed), isTrue);
    }
    final plan = WeeklySchedule.load()!;
    expect(plan.onDay(1), [mobility, _cardio(1)]);
    expect(await plan.save(before: _cardio(1), after: _cardio(6), fixed: fixed), isTrue);
    expect(await plan.save(before: mobility, fixed: fixed), isFalse,
        reason: 'a stale draft must not overwrite the move');
    await Prefs.reload();
    final updated = WeeklySchedule.load()!;
    expect(updated.strength, gym);
    expect(updated.onDay(6), [_cardio(6)]);
    expect(updated.onDay(1), [mobility]);
    expect(updated.onDay(7), [_rest]);
    expect(await updated.save(before: _rest, fixed: fixed), isTrue);
    expect(WeeklySchedule.load()!.onDay(7), isEmpty);
    expect(strength.weekdays, fixed);
    expect(StrengthWeekPlan(2).weekdays, isEmpty);
  });

  test('rest conflicts and duplicates never erase another session', () async {
    final plan = WeeklySchedule.load()!;
    expect(await plan.save(after: _rest, fixed: {1, 7}), isFalse);
    expect(await plan.save(after: _cardio(7), fixed: {}), isTrue);
    final current = WeeklySchedule.load()!;
    expect(current.conflict(_rest, fixed: {}), ScheduleConflict.restDay);
    expect(current.conflict(_cardio(7), fixed: {}), ScheduleConflict.duplicate);
    expect(await current.save(after: _cardio(8), fixed: {}), isFalse);
    expect(WeeklySchedule.load()!.entries, [_cardio(7)]);
  });

  test('invalid restored data is never converted into a plan', () async {
    for (final invalid in [
      false, 'bad', '{}', '[{}]',
      '[{"activity":"rest","weekday":0}]',
      '[{"activity":"rest","weekday":1,"minutes":30}]',
      '[{"activity":"rest","weekday":1},{"activity":"rest","weekday":1}]',
      '[{"activity":"cardio","weekday":1,"minutes":-2,"place":"gym"}]',
      '[{"activity":"cardio","weekday":1,"minutes":90,"place":"unknown"}]',
      '[{"activity":"mobility","weekday":1,"minutes":6,"place":"gym"}]',
    ]) {
      SharedPreferences.setMockInitialValues({WeeklySchedule.key: invalid});
      await Prefs.reload();
      expect(WeeklySchedule.load(), isNull);
    }
  });

  for (final throws in [true, false]) {
    test('failed move restores cache and disk, throws=$throws', () async {
      expect(await WeeklySchedule.load()!.save(after: _cardio(1), fixed: {}), isTrue);
      final original = SharedPreferencesStorePlatform.instance;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
        original, key: WeeklySchedule.key, throws: throws,
      );
      final plan = WeeklySchedule.load()!;
      Future<bool> move() => plan.save(before: _cardio(1), after: _cardio(3), fixed: {});
      expect(await move(), isFalse);
      expect(WeeklySchedule.load()!.entries, [_cardio(1)]);
      await Prefs.reload();
      expect(WeeklySchedule.load()!.entries, [_cardio(1)]);
      expect(await move(), isTrue);
      expect(WeeklySchedule.load()!.entries, [_cardio(3)]);
    });
  }
}
