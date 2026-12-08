# 01 · Application inventory

Kyro X iOS at `95124569` (`kyro/ios`, tag `kyro-ios-v1.0.166-build14-dev`), audited 2026-12-08.
Source read plus the Build 14 release archive in `artifacts/build14-release.O7IW1k/` (read only).
Nothing was built, launched or installed for this inventory.

## 1. What ships

| Item | Value | Evidence |
|---|---|---|
| Official identity | `com.cubbiestream.kyro.rooms`, 1.0.166 (14), iOS 18.0, arm64, unsigned | `artifacts/build14-release.O7IW1k/provenance.json` |
| How that identity is produced | Command-line overrides on `xcodebuild archive` (`SILO_IOS_BUNDLE_ID`, `SILO_APP_GROUP`, keychain group, URL scheme `kyrorooms`, `KYRO_ROOMS_EXPERIMENTAL`) | `artifacts/build14-release.O7IW1k/archive.log` (first `xcodebuild` line) |
| What the committed project builds by default | `com.cubbiestream.kyro`, 1.0.167 (167): the Legacy Migration identity | `iosApp/project.yml` (`MARKETING_VERSION: "1.0.167"`), `iosApp/Signing/Silo.xcconfig` |
| App size | 115 MB unpacked, 50,060,146-byte IPA, 57 MB main executable | Build 14 archive |
| Embedded frameworks | Nine `AetherLib*` FFmpeg dynamic frameworks (11 MB) | `Silo.app/Frameworks/` |
| App extensions | `SiloNotificationService`, `SiloDownloadsActivity` (Live Activity), `KyroWidgets` | `Silo.app/PlugIns/`, `project.yml` |
| Background modes | audio, fetch, processing, remote-notification | Build 14 `Info.plist` |
| BG task identifiers | downloads-refresh, podcasts-refresh, notifications-refresh, downloads.continued.*, and a stale `com.continuum.play.downloads-refresh` | `iosApp/iosApp/Info.plist:10` |
| Codebase | 1,117 Swift files, about 371,000 lines (all platforms); 471 XCTest files (152,000 lines) | `fd`/`wc` on `iosApp/iosApp`, `iosApp/Tests` |

The repository also holds the tvOS (`SiloTV`, Top Shelf) and macOS (`SiloMac`) targets. They share
much of `iosApp/iosApp/`. tvOS is out of scope for this audit and was not changed.

## 2. Origin of the code

Kyro is a fork of the AGPL-3.0 Silo Apple client (`Silo-Server/silo-apple`). Shared base
`ec9c9b46` (2026-10-24); last upstream merge `d9bbdc77` (2026-11-23), recorded in
`docs/kyro-upstream-integration.md`. Roughly: Silo owns the media-server experience (Movies,
Series, detail, player, downloads, requests, watch party, profiles, settings infrastructure);
Kyro added Live TV, Sports Hub, Radio, Podcasts, Letterboxd, Rooms, widgets, notifications,
backup and migration.

| Area | Owner | Folder | Lines (approx.) |
|---|---|---|---|
| Silo player and playback | Silo (Kyro edits) | `Screens/Player/` | 58,600 |
| Detail, browse, search, home, settings, auth | Silo (Kyro edits) | `Screens/*` | 67,000 |
| Networking (APIv2, HTTP, realtime) | Silo | `Networking/` | 33,200 |
| Downloads | Silo | `Downloads/` | 15,500 |
| Live TV (catalog, EPG, guide, player, archive) | Kyro | `LiveTV/` | 29,200 |
| Sports Hub | Kyro | `Kyro/Sports/` | 19,000 |
| Radio | Kyro | `Kyro/Radio/` | 16,600 |
| Podcasts | Kyro | `Kyro/Podcasts/` | 16,500 |
| Settings, backup, migration | Kyro | `Kyro/Settings/`, `Kyro/Migration/` | 5,500 |
| Shell, Rooms, navigation | Kyro | `Kyro/Shell/`, `Kyro/Rooms/`, `Kyro/LiveTVNavigation/` | 5,400 |
| Letterboxd | Kyro | `Kyro/Social/` | 1,600 |
| Notifications, widgets, Siri | Kyro | `Kyro/Notifications/`, `Kyro/Widgets/`, `Siri/` | 4,400 |

