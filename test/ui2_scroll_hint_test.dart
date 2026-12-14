// Five named destinations remain visible on a phone. Other overflow rows
// show a scroll cue only while they have more content to reveal.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

/// Use a portable font under the family's actual name in the product theme.
Future<void> _loadType() async {
  final loader = FontLoader(F.cap.fontFamily!);
  for (final file in Directory('assets/fonts/Manrope').listSync().whereType<File>()) {
    if (file.path.endsWith('.ttf')) {
      loader.addFont(file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
    }
  }
  await loader.load();
}

Widget _harness(Widget child, {double scale = 1.0}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  builder: (c, content) => MediaQuery(
    data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
    child: content!,
  ),
  home: Scaffold(body: Center(child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: S.x4),
    child: SizedBox(height: S.tap, child: ScrollHint(child: child)),
  ))),
);

ListView _pills(int n) => ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: n,
      separatorBuilder: (_, _) => const SizedBox(width: S.x2),
      itemBuilder: (_, i) => Pill('Tab $i', C.blue),
    );

/// A phone, not the 800 pt default surface. The whole question is what fits,
/// so the width the widgets are handed has to be a width we ship to.
void _phone(WidgetTester t, [double width = 390]) {
  t.view.physicalSize = Size(width * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  setUpAll(_loadType);

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('all five destinations stay reachable at ${width.round()} pt', (t) async {
      _phone(t, width);
      const names = ['Mind', 'Sleep plan', 'Habits', 'Medication', 'Cycle'];
      for (final scale in [1.0, 2.0, 3.1]) {
        var selected = 0;
        await t.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: StatefulBuilder(builder: (_, setState) => SubTabs(names, selected,
                (i) => setState(() => selected = i))),
          )),
        ));
        await t.pumpAndSettle();
        for (final name in names) {
          expect(find.text(name).hitTestable(), findsOneWidget);
        }
        await t.tap(find.text(names.last));
        await t.pumpAndSettle();
        expect(selected, 4);
      }
    });
  }

  group('ScrollHint is honest', () {
    testWidgets('draws nothing at all when the content fits', (t) async {
      _phone(t);
      await t.pumpWidget(_harness(_pills(2)));
      await t.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
    });

    testWidgets('marks the edge when the content does not fit', (t) async {
      _phone(t);
      await t.pumpWidget(_harness(_pills(12)));
      await t.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
    });

    testWidgets('and is gone once you reach the end', (t) async {
      _phone(t);
      await t.pumpWidget(_harness(_pills(12)));
      await t.pumpAndSettle();
      await t.fling(find.byType(ScrollHint), const Offset(-2000, 0), 4000);
      await t.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
    });

    // The bug the first draft of this widget shipped, caught here rather than
    // on a phone. Lifting the mask off the tree when the hint has nothing to
    // say moves the scrollable to a different slot, which remounts it on a
    // fresh ScrollPosition at offset 0 — so reaching the end of the row threw
    // you back to the start of it, and the hint reappeared because there was
    // once again content off the edge. The row must not move when the hint
    // goes away.
    testWidgets('keeps its place when the hint goes away', (t) async {
      _phone(t);
      await t.pumpWidget(_harness(_pills(12)));
      await t.pumpAndSettle();
      await t.fling(find.byType(ScrollHint), const Offset(-2000, 0), 4000);
      await t.pumpAndSettle();
      final at = t.state<ScrollableState>(find.byType(Scrollable)).position;
      expect(at.extentAfter, 0, reason: 'the row sprang back to the start');
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
    });

    testWidgets('appears when a text size pushes a fitting row over',
        (t) async {
      _phone(t);
      await t.pumpWidget(_harness(_pills(4)));
      await t.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
      await t.pumpWidget(_harness(_pills(4), scale: 3.1));
      await t.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
    });

    testWidgets('never takes a tap from the chip underneath', (t) async {
      _phone(t);
      var tapped = -1;
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(),
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                height: S.tap,
                child: ScrollHint(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: 6,
                    separatorBuilder: (_, _) => const SizedBox(width: S.x2),
                    itemBuilder: (_, i) => Pressable(
                      onTap: () => tapped = i,
                      child: SizedBox(
                          width: 300,
                          child: Center(child: Pill('Tab $i', C.blue))),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      // The last pixel of the row, where the chevron sits. The items are wide
      // enough that this cannot land in a separator, so a miss here is the
      // overlay eating the touch and nothing else.
      final box = t.getRect(find.byType(ScrollHint));
      await t.tapAt(Offset(box.right - 1, box.center.dy));
      await t.pumpAndSettle();
      expect(tapped, isNot(-1), reason: 'the overlay swallowed the tap');
    });
  });
}
