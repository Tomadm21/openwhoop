import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart' show clock, LapRows;
import 'package:openstrap_edge/ui2/grammar.dart' show Pressable;
import 'package:openstrap_edge/ui2/paint_activity.dart' show BreathRing;
import 'package:openstrap_edge/ui2/theme.dart';
import 'support/bundled_fonts.dart';

Future<GlobalKey> mount(
  WidgetTester t,
  String sport, {
  double scale = 1.3,
  bool draft = false,
  ActivityHost host = ActivityHost.none,
}) async {
  t.view
    ..physicalSize = const Size(375, 812)
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 59, bottom: 34)
    ..viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  LiveDraft.clear();
  addTearDown(LiveDraft.clear);
  final activity = activityByName(sport)!;
  if (draft) LiveDraft.begin(activity);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('de'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: buildTheme(Brightness.light),
        home: liveFor(activity, host: host),
      ),
    ),
  );
  await t.pump();
  return key;
}

Finder action(String label) =>
    find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);

Future<void> tap(WidgetTester t, Finder f) async {
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pump();
}

Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
  expect(t.takeException(), isNull);
  final out = Platform.environment['N10_BILDER'];
  if (out == null) return;
  await t.runAsync(() async {
    final dir = Directory(out);
    await dir.create(recursive: true);
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('${dir.path}/$name.png').writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

Future<void> revealHeart(
  WidgetTester t, GlobalKey key, String image, {
  String label = 'Keine Herzfrequenz',
}) async {
  final list = find.byType(ListView);
  final viewport = t.getRect(list);
  final heart = find.byType(LiveHeart);
  final finish = t.getRect(find.text('Beenden'));
  final distance = t.getRect(heart).bottom + 12 - viewport.bottom;
  if (distance > 0) {
    await t.drag(list, Offset(0, -distance - kTouchSlop));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
  }
  final rect = t.getRect(heart);
  expect(rect.top, greaterThanOrEqualTo(viewport.top));
  expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
  expect(t.getRect(find.text('Beenden')), finish);
  expect(rect.bottom, lessThan(finish.top));
  expect(find.descendant(of: heart, matching: find.text(label)).hitTestable(), findsOneWidget);
  await shot(t, key, image);
  if (distance > 0) {
    await t.drag(list, Offset(0, distance + kTouchSlop));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    final systemFont = File('/System/Library/Fonts/SFNS.ttf');
    if (systemFont.existsSync()) {
      final bytes = ByteData.sublistView(await systemFont.readAsBytes());
      for (final name in [
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF Pro Text',
        '.SF Pro Display',
        'Roboto',
      ]) {
        await (FontLoader(name)..addFont(Future.value(bytes))).load();
      }
    }
  });

  for (final sport in ['running', 'crossfit']) {
    testWidgets(
      '$sport pauses and resumes the same session clock',
      (t) async {
        final key = await mount(t, sport, draft: true);
        final draft = LiveDraft.current!;
        final shell = t.state<LiveShellState>(find.byType(LiveShell));
        await t.pump(const Duration(seconds: 2));
        expect(find.text('Beenden').hitTestable(), findsOneWidget);
        await shot(t, key, '$sport-01-aktiv');
        await tap(t, action('Pausieren'));
        expect(draft.pausedAt, isNotNull);
        await t.pump(const Duration(seconds: 3));
        final pausedElapsed = shell.elapsed;
        if (sport == 'running') {
          expect(find.text('Dauer · pausiert').hitTestable(), findsOneWidget);
        }
        if (sport == 'crossfit') expect(find.text('00:43'), findsOneWidget);
        await shot(t, key, '$sport-02-pausiert');
        await tap(t, action('Fortsetzen'));
        expect(draft.pausedAt, isNull);
        expect(draft.pauseSpansMs, hasLength(1));
        expect(find.text('Pausieren').hitTestable(), findsOneWidget);
        if (sport == 'running') {
          expect(find.text('Dauer').hitTestable(), findsOneWidget);
          expect(find.text('Dauer · pausiert'), findsNothing);
          // The persisted session clock reads wall time, even in a widget test.
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1150)),
          );
        }
        await t.pump(const Duration(seconds: 2));
        if (sport == 'running') {
          expect(shell.elapsed, greaterThan(pausedElapsed));
          expect(find.text(clock(shell.elapsed)).hitTestable(), findsOneWidget);
        } else {
          expect(find.text('00:41'), findsOneWidget);
        }
        await shot(t, key, '$sport-03-fortgesetzt');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'Yoga navigation and pose labels at ${scale}x',
      (t) async {
        final key = await mount(t, 'yoga', scale: scale);
        final previous = find.text('Vorherige');
        final next = find.text('Nächste Haltung');
        final ring = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BreathRing,
        );
        void layout(String pose) {
          expect(
            t.getRect(ring).bottom,
            lessThanOrEqualTo(t.getRect(find.text(pose)).top),
          );
          expect(
            t.getRect(ring).bottom,
            lessThan(t.getRect(find.textContaining('Halten ·')).top),
          );
          for (final button in [previous, next]) {
            final paragraph = t.renderObject<RenderParagraph>(button);
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: paragraph.text.toPlainText().length,
              ),
            );
            expect(boxes.map((b) => b.top).toSet(), hasLength(1));
          }
        }

        layout('Berg');
        await shot(t, key, 'yoga-$scale-01-berg');
        await tap(t, next);
        layout('Vorbeuge');
        await shot(t, key, 'yoga-$scale-02-vorbeuge');
        await revealHeart(t, key, 'yoga-$scale-puls');
        if (previous.hitTestable().evaluate().isEmpty) {
          await t.ensureVisible(previous);
          await t.pump();
        }
        await tap(t, previous);
        layout('Berg');
        await shot(t, key, 'yoga-$scale-03-zurueck');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'lap average uses positive completed splits until the next tap',
    (t) async {
      final key = await mount(t, 'swimming');
      final add = action('Bahn hinzufügen');
      final undo = find.text('Letzte Bahn löschen');
      final average = find.text('Ø Bahnzeit');
      expect(average, findsNothing);
      expect(find.textContaining('Becken 25 m'), findsOneWidget);
      await shot(t, key, 'schwimmen-01-start');
      await tap(t, add);
      expect(average, findsNothing);
      await tap(t, undo);
      await t.pump(const Duration(seconds: 24));
      await tap(t, add);
      await t.pump(const Duration(seconds: 8));
      expect(find.bySemanticsLabel('Ø Bahnzeit, 00:24'), findsOneWidget);
      expect(find.bySemanticsLabel('Zeit, 00:32'), findsOneWidget);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [24]);
      await shot(t, key, 'schwimmen-02-erste-bahn');
      await t.pump(const Duration(seconds: 22));
      await tap(t, add);
      await t.pump(const Duration(seconds: 5));
      expect(find.bySemanticsLabel('Ø Bahnzeit, 00:27'), findsOneWidget);
      expect(find.bySemanticsLabel('Zeit, 00:59'), findsOneWidget);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [24, 30]);
      await shot(t, key, 'schwimmen-03-zweite-bahn');
      await tap(t, undo);
      expect(find.bySemanticsLabel('Ø Bahnzeit, 00:24'), findsOneWidget);
      final pool = action('50-Meter-Becken');
      await t.ensureVisible(pool);
      await tap(t, pool);
      expect(find.textContaining('Becken 50 m'), findsOneWidget);
      await shot(t, key, 'schwimmen-04-becken');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final scale in [1.0, 1.3, 2.0]) {
    final percent = (scale * 100).round();
    testWidgets('N10 interval pauses in each phase at $percent%', (t) async {
      final key = await mount(t, 'crossfit', scale: scale, draft: scale == 2);
      final pause = action('Pausieren');
      final resume = action('Fortsetzen');
      Future<void> check(String phase, String remaining, String image) async {
        final label = find.text(phase);
        expect(find.text('Beenden').hitTestable(), findsOneWidget);
        for (final name in ['Beenden', phase.contains('pausiert') ? 'Fortsetzen' : 'Pausieren']) {
          final paragraph = t.renderObject<RenderParagraph>(find.text(name));
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: name.length),
          );
          expect(boxes.map((box) => box.top).toSet(), hasLength(1),
              reason: name);
        }
        expect(label.hitTestable(), findsOneWidget);
        expect(find.text(remaining).hitTestable(), findsOneWidget);
        expect(t.getRect(label).top, greaterThan(t.getRect(find.text(remaining)).bottom));
        await shot(t, key, 'intervall-$percent-$image');
      }

      await t.pump(const Duration(seconds: 2));
      await tap(t, pause);
      await t.pump(const Duration(seconds: 48));
      await check('Arbeit · pausiert', '00:43', '01-arbeit-pausiert');
      await tap(t, resume);
      await t.pump(const Duration(seconds: 2));
      await check('ARBEIT', '00:41', '02-arbeit-fortgesetzt');
      await t.pump(const Duration(seconds: 44));
      await tap(t, pause);
      await t.pump(const Duration(seconds: 32));
      await check('Erholung · pausiert', '00:27', '03-erholung-pausiert');
      await tap(t, resume);
      await t.pump(const Duration(seconds: 2));
      await check('ERHOLUNG', '00:25', '04-erholung-fortgesetzt');
      await t.pump(const Duration(seconds: 25));
      expect(find.text('ARBEIT'), findsOneWidget);
      expect(find.text('00:45'), findsOneWidget);
      await revealHeart(t, key, 'intervall-$percent-puls');
      await tap(t, pause);
      expect(find.text('Arbeit · pausiert').hitTestable(), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('N10 swim entries and pool choice at $percent%', (t) async {
      final key = await mount(t, 'swimming', scale: scale);
      final add = action('Bahn hinzufügen');
      final undo = find.text('Letzte Bahn löschen');
      final stroke = find.text('Schwimmstil wechseln');
      final list = find.byType(ListView);
      // Scroll in the same viewport a swimmer uses, with the transport pinned.
      Future<void> reveal(Finder target) async {
        for (var i = 0; i < 12; i++) {
          final view = t.getRect(list);
          final box = t.getRect(target);
          if (box.left >= view.left && box.top >= view.top &&
              box.right <= view.right && box.bottom <= view.bottom) {
            return;
          }
          await t.drag(list, Offset(0, box.top < view.top ? 120 : -120));
          await t.pump();
        }
        fail('Could not fully reveal $target');
      }

      bool canUndo() => t.widget<TextButton>(
        find.widgetWithText(TextButton, 'Letzte Bahn löschen'),
      ).onPressed != null;

      expect(canUndo(), isFalse);
      await t.tap(undo);
      await t.pump();
      expect(find.text('0 Bahnen · Kraul'), findsOneWidget);
      await shot(t, key, 'bahnen-$percent-01-start');
      await t.pump(const Duration(seconds: 24));
      await tap(t, add);
      expect(canUndo(), isTrue);
      await t.pump(const Duration(seconds: 30));
      await tap(t, add);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [24, 30]);
      for (final time in ['00:24', '00:30']) {
        expect(find.descendant(
          of: find.byType(LapRows), matching: find.text(time),
        ).hitTestable(), findsOneWidget);
      }
      final viewport = t.getRect(list);
      for (final control in [
        add, stroke, undo,
        for (final m in [20, 25, 33, 50]) action('$m-Meter-Becken'),
      ]) {
        final rect = t.getRect(control);
        expect(rect.top, greaterThanOrEqualTo(viewport.top));
        expect(rect.bottom, lessThanOrEqualTo(viewport.bottom), reason: 'control $control');
      }
      await shot(t, key, 'bahnen-$percent-02-beide-zeiten');
      await reveal(stroke);
      await shot(t, key, 'bahnen-$percent-02-aktionen');
      await tap(t, stroke);
      expect(find.text('2 Bahnen · Rücken'), findsOneWidget);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [24, 30]);
      final pool = action('50-Meter-Becken');
      await reveal(pool);
      expect(find.text('Länge für alle Bahnen').hitTestable(), findsOneWidget);
      // All choices are visible together, even with multiple completed laps.
      for (final len in [20, 25, 33, 50]) {
        final button = action('$len-Meter-Becken');
        expect(button.hitTestable(), findsOneWidget);
        expect(t.getSize(button).height, greaterThanOrEqualTo(S.tap));
      }
      await shot(t, key, 'bahnen-$percent-03-beckenwahl');
      await tap(t, pool);
      expect(find.textContaining('Becken 50 m'), findsOneWidget);
      expect(t.getSemantics(pool).flagsCollection.isSelected, ui.Tristate.isTrue);
      final result = t.widget<LiveShell>(find.byType(LiveShell)).result(54);
      expect(result.swimMetres, 100);
      expect(result.stroke, 'Back');
      expect(t.getRect(pool).bottom, lessThanOrEqualTo(viewport.bottom));
      await shot(t, key, 'bahnen-$percent-04-becken-gewaehlt');
      await reveal(find.byType(LapRows));
      expect(find.bySemanticsLabel('Ø Bahnzeit, 00:27'), findsOneWidget);
      await shot(t, key, 'bahnen-$percent-04b-zeiten');
      await reveal(undo);
      await tap(t, undo);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [24]);
      expect(find.text('1 Bahn · Rücken'), findsOneWidget);
      await reveal(find.text('1 Bahn · Rücken'));
      await shot(t, key, 'bahnen-$percent-05-korrigiert');
      await tap(t, undo);
      expect(canUndo(), isFalse);
      expect(find.byType(LapRows), findsNothing);
      await reveal(add);
      await tap(t, action('Pausieren'));
      expect(t.widget<Pressable>(add).onTap, isNull);
      await t.tap(add, warnIfMissed: false);
      await t.pump(const Duration(seconds: 8));
      expect(find.text('0 Bahnen · Rücken'), findsOneWidget);
      await tap(t, action('Fortsetzen'));
      await tap(t, add);
      expect(t.widget<LapRows>(find.byType(LapRows)).secs, [54]);
      await t.pump(const Duration(seconds: 21));
      await tap(t, add);
      await t.pump(const Duration(seconds: 26));
      await tap(t, add);
      final recent = find.byWidgetPredicate(
        (w) => w is LapRows && w.firstIndex == 1,
      );
      final earlier = find.byWidgetPredicate(
        (w) => w is LapRows && w.endIndex == 1,
      );
      expect(find.descendant(of: recent, matching: find.text('Bahn 3'))
          .hitTestable(), findsOneWidget);
      expect(find.descendant(of: earlier, matching: find.text('Bahn 1')),
          findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  for (final sport in ['yoga', 'crossfit']) {
    testWidgets('$sport displays the supplied pulse above session actions at 200%', (t) async {
      final key = await mount(t, sport, scale: 2,
        host: ActivityHost(feed: () => const LiveFeed(hr: 112, bandConnected: true)));
      if (sport == 'yoga') {
        await tap(t, find.text('Nächste Haltung'));
      } else {
        await t.pump(const Duration(seconds: 45));
        expect(find.text('ERHOLUNG'), findsOneWidget);
      }
      await revealHeart(t, key, '$sport-200-messwert', label: '112');
      expect(find.text('Keine Herzfrequenz'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  testWidgets(
    'Padel records the tapped point',
    (t) async {
      final key = await mount(t, 'padel');
      await shot(t, key, 'padel-01-start');
      await tap(t, action('Punkt für DU'));
      expect(find.text('1'), findsWidgets);
      await shot(t, key, 'padel-02-punkt');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
