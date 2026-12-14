import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../theme.dart';

enum TrainingStatus {
  active,
  sick,
  vacation;

  String label(bool de) => switch (this) {
    active => de ? 'Aktiv' : 'Active',
    sick => de ? 'Krank' : 'Sick',
    vacation => de ? 'Im Urlaub' : 'On vacation',
  };
}

/// Recurring weekday preferences, never evidence that a session took place.
/// Keep weekly schedules independent when the user changes frequency in setup.
class StrengthWeekPlan {
  StrengthWeekPlan(this.days) : assert(days >= 2 && days <= 6);

  static int get frequency {
    try {
      final days = Prefs.getInt('gym.days', 2);
      return days >= 2 && days <= 6 ? days : 2;
    } on TypeError {
      return 2;
    }
  }

  // Guided setup is also reachable through the activity picker while the
  // workout tab stays mounted behind it.
  static final _revision = ValueNotifier<int>(0);
  static Listenable get changes => _revision;

  static TrainingStatus get status {
    try {
      final value = Prefs.getString('gym.status.v1', '');
      return TrainingStatus.values.where((v) => v.name == value).firstOrNull ??
          TrainingStatus.active;
    } on TypeError {
      return TrainingStatus.active;
    }
  }

  static bool get paused => status != TrainingStatus.active;

  static Future<bool> setStatus(TrainingStatus next) async {
    final old = status;
    if (old == next) return true;
    if (!await Prefs.setStringAcked('gym.status.v1', next.name)) {
      await Prefs.setStringAcked('gym.status.v1', old.name);
      return false;
    }
    _revision.value++;
    return true;
  }

  static void setFrequency(int days) {
    if (days < 2 || days > 6) return;
    Prefs.setInt('gym.days', days);
    _revision.value++;
  }

  final int days;
  String get _key => 'gym.weekdays.$days';

  // Monday is bit zero. Zero means flexible, including on first use.
  Set<int> get weekdays {
    final int mask;
    try {
      mask = Prefs.getInt(_key, 0);
    } on TypeError {
      return const {};
    }
    if (mask <= 0 || mask > 0x7f) return const {};
    final result = {
      for (var day = DateTime.monday; day <= DateTime.sunday; day++)
        if ((mask & (1 << (day - 1))) != 0) day,
    };
    return result.length == days ? result : const {};
  }

  int? _encode(Set<int> selection) {
    if (selection.isNotEmpty && selection.length != days) return null;
    var mask = 0;
    for (final day in selection) {
      if (day < DateTime.monday || day > DateTime.sunday) return null;
      mask |= 1 << (day - 1);
    }
    return mask;
  }

  Future<bool> save(Set<int> selection) async {
    final mask = _encode(selection);
    if (mask == null) return false;
    final previous = _encode(weekdays)!;
    if (!await Prefs.setIntAcked(_key, mask)) {
      // The cache changes optimistically and a failed platform write can
      // already have landed. Restore just this preference before retry.
      await Prefs.setIntAcked(_key, previous);
      return false;
    }
    _revision.value++;
    return true;
  }
}

List<String> _shortDays(AppLocalizations? l) => [
  l?.wellnessMon ?? 'Mon',
  l?.wellnessTue ?? 'Tue',
  l?.wellnessWed ?? 'Wed',
  l?.wellnessThu ?? 'Thu',
  l?.wellnessFri ?? 'Fri',
  l?.wellnessSat ?? 'Sat',
  l?.wellnessSun ?? 'Sun',
];

List<String> _fullDays(AppLocalizations? l) => [
  l?.homeWeekdayMonday ?? 'Monday',
  l?.homeWeekdayTuesday ?? 'Tuesday',
  l?.homeWeekdayWednesday ?? 'Wednesday',
  l?.homeWeekdayThursday ?? 'Thursday',
  l?.homeWeekdayFriday ?? 'Friday',
  l?.homeWeekdaySaturday ?? 'Saturday',
  l?.homeWeekdaySunday ?? 'Sunday',
];

