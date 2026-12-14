import '../../l10n/display_text.dart';
// THE MONTH AS THREE STRIPS — sleep, recovery, strain, one cell per day.
//
// A cell says where a day sat against THIS PERSON'S OWN usual range: inside
// it, below it or above it. It is the same range the trend charts draw as a
// band (`usualRangeFor`), so a day "above usual" on the metric screen is above
// usual here too. Nothing is compared to a population, a target or anybody
// else.
//
// DIRECTION IS PER METRIC. A short night is worse than usual, a low recovery is
// worse than usual, and a big strain day is neither: strain has no better side,
// so its outside days take the metric's own colour and no verdict. Colour is
// never the only channel: an above-range cell carries a bar on its top edge and
// a below-range cell on its bottom edge.
//
// ABSENCE IS AN OUTLINE. A day the band was off must never look like a bad day.
//
// A METRIC WITH NO RANGE IS NOT COLOURED AT ALL. Under [kGridMinHistory] days
// there is no usual range to place a day against, so the row is left out of
// the picture and says why in words.
//
// AND THERE IS NO STREAK IN HERE. The only count on the page is "N of 30
// days", which cannot reset to zero and does not pay more for consecutive days
// than for scattered ones.

import 'package:flutter/material.dart';

import '../../data/day_label.dart' show calendarDaysBetween;
import '../../data/local_repository.dart';
import '../../l10n/app_localizations.dart';
import '../ui2.dart';
import 'home_screen.dart' show ChartPoint, denseDays, pointsOf;
import 'metric_detail.dart' show MetricSpec, specOf;
import '../skeleton/guide_plot.dart';

/// Days on screen. One month, and the same window every trend card uses.
const int kGridDays = 30;

/// Days of the user's OWN history needed before a cell may be coloured: the
/// newest day plus the [kUsualMinDays] before it that the range is built on.
const int kGridMinHistory = kUsualMinDays + 1;

/// The three domains, in the order a day is lived: the night, what it left you
/// with, what you spent. Keys are `specOf`'s, so the colour, the title and the
/// chart alias all come from the one place that already owns them.
const List<String> kGridMetrics = ['sleep', 'readiness', 'strain'];

/// One domain's month: the 30 cells, and whether they may be coloured at all.
@immutable
class GridRow {
  const GridRow({
    required this.spec,
    required this.key,
    required this.cells,
    required this.have,
    required this.historyDays,
    required this.ranged,
    required this.anchor,
  });

  final MetricSpec spec;
  final String key;

  /// The calendar day of the last cell: the day the row was built.
  final DateTime anchor;

  /// Per day, oldest first: where the day sat against the usual range, or null
  /// for a day with no value or a row with no range.
  final List<Side?> cells;

  /// Days in the window that have a value. NOT a streak: see the file header.
  final int have;

  /// Days of stored history the range was built from.
  final int historyDays;

  /// Whether there is a usual range to place a day against at all.
  final bool ranged;

  /// Coloured only with enough history AND a range. A long history with no
  /// value this month still has a range (its cells are outlines); a flat one
  /// has none.
  bool get shaded => ranged && historyDays >= kGridMinHistory;

  /// Null for a metric with no better side.
  bool? get higherBetter =>
      betterDirection(key, higherBetter: spec.higherBetter);
}

/// The day → side map. PURE. No range, no sides.
List<Side?> sideCells(List<double?> window, UsualRange? band) => [
  for (final v in window) band == null || v == null ? null : band.side(v),
];

/// Build one domain's row from its stored points, as of [asOf] (default
/// today): the window ends on that day and the usual range is built only from
/// days up to it, so a past day is read against what was known then.
GridRow gridRow(String key, List<ChartPoint> points, {DateTime? asOf}) {
  final anchor = asOf ?? DateTime.now();
  final known = asOf == null
      ? points
      : [
          for (final p in points)
            if (calendarDaysBetween(
                  DateTime.fromMillisecondsSinceEpoch(p.t * 1000),
                  asOf,
                ) >=
                0)
              p,
        ];
  final window = denseDays(known, kGridDays, asOf: asOf);
  final history = [for (final p in known) p.v];
  final band = usualRangeFor(key, history, null);
  return GridRow(
    spec: specOf(key),
    key: key,
    cells: sideCells(window, band),
    have: window.where((v) => v != null).length,
    historyDays: history.length,
    ranged: band != null,
    anchor: anchor,
  );
}

