# Kyro X iOS Build 12: Live TV and catch-up performance

Branch `kyro/ios-staging-after-build11`, cut from Build 11's tip `b3b7c8cc` (left untouched on
`kyro/ios-staging-after-build10`). `kyro/ios`, `kyro/ios-accepted-build9` and the Build 9/10 tags
are unchanged. No IPA was built or published.

The [extended milestone](BUILD12-LIVETV-EXTENDED.md) supersedes this initial report's
provenance, timing definitions, seek implementation and benchmark interpretation.

## Outcome

Kyro's own share of the Live TV critical path was already small in Build 11: 1 to 49 ms from tap
to load request, 0 to 30 ms stopping the previous stream, 20 to 135 ms dispatching the load. The
rest, 1.1 to 3.2 s, is AetherEngine's live join plus the provider. The brief rules out the
engine levers that set that floor, so Build 12 does three things instead:

1. Measures every load properly, so the join can be attributed: load return, the engine's own
   first-frame signal and motion, for every kind of load.
2. Fixes archive seeking, which had real defects: repeated skips did not add up, the bar snapped
   back, older seeks could override newer ones, and a forward skip could move backwards.
3. Moves the tapped channel's guide refresh off the main actor's join window.

Startup and switching speed gains are expected to be small and are unmeasured until a device run.

## Critical path (Build 11, from code and the device journal)

Tap → `LiveTVService.choose` / `playFromPlayerPicker` / Sports `sportsStartPlayback` →
`LiveTVPlayerSession.play` → `LiveTVPlaybackController.start` (generation bump, 30 s startup
timer) → `session.load`: `engine.stop(final: false)` (same engine, audio session kept) → main-actor
task → `AetherEngine.load(isLive, .fastZap)` → TS is remuxed to loopback HLS for AVPlayer →
`playbackPhase == .playing` → controller `.playing`.

- One AetherEngine per session, reused across switches, archives and covers (verified,
  `enginesCreated == 1`).
- Latest request wins: a generation tag on every engine event, `loadTask` cancellation and a
  stop before each load (verified in tests, one provider connection at a time).
- Audio session: the engine activates it off the main thread; Kyro releases it only on a final
  stop. Not on the switch path.
- Every Build 11 device start took the `loopback` route (raw MPEG-TS).
- Catch-up is a separate provider stream (`sequentialOrigin`, declared duration). There is no
  local live DVR: `dvrWindowSeconds` is nil, so live rewind is always a provider archive request.

Ruled out with evidence:
- Background scrub stills: ineligible for live and `sequentialOrigin` sources
  (`HLSVideoEngine` still-ladder gate), so no second provider connection.
- Archive listing parse: already off-main (`Task.detached`).
- Journal and diagnostics writes: async on utility queues.
- Sports: no pre-play probe; attempts play straight into the session and fallback is bounded
  (12 s per attempt, 30 s total).
- Engine init: one cold sample (1,156 ms total) matches the warm median, so prewarming the
  engine has no evidence behind it yet. `init_ms` is now journaled.

## Implemented (commits)

- `d3148fac` perf(livetv): time every load to its first frame and coalesce archive seeks
  - `LiveTVLoadTimeline` and `load_timing` journal lines: `purpose` (tune, switch, sports,
    catchup, start_over, return_live, retune, retry, other), `route`, `outcome` (completed,
    failed, replaced, stopped, no_frame), `load_return_ms`, `first_frame_ms`, `motion_ms`,
    `engine=cold init_ms=` or `engine=warm`. Milestones are stamped when the engine publishes,
    not when Kyro handles the event. First frame comes from AetherEngine's
    `hasFirstFrameReadyForDisplay`, which resets on every load. A load that moves without
    that signal is written as `no_frame` after 5 s, never as a guessed frame.
  - Archive seeks: `pendingArchivePosition` on the session (observed, so the bar redraws on the
    press), a seek serial (latest wins), `beginArchiveSeek` / `performArchiveSeek` /
    `correctArchivePosition`. `LiveTVService.requestArchiveSeek` / `requestArchiveSkip` replace
    the async versions at all four call sites.
  - `LiveTVArchiveSeekPolicy`: a refused forward move within 75 s retries in place at 0.4 s and
    0.8 s (no provider request); re-requests wait 0.35 s and only the newest target is
    requested; after a minute-aligned re-request, an in-place correction to the exact target
    retries every 0.75 s for up to 8 s. Journal: `archive_seek_engine ms=`,
    `archive_seek_rerequest waited_ms=`, `archive_seek_landing ok= delta_s= ms=`.
  - `scripts/livetv-journal-benchmark.py`, `scripts/run-build12-livetv-host-checks.sh`,
    `iosApp/Tests/LiveTVBuild12PlaybackHostChecks.swift` (57 checks).
- `dcf35830` perf(livetv): refresh the tapped channel's guide after its stream starts
  (waits for playing, failure or 2.5 s).

Defects found and fixed (each has a host check):
1. Repeated archive skips did not add up: the target came from the engine clock, which had not
   moved yet, so two +10 s presses moved 10 s.
2. Scrub snap-back: on release the thumb jumped to the old position until the seek landed, and
   the timeline only ticked once a second.
3. No latest-wins on archive seeks: an older seek's late refusal could re-request over a newer
   target.
4. A forward skip past the downloaded data re-requested from the minute floor, so it could land
   up to 59 s before the target (a forward press that went backwards). Now it waits in place
   first, and corrects to the exact target after a re-request.
