# 05 · Media feature audit

Source-based unless marked **device** (owner acceptance records) or **host** (checks re-run on
2026-12-08). Finding IDs refer to `11-PRIORITIZED-FINDINGS.md`.

## 1. Live TV

**Overall:** the most engineered part of Kyro. Catalog import, search ranking and playback are
strong. The everyday gaps are time-shift (see 03) and the number of ways into the same channel.

| Topic | Assessment | Evidence |
|---|---|---|
| Provider setup | Xtream and M3U; secrets in the Keychain (`KeychainLiveTVSecretStore`, `LiveTVService.swift:2386`); provider sent to Apple TV through encrypted pairing | source |
| Channel loading | Streamed import into SQLite in batches with generation promotion; playlist refresh every 12 h; automatic retry every 5 min after failure (`LiveTVService.swift:209-211`) | source |
| Search | `LiveTVChannelRelevance` ranking, opt-in `ranked: true` for the Live TV tab and Search; host: 11 store checks, keystroke 44.7 ms over 10,001 candidates on the Mac. **Protect (W-06).** | host |
| Categories | Full-page category browser, pinning, hidden-category policy | source, device (Build 84) |
| Favorites, recently watched | Favorites in UserDefaults (`liveTV.favorites.v1`), Home shelves; recently watched store | source |
| Duplicates / quality versions | Quality variants found by strict name rules, one connection at a time when switching (`LiveTV/Archive/LiveTVQualityVariants.swift`) | source, Build 166 |
| EPG | XMLTV streaming parser (adapted from Telly), Xtream short EPG joined after tune (2.5 s wait), SQLite index and programme search | source |
| Guide | `LiveTVGuideView` (1,738 lines) with residency queue; earlier builds fixed scroll performance | source, device (Build 60/61) |
| Catch-up discovery | Advertised vs verified kept apart; diagnostics show counts | source |
| Channel switching | One engine, latest wins; fixture: 20 rapid switches, one engine, at most one connection | fixture |
| Playback quality and reliability | Build 14 accepted except Sports pause | device |
| Error presentation | Only first connection and real failures draw on the video; failure panel offers Retry / Watch Live | source, device |
| Accessibility | Controls carry labels and identifiers; the timeline START chip reads "Start Over" to VoiceOver while showing "START" (minor) | source |

**Improvement opportunities**

- **P-01 / P-02:** time-shift and Start Over in the player (owner-approved; see 03).
- **P-12:** M3U catch-up is advertised only (`LiveTVArchiveSupport.isPlaybackImplemented`,
  `LiveTVArchiveModels.swift:36`). Implement only if the owner's provider uses M3U.
- **M-08:** Live TV has several entry surfaces (Live TV Home, Guide, category browser, portrait
  watch screen, full screen, inline player, Sports inline). Behaviour is shared through one
  session, but chrome and gestures differ. A UI pass should align them, not add more.

## 2. Sports Hub

| Topic | Assessment | Evidence |
|---|---|---|
| Live Now, upcoming, discovery | ESPN site API primary for five leagues plus soccer and tennis sources; 45 s freshness (`KyroSportsHubStore.swift:66`) | source |
| Event-to-channel matching | `KyroSportsStreamMatcher` (1,256 lines) with evidence per row; ranking 114 checks pass (host). **Protect (W-07).** | host |
| Team and league matching, regional feeds | Listed-broadcaster channels offered separately with "no event evidence" | source |
| Quality ranking, reliability | Stream health: unstable-feed penalty (2 stalls in 2 h or 2 failures in 6 h; 2 clean starts recover) | source, memory of Build 10 work |
| Automatic fallback | At start only: 12 s per attempt, 30 s total budget (`KyroSportsPlaybackCoordinator.swift:151-153`). Extra matches are "never tried automatically" | source |
| Other Feeds | Top 5 or 10, backed up | source |
| Duplicates | Exact duplicates removed in ranking (`KyroSportsBroadcastRanking.swift:402`) | source |
| Incorrect matches | Real-lineup accuracy unmeasured; fixtures are synthetic (Build 10 note) | gap |
| Artwork, loading, navigation | Inline player appears after first motion; scoreboard cards | source |
| Playback ownership | Through the one Live TV session | source |

**Findings**

- **P-07 (research):** unexpected pause fixed in principle, not device-verified. Do not claim it.
- **P-08 (improvement):** a stream that dies mid-game falls back to the Live TV retune policy and
  then a failure panel; the next credible stream is not tried. A bounded mid-game failover (one
  automatic switch to the next verified or credible feed, logged, with the viewer's choice
  respected) would make Sports noticeably more reliable.
- **M-09 (research):** measure match accuracy on the real lineup on one busy Saturday: count
  wrong, missing and duplicate matches from the match report.

## 3. Movies and television (Silo)

Inherited from Silo and largely unchanged by Kyro. Accepted on device across many builds; Build 14
check 11 ("Movies and episodes play as before").