String _list(Set<int> days, List<String> names) =>
    [for (final day in days.toList()..sort()) names[day - 1]].join(', ');

/// The card and guided setup open the very same draft, with the current
/// frequency as a constraint. Only setup's frequency control changes volume.
Widget strengthWeekButton(
  BuildContext context, {
  required int days,
  VoidCallback? onSaved,
}) {
  final p = P.of(context);
  final l = AppLocalizations.of(context);
  final de = Localizations.localeOf(context).languageCode == 'de';
  final plan = StrengthWeekPlan(days);
  final saved = plan.weekdays;
  final accent = p.ink2;
  final label = saved.isEmpty
      ? (de ? 'Woche planen' : 'Plan week')
      : '${de ? 'Geplant' : 'Planned'} · ${_list(saved, _shortDays(l))}';
  return Semantics(
    container: true,
    child: Pressable(
      key: const ValueKey('strength-week-edit'),
      onTap: () async {
        final changed = await showHealthSheet<bool>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          enableDrag: false,
          isDismissible: false,
          builder: (_) => _WeekEditor(plan, saved),
        );
        if (context.mounted && changed == true) onSaved?.call();
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HealthIcon(LucideIcons.calendarDays, size: 18, color: accent),
          const SizedBox(width: S.x2),
          Flexible(
            child: Text(
              label,
              semanticsLabel: saved.isEmpty
                  ? label
                  : '${de ? 'Wochenplan bearbeiten' : 'Edit weekly plan'}, ${_list(saved, _fullDays(l))}',
              style: F.subhead.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _WeekEditor extends StatefulWidget {
  const _WeekEditor(this.plan, this.saved);
  final StrengthWeekPlan plan;
  final Set<int> saved;

  @override
  State<_WeekEditor> createState() => _WeekEditorState();
}

class _WeekEditorState extends State<_WeekEditor> {
  late final _draft = {...widget.saved};
  bool _busy = false;
  bool _failed = false;

  Future<void> _apply() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await widget.plan.save(_draft);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final l = AppLocalizations.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final days = widget.plan.days;
    final short = _shortDays(l);
    final full = _fullDays(l);
    final valid = _draft.isEmpty || _draft.length == days;
    final changed =
        _draft.length != widget.saved.length ||
        !_draft.containsAll(widget.saved);
    String summary(Set<int> selection) => selection.isEmpty
        ? (de ? 'Keine festen Tage' : 'No fixed days')
        : _list(selection, full);
    final label = F.subhead.copyWith(color: p.ink2);
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(S.x5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  de ? 'Krafttraining planen' : 'Plan strength training',
                  style: F.t2.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(height: S.x2),
              Text(
                de
                    ? 'Wähle $days feste Tage pro Woche oder lass die Woche offen.'
                    : 'Choose $days training days each week or keep your week flexible.',
                style: F.body.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x4),
              Text(de ? 'Bisheriger Plan' : 'Current plan', style: label),
              Text(summary(widget.saved), style: F.head.copyWith(color: p.ink)),
              const SizedBox(height: S.x3),
              Wrap(
                spacing: S.x2,
                runSpacing: S.x2,
                children: [
                  for (var day = 1; day <= DateTime.sunday; day++)
                    HealthChoice(
                      key: ValueKey('strength-week-day-$day'),
                      label: Text(
                        short[day - 1],
                        semanticsLabel: full[day - 1],
                      ),
                      selected: _draft.contains(day),
                      onSelected: _busy
                          ? null
                          : (selected) => setState(() {
                              _failed = false;
                              if (selected) {
                                _draft.add(day);
                              } else {
                                _draft.remove(day);
                              }
                            }),
                    ),
                ],
              ),
              const SizedBox(height: S.x3),
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(de ? 'Vorschau' : 'Preview', style: label),
                    Text(summary(_draft), style: F.head.copyWith(color: p.ink)),
                    if (!valid)
                      Text(
                        de
                            ? '${_draft.length} ausgewählt · genau $days erforderlich'
                            : '${_draft.length} selected · choose exactly $days',
                        style: label,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: S.x3),
              Text(
                de
                    ? 'Die Tage dienen der Planung. Sie zählen nicht als Training und ändern keine Empfehlungen. Die Anzahl änderst du in den Trainingseinstellungen.'
                    : 'Planned days do not count as workouts or change recommendations. Change the frequency in workout settings.',
                style: label,
              ),
              if (_failed)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l?.journalComposeSaveFailed ??
                        'Could not save. Please retry.',
                    style: F.body.copyWith(color: p.ink),
                  ),
                ),
              const SizedBox(height: S.x4),
              BigButton(
                de ? 'Übernehmen' : 'Apply',
                key: const ValueKey('strength-week-apply'),
                monochrome: true,
                busy: _busy,
                onTap: !_busy && valid && changed ? _apply : null,
              ),
              const SizedBox(height: S.x2),
              BigButton(
                l?.actionCancel ?? 'Cancel',
                monochrome: true,
                soft: true,
                onTap: _busy ? null : () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> editTrainingStatus(BuildContext context) {
  final before = StrengthWeekPlan.status;
  var selected = before;
  var busy = false;
  var failed = false;
  return showHealthSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    enableDrag: false,
    isDismissible: false,
    builder: (_) => StatefulBuilder(
      builder: (c, update) {
        final de = Localizations.localeOf(c).languageCode == 'de';
        final p = P.of(c);
        final l = AppLocalizations.of(c);
        return PopScope(
          canPop: !busy,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(S.x5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      de ? 'Trainingsstatus' : 'Training status',
                      style: F.t2.copyWith(color: p.ink),
                    ),
                  ),
                  const SizedBox(height: S.x3),
                  for (final option in TrainingStatus.values)
                    Semantics(
                      selected: option == selected,
                      child: Pressable(
                        key: ValueKey('training-status-${option.name}'),
                        onTap: busy
                            ? null
                            : () => update(() {
                                selected = option;
                                failed = false;
                              }),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                option.label(de),
                                style: F.body.copyWith(color: p.ink),
                              ),
                            ),
                            HealthIcon(
                              option == selected
                                  ? LucideIcons.circleCheck
                                  : LucideIcons.circle,
                              size: 21,
                              color: option == selected ? p.on(C.blue) : p.ink3,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: S.x3),
                  Text(
                    selected == TrainingStatus.active
                        ? (de
                              ? 'Der Kraftplan zeigt dir wieder die nächste Einheit.'
                              : 'Your strength plan shows your next session.')
                        : (de
                              ? 'Die geführten Einheiten pausieren, bis du wieder „Aktiv“ wählst. Freies Training bleibt möglich. Wochenziele und Kalender laufen weiter.'
                              : 'Guided sessions pause until you select Active. Free training stays available. Weekly goals and calendar dates stay in place.'),
                    style: F.subhead.copyWith(color: p.ink2),
                  ),
                  if (failed)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l?.journalComposeSaveFailed ??
                            'Could not save. Please retry.',
                      ),
                    ),
                  const SizedBox(height: S.x4),
                  BigButton(
                    de ? 'Übernehmen' : 'Apply',
                    key: const ValueKey('training-status-apply'),
                    monochrome: true,
                    busy: busy,
                    onTap: busy || selected == before
                        ? null
                        : () async {
                            if (busy) return;
                            update(() {
                              busy = true;
                              failed = false;
                            });
                            final ok = await StrengthWeekPlan.setStatus(
                              selected,
                            );
                            if (!c.mounted) return;
                            if (ok) {
                              Navigator.pop(c, true);
                            } else {
                              update(() {
                                busy = false;
                                failed = true;
                              });
                            }
                          },
                  ),
                  const SizedBox(height: S.x2),
                  BigButton(
                    l?.actionCancel ?? 'Cancel',
                    key: const ValueKey('training-status-cancel'),
                    monochrome: true,
                    soft: true,
                    onTap: busy ? null : () => Navigator.pop(c, false),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
