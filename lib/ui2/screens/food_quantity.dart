part of 'log_food.dart';

typedef _QuantityEdit = ({FoodPortion? portion, bool estimated});

/// The draft stays outside the diary until the meal itself is saved.
class _FoodQuantityPage extends StatefulWidget {
  const _FoodQuantityPage(
    this.name,
    this.initial,
    this.photo,
    this.references,
    this.date,
    this.atTs, {
    required this.preview,
    required this.estimated,
  });

  final String name, date;
  final int? atTs;
  final FoodPortion? initial;
  final bool photo;
  final Uint8List? preview;
  final bool estimated;
  final List<FoodLabelAmount> references;

  @override
  State<_FoodQuantityPage> createState() => _FoodQuantityPageState();
}

class _FoodQuantityPageState extends State<_FoodQuantityPage> {
  final _reviewKey = GlobalKey();
  late double? _estimate = widget.estimated ? widget.initial?.amount : null;

  Future<void> _markPhoto() async {
    FocusScope.of(context).unfocus();
    final result = await _foodPage<FoodPortion>(
      context,
      FoodPlatePortionPage(name: widget.name, preview: widget.preview!),
    );
    if (!mounted || result == null || ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    setState(() {
      _usingReference = false;
      _unit = result.unit;
      _estimate = _unit == 'g' ? result.amount : null;
      _amount.text = _input(result.amount);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _reviewKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .5);
    });
  }

  late final _amount = TextEditingController(
    text: widget.initial == null ? '' : _input(widget.initial!.amount),
  );
  final _reference = TextEditingController();
  final _factor = TextEditingController();
  late String _unit = widget.initial?.unit ?? 'g';
  String _referenceUnit = 'g';
  void _useLabel(FoodLabelAmount item) {
    setState(() {
      _usingReference = item.unit == 'g' || item.unit == 'ml';
      if (_usingReference) {
        _referenceUnit = item.unit;
        _reference.text = _input(item.amount);
        // Package count is not evidence that the whole pack was eaten.
        _factor.clear();
      } else {
        _estimate = null;
        _unit = item.unit;
        _amount.text = _input(item.amount);
      }
    });
  }

  String get _activeUnit => _usingReference ? _referenceUnit : _unit;
  bool _usingReference = false;
  bool _historyFailed = false;
  ({double amount, String unit, String date})? _previous;

  @override
  void initState() {
    super.initState();
    if (widget.photo) _loadSuggestion();
  }

