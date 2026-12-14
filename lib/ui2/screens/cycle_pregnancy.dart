import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialLocalizations;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/day_label.dart';
import '../ui2.dart';

/// The one local setting is also the opt-in. Never infer it from a period,
/// profile, sensor or symptom. A damaged entry must not re-enable predictions.
const pregnancyStartKey = 'cycle.pregnancy_start_day';

Future<String?> readPregnancyStart() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(pregnancyStartKey);
    if (value == null) return null;
    return value is String ? value : '';
  } on MissingPluginException {
    // A host without the preferences plugin cannot persist an opt-in.
    return null;
  }
}

Future<bool> _writeStart(String? day) async {
  final prefs = await SharedPreferences.getInstance();
  try {
    final saved = day == null
        ? await prefs.remove(pregnancyStartKey)
        : await prefs.setString(pregnancyStartKey, day);
    if (saved) return true;
  } catch (_) {
    // The platform may report a failure even after the value changed.
  }
  // SharedPreferences also updates its cache optimistically. Check storage.
  await prefs.reload();
  return prefs.get(pregnancyStartKey) == day;
}

/// Completed calendar weeks from the user's week 0 day 0. Stop assigning a
/// trimester to old entries. There is no inferred end date or automatic exit.
({DateTime start, int weeks, int days, int? trimester})? pregnancyCalendar(
  String label,
  DateTime today,
) {
  final start = DateTime.tryParse(label);
  if (start == null || dayLabelOf(start) != label) return null;
  final elapsed = calendarDaysBetween(start, today.toLocal());
  if (elapsed < 0) return null;
  final weeks = elapsed ~/ 7;
  return (
    start: start,
    weeks: weeks,
    days: elapsed % 7,
    trimester: switch (weeks) {
      < 14 => 1,
      < 28 => 2,
      < 42 => 3,
      _ => null,
    },
  );
}

class PregnancyMode extends StatefulWidget {
  const PregnancyMode({super.key, required this.start, required this.onChanged});

  final String? start;
  final ValueChanged<String?> onChanged;

  @override
  State<PregnancyMode> createState() => _PregnancyModeState();
}

class _PregnancyModeState extends State<PregnancyMode> {
  Timer? _midnight;
  AppLifecycleListener? _listener;
  bool _saving = false;
  bool _failed = false;

  bool get _de => Localizations.localeOf(context).languageCode == 'de';

  @override
  void initState() {
    super.initState();
    if (widget.start != null) _listen();
  }

  @override
  void didUpdateWidget(PregnancyMode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.start == null) != (widget.start == null)) _listen();
  }

  void _listen() {
    _listener?.dispose();
    _listener = null;
    _midnight?.cancel();
    if (widget.start == null) return;
    _listener = AppLifecycleListener(onResume: _refresh);
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight?.cancel();
    _midnight = Timer(next.difference(now), _refresh);
  }

  void _refresh() {
    _scheduleMidnight();
    setState(() {});
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _listener?.dispose();
    super.dispose();
  }

  Future<void> _save(String? day) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    var ok = false;
    try {
      if (day == null || pregnancyCalendar(day, DateTime.now()) != null) {
        ok = await _writeStart(day);
      }
    } catch (_) {
      // Keep the current mode visible and let the user retry.
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = !ok;
    });
    if (ok) widget.onChanged(day);
  }

  Future<void> _edit() async {
    final day = await showHealthSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StartSheet(start: widget.start),
    );
    if (mounted && day != null) await _save(day);
  }

  Future<void> _leave() async {
    final de = _de;
    final delete = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: Text(de ? 'Zurück zum Zyklus?' : 'Return to cycle view?'),
        content: Text(de
            ? 'Das Startdatum wird gelöscht. Deine Zykluseinträge bleiben erhalten.'
            : 'This deletes the start date and keeps your cycle logs.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(c, false),
            child: Text(de ? 'Abbrechen' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(c, true),
            child: Text(de ? 'Datum löschen' : 'Delete date'),
          ),
        ],
      ),
    );
    if (mounted && delete == true) await _save(null);
  }

  @override
  Widget build(BuildContext context) {
    final de = _de;
    final p = P.of(context);
    final start = widget.start;
    final calendar = start == null ? null : pregnancyCalendar(start, DateTime.now());
    final title = de ? 'Schwangerschaftsmodus' : 'Pregnancy mode';
    final body = F.body.copyWith(color: p.ink);
    final caption = F.subhead.copyWith(color: p.ink2);
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (start == null)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _saving ? null : _edit,
              child: Text(de ? 'Schwangerschaftsmodus einrichten' : 'Set up pregnancy mode',
                  textAlign: TextAlign.center),
            )
          else ...[
            Semantics(header: true, child: Text(title, style: caption)),
            const SizedBox(height: S.x2),
            if (calendar == null)
              Text(de
                  ? 'Bitte prüfe dein Startdatum. Wähle heute oder einen früheren Tag.'
                  : 'Check your start date. Choose a valid day up to and including today.',
                  style: body)
            else ...[
              Text(
                _duration(de, calendar.weeks, calendar.days),
                style: F.t2.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x1),
              Text(
                '${de ? 'Start am' : 'Started on'} '
                '${MaterialLocalizations.of(context).formatFullDate(calendar.start)}',
                style: caption,
              ),
              const SizedBox(height: S.x4),
              if (calendar.trimester case final int phase) ...[
                Text(
                  de
                      ? '$phase. Trimester'
                      : '${['First', 'Second', 'Third'][phase - 1]} trimester',
                  style: F.head.copyWith(color: p.ink),
                ),
                const SizedBox(height: S.x1),
                Text(_guidance(de, phase), style: body),
              ] else
                Text(de
                    ? 'Prüfe, ob das Startdatum noch passt. Du kannst jederzeit zur Zyklusansicht zurückkehren.'
                    : 'Check whether the date still applies. You can return to cycle view at any time.',
                    style: body),
              const SizedBox(height: S.x3),
              Text(de
                  ? 'Nur nach deinem Datum gezählt. Bei medizinischen Fragen wende dich an deine Hebamme oder Arztpraxis.'
                  : 'Counted from your date alone. Ask your midwife or clinician about medical questions.',
                  style: F.cap.copyWith(color: p.ink2)),
            ],
            const SizedBox(height: S.x3),
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _saving ? null : _edit,
              child: Text(de ? 'Startdatum ändern' : 'Change start date'),
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _saving ? null : _leave,
              child: Text(de ? 'Zurück zur Zyklusansicht' : 'Return to cycle view',
                  textAlign: TextAlign.center),
            ),
          ],
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(de
                  ? 'Änderung nicht gespeichert. Bitte versuche es erneut.'
                  : 'Could not save this change. Please try again.', style: body),
            ),
        ],
      ),
    );
  }
}

