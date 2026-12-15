# Kyro X iOS — status

Verified snapshot, replaced at phase boundaries. Last verified: 2026-12-15.
If this disagrees with Git, tests, or the live catalog, those sources win.

## Snapshot

- Canonical iOS checkout: private `jmargocubs/kyro-ios`, branch `main`. Current Build 31 release source is local commit `aff16b3444547afa608d6a55193ad002f3dd3406`; it was not pushed or merged. One pre-existing empty, untracked `HANDOFF.md` remains; preserve it.
- Build 31 is the latest public Nullsign release: [GitHub release with IPA and matching source](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build31). Version `1.0.166` (31), bundle `com.cubbiestream.kyro.rooms`, unsigned arm64, iOS 18.0+, IPA size 62,255,858 bytes, SHA-256 `3de49162b7c399ab17a256fa98169c28baad4e4b847947db8a5bf4d724cf4e43`.
- Exact corresponding-source archive: [Build 31 source tarball](https://github.com/jmargocubs/feather-apps/releases/download/kyro-x-ios-v1.0.166-build31/Kyro-X-iOS-v1.0.166-Build31-Source.tar.gz), 491,723,203 bytes, SHA-256 `913e270559c6db1f52183ddd847fdce8e146b94cfa5297225ff10e425fa41fef`. The IPA embeds this exact source URL. Source archive and packaged-app secret scans passed; the archive pins AetherEngine `f470d8dc` and both required tracked patches.
- Build 31 was rebuilt from the exact recipient source snapshot with Xcode 27.1 / 27A9275 and XcodeGen 2.46.0. Unsigned arm64 Release build passed. IPA ZIP/metadata validation passed: 13 executable checks, bundle/version/minimum OS/architecture and unsigned state. Recipient AetherEngine/FriBidi relink evidence was reused from Build 30 after exact dependency manifest equality was verified; no new modified-library marker build was performed for Build 31. FriBidi 1.0.14 was rebuilt from pinned source for recipient compilation.
- Focused host checks passed: 13 fixed Build 27 landing contracts; Build 166 Live TV 175 and playback 23 checks; Build 165 Live TV 126/playback 32; Search/Radio 31; Build 164 200; Build 163 96; Build 162 118 plus Radio Now Playing 22; Build 161 125; Build 146 73; Build 135 behavior 81; XMPlaylist 106. These are host checks, not device measurements.
- Catalog commit `67e5c428818143b68cd2eb34dff98b98b05e8279`; Validate run [49581757644](https://github.com/jmargocubs/feather-apps/actions/runs/49581757644) succeeded. A first Pages deploy attempt hit an artifact-availability race; the subsequent standard Deploy Pages run [49582049422](https://github.com/jmargocubs/feather-apps/actions/runs/49582049422) succeeded. Live Nullsign `source.json` lists Build 31 and the expected IPA URL/size. The public source archive was independently streamed and its hash verified; the publisher independently verified the IPA stream hash and size.
- No simulator or physical-device installation/test was performed. Build 31 physical acceptance remains unknown/pending; do not infer acceptance from compile, host checks, or publication.
- The Build 27 Live TV landing remains locked. Downstream Guide/category/channel refinements and the podcast player show-name navigation are included in Build 31; the protected landing check passed. Keep current Radio Shazam/Music Choice limitations and sports/provider evidence constraints as documented in their audit notes.

## Pointers

- Release state and feature freeze: `ROADMAP.md`.
- Canonical Rooms release instructions: `docs/kyro-development/IOS-ROOMS-RELEASE.md`.
- License/source provenance: `THIRD_PARTY_NOTICES.md`, `docs/packaging-reference.md`, and the Build 31 release assets.
- Sports matcher and provider-evidence limits: `docs/kyro-development/SPORTS-AUTO-REJECTION-AUDIT.md` and `SPORTS-PROVIDER-LABEL-AUDIT.md`.
- Guide refinement details and owner feedback: `docs/kyro-development/IOS-LIVE-TV-GUIDE-REFINEMENT.md` and `docs/kyro-development/BUILD28-PHYSICAL-FEEDBACK.md`.

## Blockers / next

- No Build 31 packaging, corresponding-source, catalog validation, or Pages blocker remains. The next candidate must use an unused build number above 31 and the exact latest public source baseline (or a reviewed integration).
- Owner device acceptance of Build 31 is still pending. Validate the category/channel browsing behavior from the Dec 15 reference, podcast show-name tap-through, Guide readability/catch-up indicators, portrait player timeline, live-to-archive behavior where supported, minimized search-origin context, and preserve the Build 27 landing, landscape player, switching speed, and playback/catch-up semantics.
- Radio metadata/Shazam service access remains unverified on-device. Do not fabricate metadata or weaken matching validation. Consult the sports provider-label audit before interpreting provider fixtures as real-world performance.
- No physical device or Simulator checks were run by the agent. Preserve owner-only device interaction rules.

## Do not redo

- Work verified above without new evidence.
- Re-discovering state recorded here, in `ROADMAP.md`, release assets, or Git/tests.
