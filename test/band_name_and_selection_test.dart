import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/profile/devices.dart';
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/screens/health_screen.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:provider/provider.dart';

import 'support/bundled_fonts.dart';

class _ConnectedBand extends AppState {
  _ConnectedBand() : super.forTesting();

  final saved = <String>[];
  @override
  bool get isConnected => true;

  @override
  Future<void> renameStrap(String name) async {
    saved.add(name);
    device.strapName = name;
    notifyListeners();
  }
}

const _band = HealthSource(
  name: 'WHOOP 4A1B2C',
  kind: 'WHOOP',
  tier: null,
  icon: LucideIcons.watch,
  isBand: true,
);

Future<void> _phone(
  WidgetTester t,
  double scale,
  AppState app,
  Widget screen,
) async {
  t.view.physicalSize = const Size(375, 812);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        theme: buildTheme(
          Brightness.light,
        ).copyWith(platform: TargetPlatform.iOS),
        locale: const Locale('de'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: const ValueKey('screen'), child: child!),
        ),
        home: Scaffold(body: screen),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _capture(WidgetTester t, String name) async {
  final path = Platform.environment['OPENSTRAP_SELECTION_DIR'];
  if (path == null) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('screen')),
  );
  await t.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$path/$name.png').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

void _wholeName(WidgetTester t, String value) {
  final field = t.widget<TextField>(find.byType(TextField));
  expect(field.controller!.text, value);
  final editable = t
      .state<EditableTextState>(find.byType(EditableText))
      .renderEditable;
  final boxes = editable.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: value.length),
  );
  expect(boxes, isNotEmpty);
  for (final box in boxes) {
    expect(box.left, greaterThanOrEqualTo(-0.1));
    expect(box.right, lessThanOrEqualTo(editable.size.width + .1));
    expect(box.top, greaterThanOrEqualTo(-0.1));
    expect(box.bottom, lessThanOrEqualTo(editable.size.height + .1));
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    final systemFont = File('/System/Library/Fonts/SFNS.ttf');
    for (final family in {
      F.cap.fontFamily!,
      F.display.fontFamily!,
      '.SF Pro Text',
      '.SF Pro Display',
      'Roboto',
    }) {
      final loader = FontLoader(family);
      loader.addFont(
        systemFont.existsSync()
            ? systemFont.readAsBytes().then((b) => ByteData.sublistView(b))
            : rootBundle.load('assets/fonts/Manrope/Manrope-400.ttf'),
      );
      await loader.load();
    }
  });

  final l = lookupAppLocalizations(const Locale('de'));
  for (final scale in [1.0, 2.0]) {
    final size = '${scale.toInt()}x';
    testWidgets(
      'G056 device editor validates, saves and reopens the current band name at $size',
      (t) async {
        final app = _ConnectedBand();
        addTearDown(app.dispose);
        await _phone(t, scale, app, const DeviceDetail(_band));

        Future<void> open() async {
          final row = find.text(l.devicesName);
          await t.scrollUntilVisible(
            row,
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await t.ensureVisible(row);
          await t.tap(row);
          await t.pumpAndSettle();
        }

        await open();
        _wholeName(t, _band.name);
        await _capture(t, 'G056-Geraet-$size');
        final rules = find.text(l.devicesNameRules);
        await t.tap(rules);
        await t.pumpAndSettle();
        expect(find.text(l.devicesNameCharset), findsOneWidget);
        await _capture(t, 'G056-Regeln-$size');
        await t.tap(rules);
        await t.pumpAndSettle();
        const longName = "WHOOP_AB-'0123456789";
        expect(longName.length, 20);
        t.view.viewInsets = const FakeViewPadding(bottom: 290);
        await t.enterText(find.byType(TextField), longName);
        await t.pumpAndSettle();
        _wholeName(t, longName);

        for (final (invalid, message) in [
          (' ', l.devicesGiveItAName),
          ('-', l.devicesNameCharsetError),
          ('A<', '${l.devicesNameCharsetError} «<»'),
        ]) {
          await t.enterText(find.byType(TextField), invalid);
          await t.tap(find.text(l.actionSave).hitTestable());
          await t.pumpAndSettle();
          expect(find.text(message), findsOneWidget);
          if (invalid.contains('<')) {
            final controller = t.widget<TextField>(find.byType(TextField)).controller!;
            expect(controller.selection.textInside(controller.text), '<');
          }
          expect(app.saved, isEmpty);
        }
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        await _capture(t, 'G056-Ungueltig-$size');
        await t.enterText(find.byType(TextField), longName);
        await t.pumpAndSettle();
        expect(find.textContaining(l.devicesNameCharsetError), findsNothing);
        await t.tap(find.text(l.actionSave).hitTestable());
        await t.pumpAndSettle();
        expect(app.saved, [longName]);
        expect(find.byType(RenameBandDialog), findsNothing);
        await open();
        _wholeName(t, longName);
        await _capture(t, 'G056-20-Zeichen-$size');
        await t.enterText(find.byType(TextField), 'Verworfen');
        await t.tap(find.text(l.actionCancel).hitTestable());
        await t.pumpAndSettle();
        expect(app.saved, [longName]);
        expect(find.byType(RenameBandDialog), findsNothing);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'F02 training recovery choices move the visible and spoken selection at $size',
      (t) async {
        final app = AppState.forTesting();
        addTearDown(app.dispose);
        await _phone(
          t,
          scale,
          app,
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: galleryCases()['growth_review']!,
          ),
        );
        for (final name in [l.bodyCoachTired, l.bodyCoachFit]) {
          final chosen = find.widgetWithText(HealthChoice, name);
          await t.tap(chosen.hitTestable());
          await t.pumpAndSettle();
          for (final choice in [l.bodyCoachFit, l.bodyCoachTired]) {
            final chip = find.widgetWithText(HealthChoice, choice);
            expect(
              t.getSemantics(chip),
              isSemantics(isSelected: choice == name, isButton: true),
            );
            expect(
              find.descendant(
                of: chip,
                matching: find.byIcon(LucideIcons.check),
              ),
              choice == name ? findsOneWidget : findsNothing,
            );
          }
          await _capture(t, 'F02-Training-$name-$size');
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'F02 all five Health sections have named targets and one selected mark at $size',
      (t) async {
        final app = AppState.forTesting();
        addTearDown(app.dispose);
        await _phone(
          t,
          scale,
          app,
          const HealthScreen(
            data: HealthData(),
            vitals: VitalsData(),
            explore: ExploreData(),
            labs: LabsData(),
          ),
        );
        final tabs = find.byType(SubTabs);
        final labels = t.widget<SubTabs>(tabs).items;
        List<Rect>? initialTargets;
        for (final i in [0, 1, 2, 3, 4, 0]) {
          final label = find.descendant(
            of: tabs,
            matching: find.text(labels[i]),
          );
          await t.tap(label.hitTestable());
          await t.pumpAndSettle();
          expect(t.widget<SubTabs>(tabs).index, i);
          final rowTops = <int>{};
          final targets = <Rect>[];
          for (final (j, name) in labels.indexed) {
            final target = find.descendant(
              of: tabs,
              matching: find.text(name),
            );
            expect(target.hitTestable(), findsOneWidget);
            expect(
              t.getSemantics(target),
              isSemantics(isSelected: j == i, isButton: true),
            );
            targets.add(t.getRect(target));
            rowTops.add(targets.last.top.round());
          }
          if (i == 0 || i == 1 || i == 4) {
            await _capture(t, 'F02-${labels[i]}-$size');
          }
          expect(
            rowTops.length,
            lessThanOrEqualTo(2),
            reason: 'rows at $size with ${labels[i]} selected',
          );
          initialTargets ??= targets;
          expect(targets, initialTargets);
          if (i == 1) {
            expect(find.text(l.healthNoStoredHistory), findsOneWidget);
          }
          if (i == 2) expect(find.text(l.healthZeroDaysStored), findsOneWidget);
          if (i == 4) expect(find.text(l.healthNoLabResults), findsOneWidget);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