/// Every row, loaded. One `getChart` per domain — the same read the trend
/// cards already do.
Future<List<GridRow>> loadGridRows(
  LocalRepository repo, {
  DateTime? asOf,
}) async {
  final anchor = asOf ?? DateTime.now();
  final out = <GridRow>[];
  for (final key in kGridMetrics) {
    try {
      out.add(
        gridRow(
          key,
          pointsOf(await repo.getChart(specOf(key).chartKey)),
          asOf: anchor,
        ),
      );
    } catch (_) {
      /* a series we cannot read is a row we do not draw */
    }
  }
  return out;
}

/// A cell's fill: usual is a quiet neutral, outside is good/bad by the row's
/// direction, or the metric's own colour when it has none.
Color _cellInk(P p, GridRow r, Side s) {
  if (s == Side.inside) return p.ink3.withValues(alpha: .35);
  final good = sideIsGood(s, higherBetter: r.higherBetter);
  return p.on(good == null ? r.spec.color : (good ? C.green : C.orange));
}

/// One row of cells. Above-range cells carry a bar on the top edge and
/// below-range cells on the bottom edge, so the direction survives any
/// palette and any colour vision.
class _SideStrip extends CustomPainter implements GuidePlot {
  @override
  Color get guideLineColor => mark;
  _SideStrip(this.cells, this.ink, this.track, this.mark, this.shown);

  final int? shown;

  final List<Side?> cells;
  final Color Function(Side) ink;
  final Color track, mark;

  @override
  void paint(Canvas cv, Size s) {
    if (cells.isEmpty) return;
    final cw = s.width / cells.length;
    for (var i = 0; i < cells.length; i++) {
      final v = cells[i];
      final r = Rect.fromLTWH(i * cw + 1, 5, cw - 2.5, s.height - 10);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(2));
      if (i == shown) {
        final cursor = Paint()..color = mark;
        final pointer = Path()
          ..moveTo(r.left, 0)
          ..lineTo(r.right, 0)
          ..lineTo(r.center.dx, 4)
          ..close();
        cv.drawPath(pointer, cursor);
        cv.drawRect(Rect.fromLTWH(r.left, s.height - 3, r.width, 3), cursor);
      }
      if (v == null) {
        cv.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = track,
        );
        continue;
      }
      cv.drawRRect(rr, Paint()..color = ink(v));
      if (v != Side.inside) {
        final y = v == Side.above ? r.top : r.bottom - 3;
        cv.drawRect(
          Rect.fromLTWH(r.left, y, r.width, 3),
          Paint()..color = mark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SideStrip o) =>
      o.cells != cells ||
      o.shown != shown ||
      o.track != track ||
      o.mark != mark;
}

/// The picture. Three strips, each labelled above itself rather than beside
/// itself: a label column has to agree with the row height, and at 3.1x text
/// it cannot.
class MonthGrid extends StatefulWidget {
  const MonthGrid(this.rows, {super.key});

  final List<GridRow> rows;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  DateTime? _selectedDay;
  // Measure the localized captions once per window and layout. The selected
  // day can then change without shifting the rows underneath it.
  Object? _captionLayout;
  double _captionHeight = 0;

