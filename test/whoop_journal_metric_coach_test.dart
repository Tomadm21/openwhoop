import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/grammar.dart' show BigButton;
import 'package:openstrap_edge/ui2/screens/coach.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart';
import 'package:openstrap_edge/ui2/screens/metric_detail.dart';
import 'package:openstrap_edge/ui2/screens/readiness_detail.dart';
import 'package:openstrap_edge/ui2/screens/sleep_detail.dart';
import 'package:openstrap_edge/ui2/screens/wellness_screen.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _day = '2026-10-25';

class _Repo extends LocalRepository {
  final tags = {'social', 'Sondertermin'};
  String note = 'private note';
  int writes = 0;
  bool failRead = false;
  bool failWeekday = false;
  final ranges = <String>[];
  final metrics = <String, JournalMetricValue>{};

  @override
  Future<Map<String, dynamic>> getJournalEntry(String date) async {
    expect(date, _day);
    return {'date': date, 'tags': tags.toList(), 'note': note};
  }

  @override
  Future<void> postJournal(
    String date,
    List<String> values,
    String text,
  ) async {
    expect(date, _day);
    writes++;
    tags
      ..clear()
      ..addAll(values);
    note = text;
  }

  @override
  Future<List<JournalFieldSpec>> getJournalFields() async => const [
    JournalFieldSpec(
      key: 'custom_walk',
      label: 'Walk',
      custom: true,
      kind: JournalFieldKind.rating,
      unit: '',
      max: 1,
      step: 1,
    ),
  ];

  @override
  Future<Map<String, JournalMetricValue>> getJournalMetrics(
    String date,
  ) async => {...metrics};

  @override
  Future<void> postJournalMetrics(
    String date,
    Map<String, JournalMetricValue> values,
  ) async {
    expect(date, _day);
    metrics
      ..clear()
      ..addAll(values);
  }

  @override
  Future<Map<String, dynamic>> getJournalInsights({
    String range = '90d',
  }) async {
    ranges.add(range);
    if (failRead) throw StateError('locked');
    return const {
      'insights': [
        {
          'tag': 'sauna',
          'outcome': 'readiness',
          'delta': -4.5,
          'n_with': 9,
          'n_without': 21,
        },
        {
          'tag': 'other outcome',
          'outcome': 'rmssd',
          'delta': 99,
          'n_with': 9,
          'n_without': 21,
        },
        {
          'tag': 'missing delta',
          'outcome': 'readiness',
          'n_with': 9,
          'n_without': 21,
        },
        {
          'tag': 'nonfinite',
          'outcome': 'readiness',
          'delta': double.nan,
          'n_with': 9,
          'n_without': 21,
        },
        {
          'tag': 'missing group',
          'outcome': 'readiness',
          'delta': 3,
          'n_with': 9,
        },
      ],
      'numeric_insights': [],
    };
  }

  @override
  Future<Map<String, dynamic>> getWeekdayEffect({
    String key = 'readiness',
  }) async {
    if (failWeekday) throw StateError('locked');
    return {};
  }
}

class _Ready extends CoachConfig {
  @override
  bool get configured => true;
  String selectedModel = 'Test';
  @override
  String get model => selectedModel;
  @override
  String get apiBase => 'https://example.invalid/v1';
}

