import Foundation

// Maps clean-room Silo wire models (OpenAPI `/api/v2`) into Kyro domain types.
// LICENSE note: speaking Silo's public HTTP contract is fine; this file does not
// copy Silo Apple client expression. Older BrowseItem/APIv2* mappers lived here
// while the adapter still called SiloAPI — removed in the catalog-transport slice.

enum SiloDomainMapping {
    static func mediaKind(from type: String?) -> KyroMediaKind {
        switch type?.lowercased() {
        case "movie": return .movie
        case "series", "show", "tvshow": return .series
        case "episode": return .episode
        case "season": return .season
        case "album", "musicalbum": return .musicAlbum
        case "track", "audio", "song": return .musicTrack
        case "audiobook", "book": return .audiobook
        case "podcast", "podcastseries", "podcastepisode": return .podcast
        case "channel", "live", "livetv": return .liveChannel
        case "collection", "boxset", "box_set": return .collection
        case "person", "actor": return .person
        default: return .unknown
        }
    }

    static func item(from card: SiloWireCatalogItem) -> KyroMediaItem {
        let seriesTitle = card.seriesTitle
        return KyroMediaItem(
            id: KyroItemID(rawValue: card.contentId),
            kind: mediaKind(from: card.type),
            title: card.title,
            subtitle: seriesTitle,
            year: card.year,
            overview: card.overview,
            posterURL: url(card.posterUrl) ?? url(card.stillUrl),
            backdropURL: url(card.backdropUrl),
            posterThumbhash: card.posterThumbhash,
            backdropThumbhash: card.backdropThumbhash,
            runtimeMinutes: card.runtime,
            genres: card.genres ?? [],
            contentRating: card.contentRating,
            ratingImdb: card.ratingImdb,
            ratingTmdb: card.ratingTmdb,
            ratingRtCritic: card.ratingRtCritic,
            ratingRtAudience: card.ratingRtAudience,
            overlay: techOverlay(from: card.overlaySummary),
            played: card.userState?.played ?? card.userData?.played ?? false,
            isFavorite: card.userState?.isFavorite ?? false,
            inWatchlist: card.userState?.inWatchlist ?? false,
            backendRef: card.contentId,
            seriesID: card.seriesId.map(KyroItemID.init(rawValue:)),
            seriesTitle: seriesTitle,
            seasonNumber: card.seasonNumber,
            episodeNumber: card.episodeNumber,
            positionSeconds: card.positionSeconds ?? card.userData?.positionSeconds,
            durationSeconds: card.durationSeconds ?? card.userData?.durationSeconds,
            progressUpdatedAt: card.progressUpdatedAt
        )
    }

    /// Maps a transitional `BrowseItem` (catalog transport / cache) into a clean-room card.
    static func item(from browse: BrowseItem) -> KyroMediaItem {
        let seriesTitle = browse.seriesTitle
        return KyroMediaItem(
            id: KyroItemID(rawValue: browse.contentId),
            kind: mediaKind(from: browse.type),
            title: browse.title,
            subtitle: seriesTitle,
            year: browse.year,
            overview: browse.overview,
            posterURL: url(browse.posterUrl),
            backdropURL: url(browse.backdropUrl),
            posterThumbhash: browse.posterThumbhash,
            backdropThumbhash: browse.backdropThumbhash,
            runtimeMinutes: browse.runtime,
            genres: browse.genres ?? [],
            contentRating: browse.contentRating,
            ratingImdb: browse.ratingImdb,
            ratingTmdb: browse.ratingTmdb,
            ratingRtCritic: browse.ratingRtCritic,
            ratingRtAudience: browse.ratingRtAudience,
            overlay: techOverlay(from: browse.overlaySummary),
            played: browse.userState?.played ?? false,
            isFavorite: browse.userState?.isFavorite ?? false,
            inWatchlist: browse.userState?.inWatchlist ?? false,
            backendRef: browse.contentId,
            seriesID: browse.seriesId.map(KyroItemID.init(rawValue:)),
            seriesTitle: seriesTitle,
            seasonNumber: browse.seasonNumber,
            episodeNumber: browse.episodeNumber,
            positionSeconds: browse.positionSeconds,
            durationSeconds: browse.durationSeconds,
            progressUpdatedAt: browse.progressUpdatedAt,
            posterIsEpisodeStill: browse.posterIsEpisodeStill,
            boxSet: browse.boxSet,
            showStatus: browse.showStatus,
            lastAirDate: browse.lastAirDate
        )
    }

