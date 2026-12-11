# Kyro X iOS — status

Verified snapshot, replaced (not appended) at phase boundaries. Last
verified: 2026-12-11. If this file disagrees with git/tests, git/tests win —
update this file.

## Snapshot

- Canonical iOS `main`. Build 23 source is committed at `e9e81660`; it includes the Build 22 Sports fix, Reliability Batches 01–07, and the [podcast refresh fix](docs/kyro-development/PODCAST-REFRESH-RECOVERY.md) (239 host checks). `fa0ed2b4` replaces two radio images with original glyphs for the next public candidate, and is not in the Build 23 owner candidate.
- Batch 07 passed 518 focused Mac checks. The consolidated Build 22 unsigned arm64 Release compile passed with Xcode 27.1 (27A9275). The exact staged AetherEngine tree matches its `f470d8dc` pin plus both Kyro patches. The combined candidate has not been tested on iPhone.
- The live [Nullsign catalog](https://jmargocubs.github.io/feather-apps/source.json) leads with iOS Build 24. Build 14 is the last recorded owner-confirmed playback baseline.
- Build 22 is privately packaged (61,829,732 bytes). Bundle `com.cubbiestream.kyro.rooms`, version `1.0.166` (22), iOS 18.0+, unsigned arm64. ZIP, 13 Mach-O executables and redacted bundle scan passed. SHA-256 `402d3fdf53ecdbea2510ab26b9eaae9370f90aa4b7fee9c2c576a41afc1d1d7e`. Two byte-exact parts were delivered through verified T3 attachments; the original IPA remains in `artifacts/`. Not published.
- Build 23 recipient arm64 Release succeeded from the corrected, scanned source archive in `artifacts/build23-corrected/`. Source SHA-256 `5c5e87e30e66974f189d1163198e7f6d8c8c93c1acd762ea3af700f538d10156`. Both Aether patches match the pinned local engine tree; the prior export silently skipped patches below the private Git repo. The linked FriBidi archive matched the arm64 rebuild from pinned source (`74c701410294014d87794b94bf8258b8ee6b79cabbfd8bff500293133e5910e7`).
- Build 23 unsigned owner IPA verified and privately attached to T3 as two byte-exact parts. Bundle `com.cubbiestream.kyro.rooms`, version `1.0.166` (23), iOS 18.0+, arm64, 61,851,948 bytes; all 13 Mach-O executables and the bundle scan passed. SHA-256 `ff91ffccd98e9b5216671e2c7f0eb613b4eaf06bdb7352cc19524eaa9e006589`. Not published or tested on iPhone.
- Build 24 (`56d7f985`) compiled and packaged from its scanned matching archive with the two original radio glyphs. The actual modified AetherEngine and FriBidi relink passed: both probes were absent from the baseline and appeared in the modified iOS executable at their link-map addresses. [Public release](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build24), with one unsigned arm64 IPA, source, checksums and recipient scripts. Public downloads matched both hashes: IPA `3bde156a9111412ce06571f0462df75b8dd7d5fa4e55689fa7d10e0064e3dce2` (61,811,846 bytes); source `a193b347fe0926262b5d0e79b9f0ec3f895c356e16d4f386a189d63240e7f5db`. iOS 18.0+, not installed or tested by the agent.

## Pointers

- Release state and Build 22 work: `ROADMAP.md` (feature freeze; reliability batches).
- Provenance/migration record: `docs/kyro-development/REPOSITORY-STATUS.md` (verified 2026-12-08; roadmap is newer).
- Public-source blockers: `docs/kyro-development/PUBLIC-SOURCE-PREFLIGHT.md`.

## Blockers

- No Build 24 publication blocker remains. Catalog commit `7e4e0ed6959bc90a135b88fd21bed16176a7c758`: [Validate](https://github.com/jmargocubs/feather-apps/actions/runs/48884454083) and [Deploy Pages](https://github.com/jmargocubs/feather-apps/actions/runs/48884454292) passed; a fresh read of the public JSON verified the iPhone version and exact IPA URL.
- Build 23 stays private; its original radio assets were replaced in Build 24, not retroactively relicensed.
- Owner-run iPhone acceptance against the Build 14 baseline is still the stability gate.

## Next

- Owner acceptance: check podcast refresh on affected subscriptions, Live TV switching and catchup seeking, Sports matching, and Radio source cards. Keep the Build 24 IPA, exact archive and relink evidence under `artifacts/build24/`; raw link maps and the recipient reproduction remain local.

## Do not redo

- Work marked done in the pointers above, without new evidence.
- Rediscovering state that this file, `ROADMAP.md`, or git already records.
