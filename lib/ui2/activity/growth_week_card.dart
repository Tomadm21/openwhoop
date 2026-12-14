import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/decimal_text.dart';
import '../../models/metric.dart';
import 'growth_review.dart';
import '../theme.dart';
import 'growth_band.dart';
import 'growth_week.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart';

class GrowthWeekCard extends StatelessWidget {
  final GrowthWeek history;
  final WeekPrescription plan;
  final GrowthReview review;
  const GrowthWeekCard({
    super.key,
    required this.history,
    required this.plan,
    required this.review,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final b = review.band;
    final whoop = review.whoop;
    final d = b?.data;
    final measures = <String>[];
    void add(String label, num? value, String unit, [int places = 0]) {
      if (value != null && value.isFinite) {
        measures.add(
          '$label · ${displayFixed(value, places)} $unit'.trimRight(),
        );
      }
    }

    void metric(String label, Metric m, String unit, [int places = 0]) =>
        add(label, GrowthBand.value(m), unit, places);
    final imported = whoop?.days[whoop.today];
    for (final (field, label, unit, decimals) in [
      ('recovery', l?.weekRecovery ?? 'Recovery', '/100', 0),
      ('strain', l?.weekStrain ?? 'Strain', '/21', 1),
      ('asleepMin', l?.healthRowSleep ?? 'Sleep', 'min', 0),
      ('sleepNeed', l?.weekSleepNeed ?? 'Sleep need', 'min', 0),
      ('effPct', l?.weekEfficiency ?? 'Sleep efficiency', '%', 0),
      ('rmssd', 'HRV', 'ms', 0),
      ('rhr', l?.healthRowRestingHr ?? 'Resting heart rate', 'bpm', 0),
      ('resp', l?.healthRowRespRate ?? 'Respiratory rate', '/min', 1),
      (
        'caloriesTotal',
        l?.weekEnergy ?? 'Estimated expenditure today',
        'kcal',
        0,
      ),
    ]) {
      final reading = growthBandReading(b, imported, field);
      if (reading != null) {
        add(
          reading.whoop ? '$label · WHOOP' : label,
          reading.value,
          unit,
          decimals,
        );
      }
    }
    if (b != null && d != null) {
      add(l?.weekHabitual ?? 'Usual sleep duration', b.habitualHours, 'h', 1);
      if (b.night) {
        final h = d.hrv;
        if (h != null && h.confidence > 0) {
          add(l?.weekHrvBase ?? 'Usual HRV', h.baseline, 'ms');
        }
        add(
          l?.weekPulseDelta ?? 'Resting HR vs usual',
          d.nocturnal?.vsBaselineBpm,
          'bpm',
          1,
        );
        add(
          l?.healthRowSkinTemp ?? 'Skin temperature',
          b.skinDeltaC,
          'Δ °C',
          1,
        );
        add(l?.healthRowStress ?? 'Stress', d.stress?.score, '/100');
      }
      if (b.activity) {
        add(l?.weekAcute ?? 'Short-term load', b.acute, '', 1);
        add(l?.weekChronic ?? 'Long-term load', b.chronic, '', 1);
        add(l?.weekCeiling ?? 'Upper strain target', b.strainCeiling, '/21', 1);
        metric(l?.healthTypeSteps ?? 'Steps', d.steps, '');
        metric(l?.healthRowWearTime ?? 'Wear time', d.wearTime, 'min');
      }
    }
    final reasons = [
      if (review.shortNight) l?.weekShort ?? 'Sleep below personal need',
      if (review.lowRecovery) l?.weekLow ?? 'Low overnight recovery',
      if (whoop?.highLoad == true) l?.whoopHighLoad ?? 'High recent strain',
      if (whoop?.reportedSore == true)
        l?.whoopJournalSore ?? 'Muscle soreness reported today',
      if (b?.aboveStrain == true) l?.weekHigh ?? 'Strain above today’s target',
      if (b?.loadAndPulse == true) l?.weekLoad ?? 'Elevated training load',
      if (b?.unusualNight == true)
        l?.weekUnusual ?? 'Unusual overnight vital signs',
    ];
    String sets(double n) => displayFixed(n, n == n.round() ? 0 : 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(l?.weekBalance ?? 'Muscle groups this week'),
          subtitle: Text(
            l?.weekDays(history.loggedDays, plan.remainingDays) ??
                '${history.loggedDays} logged training days · ${plan.remainingDays} still planned',
          ),
          children: [
            Text(
              l?.weekLegend ??
                  'Logged / planned sets, Monday to Sunday. Main muscles count fully and assisting muscles count half.',
            ),
            for (final m in MuscleArea.values)
              if (plan.goal.containsKey(m) || history.done.containsKey(m))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(areaName(m, l)),
                  trailing: Text(
                    '${sets(history.done[m] ?? 0)} / ${plan.goal.containsKey(m) ? sets(plan.goal[m]!) : "—"}',
                  ),
                ),
            if (history.uncounted > 0)
              Text(
                l?.weekUncounted(history.uncounted) ??
                    '${history.uncounted} sets could not be classified.',
              ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(l?.weekBand ?? 'Wearable data today'),
          subtitle: Text(
            reasons.isNotEmpty
                ? reasons.join(' · ')
                : measures.isEmpty
                ? (l?.weekNoBand ?? 'No usable current measurements')
                : (l?.weekNoLimit ??
                      'No additional limit from the available measurements'),
          ),
          children: [
            if (reasons.isNotEmpty)
              Text(l?.weekLimit ?? 'The coach leaves out optional extra sets.'),
            for (final line in measures)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.x1),
                  child: Text(line),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
