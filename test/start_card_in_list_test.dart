import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/start_card.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('start row in a narrow scrolling list at text scale $scale', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                StartCard(
                  label: 'Training starten',
                  count: 71,
                  noun: 'Aktivitäten',
                  icon: CupertinoIcons.play_fill,
                  accent: C.domMove,
                ),
              ],
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      final card = t.getRect(find.byType(StartCard));
      final title = t.getRect(find.text('Training starten'));
      final count = t.getRect(find.text('71 Aktivitäten'));
      expect(card.left, 16);
      expect(count.top, greaterThanOrEqualTo(title.bottom));
      expect(card.contains(count.bottomRight), isTrue);
      expect(card.height, greaterThanOrEqualTo(44));
    });
  }
}
