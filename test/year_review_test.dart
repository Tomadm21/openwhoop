import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'package:openstrap_edge/ui2/screens/year_review.dart';
import 'package:openstrap_edge/ui2/screens/year_review_data.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;

final _today = DateTime(2026, 3, 30, 12);

YearReviewData _sample() => YearReviewData(
  through: _today,
  logs: {
    ReviewHabit.workout: ['2026-03-29', '2026-03-30'],
    ReviewHabit.water: ['2026-03-28'],
  },
  recovery: const [
    (date: '2026-03-28', value: 83, samples: 1, whoop: true),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  String language = 'de',
  double scale = 1,
  Future<YearReviewData> Function(int, DateTime)? load,
}) async {
  await tester.binding.setSurfaceSize(const Size(375, 750));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: ThemeData(platform: TargetPlatform.iOS),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: YearReviewPage(
      clock: () => _today,
      load: load ?? (_, _) async => _sample(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('year_review_test.db');
  });
  tearDownAll(LocalDb.close);

  test('calendar runs stop at gaps, year boundaries and the local cutoff', () {
    final history = HabitHistory([
      '2025-12-31', '2026-01-01', '2026-02-29', '2026-03-27',
      '2026-03-29', '2026-03-28', '2026-03-28', '2026-03-31',
    ], _today);
    expect(history.dates.length, 4);
    expect(history.longest,
        (start: '2026-03-27', end: '2026-03-29', length: 3));
    expect(history.throughEnd, isNull);
    expect(HabitHistory([], _today).longest, isNull);
    expect(HabitHistory([
      '2024-02-28', '2024-02-29', '2024-03-01',
    ], DateTime(2024, 3)).throughEnd?.length, 3);
    expect(HabitHistory([
      '2026-10-24', '2026-10-25', '2026-10-26',
    ], DateTime(2026, 10, 26)).throughEnd?.length, 3);
  });

  test('only visible, completed start days and valid journal entries count', () async {
    final db = await LocalDb.instance;
    Future<void> session(String id, DateTime start,
        {int hidden = 0, String status = 'done'}) async {
      final seconds = start.millisecondsSinceEpoch ~/ 1000;
      await db.insert('sessions', {
        'id': id, 'start_ts': seconds, 'end_ts': seconds + 600,
        'type': 'running', 'status': status, 'source': id,
        'private': hidden, 'created_at': seconds,
      });
    }
    await session('manual', DateTime(2026, 3, 28, 23, 55));
    await session('whoop', DateTime(2026, 3, 28, 23, 55));
    await session('private', DateTime(2026, 3, 27), hidden: 1);
    await session('open', DateTime(2026, 3, 26), status: 'live');
    await session('incomplete', DateTime(2026, 3, 30, 11, 55));
    await session('old', DateTime(2025, 12, 31, 23, 55));
    await LocalDb.putJournalMetrics('2026-03-28', const {
      'mood': JournalMetricValue(3.5),
      'water_ml': JournalMetricValue(0),
    });
    await LocalDb.putJournalMetrics('2026-03-30', const {
      'mood': JournalMetricValue(4),
      'water_ml': JournalMetricValue(99999),
    });
    await LocalDb.putJournalMetrics('2026-03-31', const {
      'mood': JournalMetricValue(5),
    });
    final review = await readYearReview(2026, _today);
    expect(review.habits[ReviewHabit.workout]!.dates, {'2026-03-28'});
    expect(review.habits[ReviewHabit.water]!.dates, {'2026-03-28'});
    expect(review.habits[ReviewHabit.mood]!.dates, {'2026-03-30'});
    final old = await readYearReview(2025, _today);
    expect(old.habits[ReviewHabit.workout]!.dates, {'2025-12-31'});
    expect(old.through, DateTime(2025, 12, 31));
  });

  test('sleep and recovery use one source per field, without estimates or today', () async {
    final db = await LocalDb.instance;
    Future<void> band(String date, double minutes,
        {String? source = 'band', String cls = 'ours'}) =>
        LocalDb.putDayResult(
          dayId: date,
          algoVersion: 1,
          payloadJson: '{}',
          windowJson: '{}',
          source: source,
          series: {'tst_min': minutes, 'readiness': 110},
          seriesMethod: (_) => (method: 'test', family: 'test', cls: cls),
        );
    await band('2026-03-20', 421);
    await band('2026-03-21', 400);
    await band('2026-03-22', 590, cls: 'estimated');
    await band('2026-03-23', 580, source: null);
    await band('2026-03-30', 700);
    for (final (date, field, value) in [
      ('2026-03-20', 'asleepMin', 510),
      ('2026-03-20', 'recovery', 0),
      ('2026-03-24', 'asleepMin', 380),
      ('2026-03-25', 'asleepMin', 1441),
      ('2026-03-30', 'recovery', 100),
    ]) {
      await db.insert('whoop_context', {
        'date': date, 'field': field, 'value': value,
      });
    }
    final review = await readYearReview(2026, _today);
    expect(review.sleep, [
      (date: '2026-03-20', value: 421.0, samples: 2, whoop: false),
      (date: '2026-03-24', value: 380.0, samples: 1, whoop: true),
    ]);
    expect(review.recovery.single,
        (date: '2026-03-20', value: 0.0, samples: 1, whoop: true));
  });

  testWidgets('DE 2x only shares the exact preview after confirmation', (tester) async {
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _pump(tester, scale: 2);
    expect(tester.widget<BigButton>(find.byType(BigButton)).onTap, isNull);
    await _tap(tester, find.text('Training · 2 Tage'));
    await _tap(tester, find.text('Wasser erfasst · 1 Tag'));
    expect(find.text('Vorschau (2)'), findsOneWidget);
    await _tap(tester, find.text('Wasser erfasst · 1 Tag'));
    await _tap(tester, find.text('Vorschau (1)'));
    final text = tester.widget<Text>(find.textContaining('Mein Jahr 2026')).data!;
    expect(text, contains('Training · 2 Tage'));
    expect(text, isNot(contains('Wasser')));
    expect(text, isNot(contains('Erholung')));
    expect(text, isNot(contains('WHOOP')));
    expect(calls, isEmpty);
    await _tap(tester, find.text('Teilen'));
    expect(calls.single.method, 'share');
    expect(calls.single.arguments['text'], text);
    expect(calls.single.arguments['originWidth'], greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('EN habits distinguish future dates, gaps and logged dates', (tester) async {
    await _pump(tester, language: 'en');
    await _tap(tester, find.text('Water logged'));
    await tester.ensureVisible(find.text('31'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mar 28, 2026, Logged'), findsOneWidget);
    expect(find.bySemanticsLabel('Mar 29, 2026, No entry'), findsOneWidget);
    expect(find.bySemanticsLabel('Mar 31, 2026, Upcoming'), findsOneWidget);
    await _tap(tester, find.byIcon(CupertinoIcons.chevron_left).last);
    expect(find.text('February 2026'), findsOneWidget);
    await tester.ensureVisible(find.text('28'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Feb 28, 2026, No entry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty years have no share action or invented streak', (tester) async {
    await _pump(tester, load: (_, now) async =>
        YearReviewData(through: now, logs: {}));
    expect(find.textContaining('keine passenden Einträge'), findsOneWidget);
    expect(find.byType(BigButton), findsNothing);
    expect(find.textContaining('0 Tage'), findsNothing);
    expect(find.text('Gewohnheiten'), findsOneWidget);
  });

  testWidgets('failed reads are retryable and old reads cannot replace a new year', (tester) async {
    var count = 0;
    final stale = Completer<YearReviewData>();
    await _pump(tester, load: (year, now) async {
      if (++count == 1) throw StateError('read failed');
      if (year == 2025) return stale.future;
      return _sample();
    });
    expect(find.text('Rückblick konnte nicht geladen werden.'), findsOneWidget);
    await _tap(tester, find.text('Erneut versuchen'));
    await _tap(tester, find.text('Training · 2 Tage'));
    // Keep the 2025 read open while switching back to this year.
    final previous = find.byIcon(CupertinoIcons.chevron_left).first;
    await tester.ensureVisible(previous);
    await tester.pumpAndSettle();
    await tester.tap(previous.hitTestable());
    await tester.pump();
    await tester.tap(find.byIcon(CupertinoIcons.chevron_right).hitTestable());
    await tester.pumpAndSettle();
    stale.complete(YearReviewData(through: DateTime(2025, 12, 31), logs: {}));
    await tester.pumpAndSettle();
    expect(find.text('Training · 2 Tage'), findsOneWidget);
    expect(find.text('Vorschau (0)'), findsOneWidget);
  });
}
