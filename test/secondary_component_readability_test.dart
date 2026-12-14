import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/state/clock_format.dart';
import 'package:openstrap_edge/state/locale_controller.dart';
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/screens/findings_log.dart';
import 'package:openstrap_edge/ui2/screens/naps.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';

Future<void> _show(WidgetTester t, Widget child, double scale) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Rect _whole(WidgetTester t, Finder text) {
  expect(text, findsOneWidget);
  expect(t.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
  return t.getRect(text);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  final de = lookupAppLocalizations(const Locale('de'));
  for (final scale in [1.0, 2.0]) {
    testWidgets('Export and sent health values at ${scale}x', (t) async {
      final locale = LocaleController.seed('de')..useForPresentation();
      addTearDown(locale.dispose);
      addTearDown(t.view.reset);
      final fixtures = galleryCases();
      await _show(t, fixtures['share_card_story']!, scale);
      final distance = _whole(t, find.text('12,42'));
      final stats = _whole(t, find.text('ZEIT'));
      expect(stats.top - distance.bottom, inInclusiveRange(0, 60));
      _whole(t, find.text(de.activitySummaryGain.toUpperCase()));

      await _show(t, fixtures['coach_sent_payload']!, scale);
      final label = _whole(t, find.text(de.coachSkinTempZ));
      final value = _whole(t, find.text('−0,4'));
      if (scale == 2) {
        expect(value.top, greaterThanOrEqualTo(label.bottom));
      } else {
        expect(value.left, greaterThan(label.right));
      }
      expect(find.textContaining('()'), findsNothing);
    });

    testWidgets(
      'Two measured explanations and the nap and finding states at ${scale}x',
      (t) async {
        final clock = ClockFormatController.seed(ClockFormat.h24);
        addTearDown(clock.dispose);
        addTearDown(t.view.reset);
        final fixtures = galleryCases();
        await _show(t, fixtures['nap_unjudged']!, scale);
        final date = MaterialLocalizations.of(t.element(find.byType(NapUnjudged)))
            .formatShortMonthDay(DateTime(2026, 8, 16));
        _whole(t, find.text('$date\n${de.napsNoReadingBody}'));
        expect(find.textContaining('Hz'), findsNothing);
        await _show(t, fixtures['nap_row_none']!, scale);
        _whole(t, find.text(date));

        await _show(t, fixtures['finding_row']!, scale);
        _whole(t, find.text(de.findingIllnessDetail));
        final spoken = t.getSemantics(find.byType(FindingRow)).label;
        expect(
          RegExp(RegExp.escape(de.findingIllnessDetail)).allMatches(spoken),
          hasLength(1),
        );

        await _show(t, fixtures['status_wear_gap']!, scale);
        _whole(t, find.text('${de.tabSleep} · ${de.homeRingNoSleep}'));
        _whole(t, find.text(de.supplementBandOffSpan('23:20', '02:14')));
        await _show(t, fixtures['status_wear_gap_after_pipeline']!, scale);
        final paragraphs = t
            .widget<Text>(find.textContaining('23:20'))
            .data!
            .split('\n');
        expect(paragraphs, hasLength(2));
        expect(paragraphs.first, de.cleanBeatCounts(12, 20));
        expect(paragraphs.last, contains('02:14'));
      },
    );

    testWidgets(
      'One invitation, separate device status and both signal sources at ${scale}x',
      (t) async {
        addTearDown(t.view.reset);
        final fixtures = galleryCases();
        await _show(t, fixtures['community_nudge']!, scale);
        _whole(t, find.text(de.nudgeDiscordTitle));
        expect(find.text(de.nudgeDonateTitle), findsNothing);

        await _show(t, fixtures['source_row']!, scale);
        final sync = _whole(t, find.text(de.devicesSyncing));
        final battery = _whole(t, find.text('${de.devicesBattery} 18%'));
        expect(sync.overlaps(battery), isFalse);
        expect(find.textContaining(de.devicesBattery), findsOneWidget);

        await _show(t, fixtures['tier_row']!, scale);
        for (final (status, explanation) in [
          (de.devicesNothingHereYet, de.devicesTierBeatToBeatDetail),
          (de.sourceConfigured, de.devicesTierWristOpticalDetail),
        ]) {
          final tile = find.widgetWithText(ExpansionTile, status);
          final detail = find.descendant(of: tile, matching: find.text(explanation));
          final toggle = find.descendant(of: tile, matching: find.text(status));
          expect(detail, findsNothing);
          await t.ensureVisible(toggle);
          await t.tap(toggle.hitTestable());
          await t.pumpAndSettle();
          await t.ensureVisible(detail);
          final rect = _whole(t, detail);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(390));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(844));
          await t.ensureVisible(toggle);
          await t.tap(toggle.hitTestable());
          await t.pumpAndSettle();
          expect(detail, findsNothing);
        }
        expect(
          de.devicesTierWristOpticalDetail,
          contains('Pulsratenvariabilität (PRV)'),
        );
        expect(
          de.devicesTierBeatToBeatDetail,
          contains('Herzfrequenzvariabilität (HRV)'),
        );
      },
    );
  }

  for (final scale in [3.0, 3.1]) {
    testWidgets('ECG preview preserves both time bounds at ${scale}x', (
      t,
    ) async {
      addTearDown(t.view.reset);
      await _show(t, galleryCases()['ecg_preview']!, scale);
      _whole(t, find.text(de.ecgLivePreview));
      _whole(t, find.text('±1.000 ${de.presentationV}'));
      final start = _whole(t, find.text('−6 s'));
      final end = _whole(t, find.text('0 s'));
      expect(end.left, greaterThan(start.right));
      expect(end.right, lessThanOrEqualTo(390 - 16));
    });
  }

  testWidgets('Nap reasons are attributed only when recorded', (t) async {
    addTearDown(t.view.reset);
    for (final reason in ['unknown_cause', 'Sensorprüfung fehlgeschlagen']) {
      await _show(t, NapUnjudged(day: null, note: reason), 1);
      expect(find.text(de.napsNoReadingTitle), findsOneWidget);
      expect(find.text(de.napsNoReadingBody), findsNothing);
      expect(
        find.text(
          reason == 'unknown_cause'
              ? de.supplementNothingRecordedSaysWhyThis97026a
              : reason,
        ),
        findsOneWidget,
      );
    }
  });

  test('Missing intervals require an actual clean-beat shortfall', () {
    for (final note in [
      'need_input:name=nn_beats',
      'need_input:name=nn_beats,have=20,need=20',
      'need_input:name=nn_beats,have=24,need=20',
      'need_input:name=age,have=12,need=20',
    ]) {
      expect(cleanBeatShortfall(note), isNull);
    }
  });
}
