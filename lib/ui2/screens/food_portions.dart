typedef FoodPortion = ({String name, double amount, String unit});

/// Stored units stay stable across language changes. A spoon, piece or slice
/// carries no implied mass, volume or nutritional value.
const foodUnits = [
  'g',
  'ml',
  'portion',
  'piece',
  'slice',
  'tbsp',
  'tsp',
  'cup',
];

String foodUnitLabel(String unit, double amount, {required bool de}) {
  final one = amount == 1;
  return switch (unit) {
    'portion' =>
      de ? (one ? 'Portion' : 'Portionen') : (one ? 'serving' : 'servings'),
    'piece' => de ? 'Stück' : (one ? 'piece' : 'pieces'),
    'slice' => de ? (one ? 'Scheibe' : 'Scheiben') : (one ? 'slice' : 'slices'),
    'tbsp' => de ? 'EL' : 'tbsp',
    'tsp' => de ? 'TL' : 'tsp',
    'cup' => de ? (one ? 'Tasse' : 'Tassen') : (one ? 'cup' : 'cups'),
    _ => unit,
  };
}

const _units = {
  'g': 'g|gramm|grams?',
  'kg': 'kg|kilogramm|kilograms?|kilo',
  'ml': 'ml|milliliters?|millilitres?',
  'l': 'l|liters?|litres?',
  'portion': 'portions?|portionen|servings?',
  'piece': 'stück(?:e)?|pieces?',
  'slice': 'scheiben?|slices?',
  'tbsp': 'el|esslöffel|tbsp|tablespoons?',
  'tsp': 'tl|teelöffel|tsp|teaspoons?',
  'cup': 'tassen?|cups?',
};
final _unitPatterns = _units.map((k, v) => MapEntry(k, RegExp('^(?:$v)\$')));
final _unit = _units.values.join('|');
const _number =
    r'(?:\d{1,5}\s*)?[¼½¾]|(?:\d{1,5}\s+)?[1-9]\d?/[1-9]\d?|\d{1,5}(?:[.,]\d{1,2})?|(?:ein(?:e[rm]?)?\s+)?halb(?:e[rsnm]?)?|half(?: an?)?|ein(?:e[rm]?)?|an?|one|zwei|two|drei|three';
final _amount = '($_number)(?:(?<=\\d|[¼½¾])\\s*|\\s+)($_unit)';
final _prefix = RegExp('^$_amount\\s+(.+)\$', caseSensitive: false);
final _suffix = RegExp('^(.+?)\\s+$_amount\$', caseSensitive: false);
final _multiple = RegExp(
  r'^(\d{1,3})\s*(?:x|×|mal|times)\s*(?=\d)',
  caseSensitive: false,
);
// Without a unit, only a known countable food is safe. For instance,
// "20 kcal bread" or "1 oz milk" must never become pieces.
final _count = RegExp(
  '^($_number)\\s+(äpfel|apfel|bananen?|eier|ei|brötchen|erdbeeren?|tomaten?|kartoffeln?|avocados?|orangen?|karotten?|äpfeln|apples?|bananas?|eggs?|rolls?|strawberr(?:y|ies)|tomato(?:es)?|potato(?:es)?|oranges?|carrots?)\$',
  caseSensitive: false,
);
final _separator = RegExp(
  r'\s+(?:und|and|mit|with)\s+|,(?!\d)|(?<=[a-zäöüß]),(?=\d)|[;\n+]',
  caseSensitive: false,
);
final _of = RegExp(r'^of\s+', caseSensitive: false);
final _name = RegExp(r'^[\p{L}][\p{L}\p{M} ’\x27-]*$', unicode: true);

double _value(String text) {
  final value = text.toLowerCase();
  if (value.contains('half') || value.contains('halb')) return .5;
  if (value == 'zwei' || value == 'two') return 2;
  if (value == 'drei' || value == 'three') return 3;
  if (value.startsWith('ein') || ['a', 'an', 'one'].contains(value)) return 1;
  final fraction = const {'¼': .25, '½': .5, '¾': .75}[value[value.length - 1]];
  if (fraction != null) {
    return (double.tryParse(value.substring(0, value.length - 1)) ?? 0) +
        fraction;
  }
  if (value.contains('/')) {
    final parts = value.split(RegExp(r'\s+|/'));
    return (parts.length == 3 ? double.parse(parts.first) : 0) +
        double.parse(parts[parts.length - 2]) / double.parse(parts.last);
  }
  return double.parse(value.replaceAll(',', '.'));
}

/// Parse all ingredients or none. Preserve decimal commas and never carry a
/// missing unit or amount over from a neighbouring ingredient.
List<FoodPortion> parseFoodPortions(String text) {
  if (text.isEmpty || text.length > 500) return const [];
  final result = <FoodPortion>[];
  for (final raw in text.trim().split(_separator)) {
    final item = raw.trim();
    final multiple = _multiple.firstMatch(item);
    final rest = item.substring(multiple?.end ?? 0);
    final prefix = _prefix.firstMatch(rest);
    final suffix = multiple == null ? _suffix.firstMatch(rest) : null;
    final count = _count.firstMatch(rest);
    if (prefix == null && suffix == null && count == null) return const [];
    final name = (prefix?[3]?.replaceFirst(_of, '') ?? suffix?[1] ?? count![2]!)
        .trim();
    if (name.length > 80 || !_name.hasMatch(name)) return const [];
    final number = prefix?[1] ?? suffix?[2] ?? count![1]!;
    final token = (prefix?[2] ?? suffix?[3] ?? 'piece').toLowerCase();
    final unit = _unitPatterns.entries
        .firstWhere((e) => e.value.hasMatch(token))
        .key;
    final scale = (unit == 'kg' || unit == 'l') ? 1000 : 1;
    final amount = _value(number) * scale * int.parse(multiple?[1] ?? '1');
    if (!amount.isFinite || amount <= 0) return const [];
    result.add((
      name: name,
      amount: amount,
      unit: switch (unit) {
        'kg' => 'g',
        'l' => 'ml',
        _ => unit,
      },
    ));
  }
  return result;
}

