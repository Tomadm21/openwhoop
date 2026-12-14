part of 'log_food.dart';

bool _german(BuildContext c) => Localizations.localeOf(c).languageCode == 'de';

String _foodNumber(BuildContext c, double value) {
  final format = NumberFormat.decimalPattern(_german(c) ? 'de' : 'en')
    ..maximumFractionDigits = 8;
  if (value > 0 && value < 1e-8) return '< ${format.format(1e-8)}';
  return format.format(value);
}

String _foodAmount(BuildContext c, double value, String unit) {
  unit = foodUnitLabel(unit, value, de: _german(c));
  return '${_foodNumber(c, value)} $unit'.trim();
}

String _reference(BuildContext c, FoodEntry e) => e.quantity == null
    ? (_german(c) ? 'Menge unbekannt' : 'Amount unknown')
    : _foodAmount(c, e.quantity!, e.unit);

String _ingredientValues(BuildContext c, FoodEntry e) {
  final l = AppLocalizations.of(c);
  return [
    _reference(c, e),
    for (final (label, amount, unit) in [
      (l?.logFoodEnergyLabel ?? 'Energy', e.kcal, 'kcal'),
      (l?.logFoodProteinLabel ?? 'Protein', e.proteinG, 'g'),
    ])
      '$label ${amount == null ? '—' : _foodAmount(c, amount, unit)}',
  ].join(' · ');
}

String _input(double value) =>
    value.toString().replaceFirst(RegExp(r'\.0$'), '');

Future<T?> _foodPage<T>(BuildContext c, Widget page) => Navigator.of(c).push<T>(
  MaterialPageRoute(
    builder: (_) => SystemControls(allowPlatformViews: false, child: page),
  ),
);

class _FoodPage extends StatelessWidget {
  const _FoodPage(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext c) => appleSubPage(c, title, [
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: S.x3,
      children: children,
    ),
  ], accent: C.domFood, allowTitleWrap: true);
}

Widget _caption(BuildContext c, String text) =>
    Text(text, style: F.cap.copyWith(color: P.of(c).ink2));

Widget _group(BuildContext c, List<Widget> rows) => Surface(
  pad: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, row) in rows.indexed) ...[
        if (i > 0) Divider(color: P.of(c).line, height: S.x3),
        row,
      ],
    ],
  ),
);

Widget _number(TextEditingController controller, String label) => OsTextField(
  controller: controller,
  label: label,
  keyboard: const TextInputType.numberWithOptions(decimal: true),
);

Widget _preview(BuildContext c, FoodEntry e) {
  final l = AppLocalizations.of(c);
  final de = _german(c);
  final unknown = l?.logFoodUnknownHint ?? 'unknown';
  return Semantics(
    liveRegion: true,
    child: _group(c, [
      for (final (label, amount, unit) in [
        (l?.logFoodEnergyLabel ?? 'Energy', e.kcal, 'kcal'),
        (l?.logFoodProteinLabel ?? 'Protein', e.proteinG, 'g'),
        (l?.logFoodCarbsLabel ?? 'Carbs', e.carbsG, 'g'),
        (l?.logFoodFatLabel ?? 'Fat', e.fatG, 'g'),
        (l?.logFoodFibreLabel ?? 'Fibre', e.fibreG, 'g'),
        if (e.sugarG != null) (de ? 'Zucker' : 'Sugar', e.sugarG, 'g'),
        if (e.satFatG != null)
          (de ? 'Gesättigte Fette' : 'Saturated fat', e.satFatG, 'g'),
        if (e.sodiumMg != null) (de ? 'Natrium' : 'Sodium', e.sodiumMg, 'mg'),
        if (e.ironMg != null) (de ? 'Eisen' : 'Iron', e.ironMg, 'mg'),
        if (e.calciumMg != null)
          (de ? 'Kalzium' : 'Calcium', e.calciumMg, 'mg'),
      ])
        Text(
          '$label · ${amount == null ? unknown : _foodAmount(c, amount, unit)}',
          style: F.body.copyWith(color: P.of(c).ink),
        ),
    ]),
  );
}

class _FoodLibraryPage extends StatefulWidget {
  const _FoodLibraryPage({
    required this.date,
    required this.meal,
    required this.atTs,
  });
  final String date, meal;
  final int? atTs;

  @override
  State<_FoodLibraryPage> createState() => _FoodLibraryPageState();
}

class _FoodLibraryPageState extends State<_FoodLibraryPage> {
  var _items = FoodLibrary.load();

