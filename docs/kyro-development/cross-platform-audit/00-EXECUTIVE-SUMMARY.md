# 00 · Executive summary

**Audit of Kyro X iOS Build 17 source (`a550bf85`, `kyro/ios`) against Kyro X
tvOS Marquee Experimental 11 source (`0a4baf6f`, `kyro/tvos`). Read-only.**

## The result in one paragraph

The two clients are not "the same app with a TV skin". They share a Silo
application core — models, API client, search, profiles, settings transport,
artwork, diagnostics and the whole player subsystem are largely the same
source — but they diverged deliberately on the two things that carry the most
risk: **playback** (different pinned AetherEngine revisions, different
platform patches, and the owner-protected iOS Build 14 catch-up path) and
**the live/radio presentation layer** (Rooms on iPhone, Marquee on Apple TV).
Most remaining differences are real product decisions, not defects. The
highest-value work is to port a small number of *isolated, proven* improvements
across — principally tvOS Experimental 11's radio search, metadata resolution,
album-art licensing policy and playback-ownership fix — and to stop the
underlying shared files from drifting further. Do **not** unify playback or
rebuild the shell.

## The six findings that matter

1. **Playback is intentionally divergent and must stay that way for now.**
   iOS builds AetherEngine from `f470d8dc` plus two tracked Kyro patches
   (audio-only PCM, Music Choice video). tvOS pins `c74ec2f2` with no patches.
   The iOS Build 14 catch-up/seek path is byte-protected by tests and was
   restored in Build 17 after Builds 15 and 16 were rejected. Porting the
   engine or the session state machine to "match" would put that acceptance at
   risk. `Keep separate`; adopt only additive tvOS improvements that do not
   touch the protected iOS path. (See 04.)

2. **Experimental 11 contains six small, portable tvOS improvements.** Radio
   search ranking (folded words, exact→prefix→all-words→contains→alias→category,
   full index, "Show All N"), XMPlaylist identity normalization and seasonal
   aliases, the `KyroRadioAlbumArtPolicy` licensing gate, universal playback
   ownership (`TVVideoPlaybackOwnership` on every `PlayerView`), and the
   Radio Browser "temporarily unavailable" copy with its 60 s hold are isolated
   enough to port. iOS has equivalents for most radio features but not these
   specific refinements. (See 06, 09 A-1…A-6.)

3. **The "shared" sports broadcast ranking is not actually shared.** The file
   header of `Kyro/Sports/Matching/KyroSportsBroadcastRanking.swift` says
   "shared by the iOS and tvOS branches ... keep this file identical", but the
   tvOS worktree does not contain the file (or its host checks). tvOS Sports
   relies on the stream matcher alone. This is a concrete, low-risk parity
   gap. (See 07, 08.)

4. **The application core has already drifted.** Only 274 of about 1,100
   iOS-side Swift files are byte-identical on both branches. Even files that
   ought to be shared — `Networking/SiloAPI.swift`, `HTTPClient.swift`,
   `Models.swift`, `TokenStore.swift`, `LiveTVModels.swift` — differ. Some of
   that is real platform need; some is unmanaged drift. The safe move is to
   fix the boundary (which files are declared shared) rather than merge them
   blindly. (See 08.)

5. **Platform-appropriate exclusions are real and should not be "fixed".**
   Podcasts, Widgets, Radio equalizer/turntable, Music Choice OCR, Shazam,
   iOS background audio and the compact Rooms shell have no Apple TV
   counterpart by design (or are deferred in the tvOS roadmap). tvOS has an
   equivalent-or-better feature for several of them: Top Shelf instead of
   Widgets, the Marquee 10-foot shell instead of Rooms, measured stream
   scoring and a transport relay instead of the iPhone's direct path. `Keep
   separate` or `Defer`. (See 02, 09-D.)

6. **No measured device performance exists for either current baseline.**
   The iOS audit measured host fixtures only; tvOS Experimental 11 explicitly
   labels its timings as estimates. Startup, scroll, radio metadata latency
   and long-session memory all need one device session each before any
   optimisation is claimed. (See 05.)

## Recommended decisions (for owner review)

| Decision | Recommendation | Why |
|---|---|---|
| iOS playback | **Protect Build 14 path**; no engine or session rework | Owner-confirmed; Builds 15/16 rejected; byte-protected by tests |
| tvOS → iOS ports | Radio search, metadata identity/aliases, album-art policy, universal playback ownership, Radio Browser outage messaging | Isolated, tested, additive; do not touch catch-up/seek |
| iOS → tvOS ports | Broadcast ranking parity (share the file), Sports directory evaluation | Concrete gap; ranking file is already written to be shared |
| Shared core | Declare and enforce a shared-file list; fix drift incrementally | 274 identical files prove sharing works; unmanaged drift is the cost |
| Podcasts / Widgets / OCR / Shazam / EQ | Defer or keep separate | Platform-inappropriate or unproven; not a parity defect |
| iOS Build 18 | Performance/stability + selected radio ports only | Matches owner's stated Build 18 scope; do not expand into a rewrite |
| iOS Build 19 | Compact navigation-first Live TV redesign | Owner-approved direction; tvOS supplies concepts, not UI |

## Top five risks if nothing changes

1. Shared clients drift further until a server/API contract change lands on
   one platform only.
2. A tvOS radio/search improvement is lost because it is not tracked against
   iOS.
3. The Sports ranking disparity produces different "best feed" choices on the
   two devices for the same event.
4. Build 18 scope creep turns a performance milestone into a cross-platform
   merge.
5. Licensing/artwork obligations (album covers, AetherEngine patches) are
   handled correctly on tvOS Experimental 11 but not mirrored in the iOS
   decision record.

## Where to start

1. Owner reviews this directory and accepts or rejects the port list in 09.
2. If accepted: Build 18 takes the isolated radio ports (09 A-2…A-6; A-1 and
   the sports ranking file can land earlier) plus the shared-file check;
   nothing else.
3. Adopt the shared-file declaration in 11 before the next feature branch.
4. Record one device performance session each (05) so later claims are
   evidence-based.
