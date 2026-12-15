// Run explicitly with flutter test tool/render_preview_test.dart.
// Demo readings come only from the test fixture, never from a phone or database.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/app_shell.dart';
import 'package:openstrap_edge/ui2/screens/home_screen.dart';
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import '../test/support/bundled_fonts.dart';
import '../test/support/guide_demo_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  testWidgets('render project preview from Flutter screens', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<ui.Image> capture(Size size, Widget child) async {
      t.view.physicalSize = size;
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.dark),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: child,
          ),
        ),
      );
      await t.pumpAndSettle();
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final image = (await t.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
      addTearDown(image.dispose);
      return image;
    }

    const phone = Size(390, 844);
    final today = await capture(
      phone,
      AppShell(
        builder: (c, d) =>
            HomeScreen(data: GuideDemo.home, hour: 9, workoutLive: false),
      ),
    );
    final strain = await capture(
      phone,
      DayStrainDetail(data: GuideDemo.dayStrain),
    );
    final logo = (await t.runAsync(
      () =>
          decodeImageFromList(File('assets/images/icon.png').readAsBytesSync()),
    ))!;
    const p = P(true);
    Widget screen(ui.Image image, double left, double top) => Positioned(
      left: left,
      top: top,
      width: 172,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: p.track),
          borderRadius: R.rLg,
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(R.lg - 1),
            child: RawImage(image: image, filterQuality: FilterQuality.high),
          ),
        ),
      ),
    );
    final preview = await capture(
      const Size(640, 320),
      Material(
        color: p.bg,
        child: Stack(
          children: [
            Positioned(
              left: 22,
              top: 25,
              width: 86,
              height: 86,
              child: RawImage(image: logo, filterQuality: FilterQuality.high),
            ),
            Positioned(
              left: 32,
              top: 118,
              child: Text(
                'OpenWhoop',
                style: F.display.copyWith(
                  fontSize: 39,
                  letterSpacing: -1.6,
                  color: p.ink,
                ),
              ),
            ),
            Positioned(
              left: 33,
              top: 179,
              child: Text(
                'Sleep, recovery and strain.\nComputed on your phone.',
                style: F.body.copyWith(
                  fontSize: 17,
                  height: 1.45,
                  color: p.ink2,
                ),
              ),
            ),
            Positioned(
              left: 33,
              top: 265,
              child: Text(
                'Android  /  iOS',
                style: F.subhead.copyWith(
                  color: p.on(C.blue),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            screen(today, 269, 24),
            screen(strain, 454, 60),
          ],
        ),
      ),
    );
    await t.runAsync(() async {
      final data = await preview.toByteData(format: ui.ImageByteFormat.png);
      await File(
        'docs/brand/openwhoop.png',
      ).writeAsBytes(data!.buffer.asUint8List());
    });
    await t.pumpWidget(const SizedBox.shrink());
    logo.dispose();
  });
}
