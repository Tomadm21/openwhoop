import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/start_card.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() {
  testWidgets('the whole row opens the picker and describes its choices', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              StartCard(
                label: 'Atemübung starten',
                count: 3,
                noun: 'Übungen',
                icon: CupertinoIcons.wind,
                accent: C.domMind,
                sub: 'Letzte Übung 5 min',
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Atemübung starten'), findsOneWidget);
    expect(find.text('3 Übungen'), findsOneWidget);
    expect(find.text('Letzte Übung 5 min'), findsOneWidget);
    await t.tap(find.text('3 Übungen'));
    expect(taps, 1);
  });
}
