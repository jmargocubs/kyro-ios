# 03 · Playback architecture and seamless Live TV time-shifting

**Outcome.** Build 14's playback core is sound and should be protected, not rewritten. Seamless
live rewind and a simple Start Over button can be built on the current AetherEngine pin and the
Build 14 seek coordinator without an engine change. Two facts still need the owner's phone and
provider: how far behind real time the live stream runs, and how soon the provider's archive has
the last minutes. A local DVR window, which would make short rewinds instant, is already in the
pinned engine and unused; the Build 14 report said it needed an engine change, which is not the
case.

Evidence levels used below: **source** (read in code), **fixture** (host checks with fake engine
and stepped clock), **device** (owner acceptance on the iPhone 16 Plus), **unverified**.

## 1. Playback architecture by media type

| Media | Session owner | Engine lifecycle | Pause/resume rules | System media | Evidence |
|---|---|---|---|---|---|
| Silo movies and episodes | `PlayerViewModel` + `AetherPlaybackController` | One engine per player presentation | Silo's own (Build 9 era), interruption and route handling in the engine | Owns Now Playing via `AetherVideoNowPlayingCoordinator` | source, device (Build 14 check 11) |
| Live TV, catch-up, Start Over | `LiveTVService` → `LiveTVPlayerSession` | One engine for the whole app session, reused across channels and archives | `LiveTVPlaybackController` state machine; engine pauses accepted, bounded recovery | None | source, fixture, device (9 of 10 checks) |
| Sports Hub | Same Live TV session through `KyroSportsPlaybackDriving` | Same engine | Same | None | source, fixture; device pending |
| Radio | `KyroRadioPlayer` (AVPlayer) / `KyroIPTVAudioEngine` (Aether audio-only) | Per station | Three bounded reconnects | Owns Now Playing | device (Builds 128, 141, 157) |
| Podcasts | `KyroPodcastPlayer` (AVPlayer + audio tap) | Per episode | Remote commands, skip intervals | Owns Now Playing | device (Build 157) |
| PiP | `PictureInPictureCoordinator` | Binds the playing AetherEngine | PiP pause is the viewer's | AVKit | device (Build 14) |

### Strengths to protect (Build 14)

1. **Single owner for Live TV and Sports** (`LiveTV/LiveTVModels.swift:1825`, `Kyro/Sports/Playback/KyroSportsPlaybackCoordinator.swift`). Sports never creates a second player.
2. **Generation-tagged engine events.** Stale callbacks from an earlier load are dropped.
3. **Pause attribution.** Every pause carries a source (`viewer`, `pip`, `exclusivity`,
   `engine_unrequested`, interruption). Engine pauses are not echoed; recovery is one resume after
   1 s, foreground only, never in PiP, never after an interruption, at most 3 per 10 minutes, at
   least 30 s apart (`LiveTVModels.swift:1425-1700`).
4. **Archive seeking** (`LiveTV/Archive/LiveTVArchivePlayback.swift:93-310`): pending target
   shown at once, latest press wins, held-data seeks are local, one debounced provider request
   (0.35 s) for anything else, landing correction on the minute for 12 s, continuation loads keep
   the transport and a viewer pause. The owner reports seeking now feels nearly instant.
5. **Overlay policy** (`LiveTVSurfaceStatus`): only first connection and real failure draw on the
   video.
6. **Diagnostics**: `LiveTVPlaybackEventLog` (400 entries) plus the redacted export in Settings ›
   Live TV Diagnostics.

Fixture evidence re-run for this audit (2026-12-08, Mac host, no simulator):
`scripts/run-build14-livetv-host-checks.sh --build14-only` → 121 checks passed; sustained 600
operations, 1 load, log capped at 400; 5 presses → 1 provider request, exact landing 2.10 s
after the first press on the fixture clock.

### Remaining weaknesses (demonstrated vs theoretical)

