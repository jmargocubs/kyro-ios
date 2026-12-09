# 05 · Performance comparison

**No device performance number exists for either current baseline.** This
section separates what was measured from what is suspected, and lists the
minimum device sessions needed before any optimisation is claimed.

## 1. What is actually measured

### iOS (from the Build 14/17 host audits)

Read from `BUILD17-RESTORATION-AND-RESPONSIVENESS.md`; all host-side, none on a
phone:

| Path | Measurement | Caveat |
|---|---|---|
| Archive skip dispatch | 0.167 µs median / 0.250 µs p90 (direct), 2.833 µs / 5.625 µs (acknowledged) | Fake engine, stepped clock; not phone latency |
| Podcast checkpoint encode | 7.84 ms median synchronous encode-only at 5,001 checkpoints; 0.014 ms caller+enqueue | Excludes worker |
| ImageIO decode | 3.343 ms median full decode, 3.282 ms at 512 px | Host raster, not RSS/scroll |
| Live TV first page + count | 1.6 ms median for 26,880 channels | Excludes rendering |
| Channel search | 5.2 ms median, excluding 180 ms debounce | Host fixtures |

### tvOS (Marquee Experimental 11)

- Metadata timing is **labelled an estimate** for device latency; the journal
  lines are defined but the values were not measured (`experimental-11-radio.md`
  §14).
- Network added while a SiriusXM channel plays is measured at about 37 KB/min.
- No startup, scroll, focus-latency or memory number is recorded.

## 2. Measured versus suspected by area

| Area | iOS | tvOS |
|---|---|---|
| Startup / time to usable Home | Suspected (no number) | Suspected; startup trace exists but no baseline |
| Navigation latency | Suspected | Suspected; focus watchdog exists |
| Main-thread workload | Measured in isolated host fixtures only | Suspected |
| SwiftUI invalidation | Suspected (grid/guide row churn) | Suspected (focus graph) |
| Image loading/decoding | Measured host decode; device scroll unmeasured | Suspected |
| Artwork caching | Nuke sized thumbnails, 256 MiB / 400 entries (iOS) | Same framework; unmeasured |
| Memory / long sessions | Suspected; no leak demonstrated | Suspected; Exp 11 notes long-session growth was not measured |
| Network request duplication | Suspected in places | Suspected |
| JSON processing | Suspected | Suspected |
| Disk persistence | Measured podcast encode paths | Suspected |
| Guide rendering at >26k channels | Measured first page only | Acceptance requires it but no number |
| Sports rendering | Suspected | Suspected; polling policy documented |
| Radio metadata updates | Suspected | Exp 11 defines timing journal; unmeasured |
| Large channel catalog | 1.6 ms first page | Acceptance target; unmeasured |

## 3. Known code-level observations (not proven bottlenecks)

- **iOS `AudioNowPlayingCoordinator.fetchArtwork`** uses `URLSession.shared`
  and builds a UIKit image on the main actor instead of requesting a sized Nuke
  thumbnail. This is an observed path, not proof of a hitch.
- **iOS podcast persistence** can synchronously encode large state on initial
  load, full-library `persist()`, listening-ledger encode and restore
  (`BUILD17` audit).
- **iOS live guide** uses lazy rows and bounded queries; rapid flings plus EPG
  publication are the untested interaction.
- **tvOS** has intentional rules: no whole-catalog work on the main thread,
  focus-driven rendering, and a `TVFrameHitchMonitor` for diagnostics. These
  are design mitigations, not measurements.
- **tvOS Exp 11** added journal timing for `first_track`, `first_artwork`,
  `track_change`, `artwork_change`, `local_ms`, `xm_*` and `owner_begin`. Use
  them on the device before changing radio code.

## 4. Platform-specific performance work already present

| Mechanism | Platform | Purpose |
|---|---|---|
| `BandwidthProbe`, `BufferingQualityController` | Both (shared) | Adapt quality to measured throughput |
| `UpstreamReadMeter` | Both | Buffer/read diagnostics |
| `LiveTVGuideResidencyQueue` | Both | Bounded guide residency |
| `LiveTVWatchStatsMonitor` | Both | Live watch statistics |
| `TVFrameHitchMonitor` | tvOS | Frame hitch overlay |
| `KyroPerformanceSectionTally` | iOS | Section render tally |
| `LiveTVStartupDiagnostics` | Both | Startup phases |
| `KyroRadioPlaybackMachine` | iOS | Radio state machine |
| `KyroRadioSearch` / journal timing | tvOS | Search and metadata timing |

## 5. Minimum device measurement plan

One session per platform, with a redacted export, is enough to replace
"suspected" with evidence:

**iPhone (Build 17):**
1. Cold launch → Home usable; warm launch.
2. Movie/TV scroll, detail open/back; measure first-frame and hitches.
3. Live TV guide browse for 15 minutes with EPG updates; note request counts.
4. One catch-up A/B (Build 14 vs 17) on the same channel/programme.
5. Radio 30 minutes + podcasts + Sports + repeated room changes; record RSS
   and memory warnings.
6. Sports Hub unexpected-pause check (still open).

**Apple TV (Experimental 11):**
1. Cold launch → Home usable (startup trace).
2. Guide/categories with >26k channels; focus latency.
3. Radio metadata `first_track` / `track_change` timings.
4. Rapid Radio → movie → Back → Radio → Live TV switching (ownership).
5. 30-minute playback then browse; responsiveness.

Do not claim device improvements from host fixtures alone. Label every number
with its source.

## 6. Recommended performance priorities

1. **P1:** capture the two device baselines above.
2. **P1:** if iOS Build 18 is a performance milestone, fix only what the
   baseline shows (likely artwork request sizing and podcast restore), not a
   broad rewrite.
3. **P2:** keep tvOS's "no whole-catalog on main thread" rule explicit in the
   shared policy.
4. **P2:** unify the timing journal vocabulary so both platforms' exports can
   be read the same way.