    static func techOverlay(from summary: OverlaySummary?) -> KyroTechOverlay? {
        guard let summary else { return nil }
        return KyroTechOverlay(
            resolution: summary.resolution,
            hdr: summary.hdr,
            audio: summary.audio,
            audioChannels: summary.audioChannels,
            videoCodec: summary.videoCodec,
            container: summary.container,
            aspectRatio: summary.aspectRatio,
            releaseType: summary.releaseType,
            edition: summary.edition,
            multiAudio: summary.multiAudio,
            multiSub: summary.multiSub
        )
    }

    /// Maps a clean-room library wire row into the transitional `Library` UI model.
    static func legacyLibrary(from library: SiloWireUserLibrary) throws -> Library {
        guard let number = Int(library.id), number > 0, String(number) == library.id else {
            throw MediaServerClientError.underlying("unsupported library id \(library.id)")
        }
        return Library(
            id: number,
            name: library.name,
            type: library.type,
            sortOrder: library.sortOrder,
            posterUrl: library.posterUrl
        )
    }

    static func librariesResponse(from rows: [SiloWireUserLibrary]) throws -> LibrariesResponse {
        LibrariesResponse(libraries: try rows.map(legacyLibrary(from:)))
    }

    static func techOverlay(from summary: SiloWireOverlaySummary?) -> KyroTechOverlay? {
        guard let summary else { return nil }
        return KyroTechOverlay(
            resolution: summary.resolution,
            hdr: summary.hdr,
            audio: summary.audio,
            audioChannels: summary.audioChannels,
            videoCodec: summary.videoCodec,
            container: summary.container,
            aspectRatio: summary.aspectRatio,
            releaseType: summary.releaseType,
            edition: summary.edition,
            multiAudio: summary.multiAudio,
            multiSub: summary.multiSub
        )
    }

    static func item(from detail: SiloWireCatalogItemDetail) -> KyroMediaItem {
        KyroMediaItem(
            id: KyroItemID(rawValue: detail.contentId),
            kind: mediaKind(from: detail.type),
            title: detail.title,
            subtitle: detail.tagline,
            year: detail.year,
            overview: detail.overview,
            posterURL: url(detail.posterUrl),
            backdropURL: url(detail.backdropUrl),
            runtimeMinutes: detail.runtime,
            genres: detail.genres ?? [],
            played: detail.userState?.played ?? false,
            isFavorite: detail.userState?.isFavorite ?? false,
            inWatchlist: detail.userState?.inWatchlist ?? false,
            backendRef: detail.contentId
        )
    }

    static func library(from library: SiloWireUserLibrary) -> KyroLibrary {
        KyroLibrary(
            id: KyroLibraryID(rawValue: library.id),
            name: library.name,
            kind: mediaKind(from: library.type),
            itemCount: nil
        )
    }

    static func homeRow(from section: SiloWireHomeSection) -> KyroHomeRow {
        KyroHomeRow(
            id: section.id,
            title: section.title,
            sectionType: section.sectionType ?? "",
            featured: section.featured,
            itemLimit: section.itemLimit,
            totalCount: section.totalCount,
            isCustom: section.isCustom,
            customized: section.customized,
            titleKey: section.titleKey,
            titleArgs: section.titleArgs,
            collections: [],
            items: section.items.map(item(from:))
        )
    }

