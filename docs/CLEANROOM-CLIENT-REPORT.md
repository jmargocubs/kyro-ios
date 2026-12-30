# Kyro X Clean-Room Client Report (iOS worktree)

**Branch:** `grok/standalone-client-experiment`  
**Worktree:** `/Users/paolazanetti/.t3/worktrees/kyro-ios-grok-standalone`  
**Baseline:** `da1f519a` (snapshot of Jon’s 73 uncommitted kyro-ios changes)  
**Agent:** Grok (Jon experiment)  
**Date:** 2026-12-30  
**HEAD (Round 2 close):** `f78af124`

## Honesty frame (required)

Renaming and rebranding do **not** erase derivative-work history. Code copied
from Silo Apple remains Silo-derived under AGPL-3.0-or-later (+ App Store
exception). Attribution and license notices the license requires **must** be
retained. The only path to “not using Silo’s code” is a clean-room rewrite of
the derived parts from Silo API *behavior*. This report measures progress; it
does **not** claim the app is no longer substantially Silo-derived.

---

## Round 2 metrics (measured)

| Metric | Round 1 end (`45dd0665`) | Round 2 end (`f78af124`) |
| --- | ---: | ---: |
| Files calling `SiloAPI.shared` (literal) | 62 | **3** |
| Files referencing `MediaServerGate` | ~7 | **63** |
| Files using transitional `MediaServerGate.silo` | 0 | **58** |
| Swift files under `iosApp/iosApp` mentioning `Silo` | ~870 | **303** |
| `Silo` line hits in those Swift files | ~3516 | **1312** |
| `Color.silo*` / `SiloTheme` chrome leftovers | many | **0** (incl. `siloRatingStar` → `kyroRatingStar`) |
| Files using `Color.kyro*` / `KyroLayout` / `KyroPageBackdrop` | 0 | **254** |
| XcodeGen project / schemes | `Silo.xcodeproj` / Silo | **`Kyro.xcodeproj` / Kyro, KyroTV, KyroMac** |
| `PRODUCT_MODULE_NAME` | Silo / SiloTV | **Kyro / KyroTV** |

### Call-site migration (honest)

- **Literal `SiloAPI.shared` file count:** 62 → **3** (~**95%** of files no longer mention it). Remaining: `SiloAPI.swift`, `SiloAI.swift`, `MediaServerClient.swift` (comment).
- **How UI reaches Silo today:** ~**58** files call `MediaServerGate.silo` (transitional accessor → `SiloAPI.shared`). Gate routing is real; full clean-room DTO migration is **not** done.
- Expanded `MediaServerClient` / `SiloMediaServerAdapter` cover the operations UI needs; Silo-only capabilities stay on `MediaServerCapabilities.silo`.
- Jon’s `Kyro/` tree (Rooms, Sports, Radio, Podcasts, Widgets, …) preserved. Rooms keeps its own `KyroPrimaryButtonStyle` / `KyroSecondaryButtonStyle`; app chrome uses `ChromePrimaryButtonStyle`.

### Classification

| Class | Examples | Status |
| --- | --- | --- |
| license/attribution | LICENSE, TRADEMARK, OSS acknowledgements | Keep |
| server-name-in-UI | Discovery fallback `"Silo"`, shelf badge via `MediaServerKind.silo` | Keep when truthful |
| adapter-internal | `SiloAPI`, `APIv2*`, Bonjour `_silo._*` | Quarantine / rewrite |
| referential wordmark | `SiloWordmarkView` | Keep |
| leftover-to-fix | Module names, chrome tokens, `SiloApp` alias | **Fixed this round** |

---

## What is now Kyro-owned

### Identity

- `AppBrand`: `Kyro` / `Kyro X`; Kyro wordmarks
- Client names `Kyro iPhone` / `Kyro iPad` / …
- `KyroApp` `@main`; unused `SiloApp` typealias removed
- `KyroURLScheme` (`kyro` / Rooms `kyrorooms`); legacy `silo` accepted on read
- Dual-read `KyroKeychainAccessGroup` / `KyroBuildChannel` / `KyroSourceURL` / `KyroAppGroup`
- Bundle IDs **unchanged** for install continuity

### Module / target rename

- `name: Kyro`; targets `Kyro`, `KyroTV`, `KyroMac`, `KyroNotificationService`, `KyroDownloadsActivity`, `KyroTVTopShelf`, `KyroWidgets`, `KyroTests`, `KyroTVTests`
- Schemes regenerated under `Kyro.xcodeproj`
- `@testable import Kyro` (410 test files); tvOS test bundle `-module-alias Kyro=KyroTV`
- Signing: `Kyro*.xcconfig` (entitlement filenames may still say `Silo*`)

### Theme / tokens

- Chrome colors/fonts/layout/backdrop renamed to Kyro*
- `siloRatingStar` → `kyroRatingStar`
- `KyroMaterialGlass.swift` (avoids collision with LiveTVNavigation `KyroGlass.swift`)
- `ChromePrimaryButtonStyle` for app chrome vs Rooms `KyroPrimaryButtonStyle`

### Clean-room core + multi-server

- `iosApp/iosApp/MediaServer/*`
- `iosApp/iosApp/SiloAdapter/*`
- `ServerEntry.serverKind`, setup picker, unsupported fail-closed
- Settings/ContentView wired through `MediaServerGate`

---

## Remains Silo-derived — rewrite order

1. `Networking/APIv2/**` + `SiloAPI*` → behavior-based clean-room inside adapter  
2. Retire `MediaServerGate.silo`; map UI off Silo DTOs onto `KyroMediaItem`  
3. Auth / `TokenStore` / `HTTPClient` Silo quirks  
4. Playback + Live TV Silo contracts  
5. `SiloControl*` / Bonjour  
6. Optional: notification names / `siloState` cosmetic renames  

Effort: APIv2+SiloAPI alone is the bulk of the derived surface (hundreds of files).

---

## Build evidence (Round 2)

| Check | Result |
| --- | --- |
| `cd iosApp && xcodegen generate` | **OK** — `Kyro.xcodeproj` |
| Unsigned iOS after theme | **PASS** — scheme was still `Silo` pre-module-rename |
| Unsigned iOS after module rename | **PASS** — `xcodebuild -project Kyro.xcodeproj -scheme Kyro -destination 'generic/platform=iOS' -jobs 2 CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES build` → `** BUILD SUCCEEDED **` (logs `/tmp/kyro-ios-r2-module-build.log`, `/tmp/kyro-ios-r2-final-build.log`; product `Kyro.app`, module `Kyro`) |
| Fallout fixed | `KyroMaterialGlass` filename collision; `KyroURLScheme` enum; `ChromePrimaryButtonStyle`; CreateProfileView |
| Simulator / IPA / push | **Not run / not done** |

---

## Round 2 commits (this worktree)

```
f78af124 chore: force-track Package.resolved under Kyro.xcodeproj
a1af5379 feat: rename XcodeGen targets/modules Silo/SiloTV to Kyro/KyroTV
8774f74d fix: use ChromePrimaryButtonStyle in CreateProfileView
2a071b75 fix: resolve theme rename fallout (URL scheme enum, button style clash)
a3b8a708 fix: rename DesignSystem glass file to KyroMaterialGlass to avoid collision
daf17ac1 feat: rename Kyro chrome design tokens and types off Silo names
4c194c72 fix: compute season display name in SiloDomainMapping without downloadDisplayName
fdf63dfe feat: expand MediaServerGate and migrate UI off SiloAPI.shared
```
