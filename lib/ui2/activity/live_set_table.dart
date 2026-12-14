import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../grammar.dart';
import '../theme.dart';
import 'summary.dart' show LoggedSet, setNumberFor, setAmount;
import 'strength_measure.dart';

/// A projection of one lift. Only confirmed rows are editable log entries.
/// Future rows have no prescription until nextSetTarget has a real last set.
class LiveSetTable extends StatelessWidget {
  const LiveSetTable({
    super.key,
    required this.confirmed,
    required this.onEdit,
    required this.formatLoad,
    this.draft,
    this.draftSide,
    this.timed = false,
    this.draftHoldSec,
    this.goal,
    this.increment,
    this.onIncrement,
    this.warmups = const [],
    this.onEditWarmup,
  });

  final List<LoggedSet> confirmed;
  final ValueChanged<int> onEdit;
  final String Function(double) formatLoad;
  final ({double? load, bool bodyweight, int reps, int? rpe})? draft;
  final int? goal;
  final LiftSide? draftSide;
  final bool timed;
  final int? draftHoldSec;
  final String? increment;
  final VoidCallback? onIncrement;
  final List<LoggedSet> warmups;
  final ValueChanged<int>? onEditWarmup;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final l = AppLocalizations.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final active = draft;
    final count = confirmed.length;
    final sideCount = confirmed.where((s) => s.side == draftSide).length;
    final limit = (goal ?? sideCount) + count - sideCount;
    final seconds = timed || confirmed.any((s) => s.timed);
    final accent = p.ink;
    final step = increment;
    final stepLabel = de ? 'Gewichtsschritt' : 'Weight increment';
    final digits = F.subhead.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    String work(double? kg, bool bodyweight, int reps, {bool draft = false}) {
      final load = bodyweight
          ? (de ? 'Körpergewicht' : 'Bodyweight')
          : kg == null
          ? '—'
          : formatLoad(kg);
      return timed && draft
          ? '$load · ${draftHoldSec == null ? "—" : "$draftHoldSec s"}'
          : '$load × $reps';
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final scaler = MediaQuery.textScalerOf(context);
        final stacked = bounds.maxWidth < scaler.scale(278);
        final statusWidth = scaler.scale(82) + S.x4;
        final rpeWidth = scaler.scale(32);
        Widget row(int i) {
          final saved = i < count ? confirmed[i] : null;
          final current = saved == null && i == count && active != null;
          final extra = goal != null && i >= limit;
          final status = saved != null
              ? (de ? 'Erfasst' : 'Logged')
              : current
              ? extra
                    ? 'Optional'
                    : (de ? 'Aktiv' : 'Active')
              : (de ? 'Geplant' : 'Planned');
          final value = saved != null
              ? saved.timed || saved.side != null
                    ? setAmount(saved, de, formatLoad)
                    : work(saved.loadKg, saved.loadKg == null, saved.reps)
              : [
                  if (draftSide != null) sideLabel(draftSide!, de),
                  if (current)
                    work(
                      active.load,
                      active.bodyweight,
                      active.reps,
                      draft: true,
                    )
                  else
                    '—',
                ].join(' · ');
          final rpe = saved != null
              ? saved.rpe
              : current
              ? active.rpe
              : null;
          final tone = current ? p.on(C.domMove) : p.ink2;
          final number = saved == null
              ? sideCount + (i - count) + 1
              : setNumberFor(confirmed, i);
          final set = l?.activityLiveSetNumber(number) ?? 'Set $number';
          final label = [
            set,
            status,
            value,
            'RPE ${rpe ?? '—'}',
            if (saved != null) l?.editLoggedSet(number) ?? 'Edit set $number',
          ].join(', ');
          final state = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HealthIcon(
                saved != null
                    ? LucideIcons.circleCheck
                    : current
                    ? LucideIcons.circleDot
                    : LucideIcons.circle,
                size: 15,
                color: tone,
              ),
              const SizedBox(width: S.x1),
              Flexible(
                child: Text(
                  '$number  $status',
                  style: F.cap.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
          final amount = Text(
            value,
            textAlign: stacked ? TextAlign.start : TextAlign.center,
            style: digits.copyWith(
              color: current
                  ? accent
                  : saved != null
                  ? p.ink
                  : p.ink3,
            ),
          );
          final effort = Text(
            '${stacked ? 'RPE ' : ''}${rpe ?? '—'}',
            textAlign: TextAlign.end,
            style: digits.copyWith(color: rpe == null ? p.ink3 : p.ink),
          );
          final content = Container(
            // Only confirmed rows are buttons. Keep their entire hit area.
            constraints: BoxConstraints(minHeight: saved == null ? 36 : S.tap),
            padding: const EdgeInsets.symmetric(horizontal: S.x2, vertical: 6),
            decoration: current
                ? BoxDecoration(
                    color: p.card2,
                    border: p.highContrast ? Border.all(color: p.ink) : null,
                    borderRadius: R.rSm,
                  )
                : null,
            child: Row(
              children: [
                if (stacked)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        state,
                        Wrap(spacing: S.x3, children: [amount, effort]),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(width: statusWidth, child: state),
                  Expanded(child: amount),
                  SizedBox(width: rpeWidth, child: effort),
                ],
                const SizedBox(width: S.x1),
                if (saved != null)
                  HealthIcon(LucideIcons.pencil, size: 13, color: p.ink2)
                else
                  const SizedBox(width: 13),
              ],
            ),
          );
          if (saved != null) {
            return Pressable(
              key: ValueKey('logged-set-$i'),
              semanticLabel: label,
              onTap: () => onEdit(i),
              child: ExcludeSemantics(child: content),
            );
          }
          return Semantics(
            key: ValueKey(current ? 'active-set' : 'planned-set-$i'),
            container: true,
            excludeSemantics: true,
            label: label,
            child: content,
          );
        }

        final header = F.cap.copyWith(
          color: p.ink2,
          fontWeight: FontWeight.w700,
        );
        Widget warmupRow(int i) {
          final s = warmups[i];
          final label = '${de ? "Aufwärmsatz" : "Warm-up set"} ${i + 1}';
          final value = s.timed || s.side != null
              ? setAmount(s, de, formatLoad)
              : work(s.loadKg, s.loadKg == null, s.reps);
          return Pressable(
            key: ValueKey('warmup-set-$i'),
            semanticLabel: '$label, $value, ${de ? "Bearbeiten" : "Edit"}',
            onTap: onEditWarmup == null ? null : () => onEditWarmup!(i),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  HealthIcon(
                    LucideIcons.thermometer,
                    size: 16,
                    color: p.on(C.domMove),
                  ),
                  const SizedBox(width: S.x1),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: S.x2,
                      children: [
                        Text(label, style: F.subhead.copyWith(color: p.ink2)),
                        Text(value, style: digits.copyWith(color: p.ink)),
                      ],
                    ),
                  ),
                  const SizedBox(width: S.x2),
                  HealthIcon(LucideIcons.pencil, size: 13, color: p.ink2),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (warmups.isNotEmpty) ...[
              for (var i = 0; i < warmups.length; i++) warmupRow(i),
              Divider(height: 1, color: p.line),
              Text(
                de ? 'Arbeitssätze' : 'Working sets',
                style: F.head.copyWith(color: p.ink),
              ),
            ],
            if (step != null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: S.x2,
                children: [
                  if (warmups.isEmpty)
                    Text(
                      de ? 'Sätze' : 'Sets',
                      style: F.head.copyWith(color: p.ink),
                    ),
                  Pressable(
                    semanticLabel: '$stepLabel, $step',
                    onTap: onIncrement,
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              '${de ? 'Schritt' : 'Step'} ±$step',
                              style: F.subhead.copyWith(color: accent),
                            ),
                          ),
                          const SizedBox(width: S.x1),
                          HealthIcon(
                            LucideIcons.chevronRight,
                            size: 14,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            if (!stacked)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  S.x2,
                  S.x2,
                  S.x2 + S.x1 + 13,
                  S.x1,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: statusWidth,
                      child: Text(de ? 'SATZ' : 'SET', style: header),
                    ),
                    Expanded(
                      child: Text(
                        seconds
                            ? (de ? 'LAST · DAUER' : 'LOAD · TIME')
                            : de
                            ? 'LAST × WDH.'
                            : 'LOAD × REPS',
                        textAlign: TextAlign.center,
                        style: header,
                      ),
                    ),
                    SizedBox(
                      width: rpeWidth,
                      child: Text(
                        'RPE',
                        textAlign: TextAlign.end,
                        style: header,
                      ),
                    ),
                  ],
                ),
              ),
            for (var i = 0; i < count; i++) ...[
              if (i > 0) Divider(height: 1, color: p.line),
              row(i),
            ],
            if (active != null) ...[
              row(count),
              for (var i = count + 1; i < limit; i++) row(i),
            ],
          ],
        );
      },
    );
  }
}
