import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/calendar_entries.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/ui2/screens/studio_calendar.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/guide_r2_scenes.dart' show r2OpenDb;
import 'support/live_guide_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sunday = DateTime(2026, 3, 29);
  setUpAll(() async {
    await r2OpenDb('calendar-markers.db');
    final db = await LocalDb.instance;
    for (final (day, status) in [
      (23, 'done'),
      (24, 'live'),
      (25, 'done'),
      (26, 'done'),
      (29, 'done'),
      (30, 'done'),
    ]) {
      final ts = DateTime(2026, 3, day, 23, 55).millisecondsSinceEpoch ~/ 1000;
      await db.insert('sessions', {
        'id': 'sample-$day',
        'start_ts': ts,
        'end_ts': status == 'live' ? null : ts + 600,
        'type': 'walking',
        'status': status,
        'created_at': ts,
        'private': day == 25 ? 1 : 0,
      });
    }
  });
  tearDownAll(LocalDb.close);

  test(
    'local start dates, unfinished records, privacy and midnight boundaries',
    () async {
      final rows = await calendarEntries(
        await LocalDb.instance,
        sunday,
        meals: false,
        now: DateTime(2026, 3, 30, 0, 15),
      );
      expect(rows['2026-03-23']!.single.done, isTrue);
      expect(rows['2026-03-24']!.single.done, isFalse);
      expect(rows.containsKey('2026-03-25'), isFalse);
      expect(rows['2026-03-29']!.single.done, isTrue);
      expect(rows.containsKey('2026-03-30'), isFalse);
    },
  );

  testWidgets('a completed day replaces its number and keeps its date and tap', (
    t,
  ) async {
    DateTime? picked;
    final app = await pumpLiveGuideApp(
      t,
      locale: const Locale('de'),
      brightness: Brightness.dark,
      home: Scaffold(
        body: studioCalendar(
          selected: sunday,
          last: sunday,
          onDay: (d) => picked = d,
          marks: (d) =>
              d.day == 27 ? [(label: 'Kraft geplant', color: C.domMove)] : [],
        ),
      ),
    );
    try {
      await settleLiveGuide(t, frames: 14);
      Finder check(int d) => find.byKey(ValueKey('calendar-check-2026-03-$d'));
      expect(t.widget<HealthIcon>(check(29)).color, P(true).onInk);
      expect(t.widget<HealthIcon>(check(23)).color, P(true).on(C.green));
      for (final d in [24, 25, 27, 28]) {
        expect(check(d), findsNothing);
        expect(find.text('$d'), findsOneWidget);
      }
      expect(find.text('23'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('23.*abgeschlossen')),
        findsOneWidget,
      );
      await t.tap(check(23));
      expect(dayLabelOf(picked!), '2026-03-23');
      await t.tap(find.byKey(const ValueKey('calendar-toggle')));
      await settleLiveGuide(t);
      expect(check(23), findsOneWidget);
      expect(check(29), findsOneWidget);
      // The open month stays mounted while a health import arrives or is removed.
      final start = DateTime(2026, 3, 28, 12).millisecondsSinceEpoch ~/ 1000;
      await t.runAsync(
        () => LocalDb.putImportedWorkouts([
          {
            'uuid': 'calendar-import',
            'start_ts': start,
            'end_ts': start + 900,
            'kind': 'walking',
            'source': 'healthkit',
          },
        ]),
      );
      app.state.insightsRevision.value++;
      await settleLiveGuide(t, frames: 14);
      expect(check(28), findsOneWidget);
      expect(find.text('28'), findsNothing);
      await t.runAsync(() => LocalDb.deleteImportedWorkout('calendar-import'));
      app.state.insightsRevision.value++;
      await settleLiveGuide(t, frames: 14);
      expect(check(28), findsNothing);
      expect(find.text('28'), findsOneWidget);
    } finally {
      await t.pumpWidget(const SizedBox());
      app.dispose();
    }
  });
}
