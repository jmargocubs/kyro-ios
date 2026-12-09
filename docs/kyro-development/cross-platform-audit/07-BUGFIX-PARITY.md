# 07 · Bug-fix and regression parity

Read-only review of recent history on both branches. The goal is to stop a
fix that was learned the hard way on one platform from being lost, and to stop
a rejected idea from being reintroduced by a well-meaning cross-platform port.

## 1. iOS: Builds 14–17

| Build | What happened | Status |
|---|---|---|
| 13 | Failed physical acceptance: Sports event paused until Play, catch-up seeking very poor, buffering pop-up persisted | Rejected baseline |
| 14 | Playback reliability overhaul: one Live TV session/state machine, unrequested-pause handling with bounded resume, testable archive seek coordinator, transient overlays removed from video, redacted diagnostics export | **Owner-accepted reference** |
| 15 | Attempted Start Over/live rewind/time-shifting; 11 passed, 6 failed, 3 untested | **Rejected** |
| 16 | Restored Build 14 programme catch-up; corrected Start Over/live rewind controls; protected the Build 14 seek files byte-for-byte | Corrective, not accepted as baseline |
| 17 | Restored the owner-confirmed Build 14 runtime (commit `a905e6a4`, tree `9bf4f744`) and added touch acknowledgement to the existing catch-up skip buttons only | Packaging held for review |

**Protected:** the Build 14 catch-up/seek path. **Do not reintroduce:**
Build 15's Start Over shortcut, direct live rewind entry, channel-wide timeline,
time-shift transition changes, or a local DVR without a hard storage bound.

**Still open:** the Sports Hub unexpected-pause check on the phone (the code
fix exists; physical verification has not been recorded).

## 2. tvOS: Marquee Experiments 4–11

| Experiment | What happened | Status |
|---|---|---|
| 4 | Radio as a top-level destination; Letterboxd friends activity; ported the iPhone radio data layer including XMPlaylist | Baseline |
| 6 | Guide-first Live TV, smart feeds, IPTV radio on the live pipeline | Superseded |
| 7 | Unified guide, EPG/focus fixes, Modern Radio Lounge, startup trace | Rollback tag `exp7-rollback` |
| 8 | Radio presentation, guide Back focus, measured stream scoring | Rollback/checkpoint tags |
| 9 | Focus reliability, feed cards, player score | Rollback tag `exp9-rollback` |
| 10 | Live TV Back focus ownership, Radio focus; published build `db18d29b` | Published; rollback tag |
| 11 | Radio search, XMPlaylist identity, album-art licensing, universal playback ownership, video yield | Source complete (`0a4baf6f`); acceptance pending |

**Do not reintroduce:** IPTV provider movies/series on tvOS (Experimental 2
removed them deliberately; IPTV providers supply Live TV only). Stable Kyro X
TV and the prior Rooms experiment stay untouched. Do not restart Radio after a
video ends.

## 3. Fixes that exist on only one platform

| Fix | Present | Missing | Recommendation |
|---|---|---|---|
| Unrequested engine pause handling with bounded resume | iOS (Build 14) | tvOS has its own controller; not the same code | Keep separate; verify tvOS recovery on device |
| Build 14 catch-up seek coordinator | iOS | tvOS uses its own archive path | Keep separate |
| Touch acknowledgement for archive skip buttons | iOS (Build 17) | N/A (tvOS has focus) | Keep separate |
| Radio search ranking / aliases / Show All | tvOS (Exp 11) | iOS (older) | Port tvOS → iOS |
| XMPlaylist identity normalization | tvOS (Exp 11) | iOS (may still keep "radio") | Port tvOS → iOS |
| Album-art licensing gate | tvOS (Exp 11) | iOS (partial) | Port tvOS → iOS |
| Universal video/radio ownership | tvOS (Exp 11) | iOS (partial) | Port tvOS → iOS (additive) |
| Radio Browser "temporarily unavailable" + 60 s hold | tvOS (Exp 11) | iOS (partial) | Port tvOS → iOS |
| Sports broadcast quality ranking | iOS | tvOS (file absent) | Port iOS → tvOS |
| Sports measured stream scoring | tvOS (Exp 8/9) | iOS has health/relevance, not the same scoring | Investigate; likely keep separate |
| Transport relay for cleartext streams | tvOS | iOS (direct) | Investigate only if iOS providers need it |
| Phone-to-TV pairing crypto | Both | — | Shared; test physically |
| Settings backup/restore | iOS | tvOS | Investigate |
| Music Choice OCR | iOS (experimental) | tvOS | Defer |
| Shazam | iOS (experimental) | tvOS (disabled) | Defer |

## 4. Regressions previously discovered and corrected

- **iOS Build 13 → 14:** two state machines disagreed about an engine pause;
  seeking was reported as buffering; continuation loads looked like new tunes.
  Fixed in Build 14.
- **iOS Build 14 → 15:** new Start Over/live-rewind paths changed availability,
  time-shift clocks and continuation predicates; device acceptance failed.
  Build 16 restored Build 14 semantics. Do not re-add.
- **tvOS Exp 9/10:** Back from the guide showed a muted category because the
  one-turn-later binding write did not move real focus. Exp 11 adds
  `resetFocus(in:)` on the sidebar scope. Do not replace with timers/retries.
- **tvOS Exp 10:** Radio could keep playing under a video or leave a video's
  session open when Radio started. Exp 11 fixed both directions.

## 5. Rejected implementations to keep rejected

- iOS Build 15's channel-wide timeline, direct live rewind shortcut and
  cross-programme rewind.
- Local DVR without a hard storage bound.
- tvOS IPTV movies/series.
- tvOS Radio auto-resume after video.
- Shazam-style continuous audio upload without owner approval.
- Unlicensed now-playing album art sources.

## 6. Process finding

Each platform's development record is strong individually but not linked. A
fix on one side is not automatically evaluated for the other. The workflow in
11 is designed to make this explicit without creating new branches or agents.
