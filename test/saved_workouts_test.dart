import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialApp, Scaffold;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/saved_workout_page.dart';
import 'package:openstrap_edge/ui2/activity/saved_workouts.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/failing_preferences_store.dart';

WorkoutLibrary get book => WorkoutLibrary.read()!;
const targets = {'push_up': 2, 'bench_press': 4};

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder.hitTestable());
  await t.pumpAndSettle();
}

Future<void> openLibrary(WidgetTester t, {
  String language = 'en',
  double scale = 1,
  ActivityHost host = ActivityHost.none,
  String? Function()? active,
  Future<void> Function(String)? discard,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(375, 812);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: Locale(language),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(body: SafeArea(child: SavedWorkoutEntry(
      host: () => host,
      activeId: active ?? () => null,
      discard: discard ?? (_) async => fail('Unexpected discard'),
    ))),
  ));
  await t.pumpAndSettle();
  await tap(t, find.text(language == 'de' ? 'Gespeicherte Einheiten' : 'Saved workouts'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in {F.head.fontFamily!, F.t2.fontFamily!}) {
      final font = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/Manrope/Manrope-600.ttf'));
      await font.load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.debugForget();
  });

  test('day copies retain order and revision through edits, reload and deletion', () async {
    final empty = book;
    expect(await empty.save(' A ', targets), isTrue);
    expect(await empty.save('stale', targets), isFalse);
    var snapshot = book;
    final original = snapshot.entries.single;
    expect(original.name, 'A');
    expect(() => original.targets.clear(), throwsUnsupportedError);
    final first = (await snapshot.addToday(original))!;
    expect(first.day, todayLabel());
    expect(first.sourceVersion, 1);
    expect(first.sourceId, original.id);
    snapshot = book;
    expect(await snapshot.save('B', {'bench_press': 7},
        editing: snapshot.entries.last), isTrue);
    snapshot = book;
    final second = (await snapshot.addToday(snapshot.entries.last))!;
    expect(second.sourceVersion, 2);
    expect(second.id, isNot(first.id));
    await Prefs.reload();
    snapshot = book;
    expect(snapshot.entries[1].targets.keys, ['push_up', 'bench_press']);
    expect(snapshot.entries[1].name, 'A');
    expect(await snapshot.save('Today only', {'push_up': 1},
        editing: snapshot.entries.first), isTrue);
    snapshot = book;
    expect(snapshot.entries.last.targets, {'bench_press': 7});
    expect(await snapshot.remove(snapshot.entries[1]), isTrue);
    snapshot = book;
    expect(await snapshot.remove(snapshot.entries.last), isTrue);
    await Prefs.reload();
    expect(book.entries.single.name, 'Today only');
    expect(book.entries.single.sourceVersion, 2);
    expect(book.entries.single.targets, {'push_up': 1});
    expect(LiveDraft.current, isNull);
  });

  test('invalid input, corrupt records and future versions never erase data', () async {
    for (final bad in <Map<String, int>>[
      {}, {'bench_press': 0}, {'bench_press': 100}, {'missing': 2},
    ]) {
      expect(await book.save('A', bad), isFalse);
    }
    expect(await book.save('  ', targets), isFalse);
    final snapshot = book;
    for (final raw in [
      '{',
      '{"v":2,"next":1,"items":[]}',
      '{"v":1,"next":2,"items":[{"id":1,"name":"A","version":1,"lifts":[["push_up",2],["push_up",3]]}]}',
      '{"v":1,"next":2,"items":[{"id":1,"name":"A","version":1,"lifts":[["push_up",2]],"day":"2026-02-31"}]}',
    ]) {
      Prefs.setString(WorkoutLibrary.prefKey, raw);
      expect(WorkoutLibrary.read(), isNull);
      expect(await snapshot.save('B', targets), isFalse);
      expect(Prefs.getString(WorkoutLibrary.prefKey, ''), raw);
    }
  });

  for (final throws in [true, false]) {
    test('rejected template removal restores cache and disk, throws=$throws', () async {
      await book.save('A', targets);
      final original = SharedPreferencesStorePlatform.instance;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      SharedPreferencesStorePlatform.instance = FailingPreferencesStore(
        original, key: WorkoutLibrary.prefKey, throws: throws,
      );
      final snapshot = book;
      expect(await snapshot.remove(snapshot.entries.single), isFalse);
      expect(book.entries.single.name, 'A');
      await Prefs.reload();
      expect(book.entries.single.name, 'A');
    });
  }

  testWidgets('DE iOS at 2x separates day and template confirmations', (t) async {
    await book.save('Zusätzliches Krafttraining für den Oberkörper', targets);
    await openLibrary(t, language: 'de', scale: 2);
    await tap(t, find.byKey(const ValueKey('saved-menu-1')));
    await tap(t, find.text('Für heute hinzufügen'));
    expect(book.entries.length, 2);
    await tap(t, find.byKey(const ValueKey('saved-menu-2')));
    await tap(t, find.text('Tageskarte entfernen'));
    await tap(t, find.text('Abbrechen'));
    expect(book.entries.length, 2);
    await tap(t, find.byKey(const ValueKey('saved-menu-2')));
    await tap(t, find.text('Tageskarte entfernen'));
    await tap(t, find.text('Tageskarte entfernen'));
    expect(book.entries.single.day, isNull);
    await tap(t, find.byKey(const ValueKey('saved-menu-1')));
    await tap(t, find.text('Vorlage löschen'));
    await tap(t, find.text('Abbrechen'));
    expect(book.entries.single.targets, targets);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('EN creates an ordered template using the catalogue and saves a revision', (t) async {
    await openLibrary(t);
    await tap(t, find.text('New template'));
    await t.enterText(find.byType(CupertinoTextField), 'Upper');
    await t.pumpAndSettle();
    await tap(t, find.text('Add exercise'));
    await tap(t, find.text('Bench press'));
    await tap(t, find.byIcon(CupertinoIcons.plus_circle));
    await tap(t, find.text('Save template'));
    expect(book.entries.single.targets, {'bench_press': 4});
    await tap(t, find.byKey(const ValueKey('saved-menu-1')));
    await tap(t, find.text('Edit template'));
    await t.enterText(find.byType(CupertinoTextField), 'Upper B');
    await t.pumpAndSettle();
    await tap(t, find.text('Save template'));
    expect(book.entries.single.version, 2);
    expect(book.entries.single.name, 'Upper B');
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a refused start keeps one day card for retry and opens no draft', (t) async {
    await book.save('A', targets);
    var starts = 0;
    await openLibrary(t, host: ActivityHost(onStart: (_) async {
      starts++;
      return false;
    }));
    for (final id in [1, 2]) {
      await tap(t, find.byKey(ValueKey('saved-start-$id')));
      await tap(t, find.text('OK'));
      expect(book.entries, hasLength(2));
      expect(book.entries.first.day, todayLabel());
      expect(book.entries.last.day, isNull);
      expect(LiveDraft.current, isNull);
      expect(find.byType(LiveStrength), findsNothing);
    }
    expect(starts, 2);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('live start, resume, save changed plan and discard keep both originals', (t) async {
    await book.save('A', targets);
    String? active;
    var starts = 0;
    final deleted = <String>[];
    await openLibrary(t, active: () => active,
        host: ActivityHost(onStart: (a) async {
          expect(a.typeKey, 'weight_training');
          active = 'attempt-${++starts}';
          return true;
        }),
        discard: (id) async {
          deleted.add(id);
          LiveDraft.clear();
          active = null;
        });
    await tap(t, find.byKey(const ValueKey('saved-start-1')));
    expect(find.byType(LiveStrength), findsOneWidget);
    expect(t.widget<LiveStrength>(find.byType(LiveStrength)).gymTargets, targets);
    final draft = LiveDraft.current!;
    expect(draft.data['exercise_plan'], targets.keys.toList());
    expect(draft.data['session_id'], 'attempt-1');
    expect(draft.data['sets'], isNull);
    Navigator.of(t.element(find.byType(LiveStrength))).pop();
    await t.pumpAndSettle();
    draft.putAll({
      'exercise_plan': ['bench_press', 'push_up'],
      'work_goals': {'bench_press': 8},
    });
    await tap(t, find.text('Resume'));
    expect(starts, 1);
    Navigator.of(t.element(find.byType(LiveStrength))).pop();
    await t.pumpAndSettle();
    await tap(t, find.text('Save as new template'));
    await t.enterText(find.byType(CupertinoTextField), 'Changed');
    await t.pumpAndSettle();
    await tap(t, find.text('Save template'));
    expect(book.entries.first.targets, {'bench_press': 8, 'push_up': 2});
    expect(book.entries.first.targets.keys, ['bench_press', 'push_up']);
    expect(book.entries[1].targets, targets);
    expect(book.entries.last.targets, targets);
    final stored = jsonDecode(Prefs.getString(WorkoutLibrary.prefKey, ''));
    expect(stored['items'], hasLength(3));
    expect(stored['items'].first.keys, unorderedEquals(['id', 'version', 'name', 'lifts']));
    await tap(t, find.text('Discard attempt'));
    await tap(t, find.text('Cancel'));
    expect(deleted, isEmpty);
    await tap(t, find.text('Discard attempt'));
    await tap(t, find.descendant(of: find.byType(CupertinoAlertDialog),
        matching: find.text('Discard attempt')));
    expect(deleted, ['attempt-1']);
    expect(book.entries, hasLength(3));
    expect(LiveDraft.current, isNull);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('an attempt replaced during confirmation is never deleted', (t) async {
    final activity = activityByName('weight_training')!;
    LiveDraft.begin(activity).putAll({
      'saved_card_id': 2, 'saved_card_name': 'A', 'session_id': 'first',
    });
    var active = 'first';
    await openLibrary(t, active: () => active);
    await tap(t, find.text('Discard attempt'));
    active = 'second';
    final replacement = LiveDraft.begin(activity)..put('session_id', active);
    await tap(t, find.descendant(of: find.byType(CupertinoAlertDialog),
        matching: find.text('Discard attempt')));
    expect(find.text('The workout changed.'), findsOneWidget);
    expect(LiveDraft.current, same(replacement));
    await tap(t, find.text('OK'));
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
