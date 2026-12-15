#if KYRO_LIVETV166_HOST_TESTS
import Foundation

/// Build 166 Live TV: provider findings recorded as counts (Stage 1), the portrait timeline's
/// ordering, grouping and eligibility (Stage 2), one-tap continuity (Stage 3), quality versions
/// and switching rules (Stage 4), the popover and full-screen contracts (Stage 5) and bounded
/// lookups (Stage 6). Real parsers, the real SQLite catalog and fixed clocks. No simulator, no
/// network, no provider account.
@main @MainActor
enum KyroBuild166LiveTVHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() async throws {
        listingStats()
        timelineSections()
        liveEdgeRewind()
        deferredMinimize()
        nowPlayingLine()
        continuity()
        qualityNames()
        qualityGrouping()
        channelReliability()
        qualityChoices()
        try await catalogVersions()
        guideChannelGeometry()
        guideTimeNavigation()
        guideProgramDetails()
        guideCategoryHideScope()
        try sourceContracts()
        print("Build 166 Live TV: \(count) checks passed.")
    }

    static func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static var newYork: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    static func program(_ start: Date, minutes: Int, _ title: String, guide: String = "espn.us") -> EPGProgram {
        EPGProgram(channelID: guide, start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)), title: title)
    }

    static func listing(_ program: EPGProgram, archive: Bool?, offset: Int? = -5 * 3600) -> XtreamArchiveListing {
        XtreamArchiveListing(program: program, hasArchive: archive, observedOffsetSeconds: offset)
    }

    // MARK: Stage 1

    private static func listingStats() {
        // 2026-12-03 02:00 UTC = 21:00 New York (Dec 2).
        let now = utc(2026, 12, 3, 2, 0)
        let zone = TimeZone(identifier: "America/New_York")!
        var listings: [XtreamArchiveListing] = []
        for hour in 1...60 {  // one programme an hour, back 60 hours
            let start = now.addingTimeInterval(TimeInterval(-hour * 3600))
            listings.append(listing(program(start, minutes: 60, "P\(hour)"), archive: hour <= 10 ? true : (hour <= 50 ? false : nil)))
        }
        listings.append(listing(program(now.addingTimeInterval(-600), minutes: 60, "Now"), archive: nil))
        listings.append(listing(program(now.addingTimeInterval(3000), minutes: 30, "Next"), archive: nil))
        let support = LiveTVArchiveSupport(source: .xtream, days: 2)
        let stats = LiveTVArchiveListingStats.make(listings, support: support, zone: zone, now: now)
        check(stats.total == 62 && stats.past == 60 && stats.upcoming == 1, "past, current and upcoming are counted apart")
        check(stats.pastFlagged == 10 && stats.pastUnflagged == 40 && stats.pastUnknown == 10,
              "flagged, unflagged and unmarked programmes are counted, as the device's 51/10 answer needs")
        check(stats.pastInsideRetention == 47, "programmes inside the 2-day window less the 15-minute margin")
        check(stats.oldestFlaggedHours == 10 && stats.oldestListedHours == 60, "oldest flagged and listed ages, in hours")
        check(stats.offsetsAgree == true, "listing times agree with the panel clock in New York")
        let wrong = LiveTVArchiveListingStats.make(listings, support: support, zone: TimeZone(identifier: "Europe/London")!, now: now)
        check(wrong.offsetsAgree == false, "a listing clock that disagrees with the account clock is reported")
        check(LiveTVArchiveListingStats.make(listings, support: support, zone: nil, now: now).offsetsAgree == nil,
              "without a panel zone agreement is unknown, not assumed")
        let detail = stats.journalDetail
        check(detail.contains("flagged=10") && detail.contains("offsets_agree=true") && !detail.contains("P1"),
              "the journal line carries counts only, never titles")
    }

    // MARK: Stage 2

    private static func timelineSections() {
        // 23:30 New York on Wednesday 2 December 2026.
        let now = utc(2026, 12, 3, 4, 30)
        let calendar = newYork
        let support = LiveTVArchiveSupport(source: .xtream, days: 2)
        var guide: [EPGProgram] = []
        var archive: [XtreamArchiveListing] = []
        // Hourly programmes at quarter past, from 60 hours ago to 8 hours ahead; the current one
        // started 23:15, so the next three start after midnight.
        var start = now.addingTimeInterval(-60 * 3600 - 15 * 60)
        while start < now.addingTimeInterval(8 * 3600) {
            let p = program(start, minutes: 60, "P \(Int(start.timeIntervalSince1970))")
            if start < now.addingTimeInterval(-6 * 3600) { archive.append(listing(p, archive: true)) } else { guide.append(p) }
            start = start.addingTimeInterval(3600)
        }
        let timeline = LiveTVProgrammeTimeline.make(guide: guide, archive: archive, support: support,
                                                    panelZoneKnown: true, now: now)
        let sections = timeline.portraitSections(now: now, calendar: calendar)
        let flat = sections.flatMap(\.entries)
        check(zip(flat, flat.dropFirst()).allSatisfy { $0.start > $1.start }, "one list, newest first")
        check(flat.filter { $0.phase == .upcoming }.count == 3, "upcoming capped at the nearest three")
        check(flat.prefix(4).last?.phase == .current, "the programme on now sits right under them")
        check(sections.map(\.title) == ["Tomorrow", "Today", "Yesterday", "Monday, November 30"],
              "Tomorrow / Today / Yesterday / long dates, in the viewer's calendar: \(sections.map(\.title))")
        check(sections.allSatisfy { day in day.entries.allSatisfy { calendar.startOfDay(for: $0.start) == day.id } },
              "every row sits under its own day")
        check(Set(flat.map(\.id)).count == flat.count, "no programme appears twice")
        let past = flat.filter { $0.phase == .past }
        check(past.filter(\.isPlayable).allSatisfy { $0.start >= now.addingTimeInterval(-(2 * 86400 - 900)) },
              "only programmes inside the retention window are playable")
        check(past.last?.availability == .outsideRetention && past.contains(where: \.isPlayable),
              "the oldest programmes, beyond the window, are listed but not offered")
        check(past.filter { $0.start > now.addingTimeInterval(-6 * 3600) }.allSatisfy(\.isPlayable),
              "recent guide programmes are playable on an archived channel")
        check(timeline.offersArchive, "an archived channel offers its archive")

        // A channel without an archive keeps its schedule and offers nothing to play.
        let plain = LiveTVProgrammeTimeline.make(guide: guide, archive: [], support: nil, panelZoneKnown: true, now: now)
        let plainFlat = plain.portraitSections(now: now, calendar: calendar).flatMap(\.entries)
        check(!plain.offersArchive && plainFlat.allSatisfy { !$0.isPlayable } && plainFlat.contains { $0.phase == .current }
              && plainFlat.contains { $0.phase == .upcoming }, "no catch-up: schedule kept, no play controls")
        // The panel's per-programme flag wins: a programme it says is gone is not offered.
        let flagged = LiveTVProgrammeTimeline.make(
            guide: [], archive: [listing(program(now.addingTimeInterval(-3 * 3600), minutes: 60, "Gone"), archive: false),
                                 listing(program(now.addingTimeInterval(-2 * 3600), minutes: 60, "Kept"), archive: true)],
            support: support, panelZoneKnown: true, now: now)
        check(flagged.entries.first { $0.title == "Gone" }?.availability == .providerSaysUnavailable
              && flagged.entries.first { $0.title == "Kept" }?.isPlayable == true, "has_archive 0 is never offered")
        // Unknown panel zone: nothing is offered, so no guessed timestamps are ever requested.
        let unknownZone = LiveTVProgrammeTimeline.make(guide: guide, archive: archive, support: support,
                                                       panelZoneKnown: false, now: now)
        check(!unknownZone.offersArchive, "an unknown provider zone offers nothing")
        // Missing programmes are not invented: a gap stays a gap.
        let gap = LiveTVProgrammeTimeline.make(
            guide: [program(now.addingTimeInterval(-5 * 3600), minutes: 60, "A"), program(now.addingTimeInterval(-1800), minutes: 60, "B")],
            archive: [], support: support, panelZoneKnown: true, now: now)
        check(gap.entries.map(\.title) == ["A", "B"], "no placeholder rows fill a gap in the listings")
        check(LiveTVProgrammeTimeline.dayTitle(calendar.startOfDay(for: utc(2026, 11, 30, 18, 0)),
                                               today: calendar.startOfDay(for: now), calendar: calendar) == "Mon 30",
              "the landscape strip's short day tabs are unchanged")
    }

    private static func nowPlayingLine() {
        let start = utc(2026, 12, 3, 1, 15)
        let request = LiveTVArchiveRequest(kind: .catchup, channelID: "p:9", streamID: 9, programmeID: "espn.us:1",
                                           programmeTitle: "College Basketball: Alabama at Miami",
                                           programmeStart: start, programmeEnd: start.addingTimeInterval(7200))
        let live = LiveTVNowPlayingInfo(title: "SportsCenter", start: start.addingTimeInterval(7200),
                                        end: start.addingTimeInterval(10800), nextTitle: nil, progress: 0.1,
                                        elapsed: 360, duration: 3600)
        let archived = LiveTVWatchNowPlaying.make(channelName: "US: ESPN FHD", category: "Sports", archive: request, live: live)
        check(archived.title == "College Basketball: Alabama at Miami" && !archived.isLive && archived.tag == "CATCH-UP"
              && archived.subtitle.hasPrefix("US: ESPN FHD · "), "the archive programme keeps its own identity under the player")
        let onAir = LiveTVWatchNowPlaying.make(channelName: "US: ESPN FHD", category: "Sports", archive: nil, live: live)
        check(onAir.title == "SportsCenter" && onAir.isLive && onAir.tag == nil, "live shows the programme on now")
        let bare = LiveTVWatchNowPlaying.make(channelName: "US: ESPN FHD", category: " ", archive: nil, live: nil)
        check(bare.title == "US: ESPN FHD" && bare.subtitle == "Live TV", "no listing: the channel, never a guess")
        let over = LiveTVWatchNowPlaying.make(channelName: "C", category: "", archive: LiveTVArchiveRequest(
            kind: .startOver, channelID: "p:9", streamID: 9, programmeID: "x", programmeTitle: "T",
            programmeStart: start, programmeEnd: start.addingTimeInterval(60)), live: nil)
        check(over.tag == "START OVER", "Start Over is labelled as such")
    }

    // MARK: Stage 3

    private static func continuity() {
        let request = LiveTVArchiveRequest(kind: .catchup, channelID: "p:9", streamID: 9, programmeID: "x",
                                           programmeTitle: "T", programmeStart: utc(2026, 12, 2, 18, 0),
                                           programmeEnd: utc(2026, 12, 2, 19, 0))
        func keeps(_ presented: String, _ active: String?, _ archive: LiveTVArchiveRequest?, _ state: LiveTVPlaybackState) -> Bool {
            LiveTVArchiveContinuity.keepsArchive(presentedChannelID: presented, activeChannelID: active,
                                                 activeArchive: archive, state: state)
        }
        check(keeps("p:9", "p:9", request, .playing), "full screen over the playing archive keeps it")
        check(keeps("p:9", "p:9", request, .paused) && keeps("p:9", "p:9", request, .buffering),
              "a paused or buffering archive is kept too")
        check(keeps("p:9", "p:9", request, .failed), "a failed archive stays, with Retry and Watch Live")
        check(!keeps("p:9", "p:9", request, .stopped), "a stopped session starts the channel")
        check(!keeps("p:9", "p:9", nil, .playing), "live is left to the session's own no-op")
        check(!keeps("p:7", "p:9", request, .playing), "another channel presented is a real tune")
    }

    // MARK: Stage 4

    private static func qualityNames() {
        let fhd = LiveTVChannelQualityName.parse("US: ESPN FHD")
        check(fhd.key == "us: espn" && fhd.tier == .fhd && fhd.isTagged && fhd.label == "FHD", "US: ESPN FHD")
        check(LiveTVChannelQualityName.parse("US: ESPN 4K").tier == .uhd && LiveTVChannelQualityName.parse("US: ESPN UHD").label == "4K",
              "4K and UHD are one tier")
        let plain = LiveTVChannelQualityName.parse("US: ESPN")
        check(plain.key == "us: espn" && plain.tier == .standard && !plain.isTagged && plain.label == "Standard",
              "an untagged channel reads as Standard")
        check(LiveTVChannelQualityName.parse("US: ESPN HD").tier == .hd && LiveTVChannelQualityName.parse("US: ESPN SD").tier == .standard,
              "HD and SD tags")
        let hevc = LiveTVChannelQualityName.parse("US: ESPN FHD HEVC")
        check(hevc.key == "us: espn" && hevc.label == "FHD HEVC", "extra tags are kept in the label")
        check(LiveTVChannelQualityName.parse("US: ESPN (FHD)").tier == .fhd && LiveTVChannelQualityName.parse("US: ESPN | FHD").key == "us: espn",
              "bracketed and separated tags")
        check(LiveTVChannelQualityName.parse("HD Movies Plus").key == "hd movies plus", "a quality word inside a name stays")
        check(LiveTVChannelQualityName.parse("ESPN 2").key == "espn 2", "a channel number is identity, not quality")
        check(LiveTVChannelQualityName.parse("4K").key == "4k", "a one-word name is never emptied")
        check(LiveTVChannelQualityName.parse("US: ESPN ᴴᴰ").tier == .hd && LiveTVChannelQualityName.parse("US: ESPN ᴿᴬᵂ").label == "Standard RAW",
              "superscript tags some providers use")
    }

    static let provider = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    static func channel(_ n: Int, _ name: String, category: String = "US| Sports", guide: String? = "espn.us",
                        archive: LiveTVArchiveSupport? = nil, provider: UUID = provider) -> LiveTVChannel {
        LiveTVChannel(id: "\(provider.uuidString):\(n)", guideID: guide, name: name,
                      streamURL: URL(string: "http://iptv.example/live/u/p/\(n).ts")!, logoURL: nil,
                      category: category, streamID: n, archive: archive)
    }

    private static func qualityGrouping() {
        let current = channel(1, "US: ESPN FHD")
        let candidates = [
            channel(2, "US: ESPN 4K", category: "US| 4K", guide: nil),       // quality category
            channel(3, "US: ESPN"),                                          // same category
            channel(4, "US: ESPN 2"),                                        // a different channel
            channel(5, "US: ESPN Deportes FHD"),                             // a different channel
            channel(6, "CA: ESPN FHD"),                                      // another region
            channel(7, "US: ESPN HD", category: "US| Entertainment", guide: "espn.us"),  // same guide ID
            channel(8, "US: ESPN SD", category: "US| Entertainment", guide: "other"),     // unrelated category and guide
            channel(9, "US: ESPN FHD", category: "US| Sports"),              // duplicate label
            channel(10, "US: ESPN FHD", provider: UUID()),                   // another provider
            channel(11, "US: ESPN")                                          // second Standard
        ]
        let variants = LiveTVQualityVariants.group(current: current, candidates: candidates)
        check(variants.map(\.label) == ["4K", "FHD", "HD", "Standard"], "best first: \(variants.map(\.label))")
        check(variants.map(\.channel.id) == [candidates[0].id, current.id, candidates[5].id, candidates[1].id],
              "exactly the versions: quality category, same guide ID, same category; first of a label wins")
        check(variants.contains { $0.channel.id == current.id }, "the playing channel is always listed")
        check(!LiveTVQualityVariants.isVersion(channel(12, "US: ESPN"), of: channel(13, "US: ESPN")),
              "two untagged channels with one name are not quality versions")
        check(LiveTVQualityVariants.group(current: channel(14, "Local News"), candidates: []).count == 1,
              "a channel without versions lists only itself")
        // Ordinary linear channels: one network is not one programme. Affiliates in different
        // markets, sister networks and timeshifts carry different shows, even with one guide ID.
        let affiliate = channel(20, "US: CBS 4 Denver (KCNC) FHD", category: "US| Locals", guide: "cbs.us")
        for other in ["US: CBS 2 Chicago (WBBM) HD", "US: CBS 4 Denver (KCNC) East FHD", "US: CBS Sports Network HD",
                      "US: CBS 4 Denver (KCNC) +1 HD", "US: CBS News 24/7 HD"] {
            check(!LiveTVQualityVariants.isVersion(channel(21, other, category: "US| Locals", guide: "cbs.us"), of: affiliate),
                  "not the same content: \(other)")
        }
        check(LiveTVQualityVariants.isVersion(channel(22, "US: CBS 4 Denver (KCNC) HD", category: "US| Locals", guide: "cbs.us"),
                                              of: affiliate), "the same affiliate in another quality is a version")
        check(LiveTVQualityVariants.isQualityCategory("US| 4K UHD") && !LiveTVQualityVariants.isQualityCategory("US| Sports"),
              "quality categories are recognised by whole words")
    }

    private static func channelReliability() {
        let current = channel(30, "US: WABC FHD")
        let uhd = channel(31, "US: WABC 4K")
        let hd = channel(32, "US: WABC HD")
        let duplicate = channel(33, "US: WABC HD")
        let timeshift = channel(34, "US: WABC +1 4K")
        let candidates = [uhd, hd, duplicate, timeshift]
        let unknown = LiveTVQualityVariants.group(current: current, candidates: candidates)
        check(unknown.map(\.id) == [uhd.id, current.id, hd.id], "unknown history keeps provider quality order")
        let ranked = LiveTVQualityVariants.group(current: current, candidates: candidates,
                                                 reliability: [uhd.id: .unstable, hd.id: .failing])
        check(ranked.map(\.id) == [current.id, uhd.id, duplicate.id], "unstable 4K drops one tier; a healthier duplicate wins")
        check(ranked[1].reliability.note == "Unstable recently", "an unstable alternative explains its history")
        let currentFailing = LiveTVQualityVariants.group(current: current, candidates: candidates,
                                                         reliability: [current.id: .failing, uhd.id: .failing])
        check(currentFailing.first?.id == hd.id && currentFailing.contains { $0.id == current.id },
              "healthy feeds lead prompt failures; current tune remains listed")

        let suite = "kyro.linear-health.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 10_000)
        let store = LiveTVChannelHealthStore(defaults: defaults, now: { now })
        var recorder = LiveTVChannelHealthRecorder()
        func observe(_ state: LiveTVPlaybackState, _ uptime: TimeInterval, archive: Bool = false,
                     id: String? = nil) -> LiveTVChannelHealthRecorder.Event? {
            let event = recorder.observe(state: state, channelID: id ?? uhd.id, excluded: archive,
                                         unavailableAtSource: false, uptime: uptime)
            if let event { store.record(event) }
            now += 1
            return event
        }
        check(observe(.connecting, 1) == nil, "connecting alone is not evidence")
        check(observe(.playing, 2) == .success(channelID: uhd.id, startup: 1), "passive start is counted")
        check(observe(.buffering, 3) == .stall(channelID: uhd.id) && observe(.playing, 4) == nil,
              "a stall counts once and recovery is not a second start")
        check(store.reliability(of: [uhd.id, uhd.id])[uhd.id] == .unknownOrHealthy,
              "duplicate catalog IDs are harmless and one stall does not demote")
        _ = observe(.buffering, 5)
        check(store.reliability(of: [uhd.id])[uhd.id] == .unstable, "two recent stalls demote")
        _ = observe(.connecting, 6, archive: true)
        check(observe(.playing, 7, archive: true) == nil, "catch-up is excluded")
        _ = observe(.connecting, 8)
        _ = observe(.playing, 9)
        check(store.reliability(of: [uhd.id])[uhd.id] == .unstable, "one clean tune is not enough")
        _ = observe(.connecting, 10, id: current.id)
        _ = observe(.connecting, 11)
        _ = observe(.playing, 12)
        let reloaded = LiveTVChannelHealthStore(defaults: defaults, now: { now })
        check(reloaded.reliability(of: [uhd.id])[uhd.id] == .unknownOrHealthy, "two clean tunes recover after relaunch")
        _ = observe(.failed, 13)
        check(observe(.failed, 14) == nil, "repeated terminal state is not a second failure")
        _ = observe(.connecting, 15)
        _ = observe(.failed, 16)
        check(store.reliability(of: [uhd.id])[uhd.id] == .failing, "two failed attempts rank below healthy feeds")
        now += LiveTVChannelHealth.failureMemory
        check(store.reliability(of: [uhd.id])[uhd.id] == .unknownOrHealthy, "old evidence expires")

        var sameStation = LiveTVChannelHealthRecorder()
        _ = sameStation.observe(state: .connecting, channelID: uhd.id, tuneID: 1, excluded: false,
                                unavailableAtSource: false, uptime: 1)
        _ = sameStation.observe(state: .playing, channelID: uhd.id, tuneID: 1, excluded: false,
                                unavailableAtSource: false, uptime: 2)
        check(sameStation.observe(state: .playing, channelID: uhd.id, tuneID: 2, excluded: false,
                                  unavailableAtSource: false, uptime: 3) == .success(channelID: uhd.id, startup: nil),
              "a new attempt is counted even if the observed state did not visit connecting")
        var history = LiveTVChannelHealth()
        for count in 0..<20 { history.recordStall(at: now.addingTimeInterval(Double(count))) }
        check(history.stalls.count == LiveTVChannelHealth.historyLimit, "per-channel evidence is bounded")
    }

    private static func qualityChoices() {
        let now = utc(2026, 12, 3, 2, 0)
        let request = LiveTVArchiveRequest(kind: .catchup, channelID: "\(provider.uuidString):1", streamID: 1,
                                           programmeID: "espn.us:1", programmeTitle: "Game",
                                           programmeStart: now.addingTimeInterval(-5 * 3600), programmeEnd: now.addingTimeInterval(-3 * 3600))
        func variant(_ n: Int, _ name: String, _ support: LiveTVArchiveSupport?, known: Bool = true) -> LiveTVQualityVariant {
            LiveTVQualityVariant(channel: channel(n, name), name: .parse(name), archive: support, isArchiveKnown: known)
        }
        let fhd = variant(1, "US: ESPN FHD", .xtream(archive: 1, durationDays: 2))
        let uhd = variant(2, "US: ESPN 4K", nil)
        let sd = variant(3, "US: ESPN", .xtream(archive: 1, durationDays: 2))
        let short = variant(4, "US: ESPN HD", LiveTVArchiveSupport(source: .xtream, days: 0))
        let unknown = variant(5, "US: ESPN SD", nil, known: false)
        check(fhd.replayText == "2 days of replay" && uhd.replayText == "No replay"
              && unknown.replayText == "Replay availability unknown" && short.replayText == "Replay availability unknown",
              "each version's own replay, as the reference shows it")
        check(variant(6, "X FHD", .xtream(archive: 1, durationDays: 1)).replayText == "1 day of replay", "singular day")
        check(variant(7, "X FHD", .m3u(attributes: ["catchup": "default", "catchup-days": "3"], header: [:])).replayText
              == "Replay not supported for this playlist", "an M3U archive is named, not promised")
        let playing = fhd.channel.id
        func choice(_ v: LiveTVQualityVariant, _ archive: LiveTVArchiveRequest?, zone: Bool = true) -> LiveTVQualityVariants.Choice {
            LiveTVQualityVariants.choice(for: v, playingChannelID: playing, archive: archive, panelZoneKnown: zone, now: now)
        }
        check(choice(fhd, nil) == .current && choice(fhd, request) == .current, "the playing version is current")
        check(choice(uhd, nil) == .available && choice(unknown, nil) == .available, "live: every version can be tuned")
        check(choice(sd, request) == .available, "archive: a version with the same retention plays the programme")
        if case .unavailableForArchive(let reason) = choice(uhd, request) {
            check(reason == "No replay for this programme", "archive: a version without an archive says so")
        } else { check(false, "a version without an archive cannot take the programme") }
        if case .unavailableForArchive = choice(unknown, request) {} else { check(false, "unknown replay is not chosen for an archive") }
        if case .unavailableForArchive = choice(sd, request, zone: false) {} else { check(false, "no panel zone, no archive switch") }
        let old = LiveTVArchiveRequest(kind: .catchup, channelID: playing, streamID: 1, programmeID: "o", programmeTitle: "Old",
                                       programmeStart: now.addingTimeInterval(-47.9 * 3600), programmeEnd: now.addingTimeInterval(-47 * 3600))
        check(choice(variant(8, "US: ESPN HD", .xtream(archive: 1, durationDays: 7)), old) == .available
              && choice(sd, old) != .available, "retention is judged per version")

        // Archive request construction on the other version: same programme, same minute.
        let moved = request.retargeted(channelID: sd.channel.id, streamID: 3, programmeOffset: 1_234)
        check(moved.channelID == sd.channel.id && moved.streamID == 3 && moved.programmeID == request.programmeID
              && moved.programmeTitle == request.programmeTitle && moved.programmeStart == request.programmeStart
              && moved.kind == request.kind && moved.startOffset == 1_200, "the programme keeps its identity, to the minute")
        check(request.retargeted(channelID: "x", streamID: 3, programmeOffset: 99_999).startOffset == 7_140
              && request.retargeted(channelID: "x", streamID: 3, programmeOffset: -5).startOffset == 0, "kept inside the programme")
        let zone = TimeZone(identifier: "America/New_York")!
        let url = try! XtreamArchiveURLBuilder.url(server: "http://panel.example:8080", username: "u", password: "p",
                                                   request: moved, zone: zone, format: .path)
        check(url.absoluteString == "http://panel.example:8080/timeshift/u/p/100/2026-12-02:16-20/3.ts",
              "the moved request asks the version's stream from the same minute, in the panel's zone: \(url.absoluteString)")
    }

    // MARK: Stage 6, real catalog

    private static func catalogVersions() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kyro166-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LiveTVChannelCatalogStore(directory: directory)
        var channels: [LiveTVChannel] = []
        for n in 0..<20_000 { channels.append(channel(1000 + n, "US: Channel \(n) FHD", category: "US| Cat \(n % 40)", guide: "g\(n)")) }
        channels += [
            channel(1, "US: ESPN FHD", archive: .xtream(archive: 1, durationDays: 2)),
            channel(2, "US: ESPN 4K", category: "US| 4K", guide: nil),
            channel(3, "US: ESPN", archive: .xtream(archive: 1, durationDays: 2)),
            channel(4, "US: ESPN 2 FHD"),
            channel(5, "US: ESPNews"),
            channel(6, "US: ESPN Deportes", archive: .init(source: .m3u, days: 7))
        ]
        var missingStream = channel(7, "US: Archived Without Stream", archive: .xtream(archive: 1, durationDays: 2))
        missingStream.streamID = nil
        channels.append(missingStream)
        _ = try await LiveTVChannelCatalogImporter.replace(channels, providerID: provider, in: store)
        let guideRows = await store.page(providerID: provider, query: "ESPN")
        check(guideRows.allSatisfy { $0.archive == nil }, "ordinary paged guide rows do not carry archive or template data")
        let checkedIDs = Array(channels.prefix(200).map(\.id)) + Array(channels.suffix(7).map(\.id))
        let badges = await store.catchUpBadgeIDs(providerID: provider, channelIDs: checkedIDs)
        let eligible = await store.page(providerID: provider, archiveOnly: true)
        check(badges == Set(eligible.map(\.id)) && badges == ["\(provider.uuidString):1", "\(provider.uuidString):3"],
              "batched Guide badges exactly match Catch Up and omit M3U and missing streams")
        let unknown = await store.catchUpBadgeIDs(providerID: UUID(), channelIDs: checkedIDs)
        check(unknown.isEmpty, "a different provider cannot borrow badge results")
        let searchBadges = await store.catchUpBadgeIDs(providerID: provider, channelIDs: guideRows.map(\.id))
        check(searchBadges == badges, "search rows also get badges without changing their catalog payload")
        let started = Date()
        let found = await store.channels(providerID: provider, nameContainingAll: ["US:", "ESPN"])
        let elapsed = Date().timeIntervalSince(started) * 1000
        print(String(format: "  version lookup in %d channels: %.2f ms, %d candidates", channels.count, elapsed, found.count))
        let versionArchive = await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):3")
        let noArchive = await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):2")
        let otherProvider = await store.channels(providerID: UUID(), nameContainingAll: ["ESPN"])
        let punctuation = await store.channels(providerID: provider, nameContainingAll: [":", "|"])
        let quoted = await store.channels(providerID: provider, nameContainingAll: ["\"ESPN\" OR \"US"])
        let bounded = await store.channels(providerID: provider, nameContainingAll: ["US:"], limit: 10_000)
        check(Set(found.map(\.name)) == ["US: ESPN FHD", "US: ESPN 4K", "US: ESPN", "US: ESPN 2 FHD", "US: ESPN Deportes"],
              "exact name tokens: ESPNews is not an ESPN match, the rest are candidates only")
        check(elapsed < 50, "the lookup is an indexed full-text query")
        let current = found.first { $0.name == "US: ESPN FHD" }!
        let variants = LiveTVQualityVariants.group(current: current, candidates: found)
        check(variants.map(\.label) == ["4K", "FHD", "Standard"], "the strict rule keeps only the versions")
        check(variants[2].channel.id.hasSuffix(":3") && versionArchive?.days == 2 && variants[0].channel.id.hasSuffix(":2")
              && noArchive == nil, "each version's archive is its own catalog row")
        check(otherProvider.isEmpty, "provider-scoped")
        check(punctuation.isEmpty, "punctuation alone matches nothing")
        check(quoted.isEmpty, "quotes and OR in a name are plain words: no injected query matches everything")
        check(bounded.count == 200, "results are bounded")
        let firstArchive = await store.page(providerID: provider, limit: 1, archiveOnly: true)
        let secondArchive = await store.page(providerID: provider, offset: 1, limit: 1, archiveOnly: true)
        let matches = await store.page(providerID: provider, query: "ESPN", archiveOnly: true)
        let otherArchive = await store.page(providerID: UUID(), archiveOnly: true)
        check(firstArchive.map(\.streamID) == [1] && secondArchive.map(\.streamID) == [3],
              "catch-up pages seek by filtered offset, not unfiltered provider ordinal")
        check(matches.map(\.streamID) == [1, 3] && otherArchive.isEmpty,
              "catch-up search excludes M3U and non-archive rows and stays provider-scoped")
        try await visibilityMatrix(store: store)
        _ = try await LiveTVChannelCatalogImporter.replace([channel(1, "US: ESPN FHD")], providerID: provider, in: store)
        let refreshed = await store.catchUpBadgeIDs(providerID: provider, channelIDs: checkedIDs)
        check(refreshed.isEmpty, "badges from an older catalog generation do not survive refresh")
    }

    private static func guideChannelGeometry() {
        let normalWidth = LiveTVGuideChannelGeometry.columnWidth(viewport: 430)
        let narrowWidth = LiveTVGuideChannelGeometry.columnWidth(viewport: 270)
        check(normalWidth == 133, "a 430pt phone reserves at least 297pt for the schedule")
        check(LiveTVGuideChannelGeometry.columnWidth(viewport: 384) == 119,
              "the recorded phone viewport reclaims about 42pt without changing font size")
        check(narrowWidth == 83, "a narrow split pane retains at least 69% for the schedule")
        check(LiveTVGuideChannelGeometry.columnWidth(viewport: 1024) == 168, "wide panes cap the pinned column")
        let short = LiveTVGuideChannelGeometry.rowHeight(nameHeight: 15, minimum: 54)
        let long = LiveTVGuideChannelGeometry.rowHeight(nameHeight: 74, minimum: 54)
        check(long > short && long > 74, "long or larger text grows the whole Guide row")
        check(LiveTVGuideChannelGeometry.revealOffset(for: 2, in: [short, long, short], contextRows: 0) { $0 }
              == short + long, "restoration uses exact preceding row heights")
        check(LiveTVGuideChannelGeometry.revealOffset(for: 2, in: [short, long, short], contextRows: 1) { $0 }
              == short, "watch handoff preserves the context row with unequal heights")
    }

    private static func liveEdgeRewind() {
        let now = utc(2026, 12, 14, 1, 25).addingTimeInterval(20)
        let channel = channel(32, "Cinema East")
        let support = LiveTVArchiveSupport.xtream(archive: 1, durationDays: 2)
        let current = program(now.addingTimeInterval(-1400), minutes: 60, "Feature")
        let previous = program(now.addingTimeInterval(-8600), minutes: 120, "Earlier feature")
        let entries = [listing(previous, archive: true), listing(current, archive: true)]
        func timeline(_ entries: [XtreamArchiveListing], zone: Bool = true,
                      support: LiveTVArchiveSupport? = support, at date: Date = now) -> LiveTVProgrammeTimeline {
            .make(guide: [previous, current], archive: entries, support: support, panelZoneKnown: zone, now: date)
        }
        func request(_ timeline: LiveTVProgrammeTimeline, _ listings: [XtreamArchiveListing], at date: Date = now)
            -> LiveTVArchiveRequest? {
            timeline.rewindFromLive(channel: channel, confirmedListings: listings, now: date,
                                    isPlaceholder: LiveTVEventChannel.isPlaceholderTitle)
        }
        let rewind = request(timeline(entries), entries)
        check(rewind?.kind == .startOver && rewind?.channelID == channel.id && rewind?.streamID == 32,
              "live rewind enters the same channel's provider archive")
        check(rewind?.requestStart == utc(2026, 12, 14, 1, 24), "live rewind addresses a prior provider minute")
        let boundary = current.start.addingTimeInterval(20)
        let across = request(timeline(entries, at: boundary), entries, at: boundary)
        check(across?.kind == .catchup && across?.programmeStart == previous.start,
              "crossing the programme boundary chooses a listed and eligible prior programme")
        check(request(timeline(entries, zone: false), entries) == nil,
              "unknown panel timezone cannot address the archive")
        check(request(timeline(entries, support: .init(source: .m3u, days: 2)), entries) == nil,
              "playlist archive that has no implemented route cannot be rewound")
        for flag in [false, nil] as [Bool?] {
            let unconfirmed = [listing(current, archive: flag)]
            check(request(timeline(unconfirmed), unconfirmed) == nil,
                  "negative or unknown live archive flag cannot imply rewind")
        }
        check(request(timeline(entries), []) == nil,
              "guide-only history is not proof of a live rewind route")
        let gap = current.start.addingTimeInterval(-11400)
        check(request(timeline(entries, at: gap), entries, at: gap) == nil,
              "a schedule gap isn't a seek target")
        let progress = LiveTVPlaybackPosition.live(programmeStart: current.start, programmeEnd: current.end, now: now)
        check(!progress.isSeekable && progress.progress > 0 && progress.behindLive == nil,
              "portrait live bar uses schedule elapsed time and is never a live seek control")
    }

    private static func deferredMinimize() {
        let origin = LiveTVWatchMinimizeRequest(epoch: 4, tune: 7, channelID: "movies")
        check(origin.action(current: origin, state: .connecting, supported: true, ready: true, engaged: false) == .wait,
              "a connecting stream never hands off an earlier surface")
        check(origin.action(current: origin, state: .playing, supported: true, ready: false, engaged: false) == .wait,
              "keeps playing inline until AVKit is ready")
        check(origin.action(current: origin, state: .playing, supported: true, ready: true, engaged: false) == .start,
              "starts PiP once the same tune is ready")
        check(origin.action(current: .init(epoch: 4, tune: 8, channelID: "movies"), state: .playing,
                            supported: true, ready: true, engaged: false) == .cancel,
              "a later tune of the same channel cannot consume stale PiP intent")
        check(origin.action(current: nil, state: .playing, supported: true, ready: true, engaged: false) == .cancel,
              "dismissal or rotation to another surface cancels PiP intent")
        check(origin.action(current: origin, state: .failed, supported: true, ready: false, engaged: false) == .cancel,
              "failure cancels instead of requesting another tab")
        check(origin.action(current: origin, state: .playing, supported: false, ready: false, engaged: false) == .cancel,
              "unsupported PiP doesn't dismiss or jump to stale results")
    }

    private static func guideTimeNavigation() {
        let zone = newYork.timeZone
        // 23:30 in New York, followed by an ordinary local midnight.
        let night = LiveTVGuideTimeline(now: utc(2026, 12, 3, 4, 30), timeZone: zone)
        let midnight = utc(2026, 12, 3, 5, 0)
        let boundary = night.x(for: midnight)
        check(night.day(atOffset: boundary - 1) != night.day(atOffset: boundary),
              "the visible date changes exactly at the local midnight")
        check(night.jumpDays.count == 2 && night.jumpDays[1].times.first == midnight,
              "offer both calendar days only within the loaded window")
        check(night.day(atOffset: night.width + 30) == night.jumpDays.last?.date,
              "overscroll cannot show a day beyond the loaded guide")
        check(night.jumpDays.flatMap(\.times).allSatisfy { $0 >= night.start && $0 < night.end },
              "a time jump never extends or reloads the guide window")

        let spring = LiveTVGuideTimeline(now: utc(2026, 3, 8, 6, 30), timeZone: zone)
        check(!spring.jumpDays.flatMap(\.times).contains { newYork.component(.hour, from: $0) == 2 },
              "do not offer the missing spring-forward hour")
        let fall = LiveTVGuideTimeline(now: utc(2026, 11, 1, 5, 0), timeZone: zone)
        let repeated = fall.jumpDays.flatMap(\.times).filter { newYork.component(.hour, from: $0) == 1 }
        check(repeated.count == 2 && repeated[1].timeIntervalSince(repeated[0]) == 3_600 &&
              zone.abbreviation(for: repeated[0]) != zone.abbreviation(for: repeated[1]),
              "fall-back hours have separate offsets and unambiguous timezone labels")
        let halfHour = TimeZone(secondsFromGMT: 19_800)!
        let india = LiveTVGuideTimeline(now: utc(2026, 12, 3, 18, 0), timeZone: halfHour)
        check(india.jumpDays.count == 2 && india.jumpDays[1].times.first == utc(2026, 12, 3, 18, 30),
              "midnight uses the guide timezone, including fractional UTC offsets")
    }

    private static func guideProgramDetails() {
        let start = utc(2026, 12, 3, 2, 0)
        var show = program(start, minutes: 60, "Late Night Movie")
        show.subtitle = " late  night  movie "
        show.summary = "\nOpening paragraph.\n\nSecond paragraph. "
        show.episode = "Feature "
        show.category = " feature"
        let copy = LiveTVGuideProgramCopy(show)
        check(copy.subtitle == nil && copy.summary == "Opening paragraph.\n\nSecond paragraph.",
              "strip duplicate title text but keep meaningful summary paragraphs")
        check(copy.tags == ["Feature"], "duplicate tags cannot produce repeated chips or identities")
        show.subtitle = "Director’s Cut"
        show.summary = "director’s  cut"
        let repeated = LiveTVGuideProgramCopy(show)
        check(repeated.subtitle == "Director’s Cut" && repeated.summary == nil,
              "prefer the distinct subtitle over a redundant description")
        show.summary = "\n   "
        check(LiveTVGuideProgramCopy(show).summary == nil, "missing provider text uses the honest fallback")

        let airing = LiveTVGuideAiringProgress(show, at: start.addingTimeInterval(1_830))
        check(airing?.fraction == 1_830.0 / 3_600 && airing?.remainingMinutes == 30,
              "the meter uses the scheduled interval and rounds up remaining minutes")
        check(LiveTVGuideAiringProgress(show, at: start)?.fraction == 0 &&
              LiveTVGuideAiringProgress(show, at: show.end) == nil &&
              LiveTVGuideAiringProgress(show, at: start.addingTimeInterval(-1)) == nil,
              "only the half-open airing interval shows progress")
        check(LiveTVGuideAiringProgress(program(start, minutes: 0, "Invalid"), at: start) == nil,
              "a zero-duration listing never gets a progress meter")
        check(LiveTVGuideAction(show, at: start) == .tune &&
              LiveTVGuideAction(show, at: show.end) == .showDetails,
              "default taps still tune current programs and show details for other slots")
    }

    private static func guideCategoryHideScope() {
        let other = UUID()
        let group = "News: Local"
        let row = channel(44, "Local News", category: group)
        let request = LiveTVGuideCategoryHideRequest(channel: row, selectedProviderID: provider)
        check(request?.category == group && request?.canApply(selectedProviderID: provider, visibleCategories: [group]) == true,
              "a Guide row requests its exact category on the same provider")
        check(request?.canApply(selectedProviderID: other, visibleCategories: [group]) == false &&
              LiveTVGuideCategoryHideRequest(channel: row, selectedProviderID: other) == nil,
              "a provider switch or stale row cannot hide a same-named category elsewhere")
        check(request?.canApply(selectedProviderID: provider, visibleCategories: []) == false,
              "repeat or stale confirmation cannot restore a hidden category")
        check(LiveTVGuideCategoryHideRequest(channel: channel(45, "Unknown Group", category: " "), selectedProviderID: provider) == nil,
              "there is no global hide request for an unnamed category")
    }

    private static func visibilityMatrix(store: LiveTVChannelCatalogStore) async throws {
        let scope = UUID()
        let other = UUID()
        let hiddenCategory = "Owner's Private"
        let hidden = Set([hiddenCategory])
        let replay = LiveTVArchiveSupport.xtream(archive: 1, durationDays: 2)
        let first = channel(1, "Common Feed", category: hiddenCategory, guide: "match", archive: replay, provider: scope)
        let second = channel(2, "Common Feed", category: "Visible", guide: "match", archive: replay, provider: scope)
        let third = channel(3, "Later Feed", category: hiddenCategory, provider: scope)
        let fourth = channel(4, "Later Feed", category: "Other", provider: scope)
        let otherProvider = channel(1, "Common Feed", category: hiddenCategory, guide: "match", archive: replay, provider: other)
        _ = try await LiveTVChannelCatalogImporter.replace([first, second, third, fourth], providerID: scope, in: store)
        _ = try await LiveTVChannelCatalogImporter.replace([otherProvider], providerID: other, in: store)
        try await store.replaceFavorites([first.id, second.id], providerID: scope)
        check(await store.page(providerID: scope, offset: 1, limit: 1, hiddenCategories: hidden).map(\.id) == [fourth.id],
              "All Channels offsets count visible rows, not provider ordinals")
        check(await store.count(providerID: scope, query: "", category: nil, favoritesOnly: false,
                                hiddenCategories: hidden) == 2, "hidden memberships are absent from counts")
        check(await store.page(providerID: scope, favoritesOnly: true, hiddenCategories: hidden).map(\.id) == [second.id],
              "hidden favorites do not display; the duplicate in a visible category survives")
        check(await store.channels(providerID: scope, ids: [first.id, second.id], hiddenCategories: hidden).map(\.id) == [second.id],
              "recent/history and direct discovery use visibility before display")
        let hiddenAnchor = await store.offset(providerID: scope, channelID: first.id, hiddenCategories: hidden)
        let visibleAnchor = await store.offset(providerID: scope, channelID: fourth.id, hiddenCategories: hidden)
        check(hiddenAnchor == nil && visibleAnchor == 1,
              "hidden anchors are rejected while visible anchors use the filtered ordinal")
        check(await store.searchCandidates(providerID: scope, query: "Common Feed", limit: 12,
                                           hiddenCategories: hidden)?.map(\.id) == [second.id],
              "prefilter candidates before FTS ranking")
        check(await store.programAssociations(providerID: scope, hiddenCategories: hidden).map(\.id) == [second.id, fourth.id],
              "programme search does not associate hidden channels")
        check(await store.channels(providerID: scope, guideKeys: ["match"], hiddenCategories: hidden).map(\.id) == [second.id],
              "Sports Hub's guide-based candidates cannot find a hidden alternate")
        check(await store.page(providerID: scope, archiveOnly: true, hiddenCategories: hidden).map(\.id) == [second.id],
              "Catch Up obeys the same visibility rule")
        check(await store.page(providerID: other).map(\.id) == [otherProvider.id],
              "a matching category name on another provider is independent")
        let restoredFavorites = await store.page(providerID: scope, favoritesOnly: true)
        let retainedHiddenRecord = await store.contains(providerID: scope, id: first.id)
        check(restoredFavorites.map(\.id) == [first.id, second.id] && retainedHiddenRecord,
              "unhide restores the original records and favorites")
        let input = "#EXTM3U\n#EXTINF:-1 tvg-id=\"common\" group-title=\"Hidden\",Common\nhttps://test.invalid/1\n#EXTINF:-1 tvg-id=\"common\" group-title=\"Visible\",Common\nhttps://test.invalid/1\n"
        let m3u = try LiveTVM3UParser.parse(data: Data(input.utf8), providerID: scope)
        check(m3u.map(\.category) == ["Hidden", "Visible"] && Set(m3u.map(\.id)).count == 2,
              "parser retains each provider-qualified duplicate membership")
    }

    // MARK: Stage 5 and wiring contracts

    private static func sourceContracts() throws {
        func source(_ path: String) throws -> String { try String(contentsOfFile: path, encoding: .utf8) }
        let selector = try source("iosApp/LiveTV/LiveTVQualitySelector.swift")
        let watch = try source("iosApp/LiveTV/LiveTVWatchView.swift")
        let player = try source("iosApp/LiveTV/LiveTVPlayerView.swift")
        let inlineChrome = try source("iosApp/LiveTV/LiveTVInlinePlayerChrome.swift")
        let service = try source("iosApp/LiveTV/LiveTVService.swift")
        let playback = try source("iosApp/LiveTV/Archive/LiveTVArchivePlayback.swift")
        let center = try source("iosApp/LiveTV/Archive/LiveTVArchiveCenter.swift")

        check(selector.contains(".popover(isPresented: $isPresented, attachmentAnchor: .rect(.bounds)")
              && selector.contains(".presentationCompactAdaptation(.popover)"),
              "quality opens a popover anchored to its control, kept a popover on iPhone")
        check(!selector.contains(".sheet(") && !selector.contains("fullScreenCover"), "never a sheet for quality")
        check(selector.contains("isPresented = false\n") && selector.contains("service.switchQuality(to: variant)"),
              "choosing a version dismisses the popover and switches")
        check(selector.contains(".disabled(unavailable != nil)"), "versions that cannot play the archive cannot be chosen")
        check(selector.contains("Color(white: 0.13)") && selector.contains("LiveTVAccent.primaryText"),
              "a compact dark surface with Kyro's accent checkmark")
        check(watch.contains("LiveTVQualityMenuButton(service: service, channel: channel,")
              && watch.contains("LiveTVBasicControlsButton(engine: aether) {"),
              "portrait: quality and the settings control are separate")
        check(player.contains("style: .fullScreen") && player.contains("onSwitched: { channel = $0 }")
              && !player.contains("qualityLabel: quality.badges"),
              "full screen: the same popover in the bottom row; settings no longer carry the quality label")
        check(watch.contains("LiveTVWatchNowPlayingRow") && watch.contains("LiveTVWatchProgrammesPane")
              && !watch.contains("LiveTVWatchDetailsView") && !watch.contains("private var tabBar"),
              "portrait: header, player, now-playing line and timeline; no Details tab")
        check(watch.contains("Button(\"Watch Live\")") && watch.contains("service.returnToLive()"),
              "a failed archive offers Watch Live on the watch screen")
        check(watch.contains("if let archive = playingArchive, session.state != .failed {")
              && watch.contains("LiveTVWatchArchiveChrome"), "skips and the scrubbable bar only while the archive plays")
        check(watch.contains("refusedID = service.playFromArchive(entry, on: channel) ? nil : entry.id"),
              "one tap plays the programme in place and a refusal is shown")
        check(service.contains("LiveTVArchiveContinuity.keepsArchive(presentedChannelID: channel.id"),
              "full screen and PiP restore keep the archive")
        check(playback.contains("case .current, .unavailableForArchive: return false")
              && playback.contains("request.retargeted(channelID: variant.channel.id"),
              "an archive switch keeps the programme or refuses; never silently live")
        check(center.contains("LiveTVArchiveListingStats.make(") && center.contains("archive_zone_mismatch")
              && center.contains("archive_first_frame"), "Stage 1 device diagnostics are recorded")
        check(!center.contains("absoluteString") && !playback.contains("absoluteString"), "no URLs in the journal")
        check(watch.contains("TimelineView(.periodic(from: .now, by: 1))") && watch.contains("LazyVStack"),
              "the list is lazy and only the playing row ticks every second")
        let minimize = watch.components(separatedBy: "private func minimize()").last?
            .components(separatedBy: "private func rewindRequest").first ?? ""
        check(watch.contains("liveTVWatchMinimize") && minimize.contains("pictureInPicture.toggle()")
              && !minimize.contains("select(.guide)"),
              "portrait minimize hands the same session to PiP without opening Guide")
        check(watch.contains("liveTVWatchStop") && watch.contains("Button(action: close)"),
              "portrait playback has a separate explicit Stop action")
        check(watch.contains("guard pictureInPicture.ownsEngagedSession(session)")
              && watch.contains("presentation.pictureInPictureStartedFromControl()"),
              "the existing PiP handoff closes the cover into browsing without stopping playback")
        check(player.contains("liveTVPlayerStop") && player.contains("session.stop(source: .viewer)"),
              "explicit Stop remains distinct from minimize")
        check(inlineChrome.contains(".padding(.top, 44)"),
              "inline status is placed above, not beneath, the centered transport")
        // Build 14: the late-landing and bound rules moved into `LiveTVSeekConfirmation`, which the
        // Build 14 host checks exercise directly; the adapter only feeds it.
        check(player.contains("LiveTVSeekConfirmation(requested: seconds, clamped: clamped)")
              && player.contains("confirmation.hasExpired(startedAt: startedAt, now: now)"),
              "seek confirmation accepts a late landing after a stall, then resolves unconfirmed within a bound")
    }
}
#endif