    /// Maps a transitional section card into a clean-room catalog card.
    static func item(from sectionItem: SectionItem) -> KyroMediaItem {
        KyroMediaItem(
            id: KyroItemID(rawValue: sectionItem.contentId),
            kind: mediaKind(from: sectionItem.type),
            title: sectionItem.title,
            subtitle: sectionItem.seriesTitle,
            year: sectionItem.year,
            overview: sectionItem.overview,
            posterURL: url(sectionItem.posterUrl),
            backdropURL: url(sectionItem.backdropUrl),
            posterThumbhash: sectionItem.posterThumbhash,
            backdropThumbhash: sectionItem.backdropThumbhash,
            runtimeMinutes: sectionItem.runtime,
            genres: sectionItem.genres ?? [],
            contentRating: sectionItem.contentRating,
            ratingImdb: sectionItem.ratingImdb,
            ratingTmdb: sectionItem.ratingTmdb,
            ratingRtCritic: sectionItem.ratingRtCritic,
            ratingRtAudience: sectionItem.ratingRtAudience,
            overlay: techOverlay(from: sectionItem.overlaySummary),
            played: sectionItem.userState?.played ?? false,
            isFavorite: sectionItem.userState?.isFavorite ?? false,
            inWatchlist: sectionItem.userState?.inWatchlist ?? false,
            backendRef: sectionItem.contentId,
            seriesID: sectionItem.seriesId.map(KyroItemID.init(rawValue:)),
            seriesTitle: sectionItem.seriesTitle,
            seasonNumber: sectionItem.seasonNumber,
            episodeNumber: sectionItem.episodeNumber,
            positionSeconds: sectionItem.positionSeconds,
            durationSeconds: sectionItem.durationSeconds,
            progressUpdatedAt: sectionItem.progressUpdatedAt,
            posterIsEpisodeStill: sectionItem.posterIsEpisodeStill,
            showStatus: sectionItem.showStatus,
            lastAirDate: sectionItem.lastAirDate
        )
    }

    /// Cache / prefetcher hydration: `ResolvedSection` → clean-room home row.
    static func homeRow(from section: ResolvedSection) -> KyroHomeRow {
        KyroHomeRow(
            id: section.id,
            title: section.title,
            sectionType: section.sectionType,
            featured: section.featured,
            itemLimit: section.itemLimit,
            totalCount: section.totalCount,
            isCustom: section.isCustom,
            customized: section.customized,
            titleKey: section.titleKey,
            titleArgs: section.titleArgs,
            collections: section.collections,
            items: section.items.map(item(from:))
        )
    }

    /// Search page mapped to Kyro items + optional continuation cursor.
    static func searchPage(from page: SiloWireCatalogSearchPage) -> (
        items: [KyroMediaItem],
        cursor: String?,
        total: Int?,
        totalExact: Bool
    ) {
        let cursor: String? = {
            guard let pageInfo = page.page, pageInfo.hasMore else { return nil }
            return pageInfo.nextCursor
        }()
        return (
            page.items.map(item(from:)),
            cursor,
            page.total,
            page.totalExact != false
        )
    }

    /// Wire letter index → clean-room browse letter index.
    static func catalogLetters(from wire: APIv2CatalogLetters) -> KyroCatalogLetters {
        KyroCatalogLetters(
            total: wire.total,
            letters: wire.letters.map {
                KyroCatalogLetters.Letter(letter: $0.letter, count: $0.count, position: $0.position)
            },
            runs: wire.runs.map {
                KyroCatalogLetters.Run(letter: $0.letter, position: $0.position)
            }
        )
    }

    /// Wire filter vocabulary → clean-room facet lists.
    static func catalogFilters(from wire: APIv2CatalogFilters) -> KyroCatalogFilters {
        KyroCatalogFilters(
            genres: wire.genres,
            studios: wire.studios,
            networks: wire.networks,
            countries: wire.countries,
            contentRatings: wire.contentRatings,
            originalLanguages: wire.originalLanguages,
            authors: wire.authors,
            narrators: wire.narrators,
            series: wire.series,
            technical: wire.technical.map {
                KyroCatalogTechnicalFilters(
                    resolutions: $0.resolutions,
                    audioLanguages: $0.audioLanguages,
                    subtitleLanguages: $0.subtitleLanguages
                )
            }
        )
    }

