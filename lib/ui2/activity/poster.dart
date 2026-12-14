// Fixed-size artwork shared by the activity preview, gallery and PNG export.
// Measurements come from the session. A supplied photo or consented basemap
// can replace the gradient, and attribution accompanies any displayed tiles.

import '../health_icon.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/display_text.dart';
import '../../l10n/date_text.dart';
import '../../state/clock_format.dart' show formatClockOf;
import '../../state/units_controller.dart';
import '../screens/home_screen.dart' show unitsOf;
import '../theme.dart';
import 'share.dart' show shareHero, shareStats, localizedExportCaption;
import 'summary.dart';
import 'tiles.dart';
import '../skeleton/guide_plot.dart';
import '../paint_activity.dart' show fitRoute;

/// Where the card is going, which is the only thing that decides its shape.
///
/// Not a style and not a filter — two aspect ratios, because Instagram crops
/// anything that is not one of them. A 3:4 card posted to a story gets pillar
/// -boxed; the same card posted to the feed gets its top and bottom taken.
/// Exporting at the destination's own ratio is the difference between a card
/// somebody posts and a card somebody screenshots and crops themselves.
enum PosterFormat {
  /// 1:1. The feed. Instagram's square is 1080×1080.
  post('Post', 1),

  /// 9:16 PORTRAIT — 1080×1920. Not 16:9, which is the same numbers holding
  /// a phone the wrong way round.
  story('Story', 16 / 9);

  final String label;

  /// Height ÷ width.
  final double ratio;

  const PosterFormat(this.label, this.ratio);

  double get height => kPosterW * ratio;
  Size get size => Size(kPosterW, height);
}

/// The format's user-facing name, for the format switcher — `label` itself
/// stays a plain English enum field so it can serve as the fallback here.
String posterFormatLabel(BuildContext c, PosterFormat f) {
  final l = AppLocalizations.of(c);
  return switch (f) {
    PosterFormat.post => l?.activityPosterFormatPost ?? f.label,
    PosterFormat.story => l?.activityPosterFormatStory ?? f.label,
  };
}

/// Every card is authored at this width and exported at 3×, so a post lands
/// at 900×900 and a story at 900×1600.
const kPosterW = 300.0;

/// The basemap's frame, in card units — the WHOLE card, per format.
///
/// The map is not a component on this card. It is the ground the card stands
/// on, full bleed. So the tile fetch has to ask for the FORMAT'S aspect: a
/// square mosaic cover-fitted into a 9:16 story is a map with its left and
/// right cropped off, and the route cropped with it.
const kPosterMapW = kPosterW;
double kPosterMapH(PosterFormat f) => f.height;

class PosterCard extends StatelessWidget {
  final ActivityResult r;

  /// The user's own picture, or null for the gradient.
  final ImageProvider? photo;

  /// The basemap, already fetched and projected. Null while it is loading, or
  /// forever if there was no network — the card then draws the route on the
  /// card's own surface instead of on streets. A plainer picture, never a
  /// half-loaded one.
  final RouteMosaic? mosaic;

  /// Where this card is going. Decides its shape and nothing else — every
  /// format prints the same hero and the same stats.
  final PosterFormat format;

  const PosterCard(this.r,
      {super.key,
      this.photo,
      this.mosaic,
      this.format = PosterFormat.post});

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final u = unitsOf(c);
    final accent = r.activity.color;
    // Everything the session can honestly print. No picker, no subset: the
    // one question a share sheet asked that nobody has a reason to answer
    // differently was which of their own measurements to leave off.
    final locale = Localizations.maybeLocaleOf(c)?.languageCode;
    final stats = posterStats(r, u, locale);

    final hasSketch = !_tilesDrawn && r.route.length >= 2;
    final map = CustomPaint(
      size: Size.infinite,
      painter: PosterMap(
        mosaic: mosaic, fallback: r.route,
        line: accent, casing: C.n900,
        overPhoto: photo != null,
      ),
    );

