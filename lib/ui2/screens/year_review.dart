import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/day_label.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/date_text.dart';
import '../activity/share.dart' show shareOrigin;
import '../ui2.dart';
import 'home_screen.dart' show hm;
import 'year_review_data.dart';

Future<void> showYearReview(BuildContext context) => Navigator.of(context).push(
  CupertinoPageRoute<void>(builder: (_) => const YearReviewPage()),
);

class YearReviewPage extends StatefulWidget {
  const YearReviewPage({
    super.key,
    this.load = readYearReview,
    this.clock = DateTime.now,
  });

  final Future<YearReviewData> Function(int, DateTime) load;
  final DateTime Function() clock;

  @override
  State<YearReviewPage> createState() => _YearReviewPageState();
}

String _days(int count, bool de) => de
    ? (count == 1 ? '1 Tag' : '$count Tage')
    : (count == 1 ? '1 day' : '$count days');

String _habitName(ReviewHabit habit, bool de) => switch (habit) {
  ReviewHabit.workout => de ? 'Training' : 'Workouts',
  ReviewHabit.water => de ? 'Wasser erfasst' : 'Water logged',
  ReviewHabit.mood => de ? 'Stimmung erfasst' : 'Mood logged',
};

String _date(String date, bool de) =>
    localizedDate(DateTime.parse(date), de ? 'de' : 'en');

String _run(ReviewRun? run, bool de) {
  if (run == null) return '—';
  final range = run.length == 1
      ? _date(run.start, de)
      : '${_date(run.start, de)} – ${_date(run.end, de)}';
  return '${_days(run.length, de)} · $range';
}

typedef _Moment = ({String title, String detail});

List<_Moment> _moments(BuildContext context, YearReviewData data, bool de) {
  final l = AppLocalizations.of(context);
  final result = <_Moment>[];
  for (final sleep in [true, false]) {
    for (final peak in sleep ? data.sleep : data.recovery) {
      final name = sleep
          ? (de ? 'Längster Schlaf' : 'Longest sleep')
          : (de ? 'Höchste Erholung' : 'Highest recovery');
      final value = sleep ? hm(peak.value, l) : '${peak.value.round()} / 100';
      final source = peak.whoop
          ? (de ? 'WHOOP-Import' : 'WHOOP import')
          : (de ? 'Band · lokal' : 'Wearable · local');
      result.add((
        title: '$name · $value',
        detail: '${_date(peak.date, de)} · $source · ${_days(peak.samples, de)} '
            '${de ? "mit Wert" : "with data"}',
      ));
    }
  }
  for (final habit in ReviewHabit.values) {
    final history = data.habits[habit]!;
    if (history.dates.isEmpty) continue;
    final source = habit == ReviewHabit.workout
        ? (de ? 'Abgeschlossene Einheiten' : 'Completed workouts')
        : (de ? 'Tagebuch' : 'Journal');
    result.add((
      title: '${_habitName(habit, de)} · ${_days(history.dates.length, de)}',
      detail: '$source · ${de ? "Längste Serie" : "Longest streak"} '
          '${_run(history.longest, de)}',
    ));
  }
  return result;
}