  void _reload() {
    final items = FoodLibrary.load();
    setState(() {
      _items = items;
    });
  }

  Future<void> _open(FoodTemplate item, List<FoodTemplate> all) async {
    final entry = await _foodPage<FoodEntry>(
      context,
      _UseFood(item, all, widget),
    );
    if (!mounted) return;
    if (entry == null) {
      _reload();
    } else {
      Navigator.pop(context, entry);
    }
  }

  Future<void> _create(bool recipe, List<FoodTemplate> all) async {
    final saved = await _foodPage<bool>(context, _FoodEditor(recipe, all));
    if (mounted && saved == true) _reload();
  }

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    return FutureBuilder(
      future: _items,
      builder: (context, snapshot) {
        final items = snapshot.data;
        return _FoodPage(
          de ? 'Rezepte & eigene Lebensmittel' : 'Recipes & my foods',
          [
            if (snapshot.hasError)
              TextButton(
                onPressed: _reload,
                child: Text(
                  de
                      ? 'Laden fehlgeschlagen. Erneut versuchen'
                      : 'Could not load. Try again',
                ),
              )
            else if (items == null)
              _caption(c, de ? 'Wird geladen …' : 'Loading…')
            else ...[
              shortcutPair(c,
                actionShortcut(c, LucideIcons.bookOpen, de ? 'Neues Rezept' : 'New recipe',
                    () => _create(true, items)),
                actionShortcut(c, LucideIcons.plus, de ? 'Neues Lebensmittel' : 'New food',
                    () => _create(false, items)),
              ),
              if (items.isEmpty)
                _caption(
                  c,
                  de
                      ? 'Speichere Lebensmittel oder stelle ein Rezept aus früheren Mahlzeiten zusammen. Erst beim Eintragen zählt die Portion zum Tag.'
                      : 'Save foods or build a recipe from earlier meals. Only logged portions count towards your day.',
                ),
              for (final recipe in [true, false])
                if (items.any((i) => i.isRecipe == recipe)) ...[
                  _caption(
                    c,
                    recipe
                        ? (de ? 'Rezepte' : 'Recipes')
                        : (de ? 'Eigene Lebensmittel' : 'My foods'),
                  ),
                  _group(c, [
                    for (final item in items.where((i) => i.isRecipe == recipe))
                      Pressable(
                        onTap: () => _open(item, items),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: S.x2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.label,
                                      style: F.body.copyWith(
                                        color: P.of(c).ink,
                                      ),
                                    ),
                                    _caption(
                                      c,
                                      _foodAmount(
                                        c,
                                        item.yieldAmount,
                                        item.unit,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              HealthIcon(
                                LucideIcons.chevronRight,
                                color: P.of(c).ink2,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ]),
                ],
            ],
          ],
        );
      },
    );
  }
}

class _UseFood extends StatefulWidget {
  const _UseFood(this.item, this.all, this.target);
  final FoodTemplate item;
  final List<FoodTemplate> all;
  final _FoodLibraryPage target;

  @override
  State<_UseFood> createState() => _UseFoodState();
}

class _UseFoodState extends State<_UseFood> {
  late final _amount = TextEditingController(
    text: widget.item.isRecipe ? '1' : _input(widget.item.yieldAmount),
  );
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    final de = _german(context);
    final ok = await confirmRemove(
      context,
      title: de ? 'Vorlage entfernen?' : 'Remove template?',
      body: de
          ? 'Einträge im Tagebuch bleiben erhalten.'
          : 'Logged meals will stay in your diary.',
      remove: de ? 'Entfernen' : 'Remove',
      keep: de ? 'Behalten' : 'Keep',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await FoodLibrary.remove(widget.item.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(de ? 'Entfernen fehlgeschlagen.' : 'Could not remove.'),
        ),
      );
    }
  }

  Future<void> _edit() async {
    final saved = await _foodPage<bool>(
      context,
      _FoodEditor(widget.item.isRecipe, widget.all, original: widget.item),
    );
    if (mounted && saved == true) Navigator.pop(context);
  }

