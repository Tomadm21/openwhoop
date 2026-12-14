import 'dart:io';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/muscle_soreness.dart';
import 'package:openstrap_edge/ui2/activity/soreness_sheet.dart';
import 'package:openstrap_edge/ui2/presentation.dart';
import 'package:openstrap_edge/ui2/theme.dart';

import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    final system = File('/System/Library/Fonts/SFNS.ttf');
    final bytes =
        await (system.existsSync()
                ? system
                : File('assets/fonts/Manrope/Manrope-400.ttf'))
            .readAsBytes();
    for (final family in [
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF Pro Text',
      '.SF Pro Display',
      'Roboto',
    ]) {
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  for (final (scale, brightness) in [
    (1.0, Brightness.light),
    (1.3, Brightness.dark),
    (2.0, Brightness.light),
    (3.1, Brightness.dark),
  ]) {
    testWidgets(
      'Muscle ratings support scrolling, selection and cancellation at ${scale}x',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = scale == 3.1
            ? const Size(320, 568)
            : const Size(360, 720);
        addTearDown(t.view.reset);
        final saves = <Map<MuscleArea, int?>>[];
        final focusTargets = <int>[];
        t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
          SystemChannels.accessibility,
          (message) async {
            if (message is Map && message['type'] == 'focus') {
              focusTargets.add(message['nodeId'] as int);
            }
            return null;
          },
        );
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: buildTheme(
              brightness,
            ).copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => showHealthSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      isDismissible: false,
                      enableDrag: false,
                      builder: (_) => SorenessSheet(
                        initial: const {
                          MuscleArea.back: 6,
                          MuscleArea.quads: 8,
                        },
                        onSave: (changes) async => saves.add(changes),
                      ),
                    ),
                    child: const Text('Öffnen'),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(Finder target) async {
          if (target.hitTestable().evaluate().isEmpty) {
            await Scrollable.ensureVisible(t.element(target), alignment: .5);
          }
          await t.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          await t.tap(target);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }

        Finder group(String name) => find.bySemanticsLabel(name);
        Finder option(String value) => find.widgetWithText(ChoiceChip, value);
        final save = find.widgetWithText(FilledButton, 'Speichern');
        final cancel = find.widgetWithText(TextButton, 'Abbrechen');
        await tap(find.text('Öffnen'));
        // Off-screen groups must still be reachable with their own name and value.
        final sheet = t.element(find.byType(SorenessSheet));
        final l = AppLocalizations.of(sheet)!;
        final list = find.descendant(
          of: find.byType(SorenessSheet),
          matching: find.byType(Scrollable),
        );
        for (final area in MuscleArea.values) {
          final row = find.byKey(ValueKey(area.name));
          await t.scrollUntilVisible(row, 160, scrollable: list);
          await t.ensureVisible(row);
          await t.pumpAndSettle();
          final node = t.getSemantics(group(areaName(area, l)));
          expect(
            node.getSemanticsData().hasAction(SemanticsAction.tap),
            isTrue,
          );
          expect(node.value, switch (area) {
            MuscleArea.back => '6 / 10',
            MuscleArea.quads => '8 / 10',
            _ => 'Keine Angabe',
          });
        }
        await tap(group('Rumpf'));
        expect(find.byType(ChoiceChip), findsNWidgets(11));
        expect(
          t.getSemantics(group('Rumpf')).flagsCollection.isExpanded,
          Tristate.isTrue,
        );
        if (scale < 3.1) expect(save.hitTestable(), findsOneWidget);
        await tap(option('10 / 10'));
        expect(t.getSemantics(group('Rumpf')).value, '10 / 10');
        if (scale == 3.1) {
          await t.scrollUntilVisible(cancel, 100, scrollable: list);
        }
        await tap(cancel);
        expect(saves, isEmpty);

        await tap(find.text('Öffnen'));
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('chest')),
          160,
          scrollable: list,
        );
        await t.pumpAndSettle();
        t.semantics.tap(
          find.semantics.byPredicate((node) => node.label == 'Brust'),
        );
        await t.pumpAndSettle();
        expect(
          t.getSemantics(option('Keine Angabe')).flagsCollection.isSelected,
          Tristate.isTrue,
        );
        await t.ensureVisible(option('7 / 10'));
        await t.pumpAndSettle();
        t.semantics.tap(
          find.semantics.byPredicate((node) => node.label == '7 / 10'),
        );
        await t.pumpAndSettle();
        expect(t.getSemantics(group('Brust')).value, '7 / 10');
        expect(focusTargets.last, t.getSemantics(group('Brust')).id);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(
          t.getSemantics(group('Brust')).flagsCollection.isExpanded,
          Tristate.isTrue,
        );
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(
          t.getSemantics(group('Brust')).flagsCollection.isExpanded,
          Tristate.isFalse,
        );
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('back')),
          100,
          scrollable: list,
        );
        await t.pumpAndSettle();
        await tap(group('Rücken'));
        await t.ensureVisible(option('6 / 10'));
        await t.pumpAndSettle();
        expect(
          t.getSemantics(option('6 / 10')).flagsCollection.isSelected,
          Tristate.isTrue,
        );
        await tap(option('Keine Angabe'));
        expect(t.getSemantics(group('Rücken')).value, 'Keine Angabe');
        if (scale == 3.1) {
          await t.scrollUntilVisible(save, 160, scrollable: list);
        }
        await tap(save);
        expect(saves, [
          {MuscleArea.chest: 7, MuscleArea.back: null},
        ]);
      },
    );
  }
}
