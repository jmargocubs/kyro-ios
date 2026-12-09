# Repository Guidelines

## Kyro X workspace rules (set by the project owner, Jon — 2026-12-04)

These rules override any older notes about projects, worktrees or branches.

- **T3 projects (two permanent entries):** `Kyro X — iOS` (`~/.t3/worktrees/kyro-ios`, `defaultThreadEnvMode: local`) and `Kyro X — tvOS` (`~/.t3/worktrees/kyro-tvos`, `defaultThreadEnvMode: local`). Do not create new T3 projects for Kyro.
- **iPhone / iPad (iOS):** canonical worktree `~/.t3/worktrees/kyro-ios`, branch `kyro/ios`. State snapshot (not a permanent HEAD gate): development Build 17 at `a550bf859767d7fd3fa7ad9d09388c97926ec483`; privately packaged Build 17 from that source, awaiting physical acceptance; latest owner-confirmed physical playback baseline is Build 14 (`kyro-ios-v1.0.166-build14-dev`). Keep development, packaged, and physically accepted state separate; do not infer one from another.
- **Apple TV (tvOS):** canonical worktree `~/.t3/worktrees/kyro-tvos`, branch `kyro/tvos`. State snapshot (not a permanent HEAD gate): development / latest packaged and published Marquee-era Build 11 at `0a4baf6fe7265f616560fcd8ac1c36e28e9c961a`; current Marquee identity has no physical acceptance verified. Preserve the archived legacy stable Build 107 reference (`kyro-tvos-v1.0.107-build107-stable`; source checkpoint `c4b12f3f`) and published Build 104 (`f66d9e92`) separately.
- **Shared repository:** `~/.t3/scratch/kyro-silo` (origin `jmargocubs/Kyro`). Both worktrees are checkouts of it. Never delete, move or re-clone it, and don't change its checked-out branch.
- **No new worktrees, branches-as-worktrees, or routine branches:** Never create a new worktree or development branch for a thread, build, bug fix, feature, performance milestone, testing, or packaging without Jon's explicit approval and documented technical justification. Use ordinary Git commits for development checkpoints and release tags for published builds and rollback points.
- **Mandatory assignment preflight:** Before editing, verify (1) selected T3 project and intended platform, (2) canonical worktree path, (3) canonical branch, (4) record `git rev-parse HEAD`, (5) verify expected ancestry against the canonical lineage and the assignment-specific base/commit/tag (a newer legitimate descendant is not an error), (6) inspect tracked and untracked changes and preserve owner work, and (7) check T3 assignment status plus conflicting build/process activity. Stop for a wrong project/platform/path/branch, unexpected divergence, missing required assignment base, or conflicting active work; do not stop merely because a valid descendant advances HEAD. Report exact start/end commits and any preserved dirty state.
- **Release-state ledger:** Record latest development source, latest packaged artifact (including whether private/public), and latest physically accepted artifact as separate facts. Mark unknown/unverified explicitly; never equate compilation, packaging, publication, or physical acceptance.
- **Cross-platform product direction:** Kyro X is one product with independent iOS and tvOS interfaces. Share functionality and appropriate capabilities, not UI designs. Maintain functional parity where appropriate and the cross-platform feature-parity matrix; prioritize radio metadata and artwork coverage. Preserve platform-specific playback architectures. This is private personal-use development. Avoid unnecessary branches, worktrees, and repository duplication.
- **User-facing names:** Installed app name on both platforms is `Kyro X`. Platform labels are `Kyro X — iOS` and `Kyro X — tvOS`. Future artifacts use `Kyro-X-iOS-v[version]-Build[number]-Unsigned.ipa` and `Kyro-X-tvOS-v[version]-Build[number]-Unsigned.ipa`. Historical Rooms/Marquee/Experimental terms may remain in immutable reports, tags, and internal identifiers, but not new routine labels or app display names.
- **Experimental branches stay separate:** Rooms (`kyro/tvos-rooms`, Rooms iOS), Marquee (`kyro/tvos-marquee`), design-lab (`kyro/design-lab`), Northside/IPTV telemetry and any other experiment must not be merged, cherry-picked or rebased into `kyro/ios` or `kyro/tvos` without Jon's approval.
- **No source push** without Jon's approval, and never bypass push guards or force-push. Don't change bundle identifiers or signing configuration. Never print or commit secrets (e.g. `iosApp/Signing/*`).
- **Local builds and binary-only publication are authorized (Jon, 2026-12-06).** Routine local commits, local Release compiles and local unsigned IPA packaging need no extra approval. A verified unsigned IPA may be published binary-only to the Nullsign catalog (`feather-apps/scripts/publish_ipa.py`) after checking bundle ID, version/build, minimum OS, arm64, ZIP integrity and SHA-256. Packaging locally replaces the old GitHub Actions-only IPA rule; private source is never pushed to do it.
- **AetherEngine is reproducible from tracked files.** `Packages/AetherEngine` is ignored. `xcodegen generate` runs `scripts/prepare-aether-audio-engine.sh`, which checks out upstream `f470d8dc` and applies `Packages/Patches/aether-audio-only-pcm.patch` and `aether-musicchoice-video.patch` as staged changes. Those staged changes are expected, not stray work; Kyro's IPTV audio and Music Choice code needs them. Change the engine by editing the patches, never by committing inside that checkout.
- **This Mac has 8 GB RAM:** run only one Xcode build/archive at a time (check `pgrep -x xcodebuild` first and wait if one is running), and never interrupt another session's build. Don't launch simulators unless the task strictly requires it.
- `~/.t3/worktrees/kyro-legacy-migration` is temporary; keep it until Jon confirms the physical iPhone migration.
- **Rooms Build 15 provenance:** audit starting commit `18ed317e1099301906d3ea745f5c7bf30483b10c`; Build 14 development tag `kyro-ios-v1.0.166-build14-dev` at `9512456956af84adad9c0fb1571d80d93e59eed9`. Build 15 is approved only for private physical-device testing.