  FoodEntry? _portion() {
    final amount = Typed.of(_amount.text).value;
    if (amount == null) return null;
    final target = widget.target;
    try {
      return widget.item.forMeal(
        amount: amount,
        date: target.date,
        meal: target.meal,
        atTs: target.atTs,
      );
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext c) {
    final item = widget.item;
    final de = _german(c);
    final reference = _foodAmount(c, item.yieldAmount, item.unit);
    return _FoodPage(item.label, [
      _caption(
        c,
        '${foodMealLabel(c, widget.target.meal)} · ${widget.target.date}',
      ),
      _caption(
        c,
        item.isRecipe
            ? (de ? 'Ergibt $reference' : 'Makes $reference')
            : (de ? 'Bezugsmenge $reference' : 'Reference amount $reference'),
      ),
      _number(
        _amount,
        item.isRecipe
            ? (de ? 'Gegessene Portionen' : 'Servings eaten')
            : (de ? 'Menge (${item.unit})' : 'Amount (${item.unit})'),
      ),
      ValueListenableBuilder(
        valueListenable: _amount,
        builder: (_, input, _) {
          final portion = _portion();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: S.x3,
            children: [
              if (portion == null)
                _caption(
                  c,
                  de
                      ? 'Gib eine Menge über 0 ein.'
                      : 'Enter an amount above 0.',
                )
              else
                _preview(c, portion),
              BigButton(
                de ? 'Eintragen' : 'Log food',
                color: C.domFood,
                onTap: _busy || portion == null
                    ? null
                    : () => Navigator.pop(c, portion),
              ),
            ],
          );
        },
      ),
      if (item.isRecipe) ...[
        _caption(
          c,
          de
              ? 'Zutaten für das ganze Rezept'
              : 'Ingredients for the full recipe',
        ),
        _group(c, [
          for (final i in item.ingredients)
            Text(
              '${i.food.label} · ${_foodNumber(c, i.factor)} × ${_reference(c, i.food)}',
              style: F.body.copyWith(color: P.of(c).ink),
            ),
        ]),
        if (item.hasBarcode) const _OffCredit(),
      ],
      BigButton(
        de ? 'Bearbeiten' : 'Edit',
        soft: true,
        color: C.domFood,
        onTap: _busy ? null : _edit,
      ),
      BigButton(
        de ? 'Vorlage entfernen' : 'Remove template',
        soft: true,
        color: C.red,
        onTap: _busy ? null : _remove,
      ),
    ]);
  }
}

class _InputError extends FormatException {
  const _InputError(super.message);
}

class _FoodEditor extends StatefulWidget {
  const _FoodEditor(this.recipe, this.all, {this.original});
  final bool recipe;
  final List<FoodTemplate> all;
  final FoodTemplate? original;

  @override
  State<_FoodEditor> createState() => _FoodEditorState();
}

class _FoodEditorState extends State<_FoodEditor> {
  late final _id = widget.original?.id ?? NutritionDb.newId();
  late final _name = TextEditingController(text: widget.original?.label);
  late final _yield = TextEditingController(
    text: widget.original == null ? '' : _input(widget.original!.yieldAmount),
  );
  late String _unit = widget.original?.unit ?? 'g';
  final _ingredients = <(FoodEntry, TextEditingController)>[];
  final _fields = List.generate(5, (_) => TextEditingController());
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final original = widget.original;
    if (original == null) return;
    if (widget.recipe) {
      for (final i in original.ingredients) {
        _ingredients.add((
          i.food,
          TextEditingController(text: _input(i.factor)),
        ));
      }
    } else {
      final food = original.ingredients.single.food;
      for (final (index, v) in [
        food.kcal,
        food.proteinG,
        food.carbsG,
        food.fatG,
        food.fibreG,
      ].indexed) {
        if (v != null) _fields[index].text = _input(v);
      }
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _yield,
      ..._fields,
      for (final i in _ingredients) i.$2,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    FocusScope.of(context).unfocus();
    final food = await _foodPage<FoodEntry>(
      context,
      _IngredientPicker(widget.all),
    );
    if (mounted && food != null) {
      setState(() {
        _ingredients.add((food, TextEditingController(text: '1')));
        _error = null;
      });
    }
  }

