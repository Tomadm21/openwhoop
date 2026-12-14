import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/ui2/profile/data.dart';
import 'package:openstrap_edge/ui2/profile/whoop_transfer.dart';
import 'package:openstrap_edge/ui2/screens/health_comparison.dart';
import 'package:openstrap_edge/ui2/screens/health_history.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/bundled_fonts.dart';
import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

class _Readings extends GuideFakeRepo {
  @override
  Future<Map<String, dynamic>> getChart(
    String metric, {
    int? from,
    int? to,
    Set<String> signals = const {},
  }) async {
    final today = DateTime.now();
    Map<String, num> point(int ago, num value) => {
      't':
          DateTime(
            today.year,
            today.month,
            today.day - ago,
            12,
          ).millisecondsSinceEpoch ~/
          1000,
      'v': value,
    };
    return {
      'points': switch (metric) {
        'ref_whoop_age' => [
          point(9, 35.5),
          point(2, 34.5),
          point(0, 0),
          point(-1, 38),
        ],
        'steps' => [
          for (var i = 0; i <= 14; i++)
            point(
              i,
              i == 0
                  ? 9000
                  : i < 8
                  ? 1200
                  : 1000,
            ),
        ],
        _ => [],
      },
    };
  }
}

class _CancelPicker extends FilePicker {
  int calls = 0;
  bool multiple = false;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    multiple = allowMultiple;
    return null;
  }
}

Finder keyed(String key) => find.byKey(ValueKey(key));

Future<void> reveal(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      240,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await settleLiveGuide(t);
}

Future<void> tap(WidgetTester t, Finder f) async {
  await reveal(t, f);
  await t.tap(f.hitTestable());
  await settleLiveGuide(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    await r2OpenDb('healthspan_transfer_test.db');
  });
  tearDownAll(LocalDb.close);

  test('signed pace only compares exact dates, including across DST', () {
    final end = DateTime(2026, 3, 31);
    Map<String, num> point(int d, double v) => {
      't': DateTime(2026, 3, d, 12).millisecondsSinceEpoch ~/ 1000,
      'v': v,
    };
    final series = compareDays(
      CompareMeasure.pace,
      {
        'points': [point(24, -.25), point(25, .75), point(31, 0)],
      },
      end,
      8,
    );
    expect(referenceChange(series, 7), .25);
    expect(referenceChange(series, 6), isNull);
    series.values[0] = null;
    expect(referenceChange(series, 7), isNull);
  });

  test('weekly changes require complete weeks with no version break', () {
    final values = <double?>[...List.filled(7, 0.0), ...List.filled(7, 2.0)];
    CompareSeries series(Set<int> breaks) => (values: values, breaks: breaks);
    expect(weekChange(series({}), 0), 2);
    expect(weekChange(series({}), 1), isNull);
    for (final boundary in [3, 7, 9]) {
      expect(weekChange(series({boundary}), 0), isNull);
    }
    values[0] = null;
    expect(sampleWeek(series({}), 1).count, 6);
    expect(weekChange(series({}), 0), isNull);
  });

  for (final de in [true, false]) {
    testWidgets(
      'health history to dated chart and paired detail, de=$de',
      (t) async {
        final app = await pumpLiveGuideApp(
          t,
          locale: Locale(de ? 'de' : 'en'),
          textScale: de ? 2 : 1,
          size: const Size(375, 812),
          repo: _Readings(),
          home: Scaffold(
            body: Builder(
              builder: (c) => CupertinoButton(
                onPressed: () => showHealthHistory(c),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tap(t, find.text('Open'));
        await tap(t, keyed('healthspan-trends'));
        final age = keyed('healthspan-ref_whoop_age');
        await reveal(t, age);
        final chart = t.widget<ChartFrame>(age);
        expect(chart.series, hasLength(28));
        expect(chart.series.whereType<double>(), [35.5, 34.5]);
        expect(chart.series.last, isNull);
        final change = keyed('change-ref_whoop_age');
        await reveal(t, change);
        expect(t.widget<Text>(change).data, contains(de ? '-1,00' : '-1.00'));
        final steps = keyed('change-steps');
        await reveal(t, steps);
        expect(t.widget<Text>(steps).data, contains(de ? '+200,0' : '+200.0'));
        await tap(t, keyed('detail-steps'));
        expect(keyed('compare-first'), findsOneWidget);
        expect(find.text(de ? 'Schritte' : 'Steps'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        app.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('external WHOOP links require a tap and show a launch failure', (
    t,
  ) async {
    const account = 'https://app.whoop.com/';
    const guide =
        'https://support.whoop.com/s/article/How-to-Export-Your-Data?language=en_US';
    final opened = <String>[];
    final app = await pumpLiveGuideApp(
      t,
      textScale: 2,
      locale: const Locale('de'),
      home: WhoopTransfer(
        open: (url) async {
          opened.add(url);
          return url != account;
        },
      ),
    );
    expect(opened, isEmpty);
    await tap(t, keyed(account));
    expect(find.textContaining('Öffnen fehlgeschlagen'), findsOneWidget);
    await tap(t, keyed(guide));
    expect(opened, [account, guide]);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets(
    'DataScreen opens the shared picker only after local import is chosen',
    (t) async {
      final picker = _CancelPicker();
      FilePicker.platform = picker;
      final app = await pumpLiveGuideApp(t, home: const DataScreen());
      await tap(t, keyed('whoop-transfer'));
      expect(find.byType(WhoopTransfer), findsOneWidget);
      expect(picker.calls, 0);
      await tap(t, keyed('whoop-local-import'));
      expect(find.byType(WhoopTransfer), findsNothing);
      expect(picker.calls, 1);
      expect(picker.multiple, isTrue);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      app.dispose();
    },
  );
}