5. A re-request for the minute already playing would have restarted nothing and left the bar
   stuck (`controller.play` is a no-op for the same request). It now waits in place instead.
6. Timeline milestones were stamped at handling time instead of publish time (caught by the new
   checks before commit).

## Benchmarks

Device journal copied read-only over USB (no app interaction), split by `app launch build=N`:
`python3 -I scripts/livetv-journal-benchmark.py build11=kyro-lifecycle.log#11`.

| operation (ms) | Build 9 | Build 10 | Build 11 (n / median / p90 / max) |
|---|---|---|---|
| fresh start, tap to motion | - | - | 3 / 1158 / 1951 / 1951 |
| channel switch, tap to motion | - | - | 1 / 3163 / 3163 / 3163 |
| catch-up, request to motion | 1 / 1234 | 1 / 1014 | 2 / 937 / 981 / 981 |
| Return to Live, request to motion | 1 / 2191 | - | 2 / 1038 / 2402 / 2402 |
| rebuffer duration | - | - | 1 / 85 |

These samples are too few to support percentiles; they are the baseline, not a verdict. Build 12
has no device samples yet. No Start Over, buffered-seek or remote-seek samples exist for any
build: Build 11 logged no seek lines.

Targets against what this architecture allows:
- Warm start and switching under 1 s: the fresh median sits near the engine's `.fastZap` floor
  (two finalized keyframe segments at 1x, plus up to 2 s grace). Going lower needs
  `liveStartupGraceSeconds` or `liveStartupSingleSegmentMinimumSeconds`, which is the
  automatic-grace behaviour the brief froze.
- Buffered rewind under 500 ms: not possible on live, because there is no local DVR. Inside a
  catch-up programme, in-place seeks are now timed (`archive_seek_engine ms=`).
- Start Over and catch-up 1 to 2 s: catch-up already measures about 1 s.
- Return to Live under 1 s: one sample at 1.04 s and one at 2.4 s. It is a fresh live join, so
  it shares the live floor.

## Resources and reliability

No new connections, timers that outlive a load, or polling beyond the bounded loops above (a
100 ms check for at most 2.5 s after a tune; seek retries for at most 1.2 s, then 8 s). Seek
coalescing cuts provider requests during scrubbing and repeated skips. Memory: one small struct
per load. CPU, battery and memory were not measured on a device.

## Rejected or not attempted

- Tuning `liveStartupGraceSeconds` / single-segment start: the largest lever, but frozen by the
  brief.
- Engine prewarm before the first tap: one cold sample shows no cost.
- Enabling the engine's live DVR (`dvrWindowSeconds`): would give instant live rewind, but it is
  a feature with disk, battery, PiP and live-edge risk, not a performance fix.
- Shorter archive startup timeout (30 s today, up to about 60 s with the URL-format fallback):
  no failure evidence.
- Hiding "Connecting…" at first frame rather than motion: wait for the `first_frame_ms` vs
  `motion_ms` gap on a device first.
- Deferring archive listings: the fetch overlaps the join, but its parse is already off-main and
  delaying it would leave the programme list empty.

## Regression evidence (host, no simulator)

Build 12 playback 57; Live TV failures 44; startup timing 21; Build 166 Live TV 107 and playback
17; Build 165 Live TV 126, playback 32, search/favorites 31; Build 164 200; Build 163 96; Build 162
119 + Radio Now Playing 22; Build 161 125; Build 146 73; Sports broadcast ranking 114; channel
relevance 30 + 11; player startup (failure, retry, reuse, replacement, PiP adoption); Build 140
IPTV audio 54; Build 128 Radio 120 + settings backup 20 + 101; Build 129 navigation/PiP 66; journal
benchmark self-test. All passed. XCTest bundles that need a simulator were not run.

Release compile: `xcodebuild -scheme Silo -configuration Release -destination generic/platform=iOS
-jobs 2 build`, unsigned, Rooms overrides, `CURRENT_PROJECT_VERSION=12`: BUILD SUCCEEDED. arm64,
`com.cubbiestream.kyro.rooms` 1.0.166 (12), minimum iOS 18.0.

## Physical iPhone checklist

1. Fresh start from each entry point: categories, Favorites, Recents, Live TV search, global
   search, guide, Sports Hub, Live Now, Other Feeds, and returning from Radio/Movies.
2. Ten channel switches (picker and channel up/down), including five fast taps: the last channel
   plays, with no overlapping audio and no stale picture.
3. Catch-up from earlier today and yesterday; Start Over on the current programme.
4. In catch-up: press +10 s three times quickly (it should move 30 s), −10 s twice, drag the bar
   and release (the thumb stays put), then jump an hour ahead.
5. Return to Live from catch-up and from Start Over.
6. PiP, background audio, and a Sports event with Other Feeds when one is live.
7. Afterwards, copy `kyro-lifecycle.log` and run
   `scripts/livetv-journal-benchmark.py build11=...#11 build12=...#12`.

## Packaging readiness

Ready for one consolidated testing IPA from `dcf35830` (or the docs commit above it) using a copy
of the Build 10 `release.zsh` with build 12. Not built and not published, per the brief.

## Roadmap

1. Collect 20 or more Build 12 samples per operation, then decide on the frozen grace lever as an
   A/B with Jon's approval.
2. Engine live DVR behind a Labs switch, for real buffered live rewind.
3. Hide the status capsule at first frame, if the device gap justifies it.
4. Track reliability history for ordinary Live TV channels, not only Sports.
