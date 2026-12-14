import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/nutrition_store.dart';
import 'package:openstrap_edge/data/whoop_coaching_history.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/growth_review.dart';
import 'package:openstrap_edge/ui2/activity/growth_review_card.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart'
    show ActivityResult, ActivitySummary, LoggedSet, StrengthRpePicker, clock;
import 'package:openstrap_edge/ui2/grammar.dart' show BigButton;
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/locale_controller.dart';
import 'package:openstrap_edge/ui2/screens/workout_screen.dart'
    show activityHost;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:openstrap_edge/ui2/health_icon.dart';
import 'package:openstrap_edge/ui2/theme.dart';

Widget _frame(Widget screen) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildTheme(Brightness.light),
  locale: const Locale('de'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: screen,
);

void main() {
  late Directory fixture;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest) {
      final loader = FontLoader(entry['family']);
      for (final font in entry['fonts']) {
        loader.addFont(rootBundle.load(font['asset']));
      }
      await loader.load();
    }
    final systemFont = File('/System/Library/Fonts/SFNS.ttf');
    if (systemFont.existsSync()) {
      final font = ByteData.sublistView(systemFont.readAsBytesSync());
      for (final family in [
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF Pro Text',
        '.SF Pro Display',
        'Roboto',
      ]) {
        await (FontLoader(family)..addFont(Future.value(font))).load();
      }
    }
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    fixture = await Directory.systemTemp.createTemp('strength-entry-');
    await databaseFactory.setDatabasesPath(fixture.path);
    LocalDb.dbName = 'training.db';
    await LocalDb.instance;
  });
  tearDownAll(() async {
    await LocalDb.close();
    await fixture.delete(recursive: true);
  });
  testWidgets(
    'edited weight, reps and effort reach the open session on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(LiveDraft.clear);
      final activity = activityByName('weight_training')!;
      LiveDraft.begin(activity);
      LiveDraft.current!.put('exercise_plan', ['bench_press']);
      const id = 'fixture-strength-session';
      final app = AppState.forTesting()
        ..activeWorkout = LiveWorkoutState(
          startTime: DateTime(2026, 12, 8, 10),
          targetKcal: 0,
          workoutId: id,
          type: activity.typeKey,
        );
      addTearDown(app.dispose);
      await tester.pumpWidget(
        _frame(LiveStrength(activity, onSets: activityHost(app).onSets)),
      );
      await tester.pumpAndSettle();
      final effort = find.bySemanticsLabel('RPE 8');
      final log = find.text('Satz erfassen');
      for (final finder in [
        find.text('Satz 1'),
        find.text('40'),
        effort,
        log,
      ]) {
        expect(finder.hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text('40'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '47,5');
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('WIEDERHOLUNGEN 8'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '11');
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();
      Tristate selected() => tester
          .getSemantics(effort)
          .getSemanticsData()
          .flagsCollection
          .isSelected;
      expect(selected(), Tristate.isFalse);
      await tester.tap(effort);
      await tester.pump();
      expect(selected(), Tristate.isTrue);
      expect(
        find.byWidgetPredicate(
          (w) => w is HealthIcon && w.icon == LucideIcons.check,
        ),
        findsOneWidget,
      );
      final beforeHelp = tester.getRect(log);
      await tester.tap(find.bySemanticsLabel('RPE erklärt'));
      await tester.pumpAndSettle();
      final help = AppLocalizations.of(tester.element(find.text('Fertig')))!.strengthRpeAnchors;
      expect(find.text(help), findsOneWidget);
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();
      expect(selected(), Tristate.isTrue);
      expect(tester.getRect(log), beforeHelp);
      await tester.runAsync(() async {
        await tester.tap(log);
        final saved = (await LocalDb.strengthSets(id)).single;
        expect(saved['exercise_key'], 'bench_press');
        expect(saved['load_kg'], 47.5);
        expect(saved['reps'], 11);
        expect(saved['rpe'], 8);
      });
      await tester.pump();
      await tester.tap(
        find.text(
          AppLocalizations.of(
            tester.element(find.byType(LiveStrength)),
          )!.activityLiveSkipRest,
        ),
      );
      await tester.pump();
      expect(selected(), Tristate.isFalse);
      expect(find.text('Satz 2').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 1.3]) {
    testWidgets(
      'guided rest confirms the saved set and advances at ${scale}x',
      (t) async {
        final locale = LocaleController.seed('de')..useForPresentation();
        addTearDown(locale.dispose);
        t.view
          ..physicalSize = scale == 1
              ? const Size(390, 844)
              : const Size(375, 812)
          ..devicePixelRatio = 1
          ..padding = const FakeViewPadding(top: 59, bottom: 34)
          ..viewPadding = const FakeViewPadding(top: 59, bottom: 34);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(LiveDraft.clear);
        final activity = activityByName('weight_training')!;
        LiveDraft.begin(activity);
        final sessionId = 'guided-strength-$scale';
        final app = AppState.forTesting()
          ..activeWorkout = LiveWorkoutState(
            startTime: LiveDraft.current!.startedAt,
            targetKcal: 0,
            workoutId: sessionId,
            type: activity.typeKey,
          );
        addTearDown(app.dispose);
        final host = activityHost(app);
        late Future<ActivityResult> finishResult;
        final capture = GlobalKey();
        final previous = LoggedSet(
          'leg_press',
          10,
          loadKg: 67.5,
          rpe: 9,
          at: DateTime(2026, 12, 1),
        );
        await t.pumpWidget(
          RepaintBoundary(
            key: capture,
            child: _frame(
              LiveStrength(
                activity,
                onFinish: (result) => finishResult = host.onFinish!(result),
                gymPlan: const ['leg_press', 'bench_press'],
                gymSets: 2,
                history: {
                  'leg_press': SetHistory(completed: [previous]),
                },
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final viewport = find.byType(ListView);
        void visible(Finder item) {
          expect(item.hitTestable(), findsOneWidget);
          final rect = t.getRect(item);
          expect(t.getRect(viewport).contains(rect.topLeft), isTrue);
          expect(rect.bottom, lessThanOrEqualTo(t.getRect(viewport).bottom));
        }

        Future<void> shot(String name) async {
          expect(t.takeException(), isNull);
          final out = Platform.environment['K03_BILDER'];
          if (out == null) return;
          await t.runAsync(() async {
            final dir = Directory('$out/${scale == 1 ? "standard" : "gross"}');
            await dir.create(recursive: true);
            final rb =
                capture.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await rb.toImage(pixelRatio: 2);
            try {
              final data = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              await File('${dir.path}/$name.png').writeAsBytes(
                data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              );
            } finally {
              image.dispose();
            }
          });
        }

        final choice = find.bySemanticsLabel('RPE 8');
        final save = find.text('Satz erfassen');
        final button = find.ancestor(
          of: save,
          matching: find.byType(BigButton),
        );
        void pinned() {
          final options = find.byKey(const ValueKey('live-exercise-options'));
          final rect = t.getRect(button);
          expect(button.hitTestable(), findsOneWidget);
          expect(options.hitTestable(), findsOneWidget);
          expect(t.getSize(options).shortestSide, greaterThanOrEqualTo(44));
          expect(rect.top, greaterThanOrEqualTo(t.getRect(viewport).bottom));
          expect(rect.bottom, lessThan(t.getRect(find.text('Beenden')).top));
        }
        pinned();
        final before = t.getRect(button);
        await t.drag(viewport, const Offset(0, -180));
        await t.pumpAndSettle();
        expect(t.getRect(button), before);
        pinned();
        await t.drag(viewport, const Offset(0, 300));
        await t.pumpAndSettle();
        expect(t.getRect(button), before);
        await t.tap(choice);
        await t.pump();
        await t.tap(find.bySemanticsLabel('RPE erklärt'));
        await t.pumpAndSettle();
        final help = AppLocalizations.of(t.element(find.text('Fertig')))!.strengthRpeAnchors;
        expect(find.text(help).hitTestable(), findsOneWidget);
        await t.tap(find.text('Fertig'));
        await t.pumpAndSettle();
        expect(t.getRect(button), before);
        expect(
          t.getSemantics(choice).getSemanticsData().flagsCollection.isSelected,
          Tristate.isTrue,
        );
        await shot('01-eingabe');
        await Scrollable.ensureVisible(t.element(save), alignment: 0.1);
        await t.tap(save);
        await t.pump();
        final skip = find.text('Pause überspringen');
        final extend = find.text('+30\u00a0s');
        final edit = find.text('Satz 1 bearbeiten');
        final first = find.text('Beinpresse · Satz 1');
        final next = find.text('ALS NÄCHSTES');
        for (final item in [
          first,
          find.text('67,5 kg × 10 eingetragen'),
          find.text('RPE 8'),
          edit,
          find.text('02:00'),
          skip,
          extend,
          next,
        ]) {
          visible(item);
        }
        expect(find.text('Satz 2'), findsNothing);
        for (final action in [extend, skip]) {
          final box = t.getRect(
            find.ancestor(of: action, matching: find.byType(BigButton)),
          );
          expect(box.height, greaterThanOrEqualTo(44));
          final paragraph = t.renderObject<RenderParagraph>(action);
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
          );
          expect(boxes.map((b) => b.top).toSet(), hasLength(1));
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        await shot('02-pause');
        await t.tap(extend);
        await t.pump();
        visible(find.text('02:30'));
        await shot('03-verlaengert');
        await t.pump(const Duration(seconds: 1));
        visible(find.text('02:29'));
        await t.tap(edit);
        await t.pumpAndSettle();
        await t.enterText(find.byType(EditableText).first, '52');
        await t.tap(find.text('Abbrechen'));
        await t.pumpAndSettle();
        visible(find.text('67,5 kg × 10 eingetragen'));
        await shot('04-abgebrochen');
        await t.tap(edit);
        await t.pumpAndSettle();
        await t.enterText(find.byType(EditableText).last, '11');
        final nine = find.widgetWithText(StrengthRpePicker, '9');
        await t.ensureVisible(
          find.descendant(of: nine, matching: find.text('9')),
        );
        await t.pump();
        final editedRpe = find.bySemanticsLabel('RPE 9');
        await t.tap(editedRpe);
        await t.pump();
        final firstChoice = t.getRect(find.bySemanticsLabel('RPE 6'));
        for (var value = 6; value <= 10; value++) {
          final box = t.getRect(find.bySemanticsLabel('RPE $value'));
          expect(box.top, firstChoice.top);
          expect(box.width, greaterThanOrEqualTo(44));
          expect(box.height, greaterThanOrEqualTo(44));
        }
        expect(
          t
              .getSemantics(editedRpe)
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          Tristate.isTrue,
        );
        await shot('05-bearbeiten');
        await t.tap(find.text('Speichern'));
        await t.pumpAndSettle();
        visible(find.text('67,5 kg × 11 eingetragen'));
        visible(find.text('RPE 9'));
        await shot('06-korrigiert');
        await t.tap(next);
        await t.pumpAndSettle();
        final hint = find.textContaining('Orientiere dich am letzten Satz');
        final countdown = find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^02:\d{2}$').hasMatch(w.data ?? ''),
        );
        visible(hint);
        visible(countdown);
        for (final action in [extend, skip]) {
          visible(find.ancestor(of: action, matching: find.byType(BigButton)));
        }
        expect(find.text('Beinpresse · Satz 2'), findsOneWidget);
        expect(find.text('Satz 2'), findsNothing);
        expect(find.text('Beinpresse'), findsNothing);
        await shot('07-empfehlung');
        final beforeExtension = t.widget<Text>(countdown).data!;
        await t.tap(extend);
        await t.pump();
        final parts = beforeExtension.split(':').map(int.parse).toList();
        visible(find.text(clock(parts.first * 60 + parts.last + 30)));
        await t.tap(skip);
        await t.pump();
        visible(find.text('Satz 2'));
        pinned();
        expect(
          t.getSemantics(choice).getSemanticsData().flagsCollection.isSelected,
          Tristate.isFalse,
        );
        await shot('08-zweiter-satz');
        await t.tap(save);
        await t.pump();
        visible(find.text('Beinpresse · Satz 2'));
        visible(find.text('RPE —'));
        visible(find.text('Bankdrücken · Satz 1'));
        expect(find.text('Satz 1 bearbeiten'), findsNothing);
        final saved = LiveDraft.current!.data['sets'] as List;
        expect(saved.map((s) => [s['k'], s['kg'], s['reps'], s['rpe']]), [
          ['leg_press', 67.5, 11, 9],
          ['leg_press', 67.5, 11, null],
        ]);
        await shot('09-ohne-rpe');
        await t.pump(const Duration(seconds: 120));
        visible(find.text('Bankdrücken'));
        visible(find.text('Satz 1'));
        expect(extend, findsNothing);
        await shot('10-naechste-uebung');
        final finish = find.text('Beenden');
        expect(finish.hitTestable(), findsOneWidget);
        await t.runAsync(() async {
          await t.tap(finish);
          final result = await finishResult;
          expect(result.sessionId, sessionId);
          expect((await LocalDb.session(sessionId))?['status'], 'done');
          final sets = await LocalDb.strengthSets(sessionId);
          expect(
            sets.map((s) => [s['exercise_key'], s['load_kg'], s['reps'], s['rpe']]),
            [
              ['leg_press', 67.5, 11, 9],
              ['leg_press', 67.5, 11, null],
            ],
          );
        });
        await t.pumpAndSettle();
        final summary = t.widget<ActivitySummary>(find.byType(ActivitySummary));
        expect(summary.result.strength.volumeKg, 1485);
        expect(find.text('Gesamtvolumen').hitTestable(), findsOneWidget);
        await shot('11-sitzung-abgeschlossen');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('deleting the only resting set returns to its exercise', (
    t,
  ) async {
    final activity = activityByName('weight_training')!;
    LiveDraft.begin(activity);
    addTearDown(LiveDraft.clear);
    await t.pumpWidget(
      _frame(
        LiveStrength(
          activity,
          gymPlan: const ['leg_press', 'bench_press'],
          gymSets: 1,
          history: {
            'leg_press': SetHistory(
              completed: [
                LoggedSet(
                  'leg_press',
                  10,
                  loadKg: 50,
                  at: DateTime(2026, 12, 1),
                ),
              ],
            ),
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Satz erfassen'));
    await t.pump();
    expect(find.text('Bankdrücken · Satz 1'), findsOneWidget);
    await t.tap(find.text('Satz 1 bearbeiten'));
    await t.pumpAndSettle();
    await t.tap(find.text('Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Löschen').last);
    await t.pumpAndSettle();
    expect(find.text('Beinpresse'), findsOneWidget);
    expect(find.text('Satz 1'), findsOneWidget);
    expect(find.text('Pause überspringen'), findsNothing);
    expect(LiveDraft.current!.data['sets'], isEmpty);
  });

  testWidgets('one disclosure opens the latest WHOOP journal answers', (
    tester,
  ) async {
    const review = GrowthReview(
      lifts: {},
      energy: NutrientMean(null, 0, 0),
      protein: NutrientMean(null, 0, 0),
      whoop: WhoopCoachingHistory('2026-12-08', {}, {}, [
        (date: '2026-12-08', question: 'Frage A', yes: true, note: 'Notiz'),
        (date: '2026-12-08', question: 'Frage B', yes: false, note: null),
        (date: '2026-12-07', question: 'Ältere Antwort', yes: true, note: null),
      ]),
    );
    await tester.pumpWidget(
      _frame(
        Scaffold(
          body: ListView(
            children: [
              GrowthReviewCard(
                review: review,
                advice: null,
                plan: const [],
                feeling: null,
                applied: false,
                failed: false,
                onRetry: () {},
                onNutrition: () {},
                onApply: (_) {},
                onFeeling: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      find.textContaining('kein Ernährungstag vollständig'),
      findsOneWidget,
    );
    expect(find.textContaining('0/7'), findsNothing);
    expect(find.text('Aufbaucoach'), findsNothing);
    expect(find.text('Frage A'), findsNothing);
    await tester.tap(find.text('Deine Verlaufsdaten'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpansionTile), findsOneWidget);
    expect(find.text('Frage A'), findsOneWidget);
    expect(find.text('Frage B'), findsOneWidget);
    expect(find.text('8. Dez. 2026 · Notiz'), findsOneWidget);
    expect(find.text('Ältere Antwort'), findsNothing);
  });
}
