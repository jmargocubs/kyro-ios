# 12 · Proposed development roadmap

Proposal only. Nothing here is approved until the owner (and the ChatGPT review) agree. No dates
are given; each milestone ends in one consolidated build, per the owner's preference.

**Owner-approved directions:** Build 14 as provisional baseline (M1), seamless Live TV
time-shifting and a simple Start Over button (M2), the general order of priorities.
**Awaiting approval:** everything else, including the licensing route (M0), the order below,
local DVR, engine evaluation and any removal of legacy layouts.

Build labels below (Build 15, 16 ...) continue the Rooms line `1.0.166 (N)`.

## Overview

| Milestone | Theme | Build | Depends on |
|---|---|---|---|
| M0 | Distribution and licensing decision (no code) | none | owner |
| M1 | Build 14 baseline established and documented | none (docs, tags) | owner Sports test |
| M2 | Seamless time-shifting and Start Over | Build 15 | M1, P-04 measurements |
| M3 | Performance and reliability | Build 16 | M1 baseline capture |
| M4 | Advanced playback architecture and local DVR research | Build 17 (if a prototype ships) | M2 |
| M5 | Media experience improvements | Build 18 | M3 |
| M6 | Premium UI/UX refinement | Build 19 | screenshot baseline |
| M7 | Maintainability and release engineering | folded into each build; closing Build 20 | — |

M0 and M1 can run together. M7's small items (TD-01, T-01) are recommended early, inside M1 or
M2, because they lower the risk of every later build.

---

## M0 · Distribution and licensing decision

- **Objective:** decide how Kyro binaries are distributed so that distribution is compliant.
- **Scope:** owner chooses private-only or public-with-source (09 Part B); if public, decide where
  source archives live; decide whether earlier public builds stay listed.
- **Out of scope:** any licence change, contacting maintainers, publishing anything without the
  owner's go-ahead.
- **Findings:** L-01, L-02, L-03, L-04, L-05.
- **Sequence:** 1. Owner reads 09. 2. Optional legal advice. 3. Decision recorded in
  `docs/kyro-development/`. 4. Implementation happens in M7 tooling (source archive, notices,
  `SILO_SOURCE_URL`).
- **Complexity:** S (decision) · **Risk:** none to the app.
- **Completion:** a written decision; no new public Kyro binary is published until it is followed.
- **Regression requirements:** none. **Device checklist:** none.

## M1 · Establish and document the Build 14 baseline (owner-approved)

- **Objective:** make Build 14 the documented, tagged, reproducible baseline.
- **Scope:** owner Sports Hub test (P-07); refresh `STATUS.md`, `RELEASES.md` with Rooms Builds 9
  to 14 (commit, hash, delivery, acceptance); update baseline references in `CLAUDE.md`/`AGENTS.md`
  (owner approval for those files); track the Rooms build configuration (TD-01); add the fast test
  gate (T-01); correct the DVR statement of the Build 14 report (P-05); owner's device performance
  capture (PF-02) and Start Over confirmation (P-04).
- **Out of scope:** feature work.
- **Sequence:** owner tests → docs → TD-01 → T-01 → tag `kyro-ios-v1.0.166-build14-accepted` if
  Sports passes.
- **Complexity:** S · **Risk:** low.
- **Completion criteria:** Sports check result recorded; `RELEASES.md` complete; tracked config
  reproduces Build 14 identity; gate script passes; baseline journal stored.
- **Regression:** full host gate green.
- **Device checklist:** Build 14 checklist item 2 (three Sports events, 5 minutes each); Start
  Over on three channels; scripted 15-minute performance session with journal export.
- **Build checkpoint:** none (Build 14 stays installed).

## M2 · Seamless Live TV time-shifting and simple Start Over (owner-approved)

- **Objective:** rewind directly from live on catch-up channels; one-tap Start Over in the player.
- **Scope:** Start Over button in all Live TV players (P-02); live rewind using provider catch-up
  (P-01); time-window archive requests across programme boundaries (P-03); forward to live edge;
  journal `timeshift` purpose; opt-in edge probe if P-04 is still open.
- **Out of scope:** local DVR, engine changes, M3U catch-up, new screens or menus, Sports
  failover.
- **Findings:** P-01, P-02, P-03, P-04, U-05 (labels).
- **Dependencies:** M1 (baseline and P-04 data).
- **Sequence:** 1. Chrome policy input (`canStartOver`, live rewind capability) with host checks.
  2. Start Over button (smallest visible win). 3. Time-window request type and coordinator entry
  from live. 4. Forward-to-edge and Return to Live behaviour. 5. PiP and failure handling.
  6. Full Live TV suite plus new time-shift suite.
- **Complexity:** M · **Risk:** medium, limited to archive paths.
- **Completion criteria:** start-over and rewind available from every Live TV player when the
  programme is playable; first rewind from live plays within 2 s (median, device); subsequent
  seeks keep Build 14 timings; zero new overlays; all existing Live TV checks pass.
- **Regression requirements:** Build 14, 12, 165, 166 Live TV suites; Sports ranking; Rooms.
- **Device checklist:**
  1. Live catch-up channel: tap Start Over; plays from programme start; LIVE returns.
  2. From live, skip back once; plays from archive without opening any list.
  3. Five quick skips back; then alternate; every press moves; no "Connecting…".
  4. Rewind past the programme start; continues into the previous programme.
  5. Skip forward to the edge; returns to live by itself.
  6. Channel without catch-up: no rewind or Start Over controls.
  7. PiP during an archive rewind; restore; Stop.
  8. Sports event and ordinary channel switching still work; Build 14 checks 2 to 10 still pass.
- **Build checkpoint:** Build 15.