    return MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: kPosterW,
        height: format.height,
        decoration: BoxDecoration(
          borderRadius: R.rXl,
          color: C.n900,
          boxShadow: p.el(3),
        ),
        child: ClipRRect(
          borderRadius: R.rXl,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (photo != null)
                Image(
                  // Decode no bigger than the 3x export needs; a camera photo
                  // decoded whole is 50-200 MB for a 300 pt card. The box is
                  // 16:9 wide so a landscape photo still keeps the full 3x
                  // height that cover needs.
                  image: ResizeImage(photo!,
                      width: (format.height * 3 * 16 / 9).round(),
                      height: (format.height * 3 * 16 / 9).round(),
                      policy: ResizeImagePolicy.fit),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(C.n900, accent, .18)!,
                        Color.lerp(C.n900, accent, .52)!,
                      ],
                    ),
                  ),
                ),
              if (_tilesDrawn) map,
              // The scrim exists for ONE reason: so the type stays readable
              // whatever picture is behind it. It is not a panel, not a
              // colour wash, not a design element — it is the shadow that
              // buys legibility, and every point of opacity past what does
              // that is opacity spent hiding the photograph the user chose.
              //
              // So it is a real gradient rather than a held slab. It used to
              // sit near-opaque across the whole left column and then drop,
              // which over a light basemap read as a blue-black block with
              // the card's picture starting somewhere off to the right. Now
              // it starts lower, falls away immediately, and is gone by the
              // two-thirds mark — a shadow under the words, nothing more.
              //
              // The floor is set by the worst case, which is not the map —
              // `_themeFilter` already pulls the raster onto this card's own
              // surface, so the basemap arrives dark. It is an unknown
              // PHOTOGRAPH: a bright sky behind the hero is the one thing
              // neither the tint nor the vignette can do anything about.
              // Which is why the two ramps are within a few points of each
              // other rather than the no-photo one being far heavier.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: photo == null
                        ? const [0, .30, .68, 1]
                        : const [0, .48, .82, 1],
                    colors: [
                      C.n900.withValues(alpha: photo == null ? .78 : .74),
                      C.n900.withValues(alpha: photo == null ? .56 : .65),
                      C.n900.withValues(alpha: .06),
                      C.n900.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              // A slight vignette, so the card has edges of its own whatever
              // the photo does at the top and bottom of the frame. Light —
              // on a card with no photo this is sitting on the map, which is
              // the thing the card is for.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .45, 1],
                    colors: [
                      C.n900.withValues(alpha: .24),
                      C.n900.withValues(alpha: 0),
                      C.n900.withValues(alpha: .32),
                    ],
                  ),
                ),
              ),
              _column(c, accent, stats, posterHero(r, u, locale),
                  hasSketch ? map : null),
              // Credit only the tiles that are visible.
              if (_tilesDrawn)
                Positioned(
                  right: S.x2,
                  bottom: S.x1,
                  child: Text(kOsmAttribution,
                      style: F.over.copyWith(
                          color: C.white.withValues(alpha: .55),
                          letterSpacing: 0)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _compact => format == PosterFormat.post;

  /// Whether any tile pixel actually lands on the card — which is the credit's
  /// condition, not whether a mosaic was fetched. Mirrors the `overPhoto`
  /// branch in [PosterMap.paint].
  bool get _tilesDrawn => mosaic != null && photo == null;

  Widget _column(
    BuildContext c,
    Color accent,
    List<(String, String)> stats,
    (String, String, String) hero,
    Widget? sketch,
  ) {
    final durationOnly = hero.$3 == 'Duration' && stats.isEmpty && sketch == null && !_tilesDrawn;
    final headline = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _activity(c, accent),
        const SizedBox(height: S.x1),
        if (hero.$3 == 'Duration' || hero.$3 == 'Score' || _heroStat(r) == 'Volume')
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(localizedExportCaption(c, r, hero.$3),
                style: F.cap.copyWith(color: C.white)),
          ),
        _hero((hero.$1, uiText(c, hero.$2))),
        if (durationOnly) ...[
          const SizedBox(height: S.x2),
          _stamp(c, accent),
        ],
      ],
    );
    final storySketch = !_compact && sketch != null;
    final grid = _statGrid(c, stats);
    return Padding(
      padding: EdgeInsets.symmetric(
          horizontal: S.x4, vertical: _compact ? S.x3 : S.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _wordmark(accent),
          if (storySketch) ...[
            const SizedBox(height: S.x4),
            headline,
          ] else
            Expanded(
              child: Row(children: [
                Expanded(
                  child: LayoutBuilder(builder: (c, box) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SizedBox(width: box.maxWidth, child: headline),
                  )),
                ),
                if (sketch != null) ...[
                  const SizedBox(width: S.x2),
                  Expanded(child: SizedBox.expand(child: sketch)),
                ],
              ]),
            ),
          if (stats.isNotEmpty) ...[
            if (storySketch) const SizedBox(height: S.x3),
            if (_tilesDrawn || photo != null)
              DecoratedBox(
                decoration: BoxDecoration(
                    color: C.n900.withValues(alpha: .85), borderRadius: R.rSm),
                child: Padding(padding: const EdgeInsets.all(S.x1), child: grid),
              )
            else
              grid,
            SizedBox(height: _compact ? S.x3 : S.x4),
          ],
          if (sketch != null && !_compact)
            Expanded(child: Padding(padding: const EdgeInsets.all(S.x2), child: sketch)),
          if (!durationOnly) _stamp(c, accent),
        ],
      ),
    );
  }

  /// The wordmark, and only the wordmark.
  ///
  /// The rounded tile with the activity glyph in it is gone. On a card whose
  /// whole job is one photograph and one route it was a third mark competing
  /// with both, and the app's name does not need a logo beside it to be read
  /// as the app's name.
  Widget _wordmark(Color accent) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        // scaleDown, like everything else in this column: the name of the app
        // is the one string on the card that may never be truncated, and a
        // face wider than the one this was measured in is not a reason to
        // print 'OpenStr…'.
        child: Text('OpenStrap',
            style: F.over.copyWith(
                color: C.white.withValues(alpha: .72),
                fontWeight: FontWeight.w700),
            maxLines: 1),
      );

  /// The activity, set large. It is the card's subject — what this picture is
  /// OF — and it spent a long time as an 11pt caption next to a 48pt number.
  Widget _activity(BuildContext c, Color accent) => Row(
    children: [
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            r.activity.displayName(c).toUpperCase(),
            style: F.n17.copyWith(color: accent, letterSpacing: .6),
            maxLines: 1,
          ),
        ),
      ),
        if (r.private) ...[
          const SizedBox(width: S.x2),
          HealthIcon(LucideIcons.lock, size: 13, color: accent),
        ],
      ]);

  /// The one big number. scaleDown, not ellipsis — this is a fixed-size
  /// PICTURE, so a long value has nowhere to wrap to, and a truncated distance
  /// ('12.4…') on a card somebody else receives is worse than the same
  /// distance a few points smaller.
  Widget _hero((String, String) hero) => SizedBox(
        height: F.n48.fontSize,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(hero.$1,
                  style: F.n48.copyWith(color: C.white), maxLines: 1),
              if (hero.$2.isNotEmpty) ...[
                const SizedBox(width: S.x2),
                Text(hero.$2, style: F.t2.copyWith(color: C.white)),
              ],
            ],
          ),
        ),
      );

  Widget _statGrid(BuildContext c, List<(String, String)> stats) {
    final dense = _compact && stats.length > 4;
    final columns = _compact && stats.length > 6 ? 3 : 2;
    return Column(children: [
      for (var i = 0; i < stats.length; i += columns) ...[
        if (i > 0) SizedBox(height: dense ? S.x1 : S.x2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < math.min(i + columns, stats.length); j++) ...[
              if (j > i) const SizedBox(width: S.x2),
              Expanded(child: _statCell(c, stats[j], dense: dense)),
            ],
          ],
        ),
      ],
    ]);
  }

  Widget _statCell(BuildContext c, (String, String) s, {required bool dense}) {
    final (value, unit) = splitStatUnit(s.$2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          switch (s.$1) {
            'Elevation' => (AppLocalizations.of(c)?.activitySummaryGain ?? 'Elevation').toUpperCase(),
            'Laps' => AppLocalizations.of(c)?.activitySummaryLapsTitle ?? 'LAPS',
            'Time' when r.arch == Arch.laps =>
              (AppLocalizations.of(c)?.activitySummaryElapsedTime ?? 'Elapsed time').toUpperCase(),
            'Time' when r.arch == Arch.match =>
              localizedExportCaption(c, r, 'Duration').toUpperCase(),
            'Lap time sum' => '${uiText(c, 'Time')} · '
              '${AppLocalizations.of(c)?.activitySummaryLapsCaption(r.lapSecs.length) ?? '${r.lapSecs.length} laps'}',
            'Pace' when r.arch == Arch.laps =>
              'Ø ${AppLocalizations.of(c)?.activityLivePerLapUnit ?? 'per lap'}',
            'Pace' => (AppLocalizations.of(c)?.activitySummaryRoutePace ?? 'Pace').toUpperCase(),
            'Sets' => (AppLocalizations.of(c)?.activityLiveSetsUnit ?? 'Sets').toUpperCase(),
            _ => uiText(c, s.$1).toUpperCase(),
          },
          key: ValueKey(s.$1),
          semanticsLabel: s.$1 == 'Avg HR'
              ? AppLocalizations.of(c)?.ecgAvgHr ?? 'Average heart rate'
              : null,
          style: F.cap.copyWith(color: C.white, fontWeight: FontWeight.w600,
              letterSpacing: 0, height: 1.15),
        ),
        const SizedBox(height: S.x1),
        // scaleDown for the same reason the hero is: this is a fixed-size
        // picture, so '1:04:12' has nowhere to wrap to and must not be cut.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: (dense ? F.n17 : F.n24).copyWith(color: C.white),
                  maxLines: 1),
              if (unit != null && unit.isNotEmpty) ...[
                const SizedBox(width: S.x1),
                Text(
                  uiText(c, unit),
                  style: (dense ? F.cap : F.head).copyWith(
                    color: C.white,
                    fontWeight: FontWeight.w600,
                    height: 1,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _stamp(BuildContext c, Color accent) => Row(
    children: [
      HealthIcon(LucideIcons.calendar, size: 11, color: accent),
      const SizedBox(width: S.x2),
      // The longest string on the card relative to its slot — it shrinks to
      // fit rather than pushing itself off the column.
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${displayDate(c, r.start)} • ${formatClockOf(r.start)}',
            style: F.over.copyWith(color: C.white, letterSpacing: 0),
            maxLines: 1,
          ),
        ),
      ),
    ],
  );
}

