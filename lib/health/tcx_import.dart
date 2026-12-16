import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:xml/xml.dart';
import '../data/db.dart';
import 'health_workout_import.dart';

const maxTcxBytes = 6 * 1024 * 1024;

// Parse only the summary of each Activity. No coordinates, creator, notes or
// point samples leave the worker. Use the actual final recorded timestamp.
Future<List<ImportedWorkoutRow>> readTcx(String path) => Isolate.run(() async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in File(path).openRead(0, maxTcxBytes + 1)) {
    bytes.add(chunk);
  }
  if (bytes.length > maxTcxBytes) throw const FormatException();
  return parseTcx(utf8.decode(bytes.takeBytes()));
});

int _seconds(String? value) {
  final t = DateTime.tryParse(value?.trim() ?? '');
  if (t == null || !t.isUtc) throw const FormatException();
  return t.millisecondsSinceEpoch ~/ 1000;
}

List<ImportedWorkoutRow> parseTcx(String text) {
  if (text.contains('<!DOCTYPE') || text.contains('<!ENTITY')) {
    throw const FormatException();
  }
  final root = XmlDocument.parse(text).rootElement;
  if (root.name.local != 'TrainingCenterDatabase') {
    throw const FormatException();
  }
  final rows = <String, ImportedWorkoutRow>{};
  for (final activity
      in root
          .findElements('Activities', namespace: '*')
          .expand((a) => a.findElements('Activity', namespace: '*'))) {
    final kind = switch (activity.getAttribute('Sport')) {
      'Running' => 'RUNNING',
      'Biking' => 'CYCLING',
      'Other' => 'OTHER',
      _ => throw const FormatException(),
    };
    final laps = activity.findElements('Lap', namespace: '*').toList();
    if (laps.isEmpty) throw const FormatException();
    final start = _seconds(laps.first.getAttribute('StartTime'));
    final times = laps.last
        .findElements('Track', namespace: '*')
        .expand((e) => e.findElements('Trackpoint', namespace: '*'))
        .expand((e) => e.findElements('Time', namespace: '*'));
    if (times.isEmpty) throw const FormatException();
    final end = _seconds(times.last.innerText);
    if (end <= start) throw const FormatException();
    double? total(String field) {
      var sum = 0.0;
      for (final lap in laps) {
        final raw = lap.getElement(field, namespace: '*')?.innerText;
        if (raw == null) return null;
        final n = double.tryParse(raw);
        if (n == null || n < 0 || !(sum + n).isFinite) {
          throw const FormatException();
        }
        sum += n;
      }
      return sum;
    }

    final id = 'tcx:$start:$kind';
    rows[id] = ImportedWorkoutRow(
      uuid: id,
      startTs: start,
      endTs: end,
      kind: kind,
      source: 'TCX',
      distanceM: total('DistanceMeters'),
      energyKcal: total('Calories'),
    );
  }
  if (rows.isEmpty) throw const FormatException();
  return rows.values.toList();
}

Future<int> saveTcx(List<ImportedWorkoutRow> rows) async {
  final deleted = await deletedUuids();
  return LocalDb.putImportedWorkouts([
    for (final r in rows)
      if (!deleted.contains(r.uuid)) r.toRow(),
  ]);
}
