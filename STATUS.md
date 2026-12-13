# Kyro X iOS — status

Verified snapshot, replaced at phase boundaries. Last verified: 2026-12-12.
If this disagrees with Git, tests, or the live catalog, those sources win.

## Snapshot

- Canonical iOS `main` is at `e3788540` (`Improve Radio Shazam diagnostics and retry handling`), a descendant of Build 25 source `370ea3467ddcb1ec9edc6b3ecb29dfae74656c10`. Local main is 19 commits ahead of `origin/main`; no private app source push or merge was made. The only untracked root item is the pre-existing blank `HANDOFF.md`; preserve it.
- Build 25's filtered corresponding-source archive was generated from that exact commit and publicly released beside the IPA. Archive SHA-256: `3dd684f688b05958498b8fd564513d42fec5183c22a679bccbbf72e7dc9778f5`. Its revisions manifest records version `1.0.166`, build `25`, AetherEngine `f470d8dc610537929c83ef31877287e9d2ad9d28`, and both required Kyro patches. It includes rebuild instructions, notices and pinned source materials; private Git history and signing material are not included.
- Build 25 was recipient-rebuilt from that immutable source snapshot with the public source URL embedded. The unsigned arm64 Release compile passed (Xcode 27.1 / 27A9275); the IPA passed ZIP/metadata validation, all 13 executable checks, unsigned-state validation, and a redacted gitleaks scan (no leaks). Artifact: `artifacts/build25/release-source/Kyro-X-iOS-v1.0.166-Build25-Unsigned.ipa`; 62,087,026 bytes; bundle `com.cubbiestream.kyro.rooms`; iOS 18.0+; SHA-256 `47a6e6909161cb311555394528f9782eabdeda92faf58cbd03ce8931b507b16c`.
- Actual recipient relink verification passed: the baseline arm64 iOS executable/map lacked both probes; the modified-library build contained the AetherEngine probe and rebuilt FriBidi probe at matching live link-map addresses and expected object origins. See `artifacts/build25/release-source/Kyro-X-iOS-v1.0.166-Build25-relink-verification.json` and the corresponding build/provenance logs.
- [Public Build 25 release](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build25) has the single IPA, source archive and SHA-256 sidecars. The direct IPA download was streamed and hashed: it matches `47a6e6909161cb311555394528f9782eabdeda92faf58cbd03ce8931b507b16c`. [Live Nullsign catalog](https://jmargocubs.github.io/feather-apps/source.json) now lists Build 25; GitHub Actions Validate and Deploy Pages both succeeded (runs `49011798197` and `49011798152`). Catalog commit: `06d66f4886a24487d2857a154abd83f2b141799b` in feather-apps `main`.
- The exact verified IPA was also delivered to this T3 thread in two byte-exact parts; reassembly hash is the same. No physical-device or Simulator install/test was performed. Build 14 remains the last recorded owner-confirmed playback baseline; Build 25 needs owner acceptance before another redesign.
- Owner has now physically tested Build 25: Sports matching and channel switching were rated very good; Radio metadata appeared on roughly 3 of 6 Music Choice/SiriusXM channels. Shazam displayed a generic service error; its actual code/export was not supplied. Music Choice screen-text status was “No readable song panel on screen.” No song data is fabricated.
- Build 26 Radio diagnostics candidate `e3788540` surfaces only sanitized platform error domain/code in Station Info and uses a ten-minute cooldown for the previously observed `com.apple.ShazamCore-102`, rather than disabling recognition for the rest of the process. The ShazamKit catalog service's App ID enablement cannot be inspected here; the current code taps decoded IPTV audio and does not use the microphone or require a microphone entitlement. Build 26 is not yet source-archived, compiled or published.
- Existing host evidence remains: Sports ranking checks 220; notification checks 132; Build 151 and Build 165/164/163/162/161/146 regression chains passed, including Live TV, navigation, radio, podcast and lifecycle. These are host checks, not device measurements. Sanitized provider-label limitations and the TLS-insecure utility blocker remain documented in `docs/kyro-development/SPORTS-PROVIDER-LABEL-AUDIT.md` and related sports audit notes.
- Current Radio checks passed: XMPlaylist/recognition host checks 86; Build 165 Live TV 126, playback 32, Search/Radio favorites 31, Build 164 200, Build 163 96, Build 162 118 plus Radio Now Playing 22, Build 161 125, and Build 146 73. These host tests do not verify Apple Shazam service access or identify the owner's runtime failure.

## Pointers

- Release state and feature freeze: `ROADMAP.md`.
- License/source provenance: `THIRD_PARTY_NOTICES.md`, `docs/packaging-reference.md`, and the Build 25 release assets.
- Sports matcher and provider-evidence limits: `docs/kyro-development/SPORTS-AUTO-REJECTION-AUDIT.md` and `SPORTS-PROVIDER-LABEL-AUDIT.md`.

## Blockers / next

- No Build 25 packaging, source, catalog, or Pages blocker remains. The standing owner direction authorizes prompt Nullsign publication for each new verified iOS IPA, provided all exact-source, notice/license, relink, rights and deployment gates pass. It does not authorize pushing or merging the private iOS source branch.
- Catch-up playback acceptance remains outstanding; the owner confirmed channel switching and Sports behavior but no full Build 14 catch-up comparison. Radio matching remains partly unverified; request the sanitized playback diagnostic showing Shazam stage/domain/code and, for Music Choice, the on-device “Capture Next Screen Text Frame” report (review/redact the included frame before sharing). Confirm the ShazamKit App ID service is enabled for `com.cubbiestream.kyro.rooms`; do not add a made-up entitlement.
- Build 26 (`CFBundleVersion` 26) is the next candidate; it descends from Build 25. Release compile/source publication is still pending in this snapshot. The standing Nullsign authorization and all source/license/relink/validation gates remain in force.

## Do not redo

- Work marked done above without new evidence.
- Rediscovering state recorded in this file, `ROADMAP.md`, or Git/tests.
