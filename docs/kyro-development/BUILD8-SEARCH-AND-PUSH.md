# Build 8: Search and notification delivery audit

## Search sources

| Surface | Candidate source | Match fields |
|---|---|---|
| Movies, series, TV episodes | Silo v2 catalog, 60 rows per page; episode scope depends on server capability. | Title, series title, genres, studios, networks, overview. Original and alternate titles when supplied. Current upstream list rows omit them and credits; item detail includes original title and credits. |
| People | Dedicated Silo lookup, scoped to accessible credits. | Person name. Results open their credits without fetching details for every movie. |
| Available to request | Optional Silo Requests lookup for titles not already available. | Title. |
| Live TV channels | Selected provider, local SQLite FTS5 with an in-memory compatibility index. | Name and category. |
| TV guide | Selected provider, in-memory or SQLite-backed guide search. | Program title and subtitle. |
| Internet radio, iHeartRadio and custom M3U | Radio Browser plus cached, enabled playlists, favorites and history. | Display/raw name, source, location and tags. |
| SiriusXM, Music Choice, Stingray and other IPTV radio | Every enabled IPTV music provider's indexed lookup, plus saved and recent station references. | Station, collection/category and provider. |
| Podcasts and episodes | Followed shows, loaded episode cache and public directory show search. | Show title/publisher and local episode title. No global episode index. |

The old Movies & TV list copied Silo's order directly, while Top Results promoted titles separately. Supplemental sorting kept even the no-match bucket. The 120-row fixture therefore displayed all 120 rows for “classic christmas,” including “Summer Film” and “Exploring Winter.” The old matcher also treated “Respn” as a partial “ESPN.” Supplemental source results remained visible during the next query's debounce, so correct results for the *previous* query could look irrelevant.

On the Mac host, 100 runs of the fixture averaged 1.57 ms for the old supplemental sort and 3.33 ms for the new rank-and-filter pass. Four rows survived instead of 120: exact, prefix, phrase and a fuzzy hit. This is ranker CPU time, not iPhone latency or server retrieval performance.

The iOS display now drops candidates without match evidence, ranks exact titles, word-boundary prefixes, whole phrases, all words, alternate titles, partials, one typo and metadata in that order, and keeps source order within a tier. It retains paging, profile/provider boundaries, and exposes the next page when a page is entirely filtered. A typo is allowed on one title token of at least five letters/digits, with no fuzzy matching in descriptions or names used as metadata. Client ranking cannot recover candidates the source didn't return; if the server hides alternate-title or credit evidence, a matching card may be omitted. Actor/crew discovery remains available through People. A future server contract could return reason/field evidence without an N+1 lookup.

Upstream Silo can use PostgreSQL or optional [Meilisearch](https://github.com/Silo-Server/silo-server/blob/main/docs/architecture/meilisearch-index.md), with keyword or hybrid behavior depending on configuration. Kyro does not connect to Meilisearch directly. No production library or settings were used for the fixture measurements.

**Recommendation:** Keep native ranking over bounded pages and existing indexes. It needs no new service and works offline against local data. If independent Kyro needs broader offline search, prototype [SQLite FTS5](https://sqlite.org/fts5.html) over credential-free title, alias and credit metadata, with provider-scoped IDs and incremental updates. Measure storage, rebuild time, memory, p95 and judged recall. FTS5 gives phrase/prefix matching and BM25 but needs a separate typo policy. Keep [Meilisearch](https://www.meilisearch.com/docs/capabilities/full_text_search/relevancy/ranking_rules) optional for large remote catalogs; it adds service memory, network latency, indexing and access-filter synchronization.

## APNs decision gates

Build 7's archive is unsigned. Its bundle ID is **com.cubbiestream.kyro.rooms**, and it declares remote-notification background mode. Neither grants push. The final signature must include Apple's [APS environment entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment) for a push-enabled, explicit App ID with that bundle ID. Development uses sandbox; production uses production APNs. The download catalog does not prove what the signer or iPhone accepted. Inspect entitlement status or a redacted report, not profiles, keys or device tokens.

Read-only inventory of the paired iPhone 16 Plus confirmed Kyro X 1.0.166 (Build 7) with the expected bundle ID. The inventory does not expose signing entitlements. Device entitlement and token status are therefore still unverified.

On the deployed Silo and relay, check notification delivery capability separately from ordered registration capability; confirm the deployed API accepts the exact Kyro X topic and the relay routes that topic/environment through the owning Apple team. For optional Notification Service Extension enrichment, preserve the shared groups and send Silo's delivery identifiers with the mutable-content flag. A generic alert should still work when enrichment fails. [Upstream currently only accepts org.siloserver.silo](https://github.com/Silo-Server/silo-server/blob/main/internal/apiv2/notification_apple_push.go); that does not settle the deployed fork's configuration.

If the relay cannot handle Kyro's topic, prefer a compatible Silo sender before building a service. A Kyro-owned sender cannot fix signing. With valid signing, it would need opt-in scoped registration, token rotation/revocation, server-side APNs credentials, idempotent event delivery and authorized event producers. Start with one generic alert and opaque tap ID, without sending library/stream credentials. Silo events need a producer or webhook; sports, podcast releases and updates need their own sources. Already scheduled reminders work without APNs. Refresh-triggered alerts and download completion are separate. Prove delivery while locked before investing in new infrastructure.

| Notification | Background delivery today |
|---|---|
| Silo server events such as Notify Me | Genuine APNs alert if signing, topic, relay, profile and permissions agree. |
| Radio/TV guide/game reminders | iOS can deliver them after they have already been scheduled locally. |
| Sports status/scores, followed episodes, request availability, podcast releases, updates | Detected by local refresh, not realtime; remote delivery would require an event producer. |
| Download completion | Device-local notification when the download completes, not APNs. |
