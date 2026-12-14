// The three month strips share one calendar day, gesture surface and reading.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/metric_detail.dart' show specOf;
import 'package:openstrap_edge/ui2/screens/month_grid.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/scrub_surface_laws.dart';

/// Oldest first, slot 29 is today. Slot i is below / inside / above by i % 3,
/// except slot 27, which has no value.
const _gapSlot = 27, _scrubSlot = 13; // 13 % 3 == 1 -> inside

Side? _side(int i) =>
    i == _gapSlot ? null : Side.values[(i % 3 == 0 ? 2 : (i % 3 == 1 ? 0 : 1))];

String _word(int slot) => switch (_side(slot)) {
  Side.inside => 'Usualforyou',
  Side.above => 'Aboveusual',
  Side.below => 'Belowusual',
  null => 'Novalue',
};

GridRow _row(
  String key, {
  int history = 40,
  DateTime? anchor,
  List<Side?>? cells,
}) => GridRow(
  spec: specOf(key),
  key: key,
  cells: cells ?? [for (var i = 0; i < kGridDays; i++) _side(i)],
  have: cells?.whereType<Side>().length ?? kGridDays - 1,
  historyDays: history,
  ranged: true,
  anchor: anchor ?? DateTime.now(),
);

/// A page with room to scroll above and below the grid.
Widget _page(List<GridRow> rows, {bool sideways = false}) {
  Widget grid = MonthGrid(rows);
  if (sideways) {
    grid = SingleChildScrollView(
      key: const ValueKey('sideways'),
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: 800, child: grid),
    );
  }
  return Scaffold(
    body: ListView(
      children: [
        const SizedBox(height: 300),
        grid,
        const SizedBox(height: 900),
      ],
    ),
  );
}

Future<void> _mount(WidgetTester t, double scale) async {
  phone(t, 390, 640);
  await t.pumpWidget(scaledApp(scale, _page([_row('readiness')])));
  await t.pumpAndSettle();
  // Controls: the grid is drawn.
  expect(find.text('Today'), findsOneWidget);
}

