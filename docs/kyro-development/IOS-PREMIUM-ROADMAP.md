# Kyro X iOS premium roadmap

Owner-approved scope: 2026-12-13. This is an iOS-only product roadmap; it does
not authorize tvOS changes, a new backend, paid services, private source push,
or release-gate bypasses. Release state and binary/source hashes remain in
[`STATUS.md`](../../STATUS.md). Keep this document current as work moves from
audit to implementation to owner acceptance.

## Reconciled starting point

- Canonical iOS `main` at the start of this work was `bf62cd74`; its app code is
  the same code delivered in published Build 26. Build 26's filtered,
  recipient-rebuilt source snapshot is `b354a0da4b824c0a26780dc3fb41c206ab2a8efe`;
  the Radio diagnostic/cooldown implementation is `e3788540`. The intervening
  commits are release-ledger documentation only. Build 26 is version 1.0.166,
  build 26, unsigned arm64, iOS 18.0+, and live in the Nullsign catalog.
- Build 26's recipient Release compile, package metadata/ZIP validation,
  redacted source scan, and modified AetherEngine/FriBidi recipient relink all
  passed. The verified IPA SHA-256 is
  `52563a4c62c410126f89d98b9be46f12ed84bf70326d38c9cb3ae54305d42e50`.
- Build 26 has **not** been physically installed or accepted. Build 25 was
  physically tested: Sports matching and channel switching were praised;
  Radio metadata appeared on roughly half of six Music Choice/SiriusXM
  stations, Shazam showed a generic error, and Music Choice OCR found no
  readable panel. The actual Shazam diagnostic was not supplied. Catch-up
  comparison against Build 14 remains outstanding.
- Preserve the Build 14 catch-up/seek coordinator, Build 18 performance work,
  Build 25 sports matcher and channel switching, Build 26 diagnostics, hidden
  category filtering, and AetherEngine pin `f470d8dc610537929c83ef31877287e9d2ad9d28`
  plus its two tracked patches. Do not add transient buffering overlays.

## Phase plan

