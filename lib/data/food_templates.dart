import 'dart:convert';

import 'package:openstrap_analytics/edge.dart' show scaleNutrient;
import 'package:shared_preferences/shared_preferences.dart';

import 'nutrition_store.dart';

const foodTemplatesKey = 'nutrition.templates.v1';

bool _positive(double value) => value.isFinite && value > 0;

const _nutrients = [
  'kcal',
  'protein_g',
  'carbs_g',
  'fat_g',
  'fibre_g',
  'sugar_g',
  'sat_fat_g',
  'sodium_mg',
  'iron_mg',
  'calcium_mg',
];

/// One actual portion. Do not copy the date, note or time of the original meal
/// to the user's library. A missing weight still allows e.g. half a logged bowl.
class FoodIngredient {
  FoodIngredient(FoodEntry entry, {this.factor = 1}) : food = entry.sanitised {
    if (!_positive(factor) ||
        food.label.trim().isEmpty ||
        (food.quantity != null && !_positive(food.quantity!)) ||
        _nutrients.any((key) {
          final v = values[key] as double?;
          return v != null && (!v.isFinite || v < 0);
        })) {
      throw const FormatException('Invalid ingredient');
    }
  }

  final FoodEntry food;
  final double factor;
  late final Map<String, Object?> values = Map.unmodifiable(food.toRow(0));

  Map<String, Object?> toJson() => {
    'factor': factor,
    for (final k in [
      'label',
      'quantity',
      'unit',
      'source',
      'confirmed',
      ..._nutrients,
    ])
      k: values[k],
  };

  factory FoodIngredient.fromJson(Map<String, dynamic> row) => FoodIngredient(
    FoodEntry.fromRow({...row, 'id': '', 'date': '', 'meal': ''}),
    factor: (row['factor'] as num).toDouble(),
  );
}

/// A recipe yields servings. A personal food describes one reference amount
/// (grams or millilitres). The amount requested uses that same unit.
class FoodTemplate {
  FoodTemplate({
    required this.id,
    required this.label,
    required this.yieldAmount,
    required List<FoodIngredient> ingredients,
    this.unit = 'portion',
  }) : ingredients = List.unmodifiable(ingredients) {
    if (id.isEmpty ||
        label.trim().isEmpty ||
        ingredients.isEmpty ||
        !_positive(yieldAmount) ||
        (!isRecipe &&
            (!const ['g', 'ml'].contains(unit) ||
                ingredients.length != 1 ||
                ingredients.single.factor != 1 ||
                ingredients.single.food.quantity != yieldAmount ||
                ingredients.single.food.unit != unit))) {
      throw const FormatException('Invalid food template');
    }
  }

  final String id, label, unit;
  final double yieldAmount;
  final List<FoodIngredient> ingredients;
  bool get isRecipe => unit == 'portion';
  bool get hasBarcode =>
      ingredients.any((i) => i.food.source == FoodSource.barcode);

  /// Preview and persistence share this calculation. A partial sum would
  /// become a falsely complete nutrient when stored in a single food_entry.
  FoodEntry forMeal({
    required double amount,
    required String date,
    required String meal,
    required int? atTs,
  }) {
    if (!_positive(amount) || !_positive(amount / yieldAmount)) {
      throw const FormatException('Invalid amount');
    }
    double? total(String key) {
      var result = 0.0;
      for (final ingredient in ingredients) {
        final value = ingredient.values[key] as double?;
        if (value == null) return null;
        result += value * ingredient.factor;
      }
      final scaled = scaleNutrient(result, amount: amount, reference: yieldAmount);
      if (scaled == null) throw const FormatException('Invalid total');
      return scaled;
    }

    return FoodEntry.fromRow({
      'id': NutritionDb.newId(),
      'date': date,
      'meal': meal,
      'at_ts': atTs,
      'label': label,
      'quantity': amount,
      'unit': unit,
      'food_key': '${isRecipe ? "recipe" : "personal"}:v1:$id',
      'source': FoodSource.manual.name,
      'confirmed': 1,
      for (final key in _nutrients) key: total(key),
    });
  }

  String encode() => jsonEncode({
    'id': id,
    'label': label,
    'unit': unit,
    'yield': yieldAmount,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
  });

  factory FoodTemplate.decode(String raw) {
    final row = jsonDecode(raw) as Map<String, dynamic>;
    return FoodTemplate(
      id: row['id'] as String,
      label: row['label'] as String,
      unit: row['unit'] as String,
      yieldAmount: (row['yield'] as num).toDouble(),
      ingredients: [
        for (final i in row['ingredients'] as List)
          FoodIngredient.fromJson(i as Map<String, dynamic>),
      ],
    );
  }
}

class FoodLibrary {
  static Future<List<FoodTemplate>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(foodTemplatesKey) ?? const [])
        .map(FoodTemplate.decode)
        .toList();
  }

  static Future<void> save(FoodTemplate item) => _change(item.id, item);

  static Future<void> remove(String id) => _change(id, null);

  static bool _saving = false;
  static Future<void> _change(String id, FoodTemplate? item) async {
    if (_saving) throw StateError('Library busy');
    _saving = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final items = await load();
      items.removeWhere((i) => i.id == id);
      if (item != null) items.insert(0, item);
      try {
        if (!await prefs.setStringList(
          foodTemplatesKey,
          items.map((i) => i.encode()).toList(),
        )) {
          throw StateError('Library save failed');
        }
      } catch (_) {
        // The plugin updates its cache before the platform acknowledges it.
        await prefs.reload();
        rethrow;
      }
    } finally {
      _saving = false;
    }
  }
}
