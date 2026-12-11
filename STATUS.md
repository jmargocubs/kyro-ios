# Kyro X iOS — status

Verified snapshot, replaced (not appended) at phase boundaries. Last
verified: 2026-12-11. If this file disagrees with git/tests, git/tests win —
update this file.

## Snapshot

- Canonical iOS `main`, HEAD `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2` (Build 21). Existing dirty app changes, the Build 22 Sports fix and Reliability Batches 01–07 are intact. The [podcast refresh fix](docs/kyro-development/PODCAST-REFRESH-RECOVERY.md) passed 239 host checks and is queued for the next build, not included in the existing private Build 22 IPA.
- Batch 07 passed 518 focused Mac checks. The consolidated Build 22 unsigned arm64 Release compile passed with Xcode 27.1 (27A9275). The exact staged AetherEngine tree matches its `f470d8dc` pin plus both Kyro patches. The combined candidate has not been tested on iPhone.
- The live [Nullsign catalog](https://jmargocubs.github.io/feather-apps/source.json) still leads with iOS Build 21. Build 14 is the last recorded owner-confirmed playback baseline.
- Build 22 is privately packaged (61,829,732 bytes). Bundle `com.cubbiestream.kyro.rooms`, version `1.0.166` (22), iOS 18.0+, unsigned arm64. ZIP, 13 Mach-O executables and redacted bundle scan passed. SHA-256 `402d3fdf53ecdbea2510ab26b9eaae9370f90aa4b7fee9c2c576a41afc1d1d7e`. Two byte-exact parts were delivered through verified T3 attachments; the original IPA remains in `artifacts/`. Not published.
- Build 23 is staged in the iOS app and extension version settings, not compiled or packaged. The build-specific source link and corrected bundled dependency notice are ready; 12 Swift 5 host link checks passed. The expanded 1,059-file local review tree (43 MiB) is at `/private/tmp/kyro23-reviewed.ywplMl/app`; inventory SHA-256 `153e19f72907225b45229d592dd77afd92b5c4ff73cf2fa548db8e69d9bc2518`. It includes the iOS lock, notices, podcast fixes and radio substitutions, but is not a complete distributable app source export.

## Pointers

- Release state and Build 22 work: `ROADMAP.md` (feature freeze; reliability batches).
- Provenance/migration record: `docs/kyro-development/REPOSITORY-STATUS.md` (verified 2026-12-08; roadmap is newer).
- Public-source blockers: `docs/kyro-development/PUBLIC-SOURCE-PREFLIGHT.md`.

## Blockers

- Catalog blocker cleared: remote [Validate](https://github.com/jmargocubs/feather-apps/actions/runs/48807278885) and [Deploy Pages](https://github.com/jmargocubs/feather-apps/actions/runs/48807278959) passed at `66af55b99a171509d310c663b4f4e34a85dc57c5`.
- Public only: the partial review tree replaces Build 22 radio artwork and is not matching source. Build 22 has no stamped source URL and its subtitle prebuilt provenance is incomplete. Dependency archives are assembled and an iOS link-map verifier passed device-target linker fixtures, but the actual recipient app baseline and modified-library rebuild have not run. See [release preparation](docs/kyro-development/BUILD22-RELEASE-PREPARATION.md). Keep the exact owner IPA private.
- Build 23 compile/package paused at 5.1 GiB free on the Mac. Build 22 used substantially more transient disk while compiling. No cleanup of shared caches, user data or release artifacts was performed. No automatic job is pending.
- Owner-run iPhone acceptance against the Build 14 baseline is still the stability gate.

## Next

- Resume Build 23 when the Mac has adequate headroom (aim for about 20–25 GiB free). The private owner build may proceed independently. For a public build, complete the reviewed resources, build the pinned subtitle inputs with the native toolchain, and run the real recipient baseline and modified-library relink before packaging that exact candidate. Stamp `SILO_SOURCE_URL` with the exact `Kyro-X-iOS-v1.0.166-Build23-Source.tar.gz` release asset only if Build 23 is the matching public candidate.

## Do not redo

- Work marked done in the pointers above, without new evidence.
- Rediscovering state that this file, `ROADMAP.md`, or git already records.
