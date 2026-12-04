# Kyro X Rooms Experimental 3: regression fixes

Scope: `kyro/design-lab` at `13769922`. The stable Build 166 comparison is
`kyro/ios-recovered` at `bae402da`. No stable or tvOS branch changes.

## Home and details

- `128026b8` introduced the Rooms-only Resume/Details hero and removed its
  first item from Continue Watching. Restore the stable feed's normal leading
  row, spacing, shelf ordering, opt-ins and quick-add cards. Keep explicit
  Home customizations and Rooms visibility/navigation. Keep the Home row reuse
  and refresh changes from `d00c0e71`.
- Since `3651342e`, Home attached the native detail zoom source to the whole label, including
  captions; Library's MediaCard attaches it to the poster. Home now anchors
  the same native route on the artwork, without changing detail or Library.
  This addresses a source geometry mismatch; motion and scroll position still
  need testing on the phone.

## Sports

The ESPN adapter and store at `13769922` and the stable comparison use the
same endpoints, parameters, and timeouts. A Mac probe of the identical
dated requests returned HTTP 200 for NFL, NBA, FBS, both college basketball
leagues, MLB, NHL, ATP and WTA on both December 3 and December 5, 2026.
This does not reproduce the original phone session or prove what status it
received. An empty 200 scoreboard is not a transport failure.

The app did have defects: explicit FBS dates could return the undated current
week; a failed day could be recorded as loaded; partially loaded windows could
mark unknown dates as covered; a superseded browse batch could continue
starting work; and a cancelled coalesced caller could leave the same request
twice. The fix preserves partial results and visible errors, does not mark an
unconfirmed day complete, and retries only transient HTTP 429/503 once when
the server permits a short wait. Explicit dates retain local-day filtering
over overlapping Eastern scoreboard days. No scores are fabricated.

## Backup and isolation

The accepted unified backup (`547a16d0`, Build 127 device acceptance) separates
server-scoped writes from local settings. The message that nine synced settings remained restored reflected
successful server writes followed by a local failure. It was not evidence of
a shared app sandbox. The synced restore point remains separate and can be
rolled back while connected to the original server/profile.

The local applier compared merges against the incoming backup instead of the
destination result, and tried to undo them by merging an older subset back in.
Podcast marks also compared dependent row order even though mark timestamps
are not transferred. Merges now journal and verify their expected destination
values, and reverse portable changes without copying private data. Podcast
progress writes for restore drain the checkpoint queue; routine playback
checkpoints still use the deferred path introduced in `e63c52c4`.

Podcasts and Internet Radio use app-local defaults and files for these
settings (podcast feed and position files, Radio source caches); the file
backup does not migrate their stores or a SQLite schema. Live TV indexes and
guide data are rebuilt from configured providers, not restored from the
backup. Rooms retains its distinct App Group, Keychain namespace, Live TV
Keychain service and bundle identity. Neither variant reads the other's
containers or credentials.

| Data | Standard backup |
| --- | --- |
| Podcasts | Public subscriptions, saved episodes, progress/played status, portable listening marks, playlists and preferences. No private feeds, listening history/statistics, download files or feed cache. |
| Radio | Public Radio Browser favorite and collection references, preferences, and custom source names/refresh choices. No custom feed/guide/logo addresses, provider-bound station/channel choices, listening history or statistics. New custom entries are disabled until configured locally. |
| Live TV | Eligible layout/guide/category preferences. No provider configuration, playlist addresses, credentials, provider-specific favorites or catalog databases. |
| Account and device state | Unified synced settings are scoped to the matching server/profile. No raw account credentials, session tokens, pairing material, push registration, diagnostic data or caches. |

The portable audio lists are bounded: up to 150 podcast subscriptions, 200
saved/progress rows and 256 episode marks; 200 Radio favorites and 120 station
references across up to 20 Radio collections. These are not full library
archives.

For a readable interrupted journal, use **Backup & Restore → Roll Back
Interrupted Restore** before retrying the import. Do not delete the app.
Reconnect to the original server/profile if synced values need rollback.
If recovery still identifies unresolved settings, keep the restore point
and report the affected setting names, not backup contents or addresses.

### Proposal only: encrypted personal-build migration

Use a separate, opt-in format gated to personal builds. Document exactly what
is included and preview changes without echoing addresses or secrets. Encrypt
the entire payload before export with authenticated encryption and a reviewed
password KDF, using per-file salt and nonce and versioned parameters. Reject
wrong passwords and tampering before any write. Import only into the
destination's own stores and Keychain, with a recoverable transaction and
explicit credential opt-in. Never write plaintext temporary files or include
secrets in telemetry, logs, or the current unified format. Keep public builds
unable to export or import the secret-bearing format. No implementation is
included here.

## Changed sources and validation

- Home: `HomeView.swift`, `HomeFeedKit.swift`, `KyroHomeArrangement.swift`,
  `KyroHomeCustomizationView.swift`, `KyroHomeShelves.swift`; removed
  `KyroHomeHero.swift`.
- Sports: `ESPNAPIClient.swift`, `ESPNLeagueWindow.swift`,
  `KyroSportsHubStore.swift`.
- Backup: `SettingsBackupCore.swift`, `SettingsBackupRestore.swift`,
  `SettingsBackupModel.swift`, `KyroPodcastBackup.swift`,
  `KyroPodcastLibrary.swift`, `KyroPodcastListeningStatus.swift`,
  `KyroRadioBackupSettings.swift`, `KyroRadioCollections.swift`,
  `KyroRadioCustomSources.swift`.
