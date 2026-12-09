# 04 · Playback architecture comparison

Read-only. The iOS Build 14 playback architecture, restored in Build 17, is
treated as **protected**. This section explains the differences and what can
safely move; it does not recommend replacing iOS playback to reach source
parity.

## 1. Engines

| | iOS | tvOS |
|---|---|---|
| AetherEngine | `f470d8dc610537929c83ef31877287e9d2ad9d28` | `c74ec2f224f0e6a356b1f9ea4b74f1da5063e83d` |
| How it is built | Local path `../Packages/AetherEngine`, prepared by `scripts/prepare-aether-audio-engine.sh` | Remote Swift package at the pinned revision |
| Kyro patches | `aether-audio-only-pcm.patch`, `aether-musicchoice-video.patch` | None |
| Patched tree | `c5190561f76ee38f8759dbcb34f88ec1793f1575` (Build 14/17 record) | Not applicable |
| Why it matters | IPTV audio-only and Music Choice video depend on these patches | Marquee uses the unpatched engine and its live pipeline |

**Confirmed:** the two clients do not run the same engine binary. Any claim
that "the player code is the same" is true only at the Swift layer above the
engine. Do not unify the pins.

## 2. Shared Swift player layer

The `Screens/Player` directory is the strongest example of real sharing in the
repo. Of the player files, the overwhelming majority exist at the same path on
both branches, including:

- `AetherPlaybackController.swift`, `AetherPlaybackStatsProjection.swift`,
  `AetherSubtitleOverlay.swift`
- `PlaybackV2SessionAuthority.swift` (byte-identical)
- `PlaybackReconnect.swift`, `PlaybackSessionBridge.swift`,
  `PlayerSettings.swift`, `PlayerTrack.swift`
- `ProtocolV3/*` (HDR availability, capabilities, plan adapter, timeline mapper)
- `Subtitles/*` (ASS renderer, cue cursor/stack, sync, AI controller)

Differences at the player layer:

| tvOS-only | iOS-only |
|---|---|
| `PlayerRouteStatusRow.swift` | Cinematic hints (`PlayerCinematicHint*`) |
| | `PlayerMarkerTimeline.swift`, `PlayerMarkerBands.swift` |
| | `PlayerStillWatchingGuard.swift`, `PlayerLoadingSpinner.swift` |
| | `PlayerEndTime.swift`, `HLSRenditionTextStyle.swift` |
| | `TrackpadScrub.swift`, iOS gesture/orientation files |
| | `iOS/PlayerStartup.swift`, `PlayerCinematicLoadingView.swift` |

Some of these iOS-only files are touch-specific (gestures, orientation,
brightness, volume). Some are quality-of-life features Apple TV has not needed
(marker timeline, cinematic hint). None of them should be forced onto tvOS as a
parity exercise.

## 3. Session ownership

**iOS (protected):** `LiveTVService` owns one lazy `LiveTVPlayerSession`; the
session owns one `AetherLiveTVEngine` and the engine-free
`LiveTVPlaybackController`. The controller is the policy state machine
(`stopped / connecting / playing / buffering / paused / failed`). Build 14
fixed two competing state machines by making an unrequested engine pause a
recorded state (`engineUnrequested`) with a bounded, rate-limited resume, not
a forced pause. Build 17 restored this exact tree. See
`BUILD14-PLAYBACK-RELIABILITY.md` and `BUILD17-RESTORATION-AND-RESPONSIVENESS.md`.

**tvOS (Marquee):** Live TV, guide preview, catch-up and Sports start through
`LiveTVPlaybackController.start` (Sports via `LiveTVService.sportsStartPlayback`
→ `playerSession.play`). Experimental 11 added universal video ownership:
every `PlayerView` calls `TVVideoPlaybackOwnership.begin/end`, so movies,
episodes, version picks, extras and Play on TV all claim `.video`. Radio tears
down its connection when video claims ownership and is not resumed afterwards.
Live TV yields through `stop()`; video yields through `stopAndClose()`.

