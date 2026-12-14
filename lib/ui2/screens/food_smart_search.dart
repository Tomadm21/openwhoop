part of 'log_food.dart';

enum _CreateFood { quick, food, recipe }

Widget _foodTool(
  BuildContext c,
  String label,
  IconData icon,
  VoidCallback? tap, {
  Key? key,
}) {
  final p = P.of(c);
  return Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Pressable(
      key: key,
      semanticLabel: label,
      onTap: tap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.card2,
          border: Border.all(color: p.line),
        ),
        child: SizedBox.square(
          dimension: S.tap,
          child: Center(child: HealthIcon(icon, size: 20, color: p.ink)),
        ),
      ),
    ),
  );
}

Future<_CreateFood?> _createOptions(BuildContext c) {
  final de = _german(c);
  final p = P.of(c);
  return showHealthSheet<_CreateFood>(
    context: c,
    isScrollControlled: true,
    sheetAnimationStyle: sheetMotion(c),
    backgroundColor: p.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(R.xxl)),
    ),
    builder: (s) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: S.x3,
          children: [
            Text(
              de ? 'Erstellen' : 'Create',
              style: F.t2.copyWith(color: p.ink),
            ),
            for (final (action, icon, title) in [
              (
                _CreateFood.quick,
                LucideIcons.zap,
                de ? 'Schneller Eintrag' : 'Quick entry',
              ),
              (
                _CreateFood.food,
                LucideIcons.apple,
                de ? 'Neues Lebensmittel' : 'New food',
              ),
              (
                _CreateFood.recipe,
                LucideIcons.bookOpen,
                de ? 'Neues Rezept' : 'New recipe',
              ),
            ])
              Pressable(
                onTap: () => Navigator.pop(s, action),
                child: Row(
                  children: [
                    HealthIcon(icon, size: 20, color: p.on(C.domFood)),
                    const SizedBox(width: S.x3),
                    Expanded(
                      child: Text(title, style: F.head.copyWith(color: p.ink)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Compact on a phone, wrapping at larger text scales. Keep every category
/// accessible without horizontal swipes.
class _FoodFilters extends StatelessWidget {
  const _FoodFilters(this.filter, this.choose, this.library);
  final FoodHistoryFilter filter;
  final ValueChanged<FoodHistoryFilter> choose;
  final VoidCallback library;

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final p = P.of(c);
    return DecoratedBox(
      decoration: BoxDecoration(color: p.segTrack, borderRadius: R.rLg),
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        children: [
          for (final (value, label) in [
            (FoodHistoryFilter.recent, de ? 'Zuletzt' : 'Recent'),
            (FoodHistoryFilter.frequent, de ? 'Häufig' : 'Frequent'),
            (FoodHistoryFilter.favorites, de ? 'Favoriten' : 'Favorites'),
            (null, de ? 'Rezepte' : 'Recipes'),
          ])
            Semantics(
              selected: filter == value,
              child: Pressable(
                onTap: () => value == null ? library() : choose(value),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: R.rPill,
                    color: value == filter ? p.segThumb : null,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: S.x2,
                    vertical: S.x2,
                  ),
                  child: Text(
                    label,
                    style: F.cap.copyWith(
                      fontWeight: FontWeight.w600,
                      color: value == filter ? p.ink : p.ink2,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SmartSearch extends StatelessWidget {
  const _SmartSearch({
    required this.meal,
    required this.filter,
    required this.choose,
    required this.query,
    required this.results,
    required this.back,
    required this.create,
    required this.library,
    required this.useText,
    required this.scan,
    required this.camera,
    required this.dictate,
    required this.suggestions,
  });
  final String meal;
  final FoodHistoryFilter filter;
  final ValueChanged<FoodHistoryFilter> choose;
  final TextEditingController query;
  final Widget results;
  final VoidCallback back, create, library, scan, dictate;
  final VoidCallback? camera;
  final ValueChanged<String>? useText;
  final Iterable<String> suggestions;

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final input = query.text.trim();
    final keyboard = MediaQuery.viewInsetsOf(c).bottom;
    final matches = suggestions
        .where((v) => v.toLowerCase() != input.toLowerCase())
        .toSet()
        .take(4);
    return Padding(
      padding: EdgeInsets.fromLTRB(S.x4, S.x2, S.x4, keyboard),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _foodTool(
                  c,
                  de ? 'Zum Eintrag' : 'Back to entry',
                  LucideIcons.chevronLeft,
                  back,
                ),
                Expanded(
                  child: Text(
                    meal,
                    textAlign: TextAlign.center,
                    style: F.head.copyWith(color: p.ink),
                  ),
                ),
                _foodTool(
                  c,
                  de ? 'Erstellen' : 'Create',
                  LucideIcons.ellipsis,
                  create,
                  key: const ValueKey('food-create'),
                ),
              ],
            ),
            const SizedBox(height: S.x3),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey((filter, input)),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: S.x3,
                  children: [
                    if (keyboard == 0 || !bigText(c))
                      _FoodFilters(filter, choose, library),
                    if (input.isNotEmpty && useText != null)
                      TextButton.icon(
                        key: const ValueKey('food-use-search'),
                        onPressed: () => useText!(input),
                        icon: const HealthIcon(LucideIcons.pencil, size: 18),
                        label: Text(
                          de ? '„$input“ bearbeiten' : 'Edit “$input”',
                        ),
                      ),
                    results,
                    if (input.isEmpty) ...[
                      Divider(color: p.line),
                      Text(
                        'Smart Search',
                        style: F.head.copyWith(color: p.ink),
                      ),
                      _caption(
                        c,
                        de
                            ? 'Durchsuche dein Tagebuch oder diktiere über die Tastatur. Gib auch Mengen an, z. B. „2 Eier und 1 Scheibe Brot“.'
                            : 'Search your diary or dictate with the keyboard. Include amounts, e.g. “2 eggs and 1 slice of bread”.',
                      ),
                      if (camera != null)
                        _caption(
                          c,
                          de
                              ? 'Foto oder Etikett · Nimm die ganze Packung bei gutem Licht auf. Prüfe erkannte Mengen vor dem Eintragen.'
                              : 'Photo or label · Capture the whole package in good light. Review printed amounts before logging.',
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (input.isNotEmpty && matches.isNotEmpty && !bigText(c))
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final match in matches)
                      TextButton(
                        onPressed: () => query.value = TextEditingValue(
                          text: match,
                          selection: TextSelection.collapsed(
                            offset: match.length,
                          ),
                        ),
                        child: Text(match),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: S.x2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: OsTextField(
                    controller: query,
                    label: bigText(c) && keyboard > 0
                        ? (de ? 'Suche' : 'Search')
                        : l?.logFoodSearchLabel ?? 'Search your foods',
                    hint: de ? 'Suche' : 'Search',
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => FocusScope.of(c).unfocus(),
                  ),
                ),
                const SizedBox(width: S.x1),
                if (input.isNotEmpty)
                  _foodTool(
                    c,
                    de ? 'Suche löschen' : 'Clear search',
                    LucideIcons.x,
                    query.clear,
                  )
                else ...[
                  if (camera != null)
                    _foodTool(
                      c,
                      de ? 'Foto oder Etikett' : 'Photo or label',
                      LucideIcons.camera,
                      camera,
                      key: const ValueKey('food-camera'),
                    ),
                  _foodTool(
                    c,
                    l?.logFoodScanBarcode ?? 'Scan a barcode',
                    LucideIcons.scanBarcode,
                    scan,
                  ),
                  _foodTool(
                    c,
                    de ? 'Per Tastatur diktieren' : 'Dictate with keyboard',
                    LucideIcons.mic,
                    dictate,
                  ),
                ],
              ],
            ),
            const SizedBox(height: S.x2),
          ],
        ),
      ),
    );
  }
}
