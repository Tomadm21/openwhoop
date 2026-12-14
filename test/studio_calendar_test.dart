import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/studio_calendar.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

void main() {
  Finder keyed(String id) => find.byKey(ValueKey(id));
  final month = keyed('calendar-month');
  final week = keyed('calendar-week');
  final toggle = keyed('calendar-toggle');

  Widget pinnedFrame({
    bool reduced = false,
    bool scrollAway = false,
    bool highContrast = false,
    Brightness brightness = Brightness.dark,
  }) => MaterialApp(
    theme: buildTheme(brightness).copyWith(platform: TargetPlatform.iOS),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: reduced, highContrast: highContrast),
      child: child!,
    ),
    home: Scaffold(
      body: Builder(
        builder: (c) => healthPage(
          c,
          'Training',
          trailing: const SizedBox.shrink(),
          children: [
            calendarHeader(
              studioCalendar(
                selected: DateTime(2026, 3, 18),
                last: DateTime(2026, 3, 31),
                onDay: (_) {},
              ),
              scrollAway: scrollAway,
            ),
            const SizedBox(height: 1800),
          ],
        ),
      ),
    ),
  );

  testWidgets('Home scrolls the calendar away and restores pull-to-expand', (t) async {
    await t.pumpWidget(pinnedFrame(scrollAway: true));
    final title = keyed('root-page-heading');
    final initial = t.getTopLeft(title);
    final position = t.state<ScrollableState>(find.bySubtype<Scrollable>().first).position;
    final start = t.getTopLeft(week).dy;
    position.jumpTo(30);
    await t.pump();
    expect(t.getTopLeft(week).dy, closeTo(start - 30, .01));
    position.jumpTo(310);
    await t.pump();
    expect(t.getTopLeft(title), initial);
    expect(toggle.hitTestable(), findsNothing);
    expect(week, findsNothing);
    position.jumpTo(0);
    await t.pump();
    expect(toggle.hitTestable(), findsOneWidget);
    await t.drag(week, const Offset(0, 100));
    await t.pumpAndSettle();
    expect(month, findsOneWidget);
    await t.drag(month, const Offset(0, -180));
    await t.pumpAndSettle();
    expect(week, findsOneWidget);
    expect(month, findsNothing);
  });

  testWidgets(
    'the selected week follows the reveal and reverses without jumping',
    (t) async {
      await t.pumpWidget(pinnedFrame());
      final selected = keyed('calendar-day-2026-03-18');
      final start = t.getCenter(selected).dy;
      final height = t.getSize(week).height;
      await t.tap(toggle);
      await t.pump();
      expect(t.getCenter(selected).dy, closeTo(start, .01));
      await t.pump(const Duration(milliseconds: 60));
      final halfway = t.getSize(month).height;
      expect(halfway, inExclusiveRange(height, height * 6));
      final middle = t.getCenter(selected).dy;
      expect(middle, inExclusiveRange(start, start + height * 3));
      await t.tap(toggle);
      await t.pump();
      expect(t.getSize(week).height, closeTo(halfway, .01));
      expect(t.getCenter(selected).dy, closeTo(middle, .01));
      await t.pump(const Duration(milliseconds: 60));
      expect(t.getSize(week).height, inExclusiveRange(height, halfway));
      expect(t.getCenter(selected).dy, inExclusiveRange(start, middle));
      await t.pump(Motion.base);
      expect(t.getSize(week).height, height);
      await t.pumpAndSettle();
      expect(t.getCenter(selected).dy, closeTo(start, .01));
      expect(keyed('calendar-day-2026-03-31'), findsNothing);
    },
  );

  testWidgets('a shorter month settles smoothly without a second expansion', (
    t,
  ) async {
    await t.pumpWidget(pinnedFrame());
    final row = t.getSize(week).height;
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(t.getSize(month).height, row * 6);
    await t.tap(keyed('calendar-month--1'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getSize(month).height, inExclusiveRange(row * 5, row * 6));
    await t.pumpAndSettle();
    expect(t.getSize(month).height, row * 5);
    await t.tap(toggle);
    await t.pump();
    expect(t.getSize(week).height, row * 5);
    await t.pump(Motion.base);
    expect(t.getSize(week).height, closeTo(row, .01));
    await t.pumpAndSettle();
    expect(t.getSize(week).height, row);
  });

  testWidgets('a short pull previews the month, then returns to the week', (
    t,
  ) async {
    await t.pumpWidget(pinnedFrame());
    final height = t.getSize(week).height;
    final finger = await t.startGesture(const Offset(160, 400));
    await finger.moveBy(const Offset(0, 20));
    await finger.moveBy(const Offset(0, 12));
    await t.pump();
    expect(t.getSize(week).height, inExclusiveRange(height, height * 2));
    await finger.up();
    await t.pumpAndSettle();
    expect(t.getSize(week).height, height);
    expect(month, findsNothing);
  });

  testWidgets('reduced motion switches directly, high contrast stays opaque', (
    t,
  ) async {
    await t.pumpWidget(pinnedFrame(reduced: true, highContrast: true));
    final height = t.getSize(week).height;
    await t.tap(toggle);
    await t.pump();
    expect(t.getSize(month).height, height * 6);
    await t.tap(toggle);
    await t.pump();
    expect(t.getSize(week).height, height);
    await t.dragFrom(const Offset(200, 400), const Offset(0, -140));
    await t.pumpAndSettle();
    final glass = find
        .ancestor(of: week, matching: find.byType(BackdropFilter))
        .first;
    expect(t.widget<BackdropFilter>(glass).enabled, isFalse);
    expect(
      t
          .widget<ColoredBox>(
            find.descendant(of: glass, matching: find.byType(ColoredBox)).first,
          )
          .color
          .a,
      1,
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'calendar and heading gradually tint while scrolling, $brightness',
      (t) async {
        await t.pumpWidget(pinnedFrame(brightness: brightness));
        final position = t
            .state<ScrollableState>(find.bySubtype<Scrollable>().first)
            .position;
        double tint(Finder owner) {
          final glass = find.ancestor(
            of: owner,
            matching: find.byType(BackdropFilter),
          );
          expect(glass, findsOneWidget);
          return t
              .widget<ColoredBox>(
                find
                    .descendant(of: glass, matching: find.byType(ColoredBox))
                    .first,
              )
              .color
              .a;
        }

        final calendar = week;
        final title = keyed('root-page-heading');
        final bar = find.byType(PinnedHeaderSliver);
        final shared = find.descendant(
          of: bar,
          matching: find.byType(BackdropFilter),
        );
        expect(shared, findsOneWidget);
        for (final part in [title, calendar]) {
          expect(find.descendant(of: shared, matching: part), findsOneWidget);
        }
        expect(tint(calendar), 0);
        position.jumpTo(12);
        await t.pump();
        final partial = tint(calendar);
        expect(partial, greaterThan(0));
        expect(tint(title), closeTo(partial, .01));
        position.jumpTo(200);
        await t.pump();
        expect(tint(calendar), greaterThan(partial));
        expect(tint(title), closeTo(tint(calendar), .01));
        expect(
          tint(calendar),
          lessThan(P(brightness == Brightness.dark).glassBar.a),
        );
        position.jumpTo(0);
        await t.pump();
        expect(tint(calendar), 0);
      },
    );
  }

  Widget frame(List<DateTime> tapped, {bool bounce = false}) {
    return MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: StudioFade(
          child: SizedBox(
            width: 320,
            child: ListView(
              physics: bounce
                  ? const BouncingScrollPhysics()
                  : const ClampingScrollPhysics(),
              children: [
                MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 667),
                    textScaler: TextScaler.linear(2),
                  ),
                  child: studioCalendar(
                    selected: DateTime(2024, 3, 1),
                    first: DateTime(2024, 2, 15),
                    last: DateTime(2024, 3, 1),
                    enabled: (d) => d.day != 27,
                    onDay: tapped.add,
                  ),
                ),
                const SizedBox(height: 1500),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'a pull opens the whole month, only selecting a valid date commits it',
    (t) async {
      final tapped = <DateTime>[];
      await t.pumpWidget(frame(tapped));
      expect(week, findsOneWidget);
      expect(keyed('calendar-day-2024-02-26'), findsOneWidget);
      await t.drag(toggle, const Offset(0, 100));
      await t.pumpAndSettle();
      expect(month, findsOneWidget);
      expect(keyed('calendar-day-2024-03-31'), findsOneWidget);
      await t.tap(keyed('calendar-day-2024-03-02'));
      await t.drag(month, const Offset(120, 0));
      await t.pumpAndSettle();
      expect(keyed('calendar-day-2024-02-29'), findsOneWidget);
      await t.tap(keyed('calendar-month--1'));
      await t.tap(keyed('calendar-day-2024-02-14'));
      await t.tap(keyed('calendar-day-2024-02-27'));
      expect(tapped, isEmpty);
      await t.tap(keyed('calendar-day-2024-02-29'));
      await t.pumpAndSettle();
      expect(tapped, [DateTime(2024, 2, 29)]);
      expect(week, findsOneWidget);
      await t.tap(toggle);
      await t.pumpAndSettle();
      await t.drag(month, const Offset(0, -100));
      await t.pumpAndSettle();
      expect(week, findsOneWidget);
      expect(tapped, hasLength(1));
    },
  );

  testWidgets('the last week remains selectable in landscape', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(812, 375);
    addTearDown(t.view.reset);
    DateTime? picked;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(
          Brightness.dark,
        ).copyWith(platform: TargetPlatform.iOS),
        home: Scaffold(
          body: Builder(
            builder: (c) => healthPage(
              c,
              'Training',
              trailing: const SizedBox.shrink(),
              children: [
                calendarHeader(
                  studioCalendar(
                    selected: DateTime(2026, 3, 8),
                    last: DateTime(2026, 3, 31),
                    onDay: (day) => picked = day,
                  ),
                ),
                const SizedBox(height: 1800),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(month, findsOneWidget);
    await t.drag(keyed('calendar-grid-2026-3'), const Offset(0, -250));
    await t.pumpAndSettle();
    await t.tap(keyed('calendar-day-2026-03-31').hitTestable());
    await t.pumpAndSettle();
    expect(picked, DateTime(2026, 3, 31));
    expect(week, findsOneWidget);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'pinned week and immediate collapse while dragging on $platform',
      (t) async {
        await t.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark).copyWith(platform: platform),
            home: Scaffold(
              body: Builder(
                builder: (c) => healthPage(
                  c,
                  'Training',
                  trailing: const SizedBox.shrink(),
                  children: [
                    calendarHeader(
                      studioCalendar(
                        selected: DateTime(2026, 3, 8),
                        last: DateTime(2026, 3, 31),
                        onDay: (_) {},
                      ),
                    ),
                    const Text('A'),
                    const SizedBox(height: 1800),
                  ],
                ),
              ),
            ),
          ),
        );
        final top = t.getTopLeft(week);
        const body = Offset(196, 625);
        await t.dragFrom(body, const Offset(0, -340));
        await t.pumpAndSettle();
        expect(t.getTopLeft(week), top);
        expect(week.hitTestable(), findsOneWidget);
        expect(find.text('A').hitTestable(), findsNothing);
        await t.dragFrom(body, const Offset(0, 600));
        await t.pumpAndSettle();
        expect(week, findsOneWidget);
        await t.dragFrom(body, const Offset(0, 100));
        await t.pumpAndSettle();
        expect(month, findsOneWidget);
        final finger = await t.startGesture(body);
        await finger.moveBy(const Offset(0, -26));
        await finger.moveBy(const Offset(0, -6));
        await t.pump();
        expect(week, findsOneWidget);
        expect(month, findsNothing);
        await finger.up();
        await t.pumpAndSettle();
        expect(t.getTopLeft(week), top);
      },
    );
  }

  for (final bounce in [true, false]) {
    testWidgets(
      'returning to top requires a fresh pull to open, bounce=$bounce',
      (t) async {
        final taps = <DateTime>[];
        await t.pumpWidget(frame(taps, bounce: bounce));
        Future<void> drag(double dy) async {
          await t.dragFrom(const Offset(160, 320), Offset(0, dy));
          await t.pumpAndSettle();
        }

        await t.drag(week, const Offset(0, -100));
        await t.pumpAndSettle();
        expect(
          t.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
          greaterThan(0),
        );
        await drag(230);
        expect(week, findsOneWidget);
        await drag(200);
        expect(month, findsOneWidget);
        expect(taps, isEmpty);
      },
    );
  }
}