  FoodTemplate _draft() {
    final de = _german(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      throw _InputError(de ? 'Gib einen Namen ein.' : 'Enter a name.');
    }
    double positive(TextEditingController field) {
      final v = Typed.of(field.text).value;
      if (v == null || v <= 0) {
        throw _InputError(
          de
              ? 'Alle Mengen müssen größer als 0 sein.'
              : 'All amounts must be above 0.',
        );
      }
      return v;
    }

    final amount = positive(_yield);
    final ingredients = <FoodIngredient>[];
    if (widget.recipe) {
      if (_ingredients.isEmpty) {
        throw _InputError(de ? 'Füge eine Zutat hinzu.' : 'Add an ingredient.');
      }
      for (final (food, factor) in _ingredients) {
        ingredients.add(FoodIngredient(food, factor: positive(factor)));
      }
    } else {
      final values = _fields.map((f) => Typed.of(f.text)).toList();
      if (values.any((v) => v.bad || (v.value ?? 0) < 0)) {
        throw _InputError(
          de
              ? 'Gib nichtnegative Nährwerte ein oder lass das Feld leer.'
              : 'Enter non-negative values or leave fields blank.',
        );
      }
      ingredients.add(
        FoodIngredient(
          FoodEntry(
            id: '',
            date: '',
            meal: '',
            label: name,
            quantity: amount,
            unit: _unit,
            kcal: values[0].value,
            proteinG: values[1].value,
            carbsG: values[2].value,
            fatG: values[3].value,
            fibreG: values[4].value,
            confirmed: true,
          ),
        ),
      );
    }
    return FoodTemplate(
      id: _id,
      label: name,
      yieldAmount: amount,
      unit: widget.recipe ? 'portion' : _unit,
      ingredients: ingredients,
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    final de = _german(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = _draft();
      item.forMeal(amount: item.yieldAmount, date: '', meal: '', atTs: null);
      await FoodLibrary.save(item);
      if (mounted) Navigator.pop(context, true);
    } on _InputError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on FormatException {
      if (mounted) {
        setState(
          () => _error = de
              ? 'Prüfe die Mengen und Nährwerte der Zutaten.'
              : 'Check ingredient amounts and nutrients.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = de
              ? 'Speichern fehlgeschlagen. Bitte erneut versuchen.'
              : 'Could not save. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final l = AppLocalizations.of(c);
    final recipe = widget.recipe;
    final title = widget.original != null
        ? (de ? 'Bearbeiten' : 'Edit')
        : recipe
        ? (de ? 'Neues Rezept' : 'New recipe')
        : (de ? 'Neues Lebensmittel' : 'New food');
    final hint = l?.logFoodUnknownHint ?? 'unknown';
    return _FoodPage(title, [
      OsTextField(controller: _name, label: 'Name'),
      if (recipe) ...[
        _number(
          _yield,
          de
              ? 'Ergibt wie viele Portionen?'
              : 'How many servings does it make?',
        ),
        _caption(
          c,
          de
              ? 'Nutze die ganze erfasste Menge (1) oder einen Anteil, etwa 0,5 für die Hälfte.'
              : 'Use the full recorded amount (1) or a share, such as 0.5 for half.',
        ),
        for (final (food, factor) in _ingredients)
          KeyedSubtree(
            key: ObjectKey(factor),
            child: _group(c, [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      food.label,
                      style: F.head.copyWith(color: P.of(c).ink),
                    ),
                  ),
                  IconButton(
                    tooltip: de
                        ? '${food.label} entfernen'
                        : 'Remove ${food.label}',
                    icon: HealthIcon(
                      LucideIcons.minusCircle,
                      color: P.of(c).on(C.red),
                    ),
                    onPressed: () {
                      setState(
                        () => _ingredients.removeWhere((i) => i.$2 == factor),
                      );
                      factor.dispose();
                    },
                  ),
                ],
              ),
              _caption(c, _ingredientValues(c, food)),
              _number(
                factor,
                de ? 'Anteil von ${food.label}' : 'Share of ${food.label}',
              ),
            ]),
          ),
        LinkRow(
          de ? 'Zutat hinzufügen' : 'Add ingredient',
          icon: LucideIcons.plus,
          color: C.domFood,
          onTap: _add,
        ),
        if (_ingredients.any((i) => i.$1.source == FoodSource.barcode))
          const _OffCredit(),
        if (_ingredients.isNotEmpty)
          ListenableBuilder(
            listenable: Listenable.merge([
              _name,
              _yield,
              for (final i in _ingredients) i.$2,
            ]),
            builder: (_, _) {
              try {
                final preview = _draft().forMeal(
                  amount: 1,
                  date: '',
                  meal: '',
                  atTs: null,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: S.x2,
                  children: [
                    _caption(c, de ? 'Pro Portion' : 'Per serving'),
                    _preview(c, preview),
                  ],
                );
              } on FormatException {
                return const SizedBox.shrink();
              }
            },
          ),
      ] else ...[
        Wrap(
          spacing: S.x2,
          children: [
            for (final unit in ['g', 'ml'])
              HealthChoice(
                label: Text(unit),
                selected: unit == _unit,
                onSelected: (_) => setState(() => _unit = unit),
              ),
          ],
        ),
        _number(
          _yield,
          de ? 'Bezugsmenge ($_unit)' : 'Reference amount ($_unit)',
        ),
        _caption(
          c,
          de
              ? 'Nährwerte für diese Menge. Unbekannte Werte leer lassen.'
              : 'Nutrients for this amount. Leave unknown values blank.',
        ),
        _NumberRow(
          fields: [
            (l?.logFoodEnergyLabel ?? 'Energy', 'kcal', _fields[0]),
            (l?.logFoodProteinLabel ?? 'Protein', 'g', _fields[1]),
          ],
          hint: hint,
        ),
        _NumberRow(
          fields: [
            (l?.logFoodCarbsLabel ?? 'Carbs', 'g', _fields[2]),
            (l?.logFoodFatLabel ?? 'Fat', 'g', _fields[3]),
          ],
          hint: hint,
        ),
        _NumberRow(
          fields: [(l?.logFoodFibreLabel ?? 'Fibre', 'g', _fields[4])],
          hint: hint,
        ),
      ],
      if (_error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: F.body.copyWith(color: P.of(c).on(C.red)),
          ),
        ),
      TextFieldTapRegion(
        child: BigButton(
          l?.actionSave ?? 'Save',
          color: C.domFood,
          busy: _busy,
          onTap: _busy ? null : _save,
        ),
      ),
    ]);
  }
}