## M3 · Application-wide performance and reliability

- **Objective:** measured, not assumed, performance across the app; remove cheap waste.
- **Scope:** extension localization (PF-01); IPA `._` stripping (PF-07); podcast library write
  measurement and, if needed, storage move (M-02); Sports mid-game failover (P-08); exclusivity
  check (P-09); Letterboxd cache (M-04); targets in 07 §5.
- **Out of scope:** engine upgrade, UI redesign.
- **Dependencies:** M1 baseline capture.
- **Sequence:** packaging fixes → measurements → fixes only where numbers miss targets → Sports
  failover with fixtures.
- **Complexity:** M · **Risk:** medium (podcast data migration).
- **Completion:** 07 §5 targets met or explained; IPA at least 5 MB smaller; no podcast data loss
  across upgrade.
- **Regression:** full gate; migration suite; podcast backup round trip.
- **Device checklist:** launch and room-switch timing session; podcast library intact after
  upgrade; Sports feed killed mid-game switches once; Letterboxd page instant after relaunch.
- **Build checkpoint:** Build 16.

## M4 · Advanced playback architecture and local DVR research

- **Objective:** decide with data whether to enable local DVR and whether to move the engine pin.
- **Scope:** local DVR prototype behind an off-by-default setting (P-05); benchmark (04 §5)
  comparing pinned engine, pinned engine with DVR, and an upstream 7.79.x evaluation checkout with
  Kyro patches rebased (P-13); fixture server (T-04); decision report.
- **Out of scope:** KSPlayer or other engine integration, purchases, merging the engine upgrade
  without approval.
- **Dependencies:** M2 accepted.
- **Complexity:** L · **Risk:** medium (prototype isolated by setting).
- **Completion:** benchmark report with medians and p90; DVR disk, battery and cleanup measured;
  recommendation for the engine pin.
- **Regression:** live path unchanged with the setting off (Build 14 suite).
- **Device checklist:** DVR on: rewind 30 s ≤ 300 ms; pause 10 min and resume; low-storage
  behaviour; no files left after force quit; one hour of playback battery and thermal notes.
- **Build checkpoint:** Build 17 only if the prototype is worth device testing.

## M5 · Media experience improvements

- **Objective:** close known gaps in features the owner uses daily.
- **Scope:** Trim Silence fix or removal (M-01); push notification truth (M-05); Sports match
  accuracy measurement and fixes (M-09); M3U catch-up only if needed (P-12); Live TV channel
  surfaces aligned (M-08 with U-03); combine DVR and catch-up if M4 approves.
- **Out of scope:** new social features, new sources without owner request.
- **Complexity:** M · **Risk:** medium.
- **Completion:** each item closed or explicitly dropped.
- **Device checklist:** per item; podcast one-hour listening without dropouts; notification
  settings show only working options.
- **Build checkpoint:** Build 18.

## M6 · Premium UI/UX refinement

- **Objective:** a consistent, calmer Rooms app without changing its identity.
- **Scope:** screenshot baseline (U-06); player control consistency (U-03); loading, empty and
  error states; artwork rules; wording (U-05); Dynamic Type and VoiceOver (U-07); one small-screen
  pass (U-08); language decision (U-04); owner decision on legacy and Standard layouts (U-01).
- **Out of scope:** replacing Rooms, new navigation concepts.
- **Complexity:** M · **Risk:** medium (many screens).
- **Completion:** before/after screenshot sets approved by the owner; VoiceOver walk passes.
- **Device checklist:** each room, detail page, each player state, AX text size, dark/light if used.
- **Build checkpoint:** Build 19.

## M7 · Long-term maintainability and release engineering

- **Objective:** keep the fork healthy and releases reproducible.
- **Scope:** tracked Rooms configuration (TD-01, early); test gate tiers (T-01, early); focused
  `SiloTests` run per build (T-02); acceptance records (T-06); source archive tooling if M0 chose
  public distribution (L-01 to L-04); monthly upstream review (TD-03); targeted concurrency
  checking (TD-02); stale identifiers and legacy shell removal (TD-05, TD-07); mechanical file
  splits of Kyro-owned giants (TD-08).
- **Out of scope:** rewrites, Silo file restyling, Swift 6 language mode for shared files.
- **Complexity:** M, spread across builds · **Risk:** low per step.
- **Completion:** one command reproduces a release; one command gates it; upstream log current;
  zero targeted concurrency warnings in Kyro folders.
- **Build checkpoint:** Build 20, or folded into earlier builds.

---

## Decisions requiring owner approval

1. Licensing route: private-only, or public with matching source (M0).
2. Whether earlier public Kyro builds stay listed.
3. Approval to update `CLAUDE.md`/`AGENTS.md` baseline references to Build 14.
4. Start M2 with the provider measurements (P-04) first, or build Start Over immediately.
5. Local DVR prototype (M4) and its default storage lease (suggested 10 to 15 minutes, off by
   default).
6. Engine upgrade evaluation in a separate checkout (no merge) in M4.
7. Retire the legacy shell; keep or drop the Standard layout; iPad Rooms or not.
8. English-only Kyro (drop unused localizations) or localize Kyro strings.
9. One focused simulator test run per consolidated build (T-02).
10. Sports mid-game automatic failover (P-08) behaviour: one switch, logged.

## Recommended next assignment

**M1, then M2's Start Over button.** Concretely: owner runs the Sports test and Start Over
confirmation on Build 14; the next agent refreshes the release records, tracks the Rooms build
configuration, adds the fast gate, and then implements the Start Over button and the chrome
capability for live rewind with host checks, stopping before the time-window request work for an
owner check-in. The M0 licensing decision should be made before any further public publish.
