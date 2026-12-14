import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sqflite/sqflite.dart';

import 'day_label.dart';
import 'nutrition_store.dart';

/// Unlike the product history, a meal includes every portion, even duplicates.
List<FoodEntry> yesterdayMeal(NutritionWindow week, String today, String meal) {
  final yesterday = dayLabelBefore(today, 1);
  return [
    for (final day in week.days)
      if (day.date == yesterday)
        for (final entry in day.mealEntries(meal)) entry.sanitised,
  ];
}

/// Return false if the day or the source slot changed during the preview.
/// A failed insert rolls back the entire meal and never replaces an existing id.
Future<bool> addYesterdayMeal(
  Database db,
  List<FoodEntry> preview,
) => db.transaction((tx) async {
  if (preview.isEmpty) return false;
  final today = todayLabel();
  final yesterday = dayLabelBefore(today, 1);
  final meal = preview.first.meal;
  if (!kMeals.contains(meal) || preview.first.date != yesterday) return false;
  final rows = await tx.query(
    'food_entry',
    where: 'date = ? AND meal = ?',
    whereArgs: [yesterday, meal],
  );
  if (rows.length != preview.length) return false;
  final byId = {
    for (final row in rows) row['id']: FoodEntry.fromRow(row).sanitised,
  };
  for (final entry in preview) {
    final current = byId.remove(entry.id);
    if (current == null || !mapEquals(current.toRow(0), entry.toRow(0))) {
      return false;
    }
  }

  // Match FoodHistoryItem.forMeal: retain exact portions, nutrients, unknowns
  // and confirmation. Neither a time nor a note was given for today.
  final now = DateTime.now();
  if (todayLabel(now) != today) return false;
  final id = NutritionDb.newId();
  final batch = tx.batch();
  for (final (index, entry) in preview.indexed) {
    batch.insert('food_entry', {
      ...entry.sanitised.toRow(now.millisecondsSinceEpoch),
      'id': '${id}_$index',
      'date': today,
      'at_ts': null,
      'source': FoodSource.repeat.name,
      'note': '',
    });
  }
  await batch.commit(noResult: true);
  return true;
});
