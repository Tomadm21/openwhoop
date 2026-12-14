import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/home_screen.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

void main() {
  for (final reduce in [false, true]) {
    testWidgets(
      'iOS edge swipe returns to root, reduce motion $reduce',
      (t) async {
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('Detail'))),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        expect(find.text('Detail'), findsOneWidget);
        await t.dragFrom(const Offset(2, 200), const Offset(650, 0));
        await t.pumpAndSettle();
        expect(find.text('Open'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
  for (final reduce in [false, true]) {
    testWidgets(
      'iPhone sheet returns its result and supports swipe dismissal, reduce motion $reduce',
      (t) async {
        int? result;
        var returned = false;
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(
              Brightness.light,
            ).copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  child: const Text('Open sheet'),
                  onPressed: () async {
                    result = await showHealthSheet<int>(
                      context: c,
                      builder: (s) => SizedBox(
                        height: 180,
                        child: Center(
                          child: TextButton(
                            child: const Text('Choose'),
                            onPressed: () => Navigator.pop(s, 7),
                          ),
                        ),
                      ),
                    );
                    returned = true;
                  },
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open sheet'));
        await t.pumpAndSettle();
        expect(
          ModalRoute.of(t.element(find.text('Choose'))),
          isA<CupertinoModalPopupRoute<int>>(),
        );
        await t.tap(find.text('Choose'));
        await t.pumpAndSettle();
        expect(result, 7);
        returned = false;
        await t.tap(find.text('Open sheet'));
        await t.pumpAndSettle();
        final rect = t.getRect(find.byType(BottomSheet));
        await t.flingFrom(
          rect.topCenter + const Offset(0, 10),
          const Offset(0, 160),
          900,
        );
        await t.pumpAndSettle();
        expect(returned, isTrue);
        expect(result, isNull);
      },
    );
  }
  testWidgets(
    'iPhone time wheel commits only on Done, supports cancellation and the configured clock',
    (t) async {
      TimeOfDay? selected;
      final theme = buildTheme(
        Brightness.light,
      ).copyWith(platform: TargetPlatform.iOS);
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                child: const Text('Time'),
                onPressed: () async {
                  selected = await pickTime(
                    context: c,
                    initialTime: const TimeOfDay(hour: 18, minute: 40),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Time'));
      await t.pumpAndSettle();
      final wheel = t.widget<CupertinoDatePicker>(
        find.byType(CupertinoDatePicker),
      );
      expect(wheel.use24hFormat, isTrue);
      wheel.onDateTimeChanged(DateTime(2000, 1, 1, 21, 15));
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(selected, isNull);
      await t.tap(find.text('Time'));
      await t.pumpAndSettle();
      t
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2000, 1, 1, 21, 15));
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(selected, const TimeOfDay(hour: 21, minute: 15));
    },
  );
  for (final use24 in [true, false]) {
    testWidgets(
      'open iOS time wheels resize their digits and keep the time (24h $use24)',
      (t) async {
        final scale = ValueNotifier<double>(1);
        addTearDown(scale.dispose);
        TimeOfDay? result;
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(
              Brightness.light,
            ).copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => ValueListenableBuilder<double>(
              valueListenable: scale,
              builder: (_, factor, _) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(factor),
                  alwaysUse24HourFormat: use24,
                ),
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async {
                    result = await pickTime(
                      context: c,
                      initialTime: const TimeOfDay(hour: 18, minute: 5),
                    );
                  },
                  child: const Text('Time'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Time'));
        await t.pumpAndSettle();
        for (final factor in [1.0, 2.0]) {
          scale.value = factor;
          await t.pumpAndSettle();
          final wheels = t
              .widgetList<CupertinoPicker>(find.byType(CupertinoPicker))
              .toList();
          expect(wheels, hasLength(use24 ? 2 : 3));
          expect(wheels[0].scrollController!.selectedItem % 24, 18);
          expect(
            wheels[1].scrollController!.selectedItem % 60,
            factor == 1 ? 5 : 6,
          );
          for (final (wheel, digits) in [
            (wheels[0], use24 ? '18' : '6'),
            (wheels[1], factor == 1 ? '05' : '06'),
          ]) {
            final label = find
                .descendant(
                  of: find.byWidget(wheel),
                  matching: find.text(digits),
                )
                .first;
            final paragraph = t.renderObject<RenderParagraph>(
              find.descendant(of: label, matching: find.byType(RichText)),
            );
            expect(
              paragraph.textScaler.scale(paragraph.text.style!.fontSize!),
              closeTo(21 * factor, .5),
            );
            expect(paragraph.size.height, lessThanOrEqualTo(wheel.itemExtent));
          }
          if (factor == 1) {
            wheels[1].scrollController!.jumpToItem(6);
            await t.pumpAndSettle();
          }
        }
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        expect(result, const TimeOfDay(hour: 18, minute: 6));
      },
    );
  }
  testWidgets('day picker offers only recorded days across a month boundary', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(375, 667));
    addTearDown(() => t.binding.setSurfaceSize(null));
    DateTime? selected;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.25)),
          child: child!,
        ),
        theme: buildTheme(
          Brightness.dark,
        ).copyWith(platform: TargetPlatform.iOS),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              child: const Text('Date'),
              onPressed: () async {
                selected = await pickDate(
                  context: c,
                  initialDate: DateTime(2026, 10, 1),
                  firstDate: DateTime(2026, 9, 28),
                  lastDate: DateTime(2026, 10, 2),
                  selectableDayPredicate: (d) => d.day == 30 || d.day == 1,
                );
              },
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Date'));
    await t.pumpAndSettle();
    final done = AppLocalizations.of(t.element(find.text('Date')))!.actionDone;
    final dates = MaterialLocalizations.of(t.element(find.text(done)));
    final earlier = find.text(dates.formatFullDate(DateTime(2026, 9, 30)));
    expect(
      find.text(dates.formatFullDate(DateTime(2026, 9, 29))),
      findsNothing,
    );
    await t.dragUntilVisible(
      earlier.hitTestable(),
      find.byType(CustomScrollView),
      const Offset(0, 100),
    );
    await t.tap(earlier);
    await t.tap(find.text(done));
    await t.pumpAndSettle();
    expect(selected, DateTime(2026, 9, 30));
  });
  testWidgets(
    'German recorded dates and all sleep stages remain reachable at 3.1x',
    (t) async {
      await t.binding.setSurfaceSize(const Size(375, 667));
      addTearDown(() => t.binding.setSurfaceSize(null));
      DateTime? selection;
      await t.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeController.seed(AppThemeChoice.light, Brightness.light),
          child: MaterialApp(
          theme: buildTheme(
            Brightness.light,
          ).copyWith(platform: TargetPlatform.iOS),
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(3.1)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => Column(
                children: [
                  TextButton(
                    child: const Text('Datum'),
                    onPressed: () async {
                      selection = await pickDate(
                        context: c,
                        initialDate: DateTime(2026, 9, 23),
                        firstDate: DateTime(2026, 9, 22),
                        lastDate: DateTime(2026, 9, 24),
                        selectableDayPredicate: (d) => d.day >= 23,
                      );
                    },
                  ),
                  TextButton(
                    child: const Text('Schlaf'),
                    onPressed: () {
                      const values = <String,double>{
                        'asleepMin': 420, 'deepMin': 60, 'lightMin': 240, 'remMin': 120,
                      };
                      openBandMetric(c, HomeRingKind.sleep, day: '2026-09-23',
                        isToday: false, data: const HomeData().withBandReadings(values), imported: values);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ));
      final l = AppLocalizations.of(t.element(find.text('Datum')))!;
      await t.tap(find.text('Datum'));
      await t.pumpAndSettle();
      final dates = MaterialLocalizations.of(
        t.element(find.text(l.actionDone)),
      );
      final next = find.text(dates.formatFullDate(DateTime(2026, 9, 24)));
      Future<void> selectNext() async {
        await t.scrollUntilVisible(
          next.hitTestable(),
          120,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .last,
        );
        await t.pumpAndSettle();
        await t.tap(next);
      }

      await selectNext();
      await t.tap(find.text(l.actionDone));
      await t.pumpAndSettle();
      expect(selection, DateTime(2026, 9, 24));
      await t.tap(find.text('Datum'));
      await t.pumpAndSettle();
      await selectNext();
      await t.tap(find.text(l.actionCancel));
      await t.pumpAndSettle();
      expect(selection, isNull);
      await t.tap(find.text('Schlaf'));
      await t.pumpAndSettle();
      final rem = find.textContaining('2 Std. 00 Min.');
      await t.scrollUntilVisible(rem, 170, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(t.element(rem), alignment: .5);
      await t.pumpAndSettle();
      expect(rem.hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('iPhone segments change with a tap and with a thumb drag', (
    t,
  ) async {
    var selected = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(
          Brightness.light,
        ).copyWith(platform: TargetPlatform.iOS),
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (_, update) => SubTabs(
                const ['Heute', 'Woche', 'Ziele'],
                selected,
                (i) => update(() => selected = i),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tapAt(t.getCenter(find.text('Woche')));
    await t.pumpAndSettle();
    expect(selected, 1);
    await t.dragFrom(
      t.getCenter(find.text('Woche')),
      t.getCenter(find.text('Ziele')) - t.getCenter(find.text('Woche')),
    );
    await t.pumpAndSettle();
    expect(selected, 2);
  });

  testWidgets(
    'an iPhone alert preserves input and confirms via the Cupertino action',
    (t) async {
      String? saved;
      final input = TextEditingController();
      addTearDown(input.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(
            Brightness.dark,
          ).copyWith(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                child: const Text('Rename'),
                onPressed: () async {
                  saved = await showDialog<String>(
                    context: c,
                    builder: (d) => healthAlert(
                      title: const Text('Name'),
                      content: TextField(controller: input),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d, input.text),
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Rename'));
      await t.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Band');
      await t.tap(find.byType(CupertinoDialogAction));
      await t.pumpAndSettle();
      expect(saved, 'Band');
      expect(t.takeException(), isNull);
    },
  );
}