| Phase | Scope and present state | Entry gate | Done when |
|---|---|---|---|
| 0. Acceptance baseline | Build 26 is the published baseline. Owner radio retest and Build 14 catch-up/seek comparison have not been recorded. | Already published; no device work by agent. | Owner records station-by-station Shazam/metadata behavior, catch-up capability, press feedback, seek landing, return-to-live, PiP and interruption outcome. Build 14 remains the comparison reference. |
| 1. Radio and catch-up reliability | Build 26 now shows sanitized Shazam error domain/code and uses a bounded 10-minute retry after the previously observed ShazamCore refusal. This is not proof of the cause. **Current safe code slice:** add user-invoked Apple Music and Spotify search links from confirmed, locally observed Recent Songs metadata; never use an unconfirmed provider listing. | Radio work can proceed independently. Catch-up code fixes only follow a reproduced failure or an owner-provided diagnostic; no speculative transport changes. | Owner-provided Shazam stage/domain/code and App ID ShazamKit service check explain any continued failure. Station switching clears stale metadata/art. Catch-up tests compare press receipt, visible feedback and actual seek landing, and preserve Build 14 behavior. No guessed song, album art or auto-link. |
| 2. Live TV & Guide Refinement | [Approved scope and Build 27 audit](IOS-LIVE-TV-GUIDE-REFINEMENT.md): start with readable channel names and Catch Up badges. No wholesale redesign, duplicate personalized On Now, or changes to Home. | **Entry gate passed:** the owner confirmed physical catch-up playback on published Build 27. The new Guide layout still needs separate device acceptance. | Preserve provider identity, collapsible and hidden categories, Sports matching, channel switching, and the existing catch-up transport/controls policy. Show honest fallback when EPG or archive evidence is missing; no transient overlays. |
| 3. Premium player | PiP, audio/subtitle selection, recovery, playback settings and gestures already have implementation paths; audit before adding controls customization. | Baseline playback and catch-up acceptance; narrow controls design and regression matrix. | User-configurable controls and brightness/volume gestures do not conflict with system controls, VoiceOver, PiP, return-to-live or seek. Keep engine architecture and audio ownership unchanged; bound recovery loops and provider retries. |
| 4. Native adaptive iPad | Build 27 adapted the Radio detail pane without changing the `NavigationSplitView` sidebar. [Podcasts Library follow-on audit](IOS-IPAD-PODCASTS-LAYOUT-AUDIT.md) identified a narrow next slice. | Independent of catch-up gate for non-Live-TV content; Guide refinement remains gated by Phase 2. | iPhone/iPad retain their intentional platform-specific navigation. On iPad, sidebar, portrait/landscape, narrow Stage Manager and accessibility text remain usable. Device visual acceptance is owner-owned. |
| 5. Radio premium | Radio already has local station favorites/history, Recently Played Songs from validated metadata, personalized/library shelves, station logos, Now Playing surfaces and metadata enrichment. The current working slice adds explicit external search links from Recent Songs only. No Apple Music/Spotify API or account authorization is used. | Preserve metadata provenance and user agency; no new audio session or stream. | Lock-screen and Now Playing metadata is checked for track/station changes, empty metadata, artwork fallback and interruptions. User-triggered links encode only observed artist/title and work without paid APIs. No upload is made by Kyro until the user opens the link; no unconfirmed provider listing becomes a song result. |
| 6. Customizable Home | Existing `KyroHomeArrangement` supports custom order/visibility, server-owned Continue Watching/Next Up rows, favorite teams/leagues, upcoming/today sports, recent/favorite Live TV, podcast and opt-in Radio shelves. Audit whether upcoming programs are absent or only lack presentation before adding another shelf. | Reconcile existing server-owned and Kyro-owned data; do not duplicate the same feed. | A user can choose/order supported Continue Watching, upcoming games/programs, recent channels and Radio favorites. Shelves honor hidden categories, profile/server identity, empty/offline states and stable layout; no fabricated data or repeated guide queries. |
| 7. Multiview | Feasibility only; no multiview implementation yet. Provider stream concurrency, licensed stream limits, decoder surfaces, RAM, thermal load, network cost, audio focus and PiP interaction are unknown. | Prototype constraints on an authorized, representative device only after owner provides a safe testing window and the normal viewing connection will not be disturbed. | Explicit max concurrent decoders/streams per device tier and provider; graceful refusal/degradation; one audio owner; hidden channels stay excluded; no automatic extra connections; PiP and recovery tested. Stop if provider terms or actual device budgets are unknown. |
| 8. Opt-in iCloud sync feasibility | No CloudKit/iCloud entitlement or container is configured. Existing explicit encrypted migration/backup is not continuous sync and includes broader data; **do not reuse its payload**. Server/profile-owned preferences stay with their server. | Schema/privacy/conflict policy first; no CloudKit writes before an explicit local opt-in, entitlement/container decision and privacy review. No extra spending. | Separate versioned allowlist, initially portable app-owned favorites/preferences. Provider-scoped hidden categories/channel favorites and history are later work requiring stable provider identity, deletion/merge semantics and conflict tests. Exclude credentials, stream URLs, tokens, downloads and server-owned settings. Opt-out and local-only behavior are clear. |

## iPad and data audit notes

- `ContentView.swift` owns iPad's native `NavigationSplitView`; its sidebar is a
  fixed 320 points and the current shell is intentionally not the iPhone unified
  tab shell. Keep that distinction; do not copy the iPhone UI onto iPad.
- `KyroRadioFavoritesList` already uses a grid with a 104-point minimum.
  Build 27 adapts the Library preview and Discover without replacing the full
  Favorites page. The Radio layout now uses measured pane width; the breakpoints
  still need physical review in landscape, Split View and Stage Manager.
- `KyroHomeArrangement` already includes customizable server sections and
  Kyro-owned shelves. `KyroRadioSongHistory` persists only locally observed
  song metadata and is intentionally omitted from backup today.
- `SettingsBackupLiveRegistry` is a user-triggered allowlist; `KyroMigrationBackup`
  can carry Keychain secrets. It is not a safe CloudKit schema. There is no
  native cloud container in `project.yml` or iOS entitlements.

## Release and test discipline

- Each meaningful coherent app milestone uses the next verified monotonic build
  number. Build 27 is the next unused number after the currently published
  Build 26; it must descend from Build 26 source or document an explicit reviewed
  integration.
