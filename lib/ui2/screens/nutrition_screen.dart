// Nutrition.
//
// Three things this screen refuses to do, and they shape everything else:
//
//   1. It never shows a total it cannot stand behind. A day where any occasion
//      has no energy attached is a FLOOR, labelled "at least", and it is
//      excluded from every average on the Week tab.
//   2. Partial days are detected, not declared. There is no "I logged
//      everything" checkbox, because nobody ticks it and every average then
//      quietly rots.
//   3. Daily is the detail view. The seven-day rolling average is the hero —
//      one day of intake is noise, seven is a habit.
//
// Water is NOT re-invented here: it is the existing `water_ml` journal field
// (`lib/data/journal_fields.dart`), read and written through the repo.

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../data/day_label.dart';
import '../../l10n/date_text.dart' show localizedDate;
import '../../data/db.dart';
import '../../data/nutrition_store.dart';
import '../../data/yesterday_meal.dart';
import '../../models/metric.dart';
import '../../data/journal_fields.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import '../profile/profile.dart' show ProfileAvatar;
import '../onboarding/profile_setup.dart' show formatDay;
import 'journal_compose.dart' show JournalCompose, OsTextField;
import 'food_portions.dart';
import 'log_food.dart';
import 'growth_nutrition.dart';
import 'growth_food_data.dart';
import 'health_comparison.dart';
import 'studio_calendar.dart';
import 'nutrition_macros.dart';
import 'nutrition_overview.dart';
import 'nutrition_supplements.dart';

