# Kyro X iOS Build 14: playback architecture audit and reliability overhaul

Branch `kyro/ios`, from the Build 13 development baseline `50c4f5aa`
(`kyro-ios-v1.0.166-build13-dev`). No IPA was built or published; packaging waits for the owner's
review of this report. The AetherEngine pin (`f470d8dc` plus the two tracked patches) is unchanged.

Build 13 failed physical acceptance: a Sports Hub event started and then paused until Play was
pressed, catch-up seeking was very poor, and the buffering pop-up stayed. Build 14 fixes the app's
playback state handling, rebuilds archive seeking around a testable coordinator, removes every
transient overlay from the video, and adds a shareable, redacted playback diagnostics export.

Everything below marked **fixture** was measured with deterministic host fixtures (real
controller, session and seek coordinator, fake engine, stepped clock). It proves the app's state
handling, not real provider or engine timing. Nothing here was run on a simulator or a device.

## 1. Playback architecture

**Ownership.** `LiveTVService` owns the only `LiveTVPlayerSession` (lazy). The session owns one
`AetherLiveTVEngine` (created on the first load, reused for every channel, archive, cover and
Sports event) and the engine-free `LiveTVPlaybackController`, the policy state machine
(`stopped / connecting / playing / buffering / paused / failed`). Every player view only hosts the
engine's surface: full-screen and landscape `LiveTVPlayerView`, portrait `LiveTVWatchView`, the
Live TV inline player and `KyroSportsInlinePlayer`. The engine moves its single layer to the
surface bound last.

**Engine callbacks.** Combine sinks on `playbackPhase`, `liveSourceReset` and the first-frame
latch call the adapter, which calls the session. The session tags each event with the generation
current *at publish time* and handles it on the next main-actor turn (`deliver`), so a stale event
from an earlier load is dropped by generation. This part was sound.

**Command paths into the engine.**

| Path | Before Build 14 | Now |
|---|---|---|
| Viewer Play/Pause | `togglePlayback` | same, logged `src=viewer` |
| Radio or podcast starts | `yieldToRadio` pauses | same, logged `src=exclusivity` |
| Audio interruption, route loss | adapter observers pause | same; also claims an engine pause that arrived first |
| AVKit PiP Play/Pause | reaches the engine directly, bypassing the controller | unchanged path; the controller now attributes it (`src=pip`) |
| Engine-originated pause (stall re-assert window, AVKit reconcile, background teardown) | controller paused the engine **again** and re-paused every later motion | accepted without an echo; bounded recovery (below) |
| Stop | views, presentation, service | same, logged with `viewer`, `view_lifecycle` or `app` |

**Sports Hub.** `KyroSportsPlaybackCoordinator` starts the stream through the same session while
the inline frame still shows "finding", and only after the first `.playing` does it present the
inline player, which then mounts the surface and binds Picture in Picture. So Sports moves the
layer and binds PiP during the first seconds of playback; ordinary Live TV binds them at the start.

**Duplicate responsibilities and conflicting state machines found.**

