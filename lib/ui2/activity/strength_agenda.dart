import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../grammar.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../theme.dart';
import 'catalogue.dart';
import 'lift_guide.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'strength_rep_range.dart';
import 'live.dart' show SetHistory;
import 'summary.dart' show formatStrengthWeight, setAmount;
import 'strength_lift_label.dart';
import 'personal_lifts.dart' show PersonalLift;

/// Ordered exactly as the live session. Skipped exercises are kept visible
/// after the working lifts so a weekly or soreness adjustment is discoverable.
class StrengthAgenda extends StatelessWidget {
  final Map<String, int> targets;
  final Set<String> adjusted;
  final Map<String, SetHistory> history;
  final bool loading;
  final ValueChanged<String>? onSwap;
  const StrengthAgenda({
    super.key,
    required this.targets,
    required this.adjusted,
    required this.history,
    required this.loading,
    this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = P.of(context);
    final units = unitsOf(context);
    final large = bigText(context);
    final showModel =
        MediaQuery.sizeOf(context).width >=
        MediaQuery.textScalerOf(context).scale(350);
    final language = Localizations.localeOf(context).languageCode;
    final active = targets.entries.where((e) => e.value > 0).toList();
    final entries = [...active, ...targets.entries.where((e) => e.value == 0)];
    final sets = active.fold<int>(0, (n, e) => n + e.value);
    Widget liftRow(MapEntry<String, int> entry) {
      final key = entry.key;
      final name = exerciseByKey(key)?.labelFor(language) ?? key;
      final rest = entry.value == 0;
      final guide = hasLiftGuide(key);
      final previous = history[key]?.previous;
      final muscle = primaryLiftLabel(key, l);
      final timed =
          key.startsWith(PersonalLift.prefix) &&
          PersonalLift.read()?[key]?.timed == true;
      final target = rest
          ? (l?.soreRest ?? 'Rest today')
          : timed
          ? '${entry.value} × ${language == "de" ? "Dauer" : "Time"}'
          : '${entry.value} × ${repRangeFor(key).label}';
      final last = previous == null
          ? null
          : l?.strengthLastSet(
                  previous.timed || previous.side != null
                      ? setAmount(
                          previous,
                          language == 'de',
                          (kg) =>
                              '${formatStrengthWeight(kg, units)} ${units?.weightUnit ?? "kg"}',
                        )
                      : previous.loadKg == null
                      ? '${previous.reps} ${l.activityLiveRepsUnit}'
                      : '${formatStrengthWeight(previous.loadKg!, units)} ${units?.weightUnit ?? "kg"} × ${previous.reps}',
                ) ??
                'Last set · ${previous.reps} reps';
      final note = adjusted.contains(key)
          ? l?.weekAdjusted ?? 'Adjusted for work already logged this week'
          : null;
      final info = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (muscle != null)
            Text(muscle, style: F.cap.copyWith(color: p.ink2)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  style: F.head.copyWith(
                    color: rest ? p.ink3 : p.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (guide) ...[
                const SizedBox(width: S.x2),
                Icon(CupertinoIcons.info, color: p.ink2, size: 15),
              ],
            ],
          ),
          const SizedBox(height: S.x1),
          Wrap(
            spacing: S.x3,
            runSpacing: S.x1,
            children: [
              Text(
                target,
                style: F.subhead.copyWith(
                  color: p.ink2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (last != null)
                Text(
                  last,
                  style: F.subhead.copyWith(
                    color: p.ink3,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          if (note != null) Text(note, style: F.cap.copyWith(color: p.ink2)),
        ],
      );
      final details = !guide
          ? info
          : Pressable(
              key: ValueKey('guide-$key'),
              semanticLabel: [
                language == 'de' ? 'Anleitung' : 'Technique',
                name,
                ?muscle,
                target,
                ?last,
                ?note,
              ].join(', '),
              onTap: () => showLiftGuide(context, key),
              child: ExcludeSemantics(
                child: !showModel || large
                    ? info
                    : Row(
                        children: [
                          liftThumbnail(context, key, size: 52),
                          const SizedBox(width: S.x3),
                          Expanded(child: info),
                        ],
                      ),
              ),
            );
      final swap = onSwap == null || rest
          ? null
          : Pressable(
              key: ValueKey('swap-$key'),
              semanticLabel:
                  '${language == "de" ? "Übung tauschen" : "Swap exercise"} · $name',
              onTap: () => onSwap!(key),
              child: Container(
                height: 34,
                width: 34,
                decoration: BoxDecoration(
                  color: p.inset,
                  border: Border.all(color: p.cardEdge),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  CupertinoIcons.arrow_right_arrow_left,
                  color: p.ink,
                  size: 17,
                ),
              ),
            );
      return Surface(
        elevation: 0,
        pad: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x3),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  details,
                  if (swap != null)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: swap,
                    ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: details),
                  ?swap,
                ],
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) ...[
          Text(
            l?.bodyCoachLoading ?? 'Reading your training and food logs…',
            style: F.body.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x3),
          const LinearProgressIndicator(),
        ] else ...[
          Text(
            l?.strengthSessionCount(active.length, sets) ??
                '${active.length} exercises · $sets working sets',
            style: F.subhead.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x2),
          for (final (i, entry) in entries.indexed) ...[
            if (i > 0) const SizedBox(height: S.x2),
            liftRow(entry),
          ],
        ],
      ],
    );
  }
}
