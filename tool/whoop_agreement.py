"""Read-only, same-date agreement audit for an offline Edge database copy.

Reports differences, never accuracy. No daily values or dates leave this tool.
"""
import argparse
from collections import defaultdict
from contextlib import closing
from datetime import date
import json
from math import isfinite
from pathlib import Path
import sqlite3
from statistics import mean, median

# WHOOP context key -> Edge scalar, unit, inclusive bounds (None = open).
FIELDS = {
    "rhr": ("rhr", "bpm", 1, 250),
    "rmssd": ("rmssd", "ms", 0, None),
    "resp": ("resp_rate", "/min", 0, None),
    "recovery": ("readiness", "points", 0, 100),
    "strain": ("strain", "points", 0, 21),
    "asleepMin": ("tst_min", "min", 1, 1440),
    "effPct": ("efficiency", "pp", 0, 100),
    "lightMin": ("light_min", "min", 0, 1440),
    "deepMin": ("deep_min", "min", 0, 1440),
    "remMin": ("rem_min", "min", 0, 1440),
}


def valid(key, value):
    _, _, low, high = FIELDS[key]
    return (type(value) in (float, int) and isfinite(value)
            and low <= value and (high is None or value <= high)
            and (key not in ("resp", "rmssd") or value > 0))


def daily_changes(samples):
    """Compare consecutive pairs within one device family and algorithm version.

    Absolute discrepancies alone cannot tell whether two scores move together.
    Keep unchanged pairs separate to expose the effect of rounded exports.
    """
    counts = dict(same_direction=0, opposite_direction=0, both_flat=0,
                  edge_flat_only=0, whoop_flat_only=0)
    differences = []
    for (prev, a0, b0), (current, a1, b1) in zip(samples, samples[1:]):
        if (current - prev).days != 1:
            continue
        a, b = a1 - a0, b1 - b0
        differences.append(abs(a - b))
        if a == 0 and b == 0:
            kind = "both_flat"
        elif a == 0:
            kind = "edge_flat_only"
        elif b == 0:
            kind = "whoop_flat_only"
        elif (a > 0) == (b > 0):
            kind = "same_direction"
        else:
            kind = "opposite_direction"
        counts[kind] += 1
    return {
        "paired_intervals": len(differences),
        **counts,
        "mean_absolute_change_difference": (
            round(mean(differences), 3) if differences else None),
    }


def reference_days(db):
    """Include export-only dates, which the versioned join cannot see."""
    days = defaultdict(dict)
    for day, key, value in db.execute(
            "SELECT date,field,value FROM whoop_context WHERE field NOT LIKE 'journal/%'"):
        if key in ("sleepOnset", "sleepWake"):
            if type(value) not in (int, float) or not 0 < value <= 253402300799:
                continue
        elif key not in FIELDS or not valid(key, value):
            continue
        try:
            if date.fromisoformat(day).isoformat() != day:
                continue
        except (ValueError, TypeError):
            continue
        days[day][key] = value
    return days


def sleep_overlap(payload, reference):
    """Intersection over union of two actual intervals, without rounding first."""
    if payload.get("sleep_source") not in ("auto", "auto_fallback"):
        return None
    window = payload
    for key in ("sleep", "window", "value"):
        if not isinstance(window, dict):
            return None
        window = window.get(key)
    if not isinstance(window, dict):
        return None
    start, end = window.get("onset_ms"), window.get("offset_ms")
    onset, wake = reference.get("sleepOnset"), reference.get("sleepWake")
    if any(type(t) not in (int, float) or not 0 < t <= 253402300799000
           for t in (start, end, onset, wake)):
        return None
    start, end = start / 1000, end / 1000
    if not (0 < end - start <= 86400 and 0 < wake - onset <= 86400):
        return None
    intersection = max(0, min(end, wake) - max(start, onset))
    union = end - start + wake - onset - intersection
    return intersection / union * 100, start - onset, end - wake