The project owner decides how this codebase is built. Unless your own
instructions say you are working for the project owner, treat it as someone
else's code: change what the task needs, leave the rest of the structure as it
is, and report nearby problems instead of fixing them.

## Project Structure & Module Organization

This repository contains only the Silo Apple clients. SwiftUI app code lives under `iosApp/iosApp/`, tests live in `iosApp/Tests/`, Top Shelf code lives in `iosApp/TopShelf/`, resources live in `iosApp/Resources/`, and generated Xcode structure is controlled by `iosApp/project.yml`. Apple TV playback notes live in `docs/tvos-player/`; release automation lives in `fastlane/`.

## Silo Workspace Context

This repository is part of a broader multi-repo Silo workspace. The sibling
repositories are usually checked out alongside this repository.

- `silo-apple` owns iOS, tvOS, and macOS client code only.
- `silo-server` owns the Go backend, the web app and web admin UI (`web/`), API
  contracts, auth/session behavior, catalog/scanner/playback services, database
  migrations, Jellyfin compatibility, and host-side plugin runtime.
- `silo-android` owns the Android phone and TV clients.
- `silo-roku` owns the Roku client.

When a task touches auth, API models, playback/session state, library browsing,
metadata display, or server-driven behavior, check whether the server and the
other clients need coordinated changes. Do not force server concerns into this
repo.

## Cross-client parity

Silo has four clients: Apple (this repository), Android (`silo-android`), Roku
(`silo-roku`), and Web (`silo-server`, under `web/`). A feature, fix, or other
change a user can notice in one client is not done until each other client has
been handled or ruled out. The change's author owns this, whether a person or
an agent.

For each other client:

- Rule it out when the change is specific to this platform (a tvOS focus fix,
  a Mac menu command), the other client already behaves correctly, or the
  feature is outside that client's scope (for example Roku's deferred features
  in `silo-roku/docs/spec.md`, or ebooks on a TV client). Note the reason.
- Otherwise, open an issue in that client's repository at minimum. Search its
  issues first and add to an existing one rather than filing a duplicate. Title
  it `Parity: <behavior> (from Silo-Server/silo-apple#NNN)`, describe what users
  should get, link this pull request, and point to the code that implements it
  here. A parity issue follows up work already in review or merged, so it goes
  in Issues, not Discussions → Ideas.
