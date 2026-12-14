import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/import/journal_csv_import.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/app.dart' show resolveRoute;
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/onboarding/welcome.dart';

String _missingUnit(AppLocalizations l) => l.csvMissingUnit;
const _refusal = (file: null, row: RejectedRow(3, _missingUnit));

// The gate's welcome/pairing switch, on the real AppState.route and
// resolveRoute. Finishing onboarding swaps WelcomeView out in the same frame,
// which is how a lossy import's report used to vanish before it was drawn.
class _Gate extends StatelessWidget {
  final ImportOutcome outcome;
  final bool holding;
  const _Gate(this.outcome, {required this.holding});
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final raw = context.select<AppState, AppRoute>((a) => a.route);
    final r = resolveRoute(raw, pairingSkipped: false, profileSeen: false);
    return switch (r) {
      AppRoute.welcome => WelcomeView(
          onNew: () {},
          onImport: () {},
          outcome: outcome,
          onContinue: holding ? app.completeImportOnboard : null),
      _ => Scaffold(body: Text('PAIRING:${r.name}')),
    };
  }
}

Future<AppState> _fresh() async {
  SharedPreferences.setMockInitialValues({});
  return AppState()..initialized = true;
}

void main() {
  testWidgets('a lossy onboarding import stays on its report until Continue',
      (tester) async {
    final app = await _fresh();
    addTearDown(app.dispose);
    const o = ImportOutcome(
        source: 'Vendor CSV export',
        days: 30,
        rejectedRows: [_refusal],
        rollupError: 'boom');
    final hold = await settleOnboardImport(app, o);
    expect(hold, isTrue);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app, child: MaterialApp(home: _Gate(o, holding: hold))));
    await tester.pump();
    expect(app.route, AppRoute.welcome);
    expect(find.byType(ImportReport), findsOneWidget);
    expect(find.textContaining('Re-analyze everything'), findsOneWidget);
    // The only way on is Continue, below the report.
    expect(find.text('Set up my band'), findsNothing);

    await tester.scrollUntilVisible(find.text('Continue'), 200);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(app.route, AppRoute.pairing);
    expect(find.text('PAIRING:pairing'), findsOneWidget);
  });

  testWidgets('a partial import offers the picker for the refused input', (tester) async {
    var picks = 0;
    for (final (outcome, action) in const [
      (ImportOutcome(source: 'Journal CSV', journalRows: 1, rejectedRows: [_refusal]),
          'Choose corrected file'),
      (ImportOutcome(source: 'Backup', days: 1, readError: 'corrupt backup'),
          'Try another file'),
    ]) {
      await tester.pumpWidget(MaterialApp(home: WelcomeView(
        outcome: outcome,
        onImport: () => picks++,
        onNew: () => fail('unexpected onboarding reset'),
        onContinue: () => fail('unexpected navigation'),
      )));
      await tester.ensureVisible(find.text(action));
      await tester.tap(find.text(action));
    }
    expect(picks, 2);
  });

  testWidgets('every rejected row keeps its file, number and localized cause', (tester) async {
    final issues = [
      for (var line = 2; line <= 9; line++)
        (file: 'journal.csv', row: RejectedRow(line, (l) => l.csvInvalidDate('cell $line'))),
      (file: 'lab.csv', row: const RejectedRow(2, _missingUnit)),
    ];
    var picks = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: ImportReport(
        ImportOutcome(source: 'CSV', rejectedRows: issues, readError: 'vendor.csv'),
        onChooseFile: () => picks++,
      ))),
    ));
    expect(find.text('9 Zeilen wurden abgelehnt'), findsOneWidget);
    expect(find.text('Es wurde nichts importiert'), findsOneWidget);
    final more = find.text('Weitere anzeigen (3)');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pump();
    for (var line = 2; line <= 9; line++) {
      final refusal = find.ancestor(of: find.textContaining('„cell $line“'),
          matching: find.byType(MergeSemantics)).first;
      expect(find.descendant(of: refusal, matching: find.text('Zeile $line')), findsOneWidget);
      expect(find.descendant(of: refusal, matching: find.text('journal.csv')), findsOneWidget);
    }
    expect(find.text('lab.csv'), findsOneWidget);
    expect(find.text('Die Einheit fehlt'), findsOneWidget);
    expect(find.text('vendor.csv'), findsOneWidget);
    final retry = find.text('Korrigierte Datei wählen');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    expect(picks, 1);
  });

  testWidgets('a clean onboarding import moves straight on to pairing',
      (tester) async {
    final app = await _fresh();
    addTearDown(app.dispose);
    const o = ImportOutcome(source: 'OpenStrap backup', days: 30);
    expect(await settleOnboardImport(app, o), isFalse);
    expect(app.route, AppRoute.pairing);
  });

  testWidgets('an import that landed nothing leaves onboarding open',
      (tester) async {
    final app = await _fresh();
    addTearDown(app.dispose);
    const o = ImportOutcome(
        source: 'Vendor CSV export', rejectedRows: [_refusal]);
    expect(await settleOnboardImport(app, o), isFalse);
    expect(app.route, AppRoute.welcome);
  });

  test('every part of the report that says something was refused holds', () {
    const base = ImportOutcome(source: 's', days: 1);
    expect(base.needsReading, isFalse);
    for (final o in const [
      ImportOutcome(source: 's', days: 1, rejectedRows: [_refusal]),
      ImportOutcome(source: 's', days: 1, readError: 'x'),
      ImportOutcome(source: 's', days: 1, rollupError: 'x'),
      ImportOutcome(source: 's', days: 1, lateRows: 1),
      ImportOutcome(source: 's', days: 1, strandedDays: 1),
      ImportOutcome(source: 's', days: 1, corruptTables: {'t'}),
      ImportOutcome(source: 's', days: 1, archiveBucketsSkipped: 1),
    ]) {
      expect(o.needsReading, isTrue);
    }
  });
}
