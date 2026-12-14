import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/profile/settings.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalConsent extends AppState {
  _LocalConsent() : super.forTesting();
  int calls = 0;
  bool failSave = false;

  @override
  Future<void> setTelemetryConsent(bool on) async {
    calls++;
    telemetryConsent = on;
    notifyListeners();
    if (failSave) throw StateError('Write rejected');
  }
}

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: const Locale('de'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: child,
);

void main() {
  testWidgets(
    'cycle status toggles directly and its info preserves the setting',
    (t) async {
      var enabled = false;
      await t.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (_, setState) => MoreSettingsView(
              units: 'Metrisch',
              appearance: 'Hell',
              phoneSteps: false,
              cycleTracking: enabled,
              onToggleCycleTracking: () => setState(() => enabled = !enabled),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final l = lookupAppLocalizations(const Locale('de'));
      final tile = find.byType(SwitchListTile);
      await t.ensureVisible(tile.first);
      expect(
        t.getSemantics(tile.first).getSemanticsData().label,
        contains(l.settingsCycleTrackingRowTitle),
      );
      expect(
        find.descendant(of: tile.first, matching: find.text(l.stateOff)),
        findsOneWidget,
      );
      await t.tap(find.byTooltip(l.settingsCycleTrackingRowSubHealth));
      await t.pumpAndSettle();
      expect(find.text(l.settingsCycleTrackingRowSubHealth), findsOneWidget);
      await t.tap(find.text(l.settingsOk));
      await t.pumpAndSettle();
      expect(enabled, isFalse);
      await t.tap(find.text(l.settingsCycleTrackingRowTitle));
      await t.pumpAndSettle();
      expect(enabled, isTrue);
      expect(
        find.descendant(of: tile.first, matching: find.text(l.stateOn)),
        findsOneWidget,
      );
    },
  );

  testWidgets('community requests each start their cooldown only when shown', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.ensureLoaded();
    await Prefs.reload();
    await t.pumpWidget(_host(const Scaffold(body: CommunityNudge())));
    await t.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('de'));
    expect(find.text(l.nudgeDiscordTitle), findsOneWidget);
    expect(find.text(l.nudgeDonateTitle), findsNothing);
    expect(Prefs.getInt('nudge.donate.last_shown_ms', 0), 0);
    await t.tap(find.text(l.nudgeDontShowAgain));
    await t.pumpAndSettle();
    expect(find.text(l.nudgeDonateTitle), findsNothing);
    expect(Prefs.getInt('nudge.donate.last_shown_ms', 0), 0);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(_host(const Scaffold(body: CommunityNudge())));
    await t.pumpAndSettle();
    expect(find.text(l.nudgeDonateTitle), findsOneWidget);
    expect(Prefs.getInt('nudge.donate.last_shown_ms', 0), greaterThan(0));
    expect(Prefs.getBool('nudge.discord.dismissed', false), isTrue);
  });

  testWidgets('the German diagnostics notice exposes an immediate opt-out', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.ensureLoaded();
    final app = _LocalConsent()..telemetryConsent = true;
    final l = lookupAppLocalizations(const Locale('de'));
    await t.pumpWidget(
      _host(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const Scaffold(body: TelemetryNotice()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(l.diagnosticsActive), findsOneWidget);
    expect(find.text(l.settingsCrashReportsRowSub), findsOneWidget);
    expect(find.text(l.diagnosticsKeepOn).hitTestable(), findsOneWidget);
    await t.tap(find.text(l.diagnosticsTurnOff));
    await t.pumpAndSettle();
    expect(app.calls, 1);
    expect(app.telemetryConsent, isFalse);
    expect(find.text(l.diagnosticsActive), findsNothing);
  });
  testWidgets('a failed opt-out stays visible and can be saved on retry', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.ensureLoaded();
    await Prefs.reload();
    final app = _LocalConsent()
      ..telemetryConsent = true
      ..failSave = true;
    final l = lookupAppLocalizations(const Locale('de'));
    await t.pumpWidget(
      _host(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const Scaffold(body: TelemetryNotice()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text(l.diagnosticsTurnOff));
    await t.pumpAndSettle();
    expect(app.telemetryConsent, isFalse);
    expect(find.text(l.diagnosticsSaveFailed), findsOneWidget);
    expect(find.text(l.diagnosticsKeepOn), findsNothing);
    app.failSave = false;
    await t.tap(find.text(l.diagnosticsTurnOff));
    await t.pumpAndSettle();
    expect(app.calls, 2);
    expect(find.text(l.diagnosticsSaveFailed), findsNothing);
  });
}
