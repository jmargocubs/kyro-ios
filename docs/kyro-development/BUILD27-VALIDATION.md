# Build 27 validation and release boundary

The candidate is local iOS `main`, based on `bf62cd74a8e3b97d160b321a856e7a7fab4838b7`
and the verified [public Build 26](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build26)
source `b354a0da4b824c0a26780dc3fb41c206ab2a8efe`. The live catalog still listed
26 as highest at preflight; local tags and artifacts showed no Build 27 IPA.
This is a private validation task, not authorization to publish or push source.

| Gate | Exact mismatch | Protection retained |
| --- | --- | --- |
| Build 16 comparison | First failure: Build 14's `LiveTVModels.swift` byte comparison rejected the later category-visibility SQL projection and category-scoped alternate playlist membership. `LiveTVService.swift` also has subsequent catalog/search, visibility, Sports and Catch Up channel-browsing changes that the original two-method filter cannot account for. | Compare the immutable Build 16 implementation to Build 14, without the old textual filter. Still compare the four archive engine/model/centre files and the player coordinator prefix directly from Build 14 to today's tree. Still compile Build 14, Build 15 and today's source and require today's controlled transport trace to equal Build 14's. |
| Build 18 source contract | Its Build 17 comparison rejected later changes to Live TV and Sports and the revised bundled license README. The exact three Build 18 additions are still present: query helpers in the catalog store and service, and a Radio ownership handoff in the video player. Startup, Meilisearch inputs, signing and engine source inputs did not change between the historical reference and public Build 26. | Apply the original protected-path and additive-only checks to the immutable Build 18 checkpoint. Run the existing Radio behavior and 26,880-row search harness against today's code. A separate forward guard rejects protected-path changes or new untracked inputs relative to exact Build 26. It also checks the local engine against the pinned revision and both tracked patches. |
| Build 18 cross-platform check | The exact tvOS reference object no longer exists in the iOS-only Git object store after repository separation. | Read that same immutable object from the existing canonical tvOS repository if absent locally; compare all three originally declared blob IDs. No checkout, fetch or tvOS write. |
| Rooms host runner | Once both comparators passed, the aggregate exposed `cannot find 'KyroSportsUpcomingDiscovery' in scope` at `KyroSportsHubStore.swift:218`. The narrower standalone Swift compiler input did not include the production type; the application target does. The standalone IPA packaging fixture passed in the same run. | Compile the real upcoming-discovery file and its matching dependencies with the Rooms suite, retaining all 104 Rooms checks. The ranking suite separately tests the endpoint of the 48-hour discovery window, duplicate filtering and exclusion once a game starts. No stub or app code change. |

The accepted deltas are traceable to Build 19 archive-input/metadata
(`cc484944`), Build 20 Live TV/Sports navigation (`e38ff2e0`), Build 21
category visibility/Sports labels (`1f80b5c0`), the later reliability and
podcast checkpoint (`af06554e`), and Build 25 release source/notice prep
(`8ba03cce`). No new runtime change was made to clear these release checks.
The Build 14 fixture does not establish physical seek landing, touch handling
or provider stream behavior. The Build 18 timings are host measurements,
not iPhone latency. No tolerance was added or relaxed.

## Verification

- Final aggregate: **47 passed, 0 failed**. Build 14 playback: 766 checks plus
  matching transport traces; Sports ranking: 220 checks (digest
  `8900b992155cc1b0`); Live TV channel relevance: 426 checks plus real SQLite
  catalog checks; Rooms: 104; Radio: 106; IPA fixture passed.
- Build 18's 26,880-row synthetic Radio timing: median 242 ms without cached
  preparation and 69 ms prepared, with identical ranked output. These are
  host timings, not a device performance guarantee.
- Unsigned arm64 generic-iOS Release compilation passed. App inputs matched
  before and after compilation; shellcheck and Git whitespace checks passed.
- The verified private IPA is `artifacts/build27/Kyro-X-iOS-v1.0.166-Build27-Unsigned.ipa`:
  version 1.0.166 (27), bundle `com.cubbiestream.kyro.rooms`, iOS 18.0+, unsigned
  arm64, 62,092,218 bytes, SHA-256
  `0a81e60f4b0fa01fd313c3690fb60db0fed6e8f282ef5f15ec59f32e01cf453c`.
  The verifier checked the ZIP, metadata and all 13 executables. T3 delivery of
  both exact parts succeeded and their concatenation matched the IPA digest.
  No Simulator, physical-device or public-distribution checks were run.

## After the candidate

Keep unrelated work out of this candidate. A separate low-risk batch can audit
the current iPad Podcasts/Home detail pane for compact-width and accessibility
issues, starting from the existing layouts, without changing Live TV or the
playback engine. Run the Radio/catch-up physical checklist on a verified IPA;
Live TV redesign remains gated on owner catch-up acceptance. Public release
requires explicit approval for this build and exact corresponding-source,
notice, recipient-rebuild and relink checks; local packaging does not establish
those public release gates.