- Run focused pure host regressions during development; no device or Simulator
  work is authorized in this task. A later unsigned Release build requires the
  one-Xcode-operation preflight, exact source archive, notice/source materials,
  redacted scan and actual recipient relink. Publish a verified forward IPA
  to the existing Nullsign catalog only with release-specific approval, then
  verify Pages and direct asset hash. Never publish a historical or mismatched
  binary/source pair.
- Record physical acceptance separately from source commit, compilation,
  packaging and catalog publication. Do not mark a phase complete based only on
  host fixtures or a successful compile.

## Current work / verification (2026-12-14)

- Build 27's local iPad Radio batch keeps the existing sidebar and adjusts the
  Radio detail pane only: recent stations use one to four columns based on
  usable width and Dynamic Type, wide Library favorites and Discover shelves
  use artwork grids, and wide History stays a centered native list. Existing
  favorites/history data, swipe/remove/clear, search, filters, and explicit
  playback actions are reused. iPhone keeps its compact shelf layout.
- The [opt-in sync design](IOS-ICLOUD-SYNC-DESIGN.md) now has host-only
  conflict/deletion fixtures. No CloudKit client, entitlement, or remote data
  path was added.
- A local Build 27 candidate now offers explicit Apple Music and Spotify search
  links from confirmed, locally observed Recent Songs. Links contain only the
  observed artist/title; no Kyro-side catalog request, OAuth, account access or
  automatic track identification occurs. Provider-listing suggestions,
  control-only/empty text and overlong fields are rejected. The UI exposes the
  links as user-selected context-menu actions.
- In the prior slice, `bash scripts/run-xmplaylist-host-checks.sh` passed 90 checks, including
  search URL encoding and exclusion of provider/station identity. The full
  `scripts/run-kyro-host-regressions.sh` wrapper ran once and ended with 43
  suites passed and 3 failures. Two are historical comparisons now out of date:
  Build 16's strict Build 14 `LiveTVModels.swift` compare predates intentional
  hidden-category/alternate-membership changes, and Build 18's protected-tree
  diff includes later cumulative Sports/Live TV/license work. The third was the
  packaging fixture; its focused `python3 scripts/ci/rooms-ipa.test.py` rerun
  passed. Reconcile the wrapper exclusions/comparators before using it as a
  release gate. No simulator/device or Xcode build was run.
- This batch's focused suite passed 106 checks, including 16 iPad layout and
  sync-policy checks. The standalone packaging fixtures, shellcheck, and diff
  check passed. XcodeGen and the unsigned arm64 iOS Release compile succeeded;
  the built app's metadata is 1.0.166 (27), bundle
  `com.cubbiestream.kyro.rooms`, minimum iOS 18.0. No visual checks were run.
  Candidate remains on local `main` with uncommitted edits. The subsequent
  [Build 27 validation pass](BUILD27-VALIDATION.md) resolved the historical
  comparator failures, passed all 47 suites and produced a verified private
  IPA. A separate source-linked recipient rebuild is now the public Build 27.
  See [STATUS.md](../../STATUS.md) for its distinct checksum and release evidence.

### Owner physical acceptance: next verified Radio candidate

1. iPad: open Library/Discover/History with sidebar open and closed, rotate,
   resize a narrow window, and repeat with accessibility text and VoiceOver.
   Check reading order, uncut recent station names, grid/list transitions, and
   that resizing or opening a section never starts or interrupts audio.
2. Library: compare recent/favorite order and counts between compact and wide;
   test See All, play, add/remove, and mini-player continuity. Discover: test
   a filtered search, a directory See All, and retry/offline states. History:
   verify newest-first order, search, remove one, and cancel/confirm clear.
3. iPhone: verify existing shelf navigation, Radio and lock-screen metadata,
   and that only songs with credible artist/title offer user-triggered search
   links. Check that station, unknown-song, and stale metadata show no link.
   There is no cross-device sync to test in this candidate.
4. Keep Build 14 catch-up as the comparison for rapid repeated rewind/FF
   presses, acknowledgment, seek landing, and return-to-live. Recheck Sports
   matching and channel switching. Capture sanitized Radio diagnostics if
   recognition fails; compare provider/station behavior without sharing URLs.