  Future<void> _loadSuggestion() async {
    try {
      final match = await confirmedFoodPortion(
        await LocalDb.instance,
        name: widget.name,
        date: widget.date,
        atTs: widget.atTs,
      );
      if (!mounted || match == null || !foodUnits.contains(match.unit)) return;
      setState(() => _previous = match);
    } catch (_) {
      if (mounted) setState(() => _historyFailed = true);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _factor.dispose();
    super.dispose();
  }

  double? get _value {
    final a = Typed.of((_usingReference ? _reference : _amount).text).value;
    final b = _usingReference ? Typed.of(_factor.text).value : 1.0;
    if (a == null || b == null || a <= 0 || b <= 0) return null;
    final result = a * b;
    return result.isFinite && result > 0 ? result : null;
  }

  @override
  Widget build(BuildContext c) {
    final de = _german(c);
    final units = _usingReference ? ['g', 'ml'] : foodUnits;
    return _FoodPage(de ? 'Menge prüfen' : 'Review amount', [
      Text(widget.name, style: F.t2.copyWith(color: P.of(c).ink)),
      if (widget.photo) ...[
        if (widget.preview != null)
          BigButton(
            de ? 'Im Foto markieren' : 'Mark on photo',
            key: const ValueKey('food-mark-photo'),
            icon: LucideIcons.scan,
            soft: true,
            onTap: _markPhoto,
          ),
        _caption(
          c,
          widget.preview != null
              ? (de
                    ? 'Zähle Stücke oder vergleiche Flächen mit einer gewogenen Portion. Das Bild bleibt nur für diesen Entwurf im Speicher.'
                    : 'Count pieces or compare areas with a weighed portion. The image stays in memory only for this draft.')
              : de
              ? 'Das Foto misst keine verzehrte Menge. Prüfe den Vorschlag oder gib deine Menge selbst ein.'
              : 'The photo cannot measure what you ate. Check a suggestion or enter your own amount.',
        ),
        if (widget.references.isNotEmpty)
          _group(c, [
            _caption(
              c,
              de
                  ? 'Vom Etikett · Vergleiche Zahl und Einheit mit der Packung.'
                  : 'From the label · Check the number and unit against the pack.',
            ),
            for (final (index, item) in widget.references.indexed)
              TextButton(
                key: ValueKey('food-use-label-$index'),
                onPressed: () => _useLabel(item),
                child: Text(
                  [
                    '“${item.line}”',
                    if (item.unit == 'g' || item.unit == 'ml')
                      de ? 'Als Bezugsmaß' : 'Use as reference'
                    else
                      de ? 'Anzahl bearbeiten' : 'Edit count',
                    _foodAmount(c, item.amount, item.unit),
                  ].join(' · '),
                ),
              ),
          ]),
        if (_historyFailed)
          _caption(c, de ? 'Verlauf nicht verfügbar.' : 'History unavailable.'),
        if (_previous case final previous?)
          _group(c, [
            _caption(
              c,
              de
                  ? 'Zuletzt bestätigt am ${previous.date} · Vorschlag aus deinem Verlauf'
                  : 'Last confirmed on ${previous.date} · Suggestion from your history',
            ),
            TextButton(
              key: const ValueKey('food-use-history-amount'),
              onPressed: () => setState(() {
                _usingReference = false;
                _estimate = null;
                _unit = previous.unit;
                _amount.text = _input(previous.amount);
              }),
              child: Text(
                [
                  _foodAmount(c, previous.amount, previous.unit),
                  de ? 'als Entwurf verwenden' : 'use as draft',
                ].join(' · '),
              ),
            ),
          ]),
      ],
      Wrap(
        spacing: S.x2,
        runSpacing: S.x1,
        children: [
          for (final reference in [false, true])
            HealthChoice(
              key: ValueKey('food-reference-$reference'),
              label: Text(
                reference
                    ? (de ? 'Mit Bezugsmaß' : 'Use a reference')
                    : (de ? 'Direkt' : 'Direct'),
              ),
              selected: _usingReference == reference,
              onSelected: (_) => setState(() {
                if (reference == _usingReference) return;
                _usingReference = reference;
              }),
            ),
        ],
      ),
      if (_usingReference)
        _caption(
          c,
          de
              ? 'Gib z. B. das Gewicht eines Bechers und die gegessene Anzahl ein. Für einen halben Becher gib 0,5 ein.'
              : 'Enter a reference such as the weight of one pot and how many you ate. For half a pot enter 0.5.',
        ),
      Wrap(
        spacing: S.x2,
        runSpacing: S.x1,
        children: [
          for (final unit in units)
            HealthChoice(
              key: ValueKey('food-unit-$unit'),
              label: Text(foodUnitLabel(unit, 1, de: de)),
              selected: _activeUnit == unit,
              onSelected: (_) => setState(() {
                if (_usingReference) {
                  _referenceUnit = unit;
                } else {
                  // A marked piece count must never become grams by toggling
                  // a chip. Ask for the amount in the newly selected unit.
                  if (_unit != unit && (widget.photo || _estimate != null)) {
                    _estimate = null;
                    _amount.clear();
                  }
                  _unit = unit;
                }
              }),
            ),
        ],
      ),
      if (_usingReference) ...[
        _number(
          _reference,
          de
              ? 'Bezugsmenge ($_referenceUnit)'
              : 'Reference amount ($_referenceUnit)',
        ),
        _number(_factor, de ? 'Anzahl oder Anteil' : 'Count or fraction'),
      ] else
        _number(_amount, de ? 'Verzehrte Menge' : 'Amount eaten'),
      ListenableBuilder(
        key: _reviewKey,
        listenable: Listenable.merge([_amount, _reference, _factor]),
        builder: (_, _) {
          final value = _value;
          final estimated =
              !_usingReference &&
              _unit == 'g' &&
              value != null &&
              value == _estimate;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: S.x3,
            children: [
              Semantics(
                liveRegion: true,
                child: _caption(
                  c,
                  value == null
                      ? (de
                            ? 'Bitte positive Mengen eingeben.'
                            : 'Enter positive amounts.')
                      : [
                          if (estimated)
                            de
                                ? 'Aus dem Foto geschätzt'
                                : 'Estimated from photo',
                          if (_usingReference)
                            '${_foodAmount(c, Typed.of(_reference.text).value!, _activeUnit)} × ${_foodNumber(c, Typed.of(_factor.text).value!)} = ${_foodAmount(c, value, _activeUnit)}'
                          else
                            _foodAmount(c, value, _activeUnit),
                          de
                              ? 'Nährwerte bleiben unverändert.'
                              : 'Nutrients stay unchanged.',
                        ].join(' · '),
                ),
              ),
              BigButton(
                de ? 'Menge übernehmen' : 'Use amount',
                color: C.domFood,
                onTap: value == null
                    ? null
                    : () => Navigator.pop<_QuantityEdit>(c, (
                        estimated: estimated,
                        portion: (
                          name: widget.name,
                          amount: value,
                          unit: _activeUnit,
                        ),
                      )),
              ),
            ],
          );
        },
      ),
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.pop<_QuantityEdit>(c, (
            portion: null,
            estimated: false,
          )),
          child: Text(de ? 'Menge entfernen' : 'Remove amount'),
        ),
    ]);
  }
}
