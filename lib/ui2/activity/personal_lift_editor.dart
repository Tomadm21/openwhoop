import 'package:flutter/cupertino.dart';

import '../../l10n/app_localizations.dart';
import '../grammar.dart';
import '../theme.dart';
import 'personal_lifts.dart';
import 'soreness_sheet.dart' show areaName;

class PersonalLiftEditor extends StatefulWidget {
  const PersonalLiftEditor({super.key});
  @override
  State<PersonalLiftEditor> createState() => _PersonalLiftEditorState();
}

class _PersonalLiftEditorState extends State<PersonalLiftEditor> {
  final name = TextEditingController(), equipment = TextEditingController();
  MuscleArea? main;
  final helpers = <MuscleArea>{};
  bool body = false, unilateral = false, compound = false, timed = false;
  bool busy = false, failed = false;

  @override
  void dispose() {
    name.dispose();
    equipment.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (busy || main == null || name.text.trim().isEmpty) return;
    setState(() => busy = true);
    final id = await PersonalLift.add(
      name: name.text,
      main: main!,
      helpers: helpers,
      equipment: equipment.text,
      bodyweight: body,
      oneSide: unilateral,
      multiJoint: compound,
      timed: timed,
    );
    if (!mounted) return;
    if (id != null) {
      Navigator.pop(context, id);
    } else {
      setState(() {
        busy = false;
        failed = true;
      });
    }
  }

  Future<void> _archive(PersonalLift lift) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await lift.toggleArchive();
    if (mounted) {
      setState(() {
        busy = false;
        failed = !ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final l = AppLocalizations.of(context);
    final p = P.of(context);
    final items = PersonalLift.read();
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: S.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: F.head.copyWith(color: p.ink)),
          const SizedBox(height: S.x2),
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in children)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: S.x1),
                    child: child,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    Widget toggle(String title, bool value, ValueChanged<bool> change, {String? id}) => Row(
      children: [
        Expanded(
          child: Text(title, style: F.body.copyWith(color: p.ink)),
        ),
        Semantics(
          label: title,
          child: CupertinoSwitch(
            key: id == null ? null : ValueKey(id),
            value: value,
            onChanged: busy ? null : (v) => setState(() => change(v)),
          ),
        ),
      ],
    );
    Widget choices(bool primary) => Wrap(
      spacing: S.x2,
      runSpacing: S.x2,
      children: [
        for (final area in MuscleArea.values)
          if (primary || area != main)
            HealthChoice(
              key: ValueKey('lift-${primary ? "main" : "helper"}-${area.name}'),
              label: Text(areaName(area, l)),
              selected: primary ? area == main : helpers.contains(area),
              onSelected: (yes) => setState(() {
                if (primary) {
                  main = area;
                  helpers.remove(area);
                } else if (yes) {
                  helpers.add(area);
                } else {
                  helpers.remove(area);
                }
              }),
            ),
      ],
    );
    Widget field(
      String key,
      String placeholder,
      TextEditingController controller,
      int limit,
    ) => CupertinoTextField(
      key: ValueKey(key),
      controller: controller,
      placeholder: placeholder,
      maxLength: limit,
      enabled: !busy,
      padding: const EdgeInsets.all(S.x3),
      style: F.body.copyWith(color: p.ink),
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() => failed = false),
      decoration: BoxDecoration(color: p.card2, borderRadius: R.rMd),
    );
    return PopScope(
      canPop: !busy,
      child: appleSubPage(context, de ? 'Eigene Übungen' : 'My exercises', [
        if (items == null)
          Text(
            de
                ? 'Übungen konnten nicht geladen werden.'
                : 'Could not load exercises.',
          )
        else ...[
          section(de ? 'Neue Kraftübung' : 'New strength exercise', [
            field(
              'lift-name',
              de ? 'Name der Übung' : 'Exercise name',
              name,
              80,
            ),
            field(
              'lift-device',
              de ? 'Gerät, optional' : 'Equipment, optional',
              equipment,
              60,
            ),
            toggle(
              de ? 'Dauer in Sekunden' : 'Duration in seconds',
              timed,
              (v) => timed = v,
              id: 'lift-timed',
            ),
            toggle(de ? 'Körpergewicht' : 'Bodyweight', body, (v) => body = v),
            toggle(
              de ? 'Einseitig' : 'One side at a time',
              unilateral,
              (v) => unilateral = v,
              id: 'lift-one-side',
            ),
            toggle(
              de ? 'Mehrgelenkig' : 'Multi-joint',
              compound,
              (v) => compound = v,
            ),
            Text(
              [
                if (timed)
                  de ? 'Die Dauer zählt nicht zum Gewichtsvolumen.'
                     : 'Duration is excluded from weight volume.'
                else
                  de ? 'Erfassung in Wiederholungen.' : 'Logged in repetitions.',
                if (unilateral)
                  de ? 'Erfasse links und rechts getrennt. Das Satzziel gilt je Seite.'
                     : 'Log left and right separately. The set goal applies to each side.',
              ].join(' '),
              style: F.cap.copyWith(color: p.ink2),
            ),
          ]),
          section(de ? 'Hauptmuskel' : 'Primary muscle', [choices(true)]),
          section(de ? 'Weitere Muskeln' : 'Secondary muscles', [
            choices(false),
          ]),
          if (failed)
            Text(
              de
                  ? 'Nicht gespeichert. Prüfe, ob der Name schon vergeben ist.'
                  : 'Could not save. Check whether the name is in use.',
              style: F.body.copyWith(color: p.on(C.red)),
            ),
          BigButton(
            de ? 'Sichern und auswählen' : 'Save and select',
            key: const ValueKey('lift-save'),
            monochrome: true,
            onTap: busy || main == null || name.text.trim().isEmpty
                ? null
                : _add,
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: S.x4),
            section(de ? 'Bibliothek' : 'Library', [
              Text(
                de
                    ? 'Archivierte Übungen bleiben im Verlauf und in deinen Vorlagen erhalten.'
                    : 'Archived exercises stay in your history and templates.',
                style: F.cap.copyWith(color: p.ink2),
              ),
              for (final item in items.values)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: F.head.copyWith(color: p.ink)),
                    Text(
                      [
                        areaName(item.main, l),
                        if (item.equipment.isNotEmpty) item.equipment,
                        if (item.timed) de ? 'Sekunden' : 'Seconds',
                        if (item.oneSide) de ? 'Einseitig' : 'Unilateral',
                        if (item.multiJoint)
                          de ? 'Mehrgelenkig' : 'Multi-joint',
                      ].join(' · '),
                      style: F.subhead.copyWith(color: p.ink2),
                    ),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: busy ? null : () => _archive(item),
                      child: Text(
                        item.archived
                            ? (de ? 'Wiederherstellen' : 'Restore')
                            : (de ? 'Archivieren' : 'Archive'),
                      ),
                    ),
                  ],
                ),
            ]),
          ],
        ],
      ], accent: C.domMove, allowTitleWrap: true),
    );
  }
}
