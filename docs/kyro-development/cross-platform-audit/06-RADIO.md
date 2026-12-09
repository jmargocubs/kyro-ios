# 06 · Radio comparison (deep dive)

This is the most-changed area on tvOS (Marquee Experiments 4–11) and the
richest area on iOS (`Kyro/Radio`, 39 files). Baseline sources:
`docs/tvos-marquee/experimental-11-radio.md` (tvOS) and the iOS
`Kyro/Radio` tree at `a550bf85`.

For current source differences, see the [Build 19 capability matrix](../BUILD19-DEVELOPMENT.md#radio-capability-and-fallback).
The inventory below describes the historical comparison, not the Build 19
shared-feed client or device acceptance.

## 1. Inventory at a glance

| Capability | iOS | tvOS | Note |
|---|---|---|---|
| Internet Radio (Radio Browser) | Yes | Yes | Both follow mirror discovery/failover |
| Custom M3U/source | Yes | Yes | tvOS plain HTTP via relay |
| IPTV music collections | Yes | Yes | SiriusXM, Music Choice, Stingray, radio, music |
| SiriusXM metadata (XMPlaylist) | Yes | Yes (Exp 11 fixed) | Both request one station, ≤1/min |
| Song/artist/album metadata | Yes | Yes | Engine exposes no in-stream IPTV metadata |
| Album artwork | iTunes path (partial) | Covers off (policy) | Exp 11 removed unlicensed covers |
| Music Choice OCR | Yes (experimental) | No | iOS-only research |
| Shazam | Yes (experimental) | No (owner decision) | Sideload unverified |
| Search ranking | Older | Exp 11 rewrite | Exact→prefix→all-words→contains→alias→category |
| "Possible Music Channels" | No | Yes (Exp 11) | Search-only tier |
| "Show All N" | No | Yes (Exp 11) | Sections show totals |
| Favorites / history | Yes | Yes | tvOS stores on-device |
| Statistics | Yes | Yes | tvOS "On this Apple TV only" |
| Equalizer / effects | Yes | No | iOS-only |
| Turntable / visualizer | Yes | No (intentional) | Acceptance says no visualizer |
| Personalization / discover shelves | Yes | Partial | iOS shelf model not on tvOS |
| Now Playing / Lounge / sleep | Yes | Yes | Different presentation |
| Playback ownership | Partial | Exp 11 universal | Video stops radio and vice versa |
| Background audio | Yes | No (tvOS) | Platform difference |
| Source backup | Yes | Deferred | tvOS roadmap |
| Radio Browser outage copy | Partial | Exp 11 | "temporarily unavailable" + 60 s hold |

## 2. What Experimental 11 actually changed

Commits: `68a6f020` (search, metadata, playback ownership), `f2552ccd` (album
art licensing and video yield), `0a4baf6f` (packaging trigger).

### 2.1 Search (`KyroRadioSearch`)

- Folded words ("&" reads "and").
- Provider decorations ignored ("Radio:", "US:", "HD").
- Ranked: exact → prefix → all words → contains → alias → category/genre.
- Search covers the whole enabled index, not the first 40 matches.
- Every section shows its total and "Show All N" (up to 300 loaded, then
  "showing the best 300 of N").
- Local results appear before the public search finishes.
- The same station name on two providers gives two results.
- **Possible Music Channels:** channels whose name/category names a genre or
  mood, without sports/children's/news/film markers. Search-only, labelled
  apart, never counted in collections/Home. Bounded 5,000 per provider.
- Seasonal aliases: christmas ↔ xmas, holiday, navidad, noel, yule; SiriusXM
  channels also match the directory's genres and description. No station names
  hardcoded.

### 2.2 SiriusXM identity (`KyroXMPlaylist`)

- Exp 10 key kept "radio", so "Radio: Jolly Christmas" read
  `radiojollychristmas` against `jollychristmas` and never resolved.
- Exp 11 ignores brand, "radio", region and quality words. No collisions across
  the 180 real directory channels.
- Requests one station's current page at most once a minute, only while it
  plays, with a User-Agent, honouring `Cache-Control`, backing off on errors
  and 429.
- Holiday coverage: only 3 of SiriusXM's 10 holiday channels have "Christmas"
  in the name; aliases/genre matching cover the rest where the provider carries
  them.

### 2.3 Album-art licensing (`KyroRadioAlbumArtPolicy`)

Owner decision: no source is assumed unrestricted. Removed iTunes Search API,
xmplaylist Spotify covers, iHeart `imagePath`, Cover Art Archive. Kept station
artwork (`tvg-logo`, Radio Browser favicon, custom source). `isEnabled = false`
in Exp 11. Apple Music/MusicKit and label-licensed vendors need owner approval
(paid).

### 2.4 Playback ownership

- One coordinator `KyroPlaybackExclusivity`; Radio, Live TV, guide preview,
  Sports and audiobooks register.
- Every `PlayerView` claims `.video` on appear and releases on disappear
  (`TVVideoPlaybackOwnership`).
- Radio yields by tearing down its connection; Live TV yields via `stop()`;
  video yields via `stopAndClose()`.
- Fixed pre-publication: Radio starting during video now stops and closes the
  video (was pause-only, leaving the Silo session open).

### 2.5 Radio Browser failure (`KyroRadioSearch` / browser client)

- Probe at 22:07 UTC: `all`, `de1`, `de2` resolved to one address and answered
  503; `fi1`, `nl1`, `at1` no longer resolved. The public service was down.
- Exp 11 reports 503/5xx/429 as "temporarily unavailable", distinct from
  "couldn't be reached" and "no matches".
- 6 s per-request timeout (at most 3 mirrors). After full failure, search holds
  60 s and answers at once. An earlier answer to the same query is offered as
  saved.

## 3. What iOS already has

- IPTV audio-only via the patched engine (`KyroIPTVAudioEngine`), which tvOS
  does not use the same way.
- Music Choice OCR (experimental) — a second video decode; not on tvOS.
- ShazamKit recognition (experimental; sideload unverified).
- Equalizer and effects.
- Turntable/visualizer.
- Personalization and discover shelves.
- Source backup.
- Background audio.
- Its own search implementation in `KyroRadioViews.swift` / `KyroIPTVMusic.swift`
  with some alias/holiday/navidad references, but **no** "Show All N",
  "Possible Music Channels" or "temporarily unavailable" copy found in the
  radio tree.
- `KyroXMPlaylist.key(_:)` filters only the brand tokens
  (`siriusxm`, `sirius`, `xm`), not "radio"/region/quality words, so the same
  "radiojollychristmas" collision the tvOS Exp 11 fix removed is still possible
  when iOS resolves by name. iOS mitigates it by preferring exact
  `deeplink`/guide identity before name, so name-only cases are the exposure.

## 4. Direct ports (tvOS → iOS)

| Item | Complexity | Risk | Notes |
|---|---|---|---|
| Album-art licensing policy | S | Low | Apply the same `isEnabled=false` gate and keep station artwork. Verify iOS doesn't fetch covers elsewhere. |
| XMPlaylist identity normalization | S | Low | iOS filters only brand words; add radio/region/quality filtering. Keep the guide/deeplink-first resolution. |
| Search ranking + folded words + decorations | M | Low | Port `KyroRadioSearch` logic; keep iOS UI. |
| Seasonal aliases / genre matching | S | Low | Add to iOS search. |
| "Show All N" and full-index coverage | M | Low | UI-neutral search result changes. |
| Possible Music Channels tier | M | Low | Search-only; keep counts out of collections/Home. |
| Playback ownership wrapper | M | Medium | Add to `PlayerView`; do **not** touch the iOS seek/state machine. |
| Radio Browser outage messaging + hold | S | Low | Copy strings and timing. |

## 5. Adaptations, not copies

- **Metadata display:** iOS has its own Now Playing/Turntable; port data, not
  the Marquee Lounge.
- **Playback ownership:** iOS uses a different audio pipeline; adopt the
  *principle* (video and radio are mutually exclusive, with teardown) and the
  journal, not the tvOS coordinator verbatim.
- **Background audio:** iOS keeps it; tvOS has none. Do not port.
- **Search UI:** tvOS search rows/sections are 10-foot; iOS needs its own.

## 6. What already exists and should not be ported

- iOS Music Choice OCR, Shazam, equalizer, turntable, personalization, source
  backup, background audio: no tvOS counterpart by design or deferral.
- tvOS "no visualizer" and "covers off" are deliberate owner decisions.

## 7. Owner decisions still needed

1. Allow a paid licensing source (Apple Music/MusicKit or a label-licensed
   vendor) for now-playing album art on either platform?
2. Approve ShazamKit service/App ID use before any recognition ships.
3. Keep the per-channel XMPlaylist request policy (docs say it is permissible).

## 8. Verification needed

- tvOS Exp 11 acceptance checklist items in `acceptance.md` §"Experimental 11
  focus, Radio search, metadata and playback ownership".
- iOS: confirm no cover fetch path remains outside the new policy; confirm
  SiriusXM resolves with the normalized identity against the owner's provider.
- Both: confirm Radio Browser outage copy is truthful and not "No stations
  found" while other results exist.
