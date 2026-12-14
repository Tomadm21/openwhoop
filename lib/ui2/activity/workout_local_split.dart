part of 'workout_strength_review.dart';

class _LocalSplit extends StatelessWidget {
  const _LocalSplit(this.review, this.entered);
  final SplitReview? review;
  final WhoopSplit? entered;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final de = locale == 'de';
    final r = review;
    final result = r?.estimate;
    final m = result?.muscular;
    final c = result?.cardio;
    final observed = entered;
    Widget note(String text) =>
        Text(text, style: F.cap.copyWith(color: p.ink2, height: 1.4));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          de ? 'Anteile · lokale Schätzung' : 'Shares · local estimate',
          style: F.head.copyWith(color: p.ink),
        ),
        if (m != null && c != null) ...[
          const SizedBox(height: S.x2),
          Text(
            '${de ? "Muskulär" : "Muscular"} $m %',
            key: const ValueKey('estimated-muscular'),
            style: F.head.copyWith(color: p.on(C.purple)),
          ),
          Text(
            '${de ? "Ausdauer" : "Cardio"} $c %',
            style: F.head.copyWith(color: p.on(C.blue)),
          ),
          const SizedBox(height: S.x2),
          ClipRRect(
            borderRadius: R.rSm,
            child: SizedBox(
              height: 10,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (m > 0)
                    Expanded(
                      flex: m,
                      child: ColoredBox(color: p.on(C.purple)),
                    ),
                  if (c > 0)
                    Expanded(
                      flex: c,
                      child: ColoredBox(color: p.on(C.blue)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: S.x2),
          note(
            de
                ? 'Median deiner passenden WHOOP-Paare. Experimentell, keine Messung.'
                : 'Median of your matching WHOOP pairs. Experimental, not a measurement.',
          ),
          if (observed != null)
            note(
              de
                  ? 'Abweichung vom aktuellen WHOOP-Eintrag · ${(m - observed.muscular).abs()} Prozentpunkte'
                  : 'Difference from the current WHOOP entry · ${(m - observed.muscular).abs()} percentage points',
            ),
        ] else
          note(switch (result?.gap) {
            SplitGap.pulse =>
              de
                  ? 'Keine Schätzung. Mindestens 5 Minuten und 80 % Pulsabdeckung nötig.'
                  : 'No estimate. Requires at least 5 minutes and 80% heart rate coverage.',
            SplitGap.comparisons =>
              de
                  ? 'Noch keine drei vergleichbaren Trainings mit WHOOP-Paar.'
                  : 'Fewer than three similar workouts with WHOOP pairs.',
            SplitGap.inconsistent =>
              de
                  ? 'Keine Schätzung. Die früheren WHOOP-Paare weichen zu stark voneinander ab.'
                  : 'No estimate. Previous WHOOP pairs differ too much.',
            SplitGap.volume =>
              de
                  ? 'Keine Schätzung. Jeder Satz braucht Wiederholungen und eine positive Zusatzlast.'
                  : 'No estimate. Every set needs reps and a positive external weight.',
            null =>
              de
                  ? 'Keine Schätzung für diese Einheit. Eine abgeschlossene Aufzeichnung mit Kraftprotokoll ist erforderlich.'
                  : 'No estimate for this session. Requires a completed recording with a strength log.',
          }),
        if (r != null) ...[
          note(
            '${de ? "Pulsabdeckung" : "Heart rate coverage"} · ${r.covered ?? "—"} / ${r.seconds} s',
          ),
          if (result?.gap != SplitGap.volume && result?.gap != SplitGap.pulse)
            note(
              de
                  ? '${r.estimate.matches} von ${r.pairs} Paaren der gleichen Sportart passen. Verglichen werden Puls, Dauer und Volumen je Übung aus den 30 Vortagen.'
                  : '${r.estimate.matches} of ${r.pairs} pairs in the same sport match on heart rate, duration and volume per exercise over the previous 30 days.',
            ),
          if (r.estimate.error case final error?)
            note(
              de
                  ? 'Rückblick · Ø ${NumberFormat("0.#", locale).format(error)} Prozentpunkte Abweichung, jeweils ein Paar zum Prüfen ausgelassen.'
                  : 'Retrospective · ${NumberFormat("0.#", locale).format(error)} percentage points mean absolute error, holding out each pair in turn.',
            ),
        ],
      ],
    );
  }
}
