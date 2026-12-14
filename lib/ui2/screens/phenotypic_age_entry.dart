part of 'phenotypic_age_screen.dart';

class _PanelEntry extends StatefulWidget {
  const _PanelEntry(this.panel);
  final PhenotypicPanel panel;

  @override
  State<_PanelEntry> createState() => _PanelEntryState();
}

class _PanelEntryState extends State<_PanelEntry> {
  bool get de => Localizations.localeOf(context).languageCode == 'de';
  final fields = <PhenoInput, TextEditingController>{};
  final units = <PhenoInput, String>{};
  late bool hs = widget.panel.hs;
  bool busy = false, failed = false, confirmed = false, dirty = false;

  String number(double value) {
    final s = value.toString().replaceFirst(RegExp(r'\.0$'), '');
    return de ? s.replaceAll('.', ',') : s;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (fields.isNotEmpty) return;
    for (final f in PhenoInput.values) {
      final r = widget.panel.reading(f);
      fields[f] = TextEditingController(text: r == null ? '' : number(r.value));
      units[f] =
          r?.unit ??
          switch (f) {
            PhenoInput.crp => 'mg/L',
            PhenoInput.creatinine || PhenoInput.fastingGlucose => 'mg/dL',
            _ => f.units.first,
          };
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  PhenoReading? parse(PhenoInput f) {
    final s = fields[f]!.text.trim();
    final prior = widget.panel.reading(f);
    if (prior != null && s == number(prior.value) && units[f] == prior.unit) {
      return prior;
    }
    if (!RegExp(r'^[0-9]+([.,][0-9]+)?$').hasMatch(s)) return null;
    final value = parseTypedNumber(s);
    return value == null ? null : (value: value, unit: units[f]!);
  }

  void changed() => setState(() {
    dirty = true;
    confirmed = false;
    failed = false;
  });

  Future<void> save(Map<PhenoInput, PhenoReading> draft) async {
    if (busy || !confirmed) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await widget.panel.save(draft, highSensitivity: hs, de: de);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
          confirmed = false;
        });
      }
    }
  }

  Widget field(PhenoInput f) {
    final p = P.of(context);
    final age = f == PhenoInput.age;
    final crp = f == PhenoInput.crp;
    final unit = units[f]!;
    final supported = f.supportedUnit(unit);
    final normalized = f.normalize(parse(f));
    final problem = fields[f]!.text.isNotEmpty && normalized == null;
    final name = crp && hs ? 'hs-CRP' : f.label(de);
    final displayUnit = age && supported != null && de ? 'Jahre' : unit;
    return Padding(
      padding: const EdgeInsets.only(bottom: S.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: F.head.copyWith(color: p.ink)),
          if (crp && !widget.panel.has(f))
            AppleSegmented(
              items: const ['CRP', 'hs-CRP'],
              index: hs ? 1 : 0,
              onTap: (i) {
                if (busy || hs == (i == 1)) return;
                hs = i == 1;
                fields[f]!.clear();
                changed();
              },
            ),
          if (age)
            Text(
              de ? '20–84 volle Jahre' : '20–84 completed years',
              style: F.cap.copyWith(color: p.ink2),
            ),
          if (f.units.length > 1 && supported != null)
            AppleSegmented(
              key: ValueKey('pheno-unit-${f.name}'),
              items: f.units,
              index: f.units.indexOf(supported),
              onTap: (i) {
                if (busy || supported == f.units[i]) return;
                units[f] = f.units[i];
                // Changing the unit must never silently relabel a number.
                fields[f]!.clear();
                changed();
              },
            ),
          if (supported == null)
            CupertinoButton(
              onPressed: busy
                  ? null
                  : () {
                      units[f] = f.units.first;
                      fields[f]!.clear();
                      changed();
                    },
              child: Text(
                de
                    ? 'Einheit unbekannt · Neu in ${f.units.first} eintragen'
                    : 'Unsupported unit · Re-enter in ${f.units.first}',
              ),
            ),
          const SizedBox(height: S.x1),
          Semantics(
            label: '$name · $displayUnit',
            child: CupertinoTextField(
              key: ValueKey('pheno-input-${f.name}'),
              controller: fields[f],
              enabled: !busy && supported != null,
              keyboardType: TextInputType.numberWithOptions(decimal: !age),
              textInputAction: f == PhenoInput.whiteCells
                  ? TextInputAction.done
                  : TextInputAction.next,
              padding: const EdgeInsets.all(S.x3),
              placeholder: '—',
              suffix: supported == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(right: S.x2),
                      child: Text(
                        displayUnit,
                        style: F.subhead.copyWith(color: p.ink2),
                      ),
                    ),
              onChanged: (_) => changed(),
            ),
          ),
          if (supported == null)
            Text(
              '${de ? "Gespeichert" : "Stored"} · ${unit.isEmpty ? "—" : unit}',
              style: F.cap.copyWith(color: p.ink2),
            )
          else if (problem)
            Text(
              de
                  ? 'Wert und Einheit prüfen. Eingabebereich nach Umrechnung · ${number(f.min)}–${number(f.max)} ${age ? "Jahre" : f.units.first}'
                  : 'Check value and unit. Input limits in model units · ${number(f.min)}–${number(f.max)} ${f.units.first}',
              style: F.cap.copyWith(color: p.on(C.red)),
            )
          else if (normalized != null && supported != f.units.first)
            Text(
              '≈ ${displayFixed(normalized, 4, locale: de ? "de" : "en")} ${f.units.first}',
              style: F.cap.copyWith(color: p.ink2),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final hint = F.subhead.copyWith(color: p.ink2);
    final draft = <PhenoInput, PhenoReading>{
      for (final f in PhenoInput.values)
        if (f.normalize(parse(f)) != null) f: parse(f)!,
    };
    final ready = draft.length == fields.length;
    final valid =
        ready && !widget.panel.ambiguous && phenotypicAge(draft) != null;
    final date = MaterialLocalizations.of(
      context,
    ).formatFullDate(DateTime.parse(widget.panel.date));
    return PopScope(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || busy || !dirty) return;
        final discard = await confirmRemove(
          context,
          title: de ? 'Änderungen verwerfen?' : 'Discard changes?',
          body: de
              ? 'Deine gespeicherten Laborwerte bleiben erhalten.'
              : 'Your saved lab results will be kept.',
          remove: de ? 'Verwerfen' : 'Discard',
          keep: de ? 'Weiter bearbeiten' : 'Keep editing',
        );
        if (context.mounted && discard) Navigator.of(context).pop();
      },
      child: appleSubPage(context, de ? 'Blutentnahme' : 'Blood draw', [
        Text(date, style: F.t2.copyWith(color: p.ink)),
        Text(
          de
              ? 'Übertrage nur genaue Werte aus einem Befund. Keine Grenzangaben wie „< 1“. Wähle die Einheit vor der Eingabe. Ein Wechsel leert das Feld.'
              : 'Enter exact readings from one report. Avoid limits like “< 1”. Choose the unit first. Changing it clears the field.',
          style: hint,
        ),
        const SizedBox(height: S.x3),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final f in PhenoInput.values) field(f)],
          ),
        ),
        const SizedBox(height: S.x3),
        Text(
          de
              ? '${draft.length} von ${fields.length} Angaben verwendbar'
              : '${draft.length} of ${fields.length} inputs usable',
          style: F.head.copyWith(color: p.ink),
        ),
        if (ready && !valid)
          Text(
            de
                ? 'Keine Schätzung möglich. Prüfe Werte und Einheiten.'
                : 'No estimate available. Check readings and units.',
            style: hint,
          ),
        if (valid) ...[
          Text(
            de
                ? 'Speichern aktualisiert die einzelnen Laborwerte für diesen Tag. Du kannst sie im Bereich Labor löschen.'
                : 'Saving updates individual lab results for this date. You can delete them in Labs.',
            style: hint,
          ),
          const SizedBox(height: S.x2),
          MergeSemantics(
            child: Row(
              children: [
                CupertinoSwitch(
                  key: const ValueKey('pheno-confirm'),
                  value: confirmed,
                  onChanged: busy ? null : (v) => setState(() => confirmed = v),
                ),
                const SizedBox(width: S.x3),
                Expanded(
                  child: Text(
                    de
                        ? 'Alle Werte stammen aus derselben Blutentnahme am $date nach mindestens 8 Stunden Fasten.'
                        : 'All results are from one draw on $date after at least 8 hours of fasting.',
                    style: hint,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (failed)
          Text(
            de
                ? 'Speichern fehlgeschlagen. Öffne den Befund erneut und prüfe mögliche Änderungen.'
                : 'Save failed. Reopen this panel and check for changes.',
            style: F.body.copyWith(color: p.on(C.red)),
          ),
        const SizedBox(height: S.x3),
        BigButton(
          de ? 'Befund speichern' : 'Save panel',
          key: const ValueKey('pheno-save'),
          busy: busy,
          onTap: !busy && valid && confirmed ? () => save(draft) : null,
        ),
      ], allowTitleWrap: true),
    );
  }
}