1. *Pause latch versus engine recovery.* AetherEngine documents that AVPlayer can drop to `.paused`
   with no user action after a stall, and re-asserts play itself within a bounded window
   (`stallRecoveryWindowSeconds`, issues #65/#93). The controller treated the same reading as a
   system pause, called `engine.pause()` (which the engine counts as a user pause, clearing its
   interruption-resume flag and its play intent), and then paused every later `.playing` as "the
   engine resuming on its own". Two state machines made opposite decisions about one event, and
   the app's won.
2. *Interruptions handled twice.* The engine and the adapter both observe
   `AVAudioSession.interruptionNotification`. When the engine's pause arrived first, the controller
   recorded a non-resumable pause, so the interruption's end (`shouldResume`) was ignored.
3. *Seek completion decided twice.* The engine publishes seek tickets; the adapter also polled for
   8 s and matched only part of the ticket stream.
4. *Seeking reported as buffering.* The adapter mapped the engine's `.seeking` to `.rebuffering`, so
   every seek put the controller into `buffering`, armed the stall timer, showed "Buffering…" /
   "Seeking…", forced the controls up, and counted as a stall in Sports Hub stream health.
5. *Continuation loads looked like new tunes.* An archive seek's provider re-request went through
   `connecting`, which hid the transport control and showed "Connecting…" mid-programme, and
   dropped the viewer's pause.

## 2. Sports Hub unexpected pause: root cause

**Proven in code and fixtures:** the symptom "plays briefly, pauses, Play resumes it" is exactly the
controller's response to any engine pause it did not request (finding 1). Once it latched, nothing
but the viewer could undo it: the engine's own recovery was paused again by the app.

**Not proven on the device:** which engine event produced the first pause on the owner's iPhone.
The engine-documented candidates are a spurious AVPlayer pause after a stall, the native seek
reconciliation that reads a stable pause as an external command, AVKit's sample-buffer
`setPlaying(false)` around the PiP bind that Sports performs after motion, and the interruption
ordering race. None of them needs a code change in the app any more: whatever pauses the engine,
the controller no longer locks it. The new diagnostics record which one it was
(`engine_paused src=…`, `engine_resume_accepted`, `pip_bound`, `pause_claimed`).

**The fix** (`LiveTVPlaybackController`):

- An engine pause the app did not ask for is recorded as `engineUnrequested`, with no pause echoed
  back; if the engine resumes itself, that motion is accepted.
- If it does not, one resume is issued after a 1.0 s grace, only in the foreground, never in
  Picture in Picture, never after an interruption or route loss claimed the pause, never after the
  source was lost. At most three per rolling ten minutes, at least 30 s apart. Each resume needs a
  new unrequested pause: it is not a timer that keeps forcing playback.
- A pause in the PiP window remains the viewer's; a viewer pause still stands over any engine
  resume; buffering never becomes a pause.

## 3. Build 13 regressions

The Build 12 → 13 source change was small and did not touch the pause path (unchanged since
Build 9). Build 13 did make catch-up worse:

- `seekArchivePosition` waited up to **8 s** per call. Build 12 returned at once. The landing
  correction after a re-request (12 s budget at 0.75 s steps in intent) therefore got about one
  attempt, and the in-place held retries (0.4 s, 0.8 s) each blocked up to 8 s.
- It matched only `.programmatic` seek events. A seek the engine deferred (`.deferred` origin)
  waited the full 8 s.
- A rejection for any reason other than "not seekable" (for example no active session) became
  `.superseded`, and an unconfirmed seek dropped its target: the press did nothing and the viewer
  had to press again.
- The status capsule was moved, not removed, and seeks now labelled it "Seeking…".

## 4. Catch-up seeking from first principles

**What the provider gives.** An Xtream archive is one forward-only HTTP stream per request, starting
on a whole minute, whose range answers cannot be trusted (AetherEngine #346). The engine plays it
as a sequential origin with a declared duration, can seek inside the span it holds (AE#958), and
refuses anything else as `sourceNotSeekable`. Exact second-level seeking is only possible inside
held data; anywhere else needs a new provider request on the target's minute, then a move to the
second once that data has arrived.

**Strategy now** (`LiveTVArchiveSeekCoordinator`, testable, used by the service):

- Each press sets the pending target synchronously (the bar and the next press see it) and goes to
  the engine; latest wins, older answers do nothing.
- Inside held data: a local move. A refused forward move within 75 s is retried in place briefly.
- Elsewhere: one provider request for the newest target, debounced 0.35 s, as a **continuation** of
  the same viewing: no "Connecting…", the transport stays, a viewer pause carries over (the new
  load is paused when it returns, before any sound) and it is still bounded by the 30 s startup
  timeout.
- Unconfirmed seeks are reconciled against the engine's real position: within 10 s of the target
  they count as landed; otherwise they are re-requested. The viewer never has to press again.
- The landing correction on the new minute keeps trying while data arrives, paused or playing, for
  12 s, then leaves the picture on the minute (the provider's own granularity) and says so.
- Stop, Return to Live, channel changes and any new load cancel every pending seek (serial and
  generation checks).

**Confirmation** (`LiveTVSeekConfirmation`, pure): any of our ticket origins, any rejection sends
the caller to a re-request, a `.stalled` ticket gets 1.5 s for a late landing, the settled clock at
the target confirms a landing without an event, 6 s overall. These bounds are chosen, not measured
on the provider; nothing the viewer sees waits on them any more.

The engine's `.seeking` is now its own phase: the controller stays `playing`, nothing is drawn, the
stall timer still bounds it, and Sports health no longer records seeks as stalls.

## 5. Buffering overlay removal

Owner decision implemented on every Live TV surface: `LiveTVSurfaceStatus` allows only a first
connection (a viewer tune with nothing on screen yet) and a genuine failure. Buffering, seeking,
reconnecting and continuation loads draw nothing. The status capsule in `LiveTVPlayerView`
(full-screen, landscape, catch-up, PiP restore) and `LiveTVInlineStatusOverlay` (Live TV inline,
portrait watch screen, Sports inline) both go through it. Controls also stop popping up on every
rebuffer: buffering now auto-hides like playing. Failure panels with Retry / Watch Live stay.

## 6. Stability and recovery

- Unrequested pauses: recovered as above, bounded and logged.
- Interruptions: an engine pause followed by the interruption is claimed by it; its end resumes it
  when the system allows (Build 13 ignored that end).
- Network loss: unchanged bounded policy (in-place renewal, retunes 20 s apart, three per tune,
  then failure with Retry); verified again with fixtures, no loop left armed.
- Paused stream whose source died: not reconnected until Play.
- Startup speed: the tune path is unchanged apart from logging.

## 7. Diagnostics

`LiveTVPlaybackEventLog` (400 entries, in memory, also written to the lifecycle journal as
`livetv_pb`) records per session number and request (engine load) number: every command with its
source, engine phases (on change), unrequested pauses and recoveries (or why skipped), stale
events, motion, timeouts, failures, every seek with its outcome and timing (`seek_request`,
`seek_landed delta_s=`, `seek_refused`, `seek_rerequest`, `seek_reconciled`,
`seek_landing_gave_up`), continuation loads and PiP ownership (`pip_bound`,
`pip_engagement_ended`). Settings › Live TV Diagnostics › **Prepare Playback Diagnostics** builds a
text report (snapshot, events, playback journal lines) and shares it. URLs, credential pairs,
IP addresses and long tokens are redacted again on export. Nothing is sent anywhere.

## 8. Fixture measurements

- Build 14 playback host checks: **121 checks**.
- Sustained run: 600 operations (rebuffers, seeks, viewer pause/resume, unrequested pauses) over
  20 simulated minutes: still playing, 1 load, 1 engine, log capped at 400, no timers left.
- Archive burst: 5 presses past the held data cost **1** provider request; exact landing 2.1 s after
  the first press on the fixture clock (0.35 s debounce plus two 0.75 s landing steps).
- 20 rapid channel switches: latest wins, one engine, at most one open connection.

## 9. Regression results (host, no simulator)

| Suite | Result |
|---|---|
| Build 14 playback | 121 passed |
| Build 12 playback | 69 passed |
| Live TV journal benchmark self-test | passed |
| Live TV playback failures | 44 passed |
| Live TV startup timing | 21 passed |
| Build 166 Live TV / playback | 113 / 23 passed |
| Build 165 Live TV / playback / search layout | 126 / 32 / 31 passed |
| Build 164, 163 | 200 / 96 passed |
| Build 162 / Radio Now Playing, 161, 146 | 118 / 22, 125, 73 passed |
| Build 129 navigation, reachability and PiP | 66 passed |
| Channel relevance, channel search ranking | 30, 11 passed |
| Sports broadcast ranking | 114 passed |
| Rooms | 104 passed |
| Player startup | passed |
| Migration | 51 passed |

Four older checks encoded Build 13 behaviour that Build 14 changes on purpose and were updated: an
unconfirmed seek now keeps its target for recovery (Build 12), buffering lets controls hide
(Build 162), and two source-text checks follow the new Stop call and seek confirmation
(Build 166). The XCTest bundle (`SiloTests`) was not run: it needs a simulator.

## 10. Local DVR feasibility (research only)

AetherEngine already serves live MPEG-TS to AVPlayer through a loopback HLS server and keeps a
resident segment span for sequential origins, and its seek API already distinguishes
`liveWithoutDVR`. A local DVR is therefore mostly an engine feature: retain the loopback segments
of the live session for a window and advertise that window as seekable. Rewind and forward inside
it would be local and near-instant, Return to Live would move to the live edge without a provider
reconnection, and PiP and background behaviour would follow the existing native route.

Cost: 3 to 8 Mbit/s live streams need 0.7 to 1.8 GB per 30 minutes, which rules out RAM beyond a
few minutes and means disk segments with a hard cap and cleanup on stop, channel change and launch.
Beyond the window, provider catch-up takes over. An app-level tee of the stream into a ring file
served back to the engine is possible but duplicates the engine's own segmenter and is not
recommended. Needs separate approval and an engine change.

## 11. Alternative engines

Documented facts are from each project's public pages read on 2026-12-07; items marked *(known)*
are from general knowledge and were not re-verified this session.

| | AetherEngine (current) | AVPlayer | KSPlayer | VLCKit 4 | libmpv |
|---|---|---|---|---|---|
| Live MPEG-TS | yes (FFmpeg remux to loopback HLS) | no (HLS only) | yes, FFmpeg (`KSMEPlayer`) | yes *(known)* | yes *(known)* |
| Provider archive seek | inside held span, else re-request | n/a for TS | README: free "memory cache for fast seek in short time range" | *(known)* demux cache | *(known)* back-buffer cache |
| Live rewind | not yet (see DVR) | HLS DVR playlists only | **paid** ("Live streaming supports rewind viewing") | *(known)* timeshift module | *(known)* cache window |
| Zero-delay switching | no | no | **paid** | no | no |
| PiP | yes (native and sample buffer) | yes | yes (free) | VLCKit 4 *(known)* | none built in |
| Dolby Vision / Atmos | yes | yes | AVPlayer route only | no *(known)* | no *(known)* |
| License | LGPL-3.0 + App Store exception, FFmpeg LGPL dynamic | system | GPL-3.0 (free) or paid LGPL | LGPL-2.1 *(known)* | LGPL or GPL by build *(known)* |
| Size today | 11 MB of FFmpeg frameworks in a 115 MB app | 0 | second FFmpeg (FFmpegKit), not measured | large *(known)* | large *(known)* |

### KSPlayer (primary candidate, per the owner)

- **Availability.** Current `main` (tag 5.6.2, 2026-11-02) ships the core as a prebuilt
  `KSPlayer.xcframework`. Its README table says the GPL core is a dynamic binary "only macOS,
  iSimulator, tvOS": the current free version **does not support a physical iPhone**. Full source
  for all platforms is the paid LGPL edition. Tag **2.3.4** (2025-02-20) still has full GPL-3.0
  source, including `KSMEPlayer`, `VideoToolboxDecode` and `CircularBuffer`, with FFmpegKit
  `from: 6.1.3`. It builds for iPhone under GPL-3.0 but misses about 21 months of work.
- **Paid terms** (issue #731, quoted from the maintainer, not negotiated): personal LGPL source
  licence 9 to 15% of average monthly App Store revenue, minimum $15 a month plus $90 per developer
  up front; binary licence 3 to 15%, minimum $5 a month plus $50; enterprise above three developers;
  LGPL users must name KSPlayer in the app; paid features (zero-delay switching, live rewind, disk
  precache, AVPlayer MKV, in-app mini player) are separate one-time purchases with no listed price.
  Nothing was purchased and the developer was not contacted.
- **What is library versus app work.** The library offers a memory-cached short-range seek (free)
  and live rewind and zero-delay switching (paid). Xtream minute URLs, catch-up re-requests, Return
  to Live and engine selection remain app work whatever the engine. The responsiveness the owner
  saw in another app may come from the paid features, which the free version does not include.
- **Licensing fit.** This repository's `LICENSE` is **AGPL-3.0** (inherited from Silo). GPL-3.0 code
  can be combined with AGPL-3.0, but both require the corresponding source to be offered with every
  binary distributed. Kyro publishes binaries from private source today; that obligation exists
  already and adding GPL KSPlayer would not reduce it. The owner should get licensing advice before
  any GPL dependency, and arguably for the current distribution too.
- **Integration.** The app seam is already engine-agnostic: `LiveTVEngineDriving` (load, play,
  pause, stop, phase, seek outcome) and the engine-free controller and seek coordinator. A KSPlayer
  adapter would fit behind it for Live TV and catch-up only. Work outside the seam:
  `PictureInPictureCoordinator` binds an `AetherEngine` specifically, subtitles and audio-track
  menus read the engine, and two FFmpeg builds would share the process (AetherEngine's are
  dynamic `AetherLib*` frameworks, so distinct dynamic frameworks can coexist; static linking of
  both would collide). Binary size, memory and CPU are unmeasured.

### Lume (architecture reference)

AGPL-3.0. Four engines (KSPlayer, VLCKit 4, AVPlayer, its own FFmpeg engine) in a user-ordered
priority list (default KSPlayer, VLCKit, AVPlayer) with automatic fallback to the next engine when
one cannot play a stream. Catch-up is listed but not described; its DVR uses a self-hosted
recorder. Nothing was copied.

## 12. Recommended architecture

1. Keep AetherEngine for Silo movies and television (Dolby Vision, Atmos, HDR) and for Live TV now.
2. Make the engine a per-media-kind choice behind `LiveTVEngineDriving`, chosen by capability
   (container, codec, archive or live, DVR need) and each channel's recorded health, with
   Lume-style fallback on failure rather than a user-ordered list.
3. Generalise `PictureInPictureCoordinator` to an engine-provided PiP source before a second engine.
4. Run the benchmark below before choosing a second Live TV engine. If KSPlayer leads, decide the
   licence route (GPL with source publication, or paid LGPL) first.
5. Propose the local DVR window upstream in AetherEngine; it also removes most provider
   re-requests for short rewinds.

### Benchmark proposal

Same iPhone, charged, same thermal start state, Wi-Fi with Network Link Conditioner profiles
(none, 3G-like, 1% loss, 10 s outage). Fixtures: a local server replaying recorded MPEG-TS and HLS
captures at real rate, plus an Xtream-style archive endpoint with minute starts and forward-only
bodies; then the owner's real provider. Each engine behind the same adapter in an internal build,
measured from the new event log and the engine's own frame signals, 20 runs each, median and p90:

time to first frame; channel switch; single seek latency; five-press burst latency; landing
accuracy (requested versus rendered); unexpected pauses per hour; buffering count and total time;
recovery time after a 10 s outage; Return to Live; one-hour stability; CPU, memory and thermal
state every 10 s; PiP start, restore and continuity. Report documented capabilities and measured
results separately.

## 13. Remaining limitations

- Not device-verified. The first unrequested pause's origin on the owner's phone is unknown until
  a diagnostics export from a failing session.
- Catch-up beyond held data still costs one provider reconnection, and exact landing waits for the
  provider to deliver the target's minute up to the second. Providers that start on whole minutes
  cannot do better without a local buffer.
- The bounded recovery could resume a pause the viewer made from outside the app (for example a
  headphone control) within its 1 s grace while Kyro is in the foreground. Live TV does not own Now
  Playing (`ownsVideoNowPlayingSession` is false), so the lock screen and Control Center do not
  reach it; the risk is small and the log records it.
- Seek confirmation bounds (6 s, 1.5 s, 10 s reconcile) are chosen, not measured on the provider.
- `SiloTests` (XCTest) not run without a simulator.

## 14. Physical acceptance checklist

1. Export a backup, then install over Build 13 without uninstalling. Sign-in, settings, favorites,
   podcast history and resume positions remain.
2. Sports Hub: start three live events from Live Now and the event list. Each keeps playing for at
   least five minutes without Play. If one pauses, export Playback Diagnostics at once.
3. Pause a Sports event, wait two minutes: it stays paused. Play resumes it.
4. During a call or Siri, playback pauses and resumes when the call ends (if iOS allows).
   Unplug headphones: playback pauses and stays paused.
5. Live TV: switch channels quickly ten times; the last one plays.
6. Catch-up: single skips back and forward; five quick skips back; alternate back and forward;
   drag the scrubber far back and forward. Every action moves without a second press, the bar ends
   where it was sent, and no "Buffering…", "Seeking…" or "Connecting…" appears during it.
7. Pause, then skip far back: it stays paused at the new position; Play continues from there.
8. Start Over and Return to Live work; Stop during a skip stops cleanly.
9. Portrait chevron to PiP, browse, restore; PiP Pause and Play; separate Stop ends playback.
10. Landscape full screen and portrait: controls hide while playing or rebuffering, no overlay on
    the video except a first connection or a failure.
11. Movies and episodes, Radio and Podcasts play as before.
12. Settings › Live TV Diagnostics › Prepare Playback Diagnostics, then share: the text has no
    addresses or credentials.

## 15. Packaging readiness

Code, tests and an unsigned arm64 Release compile are complete on `kyro/ios`. Packaging and
Nullsign publication are held for the owner's review of this report.