Future<void> _reach(WidgetTester t, Finder target) async {
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      270,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(t.element(target), alignment: .5);
  await t.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await _reach(t, target);
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    final font = File('/System/Library/Fonts/SFNS.ttf');
    if (font.existsSync()) {
      final bytes = ByteData.sublistView(await font.readAsBytes());
      for (final name in [
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF Pro Display',
        'Roboto',
      ]) {
        await (FontLoader(name)..addFont(Future.value(bytes))).load();
      }
    }
  });

  for (final language in ['de', 'en']) {
    final de = language == 'de';
    for (final scale in [1.0, 2.0]) {
      final variant = '$language ${scale}x';
      Future<LiveGuideApp> mount(
        WidgetTester t,
        Widget page,
        _Repo repo, {
        CoachConfig? coach,
      }) async {
        final app = await pumpLiveGuideApp(
          t,
          home: const Scaffold(),
          repo: repo,
          locale: Locale(language),
          textScale: scale,
          size: const Size(375, 812),
          coachConfig: coach,
        );
        app.navigator.push(MaterialPageRoute<bool>(builder: (_) => page));
        await t.pumpAndSettle();
        return app;
      }

      testWidgets(
        'W04 W24 search keeps selections and concurrent journal edits $variant',
        (t) async {
          final repo = _Repo();
          await mount(
            t,
            const JournalCompose(date: _day, behavioursOnly: true),
            repo,
          );
          expect(repo.writes, 0);
          final search = find.byType(EditableText);
          await t.enterText(search, de ? ' REISE ' : ' TRAVEL ');
          await t.pumpAndSettle();
          await _tap(t, find.text(de ? 'Reise' : 'travel'));
          await t.enterText(search, 'zzzzzzz');
          await t.pumpAndSettle();
          expect(
            find.text(de ? 'Keine Treffer' : 'No matches'),
            findsOneWidget,
          );
          expect(
            find.textContaining(de ? '3 ausgewählt' : '3 selected'),
            findsOneWidget,
          );
          await t.enterText(search, 'sonder');
          await t.pumpAndSettle();
          await _tap(t, find.text('Sondertermin'));
          await _tap(t, find.text(de ? 'Suche löschen' : 'Clear search'));
          final travel = find.byWidgetPredicate(
            (w) => w is JournalTagChoice && w.tag == 'travel',
          );
          expect(t.widget<JournalTagChoice>(travel).selected, isTrue);
          expect(repo.writes, 0);
          repo.tags.add('moment');
          repo.note = 'updated elsewhere';
          await _tap(t, find.text(de ? 'Speichern' : 'Save'));
          expect(repo.writes, 1);
          expect(repo.tags, {'social', 'travel', 'moment'});
          expect(repo.note, 'updated elsewhere');
          expect(repo.metrics, isEmpty);
          expect(t.takeException(), isNull);
        },
      );

      testWidgets(
        'W24 saved recovery comparisons survive a weekday error $variant',
        (t) async {
          final repo = _Repo()..failRead = true;
          await mount(
            t,
            const JournalCompose(date: _day, behavioursOnly: true),
            repo,
          );
          await _tap(
            t,
            find.text(
              de ? 'Verhalten und Erholung' : 'Behaviours and recovery',
            ),
          );
          expect(repo.ranges, ['90d']);
          final retry = find.text(de ? 'Erneut versuchen' : 'Try again');
          repo
            ..failRead = false
            ..failWeekday = true;
          await _tap(t, retry);
          expect(repo.ranges, ['90d', '90d']);
          await _reach(
            t,
            find.text(de ? 'Sauna · −4,5 Punkte' : 'sauna · −4.5 points'),
          );
          expect(
            find.textContaining(
              de
                  ? '9 Tage mit Eintrag im Vergleich zu 21'
                  : '9 days with this tag compared with 21',
            ),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              RegExp('other outcome|nonfinite|missing delta|missing group'),
            ),
            findsNothing,
          );
          await _reach(
            t,
            find.textContaining(de ? 'keine Ursachen' : 'not causes'),
          );
          await _reach(t, retry);
          expect(repo.writes, 0);
          expect(t.takeException(), isNull);
        },
      );

      testWidgets(
        'W27 W28 W29 metric question stays local until Send $variant',
        (t) async {
          final config = _Ready();
          addTearDown(config.dispose);
          final app = await mount(
            t,
            const MetricDetail('hrv', data: MetricData()),
            _Repo(),
            coach: config,
          );
          final ask = find.text(de ? 'Coach fragen' : 'Ask the coach');
          await _tap(t, ask);
          final input = find.byType(EditableText);
          final draft = t.widget<EditableText>(input).controller.text;
          expect(draft, contains(de ? 'HRV · Heute' : 'HRV · Today'));
          expect(draft, isNot(contains('private note')));
          expect(find.byType(CoachScreen), findsNothing);
          expect(find.textContaining('example.invalid'), findsOneWidget);
          await t.enterText(input, ' ');
          await t.pumpAndSettle();
          final send = find.text(de ? 'Frage senden' : 'Send question');
          expect(
            t
                .widget<BigButton>(
                  find.ancestor(of: send, matching: find.byType(BigButton)),
                )
                .onTap,
            isNull,
          );
          expect(find.byType(CoachScreen), findsNothing);
          await t.enterText(input, 'Draft only');
          await t.pumpAndSettle();
          // Exercise the real chat route without initializing any provider.
          app.state.repo = null;
          await _tap(
            t,
            find.text(
              de ? 'Chat ohne Senden öffnen' : 'Open chat without sending',
            ),
          );
          expect(
            t.widget<CoachScreen>(find.byType(CoachScreen)).initialMessage,
            isNull,
          );
          expect(find.text('Draft only'), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('W04 explicit no differs from an unanswered habit', (t) async {
    final repo = _Repo();
    final app = await pumpLiveGuideApp(t, home: const Scaffold(), repo: repo);
    for (final clear in [false, true]) {
      app.navigator.push(
        MaterialPageRoute<bool>(
          builder: (_) => const JournalCompose(date: _day),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(JournalTagChoice), findsNothing);
      await _tap(t, find.widgetWithText(ChoiceChip, 'No'));
      if (clear) expect(find.text('Not logged'), findsWidgets);
      await _tap(t, find.text('Save'));
      expect(repo.metrics['custom_walk']?.value, clear ? isNull : 0);
      expect(repo.writes, 0);
    }
  });

  testWidgets('W24 no catalogue edits leave the journal untouched', (t) async {
    final repo = _Repo()..tags.clear();
    final app = await pumpLiveGuideApp(t, home: const Scaffold(), repo: repo);
    app.navigator.push(
      MaterialPageRoute<bool>(
        builder: (_) => const JournalCompose(date: _day, behavioursOnly: true),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.text('Save'));
    expect(repo.writes, 0);
  });

  testWidgets(
    'W29 explicit Send checks the destination and uses only the edited draft',
    (t) async {
      final config = _Ready();
      addTearDown(config.dispose);
      final app = await pumpLiveGuideApp(
        t,
        home: const MetricDetail('hrv', data: MetricData(daysAvailable: 7)),
        repo: _Repo(),
        coachConfig: config,
      );
      // No repository means CoachScreen cannot start its engine or send anything.
      app.state.repo = null;
      await _tap(t, find.text('7 days'));
      for (final changeTarget in [true, false]) {
        await _tap(t, find.text('Ask the coach'));
        final input = find.byType(EditableText);
        expect(
          t.widget<EditableText>(input).controller.text,
          contains('HRV · 7 days'),
        );
        await t.enterText(input, 'Edited question');
        await t.pumpAndSettle();
        if (changeTarget) config.selectedModel = 'Other';
        await _tap(t, find.text('Send question'));
        if (changeTarget) {
          expect(find.byType(CoachScreen), findsNothing);
          expect(find.byType(SnackBar), findsOneWidget);
          await t.pump(const Duration(seconds: 5));
          await t.pumpAndSettle();
        }
      }
      final chat = t.widget<CoachScreen>(find.byType(CoachScreen));
      expect(chat.initialMessage, 'Edited question');
      expect(chat.startNewSession, isTrue);
    },
  );

  testWidgets('W27 shared entry is limited to measurement details', (t) async {
    final config = _Ready();
    addTearDown(config.dispose);
    final app = await pumpLiveGuideApp(
      t,
      home: const Scaffold(),
      repo: _Repo(),
      coachConfig: config,
    );
    for (final page in const [
      ReadinessDetail(data: ReadinessData()),
      DayStrainDetail(data: DayStrainData()),
      SleepDetail(data: SleepData()),
    ]) {
      app.navigator.push(MaterialPageRoute<void>(builder: (_) => page));
      await t.pumpAndSettle();
      await _reach(t, find.text('Ask the coach'));
      app.navigator.pop();
      await t.pumpAndSettle();
    }
    app.navigator.push(
      MaterialPageRoute<void>(builder: (_) => const JournalFindings(rows: [])),
    );
    await t.pumpAndSettle();
    await t.drag(find.byType(Scrollable).first, const Offset(0, -1800));
    await t.pumpAndSettle();
    expect(find.text('Ask the coach'), findsNothing);
  });
}