    /// Wire `CatalogListPage` → clean-room catalog page (items already Kyro).
    static func catalogPage(from page: CatalogListPage) -> KyroCatalogPage {
        KyroCatalogPage(
            items: page.response.items.map(item(from:)),
            total: page.response.total,
            totalExact: page.response.totalExact != false,
            hasMore: page.continuation != nil,
            startsOver: page.startsOver,
            continuation: page.continuation.map { KyroCatalogContinuation($0) },
            owner: requestOwner(from: page.auth)
        )
    }

    /// Clean-room catalog query → OpenAPI `/api/v2/catalog` wire query.
    static func siloCatalogQuery(from kyro: KyroCatalogQuery) -> APIv2CatalogQuery {
        var wire = APIv2CatalogQuery()
        wire.source = kyro.source
        wire.scope = kyro.scope
        wire.sectionId = kyro.sectionId
        wire.collectionId = kyro.collectionId
        wire.personId = kyro.personId
        wire.libraryId = kyro.libraryId
        wire.q = kyro.q
        wire.type = kyro.type
        wire.namePrefix = kyro.namePrefix
        wire.groups = kyro.groups.map(siloCatalogGroup(from:))
        wire.match = kyro.match
        wire.sort = kyro.sort
        wire.order = kyro.order
        wire.group = kyro.group
        wire.limit = kyro.limit
        wire.skipTotal = kyro.skipTotal
        wire.seek = kyro.seek
        wire.artwork = kyro.artwork
        return wire
    }

    static func siloCatalogGroup(from kyro: KyroCatalogGroup) -> APIv2CatalogGroup {
        APIv2CatalogGroup(
            match: kyro.match,
            rules: kyro.rules.map { rule in
                APIv2CatalogRule(field: rule.field, op: rule.op, value: siloCatalogRuleValue(from: rule.value))
            }
        )
    }

    static func siloCatalogRuleValue(from kyro: KyroCatalogRuleValue) -> APIv2CatalogRuleValue {
        switch kyro {
        case .string(let value): return .string(value)
        case .strings(let values): return .strings(values)
        case .number(let value): return .number(value)
        case .numbers(let values): return .numbers(values)
        case .bool(let value): return .bool(value)
        }
    }

    /// Personal collection cards (`CatalogResponse`) → Kyro cache document.
    static func catalogCacheDocument(from response: CatalogResponse) -> KyroCatalogCacheDocument {
        KyroCatalogCacheDocument(
            items: response.items.map(item(from:)),
            total: response.total,
            totalExact: response.totalExact,
            hasMore: response.hasMore
        )
    }

    /// Unwrap an opaque catalog continuation produced by ``catalogPage(from:)``.
    static func siloCatalogContinuation(from kyro: KyroCatalogContinuation) throws -> APIv2CatalogContinuation {
        guard let wire = kyro.storage as? APIv2CatalogContinuation else {
            throw MediaServerClientError.underlying("catalog continuation is not a Silo page token")
        }
        return wire
    }

    static func requestOwner(from auth: CapturedOrdinaryRequestAuth) -> KyroRequestOwner {
        KyroRequestOwner(auth)
    }

    static func siloRequestAuth(from owner: KyroRequestOwner) throws -> CapturedOrdinaryRequestAuth {
        guard let auth = owner.storage as? CapturedOrdinaryRequestAuth else {
            throw MediaServerClientError.underlying("request owner is not a Silo credential")
        }
        return auth
    }

    static func authSession(
        account: SiloWireAccount,
        serverURL: String,
        profileID: String?,
        accessTokenPresent: Bool
    ) -> KyroAuthSession {
        KyroAuthSession(
            serverURL: serverURL,
            serverKind: .silo,
            userID: account.id,
            username: account.username,
            isAdmin: account.role?.lowercased() == "admin",
            profileID: profileID,
            accessTokenPresent: accessTokenPresent
        )
    }

