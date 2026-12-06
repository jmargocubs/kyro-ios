# Staging after Kyro X Build 9

Branch `kyro/ios-staging-after-build9` holds local work that follows the
released Build 9. Nothing here is merged, pushed or published until Jon
accepts Build 9 on the iPhone and approves the next step.

## Frozen baseline

| Item | Value |
| --- | --- |
| Released source | `b24f0fe9` (`kyro/ios`, local tag `kyro-x-ios-v1.0.166-build9-released`) |
| Release | jmargocubs/feather-apps `kyro-x-ios-v1.0.166-build9` (prerelease) |
| IPA | `com.cubbiestream.kyro.rooms`, 1.0.166 (9), arm64, iOS 18.0, 49,958,093 bytes |
| IPA SHA-256 | `6fb2711c799800f813da14f461ed69e721bb0f3be48a1d5466d716c42ed50a9b` |
| Catalog | `source.json` lists "Kyro X — Build 9"; Legacy Migration Build 167 unchanged |
| Local evidence | `artifacts-build9.LoW4Z2/` (release script, provenance, catalog before/after, verified download) |

The local Build 167 IPA in `artifacts/ipa-build167/` uses the legacy bundle ID
and must never be published.

## Rules for this branch

- Commit only here. Do not commit to `kyro/ios`, merge, rebase, push, publish
  or replace Build 9 until Jon accepts Build 9.
- No simulator, device or production changes.
- The next release, once approved, is Rooms Build 10 through the Build 9
  release script, with its build number, commit, previous-app path, catalog
  guard and notes updated.

## Rollback

The released baseline is untouched, so rollback needs no history rewrite:

1. `git switch kyro/ios` (still at `b24f0fe9`) or check out the tag above.
2. To discard staging work, leave the branch unmerged. Delete it only on Jon's
   instruction.
3. The catalog rollback for a future Build 10 is the `catalog-before.json`
   saved by that release's script. Build 9 itself needs no catalog change.

## Roadmap items checked on this branch

| Audit item | Result |
| --- | --- |
| P1: `PlayerViewModel` engine start calls `fatalError` | Not reachable on iOS. The `fatalError` convenience init is `#if !os(iOS)`, and both of its `PlayerView` call sites sit in `#if !os(iOS)` blocks. iOS uses the throwing init and recovers through `078f2ad9`, covered by `scripts/run-player-startup-host-checks.sh`. tvOS and macOS are out of this branch's scope. |
| P2: host checks blocked by the module-cache sandbox | Resolved. The full sweep ran at `b24f0fe9`: 29 pass, 11 behavior-pass, 7 fail (frozen historical diffs for 132/135/136/138/141 and the Nov 29 iHeart snapshot for 158/159). |
| P3: `try!` regex in `KyroRadioTurntable.swift` | That `try!` no longer exists. The remaining `try!` regexes are constant patterns in diagnostics and auth-path code, exercised by `DiagnosticsPathTemplateTests`, `MediaLogRedactorTests` and related XCTests. No change. |
| P2: Rooms keeps Watch/Listen mounted (memory) | Needs device traces. Deferred to the owner-approved device run. |
