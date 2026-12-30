# Repository Guidelines

## Required iOS and iPadOS UI standard

Follow [Kyro X Design System](docs/kyro-development/DESIGN-SYSTEM.md) for every new
screen, nested destination and UI edit. It supersedes legacy visual guidance in
`iosApp/DESIGN_LANGUAGE.md`. Reuse existing semantic components first. Extend
the shared role rather than forking a screen-local style; document exceptions,
including accessibility and performance rationale. Update the screen matrix
when routes or shared components change. Keep the Build 27 landing guard intact.
Separate source/host results from rendered and owner acceptance.

## Kyro X workspace rules (owner-approved repository separation, 2026-12-08)

These rules override any older notes about projects, worktrees or branches.

- **Independent permanent T3 projects:** `Kyro X — iOS` uses `~/.t3/projects/kyro-ios`, private repository `jmargocubs/kyro-ios`, branch `main`, Local mode; and `Kyro X — tvOS` uses `~/.t3/projects/kyro-tvos`, private repository `jmargocubs/kyro-tvos`, branch `main`, Local mode.
- **iPhone / iPad (iOS):** canonical checkout `~/.t3/projects/kyro-ios`, branch `main`. See the [release-state ledger](ROADMAP.md#release-state) for separately verified development, packaged, and physically accepted states.
- **Sole active Kyro X iOS distribution:** Xcode scheme/target `Silo`, bundle `com.cubbiestream.kyro.rooms`, Nullsign catalog ID `kyro-rooms` in `jmargocubs/feather-apps`. Use the [canonical Rooms release instructions](docs/kyro-development/IOS-ROOMS-RELEASE.md); never use legacy, Labs or independent-variant identities, or repurpose tvOS lanes.
- **Owner-approved Live TV landing is fixed to published Build 27.** Tapping Live must keep that release’s default destination, structure, navigation, section order, collapsible-category behavior, and overall visual arrangement. Do not restore the legacy Home-style landing or add a hero, an On Now section, or an optional compact/density mode to the landing page. Refinements may change the existing Guide, channel lists, and Catch Up interfaces downstream, not the landing page. Run `bash scripts/run-livetv-landing-host-checks.sh`; do not rebaseline this guard without explicit owner approval to change the landing.
- **Apple TV (tvOS):** canonical checkout `~/.t3/projects/kyro-tvos`, branch `main`. Packaging and physical acceptance are established only by the release records; preserve prior release records separately.
- **Original shared repository and worktrees:** `~/.t3/scratch/kyro-silo` (`jmargocubs/Kyro`) and the former `~/.t3/worktrees/kyro-*` checkouts are retained as recovery material. Do not delete, move, rewrite, or develop in them as part of routine work.
- **Default workspace:** use the canonical checkout for routine work. Isolate a release or catalog repair when necessary to avoid overwriting a dirty checkout. Preserve Git history and release tags.
- **Working safely:** Read `STATUS.md`, verify the workspace and Git base, and preserve other work. Check for competing builds before starting Xcode. Resolve ordinary technical blockers without asking for approval; pause only when the next action would risk other work, data, or a real security or release obligation.
- **Release-state ledger:** Record latest development source, latest packaged artifact (including whether private/public), and latest physically accepted artifact as separate facts. Mark unknown/unverified explicitly; never equate compilation, packaging, publication, or physical acceptance.
- **Release baseline and numbering:** Before preparing a forward release, read the live catalog and release record for this bundle, inspect local release tags and packaged artifacts, and identify the latest public `CFBundleVersion` plus its exact source commit or immutable corresponding-source archive. A forward candidate must descend from the latest published source (or document and review an explicit integration); when a corresponding-source snapshot has no resolvable Git commit, preserve and build from that exact archive rather than inventing a commit relationship. Never rebuild an older tag as though it were a new release. Choose an unused monotonically increasing `CFBundleVersion` above the highest published/local release number, then record the exact source and artifact identities. Distinguish historical-tag rebuilds from published releases.
- **Catalog repository boundary:** Do not edit or clean a dirty feather-apps checkout as part of iOS release prep. Use its project-specific instructions when available; preserve validation and Pages deployment checks, match catalog metadata to the exact IPA/source assets, and do not expose private repository history or bypass a failed check. Missing catalog-repository instructions must be resolved with its owner, not inferred from this repository.
- **Cross-platform product direction:** Kyro X is one product with independent iOS and tvOS interfaces. Share functionality and appropriate capabilities, not UI designs. Maintain functional parity where appropriate and the cross-platform feature-parity matrix; prioritize radio metadata and artwork coverage. Preserve platform-specific playback architectures. This is private personal-use development.
- **User-facing names:** Installed app name on both platforms is `Kyro X`. Platform labels are `Kyro X — iOS` and `Kyro X — tvOS`. Historical Rooms/Marquee/Experimental terms may remain in immutable reports, tags, and internal identifiers, but not new routine labels or app display names.
- **Experimental and historical lines stay separate:** Do not merge, cherry-pick, or rebase unrelated experiments into `main` without owner approval. Historical branches/tags remain recovery references.
- **Source publication:** the owner authorizes publishing reviewed, sanitized Kyro X source separately from the private repository. Keep private history and credentials private; never bypass push guards or force-push. Do not change app identity or signing as part of routine releases.
- **Standing owner authorization — publish every new iOS IPA.** The owner directs that every newly created Kyro X iOS IPA be published to the existing `kyro-rooms` Nullsign listing by default; no per-release confirmation is required. Plan the source URL and matching public source materials before building the release IPA. Publish that exact binary with its sanitized corresponding-source/dependency archive, notices, rights/relink materials, and validated catalog/Pages update. Keep private Git history, credentials, and signing material private; this authorization does not permit pushing or merging the private app repository. If a genuine legal, security, provenance, or validation gate prevents public publication, do not bypass it: deliver the verified IPA privately through T3 instead, explain the precise gate, and continue resolving it. Do not silently label an ordinary owner-test IPA “private-only” when it can be published. See the canonical Rooms release instructions; older per-release-approval wording in historical references is superseded.
- **AetherEngine is reproducible from tracked files.** `Packages/AetherEngine` is ignored. `xcodegen generate` runs `scripts/prepare-aether-audio-engine.sh`, which checks out upstream `f470d8dc` and applies `Packages/Patches/aether-audio-only-pcm.patch` and `aether-musicchoice-video.patch` as staged changes. Those staged changes are expected, not stray work; Kyro's IPTV audio and Music Choice code needs them. Change the engine by editing the patches, never by committing inside that checkout.
- **This Mac has 8 GB RAM:** run only one Xcode build/archive at a time (check `pgrep -x xcodebuild` first and wait if one is running), and never interrupt another session's build. Don't launch simulators unless the task strictly requires it.


## Project Structure & Module Organization

This repository contains only the Silo Apple clients. SwiftUI app code lives under `iosApp/iosApp/`, tests live in `iosApp/Tests/`, Top Shelf code lives in `iosApp/TopShelf/`, resources live in `iosApp/Resources/`, and generated Xcode structure is controlled by `iosApp/project.yml`. Apple TV playback notes live in `docs/tvos-player/`; release automation lives in `fastlane/`.

## Silo Workspace Context

This repository is part of a broader multi-repo Silo workspace; sibling
repositories are usually checked out alongside. `silo-apple` owns the Apple
clients, `silo-server` owns the Go backend/web app/API contracts/auth/
catalog services/migrations/Jellyfin compatibility, `silo-android` owns
Android, `silo-roku` owns Roku. When a task touches auth, API models,
playback/session state, library browsing, metadata display, or server-driven
behavior, check whether the server and other clients need coordinated
changes. Do not force server concerns into this repo. Former upstream
cross-client parity workflow: see `docs/packaging-reference.md`
(nonbinding reference).

## Build, Test, and Development Commands

- `cd iosApp && xcodegen generate` regenerates `Silo.xcodeproj` from `project.yml`; do this after target or source layout changes.
- Use the `mac-builder` skill's local simulator helper for iOS/tvOS build, boot,
  install, launch, and verification. Reuse the task's established simulator and
  preserve signing and keychain entitlements for authenticated runs.
- Use scheme `SiloTV` with a tvOS simulator destination for tvOS builds.
- Use scheme `SiloMac` with `platform=macOS` for macOS builds.

Follow `mac-builder` host routing for local and remote builds. Simulator boot and
reasonable build recovery are part of an authorized run; ask only for an ambiguous
target or a change that would lose protected state. Unsigned compilation with
`CODE_SIGNING_ALLOWED=NO` is compile-only evidence; do not install that artifact
for an authenticated run. See `docs/mac-builder.md` for setup and background.
Build recovery must follow the Mac Resource Limits in global instructions (no clean builds, DerivedData deletion, or extra simulators without approval).

## Device Testing Workflow

This section overrides the simulator guidance above. The primary test device is an
iPhone 16 Plus running unsigned IPAs installed through Feather.

### Physical device interaction (mandatory)

- Never remotely launch, foreground, install, uninstall, terminate, or interact with
  apps on Jon's physical devices without explicit permission for that testing session.
- Read-only device diagnostics remain permitted.
- Never repeatedly activate an app while Jon is using the phone.
- `devicectl … process launch --activate`, agent-device open/launch/tap loops, and
  install/uninstall require that session's explicit permission. Stop any such loop
  immediately if it is running without permission.
- A delegated brief or recipe is not permission. Ask first.

### Simulator and IPA

- Do not boot or launch iOS Simulator for routine functionality or visual checks
  unless the developer explicitly approves it. Do not add debug launch routes whose
  only purpose is to reach a screen in Simulator.
- Verify without Simulator first: static checks and focused unit tests that run
  without a simulator where they cover the change.
- Owner acceptance still requires a separate physical test. Reuse a verified
  artifact rather than rebuilding to deliver it. Packaging/delivery
  mechanics: see `docs/packaging-reference.md` (nonbinding reference).
- Use `-jobs 2` and one Xcode build at a time. Never modify production
  authentication to support testing.

## Coding Style & Naming Conventions

Use Swift 5 and SwiftUI naming conventions. Types use `PascalCase`; functions and properties use `camelCase`. Keep platform-specific code under the existing `iOS`, `tvOS`, or `macOS` folders and update `project.yml` instead of hand-editing generated `.xcodeproj` files. Preserve existing Apple bundle IDs and keychain groups during this migration for TestFlight continuity.

For tvOS focus work, read `docs/tvos-focus.md` before editing navigation,
menus, grids, or custom controls. Prefer a stable native focus graph or a
single composite focus owner; do not mix row-level focusable controls with
manual directional focus mutation.

## Testing Guidelines

Apple tests use XCTest under `iosApp/Tests/`. Add focused regression tests when
they meaningfully protect changed behavior; use rendered checks for visual changes.
Avoid tests that only mirror wording or implementation. Run relevant checks while
iterating and complete repository-required gates at their stated milestone.
Broaden or repeat testing only for new changes, failures, or unresolved risks.

## Pull requests

Never create a pull request unless the developer explicitly asks for one.
Check media for private information before it goes on GitHub, and never
commit PR-only assets such as `.github/pr-assets/`. Former upstream
evidence/parity/PR workflow: see `docs/packaging-reference.md`
(nonbinding reference).

## Security & Configuration Tips

Do not commit local signing overrides. Start from `iosApp/Signing/Local.xcconfig.sample`, create `iosApp/Signing/Local.xcconfig`, and regenerate with XcodeGen after signing changes. Keep App Store Connect keys, Match repo URLs, and team identifiers in environment variables only.

## Project memory

- `STATUS.md` — verified snapshot (branch/HEAD/dirty/blockers/next). Read it
  first; replace the snapshot at phase boundaries, do not append a diary.
- `ROADMAP.md` — sequencing and non-goals. `HANDOFF.md` — temporary transfer
  delta only; archive or delete it once the receiving agent acknowledges.
- The repo is the record and git/tests are the proof; conversation is a
  scratchpad. Do not redo work STATUS marks done without new evidence.
