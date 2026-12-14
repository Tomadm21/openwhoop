import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/clock_format.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/poster.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/activity/share.dart';
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/theme.dart';

import 'support/bundled_fonts.dart';

Future<void> _show(WidgetTester t, Widget child, {double scale = 1}) async {
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildTheme(Brightness.light),
      home: Builder(
        builder: (c) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 358,
                child: RepaintBoundary(
                  key: const ValueKey('gallery-case'),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _capture(
  WidgetTester t,
  String id, {
  Finder? target,
  double pixelRatio = 2,
}) async {
  final directory = Platform.environment['POSTER_REVIEW_DIR'];
  if (directory != null) {
    final boundary = t.renderObject<RenderRepaintBoundary>(
      target ?? find.byKey(const ValueKey('gallery-case')),
    );
    await t.runAsync(() async {
      await Directory(directory).create(recursive: true);
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$directory/$id.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    // flutter_tester otherwise resolves the platform family to Ahem blocks.
    final systemFont = File('/System/Library/Fonts/SFNS.ttf');
    for (final family in {F.cap.fontFamily!, F.display.fontFamily!}) {
      final loader = FontLoader(family);
      if (Platform.isMacOS && systemFont.existsSync()) {
        loader.addFont(
          systemFont.readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      } else {
        for (final weight in [400, 500, 600, 700, 800]) {
          loader.addFont(
            rootBundle.load('assets/fonts/Manrope/Manrope-$weight.ttf'),
          );
        }
      }
      await loader.load();
    }
    double width(String sample) {
      final painter = TextPainter(
        text: TextSpan(text: sample, style: F.cap),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    expect(
      width('WWW'),
      greaterThan(width('iii') * 1.5),
      reason: 'Screenshots and measurements need proportional text glyphs.',
    );
  });

  for (final id in [
    'share_journey',
    'share_route',
    'share_strength',
    'share_laps',
    'share_interval',
    'share_flow',
    'share_match',
    'share_basic',
    'poster',
    'poster_bare',
    'poster_stat_row',
  ]) {
    testWidgets('export gallery case $id uses the recorded readings', (
      t,
    ) async {
      ClockFormatController.seed(ClockFormat.h24);
      addTearDown(ClockFormatController.debugReset);
      await _show(t, galleryCases()[id]!);
      await _capture(t, id);
      final card = find.byType(PosterCard);
      if (id == 'poster_stat_row') {
        expect(find.byType(PosterStatRow), findsNWidgets(3));
        for (final row in find.byType(PosterStatRow).evaluate()) {
          final name = find
              .descendant(
                of: find.byWidget(row.widget),
                matching: find.byType(Text),
              )
              .first;
          expect(
            t.widget<Text>(name).style!.fontSize,
            greaterThanOrEqualTo(13),
          );
        }
      } else {
        expect(t.getSize(card), const Size(kPosterW, kPosterW), reason: id);
        final result = t.widget<PosterCard>(card).r;
        final stats = posterStats(result, null, 'de');
        for (final stat in stats) {
          final name = find.byKey(ValueKey(stat.$1));
          final paragraph = t.renderObject<RenderParagraph>(
            find.descendant(of: name, matching: find.byType(RichText)),
          );
          final span = paragraph.text as TextSpan;
          final fontSize = paragraph.textScaler.scale(span.style!.fontSize!);
          final scale = paragraph.getTransformTo(null).getColumn(1).length;
          expect(
            fontSize * scale,
            greaterThanOrEqualTo(11.9),
            reason: '$id ${span.text}',
          );
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        if (result.avgHr != null) {
          expect(find.text('Ø HF'), findsOneWidget);
          expect(
            find.bySemanticsLabel('Durchschnittliche Herzfrequenz'),
            findsOneWidget,
          );
          expect(find.text('${result.avgHr}'), findsOneWidget);
        }
        if (result.route.length >= 2) {
          final map = find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is PosterMap,
          );
          final frame = t.getRect(map);
          expect(frame.width, greaterThan(125));
          expect(frame.height, greaterThan(95));
          expect(
            frame.bottom,
            lessThanOrEqualTo(
              t.getTopLeft(find.byKey(ValueKey(stats.first.$1))).dy + .01,
            ),
          );
        }
        if (id == 'poster_bare') {
          expect(stats, isEmpty);
          expect(find.text('Dauer'), findsOneWidget);
          expect(
            t.getCenter(find.text('15:00')).dy - t.getCenter(card).dy,
            inInclusiveRange(-30.0, 40.0),
          );
        }
        if (id == 'share_laps') {
          for (final text in [
            'GESAMTZEIT',
            '33:00',
            'Zeit · 8 Bahnen',
            '07:29',
            'Ø pro Bahn',
            '0:56',
            '/25 m',
            '200',
          ]) {
            expect(find.text(text), findsOneWidget, reason: text);
          }
        }
        final start = result.start;
        final hh = start.hour.toString().padLeft(2, '0');
        final mm = start.minute.toString().padLeft(2, '0');
        final stamp = find.textContaining(' • ');
        expect(t.widget<Text>(stamp).data, endsWith(' • $hh:$mm'));
        if (id == 'poster_bare') {
          expect(
            t.getTopLeft(stamp).dy - t.getBottomLeft(find.text('15:00')).dy,
            inInclusiveRange(0, 20),
          );
        }
        ClockFormatController.seed(ClockFormat.h12);
        await _show(t, galleryCases()[id]!);
        final hour = start.hour % 12 == 0 ? 12 : start.hour % 12;
        final period = start.hour < 12 ? 'AM' : 'PM';
        expect(t.widget<Text>(stamp).data, endsWith(' • $hour:$mm $period'));
        await _capture(t, '${id}_12h');
        if (id == 'share_match') {
          expect(find.text('Spielstand'), findsOneWidget);
          expect(find.text('6–4  ·  3–6  ·  7–5'), findsOneWidget);
        }
      }
    });
  }

  for (final (id, format) in [
    ('share_card', PosterFormat.post),
    ('share_card_photo', PosterFormat.post),
    ('share_card_story', PosterFormat.story),
  ]) {
    testWidgets('$id shows legible distance, pace and pulse units', (t) async {
      ClockFormatController.seed(ClockFormat.h24);
      addTearDown(ClockFormatController.debugReset);
      await _show(t, galleryCases()[id]!);
      final card = t.widget<PosterCard>(find.byType(PosterCard));
      expect(t.getSize(find.byType(PosterCard)), format.size);
      expect(find.text('12,42'), findsOneWidget);
      for (final unit in ['km', '/km', 'bpm']) {
        final text = find.text(unit);
        final paragraph = t.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        final style = (paragraph.text as TextSpan).style!;
        final scale = paragraph.getTransformTo(null).getColumn(1).length;
        expect(style.fontSize! * scale, greaterThanOrEqualTo(13), reason: unit);
      }
      await _capture(t, id);
      final sample = Platform.environment['POSTER_REVIEW_PHOTO'];
      if (id == 'share_card_photo' && sample != null) {
        final photo = MemoryImage(File(sample).readAsBytesSync());
        final example = t.widget<Image>(find.byType(Image)).image as ResizeImage;
        final resized = ResizeImage(photo, width: example.width, height: example.height, policy: example.policy);
        final context = t.element(find.byType(PosterCard));
        await t.runAsync(() => precacheImage(resized, context).timeout(const Duration(seconds: 10)));
        await _show(t, PosterCard(card.r, photo: photo));
        expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
        await _capture(t, 'share_card_photo_sample');
      }
    });
  }

  testWidgets(
    'the share sheet exports the measured swim in both clock preferences',
    (t) async {
      final swim = gallerySessions.firstWhere((r) => r.arch == Arch.laps);
      addTearDown(ClockFormatController.debugReset);
      for (final (format, time) in [
        (ClockFormat.h24, '12:15'),
        (ClockFormat.h12, '12:15 PM'),
      ]) {
        ClockFormatController.seed(format);
        await _show(t, ShareSheet(swim));
        final boundary = find.byWidgetPredicate(
          (w) => w is RepaintBoundary && w.child is PosterCard,
        );
        expect(t.getSize(boundary), PosterFormat.post.size);
        final texts = find.descendant(
          of: boundary,
          matching: find.byType(Text),
        );
        final labels = t
            .widgetList<Text>(texts)
            .map((text) => text.data)
            .nonNulls;
        expect(labels, containsAll(['07:29', '0:56', '/25 m', '33:00']));
        expect(labels.where((s) => s.endsWith(' • $time')), hasLength(1));
        await _capture(
          t,
          'teilen-schwimmen-${format.name}',
          target: boundary,
          pixelRatio: 3,
        );
      }
    },
  );

  testWidgets(
    'the tennis export places the recorded sets directly under the sport',
    (t) async {
      final match = gallerySessions.firstWhere((r) => r.arch == Arch.match);
      final score = find.text('6–4  ·  3–6  ·  7–5');
      final boundary = find.byWidgetPredicate(
        (w) => w is RepaintBoundary && w.child is PosterCard,
      );
      addTearDown(ClockFormatController.debugReset);
      for (final (clock, time) in [
        (ClockFormat.h24, '17:00'),
        (ClockFormat.h12, '5:00 PM'),
      ]) {
        ClockFormatController.seed(clock);
        await _show(t, ShareSheet(match, key: ValueKey(clock)));
        for (final format in PosterFormat.values) {
          if (format == PosterFormat.story) {
            await t.tap(find.text('Story'));
            await t.pumpAndSettle();
          }
          expect(t.getSize(boundary), format.size);
          expect(score, findsOneWidget);
          final sport = t.getRect(find.text('TENNIS'));
          final label = t.getRect(find.text('Spielstand'));
          final sets = t.getRect(score);
          expect(label.top - sport.bottom, inInclusiveRange(0, 8));
          expect(sets.top - label.bottom, inInclusiveRange(0, 8));
          for (final name in ['DAUER', 'Ø HF', 'KALORIEN']) {
            expect(t.getTopLeft(find.text(name)).dy, greaterThan(sets.bottom));
          }
          expect(sets.height, greaterThan(t.getSize(find.text('1:16:00')).height));
          expect(find.text('141'), findsOneWidget);
          expect(find.text('712'), findsOneWidget);
          expect(find.textContaining(' • $time'), findsOneWidget);
          await _capture(t, 'G173-${format.name}-${clock.name}',
              target: boundary, pixelRatio: 3);
        }
      }
    },
  );

  testWidgets(
    'a match without recorded scores prints only its duration in both formats',
    (t) async {
      final result = ActivityResult(
        activityByName('Tennis')!,
        start: DateTime(2026, 8, 8),
        duration: const Duration(minutes: 18),
      );
      for (final format in PosterFormat.values) {
        await _show(t, Center(child: PosterCard(result, format: format)));
        expect(find.text('Spielstand'), findsNothing);
        expect(find.text('Dauer'), findsOneWidget);
        expect(find.text('18:00'), findsOneWidget);
        expect(posterStats(result, null), isEmpty);
      }
      await _show(t, galleryCases()['poster_stat_row']!, scale: 2);
      for (final label in find.byType(PosterStatRow).evaluate()) {
        final text = find
            .descendant(
              of: find.byWidget(label.widget),
              matching: find.byType(Text),
            )
            .first;
        expect(
          t.renderObject<RenderParagraph>(text).didExceedMaxLines,
          isFalse,
        );
      }
    },
  );
}
