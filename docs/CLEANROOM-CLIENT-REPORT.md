# Kyro X Clean-Room Client Report (iOS worktree)

**Branch:** `grok/standalone-client-experiment`  
**Worktree:** `/Users/paolazanetti/.t3/worktrees/kyro-ios-grok-standalone`  
**Baseline:** `da1f519a` (snapshot of Jon’s uncommitted kyro-ios changes)  
**Agent:** Grok (Jon experiment)  
**Date:** 2026-12-30  
**Steering:** Jon 2026-12-30 — renames are cosmetic and do **not** count as progress; goal is clean-room ownership of app code.

## Honesty frame (required)

Renaming and rebranding do **not** erase derivative-work history. Code copied
from Silo Apple remains Silo-derived under AGPL-3.0-or-later (+ App Store
exception). Attribution and license notices the license requires **must** be
retained. The only path to “not using Silo’s code” is a clean-room rewrite of
the derived parts from Silo API *behavior* / public OpenAPI. This report
measures progress; it does **not** claim the app is no longer substantially
Silo-derived.

---

## Round 3 — derived inventory + first clean-room networking slice

### Inventory (measured on working tree / post-commit HEAD)

Classification (conservative):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` OpenAPI client |
| `silo_derived` | Present at `23faab33` (Initial Silo migration) **or** under classic Silo Apple trees (`Networking/`, `Screens/`, `LiveTV/`, …) |
| third_party | Not counted in `iosApp/iosApp` Swift totals (Packages/) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1137** |
| Total lines | **378,341** |
| **silo_derived** | **931 files / 301,494 lines (79.7%)** |
| **jon_original** | **206 files / 76,847 lines (20.3%)** |
| Round 3 HEAD | `87d2a9ff` |
| `Networking/` still Silo-derived | **124 files / 33,236 lines** (incl. APIv2 50 / 9,748) |
| Jon `Kyro/` tree | **195 files / 74,883 lines** (untouched behavior) |
| Files with `MediaServerGate.silo` | **58** (UI still on legacy facade) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to all `silo_derived` code (~80% of app Swift lines). Round 3 does **not** make
the app “license-free” or “not a fork.”

Round 2 renames (module/theme tokens) did **not** reduce `silo_derived` line
counts. They are recorded historically below and are not progress toward the goal.

### Clean-room slice landed

`SiloMediaServerAdapter` catalog/session methods now use a Kyro-authored
OpenAPI client instead of `SiloAPI` / `APIv2Client`:

| New / rewritten | Role |
| --- | --- |
| `SiloAdapter/SiloWireModels.swift` | Decoder shapes for published `/api/v2` JSON fields |
| `SiloAdapter/SiloWireHTTP.swift` | Minimal URLSession helper (not `HTTPClient`) |
| `SiloAdapter/SiloCatalogTransport.swift` | Routes: account/me, user/libraries, home/sections, catalog/items, catalog/query, favorites, watchlist, series seasons/episodes, recommendations/similar, watch, home dismissals |
| `SiloAdapter/SiloDomainMapping.swift` | Wire → `KyroMedia*` only (legacy BrowseItem mappers removed) |
| `SiloAdapter/SiloMediaServerAdapter.swift` | `MediaServerClient` → transport |

Contract source: Silo-Server `contracts/api/v2/openapi.json` (public). Credentials
still read from `TokenStore` (shared persistence). Transitional UI continues via
`MediaServerGate.silo` → `SiloAPI` for Live TV, player, settings, etc.

**Honest remainder:** `Networking/APIv2/**` + `SiloAPI*` remain on disk and are
still executed by ~58 UI call sites. Derived % barely moves until those call
sites migrate and dead Silo Apple networking is deleted.

### Build evidence (Round 3)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — `xcodebuild -project Kyro.xcodeproj -scheme Kyro -destination 'generic/platform=iOS' -jobs 2 CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES build` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r3-catalog-build2.log`) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate high-traffic UI off `MediaServerGate.silo` onto `MediaServerGate` /
   `KyroMediaItem` (home, libraries, search, detail) so legacy catalog paths go cold.
2. Delete or stub cold `SiloAPI` catalog methods once unused; shrink `APIv2*` surface.
3. Clean-room auth / login / token refresh transport (still `TokenStore` + `HTTPClient`).
4. Playback prepare / progress (`/api/v2/playback/*`, `/api/v2/watch/*` expansion).
5. Live TV contracts behind capability flags.
6. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Historical — Round 2 (cosmetic; not progress toward ownership)

Round 2 reduced `SiloAPI.shared` literal call sites (62 → 3) by routing through
`MediaServerGate.silo`, renamed modules/tokens to Kyro, and expanded the
`MediaServerClient` seam. Those steps improve structure but **do not** replace
Silo-derived expression. Measured Silo-derived line share remained ~80%.
