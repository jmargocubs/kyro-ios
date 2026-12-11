# iOS reliability batch 04: category preparation and playback profiling

The iOS category directory now counts channels on the existing covering index,
counts favorites from saved IDs, and resolves at most one artwork row per
category. The old query fetched channel rows and probed the favorites index
while traversing every channel. A partial artwork index stores only rows with
non-null `logo_url`; this preserves the first artwork in provider order and
avoids scanning artless categories for a logo. The count, favorites and
artwork all use the same active-generation snapshot in one statement.

The directory still includes hidden categories for management. Channel
discovery applies its existing hidden-category filter; this is not a change
to navigation or visibility. Staged and foreign favorites and channels do
not leak into active counts. A promotion or rollback immediately changes the
SQL result; no second persistent cache or cache invalidation was added.

## Reproduce and interpret

```sh
bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-category
bash scripts/run-build14-livetv-host-checks.sh --profile
```

The category harness uses 100,031 active synthetic channels, 85 categories,
14,289 artwork entries across the fixture, and sampled favorites, including
inactive/hidden/orphan cases. Both processes use the same schema; the before
process runs the prior query. Reopening is a new connection with a warm OS
cache, after migration. Results include local actor dispatch, not SwiftUI,
image loads, app startup, or a phone's storage and thermal behavior. Playback
profiling stamps receipt at the fake engine boundary, not the player's first
frame or the user-visible seek landing.

### Paired category results (MacBook Air M2)

Nearest-rank milliseconds, p50 / p95 / p99. With 40 samples the p99 is the
observed maximum, not a production service level.

| Host operation | n | Before | After |
|---|---:|---:|---:|
| Reopen + first category summary | 40 | 78.794 / 185.143 / 407.816 | 9.847 / 11.414 / 17.607 |
| Warm category summary | 100 | 69.789 / 94.699 / 289.871 | 7.532 / 8.051 / 9.522 |
| Main-actor category projection proxy | 100 | 0.029 / 0.029 / 0.053 | 0.028 / 0.028 / 0.030 |
| First visible channel page | 100 | 0.102 / 0.113 / 0.137 | 0.099 / 0.106 / 0.122 |

Warm category p95 fell **91%**. The query plan shows a covering category
scan, a favorites-first lookup by ID, and an indexed first-artwork seek. The
projection proxy and initial channel page were already cheap; these numbers
do not justify a main-thread or view rewrite. Whole-process max RSS was
35.9/36.5 MiB including fixture setup. Each fixture DB was 70,770,688 bytes;
the optional partial index occupied 995,328 bytes (~0.95 MiB) by `dbstat`.
An offline synthetic backup recreated the index + checkpoint in about 0.02 s.
The old and new queries returned identical ordered rows on that backup **with
and without** the new index. Index creation is opportunistic and off main;
the new query works using existing indexes if creation fails. Old app builds
can ignore the extra index. Actual iOS first-open and import overhead remain
unmeasured; leave the index absent rather than removing any user's data.

### Playback host profile

Optimized fake-engine harness, 160 samples per stage after ten warm-ups.
Production playback was unchanged. These results describe the host-controlled
fixture only; they are not a before/after comparison or a bound on iPhone latency.

| Stage | p50 / p95 / p99 (µs) |
|---|---:|
| New session + dispatch to first fake load | 17.958 / 19.042 / 20.333 |
| Warm switch to fake load entry | 18.250 / 20.292 / 22.167 |
| Archive native action to acknowledgement callback | 0.917 / 1.375 / 4.875 |
| Archive native action to fake seek entry | 17.417 / 20.792 / 22.750 |

Each switch reused one connection, and the native seek fixture landed without
an extra provider request. The existing regression separately covers refused,
superseded, repeated and deferred seeks and provider re-request with a stepped
clock. These microseconds exclude input delivery, AetherEngine, connection,
decode, the first presented frame and actual seek landing. No host evidence
justifies changing the Build 14 playback path. For the next safe batch,
measure the remaining repeated guide-window work only if it matters to a
local trace; otherwise prioritize the owner-run cold first-open/import,
first-frame and real seek/region fixtures after the release gate clears.

## Sports labels and the missing automatic slot

Each path passed 61 SQLite assertions on 10 engineered held-out events. Both
retrieved 12/12 labeled positive feeds; offered precision and recall were both
12/12; positive-event coverage was 6/6; negative offers 0/4. The added soccer
fixtures distinguish a valid reversed home/away feed, a replay and a wrong
opponent. The four valid NFL feeds were all intrinsically autoplay-eligible;
the fourth ranked `regional-backup` was still listed, but was deliberately
outside the three automatic attempts. After that cap, precision was 11/11 and
feed recall 11/12, with 6/6 positive-event coverage. This is a retry budget,
not a false rejection or missing candidate. Keep it unchanged rather than
increasing service attempts without a device/provider case. Real lineup
accuracy, entitlement and playback quality remain unverified.

Verification: 61 SQLite assertions per side, 511 playback profiling
assertions, 766 Build 14 regressions, player startup checks, 128 Sports
checks (digest `8900b992155cc1b0`) and 41 channel/search checks passed. The
production store parsed for arm64 iOS; ShellCheck and `git diff --check`
passed. Local `main` began and ended at
`1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`; Build 22 and earlier batches
remain local and uncommitted. AetherEngine remains pinned to
`f470d8dc610537929c83ef31877287e9d2ad9d28` with its existing patches.

## Release boundary

No IPA or source publication. See the [local source/rebuild decision](NULLSIGN-SOURCE-DECISION.md)
for the inventory, relinking and authorization gates. No Xcode Release archive,
simulator or physical device use in this host batch.
