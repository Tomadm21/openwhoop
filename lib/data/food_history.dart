import 'package:sqflite/sqflite.dart';

import 'nutrition_store.dart';

enum FoodHistoryFilter { recent, frequent, favorites }

/// One actual logged portion, never an average or a serving from a catalogue.
class FoodHistoryItem {
  const FoodHistoryItem._(this.entry, this.count, this.favorite, this._key);

  final FoodEntry entry;
  final int count;
  final bool favorite;
  final String _key;

  /// A favorite is a name-only local dictionary entry. Its own namespace
  /// keeps barcode cache rows intact. Only foods still in the log can appear.
  Future<void> setFavorite(Database db, bool selected) async {
    if (selected) {
      await db.insert('food_def', {
        'key': _key,
        'label': entry.label,
        'source': 'favorite',
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    } else {
      await db.delete(
        'food_def',
        where: 'key = ? AND source = ?',
        whereArgs: [_key, 'favorite'],
      );
    }
  }

  /// Keep exact values and unknowns. A note belongs to the old occasion.
  FoodEntry forMeal({
    required String date,
    required String meal,
    required int? atTs,
  }) => FoodEntry(
    id: NutritionDb.newId(),
    date: date,
    meal: meal,
    atTs: atTs,
    label: entry.label,
    foodKey: entry.foodKey,
    quantity: entry.quantity,
    unit: entry.unit,
    kcal: entry.kcal,
    proteinG: entry.proteinG,
    carbsG: entry.carbsG,
    fatG: entry.fatG,
    fibreG: entry.fibreG,
    sugarG: entry.sugarG,
    satFatG: entry.satFatG,
    sodiumMg: entry.sodiumMg,
    ironMg: entry.ironMg,
    calciumMg: entry.calciumMg,
    source: FoodSource.repeat,
    confirmed: entry.confirmed,
  );
}

// SQLite's built-in lower() only handles ASCII.
String _fold(String value) =>
    "replace(replace(replace(lower($value), 'Ä', 'ä'), 'Ö', 'ö'), 'Ü', 'ü')";

Future<List<FoodHistoryItem>> foodHistory(
  Database db, {
  required FoodHistoryFilter filter,
  required int limit,
  String query = '',
}) async {
  final search = query.trim().toLowerCase();
  // SQLite takes the bare id from the row owning the single MAX. The sortable
  // timestamp + unique id breaks ties even after imports with non-time ids.
  // This also works on Android SQLite versions without window functions.
  final rows = await db.rawQuery(
    '''
    WITH foods AS (
      SELECT id, COUNT(*) AS uses,
             MAX(printf('%020d:', created_at) || id) AS newest,
             CASE WHEN trim(coalesce(food_key, '')) <> ''
               THEN 'favorite:v1:key:' || food_key
               ELSE 'favorite:v1:name:' || ${_fold('trim(label)')}
             END AS favorite_key
      FROM food_entry
      WHERE trim(label) <> ''
      GROUP BY favorite_key
    )
    SELECT e.*, f.uses, f.favorite_key, d.key IS NOT NULL AS favorite
    FROM foods f JOIN food_entry e ON e.id = f.id
    LEFT JOIN food_def d ON d.key = f.favorite_key AND d.source = 'favorite'
    WHERE 1 = 1
      ${filter == FoodHistoryFilter.frequent ? 'AND f.uses > 1' : ''}
      ${filter == FoodHistoryFilter.favorites ? 'AND d.key IS NOT NULL' : ''}
      ${search.isEmpty ? '' : 'AND instr(${_fold('e.label')}, ?) > 0'}
    ORDER BY ${filter == FoodHistoryFilter.frequent ? 'f.uses DESC,' : ''} f.newest DESC
    LIMIT ?
  ''',
    [if (search.isNotEmpty) search, limit],
  );
  return [
    for (final row in rows)
      FoodHistoryItem._(
        FoodEntry.fromRow(row).sanitised,
        row['uses'] as int,
        row['favorite'] == 1,
        row['favorite_key'] as String,
      ),
  ];
}

/// Recipes can use an older portion even if a newer one has the same label.
/// Keep the occasion for identification in the picker only.
Future<List<FoodEntry>> recipePortions(
  Database db, {
  required int limit,
  String query = '',
}) async {
  final search = query.trim().toLowerCase();
  final rows = await db.query(
    'food_entry',
    where: search.isEmpty
        ? "trim(label) <> ''"
        : "trim(label) <> '' AND instr(${_fold('label')}, ?) > 0",
    whereArgs: search.isEmpty ? null : [search],
    orderBy: 'date DESC, at_ts DESC, created_at DESC, id DESC',
    limit: limit,
  );
  return [for (final row in rows) FoodEntry.fromRow(row).sanitised];
}

/// Only an explicitly confirmed amount can be proposed for a selected photo
/// label. Multiple food identities or incompatible units make it ambiguous.
/// Return no notes, nutrient values or barcode to the proposal UI.
Future<({double amount, String unit, String date})?> confirmedFoodPortion(
  Database db, {
  required String name,
  required String date,
  required int? atTs,
}) async {
  final label = name.trim().toLowerCase();
  if (label.isEmpty) return null;
  final rows = await db.rawQuery(
    '''
    WITH matches AS (
      SELECT date, at_ts, created_at, id, quantity, unit, coalesce(food_key, '') AS identity_key
      FROM food_entry
      WHERE confirmed = 1 AND quantity > 0 AND typeof(quantity) IN ('integer', 'real')
        AND ${_fold('trim(label)')} = ?
        AND (date < ? OR (date = ? AND (at_ts IS NULL OR at_ts <= ?)))
    )
    SELECT date, quantity, unit FROM matches
    WHERE (SELECT COUNT(*) FROM (SELECT DISTINCT identity_key, unit FROM matches)) = 1
    ORDER BY date DESC, at_ts DESC, created_at DESC, id DESC
    LIMIT 1
  ''',
    [label, date, date, atTs],
  );
  if (rows.isEmpty) return null;
  final row = rows.single;
  final value = (row['quantity'] as num).toDouble();
  if (!value.isFinite || value <= 0) return null;
  return (
    amount: value,
    unit: row['unit'] as String,
    date: row['date'] as String,
  );
}
