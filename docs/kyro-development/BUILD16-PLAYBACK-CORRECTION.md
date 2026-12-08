# Build 16: restore Build 14 programme catch-up

Build 15 failed private acceptance: 11 passed, 6 failed, 3 not tested. Failures
covered Start Over, live rewind, crossing programmes, fast-forward and ordinary
and repeated catch-up seeking. The owner reports that Build 14's catch-up seeks
were nearly instant. Build 16 is a corrective milestone, not a performance
milestone or a device-accepted release.

## What the evidence shows

The supplied 155-second recording shows the live fullscreen centre presenting
previous/next-channel glyphs around Pause, with no clearly labelled Start Over
in the sampled landscape frame. Portrait shows the archive seek controls and
periods of black video or changing position. The recording cannot identify the
accepted taps, route, actual archive timestamp, buffering, or engine tickets.
It does not establish why a guide-selected catch-up seek was slow.

Direct comparison of application commits `a905e6a4` (14) and `4b4538a4` (15):

| Area | Build 15 delta and consequence |
|---|---|
| Centre transport | The new live shortcut was in the chrome, not in the centre transport. Fullscreen live still selected the channel-step route. Portrait put the new controls in the top row. |
| Availability | Start Over additionally required an affirmative, exactly matching panel listing. This excluded plausible guide listings where the provider omitted the per-programme flag. Live actions depended on a loaded active session and provider information. |
| Initial archive | Live rewind built a synthetic `.timeShift` window with a one-hour floor and a snapshot ending at the moment of transition. The first request was minute-aligned at or before the two-minute safety point, not ten seconds behind live. Media arriving late, returning a truncated archive, or rejecting the request could not be resolved by that clock model. |
| Forward | A separate time-shift condition intercepted forward skips within 120 seconds of the request snapshot's end and returned to live. It could replace a ten-second advance with a reconnect almost immediately after rewind. |
| Start Over and session ownership | The new shortcut marked its request a continuation and scheduled a separate initial-landing task; Return to Live also used continuation. Build 15 broadened the controller predicate to allow continuation with no active archive request. Those paths could change transition, pause and pending-target behavior. |
| Guide catch-up | The original coordinator's accumulation, debounce, provider URL formatting and native seek tickets were not rewritten. Build 15 added branches around them. No source diff or fixture reproduces the reported slowdown on the original guide path; provider/media, player input and hardware timing remain unmeasured. |

The 44-suite run used an always-controllable fake engine and synthetic provider
results. It bypassed SwiftUI gestures, live/guide selection in the iOS service,
real network delays, AVKit/Aether buffering and decoder confirmation. A green
result was not equivalent to physical acceptance.

## Protected path and corrected controls

`LiveTVArchiveModels.swift`, `LiveTVArchivePlayback.swift`, `LiveTVModels.swift`,
`LiveTVProgrammeTimeline.swift`, `LiveTVArchiveCenter.swift` and
`LiveTVService.swift` match Build 14 byte-for-byte. The engine adapter in
`LiveTVPlayerView.swift` also matches. That protects the original
`playFromArchive → startArchive → playArchive → requestArchiveSkip /
requestArchiveSeek → LiveTVArchiveSeekCoordinator` path, including its native
confirmation, pending-target serial, bounded provider re-request, exact-second
landing correction, pause, cancellation, recovery and original Return to Live.
The portrait archive seek controls are unchanged. There is no channel-wide
archive request type in Build 16.

Start Over is a text-and-restart-icon action along the bottom edge in both
player presentations. It rechecks the current programme at tap time and calls
the exact same `playFromArchive` function as the programme guide. An explicit
negative panel flag prevents the action; an omitted flag uses the existing
guide eligibility rules. Provider requests can only express whole minutes.
The requested programme start is known, but the first decoded image's
broadcast time is unverified and may precede the programme by part of a minute.
No unrelated programme is substituted.

Live Rewind now sits beside Play/Pause in the centre, with forward disabled at
live. On an eligible current programme, it opens that programme's ordinary
archive at or before the two-minute safety point using the existing same-channel
continuation. It never asks for a minute before the identified programme.
After transition, both centre skips use the original programme path. Until
an eligible minute exists, Rewind is unavailable. Fullscreen channel changes
remain in Channels, never in the playback transport. The portrait watch
player and fullscreen player use the same eligibility and entry operation.
PiP lifecycle and the system PiP controls are unchanged; verify restoration
to the correct surface and session on device.

Cross-programme rewind is deferred. A provider reconnect and ingestion lag
are possible; the initial rewind is not an exact ten-second seek. Local DVR
remains off. Engine, signing, package validator, Rooms identity, Sports Hub,
and unrelated clients are unchanged. This corrective change is iOS-player
specific; it does not require Android, Roku, Web, or server changes.

## Verification and diagnostics

`bash scripts/run-build16-comparative-host-checks.sh` compares protected
source and runs the same fixture commands against historical snapshots and
the candidate. Single back/forward, five back/forward, alternating and paused
commands all dispatched at 0 ms of fixture time and landed exactly after the
scripted 250 ms hold without provider calls or reloads. Burst cases tested a
new target while the first seek was outstanding. A fallback burst made one
provider re-request, then landed at the exact second after 2.10 seconds of
fixture time. Stop and Return to Live canceled a pending provider call; a
channel change stopped stale landing work. Builds 14, 15 and 16 matched on
these ordinary coordinator traces. That is useful evidence of what this fixture
does not reproduce, not a contradiction of the owner's report. These numbers
are **not** wall-clock or iPhone performance.

The consolidated host command passed 45 suites, including 134 checks in the
playback fixture suite. The optional FFmpeg engine-proposal measurement
reported a skip because the locally installed FFmpeg would not start.
The unsigned arm64 iOS Release compile succeeded. No archive, IPA, simulator
run or physical device run was performed for Build 16.

In-app diagnostics add only the two live entry actions: surface origin,
requested start/minute, archive minute and dispatch acceptance. The original
seek traces still report requested and current offsets, native outcomes,
provider re-requests, landing deltas, elapsed time and supersession. They do
not establish an absolute broadcast timestamp.

## Owner acceptance after packaging approval

1. On the same channel and same completed programme used for Build 14, open
   catch-up from the guide. Compare single back/forward, five rapid back,
   five rapid forward, and alternating presses in portrait and landscape.
   Note whether the picture moves on each held-data seek and settles at the
   accumulated target. Record first visible position change and final landing.
2. Repeat while paused, during a pending seek, and just outside held data.
   Check that Stop, channel change and Return to Live discard stale work.
3. Tap labelled Start Over below the picture or in the fullscreen bottom row.
   Compare the first decoded content with a known opening cue around the EPG
   boundary. Compare an eligible current programme with one that does not
   advertise catch-up; the latter should not offer an actionable shortcut.
4. Rewind from the centre of each live surface on a supported programme after
   at least two minutes. Note requested versus observed archive minute and
   transition latency; compare two providers without sharing private names
   or URLs. Verify no centre button changes channel and no cross-programme
   support is implied. Test fast-forward in the programme and Return to Live.
5. Confirm channel startup and picker, portrait Stop, PiP minimize/restore
   and pause, no transient buffering/seek pop-ups, and the outstanding Sports
   Hub unexpected-pause test. Keep only timings and redacted diagnostics.

Do not package until this report is reviewed. Do not mark Build 16 fixed or
accepted until the owner's same-programme comparison passes on iPhone.