**Parity gap:** iOS has `KyroPlaybackExclusivity` for audio sources, but its
`PlayerView` does not contain the universal `TVVideoPlaybackOwnership` claim
that tvOS Experimental 11 added. iOS's audio-vs-video teardown is handled on
the Live TV/radio side instead. This is a real asymmetry to port (tvOS → iOS)
**without** changing the protected iOS seek/state-machine code.

## 4. Protected iOS path (do not touch)

`BUILD16-PLAYBACK-CORRECTION.md` names the protected files and Build 17 keeps
them at the Build 14 tree:

- `LiveTVArchiveModels.swift`
- `LiveTVArchivePlayback.swift`
- `LiveTVModels.swift`
- `LiveTVProgrammeTimeline.swift`
- `LiveTVArchiveCenter.swift`
- `LiveTVService.swift`
- the engine adapter in `LiveTVPlayerView.swift`

Build 17 changed only `LiveTVInlinePlayerChrome.swift`,
`LiveTVFullScreenChrome.swift` and `LiveTVWatchView.swift`, to add touch
acknowledgement to existing skip buttons. A cross-platform port must not touch
these or the seek coordinator.

## 5. Catch-up and seeking

| | iOS | tvOS |
|---|---|---|
| Archive model | Sequential origin, milestone-aligned provider re-request, exact-second landing correction | `TVArchiveBrowser`, catch-up through Xtream panels |
| Start Over | Reuses `playFromArchive`; explicit negative panel flag honoured | Player and guide Start Over |
| Return to Live | Build 14 coordinator path | Player chrome |
| Local DVR | Deferred (ROADMAP) | Not enabled |
| Cross-programme rewind | Deferred | Not supported |

**Confirmed:** iOS catch-up behaviour is the owner-accepted reference. tvOS
catch-up is functionally complete but not the same code and should be treated
as independent.

## 6. Platform-specific player concerns

- **PiP / AirPlay:** iOS only (`iOS/PictureInPicture*`, AirPlay route picker).
  tvOS has no PiP equivalent; `Platform-inappropriate`.
- **Orientation / trackpad / brightness / volume:** iOS only; touch hardware.
- **Focus / Siri Remote:** tvOS only (`TVPlayerControls`,
  `TVPlayerTransportCluster`, `TVPressCaptureView`).
- **Subtitles:** shared ASS/sidecar/AI stack; platform UI differs.
- **Audio tracks / quality:** shared selection models; engine capability
  differs because the pins differ.

## 7. What can move without risk

1. **tvOS → iOS:** universal playback-ownership claim (Exp 11), as an additive
   wrapper around `PlayerView` that does not alter the protected seek/state
   machine.
2. **iOS → tvOS:** nothing in playback. tvOS is not asking for the iOS
   cinematic/marker features and its engine differs.
3. **Both:** shared subtitle, track-selection and reconnect code already moves
   at the Swift level; keep it shared and tested on both.

## 8. What must not move

- The AetherEngine pins or patches.
- The iOS Build 14 seek coordinator and the protected file list.
- The tvOS transport relay into iOS (it exists for tvOS networking reasons).
- The iOS gesture/orientation stack into tvOS.

## 9. Historical reasons for divergence

- iOS had to solve IPTV audio-only and Music Choice video; that produced the
  two engine patches. tvOS did not need them.
- iOS catch-up was rebuilt around a testable coordinator after Build 13 failed
  device acceptance. tvOS catch-up grew independently inside the Marquee
  redesign.
- tvOS needed a loopback relay for cleartext/relative-segment streams; iOS did
  not.
- tvOS Experimental 11 needed universal ownership because Radio, audiobooks
  and video could be audible at once on Apple TV; iOS had a narrower audio-yield
  path that already worked for the phone.

These are legitimate reasons. They are the justification for `Keep separate`
on every playback row except the specific additive ports.