    // MARK: Auth (wire → Kyro)

    static func loginTokens(from wire: APIv2LoginTokens) -> KyroLoginTokens {
        KyroLoginTokens(
            accessToken: wire.accessToken,
            refreshToken: wire.refreshToken,
            expiresIn: wire.expiresIn,
            user: KyroLoginAccount(id: wire.user.id, username: wire.user.username)
        )
    }

    static func deviceLoginStart(from wire: DeviceLoginStartResponse) -> KyroDeviceLoginStart {
        KyroDeviceLoginStart(
            deviceCode: wire.deviceCode,
            userCode: wire.userCode,
            matchCode: wire.matchCode,
            verificationUri: wire.verificationUri,
            verificationUriComplete: wire.verificationUriComplete,
            expiresAt: wire.expiresAt,
            expiresIn: wire.expiresIn,
            interval: wire.interval,
            deviceName: wire.deviceName,
            devicePlatform: wire.devicePlatform,
            clientPurpose: wire.clientPurpose,
            temporary: wire.temporary
        )
    }

    /// Pairing / nearby-approval still speaks the transitional start DTO.
    static func deviceLoginStartResponse(from kyro: KyroDeviceLoginStart) -> DeviceLoginStartResponse {
        DeviceLoginStartResponse(
            deviceCode: kyro.deviceCode,
            userCode: kyro.userCode,
            matchCode: kyro.matchCode,
            verificationUri: kyro.verificationUri,
            verificationUriComplete: kyro.verificationUriComplete,
            expiresAt: kyro.expiresAt,
            expiresIn: kyro.expiresIn,
            interval: kyro.interval,
            deviceName: kyro.deviceName,
            devicePlatform: kyro.devicePlatform,
            clientPurpose: kyro.clientPurpose,
            temporary: kyro.temporary
        )
    }

    static func devicePoll(from wire: APIv2DevicePoll) -> KyroDevicePoll {
        KyroDevicePoll(
            status: wire.status,
            pollAfter: wire.pollAfter,
            opened: wire.opened,
            expiresAt: wire.expiresAt,
            tokens: wire.tokens.map(loginTokens(from:)),
            profileId: wire.profileId,
            profileToken: wire.profileToken,
            temporary: wire.temporary,
            sessionExpiresAt: wire.sessionExpiresAt
        )
    }

    static func deviceLoginCapability(from wire: APIv2DeviceCapability) -> KyroDeviceLoginCapability {
        KyroDeviceLoginCapability(
            revision: wire.revision,
            state: wire.state,
            remotePlaybackHandoff: wire.remotePlaybackHandoff,
            protocolVersions: wire.protocolVersions,
            allowed: wire.allowed,
            cancel: wire.cancel,
            openedSignal: wire.openedSignal,
            sessionBinding: wire.sessionBinding
        )
    }

    static func authProvider(from wire: APIv2AuthProvider) -> KyroAuthProvider {
        KyroAuthProvider(
            id: wire.id,
            displayName: wire.displayName,
            mode: wire.mode,
            isDefault: wire.default,
            iconURLString: wire.iconUrl,
            installationId: wire.installationId,
            nativeStartPath: wire.nativeStartPath,
            networkSignInPath: wire.networkSignInPath,
            networkIdentity: wire.networkIdentity.map {
                KyroAuthProviderNetworkIdentity(displayName: $0.displayName, username: $0.username)
            }
        )
    }

    static func oauthCapabilities(from wire: APIv2OAuthCapabilities?) -> KyroOAuthCapabilities? {
        guard let wire else { return nil }
        return KyroOAuthCapabilities(
            state: wire.state,
            native: wire.native,
            linking: wire.linking,
            selectAccount: wire.selectAccount
        )
    }

