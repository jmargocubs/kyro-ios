# 07 · Performance audit

**Outcome.** Kyro has good instrumentation but very little recorded device data. The few device
numbers that exist (Build 11, n = 1 to 3) say Live TV start and catch-up are close to what the
engine allows. The largest measurable waste found is in the package: each of the two app
extensions carries the app's full 39-language string tables, about 28 MB of the 115 MB
unpacked app. Everything else is a measurement gap, not a proven bottleneck.

Labels: **device** (iPhone 16 Plus journals recorded in earlier reports), **archive** (Build 14
release archive measured on the Mac), **host** (Mac M2 host checks, not phone numbers), **source**.
Host numbers are never presented as iPhone numbers.

## 1. What was measured

| Metric | Value | Label |
|---|---|---|
| IPA size | 50,060,146 bytes | archive |
| App unpacked | 115 MB; main executable 57 MB; `Assets.car` 7.3 MB; FFmpeg frameworks 11 MB | archive |
| Extensions | `SiloNotificationService` 14 MB, `SiloDownloadsActivity` 14 MB, `KyroWidgets` 0.3 MB; the two large ones have 0.1 to 0.2 MB executables and 39 `.lproj` folders each with the full app `Localizable.strings` (262 KB in English) | archive |
| AppleDouble (`._*`) files in the IPA | 614 | archive (`ipa-members.txt`) |
| Live TV fresh start, tap to motion | median 1,158 ms, p90 1,951 ms (n = 3) | device, Build 11 |
| Channel switch | 3,163 ms (n = 1) | device, Build 11 |
| Catch-up request to motion | 937 ms median (n = 2) | device, Build 11 |
| Return to Live | 1,038 / 2,402 ms (n = 2) | device, Build 11 |
| Kyro's own share of the Live TV critical path | 1 to 49 ms tap to load request; 20 to 135 ms dispatch | device, Build 11 |
| Live TV startup (older journal) | median 1.6 s, p90 4.0 s | device, Build 160 |
| Archive seek burst | 5 presses → 1 provider request; exact landing 2.10 s after the first press | fixture clock |
| Channel search keystroke | 44.7 ms over 10,001 candidates; cancelled read 10.5 ms | host |
| Rooms search fixture | 1.376 ms for 120 rows (mean of 100) | host |
| Letterboxd parse | 1,200-row roster in 37 ms | host |

No Build 12, 13 or 14 device timings are recorded in the repository. Owner feedback on Build 14
(startup speed acceptable, seeking nearly instant) is the current device evidence.

## 2. Existing instrumentation (keep and use)

- `KyroPerformanceDiagnostics` overlay (Live TV Settings › Diagnostics or `-kyroPerformanceOverlay`):
  per-section body counts and timings for Home, Guide, lists, Sports, shell, Podcasts checkpoints.
- Lifecycle journal lines: `startup_timing`, `load_timing` (first frame, motion, engine cold/warm),
  `livetv_pb` events, archive seek timings; `scripts/livetv-journal-benchmark.py` compares builds.
- `LaunchTimeline` and `MetricKitCapture` (inherited from Silo) for launch phases, hangs, CPU and
  memory reports.
- Home scroll counters (Build 131) and the Rooms performance host checks (16 pass).

## 3. Earlier optimizations: still effective?

| Optimization | Status |
|---|---|
| Guide residency queue, Observation isolation (Build 60/61) | In source; device effect last measured then |
| Lazy Sports rails and height probe on Home (Build 131) | In source; counters exist |
| Radio status observation isolation, Equatable More menu (Build 130) | In source |
| Sidebar performance and trace (Build 164) | In source (`KyroSwitchTrace`) |
| Rooms keeps Watch and Listen pages alive | In source; Rooms performance checks pass |
| Live TV search ranking cancellation | Host-verified 2026-12-08 |

None has been re-measured on device since Rooms became the official UI. Treat them as likely
effective, not proven.

## 4. Findings

| ID | Finding | Evidence | Impact |
|---|---|---|---|
| PF-01 | Extensions duplicate full localization tables (about 14 MB each) | archive | Larger download and install, slower extension install; no runtime cost |
| PF-02 | Device baseline is too thin (n = 1 to 3, Build 11) to set or check targets | `BUILD12-LIVETV-PERFORMANCE.md` | Cannot prove regressions or wins |
| PF-03 | No app-wide device numbers for Rooms: cold/warm launch, time to interactive Home, room switch, Search response | repository | Same |
| PF-04 | Podcast library persisted as one JSON blob on the main actor on each change (`KyroPodcastLibrary.persist`, `KyroPodcastLibrary.swift:798-808`); the overlay already measures `podcastCheckpointWrite` | source | Possible hitches on large libraries; unmeasured |
| PF-05 | Very large files slow incremental compiles and type-checking (`PlayerViewModel.swift` 13,349 lines, `ContentView.swift` 4,815, `DownloadManager.swift` 4,932) | source | Developer time on an 8 GB Mac; compile time not measured |
| PF-06 | Letterboxd refetches every feed on each cold launch | source | Network and time to content on that page |
| PF-07 | 614 `._` files in the IPA | archive | Tiny size; packaging hygiene |

Not found: duplicate network requests in Live TV archive or Sports paths (coalesced by design);
no `print` calls in Kyro code; image loading goes through one Nuke pipeline.

## 5. Optimization plan with measurable targets

Targets are for the owner's iPhone 16 Plus, Release build, Wi-Fi, measured from journals over at
least 10 samples, median and p90.

| Step | Target | How measured |
|---|---|---|
| 1. Baseline capture (no code) | Record cold launch, warm launch, time to Home content, room switch, Search first results, Live TV start, switch, catch-up seek, Return to Live | Journal export after a scripted 15-minute session by the owner |
| 2. Remove extension localization duplication | Each extension under 1 MB of strings; IPA at least 5 MB smaller | Archive inspection |
| 3. Strip `._` files at packaging | 0 in `ipa-members.txt` | Packaging check |
| 4. Live TV | Fresh start median ≤ 1.2 s, p90 ≤ 2.0 s; switch median ≤ 1.5 s; catch-up seek inside held data ≤ 300 ms; re-request ≤ 1.5 s | `startup_timing`, `load_timing`, seek lines |
| 5. Launch | Cold launch to interactive Home ≤ 1.5 s median | `LaunchTimeline` |
| 6. Room switch | No frame over 50 ms when switching kept-alive sections | Overlay counters, Instruments if approved |
| 7. Podcasts library write | ≤ 5 ms per checkpoint at the owner's library size, or move off the main actor | `podcastCheckpointWrite` |
| 8. Local DVR (if adopted) | Rewind inside window ≤ 300 ms; disk written per hour and battery drain per hour recorded | Benchmark plan (04 §5) |

Order: 1 first (it decides whether 4 to 7 need work); 2 and 3 are cheap and safe.
