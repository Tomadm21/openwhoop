import '../../data/day_label.dart';
import '../../data/band_reading.dart';
import '../../models/metric.dart';
import '../../models/payloads.dart';

/// The same local daily payload as Home. A previous/provisional night is
/// deliberately invisible to today's prescription.
class GrowthBand {
  final TodayData data;
  final bool whoopDay;
  final bool night, activity, unusualNight, recentHistory, loadAndPulse;
  final double? strainCeiling, acute, chronic, skinDeltaC, habitualHours;
  GrowthBand._(
    this.data,
    this.whoopDay,
    this.night,
    this.activity,
    this.unusualNight,
    this.strainCeiling,
    this.acute,
    this.chronic,
    this.skinDeltaC,
    this.recentHistory,
    this.loadAndPulse,
    this.habitualHours,
  );

  factory GrowthBand.fromToday(Map<String, dynamic> payload, String today) {
    final data = TodayData.fromJson(payload);
    final status = data.status;
    final current = status?.todayDay == today;
    final night =
        current &&
        status!.overnightReady &&
        status.overnightDay == today &&
        !status.showingPriorOvernight;
    // getToday may supply same-day wake features before the activity settles.
    final activity =
        current && (status!.activityDay == null || status.activityDay == today);
    final anomaly = payload['anomaly'];
    final illness = payload['illness'];
    final unusual =
        night &&
        ((anomaly is Map &&
                anomaly['date'] == today &&
                anomaly['flagged'] == true) ||
            (illness is Map &&
                illness['date'] == today &&
                illness['state'] == 'red'));
    final coach = payload['coach'];
    final target = coach is Map ? coach['strain_target'] : null;
    final high = target is Map ? target['high'] : null;
    final built = payload['crossday_date'];
    final recent =
        current && (built == today || built == dayLabelBefore(today, 1));
    Map? measuredBlock(String key) {
      final env = payload[key];
      if (!recent ||
          env is! Map ||
          env['confidence'] is! num ||
          !(env['confidence'] > 0)) {
        return null;
      }
      final v = env['value'];
      return v is Map ? v : null;
    }

    final load = measuredBlock('load');
    double? number(Object? v) =>
        v is num && v.isFinite && v >= 0 ? v.toDouble() : null;
    final loadAndPulse =
        measuredBlock('overreaching')?['both_point_same_way'] == true;
    final habitual = number(measuredBlock('sleep_history')?['habitual_hours']);
    final temp = payload['skin_temp'];
    final delta =
        night &&
            temp is Map &&
            temp['provisional'] != true &&
            value(Metric.parse(temp)) != null
        ? temp['dev_c']
        : null;
    return GrowthBand._(
      data,
      (payload['status'] as Map?)?['whoop_day'] == true,
      night,
      activity,
      unusual,
      night && recent && high is num && high.isFinite && high > 0 && high <= 21
          ? high.toDouble()
          : null,
      number(load?['atl']),
      number(load?['ctl']),
      delta is num && delta.isFinite ? delta.toDouble() : null,
      recent,
      loadAndPulse,
      habitual,
    );
  }

  static double? value(Metric metric) =>
      metric.isEmpty || !metric.value!.isFinite
      ? null
      : metric.value!.toDouble();

  int? get readiness {
    final v = night ? value(data.readiness) : null;
    return v != null && v >= 0 && v <= 100 ? v.round() : null;
  }

  bool get shortNight {
    final sleep = value(data.sleepDuration);
    final need = value(data.sleepNeed);
    return night &&
        recentHistory &&
        sleep != null &&
        sleep > 0 &&
        need != null &&
        need > 0 &&
        sleep < .8 * need;
  }

  bool get aboveStrain {
    final strain = activity ? value(data.strain) : null;
    return strainCeiling != null &&
        strain != null &&
        strain <= 21 &&
        strain > strainCeiling!;
  }

  bool get lowAutonomicRecovery {
    if (!night) return false;
    final score = readiness;
    if (score != null) return score < 34;
    final h = data.hrv;
    return h != null &&
        h.confidence > 0 &&
        h.rmssd > 0 &&
        h.baseline != null &&
        h.baseline!.isFinite &&
        h.rmssd < .8 * h.baseline! &&
        data.nocturnal?.elevated == true;
  }

  bool get limitExtra =>
      shortNight ||
      aboveStrain ||
      lowAutonomicRecovery ||
      unusualNight ||
      loadAndPulse;
  bool get holdProgression =>
      (aboveStrain && (shortNight || lowAutonomicRecovery || unusualNight)) ||
      loadAndPulse;
}

/// The dashboard and coaching review select the same current readings.
BandReading? growthBandReading(
  GrowthBand? b,
  Map<String, double>? imported,
  String field,
) {
  final d = b?.data;
  final num? local = switch (field) {
    'strain' when b?.activity == true => GrowthBand.value(d!.strain),
    'caloriesTotal' when b?.activity == true => GrowthBand.value(
      d!.caloriesTotal,
    ),
    'recovery' => b?.readiness,
    'asleepMin' when b?.night == true => GrowthBand.value(d!.sleepDuration),
    'sleepNeed' when b?.night == true && b?.recentHistory == true =>
      GrowthBand.value(d!.sleepNeed),
    'effPct' when b?.night == true => GrowthBand.value(d!.sleepEfficiency),
    'rhr' when b?.night == true => GrowthBand.value(d!.restingHr),
    'rmssd' when b?.night == true && (d?.hrv?.confidence ?? 0) > 0 =>
      d!.hrv!.rmssd,
    'resp' when b?.night == true && (d?.resp?.confidence ?? 0) > 0 =>
      d!.resp!.value,
    _ => null,
  };
  return bandReading(
    field,
    local,
    imported,
    localFromWhoop: b?.whoopDay == true && field != 'sleepNeed',
  );
}