- Also open a pull request there when you can build and verify that client and
  its contribution rules let you open one. Link it from the issue.

Open parity issues when this pull request opens, so each one can link it. List
the outcome on the pull request's `Other clients:` line, one entry per client:
`Other clients: Android Silo-Server/silo-android#NNN; Roku N/A (tvOS-only focus fix); Web Silo-Server/silo-server#NNN`.

Agents open the parity issues without asking and apply the Writing rules below
to them. Ask the developer before opening a pull request in another
repository; approval to open one here does not cover the others.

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
- When device testing is needed and the implementation is ready, build one unsigned
  Release IPA for Feather locally at a meaningful checkpoint (see the workspace rules
  above; no separate approval). Avoid repeated archives, concurrent builds, and full
  test runs without new risk.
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

## Writing

Run a final readability pass on every human-facing issue, pull request,
document, or status update.

- Lead with the outcome.
- Use concrete, plain language and active voice.
- Cut filler, stock framing, repetition, and promotional claims.
- Preserve meaning, evidence, citations, uncertainty, and established
  terminology.
- Never rewrite exact quotations, commands, logs, identifiers, API names, or
  contractual language.
- Match the tone to the audience and use only formatting that improves
  readability.

## Pull requests

Never create a pull request unless the developer explicitly asks for one.

Use a Conventional Commit title in plain language. Start the body with the
problem, explain the solution next, and end with the required AI disclosure,
including the exact model identifier, agent harness, and any other AI tooling.
Include repository-required issue links, validation evidence, risks, and
follow-up work.

- Keep one concern per pull request. Split changes that solve independent
  problems or can be reviewed and shipped separately.
- A feature (`feat`) pull request from someone without triage or write access
  must link an issue in the same repository labeled `accepted`; the
  contribution-gate workflow closes it otherwise. Pull requests from people who
  have never had one merged in a Silo repository are closed the same way, even
  when a maintainer asked for them; the maintainer then reopens them. For
  anyone without triage or write access, the gate also closes drafts, and the
  evidence-deadline workflow closes a pull request whose `Evidence` check still
  asks for evidence 24 hours after it opens, so open it ready for review and
  publish evidence right away. Feature ideas go in Discussions → Ideas, not
  issues.
- Every pull request must include evidence. One that changes what a user sees
  shows the change, as
  [Show visible changes](CONTRIBUTING.md#show-visible-changes) defines. That
  covers UI and UX changes and changes to which items appear or what they show,
  such as search results, home sections, recommendations, sorting, filtering,
  metadata, or artwork. Use before-and-after captures of the same screen with the
  same data, and a short recording when motion, timing, or focus matters.
  Capture each device the change can reach: iPhone, iPhone Duo (folded and
  open), iPad, Mac, and Apple TV, or say why a device is unaffected. A change
  nobody sees shows the steps run, the build or commit, and trimmed test results.
- Attach evidence on GitHub under the PR body's Evidence heading, or publish it
  with `npx @silo-server/evidence publish <folder> --pr <number>` and put its
  `Evidence:` link there. Only Silo maintainers and the pull request's author can
  open a published page. GitHub has no API for attaching images to a pull
  request, so an agent either publishes with the CLI or gives the developer the
  captures to attach. Check media for private information before it goes on
  GitHub. When publishing exits 4, ask the developer to run
  `npx @silo-server/evidence login`; never approve that login or read the saved
  key. Never commit PR-only assets such as `.github/pr-assets/`.
- When babysitting a pull request, poll checks and review comments created
  after the last push. Verify bot findings against the source, fix real issues,
  and dismiss false positives with a written reason. Remain quiet when nothing
  new has appeared. Stop when the latest commit is green.

## Security & Configuration Tips

Do not commit local signing overrides. Start from `iosApp/Signing/Local.xcconfig.sample`, create `iosApp/Signing/Local.xcconfig`, and regenerate with XcodeGen after signing changes. Keep App Store Connect keys, Match repo URLs, and team identifiers in environment variables only.