  Widget _caption(
    BuildContext c,
    DateTime anchor,
    DateTime? day,
    bool picked,
    TextStyle style,
  ) {
    final dates = MaterialLocalizations.of(c);
    final l = AppLocalizations.of(c);
    final dir = Directionality.of(c);
    final scaler = MediaQuery.textScalerOf(c);
    final resolved = DefaultTextStyle.of(c).style.merge(style);
    return LayoutBuilder(
      builder: (_, box) {
        final compact = box.maxWidth < scaler.scale(style.fontSize!) * 12;
        final latest = l?.chartPanelLatest ?? 'LATEST';
        final selected = l?.chartPanelSelected ?? 'SELECTED';
        final noRecord = l?.metricDetailNoRecordLabel ?? 'No record';
        String caption(DateTime? date, String prefix) {
          if (compact) {
            return date == null ? noRecord : dates.formatShortDate(date);
          }
          return '$prefix · ${date == null ? noRecord : dates.formatFullDate(date)}';
        }

        final layout = (
          anchor.year,
          anchor.month,
          anchor.day,
          box.maxWidth,
          dates,
          dir,
          scaler,
          resolved,
        );
        if (layout != _captionLayout) {
          final painter = TextPainter(textDirection: dir, textScaler: scaler);
          _captionHeight = 0;
          for (final prefix in [latest, selected]) {
            for (var back = 0; back <= kGridDays; back++) {
              final date = back == kGridDays
                  ? null
                  : DateTime(anchor.year, anchor.month, anchor.day - back);
              painter.text = TextSpan(
                text: caption(date, prefix),
                style: resolved,
              );
              painter.layout(maxWidth: box.maxWidth);
              if (painter.height > _captionHeight) {
                _captionHeight = painter.height;
              }
            }
          }
          painter.dispose();
          _captionLayout = layout;
        }
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: _captionHeight),
          child: Center(
            child: Text(
              caption(day, picked ? selected : latest),
              key: ChartPanel.captionKey,
              textAlign: TextAlign.center,
              style: style,
            ),
          ),
        );
      },
    );
  }

  Widget _key(P p, Color ink, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: ink,
          border: Border.all(color: p.line, width: .5),
        ),
      ),
      const SizedBox(width: S.x1),
      Flexible(
        child: Text(label, style: F.over.copyWith(color: p.ink2)),
      ),
    ],
  );

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final shaded = [
      for (final r in widget.rows)
        if (r.shaded) r,
    ];
    final waiting = [
      for (final r in widget.rows)
        if (!r.shaded) r,
    ];
    final calibrating = waiting
        .where((r) => r.historyDays < kGridMinHistory)
        .toList();
    final anchor = shaded.firstOrNull?.anchor;
    final current =
        anchor != null && calendarDaysBetween(anchor, DateTime.now()) == 0;
    final dates = MaterialLocalizations.of(c);
    final shortDate = dates.formatShortMonthDay;
    DateTime dayAt(int i) =>
        DateTime(anchor!.year, anchor.month, anchor.day - (kGridDays - 1 - i));
    int slotAt(double x) => (x * kGridDays).floor().clamp(0, kGridDays - 1);
    final selected = _selectedDay == null || anchor == null
        ? null
        : kGridDays - 1 - calendarDaysBetween(_selectedDay!, anchor);
    final picked = selected != null && selected >= 0 && selected < kGridDays;
    final shown = picked
        ? selected
        : [
                for (var i = 0; i < kGridDays; i++)
                  if (shaded.any((r) => r.cells[i] != null)) i,
              ].lastOrNull ??
              (anchor == null ? null : kGridDays - 1);
    final noRecord = l?.metricDetailNoRecordLabel ?? 'No record';
    final noValue = l?.monthGridNoValue ?? 'No value';
    String sideLabel(Side side) => side == Side.inside
        ? l?.monthGridLegendUsual ?? 'Usual for you'
        : usualWord(l, side);
    String reading(GridRow r, int i) {
      final side = r.cells[i];
      return side == null ? noValue : sideLabel(side);
    }

    void select(int slot) => setState(() => _selectedDay = dayAt(slot));
    final daySlot = shown ?? kGridDays - 1;
    String describe(int i) => [
      dates.formatFullDate(dayAt(i)),
      for (final r in shaded) '${uiText(c, r.spec.title)} ${reading(r, i)}',
    ].join(', ');
    if (widget.rows.isEmpty) return const SizedBox.shrink();
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (anchor != null)
            Column(
              key: ChartPanel.panelKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      tooltip: l?.metricDetailPreviousDay ?? 'Previous day',
                      onPressed: daySlot > 0 ? () => select(daySlot - 1) : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Semantics(
                        container: !picked,
                        excludeSemantics: true,
                        label: picked
                            ? null
                            : [
                                l?.chartPanelLatest ?? 'LATEST',
                                if (shown != null)
                                  describe(shown)
                                else
                                  noRecord,
                              ].join(' · '),
                        child: _caption(
                          c,
                          anchor,
                          shown == null ? null : dayAt(shown),
                          picked,
                          F.cap.copyWith(
                            color: p.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      tooltip: l?.metricDetailNextDay ?? 'Next day',
                      onPressed: daySlot < kGridDays - 1
                          ? () => select(daySlot + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Scrubber(
                  value: picked ? (selected + .5) / kGridDays : null,
                  step: 1 / kGridDays,
                  label: l?.whatChangedMonthSection ?? 'The month behind it',
                  describe: (x) => describe(slotAt(x)),
                  onChanged: (x) => select(slotAt(x)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final r in shaded)
                        Semantics(
                          container: true,
                          excludeSemantics: true,
                          label:
                              l?.monthGridRowSemantics(
                                uiText(c, r.spec.title),
                                r.have,
                                kGridDays,
                                r.cells.where((s) => s == Side.below).length,
                                r.cells.where((s) => s == Side.above).length,
                              ) ??
                              '${r.spec.title}: ${r.have} of $kGridDays days have a value. '
                                  '${r.cells.where((s) => s == Side.below).length} below and '
                                  '${r.cells.where((s) => s == Side.above).length} above your usual range.',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: S.x2,
                                children: [
                                  Text(
                                    uiText(c, r.spec.title),
                                    style: F.cap.copyWith(color: p.ink),
                                  ),
                                  Text(
                                    l?.monthGridCoverage(r.have, kGridDays) ??
                                        '${r.have} of $kGridDays days',
                                    style: F.over.copyWith(color: p.ink3),
                                  ),
                                ],
                              ),
                              IndexedStack(
                                key: shaded.length == 1
                                    ? ChartPanel.valueKey
                                    : ValueKey('grid-value:${r.key}'),
                                alignment: AlignmentDirectional.centerStart,
                                index:
                                    (shown == null ? null : r.cells[shown])
                                        ?.index ??
                                    Side.values.length,
                                children: [
                                  for (final side in <Side?>[
                                    ...Side.values,
                                    null,
                                  ])
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CustomPaint(
                                          size: const Size(14, 28),
                                          painter: _SideStrip(
                                            [side],
                                            (s) => _cellInk(p, r, s),
                                            p.ink3,
                                            p.ink,
                                            null,
                                          ),
                                        ),
                                        const SizedBox(width: S.x1),
                                        Flexible(
                                          child: Text(
                                            side == null
                                                ? noValue
                                                : sideLabel(side),
                                            style: F.cap.copyWith(
                                              color: p.ink,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              SizedBox(
                                height: S.tap,
                                child: Center(
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 36,
                                    child: CustomPaint(
                                      key: ValueKey('grid-strip:${r.key}'),
                                      painter: _SideStrip(
                                        r.cells,
                                        (s) => _cellInk(p, r, s),
                                        p.ink3,
                                        p.ink,
                                        shown,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      flex: 2,
                      child: Text(
                        current
                            ? l?.monthGridDaysAgo(kGridDays - 1) ??
                                  '${kGridDays - 1} days ago'
                            : shortDate(
                                DateTime(
                                  anchor.year,
                                  anchor.month,
                                  anchor.day - kGridDays + 1,
                                ),
                              ),
                        style: F.over.copyWith(color: p.ink3),
                      ),
                    ),
                    const SizedBox(width: S.x2),
                    Flexible(
                      child: Text(
                        current
                            ? l?.monthGridToday ?? 'Today'
                            : shortDate(anchor),
                        textAlign: TextAlign.end,
                        style: F.over.copyWith(color: p.ink3),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          if (calibrating.length > 1) ...[
            const Divider(),
            Text(
              l?.homeCalibrating ?? 'Learning your usual',
              style: F.cap.copyWith(color: p.ink, fontWeight: FontWeight.w700),
            ),
            for (final r in calibrating)
              Padding(
                padding: const EdgeInsets.only(top: S.x1),
                child: Text(
                  '${uiText(c, r.spec.title)} · ${l?.monthGridCoverage(r.historyDays, kGridMinHistory) ?? '${r.historyDays} of $kGridMinHistory days'}',
                  style: F.cap.copyWith(color: p.ink2),
                ),
              ),
          ],
          for (final r in waiting.where(
            (r) => calibrating.length < 2 || r.historyDays >= kGridMinHistory,
          ))
            Padding(
              padding: const EdgeInsets.only(top: S.x3),
              child: StatusCard(
                l?.monthGridNoRangeTitle(uiText(c, r.spec.title)) ??
                    '${r.spec.title}: no usual range yet',
                // The same words, and the same count, as every trend card.
                r.historyDays < kGridMinHistory
                    ? usualNeedsDaysText(l, r.historyDays)
                    : (l?.monthGridFlatBody ??
                          'Your days have all been about the same, so there is '
                              'no usual range to place a day against yet.'),
              ),
            ),
          if (shaded.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: S.x2),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                l?.monthGridLegendTitle ?? 'How to read the grid',
                style: F.cap.copyWith(color: p.ink),
              ),
              children: [
                Wrap(
                  spacing: S.x3,
                  runSpacing: S.x1,
                  children: [
                    _key(
                      p,
                      p.ink3.withValues(alpha: .35),
                      sideLabel(Side.inside),
                    ),
                    if (shaded.any((r) => r.higherBetter != null)) ...[
                      _key(
                        p,
                        p.on(C.green),
                        l?.monthGridLegendBetter ?? 'Better than usual',
                      ),
                      _key(
                        p,
                        p.on(C.orange),
                        l?.monthGridLegendWorse ?? 'Worse than usual',
                      ),
                    ],
                    for (final r in shaded)
                      if (r.higherBetter == null)
                        _key(
                          p,
                          p.on(r.spec.color),
                          '${uiText(c, r.spec.title)}: ${l?.monthGridLegendOutside ?? 'Outside your usual range'}',
                        ),
                  ],
                ),
                const SizedBox(height: S.x2),
                Text(
                  l?.monthGridRangeFootnote ??
                      'One cell per day. A bar at the top means above your usual range, at the bottom below it. An outlined cell has no value.',
                  style: F.over.copyWith(color: p.ink3, height: 1.5),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