| ID | Kind | Finding |
|---|---|---|
| P-07 | Demonstrated on device in Build 13; fix unverified | Sports Hub "plays, then pauses until Play". Build 14 stops the app from latching any engine pause, and logs the origin. Sports still moves the layer and binds PiP during the first seconds of playback (after first `.playing`), which is one of the candidate triggers. Needs the owner's test and, if it recurs, a diagnostics export. |
| P-06 | Known limitation | Live TV does not own Now Playing or remote commands. A headphone or Control Center pause cannot be attributed, and the 1 s recovery grace could resume a pause the viewer made from outside the app while Kyro is in the foreground. Low frequency; logged. |
| P-09 | Theoretical | `KyroPlaybackExclusivity` only arbitrates radio and podcasts (`Kyro/Radio/KyroRadioPlaybackMachine.swift:282`). Live TV in PiP plus a Silo movie started from Watch are not asked to yield to each other by this object. Whether another path stops Live TV was not found in source. Needs one device check before any change. |
| P-10 | Architectural | PiP binds `AetherEngine` directly, so any second engine needs a PiP abstraction first. |
| P-11 | Unmeasured | Seek confirmation bounds (6 s, 1.5 s, 10 s reconcile) were chosen, not measured. Nothing the viewer sees waits on them. |
| P-13 | Architectural | The engine pin is about 23 upstream releases behind (7.56 vs 7.79.1) and carries two Kyro patches. Each month of drift raises the cost of taking a fix. |

### Topics with no new finding

- **Command routing:** viewer, PiP, exclusivity, interruption and engine sources are distinct and
  logged (source).
- **Audio session:** each owner activates `.playback`; release follows `AetherAudioSessionOwnership`
  ("last one out"). Radio and Podcasts use `.longFormAudio`.
- **Resource cleanup:** Stop, Return to Live, channel change and new loads cancel pending seeks;
  fixture shows no timers left after 600 operations.
- **Network recovery:** in-place renewal, retunes at least 20 s apart, three per tune, then a
  failure with Retry (fixture).
