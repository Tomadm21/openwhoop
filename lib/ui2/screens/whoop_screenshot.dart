import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/healthspan_entry.dart';
import '../../data/workout_links.dart';
import '../grammar.dart';

enum ScreenshotKind { healthspan, sleep, workout }

typedef _Box = ({String text, double x, double y});

/// Normalized Vision box centers, origin at top left. Only accept unique,
/// labelled readings. In particular, never infer shares from a bar's length
/// or take the ticks on the aging chart as a person's pace.
Map<String, String> screenshotDraft(ScreenshotKind kind, List<Object?> rows) {
  final boxes = <_Box>[];
  for (final row in rows) {
    if (row case [String text, num x, num y]) {
      if (x >= 0 && x <= 1 && y >= 0 && y <= 1) {
        boxes.add((
          text: text.toLowerCase().trim().replaceAll('−', '-'),
          x: x.toDouble(),
          y: y.toDouble(),
        ));
      }
    }
  }
  _Box? only(bool Function(_Box) test) {
    final found = boxes.where(test);
    return found.length == 1 ? found.first : null;
  }

  _Box? label(Set<String> names) =>
      only((b) => names.contains(b.text.replaceFirst(RegExp(r'^[^a-z]+'), '')));
  String? percent(_Box? b) => b?.text.replaceAll(RegExp(r'\s*%$'), '');
  final pct = RegExp(r'^\d{1,3}\s*%$');
  switch (kind) {
    case ScreenshotKind.workout:
      final muscle = label({'muskulär', 'muscular'});
      final cardio = label({'ausdauer', 'cardio', 'cardiovascular'});
      if (muscle == null ||
          cardio == null ||
          (muscle.y - cardio.y).abs() > .015 ||
          (muscle.x - cardio.x).abs() < .15) {
        return {};
      }
      _Box? below(_Box b) => only(
        (v) =>
            pct.hasMatch(v.text) &&
            v.y > b.y &&
            v.y - b.y < .075 &&
            (v.x - b.x).abs() < .075,
      );
      final m = below(muscle), c = below(cardio);
      if (m == null || c == null || (m.y - c.y).abs() > .015) return {};
      final pair = WhoopSplit.read(
        int.tryParse(percent(m)!),
        int.tryParse(percent(c)!),
      );
      return pair == null
          ? {}
          : {
              'muscular': pair.muscular.toString(),
              'cardio': pair.cardio.toString(),
            };
    case ScreenshotKind.sleep:
      final high = label({'hoher schlafstress', 'high sleep stress'});
      if (high == null) return {};
      final value = percent(
        only(
          (b) =>
              pct.hasMatch(b.text) &&
              (b.y - high.y).abs() < .016 &&
              b.x > high.x,
        ),
      );
      return value != null && int.parse(value) <= 100 ? {'high': value} : {};
    case ScreenshotKind.healthspan:
      final age = label({'whoop age', 'whoop'});
      final pace = label({
        'alterungsprozess',
        'alterungstempo',
        'pace of aging',
      });
      if (age == null || pace == null || age.y >= pace.y) return {};
      final years = only(
        (b) =>
            b.y < age.y &&
            age.y - b.y < .06 &&
            (b.x - age.x).abs() < .12 &&
            RegExp(r'^\d{1,3}[.,]\d{1,2}$').hasMatch(b.text) &&
            ReferenceField.age.parse(b.text) != null,
      );
      final scale = label({'schnell', 'fast', 'faster'});
      final rate = only(
        (b) =>
            scale != null &&
            (b.y - scale.y).abs() < .025 &&
            b.y > pace.y &&
            b.y - pace.y < .095 &&
            RegExp(r'^-?\d+[.,]\d{1,2}\s*[x×]$').hasMatch(b.text),
      );
      final speed = rate?.text.replaceFirst(RegExp(r'\s*[x×]$'), '');
      return {
        if (years != null) 'age': years.text,
        if (speed != null && ReferenceField.pace.parse(speed) != null)
          'pace': speed,
      };
  }
}

/// Nothing leaves this widget on cancel, failure or ambiguous recognition.
/// Even after review the caller only updates the editable form.
class WhoopScreenshotButton extends StatefulWidget {
  const WhoopScreenshotButton(this.kind, this.date, this.onDraft, {super.key});
  final ScreenshotKind kind;
  final String date;
  final ValueChanged<Map<String, String>>? onDraft;
  @override
  State<WhoopScreenshotButton> createState() => _WhoopScreenshotButtonState();
}

class _WhoopScreenshotButtonState extends State<WhoopScreenshotButton> {
  bool busy = false;
  static const channel = MethodChannel('openstrap/whoop_screenshot');
  Future<void> read(bool de) async {
    if (busy) return;
    final date = widget.date;
    final kind = widget.kind;
    bool current() =>
        mounted &&
        widget.date == date &&
        widget.kind == kind &&
        widget.onDraft != null;
    setState(() => busy = true);
    FocusScope.of(context).unfocus();
    try {
      final rows = await channel.invokeListMethod<Object?>('pick');
      if (rows == null || !current()) return;
      final values = screenshotDraft(kind, rows);
      final names = {
        'age': 'WHOOP Age',
        'pace': de ? 'Alterungstempo' : 'Pace of aging',
        'high': de ? 'Hoher Schlafstress' : 'High sleep stress',
        'muscular': de ? 'Muskulär' : 'Muscular',
        'cardio': de ? 'Ausdauer' : 'Cardio',
      };
      if (values.isEmpty) throw const FormatException();
      final lines = values.entries
          .map((e) {
            final unit = switch (e.key) {
              'age' => '',
              'pace' => ' ×',
              _ => ' %',
            };
            final v = de
                ? e.value.replaceAll('.', ',')
                : e.value.replaceAll(',', '.');
            return '${names[e.key]} · $v$unit';
          })
          .join('\n');
      if (!mounted) return;
      final ok = await showCupertinoDialog<bool>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
          title: Text(de ? 'Screenshot prüfen' : 'Check screenshot'),
          content: Text(
            '$date\n\n$lines\n\n${de ? "Prüfe Datum und Werte. Tippe danach im Formular auf „Speichern“." : "Check the date and values. Only Save records these readings."}',
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(c, false),
              child: Text(de ? 'Abbrechen' : 'Cancel'),
            ),
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(c, true),
              child: Text(de ? 'Einsetzen' : 'Fill in'),
            ),
          ],
        ),
      );
      if (ok == true && current()) widget.onDraft!(values);
    } catch (_) {
      if (!mounted) return;
      await showCupertinoDialog<void>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
          title: Text(de ? 'Keine eindeutigen Werte' : 'No clear readings'),
          content: Text(
            de
                ? 'Wähle die vollständige WHOOP-Ansicht oder gib die Werte von Hand ein.'
                : 'Choose the full WHOOP screen or enter the readings by hand.',
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(c),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }
    final de = Localizations.localeOf(context).languageCode == 'de';
    return LinkRow(
      busy
          ? (de ? 'Bild wird gelesen …' : 'Reading image…')
          : (de ? 'WHOOP-Screenshot lesen' : 'Read WHOOP screenshot'),
      icon: CupertinoIcons.photo,
      onTap: busy || widget.onDraft == null ? null : () => read(de),
    );
  }
}
