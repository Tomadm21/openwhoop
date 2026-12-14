import '../grammar.dart' show HealthChoice;
import '../health_icon.dart';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/decimal_text.dart';
import '../../l10n/date_text.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../theme.dart';
import 'catalogue.dart';
import 'growth_review.dart';
import 'summary.dart' show formatStrengthWeight;

class GrowthReviewCard extends StatelessWidget {
  final GrowthReview? review;
  final SessionAdvice? advice;
  final List<String> plan;
  final DayFeeling? feeling;
  final bool applied, failed;
  final VoidCallback onRetry, onNutrition;
  final ValueChanged<DayFeeling?> onFeeling;
  final ValueChanged<bool> onApply;
  const GrowthReviewCard({
    super.key,
    required this.review,
    required this.advice,
    required this.plan,
    required this.feeling,
    required this.applied,
    required this.failed,
    required this.onRetry,
    required this.onNutrition,
    required this.onFeeling,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = P.of(context);
    final r = review;
    final language = Localizations.localeOf(context).languageCode;
    String name(String key) => exerciseByKey(key)?.labelFor(language) ?? key;
    final u = unitsOf(context);
    String setText(WorkSet s) =>
        '${formatStrengthWeight(s.kg, u)} ${u?.weightUnit ?? 'kg'} × ${s.reps}';
    final recorded = plan.where(
      (key) => r?.lifts[key]?.visits.isNotEmpty == true,
    );
    final move = advice?.move;
    final lift = name(advice?.lift ?? '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: S.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (r == null) ...[
            Text(
              failed
                  ? (l?.bodyCoachError ??
                        'Could not load your review. Your regular plan is available.')
                  : (l?.bodyCoachLoading ??
                        'Reading your training and food logs…'),
            ),
            if (failed)
              TextButton(
                onPressed: onRetry,
                child: Text(l?.homeTryAgain ?? 'Try again'),
              ),
          ] else ...[
            Text(l?.bodyCoachFeeling ?? 'How recovered do you feel today?'),
            Wrap(
              spacing: S.x2,
              children: [
                for (final (value, label) in [
                  (DayFeeling.recovered, l?.bodyCoachFit ?? 'Recovered'),
                  (DayFeeling.tired, l?.bodyCoachTired ?? 'Under-recovered'),
                ])
                  HealthChoice(
                    label: Text(label),
                    selected: (feeling ?? r.journalFeeling) == value,
                    onSelected: (_) =>
                        onFeeling(feeling == value ? null : value),
                  ),
              ],
            ),
            const SizedBox(height: S.x2),
            Text(switch (move) {
              CoachMove.lighter =>
                l?.bodyCoachLight ??
                    'Take one set off each exercise and pause progression today.',
              CoachMove.nutrition =>
                l?.bodyCoachFood ??
                    'Keep the planned sets. Focus on the nutrition targets below.',
              CoachMove.bandHold =>
                l?.weekBandHold ??
                    'Repeat loads today: high strain alongside limited recovery.',
              CoachMove.hold =>
                l?.bodyCoachHold ??
                    'Performance is down on multiple lifts. Repeat the loads and check recovery.',
              CoachMove.reviewLift =>
                l?.bodyCoachReview(lift) ??
                    'Review $lift before adding sets. Check technique and exercise choice.',
              CoachMove.retainSet =>
                l?.soreRetain(lift) ?? 'Keep the additional set of $lift.',
              CoachMove.trialSet =>
                l?.bodyCoachTrial(lift) ??
                    'Try one additional set of $lift today.',
              CoachMove.progress =>
                l?.bodyCoachProgress ??
                    'Performance is increasing. Continue the regular progression.',
              _ =>
                l?.bodyCoachBaseline ??
                    'Continue the base plan and record actual sets and effort.',
            }, style: F.body.copyWith(color: p.ink, fontWeight: FontWeight.w600)),
            if (move == CoachMove.lighter ||
                move == CoachMove.hold ||
                move == CoachMove.bandHold ||
                move == CoachMove.trialSet ||
                move == CoachMove.retainSet)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(l?.bodyCoachApply ?? 'Apply to this session'),
                value: applied,
                onChanged: onApply,
              ),
            if (r.lowProtein)
              Text(
                l?.bodyCoachProteinGap(
                      (r.proteinGoal! - r.protein.value!).round(),
                    ) ??
                    'Add protein to reach the daily target.',
              ),
            if (r.lowEnergy)
              Text(
                l?.bodyCoachEnergyGap(
                      (r.kcalGoal! - r.energy.value!).round(),
                    ) ??
                    'Intake is below your energy target.',
              ),
            if (r.trendAdjustment != null)
              Text(switch (r.trendAdjustment) {
                100 =>
                  l?.bodyCoachKcalUp ??
                      'Weight trend: the calorie target is 100 kcal above logged intake.',
                -100 =>
                  l?.bodyCoachKcalDown ??
                      'Weight trend: the calorie target is 100 kcal below logged intake.',
                0 =>
                  l?.bodyCoachKcalKeep ??
                      'Weight trend: maintain your average intake.',
                _ =>
                  l?.bodyCoachFoodGap ??
                      'Your recent logged intake is below a daily target.',
              }),
            if (r.energy.value == null && r.protein.value == null)
              Text(
                l?.bodyCoachNoFoodWeek ??
                    'No complete day of food logging in the last seven days.',
              ),
            if (move == CoachMove.nutrition)
              TextButton(
              onPressed: onNutrition,
              child: Text(l?.bodyCoachOpenFood ?? 'Open nutrition goals'),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(l?.bodyCoachEvidence ?? 'Your recent data'),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (r.energy.value != null ||
                          r.protein.value != null) ...[
                        Text(
                          l?.nutritionSevenDayAvg ?? 'Seven-day average',
                          style: F.head.copyWith(color: p.ink),
                        ),
                        for (final (label, mean, unit) in [
                          (
                            l?.nutritionLabelEnergy ?? 'Energy',
                            r.energy,
                            'kcal',
                          ),
                          (l?.growthProtein ?? 'Protein', r.protein, 'g'),
                        ])
                          if (mean.value != null)
                            Text(
                              '$label · ${mean.value!.round()} $unit · ${l?.nutritionMeanOfDays(mean.days) ?? "${mean.days} complete days"}',
                            )
                          else
                            Text(
                              l?.nutritionNothingToMeasure(label) ??
                                  'No complete data for $label.',
                            ),
                        const SizedBox(height: S.x2),
                      ],
                      if (r.kcalGoal != null || r.proteinGoal != null) ...[
                        Text(
                          l?.nutritionYourTargetsSection ?? 'Your targets',
                          style: F.head.copyWith(color: p.ink),
                        ),
                        if (r.kcalGoal != null)
                          Text(
                            '${l?.nutritionDailyEnergy ?? 'Daily energy'} · ${r.kcalGoal} kcal',
                          ),
                        if (r.proteinGoal != null)
                          Text(
                            '${l?.nutritionDailyProtein ?? 'Daily protein'} · ${r.proteinGoal} g',
                          ),
                        const SizedBox(height: S.x2),
                      ],
                      if (move != CoachMove.nutrition)
                        TextButton(onPressed: onNutrition,
                            child: Text(l?.bodyCoachOpenFood ?? 'Open nutrition goals')),
                      if (r.whoop case final history?
                          when history.days.isNotEmpty ||
                              history.journal.isNotEmpty ||
                              history.recentWorkouts > 0 ||
                              history.strengthDays.isNotEmpty) ...[
                        Text(
                          l?.whoopCoachHistory ?? 'WHOOP export',
                          style: F.head.copyWith(color: p.ink),
                        ),
                        Text(
                          l?.whoopHistoryCounts(
                                history.days.length,
                                history.strengthDays.length,
                              ) ??
                              '${history.days.length} recent days · ${history.strengthDays.length} strength days this week',
                        ),
                        if (history.recentWorkouts > 0)
                          Text(
                            '${l?.whoopSessions ?? "Workouts"} · ${history.recentWorkouts}',
                          ),
                        if (history.journal.isNotEmpty) ...[
                          const SizedBox(height: S.x2),
                          Text(
                            l?.whoopJournal ?? 'WHOOP journal',
                            style: F.head.copyWith(color: p.ink),
                          ),
                          for (final entry in history.journal.where(
                            (entry) => entry.date == history.journal.first.date,
                          ))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(entry.question),
                              subtitle: Text(
                                [
                                  displayDay(entry.date, l),
                                  if (entry.note != null) entry.note!,
                                ].join(' · '),
                              ),
                              trailing: HealthIcon(
                                entry.yes ? Icons.check : Icons.close,
                                semanticLabel: entry.yes
                                    ? l?.whoopYes ?? 'Yes'
                                    : l?.whoopNo ?? 'No',
                              ),
                            ),
                        ],
                        const SizedBox(height: S.x3),
                      ],
                      for (final k in recorded)
                        Builder(
                          builder: (_) {
                            final v = r.lifts[k]!;
                            final visits = v.visits;
                            final trend = switch (v.trend) {
                              LiftTrend.rising =>
                                l?.bodyCoachRising ?? 'improving',
                              LiftTrend.falling =>
                                l?.bodyCoachFalling ?? 'declining',
                              LiftTrend.level =>
                                l?.bodyCoachLevel ?? 'unchanged',
                              _ => l?.bodyCoachUnclear ?? 'inconclusive',
                            };
                            final dose = v.dose;
                            final lines = [
                              '${name(k)} · $trend (${visits.length}/4)',
                              if (visits.length > 1)
                                '${setText(visits.first.first)} → ${setText(visits.last.first)}'
                              else
                                setText(visits.single.first),
                            ];
                            if (dose != null) {
                              final before = displayFixed(dose.oldMean, 1);
                              final after = displayFixed(dose.newMean, 1);
                              lines.add(
                                l?.soreDose(
                                      before,
                                      after,
                                      dose.oldDays,
                                      dose.newDays,
                                    ) ??
                                    'Sets per visit: $before → $after (${dose.oldDays} and ${dose.newDays} days)',
                              );
                            }
                            return Text(
                              lines.join('\n'),
                              style: F.body.copyWith(color: p.ink),
                            );
                          },
                        ),
                      const SizedBox(height: S.x2),
                      Text(
                        recorded.isEmpty
                            ? l?.bodyCoachNoLiftHistory ??
                                  'Log comparable sets for the same exercise on four training days.'
                            : l?.bodyCoachMethod ??
                                  'Compared: first recorded working sets at RPE 7–10 on four dates spanning at least two weeks.',
                      ),
                      if (r.readiness != null)
                        Text(
                          l?.bodyCoachReady(r.readiness!) ??
                              'Recovery today · ${r.readiness}/100',
                        ),
                      if (r.journalFeeling != null && feeling == null)
                        Text(
                          l?.bodyCoachJournal ??
                              'Recovery response from today’s journal.',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
