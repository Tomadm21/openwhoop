import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/ui2/activity/live_set_table.dart';
import 'package:openstrap_edge/ui2/app_shell.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'package:openstrap_edge/ui2/profile/profile.dart';
import 'package:openstrap_edge/ui2/system_controls.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() {
  testWidgets('dark default respects saved system and light choices', (
    t,
  ) async {
    for (final choice in [null, ...AppThemeChoice.values]) {
      SharedPreferences.setMockInitialValues({
        if (choice != null) 'theme_choice': choice.name,
      });
      final controller = await ThemeController.bootstrap();
      expect(controller.choice, choice ?? AppThemeChoice.dark);
      controller.dispose();
    }
  });
  test('Strength, cardio and nutrition use distinct chart accents', () {
    expect({
      ShellDomain.activity.accent,
      ShellDomain.nutrition.accent,
      C.cardio,
    }, hasLength(3));
  });

  testWidgets(
    'UIKit receives the neutral fill including alpha on theme changes',
    (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      final updates = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final id = call.arguments['id'];
          final channel = MethodChannel('openstrap/system_control/$id');
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'update') {
              updates.add(call.arguments as Map<Object?, Object?>);
            }
            return null;
          });
        }
        return null;
      });
      for (final brightness in Brightness.values) {
        final p = P(brightness == Brightness.dark);
        for (final soft in [true, false]) {
          final fill = soft ? p.segTrack : p.ink;
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(brightness),
              home: Scaffold(
                body: SizedBox(
                  height: 52,
                  child: SystemControl.action(
                    label: soft ? '+30 s' : 'Pause überspringen',
                    tint: fill,
                    monochrome: true,
                    soft: soft,
                    busy: false,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final params = updates.last;
          expect(params['dark'], p.dark);
          expect(params['monochrome'], isTrue);
          expect(params['soft'], soft);
          expect(params['tint'], fill.toARGB32());
        }
      }
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('List rows distinguish destructive actions in $brightness', (
      t,
    ) async {
      final p = P(brightness == Brightness.dark);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          home: const Scaffold(
            body: Column(
              children: [
                SetRow(Icons.star, C.pink, 'Saved'),
                SetRow(Icons.delete, C.red, 'Delete', danger: true),
                LinkRow('Device', icon: Icons.watch, color: C.green),
              ],
            ),
          ),
        ),
      );
      final tiles = find.byType(RowGlyph);
      expect(tiles, findsNWidgets(3));
      for (final (index, fill) in [p.card2, p.wash(C.red), p.card2].indexed) {
        final tile = t.widget<Container>(
          find
              .descendant(of: tiles.at(index), matching: find.byType(Container))
              .first,
        );
        final decoration = tile.decoration! as BoxDecoration;
        expect(decoration.shape, BoxShape.circle);
        expect(decoration.color, fill);
      }
      expect(t.widget<Text>(find.text('Delete')).style!.color, p.on(C.red));
    });

    testWidgets('Only the active set status uses the training accent in $brightness', (
      t,
    ) async {
      final p = P(brightness == Brightness.dark);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          home: Scaffold(
            body: LiveSetTable(
              confirmed: const [],
              onEdit: (_) {},
              formatLoad: (v) => '${v.toInt()} kg',
              goal: 2,
              draft: (load: 65.0, bodyweight: false, reps: 10, rpe: null),
            ),
          ),
        ),
      );
      Color ink(String label) => t.widget<Text>(find.text(label)).style!.color!;
      final active = ink('1  Active');
      expect(active, p.on(C.domMove));
      expect(ink('2  Planned'), p.ink2);
      expect(ink('65 kg × 10'), p.ink);
      final row = t.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('active-set')),
          matching: find.byType(Container),
        ),
      );
      final tint = (row.decoration! as BoxDecoration).color!;
      expect(
        P.contrast(active, Color.alphaBlend(tint, p.card)),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('All sections share neutral actions in $brightness', (t) async {
      final p = P(brightness == Brightness.dark);
      var tapped = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          home: Scaffold(
            body: Column(
              children: [
                BigButton('Start', monochrome: true, onTap: () => tapped++),
                BigButton(
                  'More',
                  soft: true,
                  color: C.domFood,
                  onTap: () => tapped++,
                ),
                const BigButton('Unavailable'),
                BigButton('Other', color: C.blue, onTap: () {}),
                BigButton('Save', onTap: () {}),
                BigButton('Delete', color: C.red, onTap: () {}),
              ],
            ),
          ),
        ),
      );
      for (final (label, fill, ink) in [
        ('Start', p.ink, p.onInk),
        ('More', p.segTrack, p.ink),
        ('Unavailable', p.card2, p.ink3),
        ('Other', p.ink, p.onInk),
        ('Save', p.ink, p.onInk),
        ('Delete', p.fill(C.red), p.inkOnFill),
      ]) {
        final title = find.text(label);
        final control = find.ancestor(
          of: title,
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is ShapeDecoration,
          ),
        );
        final shape =
            t.widget<Container>(control).decoration! as ShapeDecoration;
        expect(shape.color, fill);
        expect(t.widget<Text>(title).style!.color, ink);
        expect(
          P.contrast(Color.alphaBlend(fill, p.bg), ink),
          greaterThanOrEqualTo(4.5),
        );
        await t.tap(title);
      }
      expect(tapped, 2);
    });
  }
}
