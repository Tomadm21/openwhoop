import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/whoop_screenshot.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() {
  test(
    'aging dial excludes delta and axis ticks even when the value is missing',
    () {
      const labels = [
        ['WHOOP Age', .50, .30],
        ['44,8', .49, .27],
        ['1,5 years younger', .50, .34],
        ['Pace of aging', .24, .5],
        ['Faster', .85, .56],
        ['1.0x', .5, .58],
        ['3.0x', .85, .58],
      ];
      expect(screenshotDraft(ScreenshotKind.healthspan, labels), {
        'age': '44,8',
      });
      expect(
        screenshotDraft(ScreenshotKind.healthspan, [
          ...labels.take(5),
          ['−0,3×', .32, .56],
          ['1.0x', .50, .66],
        ]),
        {'age': '44,8', 'pace': '-0,3'},
      );
      expect(
        screenshotDraft(ScreenshotKind.healthspan, [
          ...labels.take(5),
          ['3.0x', .85, .64],
        ]),
        {'age': '44,8'},
      );
    },
  );
  test('workout requires both aligned labels and a complete explicit pair', () {
    const labels = [
      ['AUSDAUER', .65, .42],
      ['MUSKULÄR', .85, .42],
      ['26%', .65, .46],
    ];
    for (final extra in [
      null,
      ['74%', .85, .6],
      ['75%', .85, .46],
      ['74%', double.nan, .46],
    ]) {
      expect(
        screenshotDraft(ScreenshotKind.workout, [...labels, extra]),
        isEmpty,
      );
    }
    expect(
      screenshotDraft(ScreenshotKind.workout, [
        ...labels,
        ['74 %', .85, .46],
      ]),
      {'muscular': '74', 'cardio': '26'},
    );
  });
  test(
    'sleep percentage accepts zero and rejects adjacent and ambiguous rows',
    () {
      const labels = [
        [') HOHER SCHLAFSTRESS', .28, .6],
        ['91%', .85, .55],
      ];
      expect(screenshotDraft(ScreenshotKind.sleep, labels), isEmpty);
      expect(
        screenshotDraft(ScreenshotKind.sleep, [
          ...labels,
          ['0%', .90, .6],
        ]),
        {'high': '0'},
      );
      expect(
        screenshotDraft(ScreenshotKind.sleep, [
          ...labels,
          ['0%', .90, .6],
          ['5%', .68, .6],
        ]),
        isEmpty,
      );
      expect(
        screenshotDraft(ScreenshotKind.sleep, [
          ...labels,
          ['101%', .9, .6],
        ]),
        isEmpty,
      );
    },
  );
  testWidgets(
    'one selected screenshot fills a draft only after explicit review',
    (t) async {
      const channel = MethodChannel('openstrap/whoop_screenshot');
      final messenger = t.binding.defaultBinaryMessenger;
      Object? result;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pick');
        return result;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final drafts = <Map<String, String>>[];
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: SafeArea(
              child: WhoopScreenshotButton(
                ScreenshotKind.sleep,
                '2026-03-09',
                drafts.add,
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await t.tap(find.text(label).hitTestable());
        await t.pumpAndSettle();
      }

      await tap('Read WHOOP screenshot');
      expect(drafts, isEmpty);
      result = [];
      await tap('Read WHOOP screenshot');
      await tap('OK');
      result = [
        ['High sleep stress', .32, .4],
        ['8%', .9, .4],
      ];
      await tap('Read WHOOP screenshot');
      expect(find.textContaining('2026-03-09'), findsOneWidget);
      await tap('Cancel');
      expect(drafts, isEmpty);
      await tap('Read WHOOP screenshot');
      await tap('Fill in');
      expect(drafts, [
        {'high': '8'},
      ]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
