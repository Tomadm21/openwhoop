import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

from tool.whoop_agreement import read_copy


class AgreementTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "copy #1.db"
        self.db = sqlite3.connect(self.path)
        self.addCleanup(self.db.close)
        self.db.executescript("""
          CREATE TABLE day_result(day_id,algo_version,payload_json,finalized,skipped,partial);
          CREATE TABLE metric_series_version(date,algo_version,device_family,source);
          CREATE TABLE whoop_context(date,field,value);
        """)

    def add(self, n, *, version=141, stamp=None, source="band", device="gen5",
            flags=(1, 0, 0), payload=None, ref=None):
        day = f"2026-03-{n:02}"
        self.db.execute("INSERT INTO day_result VALUES(?,?,?,?,?,?)",
                        (day, version, json.dumps(payload), *flags))
        self.db.execute("INSERT INTO metric_series_version VALUES(?,?,?,?)",
                        (day, stamp or version, device, source))
        for key, value in (ref or {}).items():
            self.db.execute("INSERT INTO whoop_context VALUES(?,?,?)", (day, key, value))
        self.db.commit()

    def test_matched_days_and_missing_values(self):
        self.add(28, payload={"scalars": {"strain": 0, "rhr": 50, "efficiency": 93}},
                 ref={"strain": 3, "rhr": 48, "performance": 80})
        self.add(29, payload={"scalars": {"strain": 4, "rhr": 45, "rmssd": -1}},
                 ref={"strain": 3, "rhr": 52, "rmssd": 33, "effPct": 93})
        self.add(30, payload={"scalars": {"strain": 8}}, ref={"strain": 22})
        before = self.path.read_bytes()
        result = read_copy(self.path)
        self.assertEqual(self.path.read_bytes(), before)
        m = result["groups"][0]["metrics"]
        self.assertEqual(m["strain"]["paired"], 2)
        self.assertEqual(m["strain"]["mean_absolute_difference"], 2)
        self.assertEqual(m["strain"]["mean_edge_minus_whoop"], -1)
        self.assertEqual(m["rhr"]["median_absolute_difference"], 4.5)
        self.assertIsNone(m["rmssd"]["mean_absolute_difference"])
        self.assertEqual(m["effPct"]["paired"], 0)
        self.assertNotIn("2026-03", json.dumps(result))

    def test_provenance_finality_and_version_separation(self):
        for i, kwargs in enumerate([{"source": "whoop_export"}, {"source": None},
                                    {"stamp": 140}, {"device": None}, {"flags": (0, 0, 0)},
                                    {"flags": (1, 1, 0)}, {"flags": (1, 0, 1)},
                                    {"version": 140}, {"device": "gen4"}, {}], 1):
            self.add(i, payload={"scalars": {"rhr": 53}}, ref={"rhr": 51}, **kwargs)
        self.add(11, payload={"scalars": {}, "source": "whoop_export"})
        self.add(12, payload=[])
        result = read_copy(self.path)
        self.assertEqual(result["rejected_payloads"], 2)
        self.assertEqual([x["eligible_days"] for x in result["groups"]], [1, 1, 1])

    def test_daily_changes_separate_rounding_gaps_and_versions(self):
        for day, edge, whoop in [
                (1, 50, 45), (2, 54, 46), (3, 53, 47), (4, 53, 47),
                (5, 53, 48), (6, 51, 48), (7, None, 47), (8, 54, 49),
                (10, 55, 50)]:
            self.add(day, payload={"scalars": {"rhr": edge}}, ref={"rhr": whoop})
        self.add(11, payload={"scalars": {"rhr": 58}}, ref={"rhr": 53}, version=142)
        self.add(12, payload={"scalars": {"rhr": 59}}, ref={"rhr": 54},
                 version=142, device="gen4")
        groups = read_copy(self.path)["groups"]
        changes = [g["metrics"]["rhr"]["daily_changes"] for g in groups]
        self.assertEqual(changes[0], {
            "paired_intervals": 5, "same_direction": 1, "opposite_direction": 1,
            "both_flat": 1, "edge_flat_only": 1, "whoop_flat_only": 1,
            "mean_absolute_change_difference": 1.6,
        })
        for item in changes[1:]:
            self.assertEqual(item["paired_intervals"], 0)
            self.assertIsNone(item["mean_absolute_change_difference"])
        self.assertNotIn("2026-03", json.dumps(groups))

    def test_constant_offset_can_preserve_day_to_day_changes(self):
        for day, value in [(28, 50), (29, 47), (30, 55)]:
            self.add(day, payload={"scalars": {"readiness": value + 5}},
                     ref={"recovery": value})
        metric = read_copy(self.path)["groups"][0]["metrics"]["recovery"]
        self.assertEqual(metric["mean_absolute_difference"], 5)
        self.assertEqual(metric["daily_changes"]["same_direction"], 2)
        self.assertEqual(metric["daily_changes"]["mean_absolute_change_difference"], 0)

    def test_unmatched_export_days_are_counted_without_guessing_a_device(self):
        self.add(1, payload={"scalars": {"rhr": 55}}, ref={"rhr": 49})
        self.add(2, payload={"scalars": {"rhr": 0}}, ref={"rhr": 52})
        self.add(3, source="whoop_export", payload={"scalars": {"rhr": 50}}, ref={"rhr": 50})
        self.add(4, payload={"scalars": {"rhr": 54}}, ref={"rhr": 0})
        self.db.executemany("INSERT INTO whoop_context VALUES(?,?,?)", [
            ("2026-03-05", "rhr", 53), ("2026-02-31", "rhr", 57),
            ("2026-03-05", "journal/private", 1), ("2026-03-06", "effPct", 75),
        ])
        self.db.commit()
        result = read_copy(self.path)
        self.assertEqual(result["reference_coverage"]["rhr"], {
            "export_days": 4, "without_eligible_edge_day": 2,
            "missing_edge_reading": 1, "paired_days": 1,
        })
        self.assertEqual(result["reference_coverage"]["effPct"]["without_eligible_edge_day"], 1)
        self.assertNotIn("2026-", json.dumps(result))
        self.assertNotIn("private", json.dumps(result))

    def test_only_automatic_windows_with_both_boundaries_are_compared(self):
        def add(i, start, end, source="auto", wake=1600, device="gen5"):
            self.add(i, payload={"scalars": {}, "sleep_source": source,
                                 "sleep": {"window": {"value": {
                                     "onset_ms": start, "offset_ms": end}}}},
                     ref={"sleepOnset": 1000, "sleepWake": wake}, device=device)
        add(1, 1100000, 1700000)
        add(2, 1000000, 1600000, "manual")
        add(3, 1000000, 1600000, wake=None)
        add(4, 1700000, 1600000)
        add(5, 1700000, 1800000, device="gen4")
        add(6, None, 1600000)
        add(7, 1000000, 1600000, "whoop_export")
        add(8, 900000, 1550000, "auto_fallback")
        add(9, 1100000, 1650000, "auto_fallback")
        groups = read_copy(self.path)["groups"]
        fallback = groups[1]["hr_fallback_sleep_windows"]
        self.assertEqual(fallback["paired"], 2)
        self.assertEqual(fallback["mean_onset_edge_minus_whoop_sec"], 0)
        self.assertEqual(fallback["mean_absolute_onset_difference_sec"], 100)
        self.assertEqual(fallback["mean_absolute_wake_difference_sec"], 50)
        self.assertIsNone(groups[0]["hr_fallback_sleep_windows"]["mean_absolute_wake_difference_sec"])
        four, five = [g["automatic_sleep_windows"] for g in groups]
        self.assertEqual(four["non_overlapping"], 1)
        self.assertEqual(four["mean_intersection_over_union_pct"], 0)
        self.assertEqual(five["paired"], 1)
        self.assertEqual(five["mean_intersection_over_union_pct"], 71.429)
        self.assertEqual(five["mean_onset_edge_minus_whoop_sec"], 100)
        self.assertEqual(five["mean_wake_edge_minus_whoop_sec"], 100)

    def test_empty_and_missing_database(self):
        self.assertEqual(read_copy(self.path)["groups"], [])
        other = self.path.with_name("missing.db")
        with self.assertRaises(sqlite3.OperationalError):
            read_copy(other)
        self.assertFalse(other.exists())
