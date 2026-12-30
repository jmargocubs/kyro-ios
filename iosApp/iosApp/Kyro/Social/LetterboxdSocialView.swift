#if os(iOS)
import SwiftUI
import ImageIO

/// What the members the user picked have watched, rated and reviewed. Opens over Watch.
struct LetterboxdSocialView: View {
    @State private var store = LetterboxdSocialStore.shared
    @State private var member: String?
    @State private var mode = Mode.activity
    @State private var managesMembers = false
    @State private var selected: LetterboxdActivity?

    private enum Mode: String, CaseIterable, Identifiable {
        case activity = "Activity", reviews = "Reviews", popular = "Most Logged", topRated = "Top Rated"
        var id: Self { self }
    }

    private struct Row: Identifiable {
        let entry: LetterboxdActivity
        var summary: LetterboxdFilmSummary?
        var id: String { entry.id }
    }

    private var rows: [Row] {
        let entries = store.activity.filter { member == nil || $0.member == member }
        switch mode {
        case .activity: return entries.map { Row(entry: $0) }
        case .reviews: return entries.filter { $0.review != nil }.map { Row(entry: $0) }
        case .popular, .topRated:
            return LetterboxdFilmSummary.summarize(entries)
                .filter { mode != .topRated || $0.average != nil }
                .sorted {
                    if mode == .topRated, $0.average != $1.average { return ($0.average ?? 0) > ($1.average ?? 0) }
                    if $0.members != $1.members { return $0.members > $1.members }
                    return $0.id < $1.id
                }
                .map { Row(entry: $0.entry, summary: $0) }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if store.isInUse { filters; feed } else { invitation }
            }
            .padding(.horizontal, KyroDesign.Space.gutter)
            .padding(.vertical, KyroLayout.smallPadding)
        }
        .kyroPageBackground(feature: true)
        .refreshable { await store.refresh() }
        .task(id: store.members) { await store.refreshIfNeeded() }
        .onChange(of: store.members) { _, members in
            if let member, !members.contains(member) { self.member = nil }
        }
        .navigationTitle("Letterboxd")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Letterboxd Settings", systemImage: "gearshape") { managesMembers = true }
            }
        }
        .sheet(isPresented: $managesMembers) {
            NavigationStack { LetterboxdIntegrationSettings(showsDone: true) }
        }
        .letterboxdEntrySheet($selected)
    }

    private var invitation: some View {
        VStack(spacing: 16) {
            EmptyStateView(icon: "film.stack", title: "See what friends are watching",
                           subtitle: "Pick public Letterboxd members to see their ratings and reviews.")
            Button("Choose Members") { managesMembers = true }.buttonStyle(KyroPrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Show", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
            Menu {
                Picker("Member", selection: $member) {
                    Text("Everyone").tag(nil as String?)
                    ForEach(store.members, id: \.self) { name in
                        Text(name == store.settings.ownUsername ? "Me (@\(name))" : "@\(name)").tag(Optional(name))
                    }
                }
            } label: {
                Label(member.map { "@\($0)" } ?? "Everyone", systemImage: "person.crop.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: KyroDesign.minimumTouch)
            }
        }
    }

    @ViewBuilder private var feed: some View {
        let rows = rows
        ForEach(store.members.filter { store.issues[$0] != nil && (member == nil || member == $0) }, id: \.self) { name in
            Label("@\(name): \(store.issues[name] ?? "")", systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(Color.kyroSecondaryText)
        }
        if rows.isEmpty {
            if store.isRefreshing {
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            } else {
                EmptyStateView(icon: "film", title: "Nothing to show", subtitle: "Pull to refresh, or choose another view.")
            }
        }
        ForEach(rows) { row in
            Button { selected = row.entry } label: {
                LetterboxdActivityCard(entry: row.entry, summary: row.summary,
                                       fallbackPoster: store.posterFallbacks[row.entry.filmKey])
            }
            .buttonStyle(.plain)
        }
    }
}

/// The films those members logged last, as one shelf in Watch. It is the last row of a lazy page and
/// draws nothing until there is something to show, so nothing loads for someone who never gets there.
struct LetterboxdShelf: View {
    @State private var store = LetterboxdSocialStore.shared
    @State private var selected: LetterboxdActivity?
    @Environment(AppRouter.self) private var router

    var body: some View {
        let films = store.recentFilms(limit: 12)
        VStack(alignment: .leading, spacing: KyroDesign.Space.header) {
            if !films.isEmpty {
                HomeSectionHeader(title: "Friends on Letterboxd", icon: nil) { router.navigate(to: .letterboxd) }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: KyroDesign.Space.card) {
                        ForEach(films) { film in
                            Button { selected = film } label: { card(film) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, KyroDesign.Space.gutter)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await store.refreshIfNeeded() }
        .letterboxdEntrySheet($selected)
    }

    private func card(_ film: LetterboxdActivity) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LetterboxdPoster(url: film.poster, width: 110)
            Text(film.title).font(.footnote.weight(.semibold)).foregroundStyle(Color.kyroOnSurface).lineLimit(1)
            Text(film.rating.map { "\(film.displayName) · \($0.formatted())★" } ?? film.displayName)
                .font(.caption).foregroundStyle(Color.kyroSecondaryText).lineLimit(1)
        }
        .frame(width: 110, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    /// One film's entry, in a sheet. Its library and request actions open once the sheet is away.
    func letterboxdEntrySheet(_ entry: Binding<LetterboxdActivity?>) -> some View {
        modifier(LetterboxdEntrySheet(entry: entry))
    }
}

private struct LetterboxdEntrySheet: ViewModifier {
    @Binding var entry: LetterboxdActivity?
    @State private var pending: Route?
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content.sheet(item: $entry, onDismiss: {
            guard let route = pending else { return }
            pending = nil
            router.navigate(to: route)
        }) { item in
            NavigationStack {
                LetterboxdEntryView(entry: item) { route in
                    pending = route
                    entry = nil
                }
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { entry = nil } } }
            }
        }
    }
}

struct LetterboxdIntegrationSettings: View {
    var showsDone = false
    @State private var store = LetterboxdSocialStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var inputError: String?
    @State private var own = ""
    @State private var ownError: String?

    var body: some View {
        Form {
                Section {
                    Toggle("Show Letterboxd", isOn: Binding(get: { store.settings.enabled },
                        set: { value in store.update { $0.enabled = value } }))
                    LetterboxdBrandLink()
                } header: {
                    Text("Public Activity")
                } footer: {
                    Text("Ratings and reviews from the members you choose appear in Watch and on movie pages. Kyro reads their public feeds. It does not sign in to Letterboxd, read private activity, or change anything there. These choices stay on this iPhone, for this profile.")
                }
                .kyroSettingsRowSurface()
                Section("My Public Activity") {
                    TextField("Your username or profile URL", text: $own)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit(saveOwn)
                    Button("Save My Username", action: saveOwn)
                    if store.settings.ownUsername != nil {
                        Button("Clear My Username", role: .destructive) { own = ""; saveOwn() }
                    }
                    if let ownError { Text(ownError).font(.footnote).foregroundStyle(.red) }
                }
                .kyroSettingsRowSurface()
                Section {
                    TextField("Usernames or profile URLs", text: $username, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button("Add Members", systemImage: "person.badge.plus", action: add)
                        .disabled(username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let inputError { Text(inputError).font(.footnote).foregroundStyle(.red) }
                } footer: {
                    Text("Paste multiple usernames or public profile URLs separated by spaces, commas, or new lines. The limit is 24, including your own username.")
                }
                .kyroSettingsRowSurface()
                Section("Selected Members") {
                    if store.settings.members.isEmpty { Text("No members added").foregroundStyle(.secondary) }
                    ForEach(store.settings.members, id: \.self) { name in
                        LabeledContent {
                            Button("Remove @\(name)", systemImage: "minus.circle", role: .destructive) {
                                store.remove(name)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        } label: {
                            Text("@\(name)")
                            if let issue = store.issues[name] {
                                Text(issue).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .kyroSettingsRowSurface()
        }
        .formStyle(.grouped)
        .settingsListChrome()
        .tint(KyroTheme.shellTint)
        .disabled(store.scope.isTransient)
        .navigationTitle("Letterboxd")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: store.scope, initial: true) { _, _ in
            own = store.settings.ownUsername ?? ""
            username = ""
            inputError = nil
            ownError = nil
        }
    }

    private func add() {
        inputError = store.add(username)
        if inputError == nil { username = "" }
    }

    private func saveOwn() {
        ownError = store.setOwnUsername(own)
        if ownError == nil { own = store.settings.ownUsername ?? "" }
    }
}

private struct LetterboxdActivityCard: View {
    let entry: LetterboxdActivity
    let summary: LetterboxdFilmSummary?
    let fallbackPoster: URL?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            LetterboxdPoster(url: entry.poster, fallback: fallbackPoster, width: 66)
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.title).font(.headline)
                if let year = entry.year { Text(String(year)).font(.caption).foregroundStyle(.secondary) }
                if let summary {
                    Text(summary.members == 1 ? "1 member" : "\(summary.members) members")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let average = summary.average {
                        Label(average.formatted(.number.precision(.fractionLength(1))) + " average", systemImage: "star.fill")
                            .font(.caption.weight(.semibold))
                    }
                } else {
                    LetterboxdEntryByline(entry: entry)
                    if let review = entry.review {
                        if entry.containsSpoilers {
                            Label("Review contains spoilers", systemImage: "eye.slash")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text(verbatim: review)
                                .font(.subheadline)
                                .foregroundStyle(Color.kyroOnSurface)
                                .lineLimit(4)
                                .padding(.top, 3)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(Color.kyroSecondaryText)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(LetterboxdCardSurface(cornerRadius: 16))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct LetterboxdEntryByline: View {
    let entry: LetterboxdActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                LetterboxdMemberAvatar(entry: entry)
                Text(entry.displayName).font(.subheadline.weight(.medium))
            }
            if let rating = entry.rating {
                let halves = Int((rating * 2).rounded())
                HStack(spacing: 3) {
                    ForEach(0..<5) { index in
                        Image(systemName: halves >= (index + 1) * 2 ? "star.fill"
                              : halves == index * 2 + 1 ? "star.leadinghalf.filled" : "star")
                    }
                }
                .font(.caption)
                .foregroundStyle(.orange)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(rating.formatted()) out of 5 stars")
            }
            if let watched = entry.watched {
                Text("Watched \(watched.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt)))")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Posted \(entry.published.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if entry.rewatched {
                Label("Rewatch", systemImage: "arrow.counterclockwise").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct LetterboxdEntryView: View {
    let entry: LetterboxdActivity
    let open: (Route) -> Void
    @State private var store = LetterboxdSocialStore.shared
    @State private var movie: RequestMediaDetail?
    @State private var libraryContentID: String?
    @State private var libraryPoster: String?
    @State private var isLookingUp = false
    @State private var lookupFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 18) {
                    LetterboxdPoster(url: entry.poster, fallback: store.posterFallbacks[entry.filmKey],
                                     serverArtwork: libraryPoster ?? RequestImageURL.build(movie?.posterPath, size: .poster),
                                     width: 102)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(entry.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                        if let year = entry.year { Text(String(year)).foregroundStyle(.secondary) }
                        LetterboxdEntryByline(entry: entry)
                    }
                }
                if let review = LetterboxdReviewPresentation(entry), store.members.contains(entry.member) {
                    LetterboxdReviewBody(review: review, link: entry.link)
                }
                Link(destination: entry.link) { Label("Original Entry", systemImage: "arrow.up.right.square") }
                if let id = entry.tmdbID {
                    libraryAction(id: id)
                } else {
                    Label("No verified film match", systemImage: "film")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let overview = movie?.overview, !overview.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Overview").font(.headline)
                        Text(verbatim: overview).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(KyroLayout.safePadding)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .kyroPageBackground(feature: true)
        .tint(KyroTheme.shellTint)
        .navigationTitle("Letterboxd")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.scope) { await lookUp() }
    }

    @ViewBuilder private func libraryAction(id: Int) -> some View {
        if isLookingUp {
            ProgressView("Checking Silo library…").font(.footnote)
        } else if let contentID = libraryContentID {
            Label("In Your Library", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
            Button {
                open(.itemDetail(contentId: contentID))
            } label: { Label("Open Movie to Play", systemImage: "play.rectangle") }
                .buttonStyle(.borderedProminent)
        } else if movie?.availability == .missing && RequestsFeatureStore.shared.isEnabled {
            Button {
                open(.requestDetail(mediaType: .movie, tmdbId: id))
            } label: { Label("Not in Library · View Request Options", systemImage: "plus.circle") }
                .buttonStyle(.bordered)
        } else if movie?.availability == .missing {
            Label("Not in Library · Requests Unavailable", systemImage: "film")
                .font(.footnote).foregroundStyle(.secondary)
        } else if lookupFailed || movie != nil {
            Label("Library availability could not be confirmed.", systemImage: "questionmark.circle")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func lookUp() async {
        movie = nil
        libraryContentID = nil
        libraryPoster = nil
        lookupFailed = false
        guard store.scope != .guest, let id = entry.tmdbID else { return }
        isLookingUp = true
        defer { isLookingUp = false }
        let scope = store.scope
        let result = try? await MediaServerGate.silo.requestsDetail(mediaType: .movie, tmdbId: id)
        guard !Task.isCancelled, scope == store.scope else { return }
        movie = result?.tmdbId == id && result?.mediaType == .movie ? result : nil
        if movie?.availability == .available, let contentID = movie?.libraryContentId {
            libraryContentID = contentID
            return
        }
        guard movie?.availability != .missing else { return }
        // The requests capability may be disabled. Search is only candidate
        // discovery; never open a title without verifying its exact TMDB ID.
        let page = try? await MediaServerGate.silo.catalogPage(.search(entry.title, type: "movie", limit: 8))
        let candidates = (page?.response.items ?? []).filter { candidate in
            candidate.type == "movie" && candidate.title.compare(entry.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        for candidate in candidates.prefix(3) {
            guard !Task.isCancelled, scope == store.scope else { return }
            let detail = try? await MediaServerGate.silo.itemDetail(contentId: candidate.contentId)
            guard !Task.isCancelled, scope == store.scope else { return }
            if detail?.tmdbId.flatMap(Int.init) == id {
                libraryContentID = candidate.contentId
                libraryPoster = detail?.posterUrl
                return
            }
        }
        lookupFailed = true
    }
}

private struct LetterboxdPoster: View {
    let url: URL?
    var fallback: URL? = nil
    var serverArtwork: String? = nil
    let width: CGFloat
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let serverArtwork {
                AsyncImageView(url: serverArtwork, targetSize: CGSize(width: width, height: width * 1.5),
                               contentMode: .fill)
            } else {
                Image(systemName: "film").foregroundStyle(.secondary)
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
        .task(id: [url, fallback]) {
            image = nil
            let candidates = [url, fallback == url ? nil : fallback].compactMap { $0 }
            for candidate in candidates {
                if let thumbnail = await LetterboxdThumbnail.load(candidate, avatar: false), !Task.isCancelled {
                    image = UIImage(cgImage: thumbnail)
                    break
                }
            }
        }
    }
}

private struct LetterboxdCardSurface: View {
    let cornerRadius: CGFloat
    private let appearance = KyroAppAppearanceStore.shared

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        if appearance.selection == .signature {
            shape.fill(KyroSignature.card)
                .overlay(shape.strokeBorder(KyroSignature.border))
        } else if appearance.selection.customCanvas {
            shape.fill(appearance.selection.panel)
        } else if appearance.selection.isOLED {
            shape.fill(Color.black)
                .overlay(shape.strokeBorder(Color.white.opacity(0.14)))
        } else {
            shape.fill(.thinMaterial)
        }
    }
}

private enum LetterboxdThumbnail {
    private final class Entry { let image: CGImage; init(_ image: CGImage) { self.image = image } }
    /// Small decoded images, so scrolling back does not download them again.
    nonisolated(unsafe) private static let cache: NSCache<NSURL, Entry> = {
        let cache = NSCache<NSURL, Entry>()
        cache.countLimit = 120
        return cache
    }()

    nonisolated static func load(_ url: URL, avatar: Bool) async -> CGImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached.image }
        guard let image = await download(url, avatar: avatar) else { return nil }
        cache.setObject(Entry(image), forKey: url as NSURL)
        return image
    }

    nonisolated private static func download(_ url: URL, avatar: Bool) async -> CGImage? {
        let bytes = try? await (avatar ? LetterboxdFeed.avatarData(url) : LetterboxdFeed.posterData(url))
        guard let bytes, !Task.isCancelled,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: avatar ? 96 : 480
        ] as CFDictionary)
    }
}

private struct LetterboxdMemberAvatar: View {
    let entry: LetterboxdActivity
    @State private var image: UIImage?
    @ScaledMetric(relativeTo: .caption) private var size = 24.0

    var body: some View {
        ZStack {
            Circle().fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                let initials = entry.displayName.split(whereSeparator: { $0.isWhitespace || $0 == "_" })
                    .prefix(2).compactMap(\.first)
                Text(String(initials).uppercased()).font(.caption2.weight(.semibold))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: entry.avatar) {
            image = nil
            if let url = entry.avatar, let thumbnail = await LetterboxdThumbnail.load(url, avatar: true),
               !Task.isCancelled {
                image = UIImage(cgImage: thumbnail)
            }
        }
    }
}

private struct LetterboxdBrandLink: View {
    var body: some View {
        Link(destination: URL(string: "https://letterboxd.com/")!) {
            HStack(spacing: 8) {
                Image("LetterboxdLinkDots").resizable().scaledToFit().frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text("Letterboxd").font(.headline)
                Image(systemName: "arrow.up.right").font(.caption2).accessibilityHidden(true)
            }
        }
        .accessibilityHint("Opens letterboxd.com")
    }
}

/// An opened review: its text right away, or behind a reveal when it holds spoilers, and a link
/// to the rest when the feed cut it short.
private struct LetterboxdReviewBody: View {
    let review: LetterboxdReviewPresentation
    let link: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if review.requiresReveal {
                DisclosureGroup("Reveal Review with Spoilers") { text.padding(.top, 8) }
            } else {
                text
            }
            if review.isTruncated {
                Link(destination: link) { Label("Continue Reading on Letterboxd", systemImage: "arrow.up.right.square") }
                    .font(.footnote)
            }
        }
    }

    private var text: some View {
        Text(verbatim: review.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
    }
}

/// What the chosen members thought of the film on screen. Closed to one line until opened.
struct LetterboxdMovieReviews: View {
    let opinions: [LetterboxdActivity]
    @State private var isExpanded = false

    private var summary: String {
        let ratings = opinions.compactMap(\.rating)
        let people = opinions.count == 1 ? opinions[0].displayName : "\(opinions.count) people you chose"
        guard !ratings.isEmpty else { return people }
        let average = ratings.reduce(0, +) / Double(ratings.count)
        return "\(average.formatted(.number.precision(.fractionLength(1))))★ from \(people)"
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            LazyVStack(spacing: 12) {
                ForEach(opinions) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        LetterboxdEntryByline(entry: entry)
                        if let review = LetterboxdReviewPresentation(entry) {
                            LetterboxdReviewBody(review: review, link: entry.link).font(.subheadline)
                        }
                        Link("Open on Letterboxd", destination: entry.link).font(.footnote)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(LetterboxdCardSurface(cornerRadius: KyroDesign.Radius.card))
                }
            }
            .padding(.top, 12)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Letterboxd").kyroSectionHeading()
                Text(summary).font(.subheadline).foregroundStyle(Color.kyroSecondaryText)
            }
        }
        .foregroundStyle(Color.kyroOnSurface)
        .tint(Color.kyroOnSurface)
    }
}

extension LetterboxdScope {
    /// The signed-in server, account and profile. Nothing is read or saved while they are changing.
    @MainActor static var current: Self {
        guard let account = AccountScope.current, account.serverId == ServerRegistry.shared.activeServerId,
              let profile = account.profileId, profile == ServerRegistry.shared.activeProfileId else { return .unavailable }
        return .init(serverID: account.serverId, accountID: account.localAccountId, profileID: profile,
                     verifiedServerID: ServerRegistry.shared.entry(with: account.serverId)?.verifiedServerId)
    }
}
#endif
