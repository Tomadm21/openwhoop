import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/live.dart';
import 'package:openstrap_edge/ui2/activity/summary.dart';
import 'package:openstrap_edge/ui2/activity/superset.dart';
import 'package:openstrap_edge/ui2/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  const a = 'bench_press', b = 'leg_press', c = 'barbell_row';
  const plan = [a, b, c];
  final activity = activityByName('weight_training')!;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    LiveDraft.clear();
    LiveDraft.begin(activity);
    addTearDown(LiveDraft.clear);
  });
  test('untrusted group data cannot reassign an exercise or create loops', () {
    expect(
      validSupersets([
        [a],
        [a, a],
        [b, 'invalid'],
        [1, c],
        [a, c],
        [c, b],
        false,
      ], plan),
      [
        [a, c],
      ],
    );
    expect(
      validSupersets(
        [
          [a, c],
        ],
        [a, b],
      ),
      isEmpty,
    );
  });
  test(
    'unequal targets, non-adjacent members, free rounds and exhausted groups',
    () {
      ({String next, bool rest}) next(String k, Set<String> left) =>
          afterSuperset(
            current: k,
            group: [a, c],
            plan: plan,
            pending: left.contains,
          );
      expect(next(a, {a, b, c}), (next: c, rest: false));
      expect(next(c, {a, b, c}), (next: a, rest: true));
      expect(next(c, {b, c}), (next: c, rest: true));
      expect(next(a, {b}), (next: b, rest: true));
      expect(next(c, {}), (next: c, rest: true));
      expect(
        afterSuperset(
          current: a,
          group: [a, b, c],
          plan: plan,
          pending: (k) => k == c,
        ),
        (next: c, rest: false),
      );
    },
  );
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'group stays session-local, round rest and weights survive restart at ${scale}x',
      (t) async {
        t.view
          ..physicalSize = const Size(375, 812)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final writes = <List<LoggedSet>>[];
        Future<void> mount() async {
          await t.pumpWidget(
            MaterialApp(
              locale: const Locale('de'),
              theme: buildTheme(Brightness.light),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(
                  ctx,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: LiveStrength(
                activity,
                gymPlan: plan,
                gymSets: 2,
                onSets: writes.add,
                history: {
                  for (final k in plan)
                    k: SetHistory(
                      completed: [
                        LoggedSet(
                          k,
                          9,
                          loadKg: k == a ? 40 : 70,
                          at: DateTime(2026, 1, 1),
                        ),
                      ],
                    ),
                },
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        Future<void> restart() async {
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
          LiveDraft.debugForget();
          await mount();
        }

        Future<void> tap(Finder f) async {
          await Scrollable.ensureVisible(t.element(f), alignment: .5);
          await t.pumpAndSettle();
          expect(f.hitTestable(), findsOneWidget);
          await t.tap(f.hitTestable());
          await t.pumpAndSettle();
        }

        await mount();
        final create = find.byKey(const ValueKey('create-superset'));
        final member = find.byKey(const ValueKey('superset-leg_press'));
        await tap(find.byKey(const ValueKey('live-exercise-options')));
        await tap(create);
        await tap(member);
        await tap(find.text('Abbrechen'));
        expect(LiveDraft.current!.data['supersets'], isNull);
        await tap(find.byKey(const ValueKey('live-exercise-options')));
        await tap(create);
        await tap(member);
        await tap(find.text('Übernehmen'));
        expect(writes, isEmpty);
        expect(LiveDraft.current!.data['supersets'], [
          [a, b],
        ]);
        await tap(find.text('Satz erfassen'));
        expect(writes.last.single.loadKg, 40);
        expect(find.text('Pause überspringen'), findsNothing);
        expect(find.textContaining('Supersatz · 2/2'), findsOneWidget);
        await restart();
        expect(find.textContaining('Supersatz · 2/2'), findsOneWidget);
        await tap(find.text('Satz erfassen'));
        expect(writes.last.map((s) => s.exerciseKey), [a, b]);
        expect(writes.last.last.loadKg, 70);
        expect(find.text('Pause überspringen'), findsOneWidget);
        await tap(find.textContaining('+30'));
        expect(LiveDraft.current!.data['strength_rest_until'], isA<int>());
        await restart();
        await tap(find.text('Pause überspringen'));
        expect(LiveDraft.current!.data['strength_rest_until'], isNull);
        expect(find.textContaining('Supersatz · 1/2'), findsOneWidget);
        await tap(find.byKey(const ValueKey('edit-superset')));
        await tap(find.text('Gruppe auflösen'));
        expect(LiveDraft.current!.data['supersets'], isEmpty);
        expect(writes.length, 2);
        expect((LiveDraft.current!.data['sets'] as List), hasLength(2));
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
