import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart' show P;

/// Offline tour of the four dashboards. No repository, permissions or OS integrations.
class DashboardDemo extends StatelessWidget {
  const DashboardDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final language = l.localeName.startsWith('de') ? 'de' : 'en';
    const screens = ['today', 'activity', 'nutrition', 'statistics'];
    final labels = [
      l.tabToday,
      l.tabActivity,
      l.tabNutrition,
      l.demoStatistics,
    ];
    return DefaultTabController(
      length: screens.length,
      child: Scaffold(
        backgroundColor: P(true).bg,
        appBar: AppBar(
          title: FittedBox(child: Text(l.demoTitle)),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final label in labels) Tab(text: label)],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              for (var i = 0; i < screens.length; i++)
                InteractiveViewer(
                  maxScale: 3,
                  child: Image.asset(
                    'docs/brand/dashboard/$language-${screens[i]}.png',
                    fit: BoxFit.contain,
                    semanticLabel: labels[i],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
