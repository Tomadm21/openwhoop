part of 'log_food.dart';

/// No sharing API, URL launch, diary fields or free text in a report.
/// Even a corrupt cache key must not end up on the clipboard.
class _BarcodeIssuePage extends StatefulWidget {
  const _BarcodeIssuePage(this.code);
  final String code;

  @override
  State<_BarcodeIssuePage> createState() => _BarcodeIssuePageState();
}

class _BarcodeIssuePageState extends State<_BarcodeIssuePage> {
  int? _reason;
  bool? _copied;

  Future<void> _copy(String text) async {
    final reason = _reason;
    bool ok;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      ok = true;
    } catch (_) {
      ok = false;
    }
    if (mounted && reason == _reason) setState(() => _copied = ok);
  }

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final reasons = de
        ? ['Falsches Produkt', 'Falsche Portion', 'Falsche Nährwerte']
        : ['Wrong product', 'Wrong serving size', 'Incorrect nutrients'];
    final valid = RegExp(r'^[0-9]{8,14}$').hasMatch(widget.code);
    final draft = _reason == null || !valid
        ? null
        : 'Open Food Facts · ${widget.code} · ${reasons[_reason!]}';
    return _FoodPage(de ? 'Fehler melden' : 'Report an error', [
      _caption(
        c,
        de
            ? 'Hier wird nichts gesendet. Du kannst einen Entwurf kopieren und den Fehler selbst bei Open Food Facts melden. Suche dort nach dem Barcode und prüfe das Etikett.'
            : 'Nothing is sent here. Copy a draft and report the issue yourself at Open Food Facts. Look up the barcode there and check the label.',
      ),
      if (valid) ...[
        Wrap(
          spacing: S.x2,
          runSpacing: S.x2,
          children: [
            for (final (i, label) in reasons.indexed)
              HealthChoice(
                label: Text(label),
                selected: _reason == i,
                onSelected: (_) => setState(() {
                  _reason = i;
                  _copied = null;
                }),
              ),
          ],
        ),
        if (draft != null) ...[
          _group(c, [Text(draft, style: F.body.copyWith(color: P.of(c).ink))]),
          BigButton(
            de ? 'Entwurf kopieren' : 'Copy draft',
            color: C.domFood,
            onTap: () => _copy(draft),
          ),
          if (_copied != null)
            Semantics(
              liveRegion: true,
              child: _caption(
                c,
                _copied!
                    ? (de
                          ? 'Kopiert. Noch nicht gemeldet.'
                          : 'Copied. No report sent.')
                    : (de ? 'Kopieren fehlgeschlagen.' : 'Could not copy.'),
              ),
            ),
        ],
      ] else
        _caption(c, de ? 'Ungültiger Barcode.' : 'Invalid barcode.'),
      _caption(
        c,
        de
            ? 'Für eine eigene Korrektur werden Barcode, Menge und Nährwerte aus dem Formular entfernt. Gib die Werte für deine Portion neu ein. Erst Speichern ändert diesen Eintrag. Der Produktkatalog bleibt unverändert.'
            : 'To correct this entry, clear the barcode, amount and nutrients from the form. Enter the values for your portion. Only saving changes this entry. The product catalogue stays unchanged.',
      ),
      BigButton(
        de ? 'Werte leeren und korrigieren' : 'Clear values and correct',
        color: C.domFood,
        soft: true,
        onTap: () => Navigator.pop(c, true),
      ),
    ]);
  }
}