## 3. Primary navigation (official Rooms experience)

Rooms is active when the build defines `KYRO_ROOMS_EXPERIMENTAL` and the device is an iPhone
(`Kyro/Rooms/KyroRooms.swift`, `KyroRoomsPreferences.defaultLayout`;
`KyroRoomsStore.isSupported = KyroUnifiedNavigation.isActive`).

| Room | Sections (header switcher) | Notes |
|---|---|---|
| Home | Home | Customizable shelves (`Kyro/Home/`) |
| Watch | For You, Movies, Series | Silo server libraries; pages kept alive between switches |
| Live | Live TV, Sports | Page rebuilt on each switch, which stops inline playback |
| Listen | Radio, Podcasts | Pages kept alive |
| Search (system tab) | Movies, series, people, channels, programmes, games, podcasts, stations | `Kyro/Rooms/KyroRoomsSearch.swift` |

Sidebar groups (`KyroRoomSidebarGroup.groups`): Home and Search; Watch (For You, Movies, Series,
Favorites, Calendar, Requests, Watch Party, Letterboxd, server libraries); Live; Listen; Kyro X
(Downloads, Settings). Any optional section can be hidden in Settings › Layout without deleting
data.

## 4. Secondary screens and settings (iPhone)

- **Silo media:** item detail (movie, series, season, episode, person, collection, box set),
  audiobook detail and player, music/audio player, Calendar, Requests (TMDB-backed), Watch Party,
  Profiles and accounts, Servers, Onboarding and sign-in, Shuffle, Recommendations, Personal.
- **Live TV:** provider setup (Xtream and M3U), Home, Guide, Category browser, portrait watch
  screen with programme timeline, full-screen and landscape player, quality selector, Live TV
  Settings, Live TV Diagnostics (catch-up capability, Prepare Playback Diagnostics).
- **Sports Hub:** Live Now, schedule by date, event preview (pregame, box score, stats, tennis
  context), Other Streams sheet, inline player, Sports Settings, match report diagnostics.
- **Radio:** Discover, Library, collections, genres, custom sources, Now Playing (vinyl and modern
  themes), equalizer and effects, song recognition (opt-in, ShazamKit), statistics, Music Sources.
- **Podcasts:** Discover (charts, networks, collections, region), Library (shelves, playlists, Up
  Next), episode detail, automation (autoplay, refresh, downloads), audio effects and skipping,
  statistics, settings hub.
- **Letterboxd:** sidebar page with friends' activity and reviews (RSS).
- **Kyro X settings:** Layout (Rooms features), Appearance, Navigation, Playback start orientation,
  Notifications, Widgets, Settings Backup (`.kyrosettings`), Migration backup (`.kyromigration`),
  Send to Apple TV pairing, Acknowledgements and legal.

## 5. Media playback types

| Media | Engine | Owner object |
|---|---|---|
| Silo movies and episodes | AetherEngine (native loopback HLS or software) | `Screens/Player/AetherPlaybackController.swift`, `PlayerViewModel.swift` |
| Silo audiobooks and music | AetherEngine audio path | `Screens/Audio/AetherAudioPlaybackController.swift` |
| Live TV, catch-up, Start Over | One AetherEngine for the whole Live TV session | `LiveTV/LiveTVModels.swift` (`LiveTVPlayerSession`), `LiveTV/LiveTVPlayerView.swift` (`AetherLiveTVEngine`) |
| Sports Hub events | The same Live TV session | `Kyro/Sports/Playback/KyroSportsPlaybackCoordinator.swift` |
| Internet radio | AVPlayer | `Kyro/Radio/KyroRadioPlayer.swift` |
| IPTV music (SiriusXM, Music Choice, Stingray channels in the IPTV lineup) | AetherEngine audio-only | `Kyro/Radio/KyroIPTVAudioEngine.swift` |
| Podcasts | AVPlayer with an audio tap | `Kyro/Podcasts/KyroPodcastPlayer.swift` |
| Detail-page theme music | AVPlayer | `Screens/Detail/ThemeMusic/AVThemeAudioOutput.swift` |

## 6. Persistence

