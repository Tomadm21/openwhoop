import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/day_label.dart';
import '../../data/db.dart';
import '../ui2.dart';
import '../profile/profile.dart';

/// Each square is one local calendar day. Empty squares say "no log" only.
class DashboardHabits {
  final List<String> days;
  final Set<String> workouts, weighIns;
  DashboardHabits._(this.days, this.workouts, this.weighIns);

  int week(Set<String> entries) => days.reversed
      .take(DateTime.parse(days.last).weekday)
      .where(entries.contains)
      .length;
  int get streak => days.reversed.takeWhile(workouts.contains).length;

  static Future<DashboardHabits> read(String date) async {
    final days = List.generate(30, (i) => dayLabelBefore(date, 29 - i)!);
    final db = await LocalDb.instance;
    final start = localDayStartSec(days.first)!, end = localDayEndSec(date)!;
    final rows = await db.rawQuery(
      """
      SELECT DISTINCT date FROM v_sessions
      WHERE status='done' AND start_ts>=? AND start_ts<? AND end_ts>start_ts AND end_ts<=?
    """,
      [start, end, DateTime.now().millisecondsSinceEpoch ~/ 1000],
    );
    final weight = await db.rawQuery(
      """
      SELECT date FROM journal_metric WHERE field='weight_kg' AND date BETWEEN ? AND ?
      AND typeof(value) IN ('integer','real') AND value>0 AND value<=400
    """,
      [days.first, date],
    );
    return DashboardHabits._(
      days,
      rows.map((r) => r['date']).whereType<String>().toSet(),
      weight.map((r) => r['date']).whereType<String>().toSet(),
    );
  }
}

Widget dashboardActions(
  BuildContext context,
  DashboardHabits? data,
  VoidCallback onWeek,
) {
  if (bigText(context) || data == null) return const ProfileAvatar();
  final p = P.of(context);
  final de = Localizations.localeOf(context).languageCode == 'de';
  final count = data.streak == 30 ? '30+' : data.streak.toString();
  return DecoratedBox(
    decoration: BoxDecoration(
      color: p.inset,
      borderRadius: R.rPill,
      border: Border.all(color: p.cardEdge, width: .5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Pressable(
          semanticLabel: de
              ? 'Trainingstage in Folge bis heute, $count. Meine Woche'
              : 'Training days in a row through today, $count. My week',
          onTap: onWeek,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.x2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.flame, size: 18, color: p.on(C.domMove)),
                  const SizedBox(width: S.x1),
                  Text(count, style: F.subhead.copyWith(color: p.ink)),
                ],
              ),
            ),
          ),
        ),
        const ProfileAvatar(embedded: true),
      ],
    ),
  );
}

Widget dashboardHabits(
  BuildContext context,
  DashboardHabits data, {
  required VoidCallback onWeight,
  required VoidCallback onWeek,
}) {
  final de = Localizations.localeOf(context).languageCode == 'de';
  final p = P.of(context);
  Widget tile(String title, Set<String> dates, Color tint, VoidCallback tap) {
    final count = data.week(dates);
    final weekly = de ? 'diese Woche' : 'this week';
    return Surface(
      onTap: tap,
      pad: const EdgeInsets.all(S.x3),
      semanticLabel: '$title · $count $weekly · ${dates.length} / 30',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: F.head.copyWith(color: p.ink, fontWeight: FontWeight.w800),
            ),
            Text(
              de ? 'Letzte 30 Tage' : 'Last 30 days',
              style: F.cap.copyWith(color: p.ink2),
            ),
            const SizedBox(height: S.x2),
            for (var row = 0; row < 3; row++)
              Row(
                children: [
                  for (final day in data.days.skip(row * 10).take(10))
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(1.5),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: dates.contains(day)
                                  ? p.on(tint)
                                  : p.track.withValues(
                                      alpha: p.highContrast ? 1 : .5,
                                    ),
                              borderRadius: R.rDot,
                              border: day == data.days.last
                                  ? Border.all(color: p.ink2)
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: S.x2),
            const Divider(),
            const SizedBox(height: S.x2),
            Wrap(
              spacing: S.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$count',
                  style: F.head.copyWith(
                    color: p.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(weekly, style: F.cap.copyWith(color: p.ink2)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  final weight = tile(
    de ? 'Wiegen' : 'Weigh-ins',
    data.weighIns,
    C.domFood,
    onWeight,
  );
  final training = tile(
    de ? 'Trainingstage' : 'Training days',
    data.workouts,
    C.domMove,
    onWeek,
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        de ? 'GEWOHNHEITEN' : 'HABITS',
        style: F.over.copyWith(color: p.ink2),
      ),
      const SizedBox(height: S.x2),
      if (bigText(context) || MediaQuery.sizeOf(context).width < 360) ...[
        weight,
        const SizedBox(height: S.x2),
        training,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: weight),
            const SizedBox(width: S.x2),
            Expanded(child: training),
          ],
        ),
    ],
  );
}
