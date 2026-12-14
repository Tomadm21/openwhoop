// The Sleep tab.
//
// Sleep used to be spread over the Home ring, a Health row that opened a
// generic chart, Wellness's "Recovery" sub-tab (need, debt, bedtime), Health's
// Body clock and the alarm in Settings. This tab is the Sleep screen itself,
// with those pieces under the night. The screens are the same ones; only
// where they live changed.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../profile/alarm.dart';
import '../profile/profile.dart' show SetRow, settingsGroup;
import '../ui2.dart';
import '../guides/help_entry.dart';
import 'circadian_detail.dart';
import 'sleep_detail.dart';
import 'health_comparison.dart';
import 'wellness_screen.dart';

class SleepTab extends StatelessWidget {
  const SleepTab({super.key});

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final de = Localizations.localeOf(c).languageCode == 'de';
    return SleepDetail(
      embedded: true,
      todayFooter: const [WellnessScreen(sleepPlanOnly: true)],
      footer: [
        settingsGroup(c, l?.sleepTabMoreTitle ?? 'Alarm and body clock', [
          SetRow(
            LucideIcons.chartLine,
            C.indigo,
            de ? 'Schlafleistung und Defizit' : 'Sleep performance and debt',
            sub: de ? 'WHOOP-Import vergleichen' : 'Compare WHOOP export',
            onTap: () => showHealthComparison(c, preset: (
              CompareMeasure.whoopPerformance, CompareMeasure.whoopDebt,
            )),
          ),
          if (_hasBand(c))
            SetRow(
              LucideIcons.alarmClock,
              C.orange,
              l?.settingsAlarmRowTitle ?? 'Alarm',
              sub: l?.alarmScheduleGroup ?? 'Weekly schedule',
              onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(
                  builder: (_) => const AlarmScreen())),
            ),
          SetRow(
            LucideIcons.sunMoon,
            C.indigo,
            l?.healthBodyClockTitle ?? 'Body clock',
            sub: l?.healthChronotypeJetlagRegularity ??
                'Natural bedtime, weekend shift and schedule consistency',
            onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(
                builder: (_) => const CircadianDetail())),
          ),
        ]),
        const HelpEntry(topic: GuideTopic.sleep),
      ],
    );
  }
}

/// A band is paired, or there is no AppState above (gallery, goldens: as
/// before). Selected, so pairing or forgetting a band redraws the tab.
bool _hasBand(BuildContext c) {
  try {
    return c.select<AppState, bool>((a) => a.isPaired);
  } catch (_) {
    return true;
  }
}
