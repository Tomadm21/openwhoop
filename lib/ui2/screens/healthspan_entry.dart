import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialLocalizations;
import 'package:provider/provider.dart';

import '../../data/day_label.dart';
import '../../data/healthspan_entry.dart';
import '../../data/journal_fields.dart';
import '../../data/local_repository.dart';
import '../../l10n/decimal_text.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import 'health_comparison.dart';
import 'whoop_screenshot.dart';

/// Each edit names its calendar day. The comparison is always exactly seven
/// local dates apart, even across a clock change or missing measurements.
class HealthspanEntry extends StatefulWidget {
  const HealthspanEntry(this.repo, {super.key});
  final LocalRepository repo;

  @override
  State<HealthspanEntry> createState() => _HealthspanEntryState();
}

class _HealthspanEntryState extends State<HealthspanEntry> {
  DateTime day = DateTime.now();
  Map<String, JournalMetricValue>? original;
  Map<String, JournalMetricValue> previous = {};
  final fields = {
    for (final f in ReferenceField.values) f: TextEditingController(),
  };
  bool busy = false, failed = false, changed = false;
  bool get de => Localizations.localeOf(context).languageCode == 'de';
  String get date => dayLabelOf(day);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      failed = false;
      original = null;
    });
    try {
      final row = await widget.repo.getJournalMetrics(date);
      final prior = await widget.repo.getJournalMetrics(
        dayLabelBefore(date, 7)!,
      );
      if (!mounted) return;
      for (final f in fields.keys) {
        final v = f.read(row);
        fields[f]!.text = v == null
            ? ''
            : de
            ? '$v'.replaceAll('.', ',')
            : '$v';
      }
      original = row;
      previous = prior;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<ReferenceField, double?> get edits => {
    for (final f in fields.keys)
      if (f.parse(fields[f]!.text) != f.read(original ?? {}))
        f: f.parse(fields[f]!.text),
  };

  Future<void> save() async {
    if (busy ||
        original == null ||
        fields.keys.any(
          (f) =>
              fields[f]!.text.trim().isNotEmpty &&
              f.parse(fields[f]!.text) == null,
        )) {
      return;
    }
    FocusScope.of(context).unfocus();
    final draft = edits;
    if (draft.isEmpty) return;
    if (draft.containsValue(null)) {
      final ok = await confirmRemove(
        context,
        title: de ? 'Werte entfernen?' : 'Remove readings?',
        body: [
          for (final f in draft.keys)
            if (draft[f] == null) de ? f.de : f.en,
        ].join(', '),
        remove: de ? 'Entfernen' : 'Remove',
        keep: de ? 'Abbrechen' : 'Cancel',
      );
      if (!mounted || !ok) return;
    }
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await saveReferenceValues(widget.repo, date, original!, draft);
      if (!mounted) return;
      changed = true;
      context.read<AppState>().bumpInsights();
      await load();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = MaterialLocalizations.of(context);
    final invalid = fields.keys
        .where(
          (f) =>
              fields[f]!.text.trim().isNotEmpty &&
              f.parse(fields[f]!.text) == null,
        )
        .toSet();
    final pending = edits.isNotEmpty || invalid.isNotEmpty;
    final rows = original;
    Widget field(ReferenceField f) {
      final v = rows == null ? null : f.read(rows);
      final prior = f.read(previous);
      final delta = v == null || prior == null ? null : v - prior;
      final diff = delta == null
          ? '—'
          : '${delta > 0 ? "+" : ""}${displayFixed(delta, 2, locale: de ? "de" : "en")} ${f.unit}'
                .trim();
      final name = de ? f.de : f.en;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: S.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: F.head.copyWith(color: p.ink)),
            const SizedBox(height: S.x2),
            CupertinoTextField(
              key: ValueKey(f.key),
              controller: fields[f],
              enabled: !busy,
              keyboardType: TextInputType.numberWithOptions(
                decimal: true,
                signed: f == ReferenceField.pace,
              ),
              placeholder: '—',
              padding: const EdgeInsets.all(S.x3),
              suffix: Padding(
                padding: const EdgeInsets.only(right: S.x2),
                child: Text(f.unit),
              ),
              onChanged: (_) => setState(() => changed = false),
            ),
            if (invalid.contains(f))
              Text(
                de ? 'Bitte prüfe den Wert.' : 'Check the reading.',
                style: F.subhead.copyWith(color: p.on(C.red)),
              ),
            if (!pending) ...[
              const SizedBox(height: S.x1),
              Text(
                de ? 'Änderung in 7 Tagen · $diff' : '7-day change · $diff',
                style: F.cap.copyWith(color: p.ink2),
              ),
              LinkRow(
                de ? 'Verlauf ansehen' : 'View trend',
                onTap: busy
                    ? null
                    : () => showHealthComparison(
                        context,
                        first: CompareMeasure.values.firstWhere(
                          (m) => m.key == f.key,
                        ),
                      ),
              ),
            ],
          ],
        ),
      );
    }

    return PopScope(
      canPop: !busy,
      child: appleSubPage(context, de ? 'Langzeitwerte' : 'Long-term readings', [
        Text(
          de
              ? 'Übertrage WHOOP Age und Alterungstempo aus WHOOP. Magermasse kannst du von einer Körperanalyse übernehmen. OpenWhoop speichert diese Angaben als Selbsteinträge und verwendet sie nur für den Verlauf.'
              : 'Copy WHOOP Age and pace of aging from WHOOP. Use a body composition reading for lean mass. OpenWhoop saves these as self-reports for tracking only.',
          style: F.subhead.copyWith(color: p.ink2),
        ),
        LinkRow(
          locale.formatFullDate(day),
          icon: CupertinoIcons.calendar,
          onTap: busy || pending
              ? null
              : () async {
                  final d = await pickDate(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2010),
                    lastDate: DateTime.now(),
                  );
                  if (!mounted || d == null) return;
                  changed = false;
                  day = d;
                  await load();
                },
        ),
        if (failed)
          LinkRow(
            de ? 'Fehler · Werte neu laden' : 'Error · Reload readings',
            onTap: load,
          ),
        if (rows == null && busy) const CupertinoActivityIndicator(),
        if (rows != null) ...[
          WhoopScreenshotButton(
            ScreenshotKind.healthspan,
            date,
            busy
                ? null
                : (values) {
                    setState(() {
                      for (final field in [
                        ReferenceField.age,
                        ReferenceField.pace,
                      ]) {
                        final value = values[field.name];
                        if (value != null) {
                          fields[field]!.text = de
                              ? value.replaceAll('.', ',')
                              : value.replaceAll(',', '.');
                        }
                      }
                      changed = false;
                    });
                  },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Surface(
                child: Column(
                  children: [
                    if (changed && !pending)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          de ? 'Gespeichert' : 'Saved',
                          style: F.subhead.copyWith(color: p.ink2),
                        ),
                      ),
                    for (final f in fields.keys) field(f),
                  ],
                ),
              ),
              const SizedBox(height: S.x3),
              if (pending)
                BigButton(
                  de ? 'Speichern' : 'Save',
                  key: const ValueKey('reference-save'),
                  onTap: busy || invalid.isNotEmpty ? null : save,
                ),
              if (pending)
                CupertinoButton(
                  onPressed: busy ? null : load,
                  child: Text(de ? 'Verwerfen' : 'Discard'),
                ),
            ],
          ),
        ],
      ], allowTitleWrap: true),
    );
  }
}
