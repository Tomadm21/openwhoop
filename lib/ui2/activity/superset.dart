import 'package:flutter/material.dart';
import '../grammar.dart';
import '../presentation.dart';
import '../theme.dart';
import 'catalogue.dart';

/// Groups refer to exercise keys, so removing or moving a slot can never
/// silently reassign logged sets. Discard ambiguous groups on restore.
List<List<String>> validSupersets(Object? saved, List<String> plan) {
  final groups = <List<String>>[];
  final used = <String>{};
  if (saved is List) {
    for (final item in saved) {
      if (item is! List ||
          item.length < 2 ||
          !item.every(
            (k) => k is String && plan.contains(k) && !used.contains(k),
          )) {
        continue;
      }
      final group = List<String>.from(item);
      if (group.toSet().length != group.length) continue;
      groups.add(group);
      used.addAll(group);
    }
  }
  return groups;
}

/// Order within a round is explicit. Stop at the round boundary even when
/// some members have already completed their last set. Free training cycles
/// until the athlete switches exercises or unlinks the group.
({String next, bool rest}) afterSuperset({
  required List<String> group,
  required String current,
  required List<String> plan,
  required bool Function(String key) pending,
}) {
  final position = group.indexOf(current);
  for (final member in group.skip(position + 1)) {
    if (pending(member)) return (next: member, rest: false);
  }
  for (final member in group.take(position + 1)) {
    if (pending(member)) return (next: member, rest: true);
  }
  // Non-adjacent members must not skip exercises between them.
  final start = plan.indexOf(group.first);
  for (var offset = 1; offset <= plan.length; offset++) {
    final k = plan[(start + offset) % plan.length];
    if (pending(k)) return (next: k, rest: true);
  }
  return (next: current, rest: true);
}

Future<List<String>?> chooseSuperset(
  BuildContext context, {
  required String current,
  required List<String> available,
  required List<String> initial,
}) {
  final lang = Localizations.localeOf(context).languageCode;
  final de = lang == 'de';
  final selected = initial.isEmpty ? [current] : [...initial];
  String name(String k) => exerciseByKey(k)?.labelFor(lang) ?? k;
  return showHealthSheet<List<String>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: sheetMotion(context),
    builder: (_) => StatefulBuilder(
      builder: (c, redraw) {
        final p = P.of(c);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  de ? 'Supersatz' : 'Superset',
                  style: F.t2.copyWith(color: p.ink),
                ),
                const SizedBox(height: S.x2),
                Text(
                  de
                      ? 'Wähle die Übungen in der gewünschten Reihenfolge. Die Pause beginnt nach jeder Runde. Die Gruppe gilt nur für dieses Training.'
                      : 'Select exercises in order. Rest starts after each round. This group applies only to this workout.',
                  style: F.body.copyWith(color: p.ink2),
                ),
                const SizedBox(height: S.x3),
                Surface(
                  pad: const EdgeInsets.symmetric(horizontal: S.x3),
                  child: Column(
                    children: [
                      for (final k in available)
                        Semantics(
                          selected: selected.contains(k),
                          child: Pressable(
                            key: ValueKey('superset-$k'),
                            onTap: k == current
                                ? null
                                : () => redraw(() {
                                    if (!selected.remove(k)) selected.add(k);
                                  }),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name(k),
                                    style: F.body.copyWith(color: p.ink),
                                  ),
                                ),
                                const SizedBox(width: S.x2),
                                if (selected.contains(k))
                                  Text(
                                    '${selected.indexOf(k) + 1}',
                                    style: F.n17.copyWith(
                                      color: p.ink,
                                    ),
                                  )
                                else
                                  HealthIcon(
                                    Icons.add_rounded,
                                    color: p.ink,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: S.x3),
                Text(
                  selected.map(name).join(' → '),
                  style: F.head.copyWith(color: p.ink),
                ),
                const SizedBox(height: S.x3),
                BigButton(
                  de ? 'Übernehmen' : 'Apply',
                  monochrome: true,
                  onTap: selected.length < 2
                      ? null
                      : () => Navigator.pop(c, selected),
                ),
                if (initial.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.pop(c, <String>[]),
                    child: Text(de ? 'Gruppe auflösen' : 'Unlink exercises'),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(de ? 'Abbrechen' : 'Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
