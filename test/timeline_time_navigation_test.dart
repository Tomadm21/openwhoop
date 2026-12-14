import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/clock_format.dart';
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/onboarding/welcome.dart';
import 'package:openstrap_edge/ui2/screens/day_timeline.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';

void main() {
  setUpAll(loadFonts);

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    ClockFormatController.seed(ClockFormat.h24);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(
          Brightness.light,
        ).copyWith(platform: TargetPlatform.iOS),
        locale: const Locale('de'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
            textScaler: TextScaler.linear(2),
            alwaysUse24HourFormat: true,
          ),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'the time index lands on the actual event without scrolling the chronology',
    (t) async {
      await show(
        t,
        Scaffold(body: ListView(children: [galleryCases()['timeline_day']!])),
      );
      final title = find.text('Fußball');
      expect(title.hitTestable(), findsNothing);
      await t.tap(find.text('Zur Uhrzeit springen'));
      await t.pumpAndSettle();
      final option = find.widgetWithText(OutlinedButton, 'Fußball');
      expect(find.descendant(of: option, matching: find.text('18:05')), findsOneWidget);
      await t.ensureVisible(option);
      await t.tap(option);
      await t.pumpAndSettle();
      expect(title.hitTestable(), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('events in the same minute each jump to their own row', (t) async {
    final at = DateTime(2026, 8, 14, 18, 5).millisecondsSinceEpoch ~/ 1000;
    await show(t, DayTimelineScreen(data: TimelineData(
      day: '2026-08-14',
      moments: [
        for (var i = 0; i < 12; i++)
          Moment(at: at + i, title: 'Ereignis $i', icon: Icons.timer),
      ],
    )));
    await t.tap(find.text('Zur Uhrzeit springen'));
    await t.pumpAndSettle();
    final option = find.widgetWithText(OutlinedButton, 'Ereignis 11');
    await t.ensureVisible(option);
    await t.tap(option);
    await t.pumpAndSettle();
    expect(find.text('Ereignis 11').hitTestable(), findsOneWidget);
    expect(find.text('Ereignis 0').hitTestable(), findsNothing);
  });

  testWidgets(
    'a chosen graph minute reads its own value and a missing minute stays absent',
    (t) async {
      final day = DateTime(2026, 8, 14).millisecondsSinceEpoch ~/ 1000;
      await show(
        t,
        DayTimelineScreen(
          data: TimelineData(
            day: '2026-08-14',
            graph: DayGraph(
              dayStart: day,
              hr: [for (var i = 0; i < 1440; i++) i == 1085 ? 132 : null],
              movement: [for (var i = 0; i < 1440; i++) i >= 900 && i < 960 ? null : 0],
            ),
          ),
        ),
      );
      Future<void> choose(int h, int min) async {
        await t.tap(find.textContaining('· Zur Uhrzeit springen'));
        await t.pumpAndSettle();
        t
            .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
            .onDateTimeChanged(DateTime(2000, 1, 1, h, min));
        await t.tap(find.text('Fertig'));
        await t.pumpAndSettle();
      }

      await choose(18, 5);
      expect(find.text('18:05 · 132 bpm').hitTestable(), findsOneWidget);
      final l = lookupAppLocalizations(const Locale('de'));
      final mean = find.text('${l.investigateMean} · 1 ${l.supplementMinb6c935}');
      expect(mean, findsOneWidget);
      await choose(15, 5);
      expect(mean, findsNothing);
      expect(
        find.text('15:05 · ${l.dayTimelineNotRecorded}').hitTestable(),
        findsOneWidget,
      );
      expect(find.text(l.dayTimelineZoomNoHr), findsOneWidget);
      expect(find.text('Messlücke · 15:00–16:00'), findsOneWidget);
      // Recorded inactivity without a pulse is not a full recording gap.
      await choose(14, 58);
      expect(find.text('14:58 · ${l.dayTimelineNotRecorded}'), findsOneWidget);
      expect(find.textContaining('Messlücke ·'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('a busy day narrows to the chosen hour before showing minutes', (
    t,
  ) async {
    final day = DateTime(2026, 8, 14).millisecondsSinceEpoch ~/ 1000;
    await show(
      t,
      DayTimelineScreen(
        data: TimelineData(
          day: '2026-08-14',
          moments: [
            for (final hour in [6, 18])
              for (var m = 0; m < 22; m++)
                Moment(
                  at: day + hour * 3600 + m * 60,
                  title: 'Event $hour/$m',
                  icon: Icons.timer,
                ),
          ],
        ),
      ),
    );
    await t.tap(find.text('Zur Uhrzeit springen'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, '18:05'), findsNothing);
    await t.tap(find.widgetWithText(ActionChip, '18:00 – 18:21'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, '06:05'), findsNothing);
    final minute = find.widgetWithText(OutlinedButton, '18:05');
    await t.ensureVisible(minute);
    await t.tap(minute);
    await t.pumpAndSettle();
    expect(find.text('Event 18/5').hitTestable(), findsOneWidget);
    final jump = find.text('Zur Uhrzeit springen');
    Scrollable.of(t.element(jump)).position.jumpTo(0);
    await t.pumpAndSettle();
    await t.tap(jump.hitTestable());
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'event 6/7');
    await t.pumpAndSettle();
    final named = find.widgetWithText(OutlinedButton, 'Event 6/7');
    expect(named, findsOneWidget);
    await t.tap(named);
    await t.pumpAndSettle();
    expect(find.text('Event 6/7').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'a failed WHOOP import names a supported header and opens file choice',
    (t) async {
      final l = lookupAppLocalizations(const Locale('de'));
      var chosen = 0;
      await show(
        t,
        Scaffold(
          body: ListView(
            children: [
              ImportReport(
                ImportOutcome(
                  source: 'cycles.csv',
                  unrecognisedColumns: 'timestamp, value',
                ),
                onChooseFile: () => chosen++,
              ),
            ],
          ),
        ),
      );
      expect(find.textContaining('Erholungswert %'), findsOneWidget);
      expect(find.textContaining('timestamp, value'), findsOneWidget);
      await t.ensureVisible(find.text(l.actionTryAnotherFile));
      await t.tap(find.text(l.actionTryAnotherFile));
      expect(chosen, 1);
    },
  );

  testWidgets('the two RMSSD values share one right edge at double text size', (
    t,
  ) async {
    await show(
      t,
      Scaffold(body: ListView(children: [galleryCases()['mono_table']!])),
    );
    final measured = find.text('61,4 ms'), reference = find.text('67,2 ms');
    expect(
      t.getTopRight(measured).dx,
      closeTo(t.getTopRight(reference).dx, .01),
    );
    expect(t.takeException(), isNull);
  });
}
