#!/usr/bin/env python3
"""Live TV playback latency from Kyro lifecycle journals (kyro-lifecycle.log).

Reads one or more journals copied read-only from the device and reports sample count, median,
90th percentile and worst case per playback operation, so Build 11 and Build 12 can be compared
on the same phone. Journal lines hold timing and labels only (no channel, stream or provider).

  python3 -I scripts/livetv-journal-benchmark.py build11=/path/a.log#11 build12=/path/b.log#12
  (`#N` keeps only lines written while build N ran, from the journal's `app launch build=N`.)
  python3 -I scripts/livetv-journal-benchmark.py --self-test

Operations:
  startup.<kind>            startup_timing total_ms (tap to accepted playing phase)
  load.<purpose>.<milestone> Build 12 only: load_return / display_ready / playing_phase, from load
  archive_start_to_playing.<kind> legacy archive callback (not a first-frame observation)
  return_to_live_derived    archive_return_to_live to connecting->playing in the same launch
  archive_seek_in_place     archive_seek_engine ms (Build 12 adds ms)
  rebuffer                  playing->buffering to buffering->playing (derived)
Counts: failures, rebuffers, re-requests, landing corrections, no_frame loads.
"""
import re
import sys
from datetime import datetime
from math import ceil, isfinite
from statistics import median

LINE = re.compile(r"^(\S+) (livetv|app) (\S+) ?(.*)$")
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
        if not match or (match.group(2) == "app" and match.group(3) != "launch"):
            continue
        try:
            when = parse_time(match.group(1))
        except ValueError:
            continue
        name = "app_launch" if match.group(2) == "app" else match.group(3)
        rest = match.group(4)
        yield when, name, rest, dict(PAIR.findall(rest))


def number(value):
    try:
        parsed = float(value)
        return parsed if parsed >= 0 and isfinite(parsed) else None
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
    return_connecting = False
    buffering_since = None
    for when, name, rest, fields in events(lines):
        if name == "app_launch":
            return_started = buffering_since = None
            return_connecting = False
        elif name == "startup_timing":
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
                add(f"load.{purpose}.load_return", number(fields.get("load_return_ms")))
                ready = fields.get("display_ready_ms", fields.get("first_frame_ms"))
                add(f"load.{purpose}.display_ready", number(ready))
                add(f"load.{purpose}.playing_phase", number(fields.get("motion_ms")))
            if fields.get("engine") == "cold":
                add("engine_init", number(fields.get("init_ms")))
        elif name == "archive_first_frame":
            add(f"archive_start_to_playing.{fields.get('kind', 'unknown')}", number(fields.get("ms")))
        elif name == "archive_return_to_live":
            return_started = when
            return_connecting = False
        elif name == "archive_seek_engine":
            bump("archive_seek_in_place")
            add("archive_seek_in_place", number(fields.get("ms")))
        elif name == "archive_seek_rerequest":
            bump("archive_seek_rerequest")
        elif name == "archive_seek_unconfirmed":
            bump("archive_seek_unconfirmed")
        elif name == "archive_seek_landing":
            bump(f"archive_seek_landing.ok_{fields.get('ok', '?')}")
        elif name == "session_failed":
            bump("session_failed")
        elif name == "session_state":
            if return_started is not None:
                elapsed = when - return_started
                if rest == "connecting->playing" and return_connecting and 0 <= elapsed <= 30:
                    add("return_to_live_derived", elapsed * 1000)
                    return_started = None
                elif rest.endswith("->connecting") and not return_connecting and 0 <= elapsed <= 1:
                    return_connecting = True
                else:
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
    return ordered[max(1, ceil(len(ordered) * share)) - 1]  # nearest rank


def summary(values):
    return {"n": len(values), "median": median(values), "p90": percentile(values, 0.9), "max": max(values)}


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
    assert abs(samples["return_to_live_derived"][0] - 1038) < 1, samples["return_to_live_derived"]
    assert abs(samples["rebuffer"][0] - 85) < 1, samples["rebuffer"]
    assert samples["archive_start_to_playing.catchup"] == [937.0]
    assert samples["load.switch.display_ready"] == [1050.0] and samples["load.switch.playing_phase"] == [1200.0]
    assert "load.start_over.playing_phase" not in samples and counts["load.start_over.failed"] == 1
    assert samples["archive_seek_in_place"] == [140.0] and counts["rebuffer"] == 1
    assert percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.9) == 9 and percentile([5], 0.5) == 5
    assert percentile([1, 2, 3, 4], 0.5) == 2
    assert summary([1, 2, 3, 4])["median"] == 2.5
    assert number("NaN") is None and number("-1") is None
    restarted = """\
2026-12-07T14:00:00.000Z livetv archive_return_to_live
2026-12-07T14:00:00.001Z livetv session_state playing->connecting
2026-12-07T14:00:01.000Z app launch build=12
2026-12-07T14:00:02.000Z livetv session_state connecting->playing"""
    assert "return_to_live_derived" not in collect(restarted.splitlines())[0]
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
