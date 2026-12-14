import 'package:flutter/material.dart';
import '../../state/prefs.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../screens/journal_compose.dart' show OsTextField;
import '../theme.dart';
import 'strength_increment.dart';

Future<bool> editLoadList(
  BuildContext c,
  StrengthIncrement step,
  String name,
) async =>
    await showHealthSheet<bool>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: sheetMotion(c),
      enableDrag: false,
      isDismissible: false,
      builder: (_) => _LoadList(step, name),
    ) ??
    false;

class _LoadList extends StatefulWidget {
  final StrengthIncrement step;
  final String name;
  const _LoadList(this.step, this.name);
  @override
  State<_LoadList> createState() => _LoadListState();
}

class _LoadListState extends State<_LoadList> {
  late final step = widget.step;
  late final original = step.describe(step.available);
  late final input = TextEditingController(text: original);
  bool busy = false, failed = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    if (!Prefs.loaded) await Prefs.ensureLoaded();
    if (!mounted) return;
    final ok = await step.saveList(input.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        busy = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            S.x4,
            S.x4,
            S.x4,
            MediaQuery.viewInsetsOf(context).bottom + S.x4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.name, style: F.t2.copyWith(color: p.ink)),
              const SizedBox(height: S.x2),
              Text(
                de
                    ? 'Trenne Gewichte mit Leerzeichen. Plus, Minus und Vorschläge nutzen diese Liste. Du kannst weiterhin ein Gewicht direkt eingeben.'
                    : 'Separate weights with spaces. The stepper and suggestions use this list. You can still type a weight directly.',
                style: F.body.copyWith(color: p.ink2),
              ),
              const SizedBox(height: S.x3),
              AbsorbPointer(
                absorbing: busy,
                child: OsTextField(
                  controller: input,
                  lines: 3,
                  label:
                      '${de ? "Verfügbare Gewichte" : "Available weights"} (${step.unit})',
                  keyboard: TextInputType.multiline,
                  hint: step.imperial
                      ? '10 12.5 15 20'
                      : de
                      ? '5 7,5 10 15'
                      : '5 7.5 10 15',
                ),
              ),
              const SizedBox(height: S.x3),
              ValueListenableBuilder(
                valueListenable: input,
                builder: (c, v, _) {
                  final list = step.parseList(v.text);
                  final preview = list == null ? null : step.describe(list);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        list == null
                            ? step.imperial
                                  ? (de
                                        ? '0,5 bis 1100 lb in halben Pfund.'
                                        : '0.5 to 1100 lb in half pounds.')
                                  : (de
                                        ? '0,01 bis 500 kg mit bis zu zwei Nachkommastellen.'
                                        : '0.01 to 500 kg with up to two decimals.')
                            : list.isEmpty
                            ? (de
                                  ? 'Ohne Liste gilt der Gewichtsschritt.'
                                  : 'An empty list uses the weight increment.')
                            : '${preview!.replaceAll(" ", " · ")} ${step.unit}',
                        style: F.subhead.copyWith(
                          color: list == null ? p.on(C.red) : p.ink,
                        ),
                      ),
                      if (failed)
                        Text(
                          de ? 'Speichern fehlgeschlagen.' : 'Could not save.',
                          style: F.body.copyWith(color: p.on(C.red)),
                        ),
                      const SizedBox(height: S.x3),
                      BigButton(
                        list?.isEmpty == true
                            ? (de ? 'Liste entfernen' : 'Remove list')
                            : (de ? 'Übernehmen' : 'Apply'),
                        color: C.purple,
                        busy: busy,
                        onTap: busy || preview == null || preview == original
                            ? null
                            : _save,
                      ),
                    ],
                  );
                },
              ),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context, false),
                child: Text(de ? 'Abbrechen' : 'Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
