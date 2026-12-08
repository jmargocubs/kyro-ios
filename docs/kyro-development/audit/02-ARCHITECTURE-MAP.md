# 02 · Architecture and dependency map

Source-based, at `95124569`. Diagrams use Mermaid (GitHub renders them).

## 1. Layers

```mermaid
flowchart TB
  subgraph Shell["Shell (iPhone)"]
    Rooms["Rooms tab bar + section switcher<br/>Kyro/Rooms"]
    Standard["Standard tabs (Build 166)<br/>Kyro/Shell, ContentView"]
    Sidebar["Sidebar<br/>KyroSidebarView"]
    Nav["KyroGlobalNavigationStore<br/>AppRouter"]
  end
  subgraph Features
    Media["Silo media<br/>Screens/*"]
    Live["Live TV<br/>LiveTV/*"]
    Sports["Sports Hub<br/>Kyro/Sports"]
    Radio["Radio<br/>Kyro/Radio"]
    Pods["Podcasts<br/>Kyro/Podcasts"]
    LB["Letterboxd<br/>Kyro/Social"]
  end
  subgraph Playback
    VOD["AetherPlaybackController<br/>PlayerViewModel"]
    LTV["LiveTVPlayerSession<br/>LiveTVPlaybackController<br/>AetherLiveTVEngine"]
    RadioP["KyroRadioPlayer (AVPlayer)<br/>KyroIPTVAudioEngine (Aether)"]
    PodP["KyroPodcastPlayer (AVPlayer)"]
    Arb["SharedNowPlayingArbiter<br/>KyroPlaybackExclusivity"]
    PiP["PictureInPictureCoordinator"]
  end
  subgraph Data
    API["SiloAPI / APIv2Client / HTTPClient"]
    Cat["Live TV catalog SQLite"]
    EPG["EPG SQLite + XMLTV parser"]
    Defaults["UserDefaults stores"]
    KC["Keychain"]
  end
  Shell --> Features
  Media --> VOD --> API
  Live --> LTV
  Sports --> LTV
  Radio --> RadioP
  Pods --> PodP
  LB --> API
  Live --> Cat & EPG & KC
  VOD & LTV & RadioP & PodP --> Arb
  VOD & LTV --> PiP
```

## 2. Live TV playback ownership (Build 14)

```mermaid
flowchart LR
  Views["Player surfaces<br/>full screen, landscape, portrait watch,<br/>inline Live TV, Sports inline"] -- host surface only --> Engine
  Service["LiveTVService (sole owner)"] --> Session["LiveTVPlayerSession (one, lazy)"]
  Session --> Controller["LiveTVPlaybackController<br/>stopped/connecting/playing/<br/>buffering/paused/failed"]
  Session --> Engine["AetherLiveTVEngine<br/>(one AetherEngine, reused)"]
  Service --> Archive["LiveTVArchiveCenter<br/>URL builder, panel clock, verification"]
  Service --> Seeks["LiveTVArchiveSeekCoordinator"]
  SportsC["KyroSportsPlaybackCoordinator"] -- KyroSportsPlaybackDriving --> Service
  Engine -- playbackPhase, liveSourceReset,<br/>first frame, seek events --> Session
```

Key properties, all protected by Build 14 host checks:

- One `LiveTVPlayerSession`, one engine, at most one provider connection across live, archive,
  quality switch and Sports (`LiveTV/LiveTVModels.swift:1825`).
- Engine events carry the load generation; stale ones are dropped.
- Engine-originated pauses are accepted without an echo; at most three bounded resumes per ten
  minutes (`LiveTVModels.swift:1425-1700`).
- Archive seeking is a separate, engine-free coordinator (`LiveTV/Archive/LiveTVArchivePlayback.swift:178`).
- The engine seam is a protocol (`LiveTVEngineDriving`, `LiveTVModels.swift:888`). Picture in
  Picture is not behind that seam: `Screens/Player/iOS/PictureInPictureCoordinator.swift:18` binds
  an `AetherEngine` directly.

## 3. Audio session and system media ownership

| Owner | Exclusivity source | Now Playing / remote commands |
|---|---|---|
| Silo video | `.video` | `AetherVideoNowPlayingCoordinator` through the arbiter |
| Audiobook / music | `.audiobook` | `AudioNowPlayingCoordinator` through the arbiter |
| Live TV and Sports | `.liveTV` | None. Live TV does not own Now Playing |
| Radio and IPTV music | `.radio` | `KyroRadioPlayer` through the arbiter |
| Podcasts | `.podcast` | `KyroPodcastPlayer` through the arbiter |

`KyroPlaybackExclusivity.begin` (`Kyro/Radio/KyroRadioPlaybackMachine.swift:276-284`) only asks
others to yield when radio or podcasts are involved. Video, audiobook and Live TV keep "their
existing rules with each other", which are not centralised. See finding P-09.

## 4. Navigation

- `KyroGlobalNavigationStore` holds the selected destination; Rooms maps every room section onto
  it (`KyroRoomsStore.applyLayout`), so links, widgets and shelves keep working in both layouts.
- `MainTabView` in `ContentView.swift` (4,815 lines) still owns the navigation stack, sidebar,
  header and player accessory for both layouts.
- Three iPhone shells exist in code: Rooms (official), Standard (Build 166 tabs), and the pre-Build
  27 shell behind `kyro.navigation.legacyShell`. iPad uses the older sidebar layout.

## 5. Build configuration map

| Setting | Committed default | Official Rooms build |
|---|---|---|
| Bundle ID | `com.cubbiestream.kyro` | `com.cubbiestream.kyro.rooms` |
| Version | 1.0.167 (167) | 1.0.166 (N) |
| App group, keychain group, URL scheme, backup UTI, BG prefix | `kyro` values | `.rooms` values |
| Compilation conditions | `DEBUG` in Debug | `KYRO_ROOMS_EXPERIMENTAL` |
| Build channel | `release` | `sideload` |
| Source URL (`SILO_SOURCE_URL`) | empty | not set |

The official identity exists only in the release script's command line, not in tracked files.
See finding TD-01.

## 6. Dependency map

```mermaid
flowchart LR
  App["Silo.app (Kyro X)"] --> AE["AetherEngine f470d8dc<br/>+ Kyro patches (audio-only PCM,<br/>Music Choice video)"]
  AE --> FF["FFmpegBuild 3.12.1<br/>9 dynamic AetherLib* frameworks"]
  AE --> Dovi["LibDovi (static)"]
  App --> Nuke["Nuke / NukeUI 13.2"]
  App --> ASS["SwiftAssRenderer 1.3.1"] --> Libass["SwiftLibass 1.4.0<br/>static libass, FreeType, FriBidi,<br/>HarfBuzz, Fontconfig, libpng"]
  App --> Ext["Extensions: NotificationService,<br/>DownloadsActivity, KyroWidgets"]
```

Version gaps (checked 2026-12-08 with `gh api`, read only):

- Upstream AetherEngine latest release 7.79.1 (2026-12-07). The pin is 7.56.0 plus `main` through
  `a6fbf0a1` (around 2026-11-20): about 23 releases behind.
- Silo's AetherEngine fork `main` is 14 commits ahead of the pinned `f470d8dc`.
- Silo Apple upstream: last merged 2026-11-23.
