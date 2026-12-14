import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ai/nightly_sweep.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/screens/screens.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:provider/provider.dart';

class _DailyRead extends LocalRepository {
  bool fail = true;
  int reads = 0;

  @override
  Future<List<String>> availableDays() async {
    reads++;
    if (fail) throw StateError('unreadable');
    return ['2026-05-20', '2026-05-19'];
  }

  @override
  Future<Map<String, dynamic>> getToday() async => {};

  @override
  Future<Map<String, dynamic>> getChart(
    String metric, {
    int? from,
    int? to,
    Set<String> signals = const {},
  }) async => {};
}

class _UnequalHistory extends _DailyRead {
  _UnequalHistory() {
    this.fail = false;
  }

  @override
  Future<Map<String, dynamic>> getChart(
    String metric, {
    int? from,
    int? to,
    Set<String> signals = const {},
  }) async {
    final days = switch (metric) {
      'resting_hr' => 15,
      'hrv' => 3,
      _ => 0,
    };
    return {
      'points': [
        for (var i = 0; i < days; i++)
          {
            't': DateTime(2026, 5, 20 - i, 12).millisecondsSinceEpoch ~/ 1000,
            'v': 50,
          },
      ],
    };
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: const Locale('de'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: child,
);

void main() {
  test(
    'only series with a current value and enough prior days qualify',
    () async {
      final data = await WhatChangedData.load(
        _UnequalHistory(),
        want: '2026-05-20',
      );
      expect(data.hadToday, isTrue);
      expect(data.longestHistory, 14);
      expect(data.metricsWithHistory, ['resting heart rate']);
      expect(data.findings, isEmpty);
    },
  );

  testWidgets('a failed day switch hides the previous findings until retry', (
    t,
  ) async {
    final repo = _DailyRead();
    final app = AppState.forTesting()..repo = repo;
    addTearDown(app.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: _app(
          const WhatChangedScreen(
            data: WhatChangedData(
              day: '2026-05-20',
              days: ['2026-05-20', '2026-05-19'],
              hadToday: true,
              findings: [
                SweepFinding(
                  key: 'rhr',
                  text:
                      'resting heart rate 62 bpm — the highest in 30 days (usually 50 bpm–56 bpm)',
                  z: 2.4,
                  high: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('62 bpm'), findsOneWidget);
    await t.tap(
      find.byWidgetPredicate(
        (w) => w is Pressable && w.semanticLabel == 'Vorheriger Tag',
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('62 bpm'), findsNothing);
    expect(find.text('Erneut versuchen'), findsOneWidget);
    repo.fail = false;
    await t.tap(find.text('Erneut versuchen'));
    await t.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.text('Erneut versuchen'), findsNothing);
    expect(find.textContaining('62 bpm'), findsNothing);
    expect(t.widget<DayNav>(find.byType(DayNav)).day, '2026-05-19');
  });

  testWidgets('same-day source and reading stay together with their unit', (
    t,
  ) async {
    await t.pumpWidget(
      _app(
        const Investigate(
          'resting_hr',
          data: InvestigateData(
            day: '2026-05-20',
            latestSeriesDay: '2026-05-20',
            importedFrom: 'whoop_export',
            series: [52, 54],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final source = find.ancestor(
      of: find.text('Aus WHOOP importiert'),
      matching: find.byType(MonoTable),
    );
    expect(
      find.descendant(of: source, matching: find.text('54,00 bpm')),
      findsOneWidget,
    );
  });

  testWidgets('a series without day provenance keeps its own reading date', (
    t,
  ) async {
    await t.pumpWidget(
      _app(
        const Investigate(
          'rhr',
          data: InvestigateData(
            day: '2026-05-20',
            latestSeriesDay: '2026-05-19',
            series: [52, 53],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('20. Mai 2026'), findsOneWidget);
    expect(find.text('Letzter Messwert · 19. Mai 2026'), findsOneWidget);
    expect(find.text('Auf diesem Smartphone berechnet'), findsNothing);
  });
}
