import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openstrap_edge/coach/coach_db.dart';
import 'package:openstrap_edge/coach/coach_engine.dart';
import 'package:openstrap_edge/coach/local_coach.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/local_coach.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

class _Repo extends LocalRepository {
  _Repo({this.state = 'ready', this.prior = false, this.empty = false});
  final String state;
  final bool prior, empty;

  @override
  Future<Map<String, dynamic>> getToday() async => {
    'status': {
      'today_day': '2026-03-30',
      'overnight_state': state,
      'showing_prior_overnight': prior,
      'recovery_state': 'provisional',
    },
    if (!empty) ...{
      'daily': {'readiness': 79, 'readiness_provisional': 43, 'strain': 0},
      'sleep': {'duration_min': 420},
    },
  };
}

void main() {
  final now = DateTime(2026, 3, 30);
  const day = '2026-03-30';
  const recovery = LocalCoachTopic.recovery;
  const sleep = LocalCoachTopic.sleep;
  const strain = LocalCoachTopic.strain;

  test('guarded calendar window excludes today and leaves gaps empty', () async {
    String? sql;
    final week = await LocalCoachWeek.read(
      _Repo(),
      now: now,
      query: (query) async {
        sql = CoachDb.guardAndPrepare(query);
        return jsonEncode({
          'rows': [
            {'date': day, 'readiness': 2},
            {'date': '2026-03-29', 'readiness': 63, 'sleep_min': 405},
            {'date': '2026-03-28', 'readiness': -1, 'sleep_min': 0, 'strain': 22},
            {'date': '2026-03-23', 'strain': 10},
          ],
        });
      },
    );
    expect(sql, contains("FROM v_daily WHERE date >= '2026-03-24' AND date < '$day'"));
    expect(week.historyFailed, isFalse);
    expect(week.days.length, 7);
    expect(week.days[day], {recovery: 79, sleep: 420, strain: 0});
    expect(week.days['2026-03-29'], {recovery: 63, sleep: 405});
    expect(week.days['2026-03-28'], isEmpty);
    expect(week.days['2026-03-27'], isEmpty);
    expect(week.days.containsKey('2026-03-23'), isFalse);
  });

  test('prior or provisional night cannot supply today, SQL failure stays visible', () async {
    for (final repo in [_Repo(prior: true), _Repo(state: 'building')]) {
      final week = await LocalCoachWeek.read(
        repo,
        now: now,
        query: (_) async => '{"error":"failed"}',
      );
      expect(week.historyFailed, isTrue);
      expect(week.todayFailed, isFalse);
      expect(week.days[day], {strain: 0});
    }
  });

  test('keyless local model discovery omits authorization', () async {
    await http.runWithClient(() async {
      final models = await CoachEngine.fetchModels('http://localhost:11434/v1', '');
      expect(models, ['fake']);
    }, () => MockClient((req) async {
      expect(req.headers.containsKey('Authorization'), isFalse);
      expect(req.url.path, '/v1/models');
      return http.Response('{"data":[{"id":"fake"}]}', 200);
    }));
  });

  for (final de in [true, false]) {
    testWidgets('local answers, reload, empty state and setup ($de)', (t) async {
      var reads = 0;
      var settings = 0;
      var requests = 0;
      await http.runWithClient(() async {
        await t.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.dark),
          locale: Locale(de ? 'de' : 'en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: localCoachScreen(
            onSetup: () => settings++,
            load: () => LocalCoachWeek.read(
              _Repo(empty: reads++ > 0),
              now: now,
              query: (_) async => '{"rows":[]}',
            ),
          ),
        ));
        await t.pumpAndSettle();
        final question = find.text(de ? 'Wie ist meine Erholung?' : 'How is my recovery?');
        await t.tap(question);
        await t.pumpAndSettle();
        expect(find.text('$day · 79 / 100'), findsOneWidget);
        final reload = find.text(de ? 'Neu laden' : 'Reload');
        await t.ensureVisible(reload);
        await t.pumpAndSettle();
        await t.tap(reload);
        await t.pumpAndSettle();
        expect(find.textContaining(de ? 'Noch keine Werte' : 'No recovery'), findsOneWidget);
        expect(find.textContaining('79 / 100'), findsNothing);
        final setup = find.text(de ? 'KI-Chat einrichten' : 'Set up AI chat');
        await t.ensureVisible(setup);
        await t.pumpAndSettle();
        await t.tap(setup);
        expect(settings, 1);
        expect(requests, 0);
      }, () => MockClient((_) async {
        requests++;
        return http.Response('', 500);
      }));
    });
  }
}
