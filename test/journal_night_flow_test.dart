import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:openstrap_edge/data/journal_fields.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/grammar.dart';
import 'package:openstrap_edge/ui2/theme.dart' show C, P;
import 'package:openstrap_edge/ui2/profile/gallery.dart';
import 'package:openstrap_edge/ui2/screens/journal_compose.dart';
import 'package:openstrap_edge/ui2/screens/rough_night.dart';

import 'support/bundled_fonts.dart';
import 'support/live_guide_harness.dart';

const _night = '2026-08-15';
const _evening = '2026-08-14';

class _Repo extends LocalRepository {
  final fields = [...kJournalFields];
  final entries = {
    _evening: <String, dynamic>{
      'date': _evening,
      'tags': ['sauna'],
      'note': 'Abendnotiz',
    },
    _night: <String, dynamic>{
      'date': _night,
      'tags': ['social'],
      'note': 'Morgennotiz',
    },
  };
  final metrics = {
    _evening: {'water_ml': const JournalMetricValue(250)},
    _night: {'energy': const JournalMetricValue(2)},
  };

  @override
  Future<List<JournalFieldSpec>> getJournalFields() async => [...fields];
  @override
  Future<void> postCustomJournalField(JournalFieldSpec spec) async =>
      fields.add(spec);
  @override
  Future<List<Map<String, dynamic>>> getJournal({String range = '30d'}) async =>
      entries.values.toList();
  @override
  Future<void> postJournal(String date, List<String> tags, String note) async {
    entries[date] = {'date': date, 'tags': tags, 'note': note};
  }

  @override
  Future<Map<String, JournalMetricValue>> getJournalMetrics(
    String date,
  ) async => {...?metrics[date]};
  @override
  Future<void> postJournalMetrics(
    String date,
    Map<String, JournalMetricValue> fields,
  ) async {
    metrics[date] = {...fields};
  }
}

final _frame = GlobalKey();

Future<void> _capture(WidgetTester t, String name) async {
  expect(t.takeException(), isNull);
  final dir = Platform.environment['JOURNAL_NIGHT_SHOTS'];
  if (dir == null) return;
  await t.pump();
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final bitmap = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
      await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      bitmap.dispose();
    }
  });
}

Future<void> _reach(WidgetTester t, Finder target, {double delta = 300}) async {
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      delta,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

Future<void> _tap(WidgetTester t, Finder target, {double delta = 300}) async {
  await _reach(t, target, delta: delta);
  await t.tap(target);
  await t.pumpAndSettle();
}

Widget _card(String id) => Scaffold(
  body: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: galleryCases()[id]!,
    ),
  ),
);

Future<LiveGuideApp> _mount(
  WidgetTester t,
  double scale,
  _Repo repo,
  Widget home,
) async {
  t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
  return pumpLiveGuideApp(
    t,
    home: home,
    repo: repo,
    locale: const Locale('de'),
    textScale: scale,
    captureKey: _frame,
    size: const Size(375, 812),
  );
}

