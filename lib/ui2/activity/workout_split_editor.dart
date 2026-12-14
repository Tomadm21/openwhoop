import 'package:flutter/material.dart';

import '../../data/workout_links.dart';
import '../grammar.dart';
import '../screens/whoop_screenshot.dart';
import '../theme.dart';

/// Dismissal cancels. An explicit removal returns a record with a null pair.
typedef SplitChange = ({WhoopSplit? value});

class WorkoutSplitEditor extends StatefulWidget {
  const WorkoutSplitEditor(this.activity, {super.key});
  final WorkoutAttachment activity;

  @override
  State<WorkoutSplitEditor> createState() => _WorkoutSplitEditorState();
}

class _WorkoutSplitEditorState extends State<WorkoutSplitEditor> {
  late final _muscular = TextEditingController(
    text: widget.activity.split?.muscular.toString() ?? '',
  );
  late final _cardio = TextEditingController(
    text: widget.activity.split?.cardio.toString() ?? '',
  );
  @override
  void dispose() {
    _muscular.dispose();
    _cardio.dispose();
    super.dispose();
  }

  bool _error = false;

  void _save() {
    int? percent(String text) => RegExp(r'^[0-9]{1,3}$').hasMatch(text.trim())
        ? int.tryParse(text.trim())
        : null;
    final value = WhoopSplit.read(
      percent(_muscular.text),
      percent(_cardio.text),
    );
    if (value == null) {
      setState(() => _error = true);
      return;
    }
    Navigator.pop<SplitChange>(context, (value: value));
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = MaterialLocalizations.of(context);
    final start = DateTime.fromMillisecondsSinceEpoch(
      widget.activity.window.start * 1000,
    );
    final time = locale.formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final de = Localizations.localeOf(context).languageCode == 'de';
    Widget field(String key, String title, TextEditingController controller) =>
        TextFormField(
          key: ValueKey(key),
          controller: controller,
          style: F.body.copyWith(color: p.ink),
          keyboardType: TextInputType.number,
          textInputAction: key == 'split-muscular'
              ? TextInputAction.next
              : TextInputAction.done,
          decoration: InputDecoration(labelText: title, suffixText: '%'),
          onChanged: (_) {
            if (_error) setState(() => _error = false);
          },
        );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(S.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                de ? 'Anteile aus WHOOP' : 'Shares from WHOOP',
                style: F.t2.copyWith(color: p.ink),
              ),
              const SizedBox(height: S.x2),
              Text(
                de
                    ? 'Übernimm beide Werte aus der WHOOP-Übersicht genau dieser Aktivität. Das Paar hilft bei lokalen Schätzungen für spätere Trainings.'
                    : 'Copy both values from the WHOOP summary of this workout. This pair helps estimate shares for future workouts on this device.',
                style: F.body.copyWith(color: p.ink2),
              ),
              WhoopScreenshotButton(
                ScreenshotKind.workout,
                '${locale.formatShortDate(start)} · $time',
                (values) {
                  setState(() {
                    _muscular.text = values['muscular']!;
                    _cardio.text = values['cardio']!;
                    _error = false;
                  });
                },
              ),
              field('split-muscular', de ? 'Muskulär' : 'Muscular', _muscular),
              const SizedBox(height: S.x2),
              field('split-cardio', de ? 'Ausdauer' : 'Cardio', _cardio),
              if (_error)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    de
                        ? 'Gib beide Anteile als ganze Zahlen von 0 bis 100 ein. Zusammen müssen sie 100 % ergeben.'
                        : 'Enter both shares as whole numbers from 0 to 100. They must add up to 100%.',
                    style: F.body.copyWith(color: p.on(C.red)),
                  ),
                ),
              const SizedBox(height: S.x4),
              BigButton(
                de ? 'Speichern' : 'Save',
                key: const ValueKey('split-save'),
                onTap: _save,
              ),
              if (widget.activity.hasSplitEntry) ...[
                const SizedBox(height: S.x2),
                BigButton(
                  de ? 'Beide Werte entfernen' : 'Remove both values',
                  key: const ValueKey('split-remove'),
                  soft: true,
                  color: C.red,
                  onTap: () =>
                      Navigator.pop<SplitChange>(context, (value: null)),
                ),
              ],
              const SizedBox(height: S.x2),
              BigButton(
                MaterialLocalizations.of(context).cancelButtonLabel,
                soft: true,
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
