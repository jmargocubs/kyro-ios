#!/usr/bin/env python3
"""Live TV playback latency from Kyro lifecycle journals (kyro-lifecycle.log).

Reads one or more journals copied read-only from the device and reports sample count, median,
90th percentile and worst case per playback operation, so Build 11 and Build 12 can be compared
on the same phone. Journal lines hold timing and labels only (no channel, stream or provider).

  python3 -I scripts/livetv-journal-benchmark.py build11=/path/a.log#11 build12=/path/b.log#12
  (`#N` keeps only lines written while build N ran, from the journal's `app launch build=N`.)
  python3 -I scripts/livetv-journal-benchmark.py --self-test

Operations:
  startup.<kind>            startup_timing total_ms (tap to motion), Build 160 and later
  load.<purpose>.<milestone> load_timing (Build 12): load_return / first_frame / motion, ms from request
  archive_first_frame.<kind> archive start to motion, Build 165 and later
  return_to_live            archive_return_to_live to the next connecting->playing (derived)
  archive_seek_in_place     archive_seek_engine ms (Build 12 adds ms)
  rebuffer                  playing->buffering to buffering->playing (derived)
Counts: failures, rebuffers, re-requests, landing corrections, no_frame loads.
"""
import re
import sys
from datetime import datetime

LINE = re.compile(r"^(\S+) livetv (\S+) ?(.*)$")
PAIR = re.compile(r"(\w+)=(\S+)")


def parse_time(stamp):
    return datetime.strptime(stamp.replace("Z", "+0000"), "%Y-%m-%dT%H:%M:%S.%f%z").timestamp()


LAUNCH = re.compile(r"^\S+ app launch build=(\d+)")


def only_build(lines, build):
    """Lines written while `build` was running, by the journal's `app launch build=N` marks."""
    current = None
    for raw in lines:
        launch = LAUNCH.match(raw)
        if launch:
            current = launch.group(1)
        if build is None or current == build:
            yield raw


def events(lines):
    for raw in lines:
        match = LINE.match(raw.rstrip("\n"))
        if not match:
            continue
        try:
            when = parse_time(match.group(1))
        except ValueError:
            continue
        name, rest = match.group(2), match.group(3)
        yield when, name, rest, dict(PAIR.findall(rest))


