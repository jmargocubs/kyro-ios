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

## Round 27 — Pairing / DeviceLoginPoller + account-identity + changePassword → Kyro

### Inventory (measured at HEAD `ba7d4aa3`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1134** (unchanged vs Round 26) |
| Total lines | **383,620** |
| **silo_derived** | **927 files / 300,848 lines (78.4%)** |
| **jon_original** | **207 files / 82,772 lines (21.6%)** |
| Round 27 HEAD | `0815be77` (code `ba7d4aa3` + docs) |
| `Networking/` still Silo-derived | **120 files / 31,953 lines** (`TokenStore` / `HTTPClient` kept; wire device DTOs kept for decode) |
| Files with `MediaServerGate.silo` | **25** |
| Literal `MediaServerGate.silo.` call sites | **64** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| Pairing / DeviceLoginPoller / remote handoff poll surface | **`KyroDevicePoll` / `KyroDeviceLoginCapability`** |
| Account identities / link / disconnect / password change | **`MediaServerGate` + Kyro types** |
| `APIv2DevicePoll` / `APIv2DeviceCapability` app screen refs | **0** (decode-only in `PairingDeviceAPI` + adapter/wire) |
| `APIv2AccountIdentity` / `APIv2PasswordCapability` app refs | **0** (wire DTO + `SiloDomainMapping` / tests only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~78.4% of app Swift lines. Round 27 does **not** claim license-free or “not a
fork.” Path-based derived % moved slightly (21.5% → 21.6% jon_original) from
expanded clean-room `KyroAuthModels` / gate / adapter; `TokenStore` /
`HTTPClient` / Pairing transport / AuthService paths remain classified
`silo_derived`. Branding (**Kyro X**) is **not** counted as clean-room
ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroAccountIdentity` / `KyroAccountIdentities` / `KyroExternalSignInCapabilities` / `KyroIdentityLinkTicket` / `KyroPasswordCapability`; `KyroDevicePoll.validated()` |
| Gate / client / adapter | Identities list/link/disconnect, identity link ticket/complete, password capability / changePassword, authProviders / oauthCapabilities → Kyro; wire map once in `SiloDomainMapping` |
| Pairing / poller | `PairingDeviceAuthorizing` / `DeviceLoginPoller` / Receiver / `RemotePlaybackIdentityManager` speak Kyro poll + capability; wire decoded only inside `PairingDeviceAPI` |
| AccountSignIn | Model/View speak `KyroAccountIdentity`; `Operations.live` → `MediaServerGate` (no `APIv2Client` in `live()`) |
| ExternalSignIn / AuthService | Link ticket + complete + password change via gate; `PasswordRequirements` takes `KyroPasswordCapability` |
| Left transitional | `TokenStore` + `HTTPClient` (~5k lines); `PairingDeviceAPI` still decodes wire then maps; `DeviceLoginStartResponse` / `DeviceLookupResponse` presentation DTOs; `DeviceLoginStatus` kept for wire contract tests; Skyline `SectionItem(kyro:)` (tvOS lane) |

**Note on rewrite order:** Round 27 finished rewrite-order **#2** Pairing /
DeviceLoginPoller / account-identity / changePassword. Next: rewrite or
replace `TokenStore` + `HTTPClient` (largest remaining auth-transport slice);
optional Skyline Kyro tap (tvOS lane); delete cold wire `CatalogListPage` /
unused `APIv2Catalog*` when transport+tests allow. Then playback #3, Live TV
#4, `SiloControl*` #5.

### Build evidence (Round 27)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac free disk ~9 GiB (<12 GiB fallback floor) |
| Push / cloud build | **Pushed** tip `0815be77` to `grok/standalone-client-experiment`. Actions run `52897038473` (Round 27) pending/queued; prior Round 26 tip run `52896053035` was still in progress at push time — check `52897038473` for compile errors next round |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Rewrite or replace `TokenStore` + `HTTPClient` (~5k lines; still
   Silo-derived transport for every authenticated call).
2. Optional shared Skyline Kyro tap (tvOS lane); delete cold wire
   `CatalogListPage` / unused `APIv2Catalog*` when transport+tests allow;
   shrink `DeviceLoginStartResponse` / lookup presentation when Pairing can
   speak `KyroDeviceLoginStart` end-to-end.
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 26 — Auth discovery + account/me + OAuth complete → Kyro

### Inventory (measured at HEAD `20686b7e`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1134** (unchanged vs Round 25) |
| Total lines | **383,079** |
| **silo_derived** | **927 files / 300,790 lines (78.5%)** |
| **jon_original** | **207 files / 82,289 lines (21.5%)** |
| Round 26 HEAD | `cb3e6cf7` (code `20686b7e` + docs) |
| `Networking/` still Silo-derived | **120 files / 31,953 lines** (deleted wire `SignInOptions` / `SignInDiscovery`; `TokenStore` / `HTTPClient` kept) |
| Files with `MediaServerGate.silo` | **27** |
| Literal `MediaServerGate.silo.` call sites | **66** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| AuthService sign-in options / password reset / account me / OAuth | **`MediaServerGate` + Kyro types** |
| `APIv2AuthProvider` outside adapter+wire | **0** (wire DTO + `SiloDomainMapping` only) |
| `SignInOptions` / `SignInDiscovery` app references | **0** (deleted; replaced by `KyroSignInOptions` / `KyroSignInDiscovery`) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~78.5% of app Swift lines. Round 26 does **not** claim license-free or “not a
fork.” Path-based derived % moved slightly (21.4% → 21.5% jon_original) from
expanded clean-room `KyroAuthModels` and deleted wire presentation types;
`AuthService` / login screens / `TokenStore` / `HTTPClient` paths remain
classified `silo_derived`. Branding (**Kyro X**) is **not** counted as
clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroAuthProvider` / `KyroAuthProviderNetworkIdentity` / `KyroOAuthCapabilities` / `KyroSignInOptions` / `KyroSignInDiscovery` / `KyroAccount` from `/api/v2/auth/providers`, oauth capabilities, `/api/v2/account/me` + fixtures |
| Gate / client / adapter | `signInOptions` / `passwordResetAvailable` / `requestPasswordReset` / `completeOAuthLogin` / `accountMe` → Kyro; wire map once in `SiloDomainMapping` |
| Deleted | Wire presentation `SignInOptions` + `SignInDiscovery` and `APIv2Client.signInOptions` (discovery rebuilt in adapter) |
| AuthService | Discovery, password-reset, `currentAccount` → Kyro; network identity takes `KyroAuthProvider` |
| Login / ExternalSignIn / NetworkSignIn / TV presentation / Marquee / Account connect | Speak `KyroAuthProvider` / `KyroSignInOptions` |
| OAuth complete | `ExternalSignInService` installs `KyroLoginTokens` via gate |
| Restored session / Onboarding / Diagnostics | Account probe via `MediaServerGate.accountMe` |
| Left transitional | `TokenStore` + `HTTPClient` (~5k lines); Pairing / DeviceLoginPoller / tvOS remote handoff still on wire `APIv2Device*`; account-identity link/list still wire `APIv2AccountIdentity*`; AuthService still uses `APIv2Client` for password-change capability / changePassword; Skyline `SectionItem(kyro:)` (tvOS lane) |

**Note on rewrite order:** Round 26 finished rewrite-order **#2** discovery /
password-reset / account-me / OAuth-complete. Next: rewrite or replace
`TokenStore` + `HTTPClient`; Pairing / DeviceLoginPoller off wire when iOS
path allows; optional account-identity linking → Kyro. Optional Skyline Kyro
tap remains tvOS lane. Then playback #3, Live TV #4, `SiloControl*` #5.

### Build evidence (Round 26)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac free disk ~11 GiB (<12 GiB fallback floor) |
| Push / cloud build | **Pushed** tip `cb3e6cf7` to `grok/standalone-client-experiment`. Round 25 Actions run `52895263486` was still in progress at write time — check that run and the Round 26 Actions run for compile errors next round |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Rewrite or replace `TokenStore` + `HTTPClient`; Pairing /
   DeviceLoginPoller off wire when safe on iOS; optional account-identity
   linking → Kyro.
2. Optional shared Skyline Kyro tap (tvOS lane); delete cold wire
   `CatalogListPage` / unused `APIv2Catalog*` when transport+tests allow.
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 25 — Start clean-room auth (login / device-login → Kyro)

### Inventory (measured at HEAD `d3d71021`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1134** (+1 `KyroAuthModels.swift`) |
| Total lines | **382,885** |
| **silo_derived** | **927 files / 300,942 lines (78.6%)** |
| **jon_original** | **207 files / 81,943 lines (21.4%)** |
| Round 25 HEAD | `c5b2e290` (code `d3d71021` + docs) |
| `Networking/` still Silo-derived | **120 files / 32,126 lines** (wire auth DTOs / `TokenStore` / `HTTPClient` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **67** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| AuthService password / network / device login | **`MediaServerGate` + Kyro types** (no direct `APIv2Client` login) |
| `APIv2LoginTokens` / `APIv2DevicePoll` / `APIv2DeviceCapability` outside adapter+wire | **Pairing + DeviceLoginPoller + tvOS remote handoff only** |
| `SectionItem(kyro:)` app call sites | **2 files** — tvOS Skyline + For You marquee prewarm (tvOS) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 25 does **not** claim license-free or “not a
fork.” Path-based derived % moved slightly (21.3% → 21.4% jon_original) because
`KyroAuthModels` is clean-room; `AuthService` / `QRLoginViewModel` /
`TokenStore` / `HTTPClient` paths remain classified `silo_derived`. Branding
(**Kyro X**) is **not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroLoginAccount` / `KyroLoginTokens` / `KyroDeviceLoginStart` / `KyroDevicePoll` / `KyroDeviceLoginStatus` / `KyroDeviceLoginCapability` from `/api/v2/auth/*` behavior + fixtures |
| Gate / client / adapter | `passwordLogin` / `networkIdentityLogin` / `startDeviceLogin` / `pollDeviceLogin` / `deviceLoginCapability` → Kyro; wire map once in `SiloDomainMapping` |
| AuthService | Password, network-identity, and device login install via Kyro tokens (deleted direct `APIv2Client.login` / device-login returns) |
| QRLoginViewModel | Session + capability + poll speak Kyro; nearby approval maps to transitional `DeviceLoginStartResponse` for Pairing |
| Pairing | Kyro `withdraw(… capability: KyroDeviceLoginCapability?)` overload |
| Left transitional | `TokenStore` + `HTTPClient` (~5k lines) still Silo-derived transport; Pairing / DeviceLoginPoller / tvOS remote handoff still on wire `APIv2Device*`; AuthService still uses `APIv2Client` for sign-in options / password reset / `currentUser`; Skyline `SectionItem(kyro:)` (tvOS lane) |

**Note on rewrite order:** Round 25 **started** rewrite-order **#2** (auth
login / device-login surface). Next: continue auth — sign-in options /
password reset / `currentUser` → Kyro; rewrite or replace `TokenStore` +
`HTTPClient`; move Pairing poller off wire when iOS path allows. Optional
Skyline Kyro tap remains tvOS lane. Cold `CatalogListPage` /
`APIv2Client.catalog*` stay until tests / collections leave them. Then
playback #3, Live TV #4, `SiloControl*` #5.

### Build evidence (Round 25)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac free disk ~10 GiB (<12 GiB fallback floor) |
| Push / cloud build | **Pushed** tip `c5b2e290` to `grok/standalone-client-experiment`. Prior Round 24 Actions run `52894700492` was queued/building at write time; earlier KyroTV `AppBrand` failure fixed in `eefa2080` — check the Round 25 Actions run for compile errors next round |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Continue clean-room auth: sign-in options / password reset / account me →
   Kyro; rewrite or replace `TokenStore` + `HTTPClient`; Pairing /
   DeviceLoginPoller off wire when safe on iOS.
2. Optional shared Skyline Kyro tap (tvOS lane); delete cold wire
   `CatalogListPage` / unused `APIv2Catalog*` when transport+tests allow.
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 24 — iOS detail routes / EpisodeThumbCard → Kyro (delete SectionItem wraps)

### Inventory (measured at HEAD `3ed0c83a`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 23) |
| Total lines | **382,519** |
| **silo_derived** | **927 files / 300,928 lines (78.7%)** |
| **jon_original** | **206 files / 81,591 lines (21.3%)** |
| Round 24 HEAD | `eefa2080` (code `3ed0c83a` + docs + AppBrand KyroTV fix) |
| `Networking/` still Silo-derived | **120 files / 32,126 lines** (wire `CatalogListPage` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **67** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| `APIv2CatalogQuery` app references | **5 files** — `SiloAdapter/*` + `Networking/APIv2/*` only |
| `CatalogListPage` app references | **3 files** — `SiloAdapter/*` + `Networking/APIv2/APIv2CatalogModels.swift` only |
| `SectionItem(kyro:)` app call sites | **2 files** — tvOS Skyline + For You marquee prewarm only |
| `SeriesDetailContext(detail: ItemDetail)` / `AudiobookPlaybackContext(detail: ItemDetail)` | **deleted** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 24 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Home / Browse / EpisodeThumbCard screens
remain classified `silo_derived` even though iOS detail navigation and
thumbnail cards now speak `KyroMediaItem` without `SectionItem` lifts. Wire
catalog DTOs stay inside the adapter. Branding (**Kyro X**) is **not** counted
as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| DetailSeed | `KyroItemDetail.seed(from: KyroMediaItem)`; `.kyro` no longer lifts through `SectionItem` |
| Route | `itemDetail(destinationContentId:kyroItem:)` + `TVItemDetailRouteSeed` Kyro inits; `itemDetail(kyroItem:)` uses `SeriesDetailContext(kyro:)` |
| iOS Home / Browse / For You / Recommendations | Navigate with Kyro route helper (deleted `SectionItem(kyro:)` wraps) |
| EpisodeThumbCard | Stores `KyroMediaItem`; iOS opens via `presentContinueWatchingDetail` |
| MediaRow | Passes Kyro thumb cards / artwork URL without `SectionItem` lift |
| Bridges deleted | `SeriesDetailContext(detail: ItemDetail)`, `AudiobookPlaybackContext(detail: ItemDetail)` |
| Left transitional | tvOS Skyline `SectionItem(kyro:)` taps (coordinate with tvOS lane); wire `CatalogListPage` / cold `APIv2Client*`; auth (`TokenStore` + `HTTPClient`) still Silo-derived |

**Note on rewrite order:** Round 24 finished rewrite-order **#1** iOS
`SectionItem` / router / EpisodeThumbCard leftovers. Next: optional shared
Skyline Kyro tap (tvOS lane); delete cold wire `CatalogListPage` /
unused `APIv2Catalog*` when transport-only; **start clean-room auth**
(`TokenStore` + `HTTPClient`) as **#2**; `SiloControl*` → adapter as #5.

### Build evidence (Round 24)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac fallback only if Actions queued >60 min + disk ≥12 GiB |
| Push / cloud build | **Pushed** Round 24 tip (see tip commit). Prior KyroTV failure: `AppBrand` → `KyroBrand` while `Kyro/**` excluded from KyroTV; fixed in `eefa2080`. Actions rebuilds on push (Kyro + KyroTV unsigned) |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Optional shared Skyline Kyro tap (coordinate with tvOS lane); delete cold
   wire `CatalogListPage` / unused `APIv2Catalog*` when transport can keep
   them private.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 23 — KyroCatalogLetters / KyroCatalogFilters + delete ItemDetail bridges

### Inventory (measured at HEAD `a4ab6cb3`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 22) |
| Total lines | **382,396** |
| **silo_derived** | **927 files / 300,805 lines (78.7%)** |
| **jon_original** | **206 files / 81,591 lines (21.3%)** |
| Round 23 HEAD | `e66cfc2d` (code `a4ab6cb3` + docs) |
| `Networking/` still Silo-derived | **120 files / 32,125 lines** (wire `CatalogListPage` / letters / filters / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **25** |
| Literal `MediaServerGate.silo.` call sites | **67** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| `APIv2CatalogQuery` app references | **5 files** — `SiloAdapter/*` + `Networking/APIv2/*` only |
| `CatalogListPage` app references | **3 files** — `SiloAdapter/*` + `Networking/APIv2/APIv2CatalogModels.swift` only |
| `APIv2CatalogLetters` / `APIv2CatalogFilters` app references | **4 files each** — adapter + `Networking/APIv2/*` only (Browse / FacetLoader use Kyro) |
| `CacheKey.itemDetail` ResponseCache type | **`KyroItemDetail` only** |
| Control / Downloads `ItemDetail` overloads | **deleted** (`SiloControlOfferTitle` / now-playing / `DownloadActionButton`) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 23 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Browse / Control / Downloads screens
remain classified `silo_derived` even though letter index, facet cache, and
Control/Downloads detail handoffs now speak Kyro types. Wire
`APIv2CatalogLetters` / `APIv2CatalogFilters` / `CatalogListPage` stay inside
adapter transport. Branding (**Kyro X**) is **not** counted as clean-room
ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroCatalogLetters` (+ Letter / Run) and `KyroCatalogFilters` (+ technical) in `MediaServer/` |
| Gate / client / adapter | `catalogLetters` → `KyroCatalogLetters?`; `catalogFilters` → `KyroCatalogFilters`; map wire once in `SiloDomainMapping` |
| Browse | `BrowseViewModel.letterIndex` + letters ResponseCache store `KyroCatalogLetters` |
| Facets | `CatalogFacets` / `FacetLoader` init and cache from `KyroCatalogFilters` |
| Control | Deleted `SiloControlOfferTitle.make(for: ItemDetail)` and `SiloControlNowPlayingMetadata(item: ItemDetail, …)` |
| Downloads | Deleted `DownloadActionButton` `ItemDetail` overloads (Kyro-only inits remain) |
| Left transitional | Wire letters/filters/list page inside adapter + cold `APIv2Client*`; Skyline/`SectionItem` tap bridges (mostly tvOS); router still seeds detail with `SectionItem(kyro:)`; auth (`TokenStore` / `HTTPClient`) still Silo-derived |

**Note on rewrite order:** Round 23 took rewrite-order **#1** leftovers
(Browse letters/filters → Kyro; delete Control/Downloads `ItemDetail`
bridges). Next: shrink iOS Home router `SectionItem` seed / remaining
Skyline bridges where shared; delete cold wire `CatalogListPage` /
unused `APIv2Catalog*` when transport-only; start clean-room auth
(`TokenStore` + `HTTPClient`) as #2; `SiloControl*` → adapter as #5.

### Build evidence (Round 23)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac fallback only if Actions queued >60 min + disk ≥12 GiB |
| Push / cloud build | **Blocked** — `git-push-guard` still permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Round 23 tip `e66cfc2d` is local only until `grok/standalone-client-experiment` is allowlisted. Cloud “Grok unsigned build” cannot start until then |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Shrink remaining `SectionItem` / router seed bridges on iOS Home detail
   navigation; delete cold wire `CatalogListPage` / unused `APIv2Catalog*`
   when transport can keep them private; optional shared Skyline Kyro tap
   (coordinate with tvOS lane).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 22 — ItemDetail ResponseCache / gate → KyroItemDetail + WatchParty picker Kyro

### Inventory (measured at HEAD `27518157`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 21) |
| Total lines | **382,330** |
| **silo_derived** | **927 files / 300,838 lines (78.7%)** |
| **jon_original** | **206 files / 81,492 lines (21.3%)** |
| Round 22 HEAD | `27518157` (after `895aebee` / `27518157`) |
| `Networking/` still Silo-derived | **120 files / 32,125 lines** (wire `CatalogListPage` DTO / wire `ItemDetail` transport / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **25** |
| Literal `MediaServerGate.silo.` call sites | **67** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| `APIv2CatalogQuery` app references | **5 files** — `SiloAdapter/*` + `Networking/APIv2/*` only |
| `CatalogListPage` app references | **3 files** — `SiloAdapter/*` + `Networking/APIv2/APIv2CatalogModels.swift` only |
| `CacheKey.itemDetail` ResponseCache type | **`KyroItemDetail` only** (0 `ItemDetail` get/set sites) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 22 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Detail / Control / Downloads / WatchParty
screens remain classified `silo_derived` even though ResponseCache and the
gate/pool now speak `KyroItemDetail`, and the WatchParty picker open/choice
path stores `KyroMediaItem`. Wire `ItemDetail` / `CatalogListPage` stay inside
adapter transport. Branding (**Kyro X**) is **not** counted as clean-room
ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Gate / client / pool | `MediaServerGate.itemDetail` / `MetadataRequestPool.itemDetail` → `KyroItemDetail`; adapter maps wire once |
| ResponseCache | `CacheKey.itemDetail` stores `KyroItemDetail` (Detail VM / Prewarmer / Prefetcher / Recommendations / Control / tvOS marquee + detail) |
| Control | Reads Kyro from cache; `SiloControlOfferTitle.make(for: KyroItemDetail)`; artwork / now-playing / Roku launch on Kyro |
| Downloads | `DownloadActionButton` Kyro primary inits; `ItemDetail` overloads thin map only |
| WatchParty lobby | Preview inits map Kyro fields directly (no `ItemDetail(kyro:)` wrap) |
| WatchParty picker | Shelves / open / choice / episode picker / confirm series link → `KyroMediaItem`; deleted `BrowseItem(kyroSearchResult:)` lifts |
| Mapping cleanup | Deleted unused `SiloDomainMapping.itemDetailDocument(from:)` |
| Left transitional | Wire `ItemDetail` inside `SiloCatalogTransport.itemDetailDocument`; Control still Silo-derived; picker wire `WatchPartyPickerEntry.item: BrowseItem` mapped at shelf; Skyline `onItemTap` still delivers `SectionItem`; cold `APIv2Client*` / wire `CatalogListPage` |

**Note on rewrite order:** Round 22 took rewrite-order **#1** (`ItemDetail`
ResponseCache / Control / Downloads bridges + WatchParty open/choice off
`BrowseItem`). Next: finish remaining Control/`SiloControl*` Kyro surface or
move Control behind adapter (#5); delete cold wire `CatalogListPage` /
unused `APIv2Catalog*` when transport-only; start clean-room auth
(`TokenStore` + `HTTPClient`) as #2.

### Build evidence (Round 22)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac fallback only if Actions queued >60 min + disk ≥12 GiB |
| Push / cloud build | **Blocked** — `git-push-guard` allowlist still permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Round 22 commits `895aebee` / `27518157` are local only until `grok/standalone-client-experiment` is allowlisted |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Move remaining Control / Bonjour detail handoffs fully onto Kyro (or
   adapter plugin); delete cold wire `CatalogListPage` / unused
   `APIv2Catalog*` when transport can keep them private; shrink Skyline
   `SectionItem` tap bridge where WatchParty/Home still round-trip.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 21 — KyroCatalogQuery + personal collection → Kyro

### Inventory (measured at HEAD `1405aa45`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 20) |
| Total lines | **382,420** |
| **silo_derived** | **927 files / 300,924 lines (78.7%)** |
| **jon_original** | **206 files / 81,496 lines (21.3%)** |
| Round 21 HEAD | `1405aa45` |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (wire `CatalogListPage` DTO / `ItemDetail` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **67** (was 71; WatchParty catalog shelves left `apiV2Client`) |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| `APIv2CatalogQuery` app references | **5 files** — `SiloAdapter/*` + `Networking/APIv2/*` only |
| `CatalogListPage` app references | **3 files** — `SiloAdapter/*` + `Networking/APIv2/APIv2CatalogModels.swift` only |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 21 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Browse / WatchParty / Collection screens
remain classified `silo_derived` even though they now build `KyroCatalogQuery`
and personal collection detail stores `KyroMediaItem` /
`KyroCatalogCacheDocument`. Wire `APIv2CatalogQuery` / `CatalogListPage` stay
inside the Silo adapter + Networking. Branding (**Kyro X**) is **not** counted
as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroCatalogRuleValue` / `KyroCatalogRule` / `KyroCatalogGroup` / `KyroCatalogQuery` (+ history / person / collection / section / search factories) |
| Gate / client | `catalogList` / `catalogLetters` take `KyroCatalogQuery`; `collectionItems` → `KyroCatalogCacheDocument` |
| Adapter | `siloCatalogQuery(from:)` maps Kyro → wire once; collection cards map to Kyro cache document |
| CatalogQueryBuilder | Returns `KyroCatalogQuery` / `[KyroCatalogGroup]` (no wire types) |
| Browse / TV library / History / Person / Section / Library collection | Build or pass Kyro queries only |
| Personal `CollectionDetailView` | `[KyroMediaItem]` + `KyroCatalogCacheDocument` cache (deleted `BrowseItem` / `CatalogResponse` store) |
| WatchParty shelves | Recent movies/series + watchlist fallback via `MediaServerGate.catalogList` / `KyroCatalogContinuation` |
| Left transitional | Wire `APIv2CatalogQuery` / `CatalogListPage` inside transport; WatchParty still lifts Kyro→`BrowseItem` for open/choice; `ItemDetail` Control/Downloads/ResponseCache bridges; cold `APIv2Client*` |

**Note on rewrite order:** Round 21 took rewrite-order **#1** (clean-room catalog
query types + personal collection Kyro cache). Next: shrink `ItemDetail`
bridges (Control / Downloads / ResponseCache); delete cold wire
`CatalogListPage` / unused `APIv2Catalog*` when transport-only; Kyro-ize
remaining WatchParty `BrowseItem` open path. Auth (`TokenStore` /
`HTTPClient`) stays #2 among central slices.

### Build evidence (Round 21)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Deferred** — GitHub Actions authoritative (Jon 2026-12-30); Mac fallback only if Actions queued >60 min + disk ≥12 GiB |
| Push / cloud build | **Blocked** — `git-push-guard` allowlist still permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Remote tip remains `cdd12854`; Round 21 commits `1405aa45` / `c7830269` are local only. Cloud “Grok unsigned build” cannot start until `grok/standalone-client-experiment` is allowlisted |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Shrink `ItemDetail` bridges (Control / Downloads / ResponseCache →
   `KyroItemDetail`); delete cold wire `CatalogListPage` / unused
   `APIv2Catalog*` when transport can keep them private; finish WatchParty
   open/choice off `BrowseItem`.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 20 — Catalog list paging + library sections → Kyro

### Inventory (measured at HEAD `ea28f1c4`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 19) |
| Total lines | **382,266** |
| **silo_derived** | **927 files / 300,926 lines (78.7%)** |
| **jon_original** | **206 files / 81,340 lines (21.3%)** |
| Round 20 HEAD | `ea28f1c4` (after `39f0236c` / `ccb2e582` / `ea28f1c4`) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (wire `CatalogListPage` DTO / `ItemDetail` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |
| `CatalogListPage` app references | **3 files** — `SiloAdapter/*` + `Networking/APIv2/APIv2CatalogModels.swift` only |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 20 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Browse / History / Section / Collection /
Person / Prefetcher screens remain classified `silo_derived` even though they
now speak `KyroCatalogPage` / `KyroLibrarySectionsDocument` at the gate
boundary. Wire `CatalogListPage` and `APIv2LibrarySectionsRead` stay inside
the Silo adapter. Branding (**Kyro X**) is **not** counted as clean-room
ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Models | `KyroCatalogContinuation` / `KyroRequestOwner`; expanded `KyroCatalogPage`; `KyroCatalogCacheDocument`; `KyroLibrarySectionsDocument` |
| Gate / client | `catalogList` / `nextCatalogList` → `KyroCatalogPage`; `librarySections` → `KyroLibrarySectionsDocument`; deleted gate `CatalogListPage` / `APIv2LibrarySectionsRead` returns |
| Adapter | Maps wire `CatalogListPage` / library sections once into Kyro; opaque continuation/owner boxes |
| Browse / TV grid | View models + first-page cache hydrate on `KyroCatalogPage` / `KyroCatalogCacheDocument` |
| History / Section / Collection / Person | Paging on `KyroCatalogContinuation`; Person + library collection store `[KyroMediaItem]` |
| Prefetcher | `SharedFetch<KyroCatalogPage>` browse; `SharedFetch<KyroLibrarySectionsDocument>` library sections |
| Snapshots | browse / tvlibrary launch snapshots decode `KyroCatalogCacheDocument` |
| Left transitional | Wire `CatalogListPage` inside `SiloCatalogTransport`; `APIv2CatalogQuery` still built by screens/`CatalogQueryBuilder`; personal `CollectionDetailView` still `BrowseItem`; `ItemDetail` bridges; cold `APIv2Client*` |

**Note on rewrite order:** Round 20 took rewrite-order **#1** (CatalogListPage
retirement at the UI/gate boundary + library-sections SharedFetch → Kyro).
Next: shrink/delete cold `APIv2Catalog*` / wire `CatalogListPage` when
transport-only callers allow; Kyro-ize personal collection detail; continue
shrinking `ItemDetail` bridges (Control / Downloads / ResponseCache); start
clean-room catalog *query* types so screens stop building `APIv2CatalogQuery`.
Auth (`TokenStore` / `HTTPClient`) stays #2 among central slices.

### Build evidence (Round 20)

| Check | Result |
| --- | --- |
| Disk before build | **12 GiB** free on `/System/Volumes/Data` (≥12 floor) |
| Local `xcodebuild` | **PASS** — unsigned `Kyro` generic iOS, `-derivedDataPath /tmp/kyro-ios-dd`, `-jobs 2` → `** BUILD SUCCEEDED **` (~11 min); `/tmp/kyro-ios-dd` deleted after |
| Disk after DD cleanup | **11 GiB** free |
| Push / cloud build | **Blocked** — `git-push-guard` allowlist permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Commits local through `ae31c46d`; cloud “Grok unsigned build” not triggered until push is allowed. Local Mac build is authoritative |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Delete cold wire `CatalogListPage` / unused `APIv2Catalog*` surfaces when
   transport can keep them private; Kyro-ize personal `CollectionDetailView`;
   continue shrinking `ItemDetail` bridges (Control / Downloads /
   ResponseCache); introduce clean-room catalog query types to retire
   `APIv2CatalogQuery` at screen boundaries.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 19 — Prefetcher / Player / LibraryVideoScope off `SectionsResponse`

### Inventory (measured at HEAD `127a999f`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 18) |
| Total lines | **382,143** |
| **silo_derived** | **927 files / 300,928 lines (78.7%)** |
| **jon_original** | **206 files / 81,215 lines (21.3%)** |
| Round 19 HEAD | `127a999f` (after `b07d4b0e` / `c9134155` / `127a999f`) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (`CatalogListPage` / `ItemDetail` / wire `SectionsResponse` DTOs / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 19 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Prefetcher / Player / Browse / LibraryVideoScope
remain classified `silo_derived` even though single-flight Home/For You now
stores `KyroHomeDocument`, Player On Deck holds `KyroMediaItem`, and scoped
library refill speaks `KyroHomeRow`. `CatalogListPage` / `ItemDetail` bridges
remain. Branding (**Kyro X**) is **not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Prefetcher | `SharedFetch<KyroHomeDocument>` for Home + For You; joins `homeRows()` / `recommendationsDiscoverRows()`; deleted `fetchHomeSections` / `fetchRecommendations` `SectionsResponse` APIs |
| Gate / client | Deleted unused `MediaServerGate.homeSections` / `recommendationsDiscover` and `homeSectionsDocument` / `recommendationsDiscover` client surface |
| Adapter | `homeRows()` maps full OpenAPI home document (artwork sizing + row cap) once into Kyro |
| Player On Deck | `PlayerOnDeckItem.mediaItem: KyroMediaItem`; resolve from `homeRows()` |
| Debug play | `ContentView` `-debugPlayFirst` uses `homeRows()` |
| LibraryVideoScope | Refill / `LibraryScopedPage` on `KyroHomeRow` / `KyroMediaItem`; deleted `ResolvedSection` / `SectionItem` refill path |
| Browse / TV library | Scoped shelves map catalog page items to Kyro at the boundary |
| Tests | `LibraryVideoScopeTests` + collection-row scope test on Kyro |
| Left transitional | Library sections SharedFetch still `APIv2LibrarySectionsRead` (wire + auth); `CatalogListPage` Browse/History/Person/Collection; `ItemDetail` ResponseCache + Control/Downloads bridges; wire `SectionsResponse` DTOs in adapter transport |

**Note on rewrite order:** Round 19 took rewrite-order **#1** (retire
`SectionsResponse` gate/prefetcher returns + `LibraryVideoScope` Kyro refill).
Next: migrate Browse/History/Section/Collection/Person off `CatalogListPage`
onto a Kyro paging document (then delete cold `APIv2Catalog*` when unused);
continue shrinking `ItemDetail` bridges (Control / Downloads / ResponseCache);
map library-sections SharedFetch at the adapter. Auth (`TokenStore` /
`HTTPClient`) stays #2 among central slices.

### Build evidence (Round 19)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Skipped** (Jon 2026-12-30 — Mac disk; cloud Actions only) |
| Push / cloud build | **Blocked** — `git-push-guard` allowlist permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Commits local through `2cf3bdf3`; cloud “Grok unsigned build” not triggered until push is allowed |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate Browse / History / Section catalog / Collection / Person off
   `CatalogListPage` onto Kyro paging; delete cold `APIv2Catalog*` when
   callers are gone; continue shrinking `ItemDetail` bridges (Control /
   Downloads / Player / ResponseCache); map library-sections SharedFetch
   at the adapter (drop wire `SectionsResponse` return from
   `fetchLibrarySections`).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 18 — ResponseCache + WatchParty + library shelves → KyroHomeDocument

### Inventory (measured at HEAD `f29ccdf6`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 17) |
| Total lines | **382,166** |
| **silo_derived** | **927 files / 300,923 lines (78.7%)** |
| **jon_original** | **206 files / 81,243 lines (21.3%)** |
| Round 18 HEAD | `f29ccdf6` (after `23891efc` / `8771966e` / `8585a31d` / `1714a99e` / `6ffc8a70` / library cache) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (`SectionsResponse` wire DTOs / `CatalogListPage` / `ItemDetail` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 18 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: Home/For You/library/WatchParty screens
remain classified `silo_derived` even though ResponseCache now stores
`KyroHomeDocument` and shelves render `KyroHomeRow`. Prefetcher/gate still
decode wire `SectionsResponse` for single-flight, then map once into Kyro
before cache write. `CatalogListPage` / `ItemDetail` bridges remain. Branding
(**Kyro X**) is **not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| `KyroHomeDocument` | Clean-room cache/snapshot document (`rows: [KyroHomeRow]`) in `MediaServer/` |
| Snapshots | `homeSections` / `recommendations` / `library:…:sections` decode as `KyroHomeDocument` |
| Prefetcher | Home / For You / library write `KyroHomeDocument`; artwork warm from Kyro rows |
| Home / Recommendations VMs | Hydrate + optimistic cache mutations on Kyro document |
| WatchParty | Shelves / `homeSections` / resume on `KyroHomeRow`; reads Home `KyroHomeDocument` |
| Library browse / Recommended | Cache hydrate + scoped storage on Kyro; refill still wire `ResolvedSection` |
| Deleted | Unused `resolvedSection(from:)`; unused `HomeFeedKit.isResume(ResolvedSection)` |
| Tests | Home mutation + snapshot tests seed `KyroHomeDocument` |
| Left transitional | Gate/prefetcher still return `SectionsResponse` for wire callers; `CatalogListPage`; `ItemDetail` bridges; Skyline `onItemTap` still delivers `SectionItem` |

**Note on rewrite order:** Round 18 took rewrite-order **#1** (cache + WatchParty
+ library shelves). Next: shrink/delete unused `CatalogListPage` / cold
`APIv2Catalog*` when callers are gone; continue shrinking `ItemDetail`
bridges (Control / Downloads / Player); retire remaining `SectionsResponse`
gate returns once wire callers map at the adapter. Auth (`TokenStore` /
`HTTPClient`) stays #2 among central slices.

### Build evidence (Round 18)

| Check | Result |
| --- | --- |
| Local `xcodebuild` | **Skipped** (Jon 2026-12-30 evening — Mac disk low; cloud Actions only) |
| Push / cloud build | **Pending** — `git-push-guard` allowlist permits only `main` for `jmargocubs/kyro-ios` (blocks `grok/**`). Commits local; cloud “Grok unsigned build” not triggered until push is allowed |
| Branding (source) | `CFBundleDisplayName` / `AppBrand` **Kyro X**; `KyroXAppIcon` |
| Simulator / IPA / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Delete unused `CatalogListPage` / cold `APIv2Catalog*` when callers are gone;
   continue shrinking `ItemDetail` bridges (Control / Downloads / Player);
   retire remaining `SectionsResponse` gate/prefetcher returns once callers
   map at the adapter (`LibraryVideoScope.refillSections` still
   `ResolvedSection`).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 17 — Skyline + Home/For You row fetches → KyroHomeRow (+ Kyro X branding verify)

### Inventory (measured at HEAD `f106c3f0`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 16) |
| Total lines | **382,174** |
| **silo_derived** | **927 files / 300,918 lines (78.7%)** |
| **jon_original** | **206 files / 81,256 lines (21.3%)** |
| Round 17 HEAD | `f106c3f0` (after `2fb99ec1` / `d430b8f8` / VM+prefetcher row fetches) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (`SectionsResponse` cache / `CatalogListPage` / `ItemDetail` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 17 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: `tvOS/Components/TVSkyline*` and Home/For
You screens remain classified `silo_derived` even though Skyline and VMs now
speak `KyroHomeRow` end-to-end at the UI/fetch boundary. ResponseCache /
prefetcher still write transitional `SectionsResponse`. `CatalogListPage` /
`ItemDetail` bridges remain. Branding (**Kyro X**) is **not** counted as
clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Skyline | `TVSkylineSectionFeed.sections: [KyroHomeRow]`; `onExploreAll: ((KyroHomeRow) -> Void)?`; marquee source holds Kyro |
| Collections row | `TVCollectionsRow.section: KyroHomeRow` |
| Call sites | Home / For You / `TVLibraryBrowseView` pass Kyro rows directly (no `resolvedSection(from:)` wrap); WatchParty maps `homeRow(from:)` only at feed |
| Prefetcher | `fetchHomeRows()` / `fetchRecommendationsRows()` wrap document single-flight + map |
| Home VM | `FetchHomeRows` → `[KyroHomeRow]`; default `StartupContentPrefetcher.fetchHomeRows()` |
| For You VM | fetch returns `[KyroHomeRow]` via `fetchRecommendationsRows()` |
| Left transitional | `SectionsResponse` cache writes; WatchParty shelf builder still `ResolvedSection`; `CatalogListPage`; `ItemDetail` bridges; `resolvedSection(from:)` helper kept (0 callers) |
| Branding (verify) | Built unsigned `Kyro.app`: `CFBundleDisplayName` **Kyro X**, icon **KyroXAppIcon**; `AppBrand` / wordmark already **Kyro X**; legacy `KyroAppIcon` unused |

**Note on rewrite order:** Round 17 took rewrite-order **#1** Skyline + prefer
row fetches. Next: migrate Home/For You/library **cache** off `SectionsResponse`
(store Kyro); migrate WatchParty shelves; delete unused `CatalogListPage` /
cold `APIv2Catalog*` when callers are gone; continue shrinking `ItemDetail`
bridges (Control / Downloads / Player). Auth (`TokenStore` / `HTTPClient`)
stays #2 among central slices.

### Build evidence (Round 17)

| Check | Result |
| --- | --- |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` `-jobs 2` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r17-build.log`; HEAD `f106c3f0`) |
| Unsigned tvOS (sequenced after iOS) | **PASS** — see tvOS worktree report |
| Built branding | iOS `CFBundleDisplayName` **Kyro X** / `KyroXAppIcon`; tvOS **Kyro X** / `TVAppIcon` (“App Icon”) |
| DerivedData cleanup | Targeted trash of Kyro Products/Intermediates after each sequenced build (~6.3 GiB free after; Trash purge of build products blocked by policy — entries remain in Trash) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate Home/For You/library ResponseCache off `SectionsResponse` onto Kyro
   rows; migrate WatchParty shelves; delete unused `CatalogListPage` / cold
   `APIv2Catalog*` when callers are gone; continue shrinking `ItemDetail`
   bridges (Control / Downloads / Player).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 16 — Recommendations / library shelves → KyroHomeRow (+ Kyro X branding verify)

### Inventory (measured at HEAD `4036cf46`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 15) |
| Total lines | **382,162** |
| **silo_derived** | **927 files / 300,906 lines (78.7%)** |
| **jon_original** | **206 files / 81,256 lines (21.3%)** |
| Round 16 HEAD | `4036cf46` (after `68f10190` / `4ecdb2b1` / `88b3306a` / TVLibraryBrowse parity) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (`SectionsResponse` / `CatalogListPage` / `ItemDetail` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 16 does **not** claim license-free or “not a
fork.” Path-based derived % is flat: `Screens/Recommendations*` and
`tvOS/Screens/Libraries*` remain classified `silo_derived` even though For You
and library browse state now store `KyroHomeRow`. Prefetcher / ResponseCache /
`TVSkylineSectionFeed` still use transitional `SectionsResponse` /
`ResolvedSection`. `CatalogListPage` remains transport for grids. Branding
(**Kyro X**) is **not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Mutation | `HomeSectionsMutation.removingNotInterestedFromRecommendations` Kyro overload |
| Gate | `MediaServerGate.recommendationsDiscoverRows() -> [KyroHomeRow]` (+ client / adapter) |
| For You VM | `RecommendationsViewModel.sections: [KyroHomeRow]`; map at cache/fetch from `SectionsResponse` |
| For You UI | `RecommendationsView` / `ForYouDock` consume `KyroHomeRow` directly (`SectionRow`) |
| Library shelves | `TVLibraryBrowseView` stores `[KyroHomeRow]`; map to `ResolvedSection` only at `TVSkylineSectionFeed` |
| Left transitional | `SectionsResponse` cache/prefetcher; `TVSkylineSectionFeed`; `CatalogListPage`; `ItemDetail` bridges; Home still fetches `SectionsResponse` |
| Branding (verify) | `AppBrand` / iOS `CFBundleDisplayName` / `KyroXAppIcon` / wordmark already **Kyro X**; tvOS worktree `SILO_TV_DISPLAY_NAME` / `TVAppIcon` re-verified |

**Note on rewrite order:** Round 16 took rewrite-order **#1** Recommendations +
library shelf storage. Next: prefer `MediaServerGate.homeRows()` /
`recommendationsDiscoverRows()` end-to-end (drop `SectionsResponse` fetch in
Home/For You when cache can speak Kyro); migrate `TVSkylineSectionFeed` off
`ResolvedSection`; delete unused `CatalogListPage` / cold `APIv2Catalog*` when
callers are gone; continue shrinking `ItemDetail` bridges (Control / Downloads /
Player). Auth (`TokenStore` / `HTTPClient`) stays #2 among central slices.

### Build evidence (Round 16)

| Check | Result |
| --- | --- |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` `-jobs 2` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r16-build.log`; HEAD `4036cf46`) |
| Unsigned tvOS (sequenced after iOS) | **PASS** — see tvOS worktree report |
| DerivedData cleanup | Targeted trash of Kyro Products/Intermediates after sequenced builds (~9.8 GiB free after) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Prefer `homeRows()` / `recommendationsDiscoverRows()` end-to-end; migrate
   `TVSkylineSectionFeed` (and remaining Home cache writes) off
   `SectionsResponse` / `ResolvedSection`; delete unused `CatalogListPage` /
   cold `APIv2Catalog*` when callers are gone; continue shrinking `ItemDetail`
   bridges (Control / Downloads / Player).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 15 — Detail → KyroItemDetail (+ Kyro X branding verify)

### Inventory (measured at HEAD `8a0361fb`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 14) |
| Total lines | **382,115** |
| **silo_derived** | **927 files / 300,876 lines (78.7%)** |
| **jon_original** | **206 files / 81,239 lines (21.3%)** |
| Round 15 HEAD | `8a0361fb` (after `92077a0d` / `51af5f7a` / `79b0810a` / `bb784374` / `6ce61496` / cache-map fix) |
| `Networking/` still Silo-derived | **120 files / 32,123 lines** (`ItemDetail` / `CatalogListPage` / `SectionsResponse` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 15 does **not** claim license-free or “not a
fork.” Path-based derived % is essentially flat: `Screens/Detail*` remain
classified `silo_derived` even though Detail VM/UI now store and render
`KyroItemDetail`. `MediaServerGate.itemDetail` and ResponseCache still use
transitional `ItemDetail`. `CatalogListPage` / `SectionsResponse` remain
transport/cache. Branding (**Kyro X**) is **not** counted as clean-room
ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Domain | `KyroItemDetail` (`id` / `kind` / `mediaTypeKey`, URL artwork, flat user flags, nested Silo DTOs transitional) |
| Mapping | `SiloDomainMapping.itemDetail(from: ItemDetail)` + `itemDetailDocument(from:)` / `ItemDetail(kyro:)`; `applyingPlaybackMetadata` on Kyro |
| Detail VM | `ItemDetailViewModel.detail: KyroItemDetail?`; map at gate/cache adopt/write |
| Seed | `DetailSeed` / `KyroItemDetail.seed` return Kyro; seed cache entry stores Kyro |
| UI | Movie / Series / Audiobook / Phone / in-tree tvOS Detail consume `KyroItemDetail` |
| Bridges | Downloads / Audio / WatchParty / Player cinematic / SeriesDetailContext via `ItemDetail(kyro:)` |
| Cache fix | `TVItemDetailView` next-up / neighbor prefetch map `ItemDetail`↔Kyro at ResponseCache (parity with tvOS worktree) |
| Left transitional | `ItemDetail` struct; `MediaServerGate.itemDetail` return; Control / Downloads core / Player / Startup prefetch; nested Silo DTOs; incomplete `SiloWireCatalogItemDetail` |
| Branding (verify) | `AppBrand` / iOS `CFBundleDisplayName` / `KyroXAppIcon` / wordmark already **Kyro X** |

**Note on rewrite order:** Round 15 took rewrite-order **#1** Detail storage/UI.
Next: migrate Recommendations/Browse library VMs off `SectionsResponse`; prefer
`MediaServerGate.homeRows()` end-to-end; shrink/delete unused `CatalogListPage`
/ cold `APIv2Catalog*` when no callers remain; then drop `ItemDetail` when
Control/Downloads/Player speak Kyro. Auth (`TokenStore` / `HTTPClient`) stays
#2 among central slices.

### Build evidence (Round 15)

| Check | Result |
| --- | --- |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r15-build.log`; HEAD at build `6ce61496`; follow-up `8a0361fb` is `#if os(tvOS)` cache-map only) |
| Unsigned tvOS (sequenced after iOS) | **PASS** — see tvOS worktree report |
| DerivedData cleanup | Targeted trash of Kyro Products/Intermediates after sequenced builds; purged those trash entries to free disk (~14 GiB avail mid-run) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate Recommendations/Browse library VMs off `SectionsResponse`; prefer
   `MediaServerGate.homeRows()` end-to-end; delete unused `CatalogListPage` /
   cold `APIv2Catalog*` when callers are gone; continue shrinking `ItemDetail`
   bridges (Control / Downloads / Player).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 14 — Home → KyroHomeRow (+ Kyro X branding verify)

### Inventory (measured at HEAD `460cade2`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 13) |
| Total lines | **381,629** |
| **silo_derived** | **927 files / 300,884 lines (78.8%)** |
| **jon_original** | **206 files / 80,745 lines (21.2%)** |
| Round 14 HEAD | `460cade2` (after `bb5c1660` / `2b8ab947` / `85ac4ff0` / `e871bc69` / `fea40f7a`) |
| `Networking/` still Silo-derived | **120 files / 32,122 lines** (`SectionsResponse` / `CatalogListPage` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 14 does **not** claim license-free or “not a
fork.” Path-based derived % is essentially flat: `Screens/Home*` remain
classified `silo_derived` even though Home VM/UI now store and render
`KyroHomeRow` / `KyroMediaItem`. Cache/prefetcher still use transitional
`SectionsResponse`. Detail still uses `ItemDetail`. `CatalogListPage` remains
transport. Branding (**Kyro X**) is **not** counted as clean-room ownership
progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Domain | `KyroHomeRow` gains sectionType / featured / limits / titleKey/Args / collections; helpers (`hasCards`, `isContinueWatchingSection`, `offersHomeDismissal`, …); `KyroMediaItem.backdropThumbhash` |
| Mapping | `SiloDomainMapping.homeRow(from: SiloWireHomeSection)` enriched; `homeRow(from: ResolvedSection)`; `item(from: SectionItem)`; cache round-trip helpers |
| Home VM | `HomeViewModel.sections: [KyroHomeRow]`; hydrate/apply map from `SectionsResponse`; mutations update Kyro rows + `SectionsResponse` cache |
| Dismissal | `HomeDismissal` / `HomeSectionsMutation` operate on `KyroMediaItem` / `[KyroHomeRow]` |
| UI | `SectionRow` / `MediaRow` / `HomeFeed*` / `MacFeaturedHero` / `KyroWatchLanding` → Kyro types |
| Call sites | Browse / Recommendations / ForYou / Skyline map `ResolvedSection` → `KyroHomeRow` at `SectionRow` |
| Left transitional | `SectionsResponse` cache/prefetcher; `EpisodeThumbCard` still takes `SectionItem` (bridged via `SectionItem(kyro:)`); `CatalogListPage`; `ItemDetail` |
| Branding (verify) | `AppBrand` / iOS `CFBundleDisplayName` / wordmark already **Kyro X**; no chrome change required this round |

**Note on rewrite order:** Round 14 took rewrite-order **#1** Home storage/UI.
Next: Detail → Kyro-native (`ItemDetail` drop); migrate Recommendations/Browse
library VMs off `SectionsResponse`; prefer `MediaServerGate.homeRows()`
end-to-end; then delete unused catalog transport. Auth (`TokenStore` /
`HTTPClient`) stays #2 among central slices.

### Build evidence (Round 14)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r14-build.log`) |
| Unsigned tvOS (sequenced after iOS) | **PASS** — see tvOS worktree report |
| DerivedData cleanup | Targeted trash of Kyro Products/Intermediates after sequenced builds (when shell permits) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Detail → Kyro-native detail; drop `ItemDetail` bridges when Detail speaks
   Kyro types; migrate Recommendations/Browse library VMs off
   `SectionsResponse`; then delete unused `CatalogListPage` / cold
   `APIv2Catalog*` when no callers remain.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 13 — Catalog grids → KyroMediaItem (+ Kyro X chrome)

### Inventory (measured at HEAD `6548f3a1`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (unchanged vs Round 12) |
| Total lines | **381,270** |
| **silo_derived** | **927 files / 300,703 lines (78.9%)** |
| **jon_original** | **206 files / 80,567 lines (21.1%)** |
| Round 13 HEAD | `6548f3a1` (jump `contentId` fix after `37b232eb` / `1444140c` / `2dcce9c8`; branding `5f911c71`) |
| `Networking/` still Silo-derived | **120 files / 32,122 lines** (`CatalogListPage` / `BrowseItem` / cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** |
| Literal `MediaServerGate.silo.` call sites | **71** |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 13 does **not** claim license-free or “not a
fork.” Path-based derived % is essentially flat: `Screens/Browse*` remain
classified `silo_derived` even though their stored card type is now
`KyroMediaItem`. `CatalogListPage` / `CatalogResponse` / `BrowseItem` remain in
`Networking/` for transport and Home/Detail. Home still uses `SectionsResponse`;
Detail still uses `ItemDetail`. Branding (**Kyro X**) is **not** counted as
clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Domain | `KyroMediaItem` gains series/episode/progress/box-set card fields |
| Mapping | `SiloDomainMapping.item(from: SiloWireCatalogItem)` fills them; added `item(from: BrowseItem)` for catalog-transport boundaries |
| Grids | `CatalogGrid` / `CatalogPositionPager` / `BrowseCollectionGrid` / `TVCatalogGrid` → `[KyroMediaItem]` |
| VMs | `BrowseViewModel`, `HistoryViewModel`, `SectionCatalogViewModel`, `TVLibraryGridViewModel` store `[KyroMediaItem]`; map at `CatalogListPage` apply/hydrate |
| Helpers | `EpisodeCaptionSource` / `CardYearsSource` / `EpisodeWatchState(kyro:)` / `SeriesDetailContext(kyro:)` / `DetailSeedSource.kyro` / `Route.itemDetail(kyroItem:)` |
| Transport | Still `MediaServerGate.catalogPage` → `CatalogListPage` (not deleted yet) |
| Branding (parallel) | Downloads Live Activity, tvOS settings version line, cast-remote fallbacks → **Kyro X** / **Kyro X TV** |

**Note on rewrite order:** Round 13 continues rewrite-order **#1** (catalog UI
types). Next: Home → `KyroHomeRow` (drop `SectionsResponse` at Home), Detail →
Kyro-native detail, then shrink/delete `CatalogListPage` / cold `APIv2Catalog*`
when no callers remain. Auth (`TokenStore` / `HTTPClient`) stays #2.

### Build evidence (Round 13)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r13-build.log`; after `contentId` jump fix) |
| Unsigned tvOS (sequenced after iOS) | **PASS** — see tvOS worktree report |
| DerivedData cleanup | Targeted trash of Kyro Products/Intermediates after sequenced builds |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse`
   bridges when Home/Detail (and remaining Person/Collections VMs) speak
   `KyroMediaItem` / `KyroHomeRow` natively; then delete unused
   `CatalogListPage` / cold `APIv2Catalog*` callers.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 12 — Search Kyro-native + Settings/Requests onto Kyro gate

### Inventory (measured at HEAD `3b481bc6`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1133** (−2 vs Round 11) |
| Total lines | **381,056** |
| **silo_derived** | **927 files / 300,604 lines (78.9%)** |
| **jon_original** | **206 files / 80,452 lines (21.1%)** |
| Round 12 HEAD | `3b481bc6` (WireHTTP fix after `31f0142e` / `31a79acb` / `4c11d340`) |
| `Networking/` still Silo-derived | **120 files / 32,061 lines** (`SiloAPI.swift` session-only; **Settings/Requests extensions deleted**; cold `APIv2Client+Settings/+Requests` kept) |
| Files with `MediaServerGate.silo` | **25** (−3 vs Round 11) |
| Literal `MediaServerGate.silo.` call sites | **71** (−4 vs Round 11) |
| Core `SiloAPI.swift` | **75 lines** (session accessors only; **no** Settings/Requests extensions) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 12 does **not** claim license-free or “not a
fork.” Search title results are `KyroMediaItem`; Browse/Home/Detail still use
transitional `CatalogListPage` / `SectionsResponse` / `ItemDetail`. Settings and
Requests HTTP is clean-room transport; DTO shapes remain transitional. Login /
`TokenStore` / `HTTPClient` remain Silo-derived. Branding (**Kyro X**) is **not**
counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Search titles | `SearchViewModel.results` → `[KyroMediaItem]`; UI via `MediaCard` / Favorites pattern |
| Coordinator | `UnifiedSearchCoordinator.titleResults` → `[KyroMediaItem]` |
| **Deleted** | `SiloDomainMapping.legacyBrowseCard` (only call site was Search) |
| Settings | `getContractCapabilities` / `overlayConfig` / `getEffectiveValues` / `putValue` / `putNavigationShortcutItem` / `deleteValue` → `/api/v2/settings*` via `SiloWireHTTP` |
| Requests | status / search / discover / detail / create / mine / cancel / remove / follow → `/api/v2/requests*` via clean-room transport |
| Call sites | Settings transports, OverlayPrefs, PlayerSettings, Requests hub/detail/search/cache, KyroNotificationService, Letterboxd → `MediaServerGate.*` |
| **Deleted** | `SiloAPI+Settings.swift`, `SiloAPI+Requests.swift` |
| Left cold | `APIv2Client+Settings.swift`, `APIv2Client+Requests.swift` (wire tests) |
| Left intentional | Box-set Search cards still `BrowseItem(boxSet:)`; WatchParty local `BrowseItem(kyroSearchResult:)` only (not domain mapping) |

**Note on rewrite order:** Round 12 took rewrite-order **#1** first bite (Search /
`legacyBrowseCard`) **and** remaining SiloAPI extensions (**#6** Settings/Requests).
Auth (`TokenStore` / `HTTPClient`) stays next among central slices; Home/Browse
`SectionsResponse` / `CatalogListPage` / `ItemDetail` bridges remain the largest
UI debt.

### Build evidence (Round 12)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r12b-build.log`; postJSON `queryItems` fix) |
| DerivedData cleanup | Targeted reclaim of Kyro Products/Intermediates after sequenced iOS→tvOS builds |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse`
   bridges when Browse/Detail/Home UI speak `KyroMediaItem` / `KyroHomeRow`
   natively; shrink cold `APIv2Catalog*` (and cold `APIv2Client+Collections`
   when tests retarget). Box-set Search `BrowseItem` path can fall with Browse.
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 11 — remaining SiloAPI.swift facades onto Kyro gate

### Inventory (measured at HEAD `ba38f553`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **380,254** |
| **silo_derived** | **929 files / 300,701 lines (79.1%)** |
| **jon_original** | **206 files / 79,553 lines (20.9%)** |
| Round 11 HEAD | `ba38f553` (brand docs after `0430764c` / `904826bb` / `a630a0db`) |
| `Networking/` still Silo-derived | **122 files / 32,401 lines** (`SiloAPI.swift` session-only; Settings/Requests extensions remain; cold `APIv2Client*` kept) |
| Files with `MediaServerGate.silo` | **28** (−6 vs Round 10) |
| Literal `MediaServerGate.silo.` call sites | **75** (−24 vs Round 10 ~99) |
| Files with literal `SiloAPI.shared` | **3** (+ comments/docs still mention it) |
| Core `SiloAPI.swift` | **75 lines** (session accessors only) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 11 does **not** claim license-free or “not a
fork.” Browse/Search/Player still use transitional DTO shapes
(`APIv2CatalogLetters`, `APIv2Shuffle`, `ServerTrickplay`, …); HTTP for those
ops is clean-room transport. Login / `TokenStore` / `HTTPClient` remain
Silo-derived. Branding (**Kyro X**) is **not** counted as clean-room ownership
progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Catalog letters | `MediaServerGate.catalogLetters` → `POST /api/v2/catalog/letters` (nil on 404/405/501) |
| Catalog filters | `catalogFilters` → `GET /api/v2/catalog/filters` |
| Search people | `searchPeople` → `GET /api/v2/catalog/people` |
| Search features | `catalogSearchFeatures` → `GET /api/v2/catalog/search/capabilities` |
| Ratings sources | `shownRatingSources` → `GET /api/v2/capabilities/ratings` |
| Home row cap | `homeSectionItemLimitMax` → `GET /api/v2/home/capabilities` |
| Image sizes | `imageSizeCapability` → `GET /api/v2/images/capabilities` |
| Current user | `currentUser` → transport `accountMe` → `UserInfo` |
| Artwork / owner | `artworkQuery` / `isCurrentOwner` → `ImageSizeCapability` / `TokenStore` helpers on gate |
| Shuffle | capability / create / get / advance / skip / delete → `/api/v2/shuffles*` |
| Trickplay | `watchTrickplay` → `GET /api/v2/watch/{id}/trickplay` |
| Call sites | Browse*, CatalogFacets, SearchViewModel, ShuffleLauncher/stores, PlayerViewModel, WatchParty*, ProfileSelection, ImageSizeCapability, SectionRowLimit, TV library owner checks, tests |
| **Deleted** | All of the above from `SiloAPI.swift` (+ unused SiloAPI dismiss facades) |
| Left on SiloAPI | Session accessors; `SiloAPI+Settings` / `SiloAPI+Requests` |
| Left cold | Matching `APIv2Client*` methods for wire tests |
| Branding (parallel) | Shortcuts docs → **Kyro X** (not ownership progress) |

**Note on rewrite order:** Full UI bridge drop remains #1 next (multi-round).
Round 11 took rewrite-order **#6** (remaining SiloAPI.swift OpenAPI facades)
for a concrete delete pass. Auth (`TokenStore` / `HTTPClient`) stays #2.

### Build evidence (Round 11)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r11-facades-build.log`) |
| DerivedData cleanup | Targeted reclaim of this session’s Kyro Products/Intermediates after sequenced builds (`trash` / move aside) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`
   (and cold `APIv2Client+Collections` when tests retarget).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.
6. Remaining SiloAPI extensions: `SiloAPI+Settings`, `SiloAPI+Requests`.

---

## Round 10 — detail/discovery facades + refreshPerson onto Kyro gate

### Inventory (measured at HEAD `33b63527`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **379,959** |
| **silo_derived** | **929 files / 300,966 lines (79.2%)** |
| **jon_original** | **206 files / 78,993 lines (20.8%)** |
| Round 10 HEAD | `33b63527` (branding after `9291f69e` / `4eb1a0f0`) |
| `Networking/` still Silo-derived | **122 files / 32,658 lines** (SiloAPI detail/discovery wrappers removed; cold `APIv2Client` counterparts kept) |
| Files with `MediaServerGate.silo` | **34** (−7 vs Round 9) |
| Literal `MediaServerGate.silo.` call sites | **~99** (−7 vs Round 9 ~106) |
| Files with literal `SiloAPI.shared` | **3** (+ comments/docs still mention it) |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 10 does **not** claim license-free or “not a
fork.” Detail/calendar/discover UI still uses transitional DTO shapes
(`CatalogBoxSetDetail`, `SectionsResponse`, `CalendarResponse`, …); HTTP for
those ops is clean-room transport. Login / `TokenStore` / `HTTPClient` remain
Silo-derived. Branding (device identity → **Kyro X**) is **not** counted as
clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Person refresh | `MediaServerGate.refreshPerson` → `POST /api/v2/catalog/people/{id}/refresh` (202 queued) |
| Box sets | `boxSet` / `itemBoxSet` / `searchBoxSets` → `/api/v2/catalog/box-sets*` (+ item box-set; capability gate) |
| Trailers | `requestTrailersRefresh` → `POST …/trailers/refresh` (queued / cooldown / disabled) |
| Theme music | `themeSongsCapability` / `themePlayback` → themes capabilities + playback grant |
| Discover | `recommendationsDiscover` → `GET /api/v2/recommendations/discover` → `SectionsResponse` |
| Calendar | `calendarEvents` → `GET /api/v2/calendar` |
| Call sites | PersonDetail, ItemDetailViewModel, ThemeMusicCenter, StartupContentPrefetcher, CalendarViewModel, AutoDownloadSchedule, BoxSetDetailViewModel, SearchViewModel |
| **Deleted** | SiloAPI facades for all of the above (+ `serverHasBoxSets` / `themeAudioURL` helpers) |
| Left cold | Matching `APIv2Client` methods for wire tests |
| Branding (parallel) | `AppleDeviceIdentity` / Siri intents / local-network usage → **Kyro X** |

**Note on rewrite order:** Full UI bridge drop remains #1 next (multi-round).
Round 10 took rewrite-order #2 leftovers (`refreshPerson`) plus adjacent
OpenAPI detail/discovery SiloAPI facades so they could be deleted in one pass.
Login / `TokenStore` / `HTTPClient` stay for a later auth round.

### Build evidence (Round 10)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r10-detail-build.log`) |
| DerivedData cleanup | Targeted reclaim of this session’s Kyro Products/Intermediates after sequenced builds |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`
   (and cold `APIv2Client+Collections` when tests retarget).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.
6. Remaining SiloAPI facades (shuffle, ratings, catalogLetters/filters,
   searchPeople, artwork/isCurrentOwner helpers, requests).

---

## Round 9 — household profiles + person onto Kyro gate

### Inventory (measured at HEAD `bdfaf0a2`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **379,678** |
| **silo_derived** | **929 files / 301,128 lines (79.3%)** |
| **jon_original** | **206 files / 78,550 lines (20.7%)** |
| Round 9 HEAD | `bdfaf0a2` (createProfile header fix after `64588c53`) |
| `Networking/` still Silo-derived | **122 files / 32,818 lines** (SiloAPI profile/person wrappers removed; cold `APIv2Client` profile methods kept) |
| Files with `MediaServerGate.silo` | **41** (−1 vs Round 8) |
| Literal `MediaServerGate.silo.` call sites | **~106** (−8 vs Round 8 ~114) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 9 does **not** claim license-free or “not a
fork.” Profile UI still uses transitional `HouseholdProfileList` /
`UserProfile` / `VerifyPinResponse` shapes; HTTP for those ops is clean-room
transport. Login / `TokenStore` / `HTTPClient` remain Silo-derived. Branding is
**not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Profile list | `MediaServerGate.householdProfileList` → `GET /api/v2/profiles` (account-scoped, `X-Profile-Id: ""`) |
| Verify PIN | `MediaServerGate.verifyProfileSelection` → `POST …/verify-pin` (200 `valid:false` → incorrectPIN; 429 → lockout) |
| Create / update | `POST /api/v2/profiles`, `PATCH /api/v2/profiles/{id}` via `SiloWireHTTP` |
| Person | `MediaServerGate.person` → `GET /api/v2/catalog/people/{id}` |
| Call sites | `AuthService`, `CreateProfileView`, `OnboardingTourViewModel`, `PersonDetailView` |
| **Deleted** | `SiloAPI` householdProfileList / listProfiles / verifyProfileSelection / createProfile / updateProfile / person |
| Left on `.silo` | `refreshPerson`; login still on `apiV2Client`; cold `APIv2Client` profile methods |
| Wire | `SiloWireSession.clearProfileID`, always-send `X-Profile-Id`, `exchange` / snake_case encode |

**Note on rewrite order:** Full UI bridge drop (`ItemDetail` / `CatalogListPage` /
`SectionsResponse` → Kyro-native types) remains the largest remaining *UI*
effort and stays #1 next. Round 9 took rewrite-order item **auth/profiles**
(concrete OpenAPI delete of SiloAPI facades) because a full bridge migration
is multi-round.

### Build evidence (Round 9)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r9-profiles-build.log`) |
| DerivedData cleanup | Host policy blocks `rm -rf` DerivedData Products/Intermediates this session — reclaim manually if disk is tight |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`
   (and cold `APIv2Client+Collections` when tests retarget).
2. Finish clean-room auth: login / device login / token refresh (`TokenStore` +
   `HTTPClient` rewrite or replace); `refreshPerson` onto transport.
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 8 — collection mutations onto Kyro gate

### Inventory (measured at HEAD `3909222f`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **379,394** |
| **silo_derived** | **929 files / 301,193 lines (79.4%)** |
| **jon_original** | **206 files / 78,201 lines (20.6%)** |
| Round 8 HEAD | `3909222f` |
| `Networking/` still Silo-derived | **122 files / 32,887 lines** (SiloAPI collection mutation wrappers removed; cold `APIv2Client+Collections` kept for wire tests) |
| Files with `MediaServerGate.silo` | **42** |
| Literal `MediaServerGate.silo.` call sites | **~114** (unchanged vs Round 7; mutations left `.silo`) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~79% of app Swift lines. Round 8 does **not** claim license-free or “not a
fork.” Collection UI still uses transitional `UserCollection` /
`CollectionEditVersion` / `APIv2CollectionCapabilities` shapes; mutation HTTP
is clean-room transport. Branding polish (usage strings → **Kyro X**) is
**not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Capabilities | `MediaServerGate.collectionCapabilities` → `GET /api/v2/collections/capabilities` |
| Create collection / group | `POST /api/v2/collections`, `POST /api/v2/collections/groups` |
| Editor reads | Canonical GET + strong `ETag` → `CollectionEditVersion` |
| Move / rename / delete | `PATCH`/`DELETE` with `If-Match` via `SiloWireHTTP.collectionExchange` |
| Call sites | `CollectionsViewModel` (no `SiloAPI` dependency) |
| **Deleted** | `SiloAPI` collectionCapabilities / create / editor / move / rename / delete (+ group variants) |
| Left cold | `APIv2Client+Collections` for `CollectionsV2Tests` only |
| Branding | Local-network usage strings → **Kyro X** |

### Build evidence (Round 8)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r8-collections-mut-build.log`) |
| DerivedData cleanup | Host policy blocks `rm -rf` DerivedData Products/Intermediates this session — reclaim manually if disk is tight |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`
   (and cold `APIv2Client+Collections` when tests retarget).
2. Clean-room auth / login / token refresh (`TokenStore` + `HTTPClient`).
3. Playback prepare / progress (`/api/v2/playback/*`).
4. Live TV contracts behind capability flags.
5. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 7 — collections reads onto Kyro gate (+ Kyro X branding)

### Inventory (measured at HEAD `64559471`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **379,065** |
| **silo_derived** | **929 files / 301,241 lines (79.5%)** |
| **jon_original** | **206 files / 77,824 lines (20.5%)** |
| Round 7 HEAD | `64559471` |
| Branding commit | `30a5e3a5` (display/chrome only; does **not** reduce derived %) |
| `Networking/` still Silo-derived | **122 files / 32,933 lines** (SiloAPI collections read wrappers removed) |
| Files with `MediaServerGate.silo` | **42** (mutations/capabilities still on `.silo`) |
| Literal `MediaServerGate.silo.` call sites | **~114** (−3 vs Round 6 ~117) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~80% of app Swift lines. Round 7 does **not** claim license-free or “not a
fork.” Collections UI still caches transitional `LibraryCollectionsResponse` /
`CollectionsResponse` / `CatalogResponse` shapes; fetch paths for those reads
are clean-room transport. Branding to **Kyro X** is required product chrome and
is **not** counted as clean-room ownership progress.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Library Collections tab | `MediaServerGate.libraryCollections` → `SiloCatalogTransport.libraryCollectionsDocument` (`GET /api/v2/library/{id}/collections`) |
| Personal collections list | `MediaServerGate.personalCollections` → `GET /api/v2/collections` |
| Personal collection items | `MediaServerGate.collectionItems` → catalog pages `source=user_collection` |
| Call sites | CollectionsView / CollectionDetailView / TVLibraryCollectionsView / CollectionsViewModel load / SettingsBackupRemote |
| **Deleted** | `SiloAPI.libraryCollections`, `collectionItems`, `collections()` |
| Left on SiloAPI | Collection mutations + `collectionCapabilities` (create/edit/delete/move/groups) |
| Branding (parallel) | `AppBrand.name` / display names / widgets → **Kyro X** |

### Build evidence (Round 7)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r7-collections-build.log`) |
| DerivedData cleanup | Host policy blocks `rm -rf` DerivedData Products/Intermediates this session — reclaim manually if disk is tight (~26 GiB free after builds) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`.
2. Collection mutations + `collectionCapabilities` onto clean-room transport
   (reads already migrated).
3. Clean-room auth / login / token refresh (`TokenStore` + `HTTPClient`).
4. Playback prepare / progress (`/api/v2/playback/*`).
5. Live TV contracts behind capability flags.
6. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 6 — browse / item detail / catalog paging / seasons / watch onto Kyro gate

### Inventory (measured at HEAD `e91b1881`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **378,997** |
| **silo_derived** | **929 files / 301,272 lines (79.5%)** |
| **jon_original** | **206 files / 77,725 lines (20.5%)** |
| Round 6 HEAD | `e91b1881` |
| `Networking/` still Silo-derived | **122 files / 32,964 lines** (SiloAPI catalog/detail methods removed) |
| Files with `MediaServerGate.silo` | **42** (−13 vs Round 5) |
| Literal `MediaServerGate.silo.` call sites | **~117** (−48 vs Round 5 ~165) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~80% of app Swift lines. Round 6 does **not** claim license-free or “not a
fork.” Browse/Detail still render transitional `ItemDetail` / `CatalogListPage` /
`BrowseItem` shapes; fetch paths for those slices are clean-room transport.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Catalog paging | Browse / History / Person / Collections / Section catalogs → `MediaServerGate.catalogPage` / `nextCatalogPage` via `SiloCatalogTransport` |
| Item detail | Detail / Player / Control / Downloads / Letterboxd → `MediaServerGate.itemDetail` |
| Seasons / episodes | Detail / Player / Notifications / Downloads → `MediaServerGate.seasons` / `episodes` documents |
| Library sections | Prefetcher / Settings backup → `MediaServerGate.librarySections` |
| Watch detail | Detail / PlaybackSessionBridge / Player → `MediaServerGate.watchDetail(contentId:)` |
| Pool | `MetadataRequestPool` retargeted to `SiloCatalogTransport` |
| **Deleted** | `SiloAPI.catalogPage`, `nextCatalogPage`, `itemDetail`, `seasons`, `episodes`, `watchDetail`, `librarySections` |
| Tests | ArtworkSizing / CatalogPaging / LibraryBrowse / LibraryDetailScope / BrowseViewModel retargeted to `APIv2Client` helpers |

### Build evidence (Round 6)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r6-catalog-build.log`) |
| DerivedData cleanup | Attempted after verify; `rm -rf` Products/Intermediates blocked by host policy this session — reclaim manually if disk is tight |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Drop transitional `ItemDetail` / `CatalogListPage` / `SectionsResponse` /
   `legacyBrowseCard` bridges when Browse/Detail/Home/Search UI speak
   `KyroMediaItem` / `KyroHomeRow` natively; shrink cold `APIv2Catalog*`.
2. Collections tab (`libraryCollections` / `collectionItems`) if still on `.silo`.
3. Clean-room auth / login / token refresh (`TokenStore` + `HTTPClient`).
4. Playback prepare / progress (`/api/v2/playback/*`).
5. Live TV contracts behind capability flags.
6. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 5 — home / libraries / search onto Kyro gate (delete SiloAPI home+libraries)

### Inventory (measured at HEAD `0a392f02`)

Classification unchanged (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **378,692** |
| **silo_derived** | **929 files / 301,397 lines (79.6%)** |
| **jon_original** | **206 files / 77,295 lines (20.4%)** |
| Round 5 HEAD | `0a392f02` |
| `Networking/` still Silo-derived | **122 files / 33,088 lines** (SiloAPI home/libraries methods removed) |
| Files with `MediaServerGate.silo` | **55** |
| Literal `MediaServerGate.silo.` call sites | **~165** (−11 vs Round 4 inventory of ~176) |
| Files with literal `SiloAPI.shared` | **3** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~80% of app Swift lines. Round 5 does **not** claim license-free or “not a
fork.” Home/Search still cache or render transitional `SectionsResponse` /
`BrowseItem` shapes; fetch paths for those slices are clean-room transport.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Home fetch | `StartupContentPrefetcher` / Player / debug → `MediaServerGate.homeSections()` via `SiloCatalogTransport.homeSectionsDocument` |
| Libraries list | Prefetcher / CreateProfile / Settings backup → `MediaServerGate.librariesList()` |
| Title search | `SearchViewModel` + debug search → `MediaServerGate.searchPage` + `legacyBrowseCard` |
| Gate / client | `homeSectionsDocument`, `librariesDocument`, `searchPage` / `KyroCatalogPage` |
| Wire | Richer home/catalog card fields; sections decode with artwork URL resolution |
| **Deleted** | `SiloAPI.homeSections`, `SiloAPI.libraries` |
| Tests | HomeSections / SectionRowLimit / ArtworkSizing / Profiles libraries retargeted off deleted facade |

### Build evidence (Round 5)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — generic iOS `CODE_SIGNING_ALLOWED=NO` → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r5-catalog-build2.log`) |
| DerivedData cleanup | Removed Kyro iOS `Build/Products` + `Intermediates.noindex` after verify |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate Browse / ItemDetail / catalog paging / library sections off
   `MediaServerGate.silo`; delete cold `SiloAPI.catalogPage` / `itemDetail` /
   seasons-episodes wrappers and shrink `APIv2Catalog*` once cold.
2. Drop transitional `SectionsResponse` / `legacyBrowseCard` bridges when Home
   and Search UI speak `KyroHomeRow` / `KyroMediaItem` natively.
3. Clean-room auth / login / token refresh (`TokenStore` + `HTTPClient`).
4. Playback prepare / progress (`/api/v2/playback/*`, `/api/v2/watch/*`).
5. Live TV contracts behind capability flags.
6. `SiloControl*` / Bonjour → adapter or optional plugin.

---

## Round 4 — personal lists + similar rails onto Kyro gate (delete cold APIv2)

### Inventory (measured at HEAD `967c314c`)

Classification unchanged from Round 3 (path / lineage based):

| Class | Rule |
| --- | --- |
| `jon_original` | `Kyro/`, `MediaServer/`, `KyroTheme/`, clean-room `SiloAdapter/` |
| `silo_derived` | Present at `23faab33` **or** classic Silo Apple trees (`Networking/`, `Screens/`, …) |

| Metric | Value |
| --- | ---: |
| Swift files under `iosApp/iosApp` | **1135** |
| Total lines | **378,381** |
| **silo_derived** | **929 files / 301,381 lines (79.7%)** |
| **jon_original** | **206 files / 77,000 lines (20.3%)** |
| Round 4 HEAD | `967c314c` |
| `Networking/` still Silo-derived | **122 files / 33,107 lines** (−2 files vs Round 3) |
| Files with `MediaServerGate.silo` | **55** (−3 vs Round 3) |
| Files with literal `SiloAPI.shared` | **4** |

**License obligation:** AGPL-3.0-or-later (+ App Store exception) **still applies**
to ~80% of app Swift lines. Round 4 does **not** claim license-free or “not a
fork.” Screens under `Screens/` remain classified `silo_derived` even when their
fetch path uses the clean-room gate; progress shows mainly as deleted
`Networking/` surface and fewer `MediaServerGate.silo` call sites.

### Clean-room slice landed

| Change | Detail |
| --- | --- |
| Favorites / Watchlist UI | Load via `MediaServerGate.favoriteItems()` / `watchlistItems()` → `KyroMediaItem` |
| Phone + tvOS Similar rails | `MediaServerGate.similarItems` → `KyroMediaItem` / `SimilarPosterItem` |
| Wire/domain expansion | Overlay + thumbhash + ratings on `SiloWireCatalogItem` / `KyroMediaItem` |
| **Deleted** | `SiloAPI.favorites` / `watchlist` / `recommendationsSimilar` |
| **Deleted** | `APIv2Client.similarCards`, `APIv2Client+PersonalLists.swift`, `APIv2PersonalListModels.swift` |
| Tests | Personal-list + similar coverage moved to wire decode / remaining discover paths |

### Build evidence (Round 4)

| Check | Result |
| --- | --- |
| `xcodegen generate` | OK — `Kyro.xcodeproj` |
| Unsigned iOS | **PASS** — `CODE_SIGNING_ALLOWED=NO` generic iOS → `** BUILD SUCCEEDED **` (log `/tmp/kyro-ios-r4-personal-build.log`) |
| DerivedData cleanup | Removed Kyro iOS `Build/Products` + `Intermediates.noindex` after verify (~2 GiB freed with tvOS cleanup) |
| Simulator / IPA / push / main | **Not run / not done** |

### Next rewrite slices (largest / most central first)

1. Migrate home / libraries / search / detail off `MediaServerGate.silo` onto
   `MediaServerGate` / `KyroMediaItem` (still the largest remaining catalog
   consumers: Browse, ItemDetail, StartupContentPrefetcher, Search).
2. Delete cold `SiloAPI` catalog / home / detail methods and shrink `APIv2Catalog*`
   once those call sites go cold.
3. Clean-room auth / login / token refresh (`TokenStore` + `HTTPClient` still
   Silo-derived).
4. Playback prepare / progress (`/api/v2/playback/*`, `/api/v2/watch/*`).
5. Live TV contracts behind capability flags.
6. `SiloControl*` / Bonjour → adapter or optional plugin.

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
