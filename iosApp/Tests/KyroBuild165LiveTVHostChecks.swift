#if KYRO_LIVETV165_HOST_TESTS
import Foundation

/// Build 165 Live TV: catch-up capability (Stage 1), the overlay's programme line and the
/// programme timeline (Stages 2 and 3), archive requests, Start Over and Return to Live
/// (Stages 4 and 5). Runs the real parsers, the real SQLite channel catalog and the pure playback
/// rules on fixed clocks. No simulator, no network, no provider account.
@main @MainActor
enum KyroBuild165LiveTVHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() async throws {
        xtreamDecoding()
        panelClock()
        m3uAttributes()
        try await catalogStorage()
        urlConstruction()
        availabilityRules()
        requestMath()
        verificationState()
        try listingsAndTimeline()
        nowPlaying()
        try await stageChecks()
        print("Build 165 Live TV: \(count) checks passed.")
    }

    // MARK: Stage 1, capability

    private static func xtreamDecoding() {
        let json = Data("""
        [{"stream_id":1,"name":"A","tv_archive":1,"tv_archive_duration":7},
         {"stream_id":2,"name":"B","tv_archive":"1","tv_archive_duration":"3"},
         {"stream_id":3,"name":"C","tv_archive":0,"tv_archive_duration":7},
         {"stream_id":4,"name":"D"},
         {"stream_id":5,"name":"E","tv_archive":1,"tv_archive_duration":"0"},
         {"stream_id":6,"name":"F","tv_archive":1,"tv_archive_duration":365},
         {"stream_id":7,"name":"G","tv_archive":"x","tv_archive_duration":null}]
        """.utf8)
        let records = try! XtreamResponseParser.streams(from: json)
        check(records.count == 7, "every record still decodes with archive fields present, odd or missing")
        check(records[0].archiveSupport == LiveTVArchiveSupport(source: .xtream, days: 7), "numeric tv_archive")
        check(records[1].archiveSupport == LiveTVArchiveSupport(source: .xtream, days: 3), "string tv_archive")
        check(records[2].archiveSupport == nil, "tv_archive 0 is no archive")
        check(records[3].archiveSupport == nil, "missing tv_archive is no archive")
        check(records[4].archiveSupport == LiveTVArchiveSupport(source: .xtream, days: nil)
              && records[4].archiveSupport?.retention == nil, "archive with no retention is advertised but has no window")
        check(records[5].archiveSupport?.days == LiveTVArchiveSupport.maximumDays, "an absurd retention is capped")
        check(records[6].archiveSupport == nil, "an unreadable tv_archive is no archive")
    }

    private static func panelClock() {
        // 2026-12-02 18:44:00 UTC; New York is UTC-5 in December.
        let stamp = Int(utc(2026, 12, 2, 18, 44).timeIntervalSince1970)
        let account = Data("""
        {"user_info":{"auth":1,"status":"Active","allowed_output_formats":["ts"]},
         "server_info":{"timezone":"America/New_York","timestamp_now":"\(stamp)","time_now":"2026-12-02 13:44:00"}}
        """.utf8)
        let received = Date(timeIntervalSince1970: TimeInterval(stamp) - 3)
        let details = try! XtreamResponseParser.accountDetails(from: account, now: received)
        check(details.outputFormats == ["ts"], "the account check still returns output formats")
        check(details.panelClock.observedOffsetSeconds == -5 * 3600, "time_now vs timestamp_now gives UTC-5")
        check(details.panelClock.deviceSkewSeconds == 3, "panel clock skew against the phone")
        check(details.panelClock.isNamedZoneConsistent == true && details.panelClock.resolution == .namedZone,
              "a zone name that matches the observed offset is used (it knows DST)")
        check(try! XtreamResponseParser.account(from: account, now: received) == ["ts"], "the old entry point is unchanged")

        var wrong = details.panelClock
        wrong.timeZoneIdentifier = "Europe/London"
        check(wrong.isNamedZoneConsistent == false && wrong.resolution == .observedOffset
              && wrong.resolvedTimeZone?.secondsFromGMT(for: .now) == -5 * 3600,
              "a zone name contradicted by the panel's own clock falls back to the observed offset")
        var nameOnly = LiveTVPanelClock(timeZoneIdentifier: "Europe/Berlin")
        check(nameOnly.resolution == .namedZone, "a valid zone name alone is used")
        nameOnly.timeZoneIdentifier = "Mars/Olympus"
        check(nameOnly.resolution == .unknown && nameOnly.resolvedTimeZone == nil, "an unknown name with no clock is unknown")

        let bare = Data(#"{"user_info":{"auth":1,"status":"Active"}}"#.utf8)
        check(try! XtreamResponseParser.accountDetails(from: bare).panelClock.resolution == .unknown,
              "no server_info: catch-up cannot be addressed")
        let junk = Data(#"{"user_info":{"auth":1,"status":"Active"},"server_info":{"timezone":5,"timestamp_now":"soon"}}"#.utf8)
        check(try! XtreamResponseParser.accountDetails(from: junk).panelClock == LiveTVPanelClock(),
              "malformed server_info never fails the account check")
        check(LiveTVPanelClock.parsePanelLocal("2026-02-30 10:00:00") == nil, "an impossible local date is rejected")
    }

    private static func m3uAttributes() {
        let provider = UUID()
        let playlist = """
        #EXTM3U catchup="shift" catchup-days="5" x-tvg-url="http://guide.example/epg.xml"
        #EXTINF:-1 tvg-id="one" group-title="News",One
        http://iptv.example/1.ts
        #EXTINF:-1 tvg-id="two" catchup="default" catchup-days="2" catchup-source="http://iptv.example/2.ts?utc={utc}&lutc={lutc}" group-title="News",Two
        http://iptv.example/2.ts
        #EXTINF:-1 tvg-id="three" catchup="disabled" group-title="News",Three
        http://iptv.example/3.ts
        """
        let channels = try! LiveTVM3UParser.parse(data: Data(playlist.utf8), providerID: provider)
        check(channels.count == 3, "M3U channels still parse")
        check(channels[0].archive == LiveTVArchiveSupport(source: .m3u, days: 5, m3uMode: "shift"),
              "the #EXTM3U header supplies playlist-wide catch-up defaults")
        check(channels[1].archive?.days == 2 && channels[1].archive?.m3uMode == "default"
              && channels[1].archive?.m3uTemplate?.contains("{utc}") == true, "entry attributes win over the header")
        check(channels[2].archive == nil, "catchup=\"disabled\" turns the header's default off")
        check(channels[1].archive?.isPlaybackImplemented == false, "M3U catch-up stays advertised-only in Build 165")
        let plain = try! LiveTVM3UParser.parse(data: Data("#EXTM3U\n#EXTINF:-1 tvg-rec=\"3\",Rec\nhttp://a.example/x.ts\n#EXTINF:-1,None\nhttp://a.example/y.ts\n".utf8), providerID: provider)
        check(plain[0].archive?.days == 3 && plain[0].archive?.m3uMode == nil, "tvg-rec alone is a retention")
        check(plain[1].archive == nil, "a plain entry has no archive")
    }

    private static func catalogStorage() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kyro165-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LiveTVChannelCatalogStore(directory: directory)
        let provider = UUID()
        func channel(_ n: Int, archive: LiveTVArchiveSupport?) -> LiveTVChannel {
            LiveTVChannel(id: "\(provider.uuidString):c\(n)", guideID: "g\(n)", name: "Channel \(n)",
                          streamURL: URL(string: "http://iptv.example/live/u/p/\(n).ts")!, logoURL: nil,
                          category: "News", streamID: n, archive: archive)
        }
        let first = (0..<3000).map { n in
            channel(n, archive: n % 3 == 0 ? .xtream(archive: 1, durationDays: n % 2 == 0 ? 7 : 3) : nil)
        }
        let generation = try await LiveTVChannelCatalogImporter.replace(first, providerID: provider, in: store)
        check(generation == 3000, "3,000 channels import with archive rows in the same batches")
        check(await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):c0")
              == LiveTVArchiveSupport(source: .xtream, days: 7), "an archived channel reads back its retention")
        check(await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):c1") == nil,
              "an unarchived channel has no row")
        check(await store.archiveSupport(providerID: UUID(), channelID: "\(provider.uuidString):c0") == nil,
              "another provider cannot read this provider's archive")
        let summary = await store.archiveSummary(providerID: provider)
        check(summary.channelCount == 1000 && summary.xtreamCount == 1000 && summary.byDays[7] == 500
              && summary.byDays[3] == 500, "the summary groups 1,000 archived channels by retention")
        let started = Date()
        for n in stride(from: 0, to: 3000, by: 7) {
            _ = await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):c\(n)")
        }
        let perLookup = Date().timeIntervalSince(started) / Double(3000 / 7 + 1) * 1000
        print(String(format: "  archive lookup: %.3f ms per channel (indexed)", perLookup))
        check(perLookup < 5, "an archive lookup is a primary-key read")

        // A refresh in which the provider dropped the archive replaces the rows atomically and
        // prunes the old generation's.
        let second = (0..<3000).map { channel($0, archive: $0 == 1 ? .xtream(archive: 1, durationDays: 1) : nil) }
        _ = try await LiveTVChannelCatalogImporter.replace(second, providerID: provider, in: store)
        check(await store.archiveSupport(providerID: provider, channelID: "\(provider.uuidString):c0") == nil,
              "a channel that lost its archive loses it after refresh")
        check(await store.archiveSummary(providerID: provider).channelCount == 1, "only the new generation counts")
        try await store.pruneOrphans()
        check(await store.archiveSummary(providerID: provider).channelCount == 1, "pruning keeps the active rows")
        try await store.remove(providerID: provider)
        check(await store.archiveSummary(providerID: provider).channelCount == 0, "removing the provider removes its archive rows")

        await store.close()
        let importer = try String(contentsOfFile: "iosApp/LiveTV/LiveTVChannelCatalogImporter.swift", encoding: .utf8)
        check(importer.contains("archive: record.archiveSupport"), "the streaming Xtream importer stores tv_archive")
    }

    // MARK: Stage 4, archive addressing

    private static func urlConstruction() {
        let start = utc(2026, 7, 4, 17, 0)   // 13:00 in New York (EDT, UTC-4)
        let request = LiveTVArchiveRequest(kind: .catchup, channelID: "p:1", streamID: 4321, programmeID: "g:1",
                                           programmeTitle: "Show", programmeStart: start,
                                           programmeEnd: start.addingTimeInterval(3600))
        let newYork = TimeZone(identifier: "America/New_York")!
        let path = try! XtreamArchiveURLBuilder.url(server: "http://panel.example:8080/", username: "us er",
                                                   password: "p&ss/w", request: request, zone: newYork, format: .path)
        check(path.absoluteString == "http://panel.example:8080/timeshift/us%20er/p%26ss%2Fw/60/2026-07-04:13-00/4321.ts",
              "path form: credentials escaped, 60 minutes, start in the panel's daylight time")
        let php = try! XtreamArchiveURLBuilder.url(server: "https://panel.example/base", username: "u", password: "p",
                                                  request: request, zone: newYork, format: .php)
        check(php.absoluteString == "https://panel.example/base/streaming/timeshift.php?username=u&password=p&stream=4321&start=2026-07-04:13-00&duration=60",
              "php form keeps the base path and the literal start")
        let winter = LiveTVArchiveRequest(kind: .catchup, channelID: "p:1", streamID: 1, programmeID: "g:2",
                                          programmeTitle: "Show", programmeStart: utc(2026, 12, 2, 18, 0),
                                          programmeEnd: utc(2026, 12, 2, 18, 30))
        check(XtreamArchiveURLBuilder.startText(winter.requestStart, in: newYork) == "2026-12-02:13-00",
              "the same zone in winter is UTC-5")
        // The night clocks go back: 05:30 UTC is 01:30 EDT and 06:30 UTC is 01:30 EST.
        check(XtreamArchiveURLBuilder.startText(utc(2026, 11, 1, 5, 30), in: newYork) == "2026-11-01:01-30"
              && XtreamArchiveURLBuilder.startText(utc(2026, 11, 1, 6, 30), in: newYork) == "2026-11-01:01-30",
              "both 01:30s on the fall-back night map to the panel's wall clock")
        check(XtreamArchiveURLBuilder.startText(utc(2026, 12, 2, 23, 30), in: TimeZone(secondsFromGMT: 3600)!)
              == "2026-12-03:00-30", "a positive offset rolls the date forward")
        let odd = LiveTVArchiveRequest(kind: .catchup, channelID: "p:1", streamID: 1, programmeID: "g:3",
                                       programmeTitle: "S", programmeStart: utc(2026, 12, 2, 18, 0).addingTimeInterval(45),
                                       programmeEnd: utc(2026, 12, 2, 18, 30).addingTimeInterval(10))
        check(odd.requestStart == utc(2026, 12, 2, 18, 0) && odd.durationMinutes == 31,
              "a start with seconds floors to the minute and the duration still covers the end")
        check((try? XtreamArchiveURLBuilder.url(server: "ftp://x", username: "u", password: "p", request: request,
                                                zone: newYork, format: .path)) == nil, "only http(s) panels")
    }

    private static func availabilityRules() {
        let now = utc(2026, 12, 2, 18, 44)
        let week = LiveTVArchiveSupport(source: .xtream, days: 7)
        func eval(_ start: Date, _ end: Date, support: LiveTVArchiveSupport? = week, zone: Bool = true,
                  flag: Bool? = nil) -> LiveTVCatchupAvailability {
            .evaluate(start: start, end: end, now: now, support: support, panelZoneKnown: zone, hasArchive: flag)
        }
        let hourAgo = now.addingTimeInterval(-3600)
        check(eval(hourAgo.addingTimeInterval(-1800), hourAgo) == .playable, "a finished programme inside the window plays")
        check(eval(utc(2026, 12, 2, 18, 0), utc(2026, 12, 2, 19, 0)) == .playable, "the current programme can start over")
        check(eval(now.addingTimeInterval(-30), now.addingTimeInterval(1800)) == .notStarted,
              "a programme that started seconds ago has nothing archived yet")
        check(eval(now.addingTimeInterval(600), now.addingTimeInterval(1200)) == .notStarted, "the future never plays")
        check(eval(hourAgo, now, support: nil) == .noArchive, "a channel without an archive")
        check(eval(now.addingTimeInterval(-7 * 86400 + 600), now.addingTimeInterval(-7 * 86400 + 4200)) == .outsideRetention,
              "the oldest 15 minutes of the window are not offered (they may already be rotating out)")
        check(eval(now.addingTimeInterval(-6 * 86400), now.addingTimeInterval(-6 * 86400 + 3600)) == .playable,
              "six days back on a seven-day archive")
        check(eval(hourAgo, now, zone: false) == .providerTimeUnknown, "no panel zone, no catch-up")
        check(eval(hourAgo, now, flag: false) == .providerSaysUnavailable, "the panel's has_archive=0 wins")
        check(eval(hourAgo, now, support: LiveTVArchiveSupport(source: .m3u, days: 3, m3uMode: "default"))
              == .notSupportedForSource, "M3U catch-up is advertised, not offered")
        check(eval(hourAgo, now, support: LiveTVArchiveSupport(source: .xtream, days: nil)) == .outsideRetention,
              "an archive without a stated retention offers nothing")
        check(LiveTVCatchupAvailability.playable.reason == nil && LiveTVCatchupAvailability.noArchive.reason != nil,
              "every unavailable reason has wording")
    }

    private static func requestMath() {
        let start = utc(2026, 12, 2, 18, 0)
        let request = LiveTVArchiveRequest(kind: .startOver, channelID: "p:1", streamID: 9, programmeID: "g:1",
                                           programmeTitle: "S", programmeStart: start,
                                           programmeEnd: start.addingTimeInterval(3600))
        check(request.durationMinutes == 60 && request.startOffset == 0, "Start Over requests the whole programme")
        let shifted = request.shifted(toProgrammeOffset: 1_234)
        check(shifted.startOffset == 1_200 && shifted.requestStart == start.addingTimeInterval(1_200)
              && shifted.durationMinutes == 40, "a shifted request starts on the minute and ends with the programme")
        check(shifted.programmeOffset(enginePosition: 34) == 1_234, "engine time maps back to programme time")
        check(shifted.enginePosition(forProgrammeOffset: 1_300) == 100
              && shifted.enginePosition(forProgrammeOffset: 600) == nil,
              "a target before the request's start needs a new request")
        check(request.shifted(toProgrammeOffset: 99_999).startOffset == 3_540, "a shift is clamped inside the programme")
        check(request.shifted(toProgrammeOffset: -50).startOffset == 0, "never before the programme")
    }

    private static func verificationState() {
        var record = LiveTVArchiveVerification()
        let t0 = utc(2026, 12, 2, 18, 0)
        check(record.nextFormat == .path && !record.isVerified, "path form first; nothing verified yet")
        record.recordFailure(.path, at: t0)
        check(record.nextFormat == .php && !record.isVerified, "one fallback to the php form")
        record.recordFailure(.php, at: t0)
        check(record.nextFormat == nil, "both failed: no more requests (no probe loop)")
        record.expireFailures(now: t0.addingTimeInterval(10 * 60))
        check(record.nextFormat == nil, "failures hold for 30 minutes")
        record.expireFailures(now: t0.addingTimeInterval(31 * 60))
        check(record.nextFormat == .path, "then one more round is allowed")
        record.recordSuccess(.php, at: t0.addingTimeInterval(32 * 60))
        check(record.isVerified && record.nextFormat == .php && record.successCount == 1,
              "the format that played is remembered and used first")
        let encoded = try! JSONEncoder().encode(record)
        let text = String(decoding: encoded, as: UTF8.self)
        check(!text.contains("http") && !text.contains("user"), "verification stores no URL or account")
    }

    // MARK: Stages 2 and 3, programme data

    private static func listingsAndTimeline() throws {
        let now = utc(2026, 12, 2, 18, 44)
        func entry(_ start: Date, minutes: Int, title: String, archive: Int?, local: String? = nil) -> String {
            let b64 = Data(title.utf8).base64EncodedString()
            let flag = archive.map { ",\"has_archive\":\($0)" } ?? ""
            let localStart = local.map { ",\"start\":\"\($0)\"" } ?? ""
            return "{\"title\":\"\(b64)\",\"start_timestamp\":\"\(Int(start.timeIntervalSince1970))\",\"stop_timestamp\":\"\(Int(start.timeIntervalSince1970) + minutes * 60)\"\(flag)\(localStart)}"
        }
        let data = Data("""
        {"epg_listings":[
        \(entry(utc(2026, 12, 2, 11, 0), minutes: 120, title: "Get Up", archive: 1, local: "2026-12-02 06:00:00")),
        \(entry(utc(2026, 12, 2, 14, 0), minutes: 120, title: "First Take", archive: 1, local: "2026-12-02 09:00:00")),
        \(entry(utc(2026, 12, 2, 16, 0), minutes: 120, title: "McAfee", archive: 0, local: "2026-12-02 11:00:00")),
        \(entry(utc(2026, 12, 2, 18, 0), minutes: 60, title: "Big Day", archive: 1, local: "2026-12-02 13:00:00")),
        \(entry(utc(2026, 12, 2, 19, 0), minutes: 60, title: "NBA Today", archive: nil))
        ]}
        """.utf8)
        let listings = try XtreamArchiveListings.parse(data, guideID: "espn", now: now)
        check(listings.count == 5 && listings[0].program.title == "Get Up", "base64 titles decode in airing order")
        check(listings[2].hasArchive == false && listings[4].hasArchive == nil, "has_archive is kept, absent stays unknown")
        check(XtreamArchiveListings.consensusOffset(listings) == -5 * 3600, "the listings' local times confirm UTC-5")
        check(try XtreamArchiveListings.parse(Data("[]".utf8), guideID: "x", now: now).isEmpty, "an empty table")
        check((try? XtreamArchiveListings.parse(Data("nope".utf8), guideID: "x", now: now)) == nil, "malformed is an error")

        // The guide has a description for Big Day and one listing the panel does not.
        var described = EPGProgram(channelID: "espn", start: utc(2026, 12, 2, 18, 0), end: utc(2026, 12, 2, 19, 0), title: "Big Day")
        described.summary = "Peter Schrager talks football."
        let guideOnly = EPGProgram(channelID: "espn", start: utc(2026, 12, 2, 20, 0), end: utc(2026, 12, 2, 21, 0), title: "SportsCenter")
        let overlapping = EPGProgram(channelID: "espn", start: utc(2026, 12, 2, 18, 30), end: utc(2026, 12, 2, 19, 30), title: "Overlap")
        let week = LiveTVArchiveSupport(source: .xtream, days: 7)
        let timeline = LiveTVProgrammeTimeline.make(guide: [described, guideOnly, overlapping], archive: listings,
                                                    support: week, panelZoneKnown: true, now: now)
        check(timeline.entries.map(\.title) == ["Get Up", "First Take", "McAfee", "Big Day", "NBA Today", "SportsCenter"],
              "guide and archive merge by start; an overlapping listing is dropped, not shown out of order")
        check(timeline.current?.title == "Big Day" && timeline.current?.summary == "Peter Schrager talks football.",
              "the current entry keeps the guide's description")
        check(timeline.current?.availability == .playable, "Start Over is offered on the current programme")
        check(timeline.entries[0].isPlayable && timeline.entries[1].isPlayable, "archived past programmes play")
        check(timeline.entries[2].availability == .providerSaysUnavailable, "has_archive=0 is shown as unavailable")
        check(timeline.next?.title == "NBA Today" && timeline.next?.availability == .notStarted, "the next programme is upcoming")

        let noArchive = LiveTVProgrammeTimeline.make(guide: [described, guideOnly], archive: [], support: nil,
                                                     panelZoneKnown: false, now: now)
        check(noArchive.entries.allSatisfy { !$0.isPlayable }, "a live-only channel offers no catch-up anywhere")
        let empty = LiveTVProgrammeTimeline.make(guide: [], archive: [], support: week, panelZoneKnown: true, now: now)
        check(!empty.hasCurrent && empty.entries.isEmpty, "missing guide: nothing is invented")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let yesterday = EPGProgram(channelID: "espn", start: utc(2026, 12, 1, 23, 0), end: utc(2026, 12, 2, 0, 0), title: "Late")
        let days = LiveTVProgrammeTimeline.make(guide: [yesterday, described], archive: [], support: week,
                                                panelZoneKnown: true, now: now).days(calendar: calendar, now: now)
        check(days.map(\.title) == ["Today", "Yesterday"], "day tabs: newest first in the viewer's calendar")

        // A long archive stays bounded around now.
        let many = (0..<400).map { n in
            EPGProgram(channelID: "x", start: now.addingTimeInterval(TimeInterval(-n) * 1800),
                       end: now.addingTimeInterval(TimeInterval(-n) * 1800 + 1800), title: "P\(n)")
        }
        let bounded = LiveTVProgrammeTimeline.make(guide: many, archive: [], support: week, panelZoneKnown: true, now: now)
        check(bounded.entries.count <= LiveTVProgrammeTimeline.maximumEntries && bounded.hasCurrent,
              "the timeline is bounded and still holds the current programme")
    }

    private static func nowPlaying() {
        let start = utc(2026, 12, 2, 18, 0)
        let programs = [
            EPGProgram(channelID: "espn", start: start, end: start.addingTimeInterval(3600), title: "Big Day"),
            EPGProgram(channelID: "espn", start: start.addingTimeInterval(3600), end: start.addingTimeInterval(7200), title: "NBA Today"),
            EPGProgram(channelID: "espn", start: start.addingTimeInterval(7200), end: start.addingTimeInterval(9000), title: "No EVENT Today"),
        ]
        let none = LiveTVProgramPair(current: nil, next: nil)
        let at = start.addingTimeInterval(2704)
        let info = LiveTVNowPlayingInfo.make(programs: programs, fallback: none, now: at)
        check(info?.title == "Big Day" && info?.nextTitle == "NBA Today", "current and up next")
        check(LiveTVNowPlayingInfo.clock(info?.elapsed ?? 0) == "45:04"
              && LiveTVNowPlayingInfo.clock(info?.duration ?? 0) == "1:00:00", "elapsed / total like the reference")
        check(abs((info?.progress ?? 0) - 2704.0 / 3600) < 0.0001, "progress is the elapsed share")
        let rolled = LiveTVNowPlayingInfo.make(programs: programs, fallback: none, now: start.addingTimeInterval(3600))
        check(rolled?.title == "NBA Today" && rolled?.elapsed == 0, "at the boundary the next programme takes over")
        let placeholder = { (title: String) in title.lowercased().contains("no event") }
        check(LiveTVNowPlayingInfo.make(programs: programs, fallback: none, now: start.addingTimeInterval(7300),
                                        isPlaceholder: placeholder) == nil, "a placeholder listing is not a programme")
        check(LiveTVNowPlayingInfo.make(programs: programs, fallback: none, now: start.addingTimeInterval(4000),
                                        isPlaceholder: placeholder)?.nextTitle == nil, "nor is it shown as up next")
        check(LiveTVNowPlayingInfo.make(programs: [], fallback: none, now: at) == nil, "missing guide: no programme line")
        let stale = LiveTVNowPlayingInfo.make(programs: programs, fallback: none, now: start.addingTimeInterval(20_000))
        check(stale == nil, "a guide that ended does not keep showing its last programme")
        let fallback = LiveTVProgramPair(current: LiveTVProgram(id: "f", channelID: "espn", title: "Short EPG",
                                                                 startsAt: start, endsAt: start.addingTimeInterval(1800)),
                                         next: nil)
        check(LiveTVNowPlayingInfo.make(programs: [], fallback: fallback, now: start.addingTimeInterval(60))?.title == "Short EPG",
              "the short guide fills in when the full guide has nothing")
    }

    static func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// Later stages append their checks here.
    private static func stageChecks() async throws {
        try overlayPolicy()
        try programmePanel()
        try sportsPlayer()
    }

    // MARK: Stage 3, programme panel

    private static func programmePanel() throws {
        // A catch-up channel: today's finished programme is playable, one past retention is not,
        // the one on now offers Start Over, upcoming never plays.
        let now = utc(2026, 12, 2, 18, 45)
        let support = LiveTVArchiveSupport.xtream(archive: 1, durationDays: 2)!
        func program(_ id: String, _ start: Date, minutes: Double) -> EPGProgram {
            EPGProgram(channelID: "espn", start: start, end: start.addingTimeInterval(minutes * 60), title: id)
        }
        let guide = [program("old", utc(2026, 11, 29, 18, 0), minutes: 60),
                     program("earlier", utc(2026, 12, 2, 17, 0), minutes: 60),
                     program("now", utc(2026, 12, 2, 18, 0), minutes: 60),
                     program("next", utc(2026, 12, 2, 19, 0), minutes: 60)]
        let timeline = LiveTVProgrammeTimeline.make(guide: guide, archive: [], support: support,
                                                    panelZoneKnown: true, now: now)
        let byID = Dictionary(uniqueKeysWithValues: timeline.entries.map { ($0.title, $0) })
        check(byID["earlier"]?.isPlayable == true && byID["earlier"]?.phase == .past, "a finished programme in retention plays")
        check(byID["now"]?.phase == .current && byID["now"]?.isPlayable == true, "the programme on now offers Start Over")
        check(byID["next"]?.isPlayable == false, "upcoming programmes never play")
        check(byID["old"].map { !$0.isPlayable && $0.availability.reason != nil } ?? true,
              "a programme past retention is shown with its reason, not a play control")
        let unknownZone = LiveTVProgrammeTimeline.make(guide: guide, archive: [], support: support,
                                                       panelZoneKnown: false, now: now)
        check(unknownZone.entries.allSatisfy { !$0.isPlayable }, "without the panel's clock nothing is offered")
        let m3u = LiveTVProgrammeTimeline.make(guide: guide, archive: [], support: .m3u(attributes: ["catchup": "default", "catchup-days": "3"], header: [:]),
                                               panelZoneKnown: true, now: now)
        check(m3u.entries.allSatisfy { !$0.isPlayable }, "M3U catch-up is described, not played")
        let days = timeline.days(now: now)
        check(days.first?.title == "Today" && days.contains { $0.title == "Yesterday" } == false,
              "day tabs are newest first and only for days with listings")

        let strip = try String(contentsOfFile: "iosApp/LiveTV/LiveTVProgrammePanel.swift", encoding: .utf8)
        let watch = try String(contentsOfFile: "iosApp/LiveTV/LiveTVWatchView.swift", encoding: .utf8)
        let player = try String(contentsOfFile: "iosApp/LiveTV/LiveTVPlayerView.swift", encoding: .utf8)
        check(strip.contains(".disabled(!entry.isPlayable)"), "unplayable cards are not buttons")
        // Build 166 moved the portrait timeline into LiveTVWatchProgrammesPane; same contracts.
        check(watch.contains("} else if isCurrent, entry.isPlayable {"), "Start Over appears only where it can play")
        check(watch.contains("!support.isPlaybackImplemented {"), "an M3U archive is named, not offered")
        check(player.contains("if !isShowingPanel {") && player.contains("LiveTVProgrammeStrip("),
              "the strip replaces the overlay over the playing picture; the player is not dismissed")
        check(player.contains("private var programmePanelAvailable: Bool { service != nil }"),
              "Live TV gets the programme strip and Sports the game panel (the layout picks which)")
    }

    // MARK: Stage 7, Sports player

    private static func sportsPlayer() throws {
        let player = try String(contentsOfFile: "iosApp/LiveTV/LiveTVPlayerView.swift", encoding: .utf8)
        let coordinator = try String(contentsOfFile: "iosApp/Kyro/Sports/Playback/KyroSportsPlaybackCoordinator.swift", encoding: .utf8)
        let hub = try String(contentsOfFile: "iosApp/Kyro/Sports/KyroSportsHubView.swift", encoding: .utf8)
        let scoreboard = try String(contentsOfFile: "iosApp/Kyro/Sports/Playback/KyroSportsPlayerScoreboard.swift", encoding: .utf8)
        check(coordinator.contains("guard let game, game.id == context?.game.id, game != latestGame else { return }"),
              "only the playing event's changed copy updates the player")
        check(hub.contains(".onChange(of: selectedWatchingGame, initial: true) { _, game in playback.noteLatestGame(game) }"),
              "the score comes from the hub's existing refresh")
        check(!scoreboard.contains("Timer") && !scoreboard.contains(".task") && !scoreboard.contains("URLSession"),
              "the scoreboard and game panel start no polling")
        check(scoreboard.contains("game.hasScore && !game.isTennis"), "no score is drawn for tennis or a game without one")
        check(player.contains("hasOtherStreams: sportsPlayback != nil") && player.contains("onOtherStreams: { isShowingOtherStreams = true }"),
              "the game panel opens the same Other Streams sheet, keeping stream matching")
        let sports = LiveTVPlayerChromeLayout(context: .sports(streamCount: 1), state: .playing, canStepChannels: true,
                                              supportsPictureInPicture: false, showsRotate: false, offersPanel: true)
        check(sports.leadingActions == [.game] && !sports.bottomActions.contains(.otherStreams),
              "a single-stream event offers the Game panel without Other Streams")
    }

    // MARK: Stage 2, overlay

    private static func overlayPolicy() throws {
        func layout(_ mode: LiveTVPlaybackPosition.Mode, context: LiveTVPlayerChromeLayout.Context = .liveTV,
                    state: LiveTVPlaybackState = .playing, panel: Bool = true) -> LiveTVPlayerChromeLayout {
            LiveTVPlayerChromeLayout(context: context, state: state, canStepChannels: true,
                                     supportsPictureInPicture: true, showsRotate: true,
                                     playback: mode, offersPanel: panel)
        }
        let live = layout(.live)
        check(!live.showsSeek && !live.showsSkip && !live.showsReturnToLive && live.centre == .channelStep,
              "live-only: no seek, no skips, no Return to Live; the channel step sits around Pause")
        for mode in [LiveTVPlaybackPosition.Mode.catchup, .startOver] {
            let archive = layout(mode)
            check(archive.showsSeek && archive.showsSkip && archive.showsReturnToLive && archive.centre == .skip
                  && !archive.showsChannelStep, "archive (\(mode)): seek, 10 s skips and Return to Live replace the channel step")
        }
        check(layout(.catchup, state: .connecting).centre == .channelStep || layout(.catchup, state: .connecting).centre == .transportOnly,
              "no skips while the archive is still connecting (nothing to skip)")
        check(!layout(.catchup, state: .connecting).showsSkip, "skips need a transport")
        check(live.leadingActions == [.programmes] && layout(.live, panel: false).leadingActions.isEmpty,
              "Programmes is offered only where the player has a panel")
        let sports = layout(.live, context: .sports(streamCount: 3))
        check(sports.leadingActions == [.game] && sports.centre == .transportOnly && sports.bottomActions.first == .otherStreams,
              "Sports: the Game panel, no channel step, Other Streams kept")
        check(LiveTVTransportControl.pause.accessibilityLabel(seekable: false) == "Pause live stream"
              && LiveTVTransportControl.pause.accessibilityLabel(seekable: true) == "Pause",
              "archive playback is not described as a live stream")

        // The live bar shows the broadcast's progress and never offers a position to move to.
        let start = utc(2026, 12, 2, 18, 0)
        let bar = LiveTVPlaybackPosition.live(programmeStart: start, programmeEnd: start.addingTimeInterval(3600),
                                              now: start.addingTimeInterval(2704))
        check(!bar.isSeekable && abs(bar.progress - 2704.0 / 3600) < 0.0001 && bar.reachableOffset == bar.programmeOffset,
              "the live bar is progress, not a seek position")
        check(LiveTVNowPlayingInfo.clock(2704) == "45:04" && LiveTVNowPlayingInfo.clock(3600) == "1:00:00",
              "elapsed / total reads as in the reference")

        // Source contracts for the wiring a host check cannot render.
        let player = try String(contentsOfFile: "iosApp/LiveTV/LiveTVPlayerView.swift", encoding: .utf8)
        let chrome = try String(contentsOfFile: "iosApp/LiveTV/LiveTVFullScreenChrome.swift", encoding: .utf8)
        check(player.contains("TimelineView(.animation(minimumInterval: 1, paused: !controls.isVisible))"),
              "the programme block ticks once a second and stops while the controls are hidden")
        check(player.contains("onScrub: layout.showsSeek && service != nil ?"),
              "the bar is scrubbable only where the layout allows seeking")
        check(chrome.contains("including: isScrubbable ? .all : .subviews"),
              "the live bar's drag gesture is masked off")
        check(player.contains("isPlaceholder: LiveTVEventChannel.isPlaceholderTitle")
              && player.contains("service.isGuideStale ? LiveTVProgramPair(current: nil, next: nil)"),
              "placeholder and stale listings are not shown as programmes")
        check(player.contains("liveTVPlayerArchiveWatchLive"), "a failed archive offers Watch Live")
    }
}
#endif
