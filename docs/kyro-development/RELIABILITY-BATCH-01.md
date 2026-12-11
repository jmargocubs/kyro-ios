# iOS reliability batch 01: Sports matching and measurement

Keep the accepted interface and existing playback paths. Build 22’s schedule
deduplication remains in this batch. No archive, startup, channel-switch,
fallback, or engine behavior changed.

## What changed

- Compile the five provider-name date patterns once rather than for every
  viable channel. This is not a channel, guide, or event-result cache.
- When the event is on Jan 1 or Dec 31, consider the adjacent year for a
  yearless date on the other side of midnight. Keep the existing one-day window;
  an explicitly printed year is never changed. The same teams can occupy a
  reused slot, so a distant date should still rule that slot out.
- Keep test labels independent of matcher results. The corpus includes
  abbreviations and aliases, alternative feeds, wrong leagues and opponents,
  replays, abstention, two year boundaries, and a local affiliate confirmed by
  programme evidence. It uses existing minimized ESPN fixture events and
  deliberately authored channel/guide names, plus synthetic dates. The small
  holdout has separate scenarios, not independent providers. It cannot establish
  the ≥99% production target or actual stream availability.

## Reproduce on the Mac

```sh
bash scripts/run-sports-broadcast-ranking-host-checks.sh --baseline
bash scripts/run-sports-broadcast-ranking-host-checks.sh --benchmark
bash scripts/run-build14-livetv-host-checks.sh --build14-only
bash scripts/run-player-startup-host-checks.sh
bash scripts/run-channel-relevance-host-checks.sh
```

The two optimized runs use the same harness with the Build 21 or current
channel index/date parser. They report nearest-rank p50/p95/p99 and checksums,
with warm-up samples excluded. The index is rebuilt per sample in a warm
process; this is not cold launch. `time -l` reports whole-process memory, not
an iPhone footprint or the incremental cost of any one stage. The guide and
schedule operations are local data preparation; they do not measure SQLite I/O,
SwiftUI invalidation/render, network behavior, or time to a visible frame.

### Results

MacBook Air M2 (`Mac14,2`, 8 GiB), Apple Swift 6.4, `-O`, one paired run.
Workload: 40,004 local channels, 123 name candidates, 2,000 synthetic guide
programmes and 1,200 schedule entries. No network requests. The warm guide
match processed 400 relevant programmes per iteration. The tests include the
Build 22 schedule change on both sides so the comparison isolates the matcher.

| Operation | Samples per run | Build 21 p50 / p95 / p99 (ms) | Candidate p50 / p95 / p99 (ms) |
|---|---:|---:|---:|
| Fresh in-memory catalog index, warm process | 25 | 190.908 / 205.374 / 221.076 | 190.270 / 196.907 / 199.368 |
| Warm name match | 150 | 33.580 / 36.667 / 41.301 | 8.097 / 8.667 / 9.713 |
| Warm guide + name match | 100 | 37.823 / 40.657 / 58.084 | 11.409 / 11.868 / 11.966 |
| Additional guide candidate pass (memory only) | 100 | 3.415 / 3.659 / 3.765 | 3.314 / 3.467 / 3.775 |
| Schedule aggregation + collapsed rows on main actor | 125 | 4.369 / 4.646 / 4.836 | 4.410 / 4.533 / 4.629 |
| Date parsing, 120 reused slots | 150 | 26.048 / 27.867 / 28.697 | 1.351 / 1.449 / 1.532 |

The result checksums agree. Name matching p95 fell 76%; the isolated parser
p95 fell 95%. The fresh index remained about 190 ms median and was the
most expensive measured stage. Do not infer an iOS cold-path delay from it:
iOS normally fetches a smaller SQLite candidate set, and this test did not
measure that lookup. Schedule preparation and the extra guide scan are not
materially different in this run. Whole-host-process maximum RSS was 94 MiB
before and 79 MiB after; one run does not establish a memory gain on-device.

| Labels | Build 21 offered precision / recall / positive-event coverage | Candidate | Automatic-eligible results |
|---|---:|---:|---|
| Development, 4 events | 5/5 / 5/5 / 3/3 | 5/5 / 5/5 / 3/3 | Same as offered on this set |
| Held out, 4 events | 3/3 / 3/5 / 3/4 | 5/5 / 5/5 / 4/4 | Same as offered on this set |

The old parser assigned both yearless New Year slots to the wrong year. The
candidate finds both while still rejecting explicitly wrong-year slots. The
deliberately ambiguous event had no listed or automatic-eligible matches in
either run. Network-only leads are not verified matches; eligible candidates
do not prove playback. The existing ranking digest remains `8900b992155cc1b0`
(124 baseline / 128 candidate checks, including the unchanged schedule tests).

Focused regression: 766 Build 14 playback checks, player startup/failure/
switch/PiP checks, and 30 channel relevance plus 11 SQLite search checks
passed. The 100,000-channel SQLite search fixture reported 15.9 ms to fetch
ESPN candidates and 14.5 ms to rank them; this is channel search, not the
Sports service or a keyboard-to-frame measurement. Checked `shellcheck` and
`git diff --check`. The earlier Build 22 unsigned Release attempt has no
terminal result. No new full Release compile in this host batch; keep it
for the candidate gate. No IPA, simulator, device interaction, or remote
write. Local `main` started and ended at
`1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`, with existing Build 22 and owner
changes preserved. Engine pin and tracked patches are unchanged.