class _IngredientPicker extends StatefulWidget {
  const _IngredientPicker(this.all);
  final List<FoodTemplate> all;

  @override
  State<_IngredientPicker> createState() => _IngredientPickerState();
}

class _IngredientPickerState extends State<_IngredientPicker> {
  final _search = TextEditingController();
  int _limit = 10;
  late Future<List<FoodEntry>> _rows = _get();

  Future<List<FoodEntry>> _get() async {
    final query = _search.text;
    return recipePortions(
      await LocalDb.instance,
      query: query,
      limit: _limit + 1,
    );
  }

  void _refresh({bool more = false}) {
    setState(() {
      _limit = more ? _limit + 10 : 10;
      _rows = _get();
    });
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(_refresh);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _choice(BuildContext c, FoodEntry food, {bool history = false}) {
    final date = DateTime.tryParse(food.date);
    final detail = [
      if (history) ...[
        date == null ? food.date : dayLabel(date, l: AppLocalizations.of(c)),
        foodMealLabel(c, food.meal),
        if (food.atTs != null)
          TimeOfDay.fromDateTime(
            DateTime.fromMillisecondsSinceEpoch(food.atTs! * 1000),
          ).format(c),
      ],
      _ingredientValues(c, food),
    ].join(' · ');
    return FoodRow(
      entry: food,
      detail: detail,
      trailing: LucideIcons.plus,
      onTap: () => Navigator.pop(c, food),
    );
  }

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final mine = widget.all.where(
      (i) =>
          !i.isRecipe &&
          i.label.toLowerCase().contains(_search.text.trim().toLowerCase()),
    );
    return _FoodPage(de ? 'Zutat auswählen' : 'Choose ingredient', [
      OsTextField(controller: _search, label: de ? 'Suchen' : 'Search'),
      if (mine.isNotEmpty) ...[
        _caption(c, de ? 'Eigene Lebensmittel' : 'My foods'),
        _group(c, [
          for (final item in mine) _choice(c, item.ingredients.single.food),
        ]),
      ],
      _caption(c, de ? 'Frühere Mahlzeiten' : 'Previous meals'),
      FutureBuilder(
        future: _rows,
        builder: (_, snapshot) {
          if (snapshot.hasError) {
            return TextButton(
              onPressed: _refresh,
              child: Text(de ? 'Erneut versuchen' : 'Retry'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return _caption(c, de ? 'Wird geladen …' : 'Loading…');
          }
          final rows = snapshot.requireData;
          if (rows.isEmpty) {
            return _caption(
              c,
              _search.text.trim().isNotEmpty
                  ? (de ? 'Keine Treffer.' : 'No matches.')
                  : (de
                        ? 'Noch keine Mahlzeiten erfasst.'
                        : 'No meals logged yet.'),
            );
          }
          return _group(c, [
            for (final food in rows.take(_limit))
              _choice(c, food, history: true),
            if (rows.length > _limit)
              TextButton(
                onPressed: () => _refresh(more: true),
                child: Text(de ? 'Mehr anzeigen' : 'Show more'),
              ),
            if (rows.any((e) => e.source == FoodSource.barcode))
              const _OffCredit(),
          ]);
        },
      ),
    ]);
  }
}