| Topic | Assessment |
|---|---|
| Home and Rooms | Rooms Home with customizable shelves; Watch room keeps pages alive between sections |
| Library, detail, seasons, episodes | Silo screens (`Screens/Detail/`, 18,800 lines); phone detail hero |
| Search | Server-ranked Meilisearch order preserved (Build 9, `BUILD9-MEILISEARCH-ORDER.md`); Rooms search keeps Live TV channel order (Build 10). **Protect.** |
| Continue Watching, history, favorites, collections | Server-backed |
| Resume, next episode, still-watching | `PlayerNextUpCompletionPolicy`, `PlayerStillWatchingGuard` |
| Subtitles, audio tracks | AetherEngine plus libass overlay; sidecar subtitles; track menus |
| Artwork | Shared Nuke pipeline with ThumbHash placeholders (W-11) |
| Error recovery | Silo's playback reconnect and start deadline |

**Opportunities (premium feel, no new features):** consistent loading skeletons between Kyro and
Silo pages; a single Continue Watching row that also shows Live TV catch-up position is **not**
recommended (mixes models). Keep the server as the source of truth; Kyro changes here raise
upstream merge cost (TD-03).

## 4. Podcasts

| Topic | Assessment |
|---|---|
| Subscriptions | Up to 150 shows in one UserDefaults JSON blob (`KyroPodcastLibrary.swift:261`, `maxShows = 150`) |
| Discovery | Apple charts, networks, collections, region; iTunes Search |
| Episodes, details | Episode detail page, listening status, New Releases filter |
| Downloads, offline | Podcast downloads with backup exclusion; automation (refresh, downloads, autoplay) |
| Progress, history, queue | Progress keys, history, Playlists and Up Next |
| Speed, skip | Effective skip intervals; chapter, manual, intro and outro skips |
| Background audio, Now Playing | `.longFormAudio`, arbiter-owned remote commands, next/previous mapped to skips; device-accepted (Build 157) |
| Artwork | Shared pipeline |
| Storage | Feed caches and downloads excluded from backup; activity SQLite excluded from device backup but included in `.kyromigration` |
| Backup | `.kyrosettings` portable library and progress; migration covers statistics |

**Findings**

- **M-01 (incomplete):** Trim Silence is suspended since Build 161 because it caused dropouts
  (`PodcastTrimSilence.isSuspended`). Either fix in the tap with a device test or remove the
  control.
- **M-02 (risk):** the whole library, history and queue are re-encoded into one UserDefaults value.
  At 150 shows with long histories this is a sizeable synchronous write on the main actor and a
  single point of corruption. Moving to a file or SQLite store with a migration is a contained
  improvement. Measure size on the owner's phone first.

## 5. Radio

| Topic | Assessment |
|---|---|
| Discovery and search | Radio Browser directory, genres, collections, iHeart directory, custom sources |
| Favorites, recents | Library with customizable sections |
| IPTV music | SiriusXM, Music Choice, Stingray channels from the IPTV lineup through AetherEngine audio-only (Kyro engine patch) |
| Metadata | ICY, ID3, iHeart now-playing, xmplaylist for SiriusXM channels, iTunes artwork; opt-in ShazamKit; Music Choice OCR experimental |
| Background, interruptions, switching | Three bounded reconnects; previous/next/switcher/sleep; device-accepted (Builds 128, 141, 157) |
| Statistics | Listening statistics and charts |

**Findings**

- **M-03 (incomplete):** IPTV radio metadata and EQ need engine changes (Build 156 note); Music
  Choice OCR remains an experimental opt-in. Both depend on the Kyro engine patches, which raises
  the cost of any engine upgrade (P-13).
- Navigation: Radio has Discover, Library, collections, genres, Music Sources and two player
  themes. It is rich; simplification should come from hiding rarely used surfaces, not removing
  data.

## 6. Letterboxd

| Topic | Assessment |
|---|---|
| RSS, multiple usernames, friends | Roster of members, peak 3 concurrent readers; host: 22 tests pass, 1,200-row roster parsed in 37 ms |
| Reviews, spoilers | Review text shown, spoilers behind a reveal, link to full review when truncated |
| Movie matching | Verified by exact TMDB ID through the server; title search only nominates candidates (`LetterboxdSocialView.swift:445-472`). **Protect (W-08).** |
| Watch actions | Opens the library item only after the ID matches |
| Refresh, caching | In-memory reuse for 30 min (`reuseWindow`); no disk cache, so every cold launch refetches every feed |
| Backup | Included in `.kyrosettings` and `.kyromigration` (choices only, never activity) |

**Finding M-04 (low):** a small on-disk cache of the last feed would make the page appear
instantly after launch and work offline. No new social features recommended.

## 7. Cross-cutting

- **M-05 (research):** the app declares `aps-environment` and registers for remote push; under
  sideload re-signing remote push is unlikely to work. Local notifications (reminders, refresh
  alerts, release alerts from the catalog) are the working path. Confirm on device and hide what
  cannot work.
- **M-06 (owner decision):** iPad still runs the older sidebar layout; Rooms is iPhone-only.