def window_stats(pairs):
    """Report magnitude as well as bias so early and late errors cannot cancel."""
    def average(column, absolute=False):
        if not pairs:
            return None
        return round(mean(abs(p[column]) if absolute else p[column] for p in pairs), 3)

    return {
        "paired": len(pairs),
        "non_overlapping": sum(p[0] == 0 for p in pairs),
        "mean_intersection_over_union_pct": average(0),
        "mean_onset_edge_minus_whoop_sec": average(1),
        "mean_wake_edge_minus_whoop_sec": average(2),
        "mean_absolute_onset_difference_sec": average(1, True),
        "mean_absolute_wake_difference_sec": average(2, True),
    }


def audit(db):
    references = reference_days(db)
    eligible = set()
    paired = defaultdict(set)
    # Join the exact stamped version. Do not use the UI's merged fallback or
    # compare a WHOOP-sourced day to the same export.
    rows = db.execute("""
        SELECT d.day_id, d.algo_version, v.device_family, d.payload_json
        FROM day_result d JOIN metric_series_version v
          ON v.date=d.day_id AND v.algo_version=d.algo_version
        WHERE v.source='band' AND v.device_family IN ('gen4','gen5')
          AND d.finalized=1 AND d.skipped=0 AND d.partial=0
        ORDER BY d.day_id
    """)
    groups = defaultdict(list)
    windows = defaultdict(list)
    rejected = 0
    for day, version, device, raw in rows:
        try:
            if date.fromisoformat(day).isoformat() != day:
                raise ValueError
            payload = json.loads(raw)
        except (ValueError, TypeError):
            rejected += 1
            continue
        if (not isinstance(payload, dict) or payload.get("imported")
                or payload.get("source") not in (None, "band")
                or not isinstance(payload.get("scalars"), dict)):
            rejected += 1
            continue
        reference = references.get(day, {})
        overlap = sleep_overlap(payload, reference)
        if overlap is not None:
            windows[version, device, payload["sleep_source"]].append(overlap)
        eligible.add(day)
        groups[version, device].append((date.fromisoformat(day), payload["scalars"], reference))
    report = []
    for (version, device), days in sorted(groups.items()):
        fields = {}
        for key, (scalar, unit, _, _) in FIELDS.items():
            pairs = [(day, edge.get(scalar), ref.get(key)) for day, edge, ref in days]
            matched = [(day, a, b) for day, a, b in pairs if valid(key, a) and valid(key, b)]
            paired[key].update(day.isoformat() for day, _, _ in matched)
            delta = [a - b for _, a, b in matched]
            absolute = list(map(abs, delta))
            fields[key] = {
                "unit": unit, "paired": len(delta),
                "daily_changes": daily_changes(matched),
                "edge_available": sum(valid(key, a) for _, a, _ in pairs),
                "whoop_available": sum(valid(key, b) for _, _, b in pairs),
                "mean_absolute_difference": round(mean(absolute), 3) if delta else None,
                "median_absolute_difference": round(median(absolute), 3) if delta else None,
                "mean_edge_minus_whoop": round(mean(delta), 3) if delta else None,
            }
        report.append({"version": version, "device": device,
                       "eligible_days": len(days), "metrics": fields,
                       "automatic_sleep_windows": window_stats(windows[version, device, "auto"]),
                       "hr_fallback_sleep_windows": window_stats(windows[version, device, "auto_fallback"])})
    # A missing partner is a coverage gap, not an error of zero. Export-only
    # dates may predate use of Edge. Never attribute them to a device/version.
    coverage = {}
    for key in FIELDS:
        exported = {day for day, values in references.items() if key in values}
        comparable = exported & eligible
        coverage[key] = {
            "export_days": len(exported),
            "without_eligible_edge_day": len(exported - eligible),
            "missing_edge_reading": len(comparable - paired[key]),
            "paired_days": len(paired[key]),
        }
    return {"rejected_payloads": rejected, "reference_coverage": coverage, "groups": report}


def read_copy(path):
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        db.execute("PRAGMA query_only=ON")
        db.execute("BEGIN")
        return audit(db)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database", type=Path)
    try:
        print(json.dumps(read_copy(parser.parse_args().database), indent=2, allow_nan=False))
    except sqlite3.Error as error:
        parser.error(str(error))
