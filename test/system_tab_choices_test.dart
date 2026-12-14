import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/app_shell.dart';
import 'package:openstrap_edge/ui2/system_controls.dart';

void main() {
  testWidgets('Routed iOS tabs offer large choices on hold and preserve short taps', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 720);
    addTearDown(t.view.reset);
    final calls = <String>[];
    final selections = <int?>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (call.method == 'create') {
        final id = call.arguments['id'];
        messenger.setMockMethodCallHandler(MethodChannel('openstrap/system_control/$id'), (call) async {
          calls.add(call.method);
          return call.method == 'routesTabTaps' ? true : null;
        });
      }
      return null;
    });
    final order = ShellDomain.tabOrder;
    await t.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Builder(builder: (context) => Scaffold(
        bottomNavigationBar: SizedBox(height: 60, child: SystemControl.tabs(
          titles: [for (final domain in order) domain.title(context)],
          symbols: [for (final domain in order) domain.symbol],
          index: 0,
          onActivate: selections.add,
        )),
      )),
    ));
    await t.pumpAndSettle();
    expect(calls, contains('showTabs'));
    final bar = find.byType(SystemControl);
    await t.tap(bar);
    await t.pumpAndSettle();
    expect(calls.where((method) => method == 'tapTab'), hasLength(1));
    for (final (index, label) in ['Heute', 'Training', 'Ernährung', 'Schlaf', 'Gesundheit', 'Abbrechen'].indexed) {
      await t.longPress(bar);
      await t.pumpAndSettle();
      expect(find.byType(CupertinoActionSheet), findsOneWidget);
      final chooser = find.text(label);
      await t.ensureVisible(chooser);
      await t.pumpAndSettle();
      final text = t.widget<RichText>(find.descendant(of: chooser, matching: find.byType(RichText)));
      expect(text.textScaler.scale(text.text.style!.fontSize!), greaterThanOrEqualTo(33));
      await t.tap(chooser.hitTestable());
      await t.pumpAndSettle();
      expect(selections, List.generate(index < 5 ? index + 1 : 5, (i) => i));
    }
    expect(calls.where((method) => method == 'tapTab'), hasLength(1));
  });
}