def number(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def collect(lines):
    samples, counts = {}, {}

    def add(key, value):
        if value is not None:
            samples.setdefault(key, []).append(value)

    def bump(key):
        counts[key] = counts.get(key, 0) + 1

    return_started = None
    buffering_since = None
    for when, name, rest, fields in events(lines):
        if name == "startup_timing":
            kind = fields.get("kind", "unknown")
            if fields.get("outcome") == "completed":
                add(f"startup.{kind}", number(fields.get("total_ms")))
                add(f"startup.{kind}.engine_{fields.get('engine', 'unknown')}", number(fields.get("total_ms")))
            else:
                bump(f"startup.{kind}.{fields.get('outcome', 'unknown')}")
        elif name == "load_timing":
            purpose = fields.get("purpose", "other")
            outcome = fields.get("outcome", "unknown")
            bump(f"load.{purpose}.{outcome}")
            if outcome in ("completed", "no_frame"):
                for milestone in ("load_return", "first_frame", "motion"):
                    add(f"load.{purpose}.{milestone}", number(fields.get(f"{milestone}_ms")))
            if fields.get("engine") == "cold":
                add("engine_init", number(fields.get("init_ms")))
        elif name == "archive_first_frame":
            add(f"archive_first_frame.{fields.get('kind', 'unknown')}", number(fields.get("ms")))
        elif name == "archive_return_to_live":
            return_started = when
        elif name == "archive_seek_engine":
            bump("archive_seek_in_place")
            add("archive_seek_in_place", number(fields.get("ms")))
        elif name == "archive_seek_rerequest":
            bump("archive_seek_rerequest")
        elif name == "archive_seek_landing":
            bump(f"archive_seek_landing.ok_{fields.get('ok', '?')}")
        elif name == "session_failed":
            bump("session_failed")
        elif name == "session_state":
            if rest == "connecting->playing" and return_started is not None:
                add("return_to_live", (when - return_started) * 1000)
                return_started = None
            elif rest.startswith("playing->stopped") or rest.endswith("->failed"):
                return_started = None
            if rest == "playing->buffering":
                bump("rebuffer")
                buffering_since = when
            elif rest == "buffering->playing" and buffering_since is not None:
                add("rebuffer", (when - buffering_since) * 1000)
                buffering_since = None
            elif not rest.startswith("buffering"):
                buffering_since = None
    return samples, counts


def percentile(values, share):
    ordered = sorted(values)
    rank = max(1, -(-len(ordered) * share // 1))  # nearest rank
    return ordered[int(rank) - 1]


def summary(values):
    return {"n": len(values), "median": percentile(values, 0.5), "p90": percentile(values, 0.9), "max": max(values)}


def report(labelled):
    results = {}
    for label, source in labelled:
        path, _, build = source.partition("#")
        with open(path, encoding="utf-8", errors="replace") as handle:
            results[label] = collect(only_build(handle, build or None))
    labels = [label for label, _ in labelled]
    keys = sorted({key for samples, _ in results.values() for key in samples})
    print("| operation | " + " | ".join(f"{label} n / median / p90 / max (ms)" for label in labels) + " |")
    print("|---|" + "---|" * len(labels))
    for key in keys:
        cells = []
        for label in labels:
            values = results[label][0].get(key)
            if values:
                s = summary(values)
                cells.append(f"{s['n']} / {s['median']:.0f} / {s['p90']:.0f} / {s['max']:.0f}")
            else:
                cells.append("-")
        print(f"| {key} | " + " | ".join(cells) + " |")
    count_keys = sorted({key for _, counts in results.values() for key in counts})
    if count_keys:
        print()
        print("| count | " + " | ".join(labels) + " |")
        print("|---|" + "---|" * len(labels))
        for key in count_keys:
            print(f"| {key} | " + " | ".join(str(results[label][1].get(key, 0)) for label in labels) + " |")


SAMPLE = """\
2026-12-07T13:55:29.663Z livetv session_state stopped->connecting
2026-12-07T13:55:30.783Z livetv startup_timing outcome=completed kind=fresh engine=cold tap_to_request_ms=36 request_to_ready_ms=1119 total_ms=1156 route=transport_stream stop_call_ms=0 load_dispatch_ms=20
2026-12-07T13:56:51.850Z livetv session_state playing->buffering
2026-12-07T13:56:51.935Z livetv session_state buffering->playing
2026-12-07T13:57:08.090Z livetv archive_first_frame kind=catchup ms=937 age_min=177
2026-12-07T13:57:10.468Z livetv archive_return_to_live
2026-12-07T13:57:10.469Z livetv session_state playing->connecting
2026-12-07T13:57:11.506Z livetv session_state connecting->playing
2026-12-07T13:57:30.427Z livetv startup_timing outcome=completed kind=switch engine=warm tap_to_request_ms=1 request_to_ready_ms=3162 total_ms=3163
2026-12-07T13:58:00.000Z livetv load_timing purpose=switch route=transport_stream outcome=completed load_return_ms=812 first_frame_ms=1050 motion_ms=1200 engine=warm
2026-12-07T13:58:10.000Z livetv load_timing purpose=start_over route=archive outcome=failed load_return_ms=na first_frame_ms=na motion_ms=na engine=warm
2026-12-07T13:58:20.000Z livetv archive_seek_engine offset_min=12 ms=140
"""


def self_test():
    samples, counts = collect(SAMPLE.splitlines())
    assert samples["startup.fresh"] == [1156.0], samples
    assert samples["startup.switch"] == [3163.0], samples
    assert abs(samples["return_to_live"][0] - 1038) < 1, samples["return_to_live"]
    assert abs(samples["rebuffer"][0] - 85) < 1, samples["rebuffer"]
    assert samples["archive_first_frame.catchup"] == [937.0]
    assert samples["load.switch.first_frame"] == [1050.0] and samples["load.switch.motion"] == [1200.0]
    assert "load.start_over.motion" not in samples and counts["load.start_over.failed"] == 1
    assert samples["archive_seek_in_place"] == [140.0] and counts["rebuffer"] == 1
    assert percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.9) == 9 and percentile([5], 0.5) == 5
    assert percentile([1, 2, 3, 4], 0.5) == 2
    marked = ["t app launch build=10 state=x", "t livetv a", "t app launch build=11 state=x", "t livetv b"]
    assert list(only_build(marked, "11")) == marked[2:] and list(only_build(marked, None)) == marked
    print("Live TV journal benchmark: self-test passed.")


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    elif sys.argv[1:]:
        report([arg.split("=", 1) if "=" in arg else (arg, arg) for arg in sys.argv[1:]])
    else:
        print(__doc__)