/// One measured thing: a ringed icon, its name, and the number.
///
/// Public and poster-free on purpose — the workout screens print the same
/// three-part row, and two widgets drawing one grammar is how the last design
/// system ended up with four stat rows that disagreed about their own spacing.
///
/// [ink] is the ink to set the value in; null takes the page's own, so the row
/// works on a card as well as on a photo. The label and the unit are derived
/// from it rather than passed, so a caller cannot half-theme the row.
class PosterStatRow extends StatelessWidget {
  final IconData icon;

  /// Printed in caps. Pass it in sentence case.
  final String label;

  final String value;

  /// Trails the value, smaller and muted. Null for a bare count.
  final String? unit;

  final Color accent;

  /// The value's ink. Null resolves to the page's — see the class note.
  final Color? ink;

  const PosterStatRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    this.unit,
    this.ink,
  });

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final on = ink ?? p.ink;
    final muted = ink == null ? p.ink2 : ink!.withValues(alpha: .85);
    // The mark grows with the type, up to a point. On the poster this is
    // always 1.0 — that card pins `TextScaler.noScaling` — but the workout
    // screens use this row for real and inherit the reader's size, where a
    // fixed 24 pt ring beside 34 pt type reads as a bullet. Clamped at 2×
    // because past that the mark starts costing the value its width.
    final k = MediaQuery.textScalerOf(c).scale(1).clamp(1.0, 2.0);
    return Row(children: [
      Container(
        width: S.x6 * k,
        height: S.x6 * k,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: accent.withValues(alpha: .55)),
        ),
        child: HealthIcon(icon, size: 12 * k, color: accent),
      ),
        const SizedBox(width: S.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                (label == 'Pace'
                        ? AppLocalizations.of(c)?.activitySummaryRoutePace ?? label
                        : uiText(c, label)).toUpperCase(),
                style: F.cap.copyWith(color: muted, fontWeight: FontWeight.w600),
              ),
              // scaleDown rather than ellipsis, for the same reason the hero
              // uses it: '2,310 kcal' and '52 bpm' are both real and are not the
              // same width, and a truncated number is not a number.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(value, style: F.n17.copyWith(color: on), maxLines: 1),
                    if (unit != null) ...[
                      const SizedBox(width: S.x1),
                      Text(
                        uiText(c, unit!),
                        style: F.cap.copyWith(color: muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Split a formatted stat into its number and its unit.
///
/// `shareStats` hands back one string because that is what a chip prints. A
/// row sets the two halves differently, so it has to take them apart — and it
/// only does so when the tail actually LOOKS like a unit. '1h 02m' is a
/// duration whose last word is not a unit of anything, and splitting it would
/// print '1h' in the value slot.
(String, String?) splitStatUnit(String s) {
  // No letters in the value: '24 bpm in 60 s' is not '24 bpm in 60' + 's'.
  final poolPace = RegExp(r'^(\d+:\d{2}) (/\d+ m)$').firstMatch(s);
  if (poolPace != null) return (poolPace[1]!, poolPace[2]!);
  final m = RegExp(r'^([^a-zA-Z]+?)\s+([a-zA-Z/][a-zA-Z/]*)$')
      .firstMatch(s.trim());
  return m == null ? (s, null) : (m.group(1)!, m.group(2)!);
}

/// The glyph for a stat name, from the same offer list `shareStats` returns.
/// Anything unrecognised gets the neutral mark rather than a guess.
IconData posterStatIcon(String name) => switch (name) {
      'Time' => LucideIcons.timer,
      'Distance' => LucideIcons.ruler,
      'Pace' => LucideIcons.gauge,
      'Steps' => LucideIcons.footprints,
      'Avg HR' || 'Heart rate' => LucideIcons.heart,
      'Calories' => LucideIcons.flame,
      'Elevation' => LucideIcons.mountain,
      'Volume' => LucideIcons.dumbbell,
      'Sets' => LucideIcons.layers,
      'Laps' => LucideIcons.repeat,
      _ => LucideIcons.activity,
    };

/// The export shows the route geometry in the activity colour. The same
/// trace is used for a standalone sketch, a photograph and a basemap.
class PosterMap extends CustomPainter implements GuidePlot {
  @override
  Color get guideLineColor => line;
  final RouteMosaic? mosaic;

  /// The 0…1 normalised route. The only geometry the corner form uses, and
  /// the fallback for the full form when there are no tiles.
  final List<Offset> fallback;

  final Color line, casing;

  /// Whether a photo is behind — which is to say, which form this takes.
  final bool overPhoto;

  PosterMap({
    required this.mosaic,
    required this.fallback,
    required this.line,
    required this.casing,
    required this.overPhoto,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    if (overPhoto || mosaic == null) return _paintSketch(canvas, size);
    final pts = projectRoute(mosaic, fallback, size);
    if (pts.length < 2) return;

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    final rect = Offset.zero & size;
    final m = mosaic;

    if (m != null) {
      // The tiles, cover-fitted, WHOLE — see `projectRoute`, which fits the
      // route through the identical transform so the line stays on its own
      // streets.
      //
      // This used to be masked to a blurred corridor along the route, so the
      // map survived only within a block of the path. That made sense when a
      // photo could be behind it. Nothing is behind it now — a card with no
      // photo has the map as its background and nothing else, and a corridor
      // is a keyhole over an empty room. The scrim and the vignette the card
      // draws on top are what keep the type legible.
      final k = math.max(size.width / m.width, size.height / m.height);
      canvas.save();
      canvas.clipRect(rect);
      canvas.translate(
          (size.width - m.width * k) / 2, (size.height - m.height * k) / 2);
      canvas.scale(k, k);
      // `filterQuality` defaults to none, i.e. nearest-neighbour — and this
      // draws a 900 px mosaic into a 300 pt card, so the preview moiréd while
      // the export (3x, k·3 = 1) was pixel-exact. The card the user approves
      // has to be the card that ships. The mosaic builder already composites
      // its tiles at medium.
      canvas.drawImage(
        m.image,
        Offset.zero,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    }

    // The line itself, at full strength on top of the dissolve — the one part
    // of this layer that is a measurement rather than a texture.
    _drawRoute(canvas, path, width: 3.6, glow: 7);
    drawPin(canvas, pts.first, line);
    drawPin(canvas, pts.last, line);
  }

  void _drawRoute(
    Canvas canvas,
    Path path, {
    required double width,
    required double glow,
  }) {
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = glow
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    halo.maskFilter = MaskFilter.blur(BlurStyle.normal, glow * .55);
    canvas.drawPath(path, halo..color = line.withValues(alpha: .20));

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = casing.withValues(alpha: .40)
        ..isAntiAlias = true,
    );

    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, core..color = line);
  }

  void _paintSketch(Canvas canvas, Size size) {
    final pts = fitRoute(fallback, (Offset.zero & size).deflate(S.x2));
    if (pts.length < 2 || pts.any((point) => !point.isFinite)) return;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }

    _drawRoute(canvas, path, width: 2.6, glow: 5);
    // Start and stop stay. They are the two facts that make the shape a
    // journey rather than a squiggle, and the ask was start to stop.
    drawPin(canvas, pts.first, line);
    drawPin(canvas, pts.last, line);

  }

  @override
  bool shouldRepaint(covariant PosterMap o) =>
      o.mosaic != mosaic ||
      o.fallback != fallback ||
      o.line != line ||
      o.casing != casing || o.overPhoto != overPhoto;
}

/// The route in paint space, through the same transform the tiles get.
///
/// With a mosaic that is a cover-fit of the fetched frame — one uniform scale,
/// centred, cropping the overhang, because a basemap scaled unevenly is a map
/// of somewhere that does not exist. Without one it is the normalised shape
/// fitted into the box, which is all the card can honestly draw.
///
/// Returns an empty list rather than a NaN: a NaN reaches a `Path` and takes
/// the whole card down with it.
List<Offset> projectRoute(
    RouteMosaic? mosaic, List<Offset> fallback, Size size) {
  List<Offset> pts;
  final m = mosaic;
  if (m != null) {
    final k = math.max(size.width / m.width, size.height / m.height);
    final ox = (size.width - m.width * k) / 2;
    final oy = (size.height - m.height * k) / 2;
    pts = [for (final o in m.path) Offset(ox + o.dx * k, oy + o.dy * k)];
  } else {
    // No basemap: the shape, inset, with room at the top for the pins — they
    // stand ABOVE the point they mark.
    const pad = .14;
    final s = size.shortestSide * (1 - pad * 2);
    final ox = (size.width - s) / 2, oy = (size.height - s) / 2;
    pts = [for (final o in fallback) Offset(ox + o.dx * s, oy + o.dy * s)];
  }
  if (pts.length < 2) return const [];
  for (final o in pts) {
    if (o.dx.isNaN || o.dy.isNaN) return const [];
  }
  return pts;
}

/// A dot ON the fix, white-ringed.
///
/// It used to be a teardrop marker standing above the point — the shape every
/// navigation app uses, which is exactly the association this card is trying
/// not to make. A teardrop also points at a place the route does not go: the
/// head floats eleven points north of the last fix, so on a small corner route
/// the two pins read as being somewhere the line never went.
///
/// A ring on the point says the same thing (here, and here) without borrowing
/// a map app's furniture, and it sits on the coordinate it marks.
void drawPin(Canvas canvas, Offset o, Color col) {
  const rad = 3.4;
  canvas.drawCircle(
    o,
    rad,
    Paint()
      ..color = col.withValues(alpha: .35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
      ..isAntiAlias = true,
  );
  canvas.drawCircle(o, rad, Paint()..color = col..isAntiAlias = true);
  canvas.drawCircle(
    o,
    rad,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = C.white
      ..isAntiAlias = true,
  );
}

/// `May 20, 2026 • 7:15 AM` (or `07:15`), in the reader's own clock terms.
String posterDate(DateTime t) {
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${m[t.month - 1]} ${t.day}, ${t.year} • ${formatClockOf(t)}';
}

/// Hero, unit, caption — distance when the session has one, time when it does
/// not. Shared with `ShareCard`'s own hero so the two styles cannot disagree
/// about the same session.
(String, String, String) posterHero(ActivityResult r, UnitsController? u, [String? locale]) =>
    shareHero(r, u, locale);

/// The stats the grid prints, in offer order, MINUS the one the hero is.
///
/// The hero is not a decoration above the stats — it is one of them, set
/// large. A run whose hero says `8.02 km` and whose grid also says
/// `DISTANCE 8.02 km` has printed one measurement twice and spent a cell
/// doing it. This never showed while the card was capped at four hand-picked
/// stats, because nobody picked the one already in the hero; printing
/// everything is what surfaced it.
///
/// If the session did not measure a thing, it is not on the list at all.
List<(String, String)> posterStats(ActivityResult r, UnitsController? u, [String? locale]) {
  final hero = _heroStat(r);
  return [
    for (final s in shareStats(r, u, locale))
      if (s.$1 != hero) s,
  ];
}

/// Which stat the hero is already showing.
///
/// Mirrors `shareHero`'s own fallbacks: each archetype has a headline number,
/// and when the session lacks it the hero falls back to the clock — at which
/// point the duplicate is `Time` instead.
String _heroStat(ActivityResult r) => switch (r.arch) {
      Arch.route || Arch.journey =>
        r.distanceKm == null ? 'Time' : 'Distance',
      Arch.strength => r.strength.volumeKg == null ? 'Time' : 'Volume',
      // The hero is the swim in metres and the row would be the same swim in
      // kilometres. One measurement, two units, still one measurement.
      Arch.laps => r.swimMetres == null ? 'Time' : 'Distance',
      Arch.match when r.gameScore.isNotEmpty => 'Score',
      Arch.interval || Arch.flow || Arch.match || Arch.basic => 'Time',
    };