class _YearReviewPageState extends State<YearReviewPage>
    with RevisionReload, WidgetsBindingObserver {
  late DateTime now;
  late int year, month;
  Timer? midnight;
  YearReviewData? data;
  bool failed = false;
  ReviewHabit? habit;
  // A changed value is a different moment and requires fresh consent.
  final selected = <_Moment>{};

  bool get de => Localizations.localeOf(context).languageCode == 'de';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    now = widget.clock().toLocal();
    year = now.year;
    month = now.month;
    reload();
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  @override
  Future<void> reload() async {
    final request = beginRead(#review);
    final next = widget.clock().toLocal();
    if (year > next.year || (year == now.year && year != next.year)) {
      year = next.year;
      selected.clear();
      habit = null;
    }
    if (year == next.year && (month == now.month || month > next.month)) {
      month = next.month;
    }
    now = next;
    midnight?.cancel();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      reload,
    );
    setState(() {
      failed = false;
      data = null;
    });
    try {
      final result = await widget.load(year, now);
      if (!mounted || !stillNewest(#review, request)) return;
      selected.retainAll(_moments(context, result, de));
      habit ??= ReviewHabit.values.firstWhere(
        (h) => result.habits[h]!.dates.isNotEmpty,
        orElse: () => ReviewHabit.workout,
      );
      setState(() => data = result);
    } catch (_) {
      if (stillNewest(#review, request)) setState(() => failed = true);
    }
  }

  void _changeYear(int step) {
    year += step;
    month = year == now.year ? now.month : 12;
    habit = null;
    selected.clear();
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final review = data;
    final title = de ? 'Jahresrückblick' : 'Year in review';
    return appleSubPage(context, title, [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _period(
            '$year',
            de ? 'Vorjahr' : 'Previous year',
            de ? 'Nächstes Jahr' : 'Next year',
            year > 1 ? () => _changeYear(-1) : null,
            year < now.year ? () => _changeYear(1) : null,
          ),
          const SizedBox(height: S.x3),
          if (failed) ...[
            _note(de
                ? 'Rückblick konnte nicht geladen werden.'
                : 'Could not load the review.'),
            BigButton(
              de ? 'Erneut versuchen' : 'Try again',
              color: C.blue,
              onTap: reload,
            ),
          ] else if (review == null)
            const CupertinoActivityIndicator()
          else ...[
            ..._selection(review),
            const SizedBox(height: S.x6),
            Text(
              de ? 'Gewohnheiten' : 'Habits',
              style: F.t2.copyWith(color: p.ink),
            ),
            const SizedBox(height: S.x3),
            _calendar(review),
          ],
        ],
      ),
    ], allowTitleWrap: true);
  }

  Widget _note(String text) =>
      Text(text, style: F.cap.copyWith(color: P.of(context).ink2));

  Widget _period(
    String title,
    String back,
    String forward,
    VoidCallback? previous,
    VoidCallback? next,
  ) {
    final p = P.of(context);
    Widget arrow(String label, IconData icon, VoidCallback? action) =>
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: action,
          child: Icon(icon, semanticLabel: label,
              color: action == null ? p.track : p.on(C.blue)),
        );
    return Row(
      children: [
        arrow(back, CupertinoIcons.chevron_left, previous),
        Expanded(
          child: Semantics(
            liveRegion: true,
            header: true,
            child: Text(title, textAlign: TextAlign.center,
                style: F.t2.copyWith(color: p.ink)),
          ),
        ),
        arrow(forward, CupertinoIcons.chevron_right, next),
      ],
    );
  }

  List<Widget> _selection(YearReviewData review) {
    final p = P.of(context);
    final moments = _moments(context, review, de);
    final chosen = moments.where(selected.contains).toList();
    final through = _date(dayLabelOf(review.through), de);
    final header = de ? 'Mein Jahr $year · bis $through' : 'My $year · through $through';
    return [
      Text(de ? 'Deine Momente' : 'Your moments',
          style: F.t2.copyWith(color: p.ink)),
      const SizedBox(height: S.x2),
      _note(de
          ? 'Bis $through. Schlaf und Erholung nur für vergangene Tage mit bekannter Quelle. Wähle aus, was du teilen möchtest.'
          : 'Through $through. Sleep and recovery include past days with a known source. Choose what to share.'),
      const SizedBox(height: S.x3),
      if (moments.isEmpty)
        Surface(child: _note(de
            ? 'Für dieses Jahr liegen noch keine passenden Einträge vor.'
            : 'No eligible records for this year yet.'))
      else ...[
        for (final m in moments)
          Padding(
            padding: const EdgeInsets.only(bottom: S.x2),
            child: Semantics(
              checked: selected.contains(m),
              child: Surface(
                onTap: () => setState(() {
                  if (!selected.add(m)) selected.remove(m);
                }),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.title, style: F.head.copyWith(color: p.ink)),
                          const SizedBox(height: S.x1),
                          _note(m.detail),
                        ],
                      ),
                    ),
                    const SizedBox(width: S.x3),
                    Icon(
                      selected.contains(m)
                          ? CupertinoIcons.check_mark_circled_solid
                          : CupertinoIcons.circle,
                      color: selected.contains(m) ? p.on(C.blue) : p.ink3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        BigButton(
          de ? 'Vorschau (${chosen.length})' : 'Preview (${chosen.length})',
          color: C.blue,
          onTap: chosen.isEmpty ? null : () {
            final text = [
              header,
              for (final m in chosen) '${m.title}\n${m.detail}',
            ].join('\n\n');
            Navigator.of(context).push(CupertinoPageRoute<void>(
              builder: (_) => _Preview(text),
            ));
          },
        ),
      ],
    ];
  }

  Widget _calendar(YearReviewData review) {
    final p = P.of(context);
    final history = review.habits[habit]!;
    final monthStart = DateTime(year, month);
    final monthName = localizedDate(monthStart, de ? 'de' : 'en',
        pattern: 'MMMM yyyy');
    final end = _date(dayLabelOf(review.through), de);
    final streak = _run(history.throughEnd, de);
    final best = _run(history.longest, de);
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: S.x2,
            runSpacing: S.x2,
            children: [
              for (final h in ReviewHabit.values)
                HealthChoice(
                  label: Text(_habitName(h, de)),
                  selected: h == habit,
                  onSelected: (_) => setState(() => habit = h),
                ),
            ],
          ),
          const SizedBox(height: S.x3),
          Text(de ? 'Serie bis $end' : 'Streak through $end',
              style: F.subhead.copyWith(color: p.ink2)),
          Text(streak, style: F.head.copyWith(color: p.ink)),
          const SizedBox(height: S.x2),
          Text(de ? 'Längste Serie im Jahr' : 'Longest streak this year',
              style: F.subhead.copyWith(color: p.ink2)),
          Text(best, style: F.head.copyWith(color: p.ink)),
          const SizedBox(height: S.x3),
          _period(
            monthName,
            de ? 'Vormonat' : 'Previous month',
            de ? 'Nächster Monat' : 'Next month',
            month > 1 ? () => setState(() => month--) : null,
            month < review.through.month ? () => setState(() => month++) : null,
          ),
          _grid(history, monthStart, review.through),
          const SizedBox(height: S.x3),
          _note(de
              ? '✓ Eintrag · — Kein Eintrag · Leere Markierung für zukünftige Tage. Eine Lücke unterbricht die belegte Serie. Es zählen nur Tage im gewählten Jahr.'
              : '✓ Logged · — No entry · Future dates have no mark. Gaps break the recorded streak. Only days in the selected year count.'),
          const SizedBox(height: S.x2),
          _note(habit == ReviewHabit.workout
              ? (de
                  ? 'Abgeschlossene, sichtbare Einheiten zählen einmal je Starttag.'
                  : 'Completed, visible workouts count once per start day.')
              : (de
                  ? 'Gezählt werden Tage mit Tagebucheintrag, unabhängig vom Wert.'
                  : 'Counts days with a journal entry, regardless of value.')),
        ],
      ),
    );
  }

  Widget _grid(HabitHistory history, DateTime first, DateTime through) {
    final p = P.of(context);
    final days = DateTime(year, month + 1, 0).day;
    final start = first.weekday - 1;
    final locale = de ? 'de' : 'en';
    return LayoutBuilder(builder: (context, box) {
      final width = MediaQuery.textScalerOf(context).scale(14) * 2.2;
      final compact = box.maxWidth / 7 >= width;
      final columns = compact ? 7 : (box.maxWidth / (width * 2)).floor().clamp(1, 4);
      final offset = compact ? start : 0;
      final cellWidth = box.maxWidth / columns;
      Widget cell(int day) {
        final date = DateTime(year, month, day);
        final recorded = history.dates.contains(dayLabelOf(date));
        final future = date.isAfter(through);
        final state = future
            ? (de ? 'Zukünftig' : 'Upcoming')
            : recorded
            ? (de ? 'Eintrag' : 'Logged')
            : (de ? 'Kein Eintrag' : 'No entry');
        final ink = recorded ? p.on(C.blue) : p.ink2;
        return Semantics(
          container: true,
          excludeSemantics: true,
          label: '${localizedDate(date, locale)}, $state',
          child: Container(
            width: cellWidth,
            padding: const EdgeInsets.symmetric(vertical: S.x1),
            decoration: BoxDecoration(
              color: recorded ? p.wash(C.blue) : null,
              borderRadius: R.rSm,
            ),
            child: Column(
              children: [
                Text(
                  compact ? '$day' : localizedDate(date, locale, pattern: 'EE d'),
                  style: F.cap.copyWith(color: ink),
                  textAlign: TextAlign.center,
                ),
                Text(future ? ' ' : recorded ? '✓' : '—',
                    style: F.cap.copyWith(color: ink, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
      }
      return Wrap(
        runSpacing: S.x1,
        children: [
          if (compact)
            for (var i = 0; i < 7; i++)
              ExcludeSemantics(
                child: SizedBox(
                  width: cellWidth,
                  child: Text(
                    localizedDate(DateTime(year, month, 1 - start + i),
                        locale, pattern: 'EEEEE'),
                    textAlign: TextAlign.center,
                    style: F.cap.copyWith(color: p.ink2),
                  ),
                ),
              ),
          if (offset > 0) SizedBox(width: cellWidth * offset),
          for (var day = 1; day <= days; day++) cell(day),
        ],
      );
    });
  }
}

class _Preview extends StatefulWidget {
  const _Preview(this.text);
  final String text;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  bool busy = false, failed = false;

  Future<void> _share(BuildContext anchor) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await Share.share(widget.text, sharePositionOrigin: shareOrigin(anchor));
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    return appleSubPage(context, de ? 'Vorschau' : 'Preview', [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Surface(
            child: Text(widget.text, style: F.body.copyWith(color: p.ink)),
          ),
          const SizedBox(height: S.x3),
          Text(de
              ? 'Nur dieser Text wird beim Teilen an das System übergeben.'
              : 'Only this text goes to the system share sheet.',
              style: F.cap.copyWith(color: p.ink2)),
          if (failed)
            Semantics(
              liveRegion: true,
              child: Text(de
                  ? 'Teilen konnte nicht geöffnet werden. Versuche es erneut.'
                  : 'Could not open sharing. Try again.',
                  style: F.body.copyWith(color: p.on(C.red))),
            ),
          const SizedBox(height: S.x4),
          Builder(builder: (anchor) => BigButton(
            de ? 'Teilen' : 'Share',
            busy: busy,
            color: C.blue,
            onTap: busy ? null : () => _share(anchor),
          )),
        ],
      ),
    ], allowTitleWrap: true);
  }
}