## Next batch

1. Measure the actual iOS SQLite path: separate catalog readiness, query count
   and candidate truncation, guide extraction, index/key mapping and ranking.
   `LiveTVService.sportsChannelIndex` already narrows the catalog by event and
   visibility. It reads the bounded event guide window for SQL candidates;
   matching then reads the window again. Measure on a synthetic local SQLite
   fixture before reusing work. If changed, preserve generation checks, hidden
   categories, ordering, cancellation, and guide/name disagreement behavior.
2. Collect an owner-approved, minimized and manually verified label set from
   independently held-out providers, dates and sports (especially ATP/WTA and
   college aliases). Use anonymous feed IDs and derived names only as service
   terms permit; omit URLs, tokens, raw guide IDs, and account data. Distinguish
   offered matches, first automatic selection and eligible fallback choices.
   Include unavailable events, late schedule changes, ambiguous regional feeds,
   and unknown labels; report misses and uncertainty before tuning confidence.
3. Measure schedule data preparation separately from iPhone rendering. The
   store already caches aggregates by revision/day/category and limits concurrent
   league loads to three. Trace invalidations during refresh, date and league
   changes before adding caching or increasing concurrency. Confirm memory and
   request count on-device rather than predicting either from the host proxy.
4. Compare startup, switch and archive seek against Build 14 on iPhone before
   changing the player. Keep the Build 14 seek path, Build 18 responsiveness,
   AetherEngine pin and patches, and no transient buffering overlays.

## Owner-run iPhone acceptance and timing

Only use a candidate after the release gates clear. Record the exact app
build/hash, iPhone model and OS, provider type, approximate channel count,
network type, and whether the catalog, guide and app were cold or warm. Keep
the provider labels anonymous. Compare the same inputs on the baseline and
candidate; repeat in alternating order where possible.

| Test | Measure and verify |
|---|---|
| Sports and Live TV navigation | Tap to first usable screen, not spinner or first placeholder. Cover cold app, warm return, guide and a large catalog; verify the ATP case remains in Live Now and only inside its league in the schedule. |
| Sports matching | Record expected match, offered choices and first selected channel. Include a verified regional feed, alternates, hidden feed and an unavailable event. Record whether a false stream opened and whether scores stayed visible. Run three five-minute sessions and record unexpected pauses or recovery. |
| Live TV startup and switch | Measure tap to sustained moving picture with correct audio (or audio for audio-only content). Include first session, same-provider switches, cross-provider switches, rapid A→B→A, and PiP handoff. Label provider failures separately without omitting them. |
| Catch Up seek | On the same archive programme, record tap-to-ack, dispatch and accepted target where diagnostics show it, then first correct video position. Include repeated skips, opposite-direction skips, near boundaries and paused seek/resume. Note any incorrect landings or buffering overlays. |
| Retention and activity | During a 30-minute Sports/Guide/Radio mix, record memory at start, peak and after returning idle; count refreshes, cancellations and overlapping requests using curated, redacted diagnostics. Measure UI frame stalls with owner-approved local instrumentation. |

Record sample counts, failures and p50/p95/p99 for each split; p99 from small
samples is effectively a maximum. Provisional budgets are navigation ≤100 ms,
start ≤2 s and switch/seek ≤1 s where the provider allows. These are targets,
not host estimates or pass claims.

## Release hold

Build 21 remains the public Nullsign build. Its release assets contain the IPA
and checksum, not a matching-source archive. The current notices identify both
Kyro patches, but the public engine link is the unpatched base.
`SiloLegalLinks` currently accepts only source assets under the upstream Silo
repository, so stamping a Kyro release URL alone would not fix About → Source.
Before another IPA, document the owner-approved path for exact Corresponding
Source under [AGPL §6](https://www.gnu.org/licenses/agpl-3.0.txt) plus applicable
LGPL notices and relinking materials for the patched AetherEngine and static
FriBidi. One path is an independently reviewed, public release-source archive
and tested rebuild instructions without making the private Git repo public.
Use `scripts/ci/package-release-source.py` as a starting point, not proof of
compliance: it archives committed `HEAD` and resolved packages. Confirm the
exact distribution commit, patched local engine, native library sources,
relinking instructions and download links in a clean recipient-side rebuild.
Audit the archive for private data before sharing it and correct the notices
and Source link to identify the verified release archive.
Another is to hold public distribution and get qualified guidance on strictly
non-conveyed local use and on obligations for prior releases. Do not publish
app source, make removal decisions, or treat a private sharing link as an
automatic exception.

Catalog validation and Pages are separate: remote `main` is
`3185212f929cccc6de4bc1ce05f6a0b2c5dfb89c`; Validate failed and the later Pages
deploy succeeded. The clean clone has only a test fixture diff
(`tests/test_publish_parity.py`); the prior catalog/schema/pipeline tests passed
locally. Verify normal Validate and Pages on the eventual repair commit and
confirm the live source is unchanged. No remote writes in this batch.
