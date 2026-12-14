import 'day_label.dart';
import 'journal_fields.dart';
import 'local_repository.dart';

/// Transcriptions only. Never feed an imported age into the profile, HR
/// zones, calorie calculations or the WHOOP export table.
enum ReferenceField {
  age('ref_whoop_age', 'WHOOP Age', 'WHOOP Age', '', 0, 150),
  pace('ref_whoop_pace', 'Alterungstempo', 'Pace of aging', '×', -100, 100),
  lean('ref_lean_kg', 'Magermasse', 'Lean mass', 'kg', 0, 400);

  const ReferenceField(
    this.key,
    this.de,
    this.en,
    this.unit,
    this.min,
    this.max,
  );
  final String key, de, en, unit;
  final int min, max;

  bool accepts(double value) =>
      value.isFinite &&
      value >= min &&
      value <= max &&
      (this == pace || value > 0);

  double? read(Map<String, JournalMetricValue> row) {
    final v = row[key]?.value;
    return v != null && accepts(v) ? v : null;
  }

  double? parse(String text) {
    final raw = text.trim().replaceAll(',', '.').replaceAll('−', '-');
    if (!RegExp(r'^[+-]?\d+([.]\d+)?$').hasMatch(raw)) return null;
    final value = double.tryParse(raw);
    return value != null && accepts(value) ? value : null;
  }
}

Future<void> saveReferenceValues(
  LocalRepository repo,
  String date,
  Map<String, JournalMetricValue> original,
  Map<ReferenceField, double?> edits,
) async {
  if (dayLabelBefore(date, 0) != date || date.compareTo(todayLabel()) > 0) {
    throw const FormatException();
  }
  await repo.editJournalMetrics(date, (row) {
    for (final entry in edits.entries) {
      final field = entry.key, v = entry.value;
      if (row[field.key]?.value != original[field.key]?.value) {
        throw StateError('Reading changed');
      }
      if (v == null) {
        row.remove(field.key);
      } else if (field.accepts(v)) {
        row[field.key] = JournalMetricValue(v);
      } else {
        throw const FormatException();
      }
    }
  });
}
