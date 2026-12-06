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

## Build 9 acceptance follow-ups

Jon's iPhone check of Build 9: 11 of 11 areas passed once Letterboxd was found
(2026-12-06). Build 9 is accepted on behavior; promotion to `kyro/ios`, a new
IPA and publication still wait for Jon's explicit go-ahead.

### Staged since Build 9

| Commit | Change | Evidence |
| --- | --- | --- |
| `06805b5d` | Watch keeps its Letterboxd chip until members exist | Letterboxd XCTest on the Mac |
| `d155ba1e` | Live TV channel search ranking | `run-channel-relevance-host-checks.sh`: 30 ranker + 9 SQLite checks |
| `488f9b87` | Letterboxd sidebar row under Watch while on; reviews open in place, spoilers still behind a reveal, "Continue Reading on Letterboxd" when the feed copy is cut short | Letterboxd 22 tests, Rooms 97, Build 164 200, Build 163 96, Build 162 114 |

Rooms Release compile (unsigned, sideload settings) succeeded with all three.

### Letterboxd

Build 9 compiles Letterboxd in and reaches it at **Settings → Account &
Connections → Letterboxd** (also found by typing "letterboxd" in the Settings
search). It is off on a fresh install. To use it:

1. Open Settings → Account & Connections → Letterboxd.
2. Turn on **Show Letterboxd**.
3. Under Members, paste one or more public Letterboxd usernames or profile URLs,
   then tap **Add Members**. Optionally save your own username.
4. Go back to Watch. On staging, a **Letterboxd** row also appears in the
   sidebar under Watch while Show Letterboxd is on. A **Letterboxd** chip appears in the row under the Watch
   header, a "Friends on Letterboxd" shelf appears in Watch, and movie pages
   show those members' ratings and reviews.

Prerequisites: a public Letterboxd profile for each member and network access
to letterboxd.com. No Letterboxd sign-in exists or is needed.

Defect: in Build 9 the Watch chip only appeared after Letterboxd was already on
with members, so Watch gave no way in and the page's own "Choose Members"
invitation could not be reached. Fixed on staging (`06805b5d`). The chip now
shows until members exist and opens the invitation. It disappears only when
members exist and the user turns Letterboxd off.

### Live TV channel search ranking

A search for "ESPN" listed about 100 ESPN+ event feeds first and could leave
ESPN and ESPN2 off the first page. There were two causes:

- iOS fetched the first 200 matches in provider order.
- The generic title ranking then put "ESPN+ 23" (prefix match) above
  "US: ESPN" (word match).

The fix adds `LiveTVChannelRelevance`, used by both the Live TV tab search and
the Search screen. Matching is unchanged; only the order changes. Order:

1. The network itself, after provider prefixes ("US:", "[UK]", "|US|") and
   quality labels are set aside.
2. Its linear family (ESPN2, ESPNU, ESPNews, ESPN Deportes).
3. Other channels with the name.
4. Event feeds, ordered by guide evidence: airing, then upcoming or unknown,
   then finished. A feed the guide has not loaded counts as unknown, never as
   inactive.
5. Category-only matches.

Favorites, picture quality and provider order break ties. An explicit "ESPN+"
query ranks the feeds first. Filters and provider selection apply before
ranking, every match stays reachable, and no stream is probed. Queries with
more than 10,000 matches keep provider order. Movie/TV (Meili) ranking and
Sports matching are not touched.

## After Build 10 (published, not yet physically accepted)

Build 10 (1.0.166 (10), sha256 `4244a387…80b8`) was published from `4e5e6191`
after Jon approved promotion. Its physical acceptance is pending, so the last
accepted baseline is still Build 9.

| Ref | Commit | Role |
| --- | --- | --- |
| `kyro/ios-accepted-build9` (branch) and tag `kyro-x-ios-v1.0.166-build9-released` | `b24f0fe9` | Accepted baseline. Do not move. |
| tag `kyro-x-ios-v1.0.166-build10-released` | `4e5e6191` | Exact source of the published Build 10 |
| `kyro/ios` | `4e5e6191` | Local only, never pushed; matches Build 10. No new commits until Build 10 is accepted. |
| `kyro/ios-staging-after-build10` | from `4e5e6191` | Where further work goes |

If Build 10 is rejected, Build 9 stays installable from its catalog row. The
source baseline is `kyro/ios-accepted-build9`. Moving `kyro/ios` back is a branch
rewind and needs Jon's explicit approval. Nothing is lost, since `4e5e6191`
stays on its tag and the staging branches.

### Staged after Build 10

| Change | Evidence |
| --- | --- |
| Live TV maps every AetherEngine error kind to a specific message. Six kinds (`storageExhausted`, `vodSourceFailed`, `hlsIngestFailed`, `hlsFormatUnsupported`, `sourceFabricatesRanges`, `audioTrackSwitchFailed`) used to show "Playback failed for an unknown reason". A full device now says to free storage instead of suggesting another channel. The catch-up URL fallback and the music audio-only fallback are unchanged. | `scripts/run-livetv-failure-host-checks.sh`: 44 checks, including one per engine kind read from the engine source. It fails on the old mapping. Live TV 165/166, Build 129, channel relevance and Rooms suites pass. Rooms Release compile succeeded. |