/// A single printed reference, never a measurement of consumption. For
/// "4 × 125 g", amount is 125 and the pack count stays in the source line.
typedef FoodLabelAmount = ({
  String line,
  double amount,
  String unit,
  String? name,
});

final _printedAmount = RegExp(
  r'^(?:(\d{1,3})\s*(?:[x×]|(?:stück|pieces?)\s+(?:à|of))\s*)?'
  r'(\d{1,5}(?:[.,]\d{1,2})?)\s*'
  r'(kg|g|ml|l|stück(?:e)?|pieces?|pcs|scheiben?|slices?|portion(?:en|s)?|servings?)\s*℮?$',
  caseSensitive: false,
);
final _printedPrefix = RegExp(
  r'^(?:netto(?:füllmenge|gewicht|inhalt)?|füllmenge|inhalt|net\s*(?:wt\.?|weight|contents?)|'
  r'portionsgröße|portionsgrösse|(?:je |pro |1 )?portion|serving size|(?:per |1 )?serving)'
  r'(?:\s*[:=]\s*|\s+)',
  caseSensitive: false,
);
final _nutritionLine = RegExp(
  r'(?:^|\s)(?:pro|je|per|davon|of which|energy|energie|kcal|kj|brennwert|'
  r'protein\w*|eiwei[ßs]+|fett\w*|fat|carbs?|carbohydrates?|kohlenhydrate?|'
  r'salt|salz|sodium|natrium|sugars?|zucker|fibre|fiber|ballaststoffe?|'
  r'saturated|gesättigte|nährwerte?|nutrition|vitamin\w*|ca|about|approx|'
  r'circa|around|mindestens|bis|to|up to)(?:$|[\s:.,])',
  caseSensitive: false,
);

/// Match whole lines only. Never extract an arbitrary number from a panel,
/// add separate OCR lines together, or assume a count implies a weight.
FoodLabelAmount? parseFoodLabelAmount(String raw) {
  if (raw.length > 100 || raw.contains('\n')) return null;
  final line = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  final prefix = _printedPrefix.firstMatch(line);
  var text = line.substring(prefix?.end ?? 0);
  if (_nutritionLine.hasMatch(text)) return null;
  if (prefix != null && text.startsWith('(') && text.endsWith(')')) {
    text = text.substring(1, text.length - 1).trim();
  }
  final count = _count.firstMatch(text);
  if (count != null && RegExp(r'^\d{1,3}$').hasMatch(count[1]!)) {
    final n = double.parse(count[1]!);
    if (n <= 0) return null;
    return (line: line, amount: n, unit: 'piece', name: count[2]);
  }
  String? name;
  var match = _printedAmount.firstMatch(text);
  if (match == null && prefix == null) {
    // An inline product name can also be chosen as a name in the picker.
    for (final gap in RegExp(' ').allMatches(text)) {
      final left = text.substring(0, gap.start);
      final right = text.substring(gap.end);
      if (_name.hasMatch(left)) {
        match = _printedAmount.firstMatch(right);
        name = left;
      } else if (_name.hasMatch(right)) {
        match = _printedAmount.firstMatch(left);
        name = right;
      }
      if (match != null) break;
    }
  }
  if (name != null && (name.length < 2 || name.endsWith('-'))) return null;
  if (match == null || match[1] != null && int.parse(match[1]!) == 0) {
    return null;
  }
  final token = match[3]!.toLowerCase();
  final unit = token == 'pcs'
      ? 'piece'
      : _unitPatterns.entries.firstWhere((e) => e.value.hasMatch(token)).key;
  final amount = double.parse(match[2]!.replaceAll(',', '.'));
  if (amount <= 0) return null;
  final metric = const {'kg', 'g', 'l', 'ml'}.contains(unit);
  if (!metric && (match[1] != null || amount != amount.roundToDouble())) {
    return null;
  }
  // An isolated 100 g/ml is often just the header of a nutrition table.
  if (prefix == null &&
      name == null &&
      match[1] == null &&
      (unit == 'g' || unit == 'ml') &&
      amount == 100) {
    return null;
  }
  return (
    line: line,
    amount: unit == 'kg' || unit == 'l' ? amount * 1000 : amount,
    unit: switch (unit) {
      'kg' => 'g',
      'l' => 'ml',
      _ => unit,
    },
    name: name,
  );
}

List<FoodLabelAmount> foodLabelAmounts(Iterable<String> lines) {
  final amounts = <(double, String, String?), FoodLabelAmount>{};
  final candidates = lines.take(32).toList();
  // Vision may split the name and grams of a nutrient into separate lines.
  // Keep only explicit package/serving references and printed counts there.
  final panel = candidates.any(_nutritionLine.hasMatch);
  for (final line in candidates) {
    final item = parseFoodLabelAmount(line);
    if (item == null) continue;
    if (panel &&
        item.name == null &&
        (item.unit == 'g' || item.unit == 'ml') &&
        !_printedPrefix.hasMatch(item.line) &&
        _printedAmount.firstMatch(item.line)?[1] == null) {
      continue;
    }
    amounts.putIfAbsent((
      item.amount,
      item.unit,
      item.name?.toLowerCase(),
    ), () => item);
  }
  return amounts.values.take(6).toList();
}
