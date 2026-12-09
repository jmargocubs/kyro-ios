# 09 · Prioritized bidirectional porting backlog

Priorities: **P0** critical stability/security/data-integrity · **P1** high-value
low-risk · **P2** valuable, moderate work · **P3** optional/future.

The governing rule: **performance, reliability and usability before feature
accumulation**, and **never at the cost of the protected iOS Build 14 playback
path**.

## A. tvOS improvements to bring to iOS

| ID | Item | Priority | Complexity | Risk | Notes |
|---|---|---|---|---|---|
| A-1 | Album-art licensing gate (`KyroRadioAlbumArtPolicy`) | P0 | S | Low | Legal/terms. iOS still has an iTunes artwork path; apply the same "covers off, station art kept" rule. |
| A-2 | XMPlaylist identity normalization | P1 | S | Low | Ignore brand/"radio"/region/quality words; fixes real SiriusXM resolution. |
| A-3 | Radio search ranking (folded words, decorations, exact→…→category) | P1 | M | Low | Keep iOS UI; port the ranking. |
| A-4 | Universal video/radio playback ownership | P1 | M | Medium | Additive wrapper on `PlayerView`; do not touch the seek/state machine. |
| A-5 | Radio Browser "temporarily unavailable" + 60 s hold | P2 | S | Low | Copy truthful copy and timing. |
| A-6 | Seasonal aliases + genre matching | P2 | S | Low | Add to iOS search. |
| A-7 | "Show All N" and full-index coverage | P2 | M | Low | UI-neutral result changes. |
| A-8 | Possible Music Channels tier | P2 | M | Low | Search-only; keep out of counts/Home. |
| A-9 | Measured stream-score vocabulary (Exp 8/9) | P3 | M | Medium | Investigate fit with iOS health ranking. |
| A-10 | Transport relay diagnostics | P3 | L | High | Only if iOS providers need it; likely not. |

## B. iOS improvements to bring to tvOS

| ID | Item | Priority | Complexity | Risk | Notes |
|---|---|---|---|---|---|
| B-1 | Sports broadcast quality ranking + host checks | P1 | S | Low | File already written to be shared; wire into tvOS matcher selection. |
| B-2 | Sports team/league directory | P2 | M | Low | Evaluate whether Marquee needs it; ESPN directory is platform-neutral data. |
| B-3 | Sports settings (broadcast preference, other-feeds limit) | P2 | M | Low | tvOS has player settings; add only if the ranking lands. |
| B-4 | Settings backup/restore (Radio + Letterboxd subset) | P2 | M | Medium | tvOS roadmap defers; evaluate after B-1. |
| B-5 | Music Choice OCR | P3 | L | Medium | Experimental on iOS; defer. |
| B-6 | Shazam | P3 | L | High | Owner decision; do not port. |

## C. Shared underlying functionality

| ID | Item | Priority | Complexity | Risk | Notes |
|---|---|---|---|---|---|
| C-1 | Declare a shared-file manifest + drift check | P1 | S | Low | Converts "probably shared" into enforceable. |
| C-2 | Networking core (SiloAPI/HTTPClient/Models/TokenStore) | P1 | L | High | Incremental, behind APIv2 contract tests. |
| C-3 | Live TV/EPG provider models and parsers | P2 | L | High | Keep UI separate. |
| C-4 | Search coordinator and ranking | P2 | M | Medium | Keep views separate. |
| C-5 | Sports stream matcher core | P2 | M | Medium | Isolate platform scoring. |
| C-6 | Pairing crypto/models | P2 | S | Medium | Already largely shared; add physical pair test. |
| C-7 | Diagnostics export format and redaction | P2 | M | Low | Same vocabulary on both. |
| C-8 | Subtitle/track/reconnect code | P2 | M | Medium | Already shared at Swift level; keep tests on both. |

## D. Platform-specific improvements that should remain separate

| ID | Item | Platform | Why |
|---|---|---|---|
| D-1 | AetherEngine pins/patches | Both | Protected; different needs. |
| D-2 | Build 14 seek/catch-up coordinator | iOS | Owner-accepted; byte-protected. |
| D-3 | Rooms compact shell | iOS | Touch-first. |
| D-4 | Marquee 10-foot shell / focus graph | tvOS | Remote-first. |
| D-5 | PiP / AirPlay | iOS | No tvOS equivalent. |
| D-6 | TV transport relay | tvOS | Networking constraints. |
| D-7 | Widgets / Top Shelf | Each | Platform surface. |
| D-8 | Podcasts | iOS | Deferred on tvOS. |
| D-9 | Radio equalizer / turntable / personalization | iOS | Not in tvOS design. |
| D-10 | Radio background audio | iOS | tvOS has none. |
| D-11 | tvOS measured stream scoring | tvOS | Measurement lives on the TV. |
| D-12 | Sports news | tvOS | Marquee-only surface. |

## E. Functionality to defer or not port

| ID | Item | Reason |
|---|---|---|
| E-1 | Full podcasts client on tvOS | Roadmap defers; TV is not the podcast surface. |
| E-2 | Music Choice OCR | Experimental; needs second decode. |
| E-3 | Shazam recognition | Needs App ID/paid service; privacy. |
| E-4 | Letterboxd watchlist/likes | Public feeds don't carry them. |
| E-5 | Cross-programme rewind / local DVR | Deferred on iOS; DVR needs a hard bound. |
| E-6 | Reintroducing Build 15 live shortcuts | Rejected by owner. |
| E-7 | IPTV movies/series on tvOS | Removed deliberately. |
| E-8 | Radio auto-resume after video | Rejected on tvOS. |
| E-9 | Unlicensed album covers | Removed by Exp 11. |

## Sequencing recommendation

Build 18 implements A-1 through A-8 at the iOS source level and starts C-1
with three isolated, byte-identical files. The [Build 18 report](../BUILD18-DEVELOPMENT.md)
records provider limits and outstanding device acceptance. tvOS status in
this audit still refers to the pinned comparison baseline.

1. **Now:** C-1 (manifest), A-1 (licensing), B-1 (ranking file). Small,
   independent, high value.
2. **Build 18 (iOS):** A-2, A-3, A-4, A-5, A-6 as the "appropriate radio
   improvements"; keep performance/stability primary.
3. **After:** A-7/A-8, C-2 render-by-render, B-2/B-4 investigation.
4. **Never in the same change as a protected playback file.**
