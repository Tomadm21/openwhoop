import 'package:flutter/material.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../theme.dart';
import 'growth_plan.dart';

String _key(String exercise) => 'gym.rep_range.$exercise';

RepRange repRangeFor(String exercise) {
  final int saved;
  try {
    saved = Prefs.getInt(_key(exercise), RepRange.standard.min);
  } on TypeError {
    return RepRange.standard;
  }
  return RepRange.values.where((r) => r.min == saved).firstOrNull ??
      RepRange.standard;
}

Future<bool> saveRepRange(String exercise, RepRange range) async {
  final before = repRangeFor(exercise);
  if (await Prefs.setIntAcked(_key(exercise), range.min)) return true;
  await Prefs.setIntAcked(_key(exercise), before.min);
  return false;
}

Future<RepRange?> chooseRepRange(
  BuildContext context,
  String exercise,
  RepRange initial,
) {
  final de = Localizations.localeOf(context).languageCode == 'de';
  var choice = initial;
  return showHealthSheet<RepRange>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: sheetMotion(context),
    builder: (_) => StatefulBuilder(
      builder: (c, redraw) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(exercise, style: F.t2.copyWith(color: p.ink)),
                const SizedBox(height: S.x2),
                Text(
                  de
                      ? 'Wiederholungen pro Arbeitssatz'
                      : 'Reps per working set',
                  style: F.body.copyWith(color: p.ink2),
                ),
                const SizedBox(height: S.x3),
                Surface(
                  pad: const EdgeInsets.symmetric(horizontal: S.x3),
                  child: Column(
                    children: [
                      for (final range in RepRange.values)
                        Semantics(
                          selected: choice == range,
                          child: Pressable(
                            onTap: () => redraw(() => choice = range),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    range.label,
                                    style: F.head.copyWith(color: p.ink),
                                  ),
                                ),
                                if (choice == range)
                                  HealthIcon(
                                    Icons.check_rounded,
                                    color: p.ink,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: S.x3),
                Text(
                  de
                      ? 'Gilt auch beim nächsten Training. Erfasste Sätze und eigene Eingaben bleiben erhalten.'
                      : 'Applies to future workouts too. Logged sets and manual edits stay unchanged.',
                  style: F.subhead.copyWith(color: p.ink2),
                ),
                const SizedBox(height: S.x3),
                FilledButton(
                  onPressed: () => Navigator.pop(c, choice),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.ink, foregroundColor: p.onInk,
                    minimumSize: const Size(0, S.tap),
                  ),
                  child: Text(de ? 'Übernehmen' : 'Apply'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  style: TextButton.styleFrom(
                    foregroundColor: p.ink,
                    minimumSize: const Size(0, S.tap),
                  ),
                  child: Text(de ? 'Abbrechen' : 'Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
