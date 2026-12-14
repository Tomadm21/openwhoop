import '../../l10n/app_localizations.dart';
import 'catalogue.dart' show exerciseByKey;
import 'gym_program.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart' show areaName;

class GymPreferenceLabels {
  GymPreferenceLabels(this.de, this.l);
  final bool de;
  final AppLocalizations? l;

  String get posture => de ? 'Arbeitshaltung' : 'Work posture';
  String get activity => de ? 'Aktivität im Alltag' : 'Daily activity';
  String get equipment => de ? 'Fehlende Geräte' : 'Unavailable equipment';
  String get areas =>
      de ? 'Beschwerden · Bereiche auslassen' : 'Discomfort · areas to avoid';
  String get exclusions => de ? 'Übungen ausschließen' : 'Exclude exercises';
  String get coach => de ? 'Wunsch an den Coach' : 'Coach request';
  String get none => de ? 'Keine Auswahl' : 'No selection';
  String get unspecified => de ? 'Keine Angabe' : 'Unspecified';

  String work(WorkPosture value) => switch (value) {
    WorkPosture.unspecified => unspecified,
    WorkPosture.seated => de ? 'Meist sitzend' : 'Mostly sitting',
    WorkPosture.standing => de ? 'Meist stehend' : 'Mostly standing',
    WorkPosture.mixed => de ? 'Wechselnd' : 'Mixed',
  };

  String daily(DailyActivity value) => switch (value) {
    DailyActivity.unspecified => unspecified,
    DailyActivity.light => de ? 'Wenig Bewegung' : 'Light',
    DailyActivity.moderate => de ? 'Moderat aktiv' : 'Moderately active',
    DailyActivity.strenuous =>
      de ? 'Körperlich anstrengend' : 'Physically demanding',
  };

  String gear(GymGear value) => switch (value) {
    GymGear.barbell => de ? 'Langhantel' : 'Barbell',
    GymGear.dumbbell => de ? 'Kurzhantel' : 'Dumbbell',
    GymGear.bench => de ? 'Flachbank' : 'Flat bench',
    GymGear.incline => de ? 'Schrägbank' : 'Incline bench',
    GymGear.cable => de ? 'Kabelzug' : 'Cable machine',
    GymGear.pullUp => de ? 'Klimmzugstange' : 'Pull-up bar',
    GymGear.legPress => de ? 'Beinpresse' : 'Leg press',
  };

  String effect(CoachRule value) => switch (value) {
    CoachRule.none => de ? 'Keine Vorgabe' : 'No preference',
    CoachRule.compact =>
      de ? 'Höchstens zwei Sätze je Übung' : 'At most two sets per exercise',
    CoachRule.single =>
      de ? 'Nur ein Satz je Übung' : 'Just one set per exercise',
    CoachRule.backFirst =>
      de
          ? 'Rücken zuerst, unabhängig von der Arbeitshaltung'
          : 'Back first, regardless of work posture',
  };

  String name(String key) =>
      exerciseByKey(key)?.labelFor(de ? 'de' : 'en') ?? key;
  String area(MuscleArea value) => areaName(value, l);
  String selected<T>(Iterable<T> values, String Function(T) label) =>
      values.isEmpty ? none : values.map(label).join(' · ');

  String order(WorkPosture value) => switch (value) {
    WorkPosture.seated => de ? 'Beine zuerst' : 'Lower body first',
    WorkPosture.standing => de ? 'Oberkörper zuerst' : 'Upper body first',
    _ => de ? 'Übliche Reihenfolge' : 'Usual order',
  };

  String volume(DailyActivity value) => value == DailyActivity.strenuous
      ? (de
            ? 'Ein Satz weniger je Übung, mindestens einer'
            : 'One fewer set per exercise, minimum one')
      : (de ? 'Übliche Satzzahl' : 'Usual sets');

  String? reason(GymProgram plan, String slot) {
    final prefs = plan.preferences;
    final key = plan.requested(slot);
    if (prefs.excluded.contains(key)) return de ? 'Ausgeschlossen' : 'Excluded';
    if (prefs.avoids(key)) {
      return selected(prefs.avoid.where(musclesForLift(key).contains), area);
    }
    final missing = prefs.missing(key);
    if (missing.isEmpty) return null;
    final list = selected(missing, gear);
    return de ? 'Fehlt · $list' : 'Unavailable · $list';
  }

  /// Keep the user's selection visible even if a different filter already
  /// removes the same exercise, or the plan is already at its minimum.
  List<(String, String)> changes(GymPreferences a, GymPreferences b) {
    final result = <(String, String)>[];
    void add(String title, String Function(GymPreferences) describe) {
      final before = describe(a), after = describe(b);
      if (before != after) result.add(('$title\n$before', '$title\n$after'));
    }

    add(
      posture,
      (p) =>
          '${work(p.posture)} · ${p.rule == CoachRule.backFirst ? effect(p.rule) : order(p.posture)}',
    );
    add(activity, (p) => '${daily(p.activity)} · ${volume(p.activity)}');
    add(
      equipment,
      (p) => selected(GymGear.values.where(p.unavailable.contains), gear),
    );
    add(
      areas,
      (p) => selected(MuscleArea.values.where(p.avoid.contains), area),
    );
    add(exclusions, (p) => selected(p.excluded.toList()..sort(), name));
    add(
      coach,
      (p) => [if (p.wish.isNotEmpty) p.wish, effect(p.rule)].join('\n'),
    );
    return result;
  }
}
