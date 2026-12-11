# iOS reliability batch 07: controlled tail-latency replay

The quiet replay confirmed that Batch 06 improved ranked channel search on
the Mac. The tail regression in the earlier noisy run did not reproduce.
Dense ranking was still the largest measured search stage, ahead of dense
candidate SQL. These tests used a 100,035-channel synthetic SQLite catalog
and 6,002 guide programmes; they do not measure iPhone frames or startup.

## Mac load controls

The original `top` parser correctly took the percentage immediately before
`idle`; the later diagnostic and the earlier blocked windows were different
samples. On resume, `top` reported 87.26%, 85.64%, and 71.85% idle in three
successive interval samples. An additional ±0.10-point diagnostic
cross-check was too strict: `top` occasionally reported a difference larger
than that between idle and `100 − user − system`, even far above the 70%
floor. No timing from those rejected pairs was used.

The paired run used `LC_ALL=C iostat -c 3 -w 1`, discarding the first
report. The two interval rows had to show at least 70% idle both in the `id`
column and by `100 − us − sy`, within one percentage point of each other
for integer rounding. Every run was bracketed by those checks, normal memory
pressure (level 1), and no `xcodebuild` or `swift-frontend` process. One pair
was discarded when the next preflight fell to 61% idle. The two accepted
pairs ran in A→B and B→A order; bracket samples ranged from 80% to 96% idle.
Bracketing limits but cannot rule out interference inside a trial.

## Batch 06 confirmation

Same retained Batch 06 binaries, fresh fixture roots, identical workload.
Values are per trial, not pooled quantiles. With 40 dense samples per run,
p99 is the single slowest observation.

| Mac host operation | A→B: before → Batch 06 p50 / p95 / p99 (ms) | B→A: before → Batch 06 p50 / p95 / p99 (ms) |
|---|---:|---:|
| Warm navigation/search lap (160) | 19.302 / 53.015 / 81.085 → 9.752 / 39.959 / 43.953 | 18.378 / 49.492 / 79.522 → 9.532 / 39.396 / 40.225 |
| Dense candidate SQL + actor wait (40) | 12.263 / 16.993 / 45.407 → 11.911 / 13.090 / 16.417 | 11.907 / 12.944 / 37.889 → 11.907 / 12.420 / 12.538 |
| Dense ranking + task scheduling (40) | 27.925 / 29.886 / 30.924 → 18.936 / 20.450 / 23.906 | 27.434 / 28.053 / 28.762 → 18.828 / 19.345 / 19.768 |
| Rare candidate SQL + actor wait (120) | 8.684 / 9.563 / 16.872 → 0.151 / 0.203 / 0.229 | 8.484 / 8.979 / 17.824 → 0.151 / 0.187 / 0.214 |
| Category summaries (160; unchanged control) | 9.656 / 10.988 / 25.250 → 7.982 / 9.729 / 11.254 | 9.351 / 10.035 / 17.475 → 7.973 / 9.722 / 10.361 |
| Catalog reopen and first page (30; unchanged, warm OS cache) | 11.195 / 11.655 / 12.618 → 11.849 / 15.192 / 17.832 | 11.131 / 11.615 / 12.068 → 11.203 / 11.565 / 12.202 |

All 160 abandoned searches per trial returned no results; lap checksum was
100640 in each trial. Peak process footprint was 19.50–19.59 MiB before and
19.83–20.08 MiB after. This short fixture does not measure app retention.
The unchanged controls varied; the mechanism-specific result is the repeated
drop in dense ranking time and rare SQL time, not a universal tail guarantee.

## Batch 07 optimization: ASCII channel names

The ranker repeatedly uses Foundation case folding and replacements to
tokenize channel names. An isolated paired probe on 2,100 ASCII names (120
trials per path) cut tokenizer p95 from 12.378 to 0.950 ms with identical
tokens. The new path handles ASCII letters, digits and punctuation in one
pass. Any non-ASCII byte sends the whole string through the original path,
so accented names, combining marks, curly apostrophes and other Unicode
still use the same normalization. No new SQL, caching or ranking policy.

Two more qualified pairs, this time Batch 06 versus Batch 07, reversed
the order (B→C and C→B). Load checks reported 83–97% idle.

| Mac host operation | B→C: Batch 06 → Batch 07 p50 / p95 / p99 (ms) | C→B: Batch 06 → Batch 07 p50 / p95 / p99 (ms) |
|---|---:|---:|
| Warm navigation/search lap (160) | 9.611 / 39.342 / 40.886 → 9.703 / 33.183 / 35.696 | 9.764 / 39.602 / 48.807 → 9.654 / 31.107 / 33.578 |
| Dense ranking + task scheduling (40) | 19.065 / 19.503 / 20.102 → 10.877 / 11.563 / 11.744 | 18.888 / 19.610 / 20.569 → 10.687 / 11.309 / 11.554 |
| Dense candidate SQL + actor wait (40; unchanged) | 11.915 / 12.482 / 12.840 → 11.977 / 13.761 / 15.630 | 12.027 / 12.658 / 22.880 → 11.909 / 12.979 / 13.926 |
| Category summaries (160; unchanged) | 7.933 / 9.778 / 10.326 → 8.281 / 10.473 / 14.132 | 7.989 / 9.827 / 13.971 → 8.024 / 9.773 / 11.338 |
| Catalog reopen and first page (30; unchanged, warm OS cache) | 11.772 / 12.877 / 13.009 → 11.781 / 18.270 / 30.503 | 11.161 / 11.724 / 12.237 → 11.220 / 11.848 / 19.879 |

The dense ranking p95 dropped 41–42% in both pairs; lap p95 dropped 16–21%.
Lap median was effectively unchanged. Both candidate trials peaked at
19.52 MiB during the short navigation loop, versus 19.55–19.73 MiB before.
Every 160-lap checksum matched and every abandoned search returned no rows.
The reopen control varied; no launch or retention improvement is claimed.

426 channel relevance checks (including every ASCII character at a token
boundary and mixed Unicode parity), 12 search store checks, and 80 SQLite
checks passed. Sports still retrieved 14/14 labeled feeds with no offers for
5 negative events. The automatic cap remains unchanged. No authorized real
provider labels were used, so real Sports coverage is still unverified.

## Stop point

Dense candidate SQL (about 13 ms p95), dense ranking (11–12 ms), and
category preparation (about 10 ms) are now of similar size. The controlled
replay did not identify a reproducible SQL or startup regression. Further
tuning needs representative query traces or the
[owner-run iPhone checks](IPHONE-PERFORMANCE-ACCEPTANCE.md), particularly for
scrolling, actual launch latency, long-session memory, first frame and seek.
No larger architectural or playback change is supported by these fixtures.

The checkout stayed on `main` at `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`;
Build 22 and existing dirty work were preserved. Build 14 playback, Build 18
Radio/server search and the AetherEngine pin and patches were not changed.
The separate Android, Roku, Web and tvOS codebases do not use this local iOS
ranker; no parity change is needed. No simulator, phone, Release archive,
new IPA or source publication. Security and licensing gates stay in place.

Local raw replay logs: `/private/tmp/kyro-batch07-iostat.f3lTYh` (Batch 06)
and `/private/tmp/kyro-batch07-ascii.GJphsL` (Batch 07). Only synthetic inputs
were used.