    static func signInOptions(
        providers: APIv2AuthProviders?,
        oauth: APIv2OAuthCapabilities?
    ) -> KyroSignInOptions {
        KyroSignInOptions(
            providers: providers?.items.map(authProvider(from:)),
            passwordLogin: providers?.passwordLogin,
            oauth: oauthCapabilities(from: oauth)
        )
    }

    static func account(from wire: APIv2Account) -> KyroAccount {
        KyroAccount(
            id: wire.id,
            username: wire.username,
            email: wire.email,
            role: wire.role.wireValue,
            permissions: wire.permissions,
            downloadAllowed: wire.downloadAllowed,
            passwordChangeRequired: wire.passwordChangeRequired
        )
    }

    static func externalSignInCapabilities(
        from wire: APIv2ExternalSignInCapabilities
    ) -> KyroExternalSignInCapabilities {
        KyroExternalSignInCapabilities(
            state: wire.state,
            identities: wire.identities,
            credentialsLinking: wire.credentialsLinking,
            networkSignIn: wire.networkSignIn,
            networkLinkKeepsPassword: wire.networkLinkKeepsPassword
        )
    }

    static func accountIdentity(from wire: APIv2AccountIdentity) -> KyroAccountIdentity {
        KyroAccountIdentity(
            id: wire.id,
            installationId: wire.installationId,
            providerId: wire.providerId,
            providerName: wire.providerName,
            username: wire.username,
            email: wire.email,
            displayName: wire.displayName,
            linkedAt: wire.linkedAt,
            lastSignInAt: wire.lastSignInAt
        )
    }

    static func accountIdentities(from wire: APIv2AccountIdentities) -> KyroAccountIdentities {
        KyroAccountIdentities(
            items: wire.items.map(accountIdentity(from:)),
            canUnlink: wire.canUnlink
        )
    }

    static func identityLinkTicket(from wire: APIv2IdentityLinkTicket) -> KyroIdentityLinkTicket {
        KyroIdentityLinkTicket(ticket: wire.ticket, expiresAt: wire.expiresAt)
    }

    static func passwordCapability(from wire: APIv2PasswordCapability) -> KyroPasswordCapability {
        KyroPasswordCapability(
            state: wire.state,
            allowed: wire.allowed,
            minimumPasswordLength: wire.minimumPasswordLength,
            maximumPasswordBytes: wire.maximumPasswordBytes
        )
    }

    static func season(from season: SiloWireSeason, seriesID: KyroItemID) -> KyroSeasonSummary {
        let name: String = {
            if season.isSpecials == true || season.seasonNumber == 0 {
                return season.title ?? "Specials"
            }
            return season.title ?? "Season \(season.seasonNumber)"
        }()
        return KyroSeasonSummary(
            id: KyroItemID(rawValue: season.contentId),
            seriesID: seriesID,
            seasonNumber: season.seasonNumber,
            name: name,
            episodeCount: season.episodeCount,
            posterURL: url(season.posterUrl)
        )
    }

    static func episode(from episode: SiloWireEpisode, seriesID: KyroItemID) -> KyroEpisode {
        KyroEpisode(
            id: KyroItemID(rawValue: episode.contentId),
            seriesID: seriesID,
            seriesTitle: nil,
            seasonNumber: episode.seasonNumber,
            episodeNumber: episode.episodeNumber,
            title: episode.title ?? "Episode \(episode.episodeNumber)",
            overview: episode.overview,
            runtimeMinutes: episode.runtime,
            posterURL: url(episode.stillUrl),
            positionSeconds: episode.userData?.positionSeconds,
            durationSeconds: episode.userData?.durationSeconds,
            played: episode.userData?.played ?? false
        )
    }

    static func watchDetail(from detail: SiloWireWatchDetail) -> KyroWatchDetail {
        let preferred = detail.versions.first
        return KyroWatchDetail(
            itemID: KyroItemID(rawValue: detail.contentId),
            title: detail.title,
            streamURL: nil,
            startPositionSeconds: detail.userData?.positionSeconds ?? 0,
            runtimeSeconds: detail.userData?.durationSeconds
                ?? preferred?.durationSeconds.map(Double.init),
            mediaSourceID: preferred?.fileId
        )
    }