class NutritionScreen extends StatefulWidget {
  /// Pushed from the Activity tab rather than shown as a tab: a page with a
  /// back arrow. Nutrition is a section of Activity now; the band measures
  /// nothing about food, so it no longer holds a tab of its own.
  final bool page;
  final bool openGoals;
  const NutritionScreen({super.key, this.page = false, this.openGoals = false});

  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> with RevisionReload {
  late int _tab = widget.openGoals ? 2 : 0;
  static List<String> _tabs(BuildContext c) {
    final l = AppLocalizations.of(c);
    return [
      l?.nutritionTabToday ?? 'Today',
      l?.nutritionTabWeek ?? 'Week',
      l?.nutritionTabGoals ?? 'Goals',
    ];
  }

  /// Read on every use, never captured once: the shell keeps this tab alive in
  /// its IndexedStack, so a field initialiser would still be yesterday after
  /// midnight and an occasion logged at 00:05 would land on the wrong day.
  String get _date => todayLabel();
  NutritionWindow? _week;
  Metric? _burned;
  GrowthNutrition? _growth;
  EnergyReview? _energyReview;
  bool get _auto => _profile['growth_goals'] == true;
  bool _savingGrowth = false;

  /// Whole-day total burn per local day label, for the weekly balance. Kept
  /// apart from [_burned], which is today's running total and only fits the
  /// per-day card.
  Map<String, double> _burnedByDate = const {};
  Map<String, double> _wornMinByDate = const {};
  double? _waterMl;

  /// The day [_waterMl] was read for. Past midnight on a tab nobody reloaded
  /// it is still yesterday's, and a full yesterday disabled today's + button.
  String? _waterDate;
  bool _loading = true;
  bool _failed = false;

  /// Typed targets live alongside step_goal in the local profile.
  Map<String, dynamic> _profile = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Burned calories and water come from the derived store and the journal,
  /// both of which are written from elsewhere in the app — an import, a derive
  /// after a sync, water logged on Wellness. This tab is never disposed, so
  /// without this it showed launch-time figures all day.
  @override
  void reload() => _load();

  Future<void> _load() async {
    final t = beginRead(#nutrition);
    final app = context.read<AppState>();
    try {
      final profile = {...?app.user};
      final now = DateTime.now();
      final food = await loadGrowthFood(profile, now, reviewEnergy: true);
      Metric? burned;
      double? water;
      final date = dayLabelOf(now);
      final repo = app.repo;
      if (repo != null) {
        final today = await repo.getToday();
        final daily = today['daily'];
        if (daily is Map) burned = Metric.parse(daily['calories_total']);
        water = (await repo.getJournalMetrics(date))['water_ml']?.value;
      }
      if (!stillNewest(#nutrition, t)) return;
      setState(() {
        _week = food.week;
        _burned = burned?.isEmpty == false ? burned : null;
        _burnedByDate = food.burned;
        _wornMinByDate = food.worn;
        _waterMl = water;
        _waterDate = date;
        _profile = profile;
        _growth = food.targets;
        _energyReview = food.review;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // A locked or busy database used to leave the tab on a spinner forever.
      if (stillNewest(#nutrition, t)) {
        setState(() => (_loading = false, _failed = true));
      }
    }
  }

  NutritionDay? get _today {
    final w = _week;
    if (w == null) return null;
    for (final d in w.days) {
      if (d.date == _date) return d;
    }
    return null;
  }

  Future<void> _logFood({String meal = 'snack', FoodStart? start}) async {
    final ok = await LogFoodSheet.show(
      context,
      date: _date,
      meal: meal,
      start: start,
    );
    if (ok == true) await _load();
  }

  /// The journal owns the daily limit. Nutrition can use a custom glass.
  static JournalFieldSpec get _waterSpec => kJournalFieldsByKey['water_ml']!;

  double get _glass => glassSize(_profile['water_glass_ml']);

  Future<void> _editOverview() async {
    final app = context.read<AppState>();
    final saved = await showHealthSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          NutritionSettings(profile: _profile, onSave: app.updateProfile),
    );
    if (mounted && saved == true) await _load();
  }

  /// Step the day's water up or down, in place.
  ///
  /// This row used to be add-only: every tap wrote `+250 ml` and nothing on the
  /// screen could take one back. Same ladder as the journal's own stepper — a
  /// step down off the last glass lands on a logged ZERO ("none today"), and a
  /// step down from zero clears the field, because absence and zero are
  /// different answers.
  /// One write at a time. `_stepWater` reads the day, then awaits, then writes
  /// it back — and `postJournalMetrics` replaces the whole day — so two taps
  /// during that await both read the same map and the second write silently
  /// eats the first tap. Same guard the wellness screen already uses for its
  /// journal fields.
  bool _writingWater = false;

  Future<void> _stepWater(int dir) async {
    final repo = context.read<AppState>().repo;
    if (repo == null || _writingWater) return;
    _writingWater = true;
    try {
      // Inside the try, not before it: the READ can throw too, and with the
      // guard already set that left both buttons dead until the screen was
      // rebuilt — the flag outliving the operation it was protecting.
      //
      // Step from what is stored for today, not from `_waterMl`: that is the
      // last load's figure, and on a tab left open past midnight it is still
      // yesterday's total, so the first tap wrote yesterday + 250 ml to today.
      //
      // Drop the key rather than omitting it from a spread: `putJournalMetrics`
      // clears the day and re-inserts what it is handed, so leaving `water_ml`
      // out is what "no answer today" looks like on disk — and spreading the
      // old map back in is exactly what made this un-clearable.
      final date = _date;
      final spec = _waterSpec;
      final step = _glass;
      double? next;
      await repo.editJournalMetrics(date, (fields) {
        final v = fields.remove('water_ml')?.value;
        if (dir > 0) {
          next = ((v ?? 0) + step).clamp(0, spec.max).toDouble();
        } else {
          final down = (v ?? 0) - step;
          next = down <= 0 ? (v == null || v == 0 ? null : 0.0) : down;
        }
        final n = next;
        if (n != null) fields['water_ml'] = JournalMetricValue(n);
      });
      if (mounted) {
        setState(() {
          _waterMl = next;
          _waterDate = date;
        });
      }
      await _load();
    } finally {
      // Cleared unconditionally; the setState is only for the repaint. Gating
      // the assignment on `mounted` would strand it again on the path where
      // the screen goes away mid-write.
      _writingWater = false;
      if (mounted) setState(() {});
    }
  }

  /// Edit an entry — amount, meal, time — or remove it from the same sheet.
  Future<void> _editFood(FoodEntry e, {bool energyOnly = false}) async {
    final ok = await LogFoodSheet.show(
      context,
      entry: e,
      energyOnly: energyOnly,
    );
    if (ok == true) await _load();
  }

  Future<void> _correctEntries(
    List<FoodEntry> entries, {
    bool energyOnly = false,
  }) async {
    if (entries.length == 1) {
      return _editFood(entries.single, energyOnly: energyOnly);
    }
    final entry = await showHealthSheet<FoodEntry>(
      context: context,
      builder: (s) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(S.x4),
          children: [
            Text(
              energyOnly
                  ? AppLocalizations.of(s)?.nutritionAddMissingCalories ??
                        'Add missing calories'
                  : AppLocalizations.of(s)?.nutritionAddNumbersFix ??
                        'Add the numbers to an occasion',
              style: F.head,
            ),
            for (final e in entries)
              ListTile(
                title: Text(e.label),
                subtitle: Text(
                  [
                    if (e.date != _date)
                      _dayShort(e.date, AppLocalizations.of(s)),
                    _mealLabel(s, e.meal),
                    if (e.atTs case final ts?)
                      TimeOfDay.fromDateTime(
                        DateTime.fromMillisecondsSinceEpoch(ts * 1000),
                      ).format(s),
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Navigator.pop(s, e),
              ),
          ],
        ),
      ),
    );
    if (entry != null && mounted) {
      await _editFood(entry, energyOnly: energyOnly);
    }
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final hasLogAction = _tab != 0 || _loading || _failed;
    final logFood = hasLogAction
        ? toolbarButton(
            c,
            symbol: 'plus',
            label: l?.nutritionLogFood ?? 'Log food',
            onTap: _logFood,
            fallback: healthIcon(
              LucideIcons.circlePlus,
              size: 22,
              color: P.of(c).on(C.domFood),
            ),
          )
        : widget.page
        ? const SizedBox.shrink()
        : const ProfileAvatar(accent: C.domFood);
    final children = <Widget>[
      if (!_loading && !_failed && _tab == 0 && _week != null)
        calendarHeader(_calendar(c, _week!)),
      SubTabs(
        _tabs(c),
        _tab,
        (i) => setState(() => _tab = i),
        color: C.domFood,
      ),
      const SizedBox(height: S.x2),
      if (_loading)
        const Center(child: CircularProgressIndicator.adaptive())
      else if (_failed)
        StatusCard(
          l?.wellnessLoadFailedTitle ?? 'This could not be read',
          l?.wellnessLoadFailedBody ??
              'Reading your stored data failed. Nothing was deleted — this '
                  'is a read that went wrong, not missing data.',
          fix: l?.homeTryAgain ?? 'Try again',
          icon: LucideIcons.databaseZap,
          onFix: () {
            setState(() => (_loading = true, _failed = false));
            _load();
          },
        )
      else
        [_todayTab, _weekTab, _goalsTab][_tab](c),
    ];
    if (!widget.page) {
      final tools =
          !hasLogAction && MediaQuery.sizeOf(c).width >= 350 && !bigText(c);
      final de = Localizations.localeOf(c).languageCode == 'de';
      return healthPage(
        c,
        l?.nutritionTitle ?? 'Nutrition',
        accent: C.domFood,
        actionWidth: tools ? 144 : 52,
        trailing: !tools
            ? logFood
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (Theme.of(c).platform == TargetPlatform.iOS)
                    Pressable(
                      key: const ValueKey('nutrition-camera'),
                      semanticLabel: de
                          ? 'Foto oder Etikett'
                          : 'Photo or label',
                      onTap: () => _logFood(start: FoodStart.camera),
                      child: HealthIcon(
                        LucideIcons.camera,
                        size: 22,
                        color: P.of(c).ink,
                      ),
                    ),
                  Pressable(
                    key: const ValueKey('nutrition-dictate'),
                    semanticLabel: de
                        ? 'Per Tastatur diktieren'
                        : 'Dictate with keyboard',
                    onTap: () => _logFood(start: FoodStart.dictate),
                    child: HealthIcon(
                      LucideIcons.mic,
                      size: 22,
                      color: P.of(c).ink,
                    ),
                  ),
                  logFood,
                ],
              ),
        children: children,
      );
    }
    return appleSubPage(
      c,
      l?.nutritionTitle ?? 'Nutrition',
      children,
      accent: C.domFood,
      trailing: logFood,
    );
  }

  // ── TODAY ────────────────────────────────────────────────────────────────

  bool _repeating = false;

  Future<void> _repeatYesterday(List<FoodEntry> entries) async {
    if (_repeating) return;
    setState(() => _repeating = true);
    try {
      final confirmed = await showHealthSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        sheetAnimationStyle: sheetMotion(context),
        builder: (_) => _MealPreview(entries),
      );
      if (confirmed != true || !mounted) return;
      final de = Localizations.localeOf(context).languageCode == 'de';
      final messenger = ScaffoldMessenger.of(context);
      try {
        final added = await addYesterdayMeal(await LocalDb.instance, entries);
        if (!mounted) return;
        if (!added) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                de
                    ? 'Tag oder Mahlzeit geändert. Bitte prüfe die Vorschau erneut.'
                    : 'Day or meal changed. Please review the meal again.',
              ),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                de
                    ? 'Mahlzeit nicht gespeichert. Bitte versuche es erneut.'
                    : 'Meal not saved. Please try again.',
              ),
            ),
          );
        }
        return;
      }
      await _load();
    } finally {
      _repeating = false;
      if (mounted) setState(() {});
    }
  }

  Widget _repeatButton(BuildContext c, List<FoodEntry> entries) {
    final de = Localizations.localeOf(c).languageCode == 'de';
    final label = de ? 'Von gestern übernehmen' : 'Copy from yesterday';
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size(S.tap, S.tap),
          foregroundColor: P.of(c).on(C.domFood),
        ),
        onPressed: _repeating ? null : () => _repeatYesterday(entries),
        icon: const HealthIcon(LucideIcons.history, size: 18),
        label: Text(
          label,
          semanticsLabel: '${_mealLabel(c, entries.first.meal)} · $label',
        ),
      ),
    );
  }

  /// One meal slot, MCI-style: always shown, its total and a "+" on the
  /// header row, the logged items underneath.
  Widget _mealBlock(BuildContext c, String meal, List<FoodEntry> entries) {
    final l = AppLocalizations.of(c);
    // A bare occasion ("had breakfast", no details) is the meal itself: one
    // editable row with its own add action, not the meal's name twice.
    if (entries.length == 1 && entries.single.label == foodMealLabel(c, meal)) {
      final row = FoodRow(
        entry: entries.single,
        trailing: LucideIcons.pencil,
        actionLabel: l?.nutritionEditAction ?? 'Edit',
        onTap: () => _editFood(entries.single),
      );
      final add = TextButton.icon(
        style: TextButton.styleFrom(minimumSize: const Size(S.tap, S.tap)),
        onPressed: () => _logFood(meal: meal),
        icon: const HealthIcon(LucideIcons.plus, size: 20),
        label: Text(
          l?.nutritionAddAction ?? 'Add',
          semanticsLabel:
              '${l?.nutritionLogFood ?? 'Log food'} · ${foodMealLabel(c, meal)}',
        ),
      );
      return bigText(c)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [row, add],
            )
          : Row(
              children: [
                Expanded(child: row),
                add,
              ],
            );
    }
    return Column(
      children: [
        MealRow(
          meal: meal,
          entries: entries,
          onHistory: () => _logFood(meal: meal, start: FoodStart.search),
          onTap: () => _logFood(meal: meal),
        ),
        for (final entry in entries)
          FoodRow(
            entry: entry,
            trailing: LucideIcons.pencil,
            actionLabel: l?.nutritionEditAction ?? 'Edit',
            onTap: () => _editFood(entry),
          ),
      ],
    );
  }

  // Older dates are read-only. Read the selected day on demand rather
  // than loading every meal just to display the calendar.
  Widget _calendar(BuildContext c, NutritionWindow week) {
    final days = {for (final d in week.days) d.date: d};
    final now = DateTime.now();
    return Padding(padding: const EdgeInsets.only(bottom: S.x1), child: studioCalendar(
      selected: now, last: now,
      dayKey: (date) => ValueKey('food-date-${dayLabelOf(date)}'),
      meals: true,
      onDay: (date) async {
        final id = dayLabelOf(date);
        if (id == _date) {
          await _load();
          return;
        }
        try {
          final d = days[id] ?? rollupDay(id,
            await NutritionDb.entriesForDay(await LocalDb.instance, id), today: _date);
          if (c.mounted) await _pastDay(c, d, date);
        } catch (_) {
          if (c.mounted) {
            ScaffoldMessenger.of(c).showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(c)?.wellnessLoadFailedTitle ?? 'This could not be read')));
          }
        }
      },
    ));
  }

  Future<void> _pastDay(BuildContext c, NutritionDay day, DateTime date) async {
    await showHealthSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        final p = P.of(sheet);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  MaterialLocalizations.of(sheet).formatFullDate(date),
                  style: F.head.copyWith(color: p.ink),
                ),
                const SizedBox(height: S.x3),
                CalorieSummaryCard(day: day),
                for (final m in kMeals)
                  if (day.mealEntries(m).isNotEmpty)
                    Section(
                      _mealLabel(sheet, m),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry in day.mealEntries(m))
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: S.x2,
                              ),
                              child: Text(
                                entry.label,
                                style: F.body.copyWith(color: p.ink),
                              ),
                            ),
                        ],
                      ),
                    ),
                const SizedBox(height: S.x4),
                BigButton(
                  MaterialLocalizations.of(sheet).closeButtonLabel,
                  onTap: () => Navigator.of(sheet).pop(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _todayTab(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final day = _today;
    final de = Localizations.localeOf(c).languageCode == 'de';
    final w = _week;
    final hasJournal = c.select<AppState, bool>((a) => a.repo != null);
    final profile = MacroProfile.resolve(_profile['macro_profile'], {
      for (final k in [
        'kcal_target',
        'protein_target',
        'carbs_target',
        'fat_target',
      ])
        k: _target(k),
    });
    final plan = _auto
        ? (de ? 'Muskelaufbau' : 'Muscle growth')
        : profile == MacroProfile.custom
        ? null
        : profile.label(de);
    final missingEnergy = day == null
        ? const <FoodEntry>[]
        : day.entries.where((entry) => entry.kcal == null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: S.x2,
          runSpacing: S.x1,
          children: [
            Semantics(
              header: true,
              child: Text(
                (de ? 'Übersicht' : 'Overview').toUpperCase(),
                style: F.cap.copyWith(color: p.ink2),
              ),
            ),
            if (plan != null)
              Container(
                decoration: BoxDecoration(
                  color: p.wash(C.domFood),
                  borderRadius: R.rSm,
                  border: Border.all(color: p.on(C.domFood)),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: S.x2,
                  vertical: S.x1,
                ),
                child: Text(
                  plan.toUpperCase(),
                  style: F.over.copyWith(color: p.on(C.domFood)),
                ),
              ),
          ],
        ),
        const SizedBox(height: S.x2),
        CalorieSummaryCard(
          onGoals: () => setState(() => _tab = 2),
          day: day,
          kcalTarget: _target('kcal_target'),
          proteinTarget: _target('protein_target'),
          carbsTarget: _target('carbs_target'),
          fatTarget: _target('fat_target'),
          burned: _burned,
          onAdd: _logFood,
        ),
        if (missingEnergy.isNotEmpty) ...[
          const SizedBox(height: S.x3),
          LinkRow(
            l?.nutritionAddMissingCalories ?? 'Add missing calories',
            icon: LucideIcons.flame,
            color: C.orange,
            onTap: () => _correctEntries(missingEnergy, energyOnly: true),
          ),
        ],
        Section(
          l?.nutritionOccasionsSection ?? 'Meals',
          Surface(
            elevation: 0,
            pad: const EdgeInsets.symmetric(horizontal: S.x4),
            child: Column(
              children: [
                for (final (i, m) in kMeals.indexed) ...[
                  if (i > 0) Divider(color: p.line, height: 1, indent: 56),
                  _mealBlock(c, m, day?.mealEntries(m) ?? const []),
                  if (w != null)
                    if (yesterdayMeal(w, _date, m) case final entries
                        when entries.isNotEmpty)
                      _repeatButton(c, entries),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: S.x5),
        Surface(
          onTap: () => Navigator.of(c).push(
            CupertinoPageRoute<void>(
              builder: (_) => const NutritionSupplements(),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          de ? 'Supplemente' : 'Supplements',
                          style: F.head.copyWith(color: p.ink),
                        ),
                        const SizedBox(height: S.x1),
                        Text(
                          de
                              ? 'Einnahme eintragen oder Liste bearbeiten'
                              : 'Log a dose or edit your list',
                          style: F.cap.copyWith(color: p.ink2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: S.x2),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      const StudioIllustration(StudioArt.supplements, size: 76),
                      HealthIcon(
                        LucideIcons.pill,
                        size: 18,
                        color: p.on(C.domFood),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: S.x2),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: S.x3,
                  vertical: S.x2,
                ),
                decoration: BoxDecoration(
                  color: p.inset,
                  borderRadius: R.rPill,
                  border: Border.all(color: p.cardEdge),
                ),
                child: Text(
                  de ? 'Supplemente verwalten' : 'Manage supplements',
                  textAlign: TextAlign.center,
                  style: F.subhead.copyWith(color: p.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: S.x5),
        Builder(
          builder: (bc) {
            final live =
                bc.select<AppState, bool>((a) => a.repo != null) &&
                !_writingWater;
            final ml = _waterDate == _date ? _waterMl : null;
            return _WaterRow(
              ml: ml,
              step: _glass,
              onGlass: _editOverview,
              target: _target('water_target_ml'),
              onDown: (!live || ml == null) ? null : () => _stepWater(-1),
              onUp: (!live || (ml ?? 0) >= _waterSpec.max)
                  ? null
                  : () => _stepWater(1),
            );
          },
        ),
        const SizedBox(height: S.x5),
        LayoutBuilder(
          builder: (_, box) {
            final paired = hasJournal && !bigText(c) && box.maxWidth >= 310;
            Widget shortcut(IconData icon, String label, VoidCallback open) =>
                SizedBox(
                  width: paired ? (box.maxWidth - S.x2) / 2 : box.maxWidth,
                  child: Surface(
                    onTap: open,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HealthIcon(icon, size: 26, color: p.ink),
                        const SizedBox(height: S.x6),
                        Text(label, style: F.subhead.copyWith(color: p.ink)),
                      ],
                    ),
                  ),
                );
            return Wrap(
              spacing: S.x2,
              runSpacing: S.x2,
              children: [
                shortcut(
                  LucideIcons.bookOpen,
                  de ? 'Suche & Rezepte' : 'Search & recipes',
                  () => _logFood(start: FoodStart.search),
                ),
                if (hasJournal)
                  shortcut(
                    LucideIcons.scale,
                    de ? 'Gewicht im Journal' : 'Weight in journal',
                    () async {
                      final date = _date;
                      await Navigator.of(c).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => JournalCompose(
                            date: date,
                            initialField: 'weight_kg',
                          ),
                        ),
                      );
                      if (mounted) await _load();
                    },
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: S.x5),
        NutrientOverview(
          entries: day?.entries ?? const [],
          selected: ExtraNutrient.selected(_profile['nutrition_nutrients']),
          onEdit: _editOverview,
        ),
        if (w != null && w.daysLogged > 0 && w.daysExcluded > 0) ...[
          const SizedBox(height: S.x4),
          Observation(
            l?.nutritionDaysNotCounted(w.daysExcluded, w.span) ??
                '${w.daysExcluded} of the last ${w.span} days could not be '
                    'counted',
            l?.nutritionDayCountsRule ??
                'A day counts once every occasion carries an energy figure '
                    'and the log reaches the evening.',
          ),
        ],
      ],
    );
  }

  // ── WEEK ─────────────────────────────────────────────────────────────────

  Widget _weekTab(BuildContext c) {
    final l = AppLocalizations.of(c);
    final w = _week;
    if (w == null) return const SizedBox.shrink();
    final de = Localizations.localeOf(c).languageCode == 'de';
    final compare = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        shortcutPair(
          c,
          actionShortcut(
            c,
            LucideIcons.flame,
            de ? 'Aufnahme & Verbrauch' : 'Intake & expenditure',
            () => showHealthComparison(
              c,
              preset: (CompareMeasure.intake, CompareMeasure.energy),
            ),
          ),
          actionShortcut(
            c,
            LucideIcons.dumbbell,
            de ? 'Eiweiß & Belastung' : 'Protein & strain',
            () => showHealthComparison(
              c,
              preset: (CompareMeasure.protein, CompareMeasure.strain),
            ),
          ),
        ),
        const SizedBox(height: S.x2),
        LinkRow(
          de ? 'Gewicht & Energieaufnahme' : 'Weight & energy intake',
          icon: LucideIcons.scale,
          onTap: () => showHealthComparison(
            c,
            preset: (CompareMeasure.weight, CompareMeasure.intake),
          ),
        ),
      ],
    );
    if (w.daysLogged == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatusCard(
            l?.nutritionNothingLoggedYet ?? 'Nothing logged yet',
            l?.nutritionDayCountsRule ??
                'A day counts once every occasion carries an energy figure and the log reaches the evening.',
            icon: LucideIcons.utensils,
          ),
          const SizedBox(height: S.x3),
          compare,
        ],
      );
    }
    final counted = w.counted.length;
    final balance = weeklyEnergyBalance(w, _burnedByDate, _wornMinByDate);
    // PARTIAL, not "excluded": today is excluded from the averages too, and it
    // is not partial — a day cannot be judged incomplete while it is still
    // happening (see `DayLogState.inProgress`).
    final partial = _partialDays(w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Surface(
          child: Consistency(
            w.daysLogged,
            w.span,
            partial == 0
                ? (l?.nutritionDaysLoggedLabel ?? 'Days with something logged')
                : (l?.nutritionPartialExcluded(partial) ??
                      '$partial logged but partial, so excluded from '
                          'every average below'),
            C.domFood,
          ),
        ),
        const SizedBox(height: S.x3),
        compare,
        Section(
          l?.nutritionEnergyByDay ?? 'Energy, day by day',
          _weekChart(c, w),
        ),
        Section(
          l?.nutritionSevenDayAvg ?? 'Seven-day average',
          counted == 0
              ? StatusCard(
                  l?.nutritionNoCompleteDayTitle ??
                      'No complete day to average yet',
                  l?.nutritionNoCompleteDayBody ?? 'You have none.',
                  icon: LucideIcons.chartNoAxesColumn,
                )
              : Surface(
                  child: Column(
                    children: [
                      _Mean(
                        l?.nutritionLabelEnergy ?? 'Energy',
                        w.meanKcal,
                        'kcal',
                        C.domFood,
                      ),
                      _Mean(
                        l?.nutritionLabelProtein ?? 'Protein',
                        w.meanProtein,
                        'g',
                        C.red,
                      ),
                      _Mean(
                        l?.nutritionLabelCarbs ?? 'Carbs',
                        w.meanCarbs,
                        'g',
                        C.orange,
                      ),
                      _Mean(
                        l?.nutritionLabelFat ?? 'Fat',
                        w.meanFat,
                        'g',
                        C.yellow,
                      ),
                      _Mean(
                        l?.nutritionLabelFibre ?? 'Fibre',
                        w.meanFibre,
                        'g',
                        C.green,
                      ),
                    ],
                  ),
                ),
        ),
        if (balance != null)
          Section(
            l?.nutritionEnergyBalance ?? 'Energy balance',
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InlineMetrics([
                    (
                      l?.nutritionLabelEaten ?? 'EATEN',
                      '${_number(c, balance.eaten.round())} kcal',
                      C.domFood,
                    ),
                    (
                      l?.nutritionEstimatedExpenditure ??
                          'Estimated expenditure',
                      '${_number(c, balance.burned.round())} kcal',
                      C.purple,
                    ),
                    (
                      l?.nutritionEstimatedBalance ?? 'Estimated balance',
                      '${_number(c, balance.balance.round())} kcal',
                      C.teal,
                    ),
                  ]),
                  const SizedBox(height: S.x3),
                  Text(
                    l?.nutritionEatenMeanNote(balance.days) ??
                        'Eaten and burned are both means over the same '
                            '${balance.days} complete days.',
                    style: F.cap.copyWith(color: P.of(c).ink3, height: 1.45),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Logged days that are genuinely partial. Today is deliberately not one of
  /// them — it is unfinished, not incomplete.
  static int _partialDays(NutritionWindow w) =>
      w.days.where((d) => d.state == DayLogState.partial).length;

  /// Seven bars of logged energy, today highlighted. A day with nothing logged
  /// draws no bar rather than a zero — zero kcal is a claim, and an unlogged
  /// day is an absence. A PARTIAL day still draws, because its total is a real
  /// floor; the footnote says it is one and that the mean below excluded it.
  Widget _weekChart(BuildContext c, NutritionWindow w) {
    final l = AppLocalizations.of(c);
    // `?? 0.0` here was the whole absence-versus-zero bug in one operator: an
    // unlogged day became a real zero, and `Bars`' 2 pt visibility floor drew
    // it as a measured day with almost nothing in it. Null is a hole.
    final vals = [for (final d in w.days) d.kcal.value?.toDouble()];
    final real = vals.whereType<double>().where((v) => v > 0).toList();
    final drawn = real.length;
    final axis = drawn == 0 ? null : AxisSpec.of(real, floor: 0);
    return Surface(
      child: ChartFrame(
        title: l?.nutritionEnergyLoggedTitle ?? 'Energy logged',
        unit: 'kcal',
        height: 120,
        yAxis: axis,
        // The window is built oldest-first ending today, so these labels are
        // the range actually drawn rather than a hardcoded guess.
        xLabels: drawn == 0
            ? const []
            : [
                _dayShort(w.days.first.date, l),
                l?.nutritionTabToday ?? 'Today',
              ],
        footnote: _partialDays(w) == 0
            ? null
            : l?.nutritionPartialFootnote(_partialDays(w)) ??
                  '${_partialDays(w)} partial, left out of the averages below.',
        // The bars are ENERGY. A week of one-tap occasions is a fully logged
        // week with no energy in it, and "Nothing logged yet" called the user
        // a liar directly under a card counting those same days.
        empty: axis == null
            ? NoData(
                message: w.daysLogged == 0
                    ? (l?.nutritionNothingLoggedYet ?? 'Nothing logged yet')
                    : (l?.nutritionNoEnergyFiguresYet ??
                          'No energy figures yet'),
              )
            : null,
        series: vals,
        child: axis == null
            ? const SizedBox.shrink()
            : CustomPaint(
                size: Size.infinite,
                painter: Bars(
                  vals,
                  C.domFood,
                  highlight: vals.length - 1,
                  t: animate(c, 1),
                  axis: axis,
                ),
              ),
      ),
    );
  }

  // ── GOALS ────────────────────────────────────────────────────────────────

  static List<(String, String, String, Color)> _goalSpecs(BuildContext c) {
    final l = AppLocalizations.of(c);
    final de = Localizations.localeOf(c).languageCode == 'de';
    return [
      (
        'kcal_target',
        l?.nutritionDailyEnergy ?? 'Daily energy',
        'kcal',
        C.domFood,
      ),
      (
        'protein_target',
        l?.nutritionDailyProtein ?? 'Daily protein',
        'g',
        C.red,
      ),
      (
        'carbs_target',
        de ? 'Kohlenhydrate pro Tag' : 'Daily carbs',
        'g',
        C.blue,
      ),
      ('fat_target', de ? 'Fett pro Tag' : 'Daily fat', 'g', C.yellow),
      ('water_target_ml', de ? 'Wasser pro Tag' : 'Daily water', 'ml', C.blue),
    ];
  }

  double? _target(String key) => nutritionTarget(_profile, _growth, key);

  Future<void> _saveGrowth(Map<String, dynamic> fields) async {
    if (_savingGrowth) return;
    setState(() => _savingGrowth = true);
    try {
      await context.read<AppState>().updateProfile(fields);
      if (mounted) await _load();
    } finally {
      if (mounted) setState(() => _savingGrowth = false);
    }
  }

  Widget _growthGoals(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final g = _growth;
    final targets = [
      if (g?.kcal case final kcal?) '${_number(c, kcal)} kcal',
      if (g?.protein case final grams?)
        '${l?.logFoodProteinLabel ?? 'Protein'} ${_number(c, grams)} g',
    ];
    final otherMacros = [
      if (g?.fat case final grams?)
        '${l?.growthFat ?? 'Fat'} ${_number(c, grams)} g',
      if (g?.carbs case final grams?)
        '${l?.growthCarbs ?? 'Carbs'} ${_number(c, grams)} g',
    ];
    final basis = switch (g?.basis) {
      EnergyBasis.foodTrend =>
        l?.growthTrendBasis ?? 'Based on three weeks of food logs and weight.',
      EnergyBasis.whoop =>
        l?.growthWhoopEnergy ??
            'WHOOP export: median daily expenditure over recent weeks plus 5%.',
      EnergyBasis.band =>
        l?.growthBandBasis ?? 'Recent full wear days plus 5%.',
      EnergyBasis.profile =>
        l?.growthProfileBasis ?? 'Profile and activity estimate plus 5%.',
      _ =>
        l?.growthMissingBasis ??
            'Complete your adult profile and select daily activity.',
    };
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l?.growthAutoFood ?? 'Muscle growth targets'),
            value: _auto,
            onChanged: _savingGrowth
                ? null
                : (v) => _saveGrowth({'growth_goals': v}),
          ),
          if (_auto) ...[
            if (targets.isNotEmpty)
              Text(targets.join(' · '), style: F.head.copyWith(color: p.ink)),
            if (g?.kcal == null)
              Text(basis, style: F.body.copyWith(color: p.ink2)),
            TextButton(
              onPressed: _savingGrowth ? null : _editTargets,
              child: Text(l?.nutritionAdjustManually ?? 'Adjust manually'),
            ),
            TextButton(
              onPressed: _savingGrowth
                  ? null
                  : () => _editTargets(waterOnly: true),
              child: Text(
                Localizations.localeOf(c).languageCode == 'de'
                    ? 'Wasserziel bearbeiten'
                    : 'Edit water goal',
              ),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                l?.nutritionCalculationDetails ??
                    'How these targets are calculated',
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l?.growthActivity ?? 'Typical daily activity',
                  style: F.head.copyWith(color: p.ink),
                ),
                Wrap(
                  spacing: S.x2,
                  children: [
                    for (final (factor, label) in [
                      (1.35, l?.growthLow ?? 'Low'),
                      (1.55, l?.growthMedium ?? 'Moderate'),
                      (1.75, l?.growthHigh ?? 'High'),
                    ])
                      HealthChoice(
                        label: Text(label),
                        selected: _profile['growth_activity'] == factor,
                        onSelected: _savingGrowth
                            ? null
                            : (_) => _saveGrowth({'growth_activity': factor}),
                      ),
                  ],
                ),
                if (otherMacros.isNotEmpty)
                  Text(
                    otherMacros.join(' · '),
                    style: F.body.copyWith(color: p.ink),
                  ),
                if (g?.kcal != null)
                  Text(basis, style: F.body.copyWith(color: p.ink2)),
                Text(
                  l?.growthFoodDetail ??
                      'Starting targets for adults. Log meals and body weight in your journal.',
                  style: F.body.copyWith(color: p.ink2),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The same gated mean the Week tab prints, so goal progress and the average
  /// can never disagree — including about how many days went into it.
  NutrientMean? _meanFor(String key) => switch (key) {
    'kcal_target' => _week?.meanKcal,
    'protein_target' => _week?.meanProtein,
    'carbs_target' => _week?.meanCarbs,
    'fat_target' => _week?.meanFat,
    _ => null,
  };

  Future<void> _editTargets({bool waterOnly = false}) async {
    final specs = _goalSpecs(
      context,
    ).where((g) => !waterOnly || g.$1 == 'water_target_ml').toList();
    final app = context.read<AppState>();
    final switching = _auto && !waterOnly;
    final saved = await showHealthSheet<bool>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: sheetMotion(context),
      builder: (_) => SystemControls(
        allowPlatformViews: false,
        child: _TargetEditor(
          specs: specs,
          initial: {for (final g in specs) g.$1: _target(g.$1)},
          switchingToManual: switching,
          profileName: switching ? null : _profile['macro_profile'],
          onSave: (values) => app.updateProfile({
            ...values,
            if (switching) 'growth_goals': false,
          }),
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Widget _goalsTab(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final specs = _goalSpecs(c);
    final set = [
      for (final g in specs)
        if (_target(g.$1) != null) g,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _growthGoals(c),
        if (_energyReview case final review? when _auto) ...[
          const SizedBox(height: S.x3),
          EnergyReviewCard(review),
        ],
        const SizedBox(height: S.x4),
        if (set.isEmpty && !_auto)
          StatusCard(
            l?.nutritionNoTargetsTitle ?? 'No targets set',
            l?.nutritionNoTargetsBody ?? 'A target here is one you type.',
            fix: l?.nutritionSetTargetFix ?? 'Set a target',
            icon: LucideIcons.target,
            onFix: _editTargets,
          )
        else if (set.isNotEmpty)
          Section(
            l?.nutritionYourTargetsSection ?? 'Your targets',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final g in set) ...[
                  _goalCard(c, g),
                  const SizedBox(height: S.x3),
                ],
              ],
            ),
            action: _auto ? null : l?.nutritionEditAction ?? 'Edit',
            onAction: _auto ? null : _editTargets,
          ),
        const SizedBox(height: S.x4),
        Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HealthIcon(LucideIcons.cpu, size: 16, color: p.ink),
                  const SizedBox(width: S.x2),
                  Expanded(
                    child: Text(
                      l?.nutritionBodySpentToday ??
                          'What your body spent today',
                      style: F.body.copyWith(
                        color: p.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: S.x4),
              MetricRow(
                LucideIcons.flame,
                C.purple,
                l?.nutritionEstimatedExpenditure ?? 'Estimated expenditure',
                _burned?.value == null
                    ? (l?.nutritionNotMeasured ?? 'Not measured')
                    : _number(c, _burned!.value!.round()),
                unit: _burned?.value == null ? '' : 'kcal',
                sub:
                    l?.nutritionExpenditureSub ??
                    'TODAY, FROM HEART RATE AND YOUR PROFILE',
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Food uses the Week tab's complete-day means. Water is today's separate
  /// journal reading and never participates in food completeness checks.
  Widget _goalCard(BuildContext c, (String, String, String, Color) g) {
    final l = AppLocalizations.of(c);
    final target = _target(g.$1)!;
    final goal = '${_number(c, target)} ${g.$3}';
    if (g.$1 == 'water_target_ml') {
      final ml = _waterDate == _date ? _waterMl : null;
      return GoalTrajectory(
        g.$2,
        ml == null ? '—' : '${_number(c, ml)} ml',
        goal,
        ml == null
            ? l?.nutritionNotLogged ?? 'Not logged'
            : l?.nutritionTabToday ?? 'Today',
        ml == null ? null : (ml / target).clamp(0, 1).toDouble(),
        g.$4,
        rateDown: null,
      );
    }
    final m = _meanFor(g.$1);
    final mean = m?.value;
    // A stable per-goal noun, not `g.$2`'s last word: the label is a full
    // localized phrase ("Énergie quotidienne" in French puts the adjective
    // AFTER the noun), so slicing it grabs "quotidienne", not "énergie".
    final (nutrient, pick) = switch (g.$1) {
      'kcal_target' => (
        l?.nutritionEnergyWord ?? 'energy',
        (FoodEntry e) => e.kcal,
      ),
      'protein_target' => (
        l?.nutritionProteinWord ?? 'protein',
        (FoodEntry e) => e.proteinG,
      ),
      'carbs_target' => (
        l?.nutritionLabelCarbs ?? 'carbs',
        (FoodEntry e) => e.carbsG,
      ),
      'fat_target' => (l?.nutritionLabelFat ?? 'fat', (FoodEntry e) => e.fatG),
      _ => throw ArgumentError.value(g.$1),
    };
    if (mean == null || target <= 0) {
      final missing = [
        for (final d in _week?.counted ?? const <NutritionDay>[])
          for (final e in d.entries)
            if (pick(e) == null) e,
      ];
      return StatusCard(
        _auto
            ? l?.nutritionNothingToMeasure(nutrient) ??
                  'Nothing to measure $nutrient against yet'
            : '${g.$2} · $goal',
        // Two different absences, and the difference matters: the day never
        // qualified, or it qualified on energy while this nutrient was only a
        // floor. Progress against a floor would read low every single day.
        // Three, actually — the third is a day that DID qualify while this
        // nutrient was never typed at all, and blaming that on day
        // completeness is a sentence the user can see is false.
        (m?.floorDays ?? 0) > 0
            ? (l?.nutritionFloorAverageBody(nutrient) ??
                  'Every complete day had an occasion logged without a '
                      '$nutrient figure, so the average would only be a lower '
                      'bound.')
            : (_week?.counted.length ?? 0) > 0
            ? (l?.nutritionCountedNoFigureBody(
                    _week!.counted.length,
                    _week!.span,
                    nutrient,
                  ) ??
                  '${_week!.counted.length} of the last ${_week!.span} days '
                      'counted, but none of them carried a $nutrient '
                      'figure.')
            : (l?.nutritionDayCountsRuleFull(_week?.span ?? 7) ??
                  'A day counts once every occasion carries a figure and '
                      'the log reaches the evening. None of the last '
                      '${_week?.span ?? 7} days has.'),
        fix: missing.isNotEmpty
            ? (l?.nutritionAddNumbersFix ?? 'Add the numbers to an occasion')
            : (l?.nutritionLogOccasionFix ?? 'Log an eating occasion'),
        icon: LucideIcons.target,
        onFix: missing.isNotEmpty ? () => _correctEntries(missing) : _logFood,
      );
    }
    // The nutrient's OWN denominator, not the window's count of complete days:
    // protein can be measured on fewer days than energy was.
    final days = m!.days;
    final diff = mean - target;
    final rate = diff.abs() < 1
        ? (l?.nutritionOnTarget ?? 'On target')
        : (diff > 0
              ? (l?.nutritionRateAbove(diff.abs().round(), g.$3) ??
                    '${diff.abs().round()} ${g.$3}/day above')
              : (l?.nutritionRateBelow(diff.abs().round(), g.$3) ??
                    '${diff.abs().round()} ${g.$3}/day below'));
    final meanNote =
        l?.nutritionMeanOfDays(days) ??
        'mean of $days complete day${days == 1 ? '' : 's'}';
    return GoalTrajectory(
      g.$2,
      '${_number(c, mean.round())} ${g.$3}',
      goal,
      '$rate · $meanNote',
      (mean / target).clamp(0, 1).toDouble(),
      g.$4,
      rateDown: null,
    );
  }
}

String _proteinAmount(BuildContext c, num grams, bool isFloor) {
  final prefix = isFloor
      ? (AppLocalizations.of(c)?.nutritionAtLeastPrefix ?? 'at least ')
      : '';
  return '$prefix${_number(c, isFloor ? grams.floor() : grams.round())} g';
}

/// Today's logged protein can be a lower bound when a meal has no amount.
Widget proteinGoalReading(
  BuildContext c, {
  required num grams,
  required num target,
  required bool isFloor,
}) {
  final p = P.of(c);
  final l = AppLocalizations.of(c);
  final goal = '${_number(c, target.round())} g';
  final left = (target - grams).ceil();
  final remaining = l?.nutritionProteinToGo(left) ?? '$left g to go';
  return RingReading(
    painter: MacroRing(grams / target, p.on(C.blue), p.track),
    title: l?.nutritionProteinToday ?? 'Protein today',
    value: _proteinAmount(c, grams, isFloor),
    reference: l?.supplementGoalValue(goal) ?? 'Goal $goal',
    detail: left > 0
        ? (isFloor ? '≤ $remaining' : remaining)
        : l?.nutritionTargetReached ?? 'Target reached',
  );
}

String _number(BuildContext c, num value) => NumberFormat.decimalPattern(
  Localizations.localeOf(c).toString(),
).format(value);

/// "Thu 4 Sep" from a `YYYY-MM-DD` day label, for an axis end-label.
String _dayShort(String ymd, [AppLocalizations? l]) {
  final d = DateTime.tryParse(ymd);
  return d == null ? ymd : formatDay(d, l);
}

// ── components ─────────────────────────────────────────────────────────────

class _MealPreview extends StatelessWidget {
  const _MealPreview(this.entries);
  final List<FoodEntry> entries;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    final l = AppLocalizations.of(context);
    final de = Localizations.localeOf(context).languageCode == 'de';
    final title = _mealLabel(context, entries.first.meal);
    final fmt = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    )..maximumFractionDigits = 8;
    String detail(FoodEntry entry) => [
      if (entry.quantity case final quantity?)
        '${fmt.format(quantity)} ${foodUnitLabel(entry.unit, quantity, de: de)}'
            .trim()
      else
        de ? 'Menge unbekannt' : 'Amount unknown',
      if (entry.kcal case final kcal?)
        '${fmt.format(kcal)} kcal'
      else
        '${l?.logFoodEnergyLabel ?? 'Energy'} —',
      for (final (label, amount) in [
        (l?.nutritionLabelProtein ?? 'Protein', entry.proteinG),
        (l?.nutritionLabelCarbs ?? 'Carbs', entry.carbsG),
        (l?.nutritionLabelFat ?? 'Fat', entry.fatG),
      ])
        amount == null ? '$label —' : '$label ${fmt.format(amount)} g',
    ].join(' · ');
    void finish(bool confirmed) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, confirmed);
      }
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(S.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$title · ${l?.logWorkoutYesterday ?? 'Yesterday'}',
                      style: F.head.copyWith(color: p.ink),
                    ),
                    const SizedBox(height: S.x2),
                    Text(
                      de
                          ? 'Diese Einträge kommen heute hinzu. Uhrzeit und Notizen bleiben leer.'
                          : 'These items will be added to today’s meal. Time and notes will stay blank.',
                      style: F.body.copyWith(color: p.ink2),
                    ),
                    for (final entry in entries)
                      FoodRow(entry: entry, detail: detail(entry)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: S.x3),
            BigButton(
              de ? 'Für heute hinzufügen' : 'Add to today',
              color: C.domFood,
              onTap: () => finish(true),
            ),
            TextButton(
              onPressed: () => finish(false),
              child: Text(l?.actionCancel ?? 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetEditor extends StatefulWidget {
  const _TargetEditor({
    required this.specs,
    required this.initial,
    required this.switchingToManual,
    required this.profileName,
    required this.onSave,
  });
  final List<(String, String, String, Color)> specs;
  final Map<String, double?> initial;
  final bool switchingToManual;
  final Object? profileName;
  final Future<void> Function(Map<String, dynamic>) onSave;

  @override
  State<_TargetEditor> createState() => _TargetEditorState();
}

class _TargetEditorState extends State<_TargetEditor> {
  late final fields = {
    for (final g in widget.specs)
      g.$1: TextEditingController(
        text:
            widget.initial[g.$1]?.toString().replaceFirst(
              RegExp(r'\.0$'),
              '',
            ) ??
            '',
      ),
  };
  late Object? _profileName = widget.profileName;
  late final _changes = Listenable.merge(fields.values.toList());

  MacroProfile get _selection => MacroProfile.resolve(_profileName, {
    for (final e in fields.entries) e.key: Typed.of(e.value.text).value,
  });

  Future<void> _chooseProfile() async {
    final energy = Typed.of(fields['kcal_target']!.text).value;
    final choice = await chooseMacroProfile(context, energy, _selection);
    if (!mounted || choice == null) return;
    final de = Localizations.localeOf(context).languageCode == 'de';
    setState(() {
      _profileName = choice.name;
      for (final e
          in (choice.preview(energy) ?? const <String, double>{}).entries) {
        fields[e.key]!.text = macroNumber(e.value, de);
      }
      error = null;
    });
  }

  Widget _profilePicker(BuildContext c) {
    final de = Localizations.localeOf(c).languageCode == 'de';
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final selection = _selection;
        final name = selection.label(de);
        final title = de ? 'Makroprofil' : 'Macro profile';
        double? positive(String key) {
          final value = Typed.of(fields[key]!.text).value;
          return value != null && value > 0 ? value : null;
        }

        final protein = positive('protein_target');
        final carbs = positive('carbs_target');
        final fat = positive('fat_target');
        final macroEnergy = protein != null && carbs != null && fat != null
            ? 4 * (protein + carbs) + 9 * fat
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinkRow(
              '$title · $name',
              icon: LucideIcons.chartPie,
              color: C.domFood,
              onTap: saving ? null : _chooseProfile,
            ),
            if (macroEnergy != null && macroEnergy.isFinite)
              Text(
                '${de ? "Aus Makros" : "From macros"} · ≈ ${_number(c, macroEnergy.round())} kcal',
                style: F.body.copyWith(color: P.of(c).ink),
              ),
            Text(
              de
                  ? 'Zielkalorien eingeben und Verteilung ansehen. Geänderte Werte gelten als benutzerdefiniert.'
                  : 'Enter a calorie target to preview a split. Edited values count as custom.',
              style: F.cap.copyWith(color: P.of(c).ink2),
            ),
          ],
        );
      },
    );
  }

  String? error;
  bool saving = false;
  final _errorKey = GlobalKey();

  void _showError(String message) {
    setState(() {
      error = message;
      saving = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _errorKey.currentContext;
      if (anchor != null) Scrollable.ensureVisible(anchor);
    });
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (saving) return;
    final l = AppLocalizations.of(context);
    final values = <String, double?>{};
    for (final g in widget.specs) {
      final number = Typed.of(fields[g.$1]!.text);
      if (number.bad) {
        _showError(
          l?.supplementUnreadableField(g.$2) ??
              '${g.$2} is not a number. Nothing was saved.',
        );
        return;
      }
      if (number.value case final value?
          when !value.isFinite ||
              value <= 0 ||
              (g.$1 == 'water_target_ml' &&
                  value > _NutritionScreenState._waterSpec.max)) {
        _showError(
          l?.profileImplausibleFields(g.$2) ?? 'Check ${g.$2}: out of range.',
        );
        return;
      }
      values[g.$1] = number.value;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSave({
        ...values,
        if (fields.containsKey('kcal_target')) 'macro_profile': _selection.name,
      });
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        _showError(
          l?.journalComposeSaveFailed ??
              'Could not save it — check storage and retry.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(S.x5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l?.nutritionYourTargetsSection ?? 'Your targets',
                      style: F.head.copyWith(color: P.of(context).ink),
                    ),
                  ),
                  if (!saving)
                    toolbarButton(
                      context,
                      label: l?.actionCancel ?? 'Cancel',
                      symbol: 'xmark',
                      onTap: () => Navigator.pop(context),
                      fallback: HealthIcon(
                        LucideIcons.x,
                        size: 20,
                        color: P.of(context).ink3,
                      ),
                    ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (widget.switchingToManual)
                        Text(
                          l?.nutritionManualSaveHint ??
                              'Saving switches to manual targets.',
                          style: F.cap.copyWith(color: P.of(context).ink2),
                        ),
                      for (final g in widget.specs) ...[
                        const SizedBox(height: S.x3),
                        OsTextField(
                          controller: fields[g.$1]!,
                          label: '${g.$2} (${g.$3})',
                          hint: switch (g.$1) {
                            'carbs_target' || 'fat_target' => 'Optional',
                            'water_target_ml' =>
                              'Optional · max. ${_number(context, _NutritionScreenState._waterSpec.max)} ml',
                            _ => l?.nutritionHintNone ?? 'No target',
                          },
                          keyboard: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        if (g.$1 == 'kcal_target') ...[
                          const SizedBox(height: S.x3),
                          _profilePicker(context),
                        ],
                      ],
                      if (error case final message?) ...[
                        const SizedBox(height: S.x2),
                        Semantics(
                          key: _errorKey,
                          liveRegion: true,
                          child: Text(
                            message,
                            style: F.cap.copyWith(
                              color: P.of(context).on(C.red),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: S.x4),
              BigButton(
                l?.actionSave ?? 'Save',
                color: C.domFood,
                onTap: saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today's energy, with its honesty state on the face of it. `at least` is not
/// a hedge — it is arithmetic: a total that summed past unknown values is a
/// lower bound and nothing more.
class DayEnergyCard extends StatelessWidget {
  const DayEnergyCard({
    super.key,
    required this.day,
    this.burned,
    this.onCorrectEnergy,
  });

  final NutritionDay day;
  final Metric? burned;
  final VoidCallback? onCorrectEnergy;

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final k = day.kcal;
    final expenditure = burned;
    final estimated = expenditure?.isEstimate ?? false;
    final balanceLabel = switch ((estimated, k.isFloor)) {
      (true, true) =>
        l?.nutritionEstimatedFloorBalance ?? 'Estimated minimum balance',
      (true, false) => l?.nutritionEstimatedBalance ?? 'Estimated balance',
      (false, true) => l?.nutritionLabelBalanceAtLeast ?? 'BALANCE AT LEAST',
      (false, false) => l?.nutritionLabelBalance ?? 'BALANCE',
    };
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SystemSymbol(
                'fork.knife',
                LucideIcons.utensils,
                color: p.on(C.domFood),
              ),
              const SizedBox(width: S.x2),
              Expanded(
                child: Text(
                  k.value == null
                      ? (l?.nutritionLoggedToday ?? 'LOGGED TODAY')
                      : (l?.nutritionEatenToday ?? 'EATEN TODAY'),
                  style: F.head.copyWith(color: p.on(C.domFood)),
                ),
              ),
              if (k.isFloor)
                Flexible(
                  child: Pill(l?.nutritionAtLeast ?? 'At least', C.yellow),
                ),
            ],
          ),
          const SizedBox(height: S.x2),
          // With no energy anywhere in the day, the occasion count IS the
          // measurement. A dash here would read as a failure to record when
          // the day was in fact recorded exactly as designed.
          // A Wrap rather than a Row with a Spacer: `2,310 kcal` beside the
          // occasion count overflowed by 168 px at 3.1x, which is a day's
          // energy pushed off the card for the people who chose that size.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: S.x1,
            runSpacing: S.x1,
            children: [
              Text(
                k.value == null
                    ? day.entries.length.toString()
                    : _number(
                        c,
                        k.isFloor ? k.value!.floor() : k.value!.round(),
                      ),
                style: F.n34.copyWith(color: p.ink),
              ),
              Text(
                k.value == null
                    ? (l?.nutritionOccasionsUnit(day.entries.length) ??
                          'occasion${day.entries.length == 1 ? '' : 's'}')
                    : 'kcal',
                style: F.cap.copyWith(color: p.ink3),
              ),
              if (k.value != null)
                Text(
                  '· ${l?.nutritionOccasionsCount(day.entries.length) ?? '${day.entries.length} occasion'
                          '${day.entries.length == 1 ? '' : 's'}'}',
                  style: F.cap.copyWith(color: p.ink2),
                ),
            ],
          ),
          if (k.unknown > 0) ...[
            const SizedBox(height: S.x2),
            if (k.isFloor)
              Text(
                l?.nutritionFloorBody(k.unknown, day.entries.length) ??
                    'Missing energy values: ${k.unknown} of ${day.entries.length} entries.',
                style: F.body.copyWith(color: p.ink2),
              ),
            if (onCorrectEnergy != null)
              TextButton(
                onPressed: onCorrectEnergy,
                child: Text(
                  l?.nutritionAddMissingCalories ?? 'Add missing calories',
                ),
              ),
          ],
          if (expenditure != null && !expenditure.isEmpty) ...[
            const SizedBox(height: S.x4),
            InlineMetrics(
              [
                (
                  estimated
                      ? l?.nutritionEstimatedExpenditure ??
                            'Estimated expenditure'
                      : l?.nutritionLabelBurned ?? 'BURNED',
                  '${_number(c, expenditure.value!.round())} kcal',
                  C.purple,
                ),
                if (k.value case final intake?)
                  (
                    balanceLabel,
                    '${_number(c, k.isFloor ? (intake - expenditure.value!).floor() : (intake - expenditure.value!).round())} kcal',
                    C.teal,
                  ),
              ],
              labelStyle: F.cap.copyWith(
                color: p.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (k.isFloor) ...[
              const SizedBox(height: S.x2),
              Text(
                l?.nutritionAddedEnergyEffect ??
                    'Added calories count toward both intake and balance.',
                style: F.cap.copyWith(color: p.ink2),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// One meal slot. An empty slot is an invitation, not a gap — the row never
/// implies you failed to log something you may simply not have eaten.
class MealRow extends StatelessWidget {
  const MealRow({
    super.key,
    required this.meal,
    required this.entries,
    this.onTap,
    this.onHistory,
  });

  final String meal;
  final List<FoodEntry> entries;
  final VoidCallback? onTap, onHistory;

  static const _icons = {
    'breakfast': LucideIcons.croissant,
    'lunch': LucideIcons.cookingPot,
    'dinner': LucideIcons.sandwich,
    'snack': LucideIcons.apple,
  };

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final known = [
      for (final e in entries)
        if (e.kcal != null) e.kcal!,
    ];
    final total = known.isEmpty ? null : known.reduce((a, b) => a + b);
    final anyUnknown = entries.any((e) => e.kcal == null);
    Widget action(IconData icon, String label, VoidCallback? open) => Pressable(
      key: ValueKey(
        'meal-$meal-${icon == LucideIcons.plus ? "add" : "history"}',
      ),
      onTap: open,
      semanticLabel: '${_mealLabel(c, meal)} · $label',
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.inset,
          shape: BoxShape.circle,
          border: Border.all(color: p.cardEdge),
          boxShadow: p.el(1),
        ),
        child: HealthIcon(icon, size: 17, color: p.ink),
      ),
    );
    final title = Pressable(
      onTap: onTap,
      semanticLabel: _mealLabel(c, meal),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: S.x3),
        child: Row(
          children: [
            Container(
              width: S.tap,
              height: S.tap,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.card2,
                border: Border.all(color: p.track, width: 4),
              ),
              child: HealthIcon(
                _icons[meal] ?? LucideIcons.utensils,
                size: 20,
                color: p.ink2,
              ),
            ),
            const SizedBox(width: S.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _mealLabel(c, meal),
                    style: F.head.copyWith(color: p.ink),
                  ),
                  if (entries.isNotEmpty)
                    Text(
                      total == null
                          ? (l?.nutritionLoggedNoEnergy(entries.length) ??
                                '${entries.length} logged · energy not recorded')
                          : '${anyUnknown ? (l?.nutritionAtLeastPrefix ?? 'at least ') : ''}'
                                '${_number(c, anyUnknown ? total.floor() : total.round())} kcal',
                      style: F.cap.copyWith(color: p.ink2),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onHistory != null)
          action(LucideIcons.history, l?.logFoodAgain ?? 'Again', onHistory),
        if (onHistory != null) const SizedBox(width: S.x2),
        action(LucideIcons.plus, l?.nutritionAddAction ?? 'Add', onTap),
      ],
    );
    return bigText(c)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [title, actions],
          )
        : Row(
            children: [
              Expanded(child: title),
              actions,
            ],
          );
  }
}

String _mealLabel(BuildContext c, String m) {
  final l = AppLocalizations.of(c);
  return switch (m) {
    'breakfast' => l?.nutritionMealBreakfast ?? 'Breakfast',
    'lunch' => l?.nutritionMealLunch ?? 'Lunch',
    'dinner' => l?.nutritionMealDinner ?? 'Dinner',
    _ => l?.nutritionMealSnacks ?? 'Snacks',
  };
}

/// One nutrient's seven-day mean, with its own denominator.
///
/// The denominator is the nutrient's, not the window's: a day counts toward the
/// ENERGY average on complete kcal alone, so protein can be a floor on a day
/// that qualified. Those days are excluded and NAMED here — a mean built on
/// floors is understated, and printing it beside the energy mean as though both
/// were measured the same way is the failure this row exists to prevent. There
/// is deliberately no "at least" pill: the gated mean is not a floor, so a floor
/// marker would be as wrong as the understatement it replaced.
class _Mean extends StatelessWidget {
  const _Mean(this.label, this.mean, this.unit, this.color);
  final String label;
  final NutrientMean mean;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final n = mean.days;
    final floors = mean.floorDays;
    return MetricRow(
      LucideIcons.chartNoAxesColumn,
      color,
      label,
      mean.value == null
          ? (floors > 0
                ? (l?.nutritionNotCounted ?? 'Not counted')
                : (l?.nutritionNotRecorded ?? 'Not recorded'))
          : _number(c, mean.value!.round()),
      unit: mean.value == null ? '' : unit,
      sub: mean.value == null
          ? (floors > 0
                ? (l?.nutritionEveryDayNoFigure(label.toUpperCase()) ??
                      'EVERY COMPLETE DAY HAD AN OCCASION WITH NO '
                          '${label.toUpperCase()} FIGURE')
                : (l?.nutritionNoDayRecorded(label.toUpperCase()) ??
                      'NO COMPLETE DAY RECORDED ${label.toUpperCase()}'))
          : (l?.nutritionMeanOfCompleteDaysCaps(n) ??
                    'MEAN OF $n COMPLETE DAY${n == 1 ? '' : 'S'}') +
                (floors == 0
                    ? ''
                    : (l?.nutritionLeftOutAsFloor(floors) ??
                          ' · $floors LEFT OUT AS A FLOOR')),
    );
  }
}

/// The selected glass sets the step for both journal controls.
class _WaterRow extends StatelessWidget {
  const _WaterRow({
    required this.ml,
    required this.step,
    required this.onGlass,
    this.target,
    this.onDown,
    this.onUp,
  });
  final VoidCallback onGlass;
  final double step;

  /// Null is NOT logged, which is a different answer from a logged zero and
  /// reads differently here: "Not logged" against "0 L".
  final double? ml, target;
  final VoidCallback? onDown, onUp;

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final fmt = NumberFormat.decimalPattern(
      Localizations.localeOf(c).toString(),
    );
    final de = Localizations.localeOf(c).languageCode == 'de';
    final label = l?.nutritionWaterLabel ?? 'Water';
    final missing = l?.nutritionNotLogged ?? 'Not logged';
    final value = ml == null ? missing : '${fmt.format(ml! / 1000)} L';
    final unit = l?.nutritionMillilitres ?? 'millilitres';
    final amount = ml == null ? missing : '${fmt.format(ml)} $unit';
    final goal = target == null ? null : '${fmt.format(target)} ml';
    final goalLabel = goal == null
        ? null
        : l?.supplementGoalValue(goal) ?? 'Goal $goal';
    final add = l?.nutritionAddWater ?? 'Add water';
    final remove = l?.nutritionRemoveWater ?? 'Remove water';
    final clear = l?.journalComposeClear ?? 'Clear';
    final decrease = (ml ?? step).clamp(0, step);
    final down = ml == 0
        ? '$label, $clear'
        : '$remove, ${fmt.format(decrease)} $unit';
    final available = _NutritionScreenState._waterSpec.max - (ml ?? 0);
    final up = available.clamp(0, step);
    return Surface(
      pad: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x2),
      child: Column(
        children: [
          Text(label, style: F.cap.copyWith(color: p.ink2)),
          const SizedBox(height: S.x1),
          Semantics(
            container: true,
            label: [label, amount, ?goalLabel].join(', '),
            excludeSemantics: true,
            child: Column(
              children: [
                Text(
                  value,
                  textAlign: TextAlign.center,
                  style: (ml == null ? F.head : F.n24).copyWith(color: p.ink),
                ),
                if (goalLabel != null)
                  Text(goalLabel, style: F.cap.copyWith(color: p.ink2)),
              ],
            ),
          ),
          const SizedBox(height: S.x2),
          Row(
            children: [
              _WaterStep(LucideIcons.minus, down, onDown),
              Expanded(
                child: Pressable(
                  onTap: onGlass,
                  child: Column(
                    children: [
                      HealthIcon(
                        LucideIcons.glassWater,
                        size: 34,
                        color: p.on(C.blueSoft),
                      ),
                      const SizedBox(height: S.x1),
                      Text(
                        '${de ? "Glasgröße" : "Glass size"} · ${fmt.format(step)} ml',
                        textAlign: TextAlign.center,
                        style: F.cap.copyWith(color: p.ink2),
                      ),
                    ],
                  ),
                ),
              ),
              _WaterStep(
                LucideIcons.plus,
                '$add, ${fmt.format(up)} $unit',
                onUp,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaterStep extends StatelessWidget {
  const _WaterStep(this.icon, this.label, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final on = onTap != null;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: S.tap,
        height: S.tap,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? p.inset : p.card2,
          border: Border.all(color: p.cardEdge),
          shape: BoxShape.circle,
        ),
        child: HealthIcon(icon, size: 18, color: on ? p.ink : p.ink3),
      ),
    );
  }
}

/// Today's calories and macros, MCI-style: a ring for energy against the goal
/// and one bar per macro, in Apple Health's card grammar.
///
/// Honest by construction: the ring fills only against a goal the user set
/// (or the growth plan computed); without one it states what was eaten and
/// draws an empty track. A day whose energy is a floor says "≥". A macro with
/// no figure shows "—", never 0 g.
class CalorieSummaryCard extends StatelessWidget {
  const CalorieSummaryCard({
    super.key,
    required this.day,
    this.kcalTarget,
    this.proteinTarget,
    this.carbsTarget,
    this.fatTarget,
    this.burned,
    this.onAdd,
    this.onGoals,
  });

  final NutritionDay? day;
  final double? kcalTarget, proteinTarget, carbsTarget, fatTarget;
  final Metric? burned;
  final VoidCallback? onAdd, onGoals;

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final p = P.of(c);
    final k = day?.kcal;
    final eatenKnown = k?.value;
    final floor = k?.isFloor ?? false;
    final goal = kcalTarget != null && kcalTarget!.isFinite && kcalTarget! > 0
        ? kcalTarget
        : null;
    final logged = day?.logged ?? false;
    final String headline;
    final String caption;
    if (goal != null && eatenKnown != null) {
      final left = goal - eatenKnown;
      // Eaten as a floor makes what is left a ceiling, and an excess a floor.
      final bound = !floor
          ? ''
          : left >= 0
          ? '≤ '
          : '≥ ';
      headline = '$bound${_number(c, left.abs().round())}';
      caption = left >= 0
          ? (l?.nutritionRingRemaining ?? 'Remaining')
          : (l?.nutritionRingOver ?? 'Over');
    } else {
      headline = eatenKnown == null
          ? '—'
          : '${floor ? '≥ ' : ''}${_number(c, floor ? eatenKnown.floor() : eatenKnown.round())}';
      caption = logged
          ? (l?.nutritionRingEaten ?? 'Eaten')
          : (l?.nutritionNothingLoggedYet ?? 'Nothing logged yet');
    }
    final frac = goal == null || eatenKnown == null
        ? 0.0
        : (eatenKnown / goal).clamp(0.0, 1.0);
    final big = bigText(c);
    final showRing = goal != null && eatenKnown != null;
    final de = Localizations.localeOf(c).languageCode == 'de';
    Widget number(String value, String label, {bool center = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: (center ? F.n24 : F.head).copyWith(color: p.ink),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: F.cap.copyWith(color: p.ink2),
        ),
      ],
    );
    final reading = number(headline, caption, center: true);
    final ring = CustomPaint(
      painter: Ring(
        frac,
        C.domFood,
        p.track,
        stroke: 9,
        t: animate(c, 1),
        solid: true,
        openArc: true,
      ),
      child: Center(
        child: Padding(padding: const EdgeInsets.only(top: 12), child: reading),
      ),
    );
    final macros = <(String, NutrientTotal?, double?)>[
      (l?.nutritionLabelProtein ?? 'Protein', day?.protein, proteinTarget),
      (l?.nutritionLabelCarbs ?? 'Carbohydrates', day?.carbs, carbsTarget),
      (l?.nutritionLabelFat ?? 'Fat', day?.fat, fatTarget),
    ];
    final compact = !big && MediaQuery.sizeOf(c).width >= 350;
    Widget macro((String, NutrientTotal?, double?) m) {
      final (label, total, target) = m;
      final v = total?.value;
      final t = target != null && target.isFinite && target > 0 ? target : null;
      final current = v == null
          ? '—'
          : '${total?.isFloor == true ? '≥ ' : ''}${_number(c, total?.isFloor == true ? v.floor() : v.round())}';
      final amount = t != null
          ? '$current / ${_number(c, t)} g'
          : v == null
          ? current
          : '$current g';
      final title = Text(
        label,
        textAlign: TextAlign.center,
        style: F.cap.copyWith(color: p.ink2),
      );
      final quantity = Text(
        amount,
        textAlign: TextAlign.center,
        style: F.cap.copyWith(color: p.ink),
      );
      return Semantics(
        container: true,
        excludeSemantics: true,
        label: '$label, $amount',
        child: Column(
          children: [
            quantity,
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: R.rPill,
              child: Container(
                height: 6,
                color: p.track,
                alignment: AlignmentDirectional.centerStart,
                child: t == null || v == null
                    ? null
                    : FractionallySizedBox(
                        widthFactor: (v / t).clamp(0, 1),
                        child: Container(color: p.on(C.domFood)),
                      ),
              ),
            ),
            const SizedBox(height: 5),
            title,
          ],
        ),
      );
    }

    final burnedKcal = burned?.value;
    final goalLabel = de ? 'Ziel' : 'Goal';
    final eatenLabel = l?.nutritionRingEaten ?? 'Eaten';
    final burnedLabel = burnedKcal == null
        ? null
        : l?.nutritionBurnedValue('${_number(c, burnedKcal.round())} kcal') ??
              'Burned ${_number(c, burnedKcal.round())} kcal';
    return Surface(
      elevation: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showRing && compact)
            Row(
              children: [
                Expanded(
                  child: number(
                    '${floor ? '≥ ' : ''}${_number(c, floor ? eatenKnown.floor() : eatenKnown.round())}',
                    eatenLabel,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 148),
                      child: AspectRatio(aspectRatio: 1, child: ring),
                    ),
                  ),
                ),
                Expanded(child: number(_number(c, goal.round()), goalLabel)),
              ],
            )
          else ...[
            if (showRing && !big)
              Center(child: SizedBox.square(dimension: 210, child: ring))
            else ...[
              HealthIcon(LucideIcons.flame, size: 25, color: p.on(C.domFood)),
              reading,
            ],
            if (goal != null)
              Text(
                '$goalLabel · ${_number(c, goal.round())} kcal',
                style: F.cap.copyWith(color: p.ink2),
                textAlign: TextAlign.center,
              ),
            if (showRing)
              Text(
                '$eatenLabel · ${floor ? '≥ ' : ''}${_number(c, floor ? eatenKnown.floor() : eatenKnown.round())} kcal',
                style: F.cap.copyWith(color: p.ink2),
                textAlign: TextAlign.center,
              ),
          ],
          const SizedBox(height: S.x2),
          if (compact)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, m) in macros.indexed) ...[
                  if (i > 0) const SizedBox(width: S.x3),
                  Expanded(child: macro(m)),
                ],
              ],
            )
          else
            for (final m in macros)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: S.x1),
                child: macro(m),
              ),
          const SizedBox(height: S.x2),
          Text(
            [
              l?.nutritionCaloriesTitle ?? 'Calories',
              'kcal',
              ?burnedLabel,
            ].join(' · '),
            textAlign: TextAlign.center,
            style: F.cap.copyWith(color: p.ink2),
          ),
          if (onGoals != null) ...[
            const SizedBox(height: S.x3),
            BigButton(
              de ? 'Kalorienberechnung optimieren' : 'Review calorie targets',
              onTap: onGoals,
            ),
          ],
          if (onAdd != null)
            Pressable(
              key: const ValueKey('nutrition-add-meal'),
              onTap: onAdd,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HealthIcon(
                    LucideIcons.plus,
                    size: 16,
                    color: p.on(C.domFood),
                  ),
                  const SizedBox(width: S.x1),
                  Flexible(
                    child: Text(
                      l?.nutritionLogFood ?? 'Log food',
                      style: F.subhead.copyWith(color: p.ink),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EnergyReviewCard extends StatelessWidget {
  const EnergyReviewCard(this.review, {super.key});
  final EnergyReview review;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final de = locale == 'de';
    final r = review, p = P.of(context);
    String kcal(int? value) =>
        value == null ? '—' : '${_number(context, value)} kcal';
    String kg(double? value) =>
        value == null ? '—' : '${NumberFormat('0.0', locale).format(value)} kg';
    String date(String day) =>
        localizedDate(DateTime.parse(day), locale, pattern: 'MMMd');
    Widget line(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: S.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: F.subhead.copyWith(color: p.ink2)),
          Text(value, style: F.head.copyWith(color: p.ink)),
        ],
      ),
    );
    return Surface(
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          de ? 'Kalorien im Rückblick' : 'Calorie review',
          style: F.head.copyWith(color: p.ink),
        ),
        subtitle: Text(
          '${date(r.from)} – ${date(r.through)}',
          style: F.subhead.copyWith(color: p.ink2),
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(
            de
                ? 'Tagesvorschlag aus den 3 Wochen davor'
                : 'Daily suggestion from the preceding 3 weeks',
            kcal(r.suggested),
          ),
          line(
            de
                ? 'Ø gegessen · ${r.foodDays}/7 Tage'
                : 'Mean intake · ${r.foodDays}/7 days',
            kcal(r.eaten),
          ),
          line(
            de
                ? 'Ø Gewicht davor · ${r.beforeDays}/7 Tage'
                : 'Mean weight before · ${r.beforeDays}/7 days',
            kg(r.beforeKg),
          ),
          line(
            de
                ? 'Ø Gewicht danach · ${r.afterDays}/7 Tage'
                : 'Mean weight after · ${r.afterDays}/7 days',
            kg(r.afterKg),
          ),
          Text(
            de
                ? 'Der Vorschlag ist aus früheren Einträgen neu berechnet. Die angezeigte Woche zählt dafür nicht mit. Die Gewichtsentwicklung kann viele Ursachen haben.'
                : 'The suggestion is reconstructed from earlier entries. It excludes the week shown. Many factors can affect weight.',
            style: F.subhead.copyWith(color: p.ink2),
          ),
          const SizedBox(height: S.x2),
          Text(
            de
                ? 'Pro Woche zählen mindestens 6 vollständige Ernährungstage. Für jedes Gewichtsmittel sind 4 Tage mit Gewicht im Journal nötig. Bei zu großen Schwankungen bleibt der Vorschlag offen.'
                : 'Each week requires at least 6 complete food logs. Weight averages need 4 journal weights on separate days. Large fluctuations suppress the suggestion.',
            style: F.cap.copyWith(color: p.ink2),
          ),
        ],
      ),
    );
  }
}