Finder _field(String key) =>
    find.byWidgetPredicate((w) => w is FieldStepper && w.spec.key == key);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadFonts();
    final font = File('/System/Library/Fonts/SFNS.ttf');
    if (font.existsSync()) {
      final data = ByteData.sublistView(await font.readAsBytes());
      for (final name in [
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
        '.SF Pro Display',
        'Roboto',
      ]) {
        await (FontLoader(name)..addFont(Future.value(data))).load();
      }
    }
  });

  test(
    'alcohol quantities follow the unit and number forms of each locale',
    () async {
      for (final (language, one, two) in [
        ('de', '1 Einheit', '2 Einheiten'),
        ('en', '1 unit', '2 units'),
        ('es', '1 unidad', '2 unidades'),
        ('fr', '1 unité', '2 unités'),
        ('hi', '1 यूनिट', '2 यूनिट'),
        ('ru', '1 единица', '2 единицы'),
        ('th', '1 หน่วย', '2 หน่วย'),
        ('zh', '1 单位', '2 单位'),
      ]) {
        final l = await AppLocalizations.delegate.load(Locale(language));
        expect(l.journalAlcoholUnits(1), one);
        expect(l.journalAlcoholUnits(2), two);
        if (language == 'de') {
          expect(l.journalAlcoholUnits(0), '0 Einheiten');
          expect(l.journalAlcoholUnits(1.5), '1,5 Einheiten');
        }
        if (language == 'ru') expect(l.journalAlcoholUnits(5), '5 единиц');
      }
    },
  );

  testWidgets(
    'a custom dose keeps its literal unit in both text and controls',
    (t) async {
      await _mount(
        t,
        2,
        _Repo(),
        Scaffold(
          body: FieldStepper(
            spec: const JournalFieldSpec(
              key: 'custom_measure',
              label: 'Mein Maß',
              kind: JournalFieldKind.dose,
              unit: 'units',
              max: 10,
              step: 1,
              custom: true,
            ),
            value: 1,
            onChanged: (_) {},
          ),
        ),
      );
      expect(find.text('1 units'), findsOneWidget);
      expect(find.text('±1 units'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Mein Maß, Erhöhen, 2 units'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Mein Maß, Verringern, 0 units'),
        findsOneWidget,
      );
    },
  );

  for (final scale in [1.0, 1.3, 2.0]) {
    final pct = (scale * 100).round();
    testWidgets('G064 mood choices stay in place at $pct%', (t) async {
      await _mount(t, scale, _Repo(), const JournalCompose(date: _night));
      await t.pumpAndSettle();
      Finder choice(int value) => find.descendant(
        of: find.byType(MoodPicker),
        matching: find.text('$value'),
      );
      final positions = [for (var i = 1; i <= 5; i++) t.getRect(choice(i))];
      expect(
        t.getTopLeft(find.text('Noch nicht beantwortet')).dy,
        greaterThan(positions.first.bottom),
      );
      await _capture(t, 'g064-stimmung-leer-$pct');
      await t.tap(choice(2));
      await t.pumpAndSettle();
      final button = t.widget<AnimatedContainer>(
        find
            .ancestor(of: choice(2), matching: find.byType(AnimatedContainer))
            .first,
      );
      final palette = P.of(t.element(choice(2)));
      final decoration = button.decoration! as BoxDecoration;
      expect(decoration.color, palette.wash(C.blue));
      expect(decoration.border, Border.all(color: palette.on(C.blue)));
      final selected = find.textContaining('Stimmung 2 von 5');
      expect(t.getTopLeft(selected).dy, greaterThan(positions.first.bottom));
      for (var i = 1; i <= 5; i++) {
        expect(t.getRect(choice(i)), positions[i - 1]);
      }
      await _capture(t, 'g064-stimmung-gewaehlt-$pct');
      await t.tap(choice(2));
      await t.pumpAndSettle();
      expect(find.text('Noch nicht beantwortet'), findsOneWidget);
      await t.tap(choice(2));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, 'Löschen'));
      await t.pumpAndSettle();
      expect(find.text('Noch nicht beantwortet'), findsOneWidget);
    });

    testWidgets(
      'G065 separates readings from stable quantity controls at $pct%',
      (t) async {
        final repo = _Repo();
        repo.metrics[_night]!['water_ml'] = const JournalMetricValue(1500);
        await _mount(t, scale, repo, const JournalCompose(date: _night));
        await t.pumpAndSettle();
        await _reach(
          t,
          find.descendant(
            of: _field('water_ml'),
            matching: find.text('Wasser'),
          ),
        );
        final caffeine = _field('caffeine_mg');
        Finder inCaffeine(Finder f) =>
            find.descendant(of: caffeine, matching: f);
        final minus = inCaffeine(
          find.bySemanticsLabel(RegExp('Koffein, Verringern')),
        );
        final plus = inCaffeine(
          find.bySemanticsLabel(RegExp('Koffein, Erhöhen')),
        );
        final step = inCaffeine(find.text('±25 mg'));
        final stepRect = t.getRect(step);
        expect(
          t.getBottomLeft(inCaffeine(find.text('Nicht eingetragen'))).dy,
          lessThan(stepRect.top),
        );
        for (final label in ['±250 ml', '±25 mg']) {
          final paragraph = t.renderObject<RenderParagraph>(find.text(label));
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          );
          expect(boxes.map((b) => b.top).toSet(), hasLength(1));
        }
        expect(
          t.getSemantics(minus).flagsCollection.isEnabled,
          ui.Tristate.isFalse,
        );
        Finder glyph(IconData icon) => inCaffeine(
          find.byWidgetPredicate((w) => w is HealthIcon && w.icon == icon),
        );
        expect(glyph(LucideIcons.lockKeyhole), findsOneWidget);
        expect(glyph(LucideIcons.minus), findsNothing);
        expect(glyph(LucideIcons.plus), findsOneWidget);
        await t.tap(minus);
        await t.pumpAndSettle();
        expect(t.widget<FieldStepper>(caffeine).value, isNull);
        await _capture(t, 'g065-mengen-leer-$pct');
        await t.tap(plus);
        await t.pumpAndSettle();
        expect(t.widget<FieldStepper>(caffeine).value, 25);
        expect(
          t.getSemantics(minus).flagsCollection.isEnabled,
          ui.Tristate.isTrue,
        );
        expect(glyph(LucideIcons.lockKeyhole), findsNothing);
        expect(glyph(LucideIcons.minus), findsOneWidget);
        expect(t.getRect(step), stepRect);
        await _capture(t, 'g065-mengen-eingetragen-$pct');
        final waterPlus = find.bySemanticsLabel('Wasser, Erhöhen, 1750 ml');
        await t.tap(waterPlus);
        await t.pumpAndSettle();
        expect(find.text('1750 ml'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Wasser, Verringern, 1500 ml'));
        await t.pumpAndSettle();
        expect(find.text('1500 ml'), findsOneWidget);
      },
    );

    testWidgets(
      'N09 creates a blank rating and retains the draft at $pct%',
      (t) async {
        final repo = _Repo();
        final app = await _mount(t, scale, repo, const Scaffold());
        app.navigator.push(
          MaterialPageRoute<bool>(
            builder: (_) => const JournalCompose(date: _night),
          ),
        );
        await t.pumpAndSettle();
        final add = find.text('Feld hinzufügen');
        expect(add.hitTestable(), findsOneWidget);
        expect(find.text('15. Aug. 2026'), findsOneWidget);
        expect(find.text(_night), findsNothing);
        await _capture(t, 'n09-einstieg-$pct');
        final note = find.byWidgetPredicate(
          (w) => w is OsTextField && w.lines == 4,
        );
        await _reach(t, note);
        await t.enterText(note, 'Der Spaziergang tat gut.');
        // Return from the focused note with the same drag used on the phone.
        // ensureVisible alone competes with the text input's caret reveal.
        for (
          var drag = 0;
          drag < 18 && add.hitTestable().evaluate().isEmpty;
          drag++
        ) {
          await t.drag(find.byType(ListView).first, const Offset(0, 480));
          await t.pumpAndSettle();
        }
        expect(add.hitTestable(), findsOneWidget);
        await t.tap(add);
        await t.pumpAndSettle();
        // Custom-field sheet autofocuses Name and reacts to dynamic keyboard
        // inset changes (0 -> 290 -> 340 pt) without hiding fields or CTA.
        final nameEditable = find.byType(EditableText).last;
        expect(t.widget<EditableText>(nameEditable).focusNode.hasFocus, isTrue);
        expect(
          t.widget<EditableText>(nameEditable).textInputAction,
          TextInputAction.done,
        );
        await t.enterText(nameEditable, 'Kopfschmerz');
        final create = find.text('Feld anlegen');
        for (final inset in [290.0, 340.0]) {
          t.view.viewInsets = FakeViewPadding(bottom: inset);
          await t.pumpAndSettle();
          expect(create.hitTestable(), findsOneWidget);
          expect(t.getBottomLeft(create).dy, lessThan(812 - inset));
          expect(t.testTextInput.isVisible, isTrue);
          if (scale == 2) {
            final rating = find.text('Bewertung von 1–5');
            final form = find
                .ancestor(
                  of: rating,
                  matching: find.byType(SingleChildScrollView),
                )
                .first;
            final viewport = t.getRect(form);
            for (final finder in [
              nameEditable,
              rating,
              find.text('Eine Menge'),
              find.text('Minuten'),
            ]) {
              final bounds = t.getRect(finder);
              expect(bounds.top, greaterThanOrEqualTo(viewport.top));
              expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom));
              expect(finder.hitTestable(), findsOneWidget);
            }
          }
        }
        t.view.viewInsets = const FakeViewPadding(bottom: 290);
        await t.pumpAndSettle();
        await _capture(t, 'n09-anlegen-$pct');
        if (scale == 2) {
          final rating = find.text('Bewertung von 1–5');
          expect(
            t.getSemantics(rating).flagsCollection.isSelected,
            ui.Tristate.isTrue,
          );
          await t.tap(rating);
          await t.pumpAndSettle();
          await _capture(t, 'n09-skala-200');
          expect(create.hitTestable(), findsOneWidget);
        }
        await t.tap(create);
        await t.pumpAndSettle();
        expect(find.text('Feld anlegen'), findsNothing);
        expect(
          repo.fields.where((s) => s.label == 'Kopfschmerz'),
          hasLength(1),
        );
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        final key = repo.fields.last.key;
        final row = _field(key);
        // Verify the automatic scroll before the test scrolls anywhere.
        final rect = t.getRect(row);
        expect(
          rect.top,
          greaterThanOrEqualTo(t.getBottomLeft(find.byType(NavBar)).dy),
        );
        expect(rect.bottom, lessThanOrEqualTo(812 - 34));
        expect(
          find.descendant(of: row, matching: find.text('1–5')),
          findsOneWidget,
        );
        expect(repo.metrics[_night]!.containsKey(key), isFalse);
        await _capture(t, 'n09-feld-$pct');
        await _tap(
          t,
          find.descendant(
            of: row,
            matching: find.bySemanticsLabel(RegExp('Erhöhen')),
          ),
        );
        expect(t.widget<FieldStepper>(row).value, 1);
        await _tap(
          t,
          find.descendant(
            of: row,
            matching: find.bySemanticsLabel(RegExp('Löschen')),
          ),
        );
        expect(t.widget<FieldStepper>(row).value, isNull);
        final tags = find.text('Was passiert ist (1)');
        await _tap(t, tags);
        await _tap(t, find.text('Reise'));
        expect(
          t.getSemantics(find.text('Reise')).flagsCollection.isSelected,
          ui.Tristate.isTrue,
        );
        await _tap(t, find.text('Was passiert ist (2)'), delta: -300);
        expect(find.text('Reise'), findsNothing);
        await _reach(t, note);
        expect(
          t.widget<OsTextField>(note).controller.text,
          'Der Spaziergang tat gut.',
        );
        await _capture(t, 'n09-notiz-$pct');
        await _tap(t, find.text('Speichern'));
        expect(
          repo.entries[_night]!['tags'],
          containsAll(['travel', 'social']),
        );
        expect(repo.entries[_night]!['note'], 'Der Spaziergang tat gut.');
        expect(repo.metrics[_night], {'energy': const JournalMetricValue(2)});
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'G178–180 consent, dated amount, tags and dismissal at $pct%',
      (t) async {
        final repo = _Repo();
        final app = await _mount(t, scale, repo, _card('rough_night_invite'));
        final context = find.text('Messwerte und Kontext');
        expect(find.text('Alkohol'), findsNothing);
        await _capture(t, 'g178-einladung-$pct');
        await _tap(t, context);
        expect(find.textContaining('Dein Training endete'), findsOneWidget);
        await _tap(t, context);
        await _tap(t, find.text('Erzähl, was los war'));
        expect(Prefs.getString(kRoughNightAsk, ''), 'on');
        expect(find.text('Koffein (mg)'), findsNothing);
        expect(
          find.textContaining(RegExp('14.*15.*2026')).hitTestable(),
          findsOneWidget,
        );
        await _capture(t, 'g179-auswahl-$pct');
        await _tap(t, find.text('spätes Essen'));
        expect(find.text('Koffein (mg)'), findsNothing);
        await _tap(t, find.text('Koffein'));
        await _tap(t, find.text('Stress'));
        final amount = find.text('Koffein (mg)');
        await _reach(t, amount);
        await _capture(t, 'g179-koffein-$pct');
        await _tap(t, amount);
        expect(
          t.widget<JournalCompose>(find.byType(JournalCompose)).date,
          _evening,
        );
        final field = _field('caffeine_mg');
        expect(t.widget<FieldStepper>(field).value, isNull);
        final plus = find.descendant(
          of: field,
          matching: find.bySemanticsLabel(RegExp('Erhöhen')),
        );
        expect(plus.hitTestable(), findsOneWidget);
        await t.tap(plus);
        await t.pumpAndSettle();
        expect(t.widget<FieldStepper>(field).value, 25);
        await _capture(t, 'g179-menge-$pct');
        await _tap(t, find.text('Speichern'));
        expect(repo.metrics[_evening], {
          'water_ml': const JournalMetricValue(250),
          'caffeine_mg': const JournalMetricValue(25),
        });
        final log = find.text('Faktoren sichern');
        if (scale == 2) {
          final question = find.text('Nachtjournal');
          await _reach(t, question);
          expect(log.hitTestable(), findsOneWidget);
          final paragraph = t.renderObject<RenderParagraph>(log);
          final lines = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 15),
          );
          expect(lines.map((box) => box.top).toSet(), hasLength(1));
        }
        await _capture(t, 'g179-eintragen-$pct');
        await _tap(t, log);
        expect(
          repo.entries[_evening]!['tags'],
          unorderedEquals(['sauna', 'caffeine', 'late meal']),
        );
        expect(
          repo.entries[_night]!['tags'],
          unorderedEquals(['social', 'stress']),
        );
        expect(repo.entries[_evening]!['note'], 'Abendnotiz');
        expect(repo.entries[_night]!['note'], 'Morgennotiz');
        expect(repo.metrics[_night], {'energy': const JournalMetricValue(2)});
        expect(find.text('Eine unruhigere Nacht als sonst'), findsNothing);
        app.navigator.push(
          MaterialPageRoute<void>(builder: (_) => _card('rough_night_asking')),
        );
        await t.pumpAndSettle();
        await _tap(t, find.text('Weitere Faktoren'));
        await _tap(t, find.text('Alkohol'));
        final alcoholAmount = find.text('Alkohol (Einheiten)');
        if (scale == 2) {
          final paragraph = t.renderObject<RenderParagraph>(alcoholAmount);
          final boxes = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 19),
          );
          expect(boxes.map((box) => box.top).toSet(), hasLength(1));
        }
        await _tap(t, alcoholAmount);
        final alcohol = _field('alcohol_units');
        Finder inAlcohol(Finder finder) =>
            find.descendant(of: alcohol, matching: finder);
        expect(inAlcohol(find.text('±1 Einheit')), findsOneWidget);
        // The real route reveals the whole alcohol row. Tap in place so the
        // viewport contains both the quantity and its controls after each step.
        final firstUnit = inAlcohol(
          find.bySemanticsLabel('Alkohol, Erhöhen, 1 Einheit'),
        );
        expect(firstUnit.hitTestable(), findsOneWidget);
        await t.tap(firstUnit);
        await t.pumpAndSettle();
        expect(inAlcohol(find.text('1 Einheit')), findsOneWidget);
        expect(inAlcohol(find.text('1 Einheit')).hitTestable(), findsOneWidget);
        if (scale == 2) await _capture(t, 'g179-alkohol-einheit-200');
        final secondUnit = inAlcohol(
          find.bySemanticsLabel('Alkohol, Erhöhen, 2 Einheiten'),
        );
        expect(secondUnit.hitTestable(), findsOneWidget);
        await t.tap(secondUnit);
        await t.pumpAndSettle();
        expect(inAlcohol(find.text('2 Einheiten')), findsOneWidget);
        expect(
          inAlcohol(find.bySemanticsLabel('Alkohol, Verringern, 1 Einheit')),
          findsOneWidget,
        );
        expect(
          inAlcohol(find.text('2 Einheiten')).hitTestable(),
          findsOneWidget,
        );
        if (scale == 2) await _capture(t, 'g179-alkohol-einheiten-200');
        app.navigator.pop();
        await t.pumpAndSettle();
        expect(repo.metrics[_evening]!.containsKey('alcohol_units'), isFalse);
        await _tap(t, find.text('spät am Bildschirm'));
        expect(find.text('Bildschirmzeit (min)'), findsOneWidget);
        await _tap(t, find.byType(PopupMenuButton<bool>));
        await _tap(t, find.text('Nicht erneut fragen'));
        expect(Prefs.getString(kRoughNightAsk, ''), 'never');
        expect(find.text('Alkohol'), findsNothing);
        expect(find.text('Koffein (mg)'), findsNothing);
        await _capture(t, 'g180-rueckfragen-aus-$pct');
        await _tap(t, context);
        expect(find.textContaining('Dein Ruhepuls'), findsOneWidget);
        await _capture(t, 'g180-messwerte-$pct');
        final dismiss = find.byTooltip('Ausblenden');
        expect(t.getSize(dismiss).shortestSide, greaterThanOrEqualTo(44));
        await _tap(t, dismiss);
        expect(Prefs.getString(kRoughNightDismissed, ''), _night);
        expect(find.text('Eine unruhigere Nacht als sonst'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
