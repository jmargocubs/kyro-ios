# Kyro X iOS — status

Verified snapshot, replaced (not appended) at phase boundaries. Last
verified: 2026-12-11. If this file disagrees with git/tests, git/tests win —
update this file.

## Snapshot

- Canonical iOS `main`. Build 23 source is committed at `e9e81660`; it includes the Build 22 Sports fix, Reliability Batches 01–07, and the [podcast refresh fix](docs/kyro-development/PODCAST-REFRESH-RECOVERY.md) (239 host checks). `fa0ed2b4` replaces two radio images with original glyphs for the next public candidate, and is not in the Build 23 owner candidate.
- Batch 07 passed 518 focused Mac checks. The consolidated Build 22 unsigned arm64 Release compile passed with Xcode 27.1 (27A9275). The exact staged AetherEngine tree matches its `f470d8dc` pin plus both Kyro patches. The combined candidate has not been tested on iPhone.
- The live [Nullsign catalog](https://jmargocubs.github.io/feather-apps/source.json) still leads with iOS Build 21. Build 14 is the last recorded owner-confirmed playback baseline.
- Build 22 is privately packaged (61,829,732 bytes). Bundle `com.cubbiestream.kyro.rooms`, version `1.0.166` (22), iOS 18.0+, unsigned arm64. ZIP, 13 Mach-O executables and redacted bundle scan passed. SHA-256 `402d3fdf53ecdbea2510ab26b9eaae9370f90aa4b7fee9c2c576a41afc1d1d7e`. Two byte-exact parts were delivered through verified T3 attachments; the original IPA remains in `artifacts/`. Not published.
- Build 23 recipient arm64 Release succeeded from the corrected, scanned source archive in `artifacts/build23-corrected/`. Source SHA-256 `5c5e87e30e66974f189d1163198e7f6d8c8c93c1acd762ea3af700f538d10156`. Both Aether patches match the pinned local engine tree; the prior export silently skipped patches below the private Git repo. The linked FriBidi archive matched the arm64 rebuild from pinned source (`74c701410294014d87794b94bf8258b8ee6b79cabbfd8bff500293133e5910e7`).
- Build 23 unsigned owner IPA verified and privately attached to T3 as two byte-exact parts. Bundle `com.cubbiestream.kyro.rooms`, version `1.0.166` (23), iOS 18.0+, arm64, 61,851,948 bytes; all 13 Mach-O executables and the bundle scan passed. SHA-256 `ff91ffccd98e9b5216671e2c7f0eb613b4eaf06bdb7352cc19524eaa9e006589`. Not published or tested on iPhone.

## Pointers

- Release state and Build 22 work: `ROADMAP.md` (feature freeze; reliability batches).
- Provenance/migration record: `docs/kyro-development/REPOSITORY-STATUS.md` (verified 2026-12-08; roadmap is newer).
- Public-source blockers: `docs/kyro-development/PUBLIC-SOURCE-PREFLIGHT.md`.

## Blockers

- Catalog blocker cleared: remote [Validate](https://github.com/jmargocubs/feather-apps/actions/runs/48807278885) and [Deploy Pages](https://github.com/jmargocubs/feather-apps/actions/runs/48807278959) passed at `66af55b99a171509d310c663b4f4e34a85dc57c5`.
- Public only: Build 23 source and compiled resources still use the historical Music Choice website logo and Radio Browser favicon, whose redistribution permission wasn't documented. Keep this candidate private. The local replacements and archive guard passed the source packager tests. A separate Swift test job prevented starting the modified-library rebuild; no Kyro relink job is running. The link-map verifier now recognizes SwiftPM's real `AetherEngine.o` layout and passed two iOS arm64 fixture layouts and four negative cases, not an actual modified app relink.
- Owner-run iPhone acceptance against the Build 14 baseline is still the stability gate.

## Next

- When the Mac is free and the next release is authorized, use the neutral assets in the binary and matching archive. Run the actual modified-library relink and recipient checks for that exact release before publication. Don't reuse the Build 23 archive or its reserved source URL. Local recipient sources and maps were retained under `tmp.FMSPOi5nwu`; no automatic relink is scheduled.

## Do not redo

- Work marked done in the pointers above, without new evidence.
- Rediscovering state that this file, `ROADMAP.md`, or git already records.