    /// Maps a transitional catalog `ItemDetail` document into the clean-room
    /// detail model Detail VM/UI store. Nested Silo DTOs pass through.
    static func itemDetail(from detail: ItemDetail) -> KyroItemDetail {
        let state = detail.userState
        return KyroItemDetail(
            id: KyroItemID(rawValue: detail.contentId),
            kind: mediaKind(from: detail.type),
            mediaTypeKey: detail.type,
            status: detail.status,
            title: detail.title,
            sortTitle: detail.sortTitle,
            originalTitle: detail.originalTitle,
            originalLanguage: detail.originalLanguage,
            showStatus: detail.showStatus,
            year: detail.year,
            overview: detail.overview,
            tagline: detail.tagline,
            runtime: detail.runtime,
            contentRating: detail.contentRating,
            advisoryAge: detail.advisoryAge,
            advisorySource: detail.advisorySource,
            genres: detail.genres,
            ratingImdb: detail.ratingImdb,
            ratingTmdb: detail.ratingTmdb,
            ratingRtCritic: detail.ratingRtCritic,
            ratingRtAudience: detail.ratingRtAudience,
            ratings: detail.ratings,
            imdbId: detail.imdbId,
            tmdbId: detail.tmdbId,
            tvdbId: detail.tvdbId,
            cast: detail.cast,
            crew: detail.crew,
            studios: detail.studios,
            networks: detail.networks,
            countries: detail.countries,
            releaseDate: detail.releaseDate,
            firstAirDate: detail.firstAirDate,
            lastAirDate: detail.lastAirDate,
            posterIsEpisodeStill: detail.posterIsEpisodeStill,
            backdropIsEpisodeStill: detail.backdropIsEpisodeStill,
            posterURL: url(detail.posterUrl),
            posterThumbhash: detail.posterThumbhash,
            backdropURL: url(detail.backdropUrl),
            backdropThumbhash: detail.backdropThumbhash,
            seriesPosterURL: url(detail.seriesPosterUrl),
            seriesPosterThumbhash: detail.seriesPosterThumbhash,
            seriesBackdropURL: url(detail.seriesBackdropUrl),
            seriesBackdropThumbhash: detail.seriesBackdropThumbhash,
            seasonPosterURL: url(detail.seasonPosterUrl),
            seasonPosterThumbhash: detail.seasonPosterThumbhash,
            logoURL: url(detail.logoUrl),
            seasonCount: detail.seasonCount,
            seriesID: detail.seriesId.map(KyroItemID.init(rawValue:)),
            seriesTitle: detail.seriesTitle,
            seasonNumber: detail.seasonNumber,
            episodeNumber: detail.episodeNumber,
            episodeCount: detail.episodeCount,
            airDate: detail.airDate,
            isSpecials: detail.isSpecials,
            userData: detail.userData,
            versions: detail.versions,
            playbackVariants: detail.playbackVariants,
            subtitles: detail.subtitles,
            intro: detail.intro,
            credits: detail.credits,
            effectiveSubtitleLanguage: detail.effectiveSubtitleLanguage,
            hasWatchDetailSubtitlePolicy: detail.hasWatchDetailSubtitlePolicy,
            effectiveSubtitleMode: detail.effectiveSubtitleMode,
            effectiveShowForcedSubtitles: detail.effectiveShowForcedSubtitles,
            effectiveSubtitleTrackSignature: detail.effectiveSubtitleTrackSignature,
            overlaySummary: detail.overlaySummary,
            audiobook: detail.audiobook,
            pendingTranslationLanguage: detail.pendingTranslationLanguage,
            videos: detail.videos,
            extras: detail.extras,
            machineTranslatedFields: detail.machineTranslatedFields,
            themes: detail.themes,
            userRating: detail.userRating,
            played: state?.played ?? detail.userData?.played ?? false,
            isFavorite: state?.isFavorite ?? false,
            inWatchlist: state?.inWatchlist ?? false,
            notInterested: state?.notInterested,
            watchedCount: state?.watchedCount,
            unplayedCount: state?.unplayedCount,
            hasUserState: state != nil
        )
    }