String _duration(bool de, int weeks, int days) {
  final w = de ? (weeks == 1 ? 'Woche' : 'Wochen') : (weeks == 1 ? 'week' : 'weeks');
  final d = de ? (days == 1 ? 'Tag' : 'Tage') : (days == 1 ? 'day' : 'days');
  return de ? '$weeks $w und $days $d' : '$weeks $w and $days $d';
}

String _guidance(bool de, int phase) => switch (phase) {
  1 => de
      ? 'Für das erste Gespräch zur Vorsorge kannst du Fragen zu Medikamenten und Nahrungsergänzungsmitteln sammeln.'
      : 'For your first prenatal visit, you can list questions about medicines and supplements.',
  2 => de
      ? 'Überlege, welche Bewegung und welche Pausen dir im Alltag guttun. Besprich mögliche Anpassungen bei der Vorsorge.'
      : 'Notice which activities and breaks feel comfortable. Discuss any adjustments at a prenatal visit.',
  _ => de
      ? 'Für die Geburt und die Zeit danach kannst du wichtige Kontakte und Unterstützung im Alltag organisieren.'
      : 'You can plan who to contact and what help you might want during birth and afterwards.',
};

class _StartSheet extends StatefulWidget {
  const _StartSheet({required this.start});
  final String? start;

  @override
  State<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<_StartSheet> {
  DateTime? _selected;

  Future<void> _pick() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1, now.month, now.day);
    final previous = pregnancyCalendar(widget.start ?? '', now)?.start;
    final day = await pickDate(
      context: context,
      initialDate: _selected ??
          (previous != null && !previous.isBefore(first) ? previous : now),
      firstDate: first,
      lastDate: now,
      // Use the shared full-date list for large text on iOS.
      selectableDayPredicate: bigText(context) ? (_) => true : null,
    );
    if (mounted && day != null) setState(() => _selected = day);
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    final date = _selected;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(de ? 'Schwangerschaftsmodus' : 'Pregnancy mode',
                style: F.t2.copyWith(color: p.ink)),
            const SizedBox(height: S.x3),
            Text(de
                ? 'Wähle den ersten Tag deiner letzten Periode oder das mit deiner Praxis vereinbarte Startdatum für Woche 0, Tag 0.'
                : 'Choose the first day of your last period or the date agreed with your clinician for week 0, day 0.',
                style: F.body.copyWith(color: p.ink)),
            const SizedBox(height: S.x2),
            Text(de
                ? 'Nur das Datum wird lokal gespeichert. Die Zyklusansicht und ihre Prognosen pausieren. Beim Zurückwechseln wird das Datum gelöscht.'
                : 'Only the date is saved locally. Cycle view and its predictions pause. Switching back deletes this date.',
                style: F.body.copyWith(color: p.ink2)),
            CupertinoButton(
              onPressed: _pick,
              child: Text(date == null
                  ? (de ? 'Startdatum wählen' : 'Choose start date')
                  : MaterialLocalizations.of(context).formatFullDate(date),
                  textAlign: TextAlign.center),
            ),
            CupertinoButton(
              color: p.ink,
              foregroundColor: date == null ? p.ink3 : p.onInk,
              borderRadius: R.rPill,
              onPressed: date == null ? null : () => Navigator.pop(context, dayLabelOf(date)),
              child: Text(widget.start == null
                  ? (de ? 'Aktivieren' : 'Activate')
                  : (de ? 'Speichern' : 'Save')),
            ),
            CupertinoButton(
              onPressed: () => Navigator.pop(context),
              child: Text(de ? 'Abbrechen' : 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