- Regression coverage: Rooms, Build 128 Radio, Build 161 Podcasts and the
  ESPN league-window tests. The three host runners exercise live code using
  local fixtures and isolated defaults domains. No simulator is needed.

On iPhone, compare Home with the same stable library (including Continue
Watching), open and dismiss movie and series details from Home and Library,
and confirm both the vertical and rail positions stay put. Check individual
leagues and All Sports on December 3 and 5. Roll back the existing restore
before importing a fresh stable backup; verify portable data, local-only
data preservation, relaunch and Undo. These Apple-client paths do not
require server, Android, Roku or Web changes.


## Packaging (Build 3)

- Source tip: `2a3081cd` on `kyro/design-lab` (regression fixes `753f2bab` + Sports toggle compile fix).
- Unsigned IPA: `artifacts/kyro-rooms-exp3/Kyro-X-Rooms-iOS-v1.0.166-Build3-Unsigned.ipa`
- Size 49663730; SHA-256 `050ad7c2d6a379ba3a3cfc08865ea97941544928b81bbd065000179fec954b4a`
- Bundle `com.cubbiestream.kyro.rooms` 1.0.166 (3); min iOS 18.0; unsigned arm64
- Tag `kyro-rooms-ios-v1.0.166-build3-exp3`
- Catalog listing `Kyro X Rooms — Build 3`; feather-apps commit `7d447d68`
- Download: https://github.com/jmargocubs/Kyro/releases/download/kyro-rooms-ios-v1.0.166-build3-exp3/Kyro-X-Rooms-iOS-v1.0.166-Build3-Unsigned.ipa


## After Experimental 3 device testing

### Rollback that could never finish

The phone's journal was an Experimental 2 `rollbackIncomplete` point: one
original subscription before the restore, 19 incoming. Rollback kept shows
listened to since (correct), then required the library to equal the one-show
original, so it always failed. `podcasts.publicLibrary` now verifies the saved
library holds nothing another rollback pass would remove. Later history,
positions, saves, favorites and queued episodes keep their subscription.
A feed-refreshed title no longer protects an otherwise untouched import.
No journal migration is needed. A replay of copies of the phone's journal and
library cleared it, kept 9 subscriptions, 10 progress and 10 history rows, and
re-imported. The phone itself was not changed.

Re-importing lets the backup's progress overwrite newer local progress for the
same episode (unchanged merge behavior).

### Sports: unresolved

Directory and scoreboard requests to `site.api.espn.com` fail on the phone; NFL
survives through Sleeper. The on-screen "Scores are unavailable right now"
means a non-2xx status, which no build recorded. Rooms' URL cache has no ESPN
response. Stable Kyro X on the same phone has them, last dated December 2, so
it is not a same-day control. Mac probes return 200, including through
URLSession with a Rooms-like User-Agent. Directory code is identical to stable.
No cause is established and no request behavior changed.

Failed requests now write `sports request_failed status=… server=… host/path`
(or `urlerror=…`) to the lifecycle journal, without query strings.

### Home detail transitions

No new reproducible defect; unchanged.

### Sports cause, confirmed by the owner on device

ESPN's API answers "Access Denied" on the iPhone with the VPN connected and
returns MLB team JSON with it disconnected. This supersedes "unresolved" above.
No Sports or networking change was made; the failure logging stays.

## Packaging (Experimental 4, Build 4)

- Source: `ff48f0a1` on `kyro/design-lab`
- Unsigned IPA: `artifacts/kyro-rooms-exp4/Kyro-X-Rooms-iOS-v1.0.166-Build4-Unsigned.ipa`
- Size 49665087; SHA-256 `550c50081f881b09d3604b10b434657f8ea4d68a71c49579174e4bf3b09d7744`
- Tag `kyro-rooms-ios-v1.0.166-build4-exp4`; feather-apps commit `898b5a22`

## After Experimental 4: podcast metadata, Radio, complete migration (uncommitted)

### Podcast artwork and publisher

Restore creates a subscription with only a feed address and title. A refresh
skipped feeds with a fresh cache, and loading that cache copied categories only.
On the test phone 7 of 19 subscriptions were bare although the cache held their
artwork and publisher. Loading a cached feed now fills empty fields, and
`hydrateMetadata()` runs after a restore and with the refresh coordinator (cache
first, then one fetch per show per launch). A portable restore no longer moves
episode progress backward.

### Radio

No code regression: Rooms uses the same Radio views as stable. Rooms had no Live
TV provider (SiriusXM and Music Choice collections come from its catalog), and
its iHeartRadio source was the disabled `example.invalid` placeholder that a
standard restore leaves. The configuration was never transferred.

### Complete migration backup

Personal builds only (`KYRO_ROOMS_EXPERIMENTAL` or `KYRO_PERSONAL_BUILD`), in
`Kyro/Migration/`. PBKDF2-SHA256 (600k) and AES-256-GCM. Import merges, deletes
nothing, has no Undo, and applies at the next launch from a staged copy
encrypted with a Keychain key. Server account sign-ins and other service keys
are not included. `.kyrosettings` is unchanged and travels inside the file.

Stable Kyro X cannot create this file: it needs the exporter ported to the
stable branch, which was not modified.

Checks: `scripts/run-migration-host-checks.sh`.