    private static func url(_ string: String?) -> URL? {
        string.flatMap(URL.init(string:))
    }
}

extension ItemDetail {
    /// Rebuild a transitional catalog document from a clean-room detail.
    init(kyro detail: KyroItemDetail) {
        self.init(
            contentId: detail.contentId,
            type: detail.mediaTypeKey,
            status: detail.status,
            title: detail.title,
            sortTitle: detail.sortTitle,
            originalTitle: detail.originalTitle,
            originalLanguage: detail.originalLanguage,
            showStatus: detail.showStatus,
            year: detail.year,
            overview: detail.overview,
            tagline: detail.tagline,
            runtime: detail.runtime,
            contentRating: detail.contentRating,
            advisoryAge: detail.advisoryAge,
            advisorySource: detail.advisorySource,
            genres: detail.genres,
            ratingImdb: detail.ratingImdb,
            ratingTmdb: detail.ratingTmdb,
            ratingRtCritic: detail.ratingRtCritic,
            ratingRtAudience: detail.ratingRtAudience,
            ratings: detail.ratings,
            imdbId: detail.imdbId,
            tmdbId: detail.tmdbId,
            tvdbId: detail.tvdbId,
            cast: detail.cast,
            crew: detail.crew,
            studios: detail.studios,
            networks: detail.networks,
            countries: detail.countries,
            releaseDate: detail.releaseDate,
            firstAirDate: detail.firstAirDate,
            lastAirDate: detail.lastAirDate,
            posterIsEpisodeStill: detail.posterIsEpisodeStill,
            backdropIsEpisodeStill: detail.backdropIsEpisodeStill,
            posterUrl: detail.posterUrl,
            posterThumbhash: detail.posterThumbhash,
            backdropUrl: detail.backdropUrl,
            backdropThumbhash: detail.backdropThumbhash,
            seriesPosterUrl: detail.seriesPosterUrl,
            seriesPosterThumbhash: detail.seriesPosterThumbhash,
            seriesBackdropUrl: detail.seriesBackdropUrl,
            seriesBackdropThumbhash: detail.seriesBackdropThumbhash,
            seasonPosterUrl: detail.seasonPosterUrl,
            seasonPosterThumbhash: detail.seasonPosterThumbhash,
            logoUrl: detail.logoUrl,
            seasonCount: detail.seasonCount,
            seriesId: detail.seriesId,
            seriesTitle: detail.seriesTitle,
            seasonNumber: detail.seasonNumber,
            episodeNumber: detail.episodeNumber,
            episodeCount: detail.episodeCount,
            airDate: detail.airDate,
            isSpecials: detail.isSpecials,
            userData: detail.userData,
            versions: detail.versions,
            playbackVariants: detail.playbackVariants,
            subtitles: detail.subtitles,
            intro: detail.intro,
            credits: detail.credits,
            effectiveSubtitleLanguage: detail.effectiveSubtitleLanguage,
            hasWatchDetailSubtitlePolicy: detail.hasWatchDetailSubtitlePolicy,
            effectiveSubtitleMode: detail.effectiveSubtitleMode,
            effectiveShowForcedSubtitles: detail.effectiveShowForcedSubtitles,
            effectiveSubtitleTrackSignature: detail.effectiveSubtitleTrackSignature,
            overlaySummary: detail.overlaySummary,
            audiobook: detail.audiobook,
            pendingTranslationLanguage: detail.pendingTranslationLanguage,
            videos: detail.videos,
            extras: detail.extras,
            userState: detail.hasUserState ? detail.userState : nil,
            machineTranslatedFields: detail.machineTranslatedFields,
            themes: detail.themes,
            userRating: detail.userRating
        )
    }
}