- **Hardware decoding, HDR, Dolby Vision, subtitles, audio tracks:** engine-owned on the Silo
  path (native route for HEVC/H.264/hardware AV1; Dolby Vision and Atmos signalling kept; ASS via
  libass). No Kyro defect found. Live TV audio-track switching inside an archive needs a
  re-request (engine contract, AE#958).
- **Long-running playback and memory:** not measured on device. Fixture only covers state.
- **A/V sync:** engine-owned; `setAudioDelay` exists in the engine but Kyro exposes no control.

## 2. Seamless time-shifting: what exists today

| Capability | Today | Where |
|---|---|---|
| Catch-up of a finished programme | From the programme timeline (portrait) or programme panel (full screen) | `LiveTVService.playFromArchive` (`LiveTVArchivePlayback.swift:317`) |
| Start Over of the current programme | Implemented as `.startOver` request; reachable only from the **START** chip on the timeline row | `LiveTV/LiveTVWatchView.swift:827-842` |
| Seek bar, ±10 s skips, Return to Live | Only while playing an archive | `LiveTV/LiveTVPlayerChromeLayout.swift:57-64` (`isSeekable = playback != .live`) |
| Archive reaching the live edge | Ends and returns to live automatically | `LiveTVArchiveEndAction.resolve` |
| Local DVR | None; live loads `LoadOptions(isLive: true, liveJoinProfile: .fastZap)` | `LiveTV/LiveTVPlayerView.swift:51` |

So the owner's description is accurate: on a live channel there is no rewind control in the
player, and Start Over hides in the programme list.

## 3. Technical investigation

| Question | Finding | Evidence |
|---|---|---|
| Does the archive endpoint serve the currently airing programme? | The request model supports it (`.startOver`, duration through programme end). Build 14 checklist item 8 asked the owner to try Start Over; the owner's list of nine passes names catch-up seeking but not Start Over by name. **Treat as needing explicit confirmation.** | `LiveTVArchiveModels.swift:233-271`, `BUILD14-PLAYBACK-RELIABILITY.md` §14 |
| Archive availability delay | Unknown for this provider. The app assumes at least 60 s after programme start (`minimumElapsed`, `LiveTVArchiveModels.swift:215`) and keeps Start Over skips 30 s behind the broadcast (`LiveTVArchivePlayback.swift:58-61`). | source |
| EPG timestamp accuracy | Xtream short EPG uses Unix times; XMLTV parsed with offsets and DST resolution. Programme overruns (the 6:15 game example in Build 166) mean EPG boundaries are approximate. | `LiveTV/EPG/XMLTVTimestamp.swift`, `BUILD166-IMPLEMENTATION.md` |
| Time zones | Handled well: `LiveTVPanelClock` cross-checks `server_info.timezone` against `time_now`/`timestamp_now`, falls back to the observed offset, refuses catch-up when unknown, and records device clock skew. | `LiveTVArchiveModels.swift:101-183` |
| URL formats | `/timeshift/{user}/{pass}/{minutes}/{YYYY-MM-DD:HH-MM}/{stream}.ts` first, then `timeshift.php`; the format that works is remembered per provider. | `XtreamArchiveURLBuilder`, `LiveTVArchiveVerification` |
| Minute granularity | Requests start on whole minutes; the coordinator seeks to the exact second inside the new data. | `LiveTVArchiveRequest.requestStart`, `LiveTVArchiveSeekPolicy.landingCorrection` |
| Programme boundaries | A request is tied to one programme: `shifted(toProgrammeOffset:)` clamps to `[0, duration − 60 s]`. Rewinding past the programme start is not possible inside one request today. | `LiveTVArchiveModels.swift:274-281` |
| Current programme duration | `durationMinutes` runs to the programme's scheduled end; the stream ends at the live edge earlier. Overruns past the EPG end would cut off. | `LiveTVArchiveModels.swift:269` |
| Live-edge detection | For archive: `reachableOffset` from wall clock minus programme start. For live (no DVR): none. The live picture itself lags real time by an unknown amount (provider buffer plus `.fastZap` holdback). | `LiveTVPlaybackPosition.archive` |
| Incomplete archive coverage | The panel's per-programme `has_archive` wins; retention minus 15 min margin; a failed format falls back once. A gap inside an archive surfaces as a read error the engine reports (`sequentialOrigin`). | `LiveTVCatchupAvailability.evaluate` |
| Session ownership | Live → archive → live already runs through one session and one connection. | Build 166, Build 14 fixtures |
| PiP during transitions | Live → archive keeps the engine and its layer. AVKit's PiP window will show different controls for a non-live load (archive loads are `isLive: false`). Not verified on device. | source |
| Stream-health accounting | Seeks no longer count as stalls (Build 14). Archive loads have their own `startup_timing` purposes (`catchup`, `start_over`, `return_live`). | `LiveTVLoadTimeline` (`LiveTVModels.swift:1015`) |
| Failure recovery | An archive that fails before start tries the other URL format once, then the failure panel offers Watch Live. | `bindArchiveEvents` (`LiveTVArchivePlayback.swift:395-415`) |

**Feasible on the current pin and Build 14 architecture: yes.** Everything needed is app-level:
chrome policy, a request type that is not tied to one programme, and wiring into the existing
coordinator.

## 4. Proposed design (for the roadmap; not implemented)

### Simple Start Over button (owner-approved)

- One round button in the existing player chrome (portrait watch screen, full screen and
  landscape), shown only when the current programme's `LiveTVCatchupAvailability` is `.playable`.
- One tap calls the existing `playFromArchive` for the current timeline entry. No dialog, no new
  screen, no menu. While already in Start Over, the button is hidden (Return to Live is shown).
- Chrome policy stays pure: add a `canStartOver` input to `LiveTVPlayerChromeLayout`.

### Direct live rewind (owner-approved direction)

1. **Capability.** In live mode, offer skip-back and a draggable bar from programme start to the
   live edge when the current programme is catch-up playable. Skip-forward stays hidden at live.
2. **First rewind.** Build a `.startOver` request whose target offset is
   `now − programmeStart − liveDelay − skip`, then hand it to the existing seek coordinator so
   minute-start and exact-second landing work as they do today. The new load is a continuation
   (no "Connecting…", transport stays), journaled as `timeshift`.
3. **Live delay.** Use a measured per-provider constant (see section 5); until measured, assume
   the archive needs about 30 s at the edge (today's clamp). Consequence: the first press from
   live lands roughly 30 to 60 s back, not 10 s. A local DVR window removes this (section 6).
4. **Past the programme start.** Introduce a time-window archive request (start minute, duration
   to now plus margin) that is not clamped to one programme, used only for time-shift. Catch-up of
   a chosen programme keeps today's programme-scoped request. The bar can then show the previous
   programme's tail without a second gesture.
5. **Forward to live.** Skips forward stop 30 s short of the edge; reaching the end returns to
   live (existing `LiveTVArchiveEndAction`). The LIVE pill returns to live at any time.
6. **PiP.** No new binding; confirm on device that PiP continues across the live → archive load.
7. **Failure.** If the archive cannot play, stay on live and show nothing new; record
   `timeshift_unavailable reason=` in the journal.

Complexity: medium (chrome policy, one new request kind, coordinator entry point, tests).
Regression risk: medium, contained to Live TV archive paths, which already have about 300 fixture
checks.

## 5. Measurements needed before building

| Measurement | How | Pass condition |
|---|---|---|
| Live delay vs wall clock | Owner watches a channel with an on-screen clock; journal records `behind_live` estimates | Documented per provider |
| Archive availability at the edge | Opt-in probe button in Live TV Diagnostics (Release build, logs no URLs): request the current programme starting 1, 2 and 5 minutes ago, record the first frame and how far the stream runs | Known minimum lag |
| Start Over on a currently airing programme | Owner taps START on three channels | Plays from the start within 3 s |
| Archive request extending into the future | Same probe with duration past "now" | Provider answers 200 and grows or ends cleanly |
| PiP across live → archive | Owner test | PiP stays up, picture continues |

## 6. Local DVR and how it complements provider catch-up

The pinned engine already offers it (`Packages/AetherEngine/README.md` "Live TV / DVR";
`docs/api.md` rows for `dvrWindowSeconds`, `setNativeLiveDVRLimits`, `seekableLiveRange`,
`liveScrubThumbnail`, `startRecording`):

- `LoadOptions(isLive: true, dvrWindowSeconds: N)` keeps a sliding window of the live session on
  disk (remuxed fMP4 on the native route, a packet ring on the software route).
- Budget: a quarter of the volume's free space, at most 2 GiB, at least 64 MiB; with several
  engines each takes a share of what is left. `setNativeLiveDVRLimits` lets the app set a smaller
  lease and a free-space floor.
- `seekableLiveRange` is the honest rewind range; `seekToLiveEdge()` is Return to Live without a
  new provider connection; scrub thumbnails come from held data.
- `clampsLiveResumeToWindow` handles a pause longer than the window.
- `startRecording(to:)` records from the same connection (relevant for providers capped at one
  connection).

| Topic | Assessment |
|---|---|
| Memory vs disk | Disk, by engine design. RAM would hold only a few minutes at 3 to 8 Mbit/s. |
| Storage | 0.7 to 1.8 GB per 30 minutes at 3 to 8 Mbit/s. A 10 to 15 minute window (about 0.25 to 0.9 GB) is a sensible first lease. |
| Low storage | Engine budget plus app floor via `setNativeLiveDVRLimits`; window shrinks rather than fails. |
| Cleanup | Engine-owned on stop and source change; verify on device that nothing is left after a force quit. |
| Live edge and seeking | Engine clock fields; seeks inside held data are local and immediate. |
| A/V sync | Unchanged native route. |
| Network interruption | `liveSourceReset` parks the session; cached DVR remains readable (`liveSourceReplayExhausted`). |
| Channel switching | Window resets per channel (one source). |
| Background and PiP | Native route, same as today. Battery and thermal cost of continuous disk writes: unmeasured. |
| Privacy | Temporary media in the app container; excluded from backup by the engine's cache location (verify). |

**Complement.** Short rewinds (inside the window) become instant and need no provider request;
longer ones and Start Over use provider catch-up; channels without catch-up gain a rewind window
for the first time. This is an app configuration change plus UI, not an engine modification.
It still needs owner approval and device measurement (disk writes, battery) before it ships.

## 7. Recommendation

1. Keep Build 14's controller and coordinator unchanged.
2. Run the section 5 measurements first: the owner's Start Over and clock checks need no code;
   the edge probe is a small opt-in diagnostics addition with no player changes.
3. Implement the Start Over button and live rewind on provider catch-up first (milestone M2).
4. Prototype the local DVR window behind a Live TV setting, off by default, after M2 is accepted,
   then combine: DVR for short rewinds, catch-up beyond the window.
