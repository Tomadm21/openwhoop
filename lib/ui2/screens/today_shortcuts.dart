import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/day_label.dart';
import '../../state/app_state.dart';
import '../activity/picker.dart';
import '../grammar.dart';
import '../profile/alarm.dart';
import '../theme.dart';
import 'journal_compose.dart';
import 'metric_detail.dart';
import 'log_workout.dart';
import 'naps.dart';
import 'sleep_detail.dart';
import 'workout_screen.dart' show activityHost, loadSetHistory;

class TodayShortcuts extends StatelessWidget {
  const TodayShortcuts({super.key, required this.onReturn});

  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final alarm = context.select<AppState, (DateTime?, AlarmArmState)?>(
      (app) => app.isPaired ? alarmArmOf(app) : null,
    );
    Future<void> open(Widget screen) async {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => screen));
      if (context.mounted) onReturn();
    }

    void chooseActivity() {
      final app = context.read<AppState>();
      final weight = app.user?['weight_kg'];
      final history = loadSetHistory();
      open(
        FutureBuilder(
          future: history,
          builder: (_, snapshot) {
            if (!snapshot.hasData) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator.adaptive()),
              );
            }
            return ActivityPicker(
              host: activityHost(app, history: snapshot.requireData),
              weightKg: weight is num ? weight.toDouble() : null,
            );
          },
        ),
      );
    }

    Widget shortcut(
      String id,
      IconData icon,
      String label,
      VoidCallback onTap,
    ) => KeyedSubtree(
      key: ValueKey('today-$id'),
      child: actionShortcut(context, icon, label, onTap),
    );

    return Section(
      de ? 'Schnellzugriffe' : 'Shortcuts',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (alarm case (final at, final arm)) ...[
            KeyedSubtree(
              key: const ValueKey('today-alarm'),
              child: alarmDoor(context, at, arm),
            ),
            const SizedBox(height: S.x2),
          ],
          shortcutPair(
            context,
            shortcut(
              'activity',
              LucideIcons.circlePlus,
              de ? 'Aktivität starten' : 'Start activity',
              chooseActivity,
            ),
            shortcut(
              'log-workout',
              LucideIcons.calendarPlus,
              de ? 'Training nachtragen' : 'Log past workout',
              () => open(const LogWorkout()),
            ),
          ),
          const SizedBox(height: S.x2),
          shortcutPair(
            context,
            shortcut(
              'log-sleep',
              LucideIcons.moon,
              de ? 'Schlaf nachtragen' : 'Log sleep',
              () => open(SleepDetail(day: todayLabel())),
            ),
            shortcut(
              'log-nap',
              LucideIcons.sun,
              de ? 'Nickerchen nachtragen' : 'Log nap',
              () => open(NapsScreen(day: todayLabel())),
            ),
          ),
          const SizedBox(height: S.x2),
          shortcutPair(
            context,
            shortcut(
              'weight',
              LucideIcons.scale,
              de ? 'Gewicht eintragen' : 'Log weight',
              () => open(
                JournalCompose(date: todayLabel(), initialField: 'weight_kg'),
              ),
            ),
            shortcut(
              'steps',
              LucideIcons.footprints,
              de ? 'Schritte' : 'Steps',
              () => open(const MetricDetail('steps')),
            ),
          ),
          const SizedBox(height: S.x2),
          shortcutPair(
            context,
            shortcut(
              'energy',
              LucideIcons.flame,
              de ? 'Aktive Energie' : 'Active energy',
              () => open(const MetricDetail('calories')),
            ),
            shortcut(
              'water',
              LucideIcons.droplet,
              de ? 'Wasser eintragen' : 'Log water',
              () => open(
                JournalCompose(date: todayLabel(), initialField: 'water_ml'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
