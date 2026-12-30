# Kyro X Clean-Room Client Report (iOS worktree)

**Branch:** `grok/standalone-client-experiment`  
**Worktree:** `/Users/paolazanetti/.t3/worktrees/kyro-ios-grok-standalone`  
**Baseline:** `da1f519a` (snapshot of Jon’s 73 uncommitted kyro-ios changes)  
**Agent:** Grok (Jon experiment)  
**Date:** 2026-12-30  

## Honesty frame (required)

Renaming and rebranding do **not** erase derivative-work history. Code copied
from Silo Apple remains Silo-derived under AGPL-3.0-or-later (+ App Store
exception). Attribution and license notices the license requires **must** be
retained. The only path to “not using Silo’s code” is a clean-room rewrite of
the derived parts from Silo API *behavior*. This report measures progress; it
does **not** claim the app is no longer substantially Silo-derived.

---

## Baseline → after

| Metric | Baseline (`da1f519a`) | After `c05031ba` |
| --- | ---: | ---: |
| Swift files mentioning `Silo` | 864 | 870 |
| `Silo` mentions in `*.swift` lines | 3486 | 3516 |
| All files mentioning `Silo` | 1013 | ~1013+ |
| All `Silo` line hits | 6753 | (docs/adapter add some) |
| Files calling `SiloAPI.shared` | 61 | 62 |
| Files on MediaServerGate/session/adapter | 0 | **7** |
| App-chrome `SiloWordmarkView` / `SiloMark` | several | **2** (type + docs) |

Counts rose slightly from intentional SiloAdapter quarantine naming. Identity
chrome and clientName leftovers were cut.

### Classification

| Class | Examples | Status |
| --- | --- | --- |
| license/attribution | LICENSE, TRADEMARK, OSS acknowledgements | Keep |
| server-name-in-UI | Discovery fallback `"Silo"`, shelf badge via `MediaServerKind.silo` | Keep when truthful |
| adapter-internal | `SiloAPI`, `APIv2*`, Bonjour `_silo._*` | Quarantine / rewrite |
| leftover-to-fix | AppBrand `"Silo"`, Silo wordmarks as app chrome | **Fixed this pass** |

---

## What is now Kyro-owned

### Identity

- `AppBrand`: `Kyro` / `Kyro X`; wordmarks Kyro-owned on iOS/tvOS/macOS
- `SiloWordmarkView` referential-only
- Client names `Kyro iPhone` / `Kyro iPad` / …
- `KyroApp` `@main` + `typealias SiloApp`
- Dual-read `KyroKeychainAccessGroup` / `KyroBuildChannel` / `KyroSourceURL` / `KyroAppGroup`
- `PRODUCT_NAME` Kyro/KyroTV + `PRODUCT_MODULE_NAME` Silo/SiloTV
- Bundle IDs **unchanged** (`com.cubbiestream.kyro.rooms` etc.) for install continuity

### Clean-room core + multi-server

Same layout as tvOS experiment:

- `iosApp/iosApp/MediaServer/*`
- `iosApp/iosApp/SiloAdapter/*` (origin/license header)
- `ServerEntry.serverKind`, setup picker, unsupported fail-closed
- Settings/ContentView wired through `MediaServerGate`

### Call-site migration

~**7 / 62** files on the new seam (~**11%**). Remaining Home/Browse/Player/LiveTV/Downloads/Rooms still use `SiloAPI` directly by design until rewritten.

Jon’s Kyro feature tree (`Kyro/`: Rooms, Sports, Radio, Podcasts, Widgets, …) preserved.

---

## Remains Silo-derived — rewrite order

1. `Networking/APIv2/**` + `SiloAPI*` → behavior-based clean-room inside adapter  
2. Auth / `TokenStore` / `HTTPClient` Silo quirks  
3. Playback + Live TV Silo contracts  
4. `SiloControl*` / Bonjour  
5. Replace UI DTO dependence (`BrowseItem`, …) with `KyroMediaItem`  
6. Theme token rename  
7. Target/module rename + CI  

Effort: APIv2+SiloAPI alone is the bulk of the derived surface (hundreds of files); treat as multi-week clean-room project, not a rename.

---

## Build evidence

| Check | Result |
| --- | --- |
| `cd iosApp && xcodegen generate` | **OK** |
| Unsigned compile | **PASS** — `xcodebuild -scheme Silo -destination 'generic/platform=iOS' -jobs 2 CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES build` → `** BUILD SUCCEEDED **`; product `Kyro.app` (module still `Silo`) |
| Simulator / IPA / push | **Not run / not done** |

---

## Decisions for Jon

Same as tvOS report, plus: keep Rooms display marketing as **Kyro X** while short chrome says **Kyro**?

## Commits

```
c05031ba fix: stamp serverKind on connect and dual-read KyroSourceURL
c542b59c feat: Kyro identity, MediaServer core, SiloAdapter, multi-server seam
da1f519a Snapshot Jon uncommitted kyro-ios changes as experiment baseline
```
