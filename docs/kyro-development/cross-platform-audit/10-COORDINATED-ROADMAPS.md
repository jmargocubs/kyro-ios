# 10 · Coordinated development roadmaps

The owner's iOS direction is preserved exactly. Adjustments are only where the
audit found evidence. tvOS milestones are proposed to run alongside, not to
force parity.

## iOS

### Build 17 — physical acceptance (as already defined)
- Compare Build 14 and Build 17 on the owner's phone: single skips, five rapid
  presses both directions, alternating, paused seeks, outside buffered data.
- Run the open Sports Hub unexpected-pause check (three events, five minutes).
- Try Start Over on three catch-up channels.
- Keep packaging held until the owner reviews.
- Nothing in this audit changes Build 17 scope.

### Build 18 — performance, stability, and appropriate radio improvements
Recommended, audit-supported scope (do **not** expand into a rewrite):
1. Device baseline from 05 (one session; redacted export).
2. Fix only what the baseline shows (candidates: artwork request sizing,
   podcast restore/encode).
3. Radio ports that are isolated and low-risk: A-1 licensing, A-2 XMPlaylist
   identity, A-3 search ranking, A-4 playback ownership, A-5 outage messaging,
   A-6 seasonal aliases.
4. C-1 shared-file manifest + drift check (process, low risk).
5. No engine, no seek/catch-up, no shell rewrite.

Out of scope for Build 18: A-7/A-8 (Show All / possible-music) if they risk the
radio surface at all; full networking reconciliation; any tvOS engine parity.

### Build 19 — compact Live TV redesign (owner-approved)
This approved direction was implemented in [iOS Build 20](../BUILD20-DEVELOPMENT.md).

- Navigation-first compact layout; no heroes, no carousels, no horizontal
  shelves.
- Search immediately accessible.
- TV Guide, All Channels, Favorites, Catch Up.
- Vertical provider categories with pin/hide/reorder.
- Sports Hub stays separate; personalized shelves stay on Rooms Home.
- Draw **concepts** from tvOS (smart feeds, measured scoring, catch-up
  browser) without copying TV UI.
- Build on the protected Build 14 catch-up path; do not add Build 15 paths.

### After Build 19
- Application-wide refinement (the existing roadmap's P2/P3 items).
- Only then consider a larger shared-core reconciliation (C-2).

## tvOS (Marquee)

### Experimental 11 — acceptance (current)
- Run the Experimental 11 checklist (Live TV Back, playback ownership, radio
  search, SiriusXM metadata, no invented songs).
- Confirm no album cover is fetched.
- Record journal timings for the first time (05).

### Experimental 12 — parity and cleanup (proposed)
1. Sports broadcast ranking file (B-1) + host checks; verify feed choice
   matches iOS for the same event.
2. Decide B-2/B-3 (directory/settings) after seeing whether Marquee needs them.
3. Keep the transport relay and measured scoring; no iOS playback import.
4. Add the shared-file drift check result to the acceptance record.

### Experimental 13 — deferred items, only if approved
- Radio/Letterboxd backup and phone transfer (B-4).
- Focus/guide refinements reported by device journals.
- No podcasts, no OCR, no Shazam unless the owner decides.

## Coordinated gates

| Gate | iOS | tvOS |
|---|---|---|
| Source complete | host suites pass | host checks pass |
| Device acceptance | owner checklist | owner checklist |
| Parity review | 09 A/C rows evaluated | 09 B/C rows evaluated |
| Release | private, licensing reviewed | Marquee packaging, catalog reviewed |

## What must not happen

- Build 18 does not become a cross-platform merge.
- Build 19 does not reopen protected playback.
- tvOS does not import the iOS engine or seek coordinator.
- Neither platform silently adopts the other's rejected experiments.
