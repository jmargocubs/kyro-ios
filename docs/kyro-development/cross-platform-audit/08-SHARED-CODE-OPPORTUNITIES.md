# 08 · Shared-code opportunity report

## 1. What the snapshots show

Across `iosApp/iosApp` at the two audited commits:

| Measure | Value |
|---|---|
| iOS Swift files | ~1,117 |
| tvOS Swift files | ~943 |
| Byte-identical paths | 274 |
| Same path, drifted content | 599 |
| iOS-only paths | 244 |
| tvOS-only paths | 70 |

By area (iOS / tvOS identical / drifted / iOS-only / tvOS-only):

| Area | Same | Drifted | iOS-only | tvOS-only |
|---|---|---|---|---|
| Networking | 51 | 53 | 20 | 0 |
| Shared | 32 | 21 | 6 | 1 |
| Screens | 75 | 246 | 51 | 1 |
| LiveTV | 22 | 27 | 12 | 3 |
| Kyro | 28 | 60 | 101 | 2 |
| tvOS folder | 8 | 57 | 10 | 59 |
| Tests | — | — | 471 total | 363 total |

**Caveat:** these are branch snapshots with independent histories. A drift is
not automatically waste; some is required by the platform. The point is that
there is **no declared boundary** saying which of these *should* be identical.

## 2. Strongly shared already (safe to protect)

These are byte-identical and should stay so, enforced by a check:

- `Shared/AetherAudioSessionOwnership.swift`
- `Shared/ArtworkURL.swift`
- `Shared/MediaLogRedactor.swift`
- `Screens/Player/PlaybackV2SessionAuthority.swift`
- `LiveTV/EPG/XMLTVTimestamp.swift`
- `Kyro/Sports/KyroSportsFeedScroll.swift`
- `Kyro/Sports/KyroSportsPregameViews.swift`
- `PrivacyInfo.xcprivacy`

Many player and subtitle files are shared at the same path. The player layer is
the best existing example of healthy sharing.

## 3. Declared-shared candidates (near-identical / same concept)

| Candidate | Current state | Recommendation | Complexity | Risk | Test coverage |
|---|---|---|---|---|---|
| `Networking/SiloAPI.swift` | Drifted (809 vs 672 lines) | Declare shared; reconcile platform branches behind small adapters | M | High | APIv2 contract tests exist |
| `Networking/HTTPClient.swift` | Drifted (3079 vs 2986) | Share transport; keep platform auth hooks | L | High | Broad |
| `Networking/Models.swift` | Drifted (1879 vs 1513) | Share wire models; generated/contract-tested | M | High | APIv2 fixture tests |
| `Networking/TokenStore.swift` | Drifted (1852 vs 1683) | Share keychain semantics, per-platform storage | M | High | Auth tests |
| `LiveTV/LiveTVModels.swift` | Drifted (2554 vs 1910) | Share provider models/parsers; per-platform services | L | High | EPG/provider tests |
| `LiveTV/EPG/*` | 11 identical, 5 drifted | Share parsers/timestamps; keep UI | M | Medium | EPG cache docs + tests |
| `Screens/Search/*` | 1 identical, 4 drifted | Share coordinator/ranking; keep views | M | Medium | Search tests |
| `Kyro/Sports/KyroSportsStreamMatcher.swift` | Drifted (63.5 KB vs 66.2 KB) | Share matcher core; isolate platform scoring | M | Medium | tvOS host fixtures |
| `Kyro/Sports/Matching/KyroSportsBroadcastRanking.swift` | **iOS only** | Add to tvOS; file header already says shared | S | Low | iOS host checks |
| `Pairing/LiveTV/*` | Shared core, some drift | Keep shared crypto/models | S | Medium | `LiveTVPairingTests` |
| `Shared/ProfileLaunch*`, `KyroLifecycleJournal` | Drifted | Share policy where identical in intent | M | Medium | Some tests |
| `Downloads/*` | 5 identical, 29 drifted | Share manifest/queue; keep platform I/O | L | Medium | Download tests |

## 4. Do not share (platform-specific by design)

- **Playback engines and pins.** Different revisions and patches.
- **Shells:** Rooms vs Marquee.
- **Player controls:** touch vs Siri Remote.
- **PiP/AirPlay** (iOS) and **focus/focus-watchdog** (tvOS).
- **Platform surfaces:** Widgets vs Top Shelf.
- **Radio presentation:** iOS shelves/turntable/equalizer vs Marquee Lounge.
- **Background audio** (iOS) vs none (tvOS).
- **Podcasts** (iOS) while deferred on tvOS.
- **TV transport relay** (tvOS).

## 5. Evaluation of the biggest opportunity

**Declared shared networking core.** This is the single largest maintenance
saving and the single largest regression risk. It is worth doing, but
incrementally:

1. Inventory which files are truly platform-neutral.
2. Add a CI/host check that fails if a declared-shared file differs.
3. Reconcile one file at a time behind the existing tests.
4. Never touch the protected playback files as part of it.

Expected saving: fewer double fixes when the server contract changes. Risk: a
subtle auth or decoding change breaking one platform. Mitigation: APIv2
contract tests and a per-file rollout.

## 6. Evaluation of the smallest high-value opportunity

**Sports broadcast ranking.** The iOS file is 29 KB, has host checks, and its
own header instructs "keep this file identical on both". Adding it to tvOS and
wiring it into the existing matcher selection is a small, low-risk port that
removes a real behavioural difference.

## 7. What not to do

- Do not create a shared framework/target as a first step.
- Do not merge the player or the shells "for cleanliness".
- Do not move code that depends on a platform-only API into `Shared` behind
  `#if` walls unless the boundary is genuinely stable.
- Do not unify test infrastructure wholesale; the test-only files are largely
  platform-specific (471 vs 363, mostly different names).

## 8. Recommended enforcement

Add a short manifest (e.g. `docs/kyro-development/cross-platform-audit/shared-files.txt`)
listing paths that must be byte-identical, and a host script that compares the
two checkouts and fails on drift. This converts "we think it's shared" into
"we know it's shared".
