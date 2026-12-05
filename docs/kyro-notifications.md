# Kyro X notifications (Build 151)

Settings › Notifications holds every Kyro alert choice. Podcast Settings › Notifications shows the same Podcasts section, so each choice is stored once.

## Delivery methods

| Alert | Delivery | Works while Kyro is suspended? |
|---|---|---|
| Program reminders (TV Guide) | Local notification scheduled on the iPhone | Yes |
| Sports game reminders and scheduled start | Local notification scheduled from cached ESPN schedules | Yes. Schedule changes are picked up at the next refresh |
| Listening reminders (Radio) | Repeating local notification at a wall-clock time | Yes |
| Game started, final scores | Found during a Kyro refresh | Only when iOS grants background refresh time. Not real time |
| New episodes of followed series | Found during a Kyro refresh (2 requests per series, at most every 3 hours) | Only in background refresh time |
| Requested titles available | Found during a Kyro refresh (My Requests, at most hourly) | Only in background refresh time |
| Kyro X updates | Public Nullsign `source.json`, at most daily | Only in background refresh time |
| Podcast new episodes (Build 144) | Found during a feed refresh | Only in background refresh time |
| Podcast and Silo download finished | Posted when Kyro finishes the download | When the download finishes |
| Silo server notifications | Apple Push (existing Silo pipeline) | Only with a push-capable signature (see below) |

Not offered: live score changes and team news. Both need a server that watches games and pushes changes; Kyro has none and does not poll continuously.

## Rules

- New categories start off. Download alerts were already on and stay on.
- Kyro asks iOS for permission only when an alert is turned on. Silo's existing push registration still asks once a profile signs in, as before Build 151.
- Quiet hours are a local wall-clock range; an end earlier than the start runs overnight. Reminders you set yourself arrive silently in Notification Center. Automatic alerts arrive silently or not at all. Nothing is held for later delivery.
- At most 48 `kyro.alert.*` requests are pending, nearest first. Every preference change recomputes the plan and removes requests that no longer match.
- Program and game reminders use absolute instants, so time-zone travel and daylight saving do not move them. Radio reminders follow local time.
- Guide refreshes move a reminder to its program's new start or cancel it when the program, channel, or provider is gone. Hidden channel categories and excluded music providers silence their reminders.
- Delivered reminders for events that ended more than four hours ago are removed when Kyro becomes active.
- Taps open content through the authenticated deep-link path (`kyro://alert/v1/…`) and never start playback. Payloads carry local reminder IDs or SHA-256 tokens, never feed, stream, or server addresses.
- Followed series belong to one server and profile. Changing profile removes delivered Silo alerts and pending taps.
- Settings Backup group `notifications` exports choices, quiet hours, and followed teams. It never exports push tokens, registration data, followed series, reminders, or delivery history. Restoring does not request permission.

## Remote push feasibility

The existing Silo pipeline (`ApplePushRegistration*`, `SiloNotificationService`) registers an APNs token with the Silo server (`POST /api/v2/devices/push/apple`, gated by `GET /api/v2/devices/push/apple/capabilities`). The server sends the push; the extension fetches display text, and the app syncs `/api/v2/notifications/sync` to refresh Home. The client has no API for choosing which server notification types a profile receives. It requires:

1. A signing profile whose entitlements contain `aps-environment`. Release builds request `production`; sideload re-signing must keep it. Free Apple ID profiles cannot include the Push Notifications capability; a paid Apple Developer Program team is required.
2. The exact installed bundle ID as the APNs topic. Official Kyro X Build 7 uses `com.cubbiestream.kyro.rooms`; the previous stable app used `com.cubbiestream.kyro`. The client will not substitute one for the other. Upstream Silo currently validates the topic as `org.siloserver.silo`; a Kyro-compatible deployment must explicitly accept the Kyro X topic in both registration and its push sender/relay. The deployed server configuration was not verified.
3. A provider key or certificate authorized for that App ID and matching Apple team, with the sender using the same sandbox/production environment as the installed profile. Check both `GET /api/v2/devices/push/apple/capabilities` (ordered registration) and `GET /api/v2/notifications/capabilities` (delivery availability); neither alone proves end-to-end delivery.
4. An actual APNs alert. For private display enrichment the sender must include `mutable-content: 1` and the Silo delivery identifiers, and the re-signed app and extension must retain the same App Group and shared Keychain group. If enrichment fails after APNs delivers, the original generic alert remains. A silent background push is not a substitute for an alert.

Kyro does not embed any provider key. The unsigned personal IPA does not supply a push-capable signature, and the personal entitlement template does not request push. APNs hands the app a fresh token; ordered server registration and scoped display credentials use the existing Keychain journal. Settings › Notifications › Delivery Status shows the profile's push setting, installed topic, iOS token callback, last active Silo registration attempt and last observed remote callback. An accepted registration is not a delivery receipt. Local refresh checks can still post after app launch because iOS decides when background app refresh runs. The update check uses the installed bundle's catalog listing, not the previous stable listing.

### Physical acceptance

- Install without deleting the existing app. Verify iOS notification permissions, the installed topic, and the token and registration results in Delivery Status.
- On the configured Silo deployment, trigger a fresh test alert (then a real Notify Me event) while Kyro is backgrounded and the iPhone is locked. Repeat when Kyro is no longer running. Record arrival times independently of app launch.
- Tap a delivered alert from the lock screen and verify it opens the intended content for the correct profile. Test generic fallback separately from display enrichment.
- Reopen the app twice; check that the same event does not reappear as a local duplicate. Check preferences, Focus, and scheduled reminders independently. Refresh-dependent categories are not realtime APNs categories.
