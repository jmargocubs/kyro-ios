# iOS reliability batch 05: artwork retention and navigation resource soak

The artwork disk-reduction delegate previously kept every claimed image ID for
the life of the process, including images that ImageIO could not reduce. It now
keeps the 4,096 most recently completed reduction attempts plus at most three
in-flight IDs. In-flight jobs cannot be evicted or queued twice. A job that
could not enter the bounded queue can still be retried; an old evicted key can
be assessed again. This changes deduplication bookkeeping, not image identity,
the current display decode, disk format, prefetch rules or network cancellation.

## Host measurements

```sh
bash scripts/run-rooms-performance-host-checks.sh --resource-baseline
bash scripts/run-rooms-performance-host-checks.sh --resource-after
bash scripts/run-rooms-performance-host-checks.sh --hydration
bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-resource
```

Artwork soak: 120 laps of 400 distinct and 400 repeated synthetic keys, or
48,000 distinct keys and 48,000 immediate repeats. The paired binaries exercise
the original lock/record behavior and the new history; no URLs were fetched.

| Artwork bookkeeping | Before | After |
|---|---:|---:|
| Retained key count | 48,000 | 4,096 |
| Mac process RSS start / sampled peak / end (MiB) | 5.53 / 19.56 / 19.84 | 5.53 / 7.30 / 7.58 |
| Per-lap p50 / p95 / p99 (ms) | 0.184 / 0.315 / 2.529 | 0.638 / 0.703 / 0.810 |
| Immediate repeats deduplicated | 48,000 | 48,000 |

The improvement is bounded retention, not uniformly faster locks: median and
p95 rose by under 0.5 ms for 800 claims per lap and the observed p99 fell. The
Mac process finished about 12.3 MiB lower in this deliberately long synthetic
run. This neither predicts normal artwork counts nor measures device RSS.
The three-work limit counts jobs (not bytes); this change does not increase it.

The existing reducer made a 180,284-byte JPEG from a 7,627,742-byte synthetic
3,000 px PNG. Decoding to 480 px in the baseline host run took p50/p95/p99
85.080/88.095/88.803 ms from the original and 4.761/5.090/5.131 ms from the
already-reduced copy. That is a baseline of the existing ImageIO reduction,
not a Batch 05 decode speedup or an actual Nuke disk/memory-cache hit. The
first large decode and prefetch queue behavior still require a phone trace.

### Launch/data hydration and tab preparation

The real snapshot store decoded 32 synthetic `.json` responses (2,880
representative cards, 1,913,748 bytes) in p50/p95/p99
3.748/4.232/4.677 ms (30 re-decodes with a warm OS cache). Typed in-memory
lookups of the same 32 records were 0.002/0.002/0.003 ms (100 samples). The
harness activates the existing iOS parallel decode branch, but substitutes
simple Codable response types. This is not launch, real authentication or
actual cold storage. `seedFromSnapshots` still synchronously joins the serial
snapshot queue on the main actor before a first screen consumes it. A pending
write or slow disk can add wait not captured by this warmed test. Leave
startup ordering and offline-first hydration intact pending an iPhone trace.

Static review: the app keeps artwork-display identity and cache limits in
`PosterImageCache`; existing Nuke view disappearance cancellation is separate
from a queued disk compaction. The navigation soak measures local SQL, data
preparation and cancellation/identity guards, not SwiftUI invalidation,
navigation animation, image compositing, or actual offscreen retention.
Profile those on the phone rather than removing reloads or changing cache
limits based on a host proxy.

### Navigation, cancellation and stale results

On 100,035 active SQLite channels, a lap opens category summaries, reads 40
visible channels, intentionally abandons a broad `Channel` search, and ranks
a current rare or ESPN prefix. Previously even an already-cancelled job
entered the SQL statement before the row-loop cancellation check; the first
step can materialize the broad FTS match set. The store now exits before SQL
on entry cancellation, preserves periodic checks and does not return a
cancelled result after reading. Normal query semantics are unchanged. A
statement already running may still wait until SQLite yields a row; no new
connection interrupt or scheduling policy was introduced.

| Operation | Samples | Before p50 / p95 / p99 (ms) | After p50 / p95 / p99 (ms) |
|---|---:|---:|---:|
| Reopen catalog, count, category names, first page (warm OS cache) | 30 each | 11.678 / 15.053 / 15.389 | 11.801 / 16.234 / 17.746 |
| Navigation/search lap with an abandoned broad query | 160 each | 33.006 / 75.343 / 156.711 | 20.878 / 65.066 / 154.293 |

Median lap time improved 37%; p95 improved 14%, with little p99 movement in
this paired run. All workload checksums matched and all 160 abandoned tasks
returned no rows on each side. The unchanged restore measurements are a
host variance control, not a launch win or a regression claim. Observed
process physical footprint start/sampled max/end was 19.30/19.52/8.16 MiB
before, 18.53/18.80/9.58 MiB after. It did not continue rising over the short
host loop, but this is not a leak test of the app. On a separate 20,000-row
legacy-search fixture, cancellation yielded no result and a provider/revision
replacement rejected the old lookup while returning the replacement rows.
In the standalone 100k channel-search check, one pre-cancelled 10,001-row
probe went from 10.9 ms to below the script's displayed 0.1 ms resolution;
the live query still exercised the same candidate path.

### Sports holdout

12 synthetic events: 7 positive, 5 negative. Both runs returned all 14
labeled candidates (recall 14/14); offered precision and recall were 14/14,
positive-event coverage 7/7 and negative offers 0/5. The added MLB pair checks
an abbreviated alternate, stale date, hidden channel and wrong opponent.
The automatic list had precision 13/13, recall 13/14 and positive-event
coverage 7/7. The one omitted automatic feed was again the verified
fourth-ranked NFL backup, still listed and eligible before the retry cap.
No retry or ranking changes. No provider-separated production coverage claim.

## Physical acceptance and release

Verification: 24 Rooms performance checks, paired artwork and navigation
soaks, 67 SQLite assertions per side plus the legacy cancellation/revision
checks, 128 Sports host checks (digest `8900b992155cc1b0`), 41 channel/search
checks and 766 Build 14 playback checks passed. ShellCheck, `git diff --check`
and arm64 iOS syntax parsing passed. No full iOS Release compile. Local `main`
started and ended at `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`; previous
uncommitted batches were preserved. AetherEngine pin/patches were unchanged.

Use the [consolidated iPhone checklist](IPHONE-PERFORMANCE-ACCEPTANCE.md) after
the release and authorization gates. No new IPA or source export; the
[release-source decision](NULLSIGN-SOURCE-DECISION.md) remains open.
The remaining host timings do not identify a polling, cache, or SwiftUI rewrite
worth making blind. Next evidence: first frames, true cold hydration, scrolling
hitches, artwork request concurrency, and long-session memory on the iPhone.