void main() {
  final rig = SurfaceRig(
    name: 'month grid',
    mount: _mount,
    plot: () => find.byType(Scrubber),
    slots: kGridDays,
    bars: true,
    scrubbed: _scrubSlot,
    gap: _gapSlot,
    gapValue: 'Novalue',
    valueAt: (slot) => '^${_word(slot)}',
  );
  defineSurfaceLaws(rig);

  testWidgets('all strips read one historical date, including its gaps', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    final anchor = DateTime(2026, 4, 2);
    final rows = [
      for (final (i, key) in kGridMetrics.indexed)
        _row(
          key,
          anchor: anchor,
          cells: [
            for (var slot = 0; slot < kGridDays; slot++)
              if (slot == 29 ||
                  (slot == 28 && i != 1) ||
                  (slot == 25 && i == 1))
                null
              else if (slot == 26)
                [Side.above, Side.inside, Side.below][i]
              else
                [Side.below, Side.inside, Side.above][i],
          ],
        ),
    ];
    phone(t, 390, 1200);
    await t.pumpWidget(scaledApp(1, _page(rows)));
    await t.pumpAndSettle();
    final slider = find.byType(Scrubber);
    final panel = find.byKey(panelKey);
    expect(slider, findsOneWidget);
    expect(panel, findsOneWidget);
    Finder inPanel(String text) =>
        find.descendant(of: panel, matching: find.text(text));
    expect(inPanel('LATEST · Wednesday, April 1, 2026'), findsOneWidget);
    expect(inPanel('No value'), findsNWidgets(2));
    expect(inPanel('Usual for you'), findsOneWidget);

    for (final key in kGridMetrics) {
      final box = t.getRect(find.byKey(ValueKey('grid-strip:$key')));
      await t.tapAt(
        Offset(box.left + box.width * 25.5 / kGridDays, box.center.dy),
      );
      await t.pumpAndSettle();
      expect(inPanel('SELECTED · Sunday, March 29, 2026'), findsOneWidget);
      expect(inPanel('Below usual'), findsOneWidget);
      expect(inPanel('No value'), findsOneWidget);
      expect(inPanel('Above usual'), findsOneWidget);
      final node = t.getSemantics(slider);
      expect(node.value, contains('March 29, 2026'));
      expect(node.value, contains('No value'));
      node.owner!.performAction(node.id, SemanticsAction.increase);
      await t.pumpAndSettle();
      expect(inPanel('SELECTED · Monday, March 30, 2026'), findsOneWidget);
      expect(inPanel('Usual for you'), findsOneWidget);
      final previous = find.byTooltip('Previous day');
      final next = find.byTooltip('Next day');
      Finder value(String key, String word) => find.descendant(
        of: find.byKey(ValueKey('grid-value:$key')),
        matching: find.text(word),
      );
      for (final (button, date, words) in [
        (
          previous,
          'Sunday, March 29',
          ['Below usual', 'No value', 'Above usual'],
        ),
        (
          next,
          'Monday, March 30',
          ['Above usual', 'Usual for you', 'Below usual'],
        ),
      ]) {
        await t.tap(button);
        await t.pumpAndSettle();
        expect(inPanel('SELECTED · $date, 2026'), findsOneWidget);
        for (final (i, key) in kGridMetrics.indexed) {
          expect(value(key, words[i]), findsOneWidget);
        }
      }
    }
    semantics.dispose();
  });

  testWidgets('day buttons stop at both ends of a window across New Year', (
    t,
  ) async {
    phone(t, 390, 1200);
    await t.pumpWidget(
      scaledApp(1, _page([_row('sleep', anchor: DateTime(2026, 1, 1))])),
    );
    await t.pumpAndSettle();
    final previous = find.byTooltip('Previous day');
    final next = find.byTooltip('Next day');
    IconButton button(Finder tooltip) => t.widget<IconButton>(
      find.ancestor(of: tooltip, matching: find.byType(IconButton)).first,
    );
    expect(button(next).onPressed, isNull);
    for (final direction in [previous, next]) {
      final size = t.getSize(direction);
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    }
    await t.tap(previous);
    await t.pumpAndSettle();
    expect(find.textContaining('December 31, 2025'), findsOneWidget);
    await t.tap(next);
    await t.pumpAndSettle();
    expect(find.textContaining('January 1, 2026'), findsOneWidget);
    final strip = t.getRect(find.byKey(const ValueKey('grid-strip:sleep')));
    await t.tapAt(Offset(strip.left + 1, strip.center.dy));
    await t.pumpAndSettle();
    expect(find.textContaining('December 3, 2025'), findsOneWidget);
    expect(button(previous).onPressed, isNull);
    await t.tap(next);
    await t.pumpAndSettle();
    expect(find.textContaining('December 4, 2025'), findsOneWidget);
    expect(button(previous).onPressed, isNotNull);
  });

  testWidgets('the painted cells leave room for their shared date marker', (
    t,
  ) async {
    phone(t, 390, 900);
    await t.pumpWidget(scaledApp(1, _page([_row('readiness')])));
    await t.pumpAndSettle();
    final area = t.getSize(find.byType(Scrubber));
    expect(area.height, greaterThanOrEqualTo(S.tap));
    expect(
      t.getSize(find.byKey(const ValueKey('grid-strip:readiness'))).height,
      greaterThan(22),
    );
  });

  testWidgets('a row without enough history draws no strip to scrub and no '
      'panel: nothing is invented', (t) async {
    phone(t, 390, 900);
    final waiting = GridRow(
      spec: specOf('sleep'),
      key: 'sleep',
      cells: List<Side?>.filled(kGridDays, null),
      have: 3,
      historyDays: 3,
      ranged: false,
      anchor: DateTime.now(),
    );
    await t.pumpWidget(scaledApp(1, _page([waiting, _row('readiness')])));
    await t.pumpAndSettle();
    expect(
      find.byType(Scrubber),
      findsOneWidget,
      reason: 'only the shaded row scrubs',
    );
    expect(find.byKey(panelKey), findsOneWidget);
  });

  group('inside a horizontal scroller', () {
    testWidgets('a vertical drag on the strip still scrolls the page and '
        'selects nothing', (t) async {
      phone(t, 390, 640);
      await t.pumpWidget(
        scaledApp(1, _page([_row('readiness')], sideways: true)),
      );
      await t.pumpAndSettle();
      final strip = find.byType(Scrubber);
      expect(strip, findsOneWidget, reason: 'the strip has no Scrubber');
      final page = t
          .state<ScrollableState>(
            find
                .byWidgetPredicate(
                  (w) => w is Scrollable && w.axis == Axis.vertical,
                )
                .first,
          )
          .position;
      final before = page.pixels;
      // The strip is 800 wide in a 390 viewport: touch inside the viewport.
      final box = t.getRect(strip);
      await t.timedDragFrom(
        Offset(100, box.center.dy),
        const Offset(10, -120),
        const Duration(milliseconds: 350),
      );
      await t.pumpAndSettle();
      expect(page.pixels - before, greaterThan(40));
      expect(t.widget<Scrubber>(strip).value, isNull);
    });

    testWidgets('the scroller still moves from outside the strip, and the '
        'page does not', (t) async {
      phone(t, 390, 640);
      await t.pumpWidget(
        scaledApp(1, _page([_row('readiness')], sideways: true)),
      );
      await t.pumpAndSettle();
      // Control for the Scrubber, so this cannot pass on an unchanged grid and
      // then be broken by the change.
      expect(
        find.byType(Scrubber),
        findsOneWidget,
        reason: 'the strip has no Scrubber',
      );
      final side = t
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('sideways')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final page = t
          .state<ScrollableState>(
            find
                .byWidgetPredicate(
                  (w) => w is Scrollable && w.axis == Axis.vertical,
                )
                .first,
          )
          .position;
      final pageBefore = page.pixels;
      await t.drag(find.text('29 days ago'), const Offset(-120, 4));
      await t.pumpAndSettle();
      expect(side.pixels, greaterThan(40));
      expect(page.pixels, closeTo(pageBefore, 1));
    });
  });
}