| Store | Kind | Contents |
|---|---|---|
| Keychain (`SharedKeychain`) | Keychain, `AfterFirstUnlock` | Silo tokens, Live TV provider secrets (`KeychainLiveTVSecretStore`) |
| Live TV channel catalog | SQLite, file protection `completeUntilFirstUserAuthentication`, excluded from backup | Channels, categories, stream URLs (which embed Xtream credentials) |
| EPG cache and index | SQLite plus files, protected, excluded from backup | Guide data, programme search index |
| Podcasts library | One JSON blob in UserDefaults (`kyrox.podcasts.library.v1`), max 150 shows | Subscriptions, history, queue |
| Podcast and radio statistics | SQLite (`KyroPodcastActivity/Activity.sqlite3`, `KyroRadioActivity/daily-v1.sqlite`), excluded from device backup | Listening activity |
| Feeds, artwork | Caches (Nuke disk cache, feed JSON) | Re-downloadable |
| Preferences | UserDefaults: about 83 distinct `kyro.`/`kyrox.` keys | Layout, Live TV, Sports, Radio, Podcasts, Letterboxd |
| Lifecycle journal | Text file, 192 KB rotated | Redacted playback and provider events |
| Settings backup / migration | `.kyrosettings`, encrypted `.kyromigration` | Exported by the user |

## 7. External integrations

| Service | Use | Key |
|---|---|---|
| Owner's Silo server | Library, playback sessions, search (Meilisearch ranking), requests, realtime | Account |
| IPTV provider (Xtream or M3U) | Channels, live streams, archives (`/timeshift/...`), short EPG | Provider account |
| XMLTV | Guide | Provider or URL |
| ESPN site API, Sleeper, TheSportsDB, theScore, WTA, TennisMyLife, news RSS | Sports data | None (public endpoints, per the owner's personal-use policy) |
| Radio Browser, iHeart, xmplaylist | Stations and now-playing | None |
| Apple iTunes Search, Apple Podcasts charts | Podcast discovery, artwork | None |
| ShazamKit | Opt-in song recognition | System |
| Letterboxd RSS | Friends' activity | None |
| `jmargocubs.github.io/feather-apps/source.json` | In-app release alerts | None |
| TMDB (via server), DiceBear | Artwork, avatars | Via server / none |

## 8. Dependencies (shipped)

AetherEngine (Silo fork `f470d8dc` plus two Kyro patches, LGPL-3.0 with exception), FFmpegBuild
3.12.1 (LGPL-2.1 FFmpeg 8.1.3, dav1d, zimg, libzvbi), LibDovi (MIT, static), Nuke/NukeUI 13.2
(MIT), SwiftAssRenderer 1.3.1 and SwiftLibass 1.4.0 (MIT bindings over static libass, FreeType,
FriBidi LGPL-2.1, HarfBuzz, Fontconfig, libpng), ThumbHash (MIT, adapted), Telly XMLTV code (MIT,
adapted). Lock: `iosApp/Silo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

## 9. Status of functionality

| Status | Items |
|---|---|
| Active and accepted on device | Rooms shell, Live TV live playback, catch-up seeking (Build 14), PiP minimize/restore, Stop, Radio, Podcasts, Silo playback, Letterboxd (Build 10), Live TV search ranking |
| Active, awaiting device acceptance | Sports Hub unexpected-pause fix (Build 14) |
| Incomplete | Live rewind from the player, Start Over in the player, M3U catch-up (advertised only, `LiveTVArchiveSupport.isPlaybackImplemented`), local DVR (engine capable, unused), iPad Rooms |
| Suspended | Podcast Trim Silence (since Build 161, `PodcastTrimSilence.isSuspended`) |
| Experimental, opt-in | Music Choice screen-text metadata (`Kyro/Radio/KyroMusicChoiceOCR.swift`), song recognition |
| Unverified on device | Remote push notifications under sideload signing; local notifications are the working path |
| Retained legacy | Standard (Build 166) tab layout, selectable in Settings › Layout; pre-Build 27 iPhone shell behind `kyro.navigation.legacyShell`; Debug-only routes (`KyroDebug*Route.swift`, all `#if DEBUG`) |
| Duplicated by design | Five playback owners (section 5), coordinated by `SharedNowPlayingArbiter` and `KyroPlaybackExclusivity` |
| Out of scope here | tvOS, macOS |
