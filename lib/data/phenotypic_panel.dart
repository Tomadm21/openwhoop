import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:openstrap_analytics/edge.dart';
import 'package:sqflite/sqflite.dart';

import '../import/journal_csv_import.dart' show isValidDayLabel;
import 'day_label.dart';
import 'db.dart';
import 'lab_catalogue.dart';

/// Reuse catalogue markers where their identity matches exactly. New
/// definitions use a reserved namespace, never inferred custom label aliases.
extension PanelMarker on PhenoInput {
  String get marker => switch (this) {
    PhenoInput.fastingGlucose => 'glucose_fasting',
    PhenoInput.creatinine => 'creatinine',
    PhenoInput.age => 'pheno_age_at_draw',
    PhenoInput.lymphocytes => 'pheno_lymphocyte_percent',
    PhenoInput.rdwCv => 'pheno_rdw_cv',
    PhenoInput.alkalinePhosphatase => 'pheno_alp',
    PhenoInput.whiteCells => 'pheno_wbc',
    PhenoInput.albumin => 'pheno_albumin',
    PhenoInput.mcv => 'pheno_mcv',
    PhenoInput.crp => 'pheno_crp',
  };

  String label(bool de) => switch (this) {
    PhenoInput.age => de ? 'Alter bei der Blutentnahme' : 'Age at blood draw',
    PhenoInput.albumin => 'Albumin',
    PhenoInput.creatinine => de ? 'Kreatinin' : 'Creatinine',
    PhenoInput.fastingGlucose => de ? 'Nüchternglukose' : 'Fasting glucose',
    PhenoInput.crp => 'CRP',
    PhenoInput.lymphocytes =>
      de ? 'Lymphozytenanteil' : 'Lymphocyte percentage',
    PhenoInput.mcv =>
      de ? 'Mittleres Zellvolumen (MCV)' : 'Mean cell volume (MCV)',
    PhenoInput.rdwCv =>
      de
          ? 'Erythrozytenverteilungsbreite (RDW-CV)'
          : 'Red cell distribution width (RDW-CV)',
    PhenoInput.alkalinePhosphatase =>
      de ? 'Alkalische Phosphatase' : 'Alkaline phosphatase',
    PhenoInput.whiteCells => de ? 'Leukozyten' : 'White blood cells',
  };

  LabCategory get category => switch (this) {
    PhenoInput.crp => LabCategory.inflammation,
    PhenoInput.albumin || PhenoInput.alkalinePhosphatase => LabCategory.organ,
    PhenoInput.age => LabCategory.metabolic,
    _ => LabCategory.blood,
  };
}

typedef _Row = Map<String, Object?>;

class PhenotypicPanel {
  PhenotypicPanel._(this.date, this._rows);
  factory PhenotypicPanel.empty(String date) => PhenotypicPanel._(date, {});

  final String date;
  final Map<String, _Row> _rows;
  static final _known = {'crp_hs', for (final f in PhenoInput.values) f.marker};

  static Future<List<PhenotypicPanel>> load() async {
    final days = <String, PhenotypicPanel>{};
    final today = todayLabel();
    for (final row in await LocalDb.labResults()) {
      final date = row['taken_on'];
      final marker = row['marker'];
      if (date is! String ||
          !isValidDayLabel(date) ||
          date.compareTo(today) > 0 ||
          marker is! String ||
          !_known.contains(marker)) {
        continue;
      }
      days.putIfAbsent(date, () => PhenotypicPanel.empty(date))._rows[marker] =
          row;
    }
    return days.values.toList(); // labResults orders newest first.
  }

  bool get hs => _rows.containsKey('crp_hs');
  bool get ambiguous => hs && _rows.containsKey(PhenoInput.crp.marker);
  _Row? _row(PhenoInput f) =>
      _rows[f == PhenoInput.crp && hs ? 'crp_hs' : f.marker];
  bool has(PhenoInput f) => _row(f) != null;

  PhenoReading? reading(PhenoInput f) {
    final row = _row(f);
    if (row == null) return null;
    final value = row['value'];
    return (
      value: value is num ? value.toDouble() : double.nan,
      unit: row['unit'] as String? ?? '',
    );
  }

  late final readings = Map<PhenoInput, PhenoReading>.unmodifiable({
    for (final f in PhenoInput.values) f: ?reading(f),
  });
  late final missing = [
    for (final f in PhenoInput.values)
      if (!has(f)) f,
  ];
  late final invalid = [
    for (final f in readings.keys)
      if (f.normalize(readings[f]) == null) f,
  ];

  // The DB identifies draws by day only. Bind explicit single-draw/fasting
  // confirmation to these exact inputs, including units, date and CRP type.
  // A later correction/import must not quietly combine different reports.
  static const _prefix = 'PhenoAge panel v1 ';
  String _confirmation(
    Map<PhenoInput, PhenoReading> values,
    bool highSensitivity,
  ) {
    final data = jsonEncode([
      date,
      highSensitivity,
      for (final f in PhenoInput.values)
        [f.marker, values[f]!.value, values[f]!.unit],
    ]);
    return '$_prefix${sha256.convert(utf8.encode(data))}';
  }

  bool get complete => !ambiguous && missing.isEmpty && invalid.isEmpty;
  late final confirmed =
      complete &&
      (_row(PhenoInput.age)!['note'] as String)
          .split('\n')
          .contains(_confirmation(readings, hs));
  late final double? estimate = confirmed ? phenotypicAge(readings) : null;

  /// Save ten raw values and the confirmation atomically. Preserve notes
  /// and refuse to overwrite a competing edit while the form was open.
  Future<void> save(
    Map<PhenoInput, PhenoReading> draft, {
    required bool highSensitivity,
    required bool de,
  }) async {
    final values = Map.of(draft);
    if (!isValidDayLabel(date) ||
        date.compareTo(todayLabel()) > 0 ||
        ambiguous ||
        (has(PhenoInput.crp) && hs != highSensitivity) ||
        phenotypicAge(values) == null) {
      throw ArgumentError('Invalid panel');
    }
    final db = await LocalDb.instance;
    await db.transaction((tx) async {
      final fresh = await tx.query(
        'lab_result',
        where: 'taken_on = ?',
        whereArgs: [date],
      );
      final current = {for (final row in fresh) row['marker']: row};
      if (_known.any((key) => !mapEquals(_rows[key], current[key]))) {
        throw StateError('Panel changed');
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final f in PhenoInput.values) {
        final key = f == PhenoInput.crp && highSensitivity
            ? 'crp_hs'
            : f.marker;
        final r = values[f]!;
        if (!kLabMarkersByKey.containsKey(key)) {
          await tx.insert('lab_marker_def', {
            'key': key,
            'label': f.label(de),
            'unit': r.unit,
            'category': f.category.name,
            'decimals': f == PhenoInput.age ? 0 : 3,
            'created_at': now,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        var note = _rows[key]?['note'] as String? ?? '';
        if (f == PhenoInput.age) {
          final prior = note
              .split('\n')
              .where(
                (s) => !RegExp(r'^PhenoAge panel v1 [0-9a-f]{64}$').hasMatch(s),
              );
          note = [
            if (note.isNotEmpty) ...prior,
            _confirmation(values, highSensitivity),
          ].join('\n');
        } else if (reading(f) == r) {
          continue;
        }
        await tx.insert('lab_result', {
          'marker': key,
          'taken_on': date,
          'value': r.value,
          'unit': r.unit,
          'note': note,
          'updated_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }
}
