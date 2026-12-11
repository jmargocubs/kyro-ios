# iOS podcast refresh recovery

Some feeds could look stale even after a pull to refresh. Three defects are
reproducible in the iOS client; the affected subscriber feeds were not provided,
so no single defect is attributed to the owner's shows.

- Manual refresh disabled the app's freshness shortcut but still sent the
  cached HTTP validators. A stale 304 could keep the same body, and a manual
  library refresh could be consumed by an automatic pass already in flight.
  Manual refresh now asks for the full body with `Cache-Control: no-cache` and
  runs after any bounded automatic pass it joins. Request coalescing is scoped
  to the URL, validators, and request mode. A successful newer per-show request
  is not overwritten by an earlier one completing last.
- Automatic scheduling marked failures checked for the full 6–48 hour normal
  interval. It now uses the last valid feed response for successful checks and
  a separate 15-minute per-feed cooldown for failures. Cancellation is neither
  a failure nor a reported success. The two-minute pass throttle, eight-show
  automatic limit and groups of three remain.
- A publisher that orders items oldest first could place new episodes beyond
  the parser's 300-item cap. The parser keeps newer dated items regardless of
  where they arrive, and refresh merges existing items by stable GUID-derived
  ID or media URL within the same bounded cache. History, saved items, queue,
  subscriptions, progress and downloads use existing stores and are not reset.

HTTP validators apply only to the exact response document. Redirects strip
them when the destination changes, including same-host path changes; ordinary
HTTP redirects still do not rewrite the subscription URL. Verified 304s refresh
the check timestamp but not the age of the downloaded XML. Once a body is 48
hours old, the next eligible check requests the full body. An unsolicited 304
gets at most one unconditional retry and never marks an old body fresh.

The 8 MiB XML limit, enclosure checks, XML safety rules, and 300-episode cache
remain. The client does not follow archive pagination links. If a feed still
lags, capture its public feed URL or show name and the expected episode date;
do not share a private feed token. The existing podcast refresh view shows
per-feed failures without logging feed addresses.

Scope: Kyro's iOS-local RSS library and refresh UI. No server API or data-model
change; tvOS, Android, Roku and Web do not use this client refresh path. No
device interaction, new IPA, or publication. Build 22's already-delivered bytes
are unchanged.

## Verification

- `bash scripts/run-build133-host-checks.sh --behavior-only --refresh-live`:
  114 checks passed, including stale validators, conditional and unsolicited
  304s, retry isolation, mixed success/failure, a redirected document,
  retained episodes, and a new dated entry after the cap.
- The same app feed service fetched and manually re-fetched
  [NPR Up First](https://feeds.npr.org/510318/podcast.xml) and
  [NASA's Houston We Have a Podcast](https://www.nasa.gov/podcasts/houston-we-have-a-podcast/).
  Both returned 300 playable items with their subscription identity intact;
  NASA resolved through a redirect. Neither feed is assumed to be affected.
- `bash scripts/run-build161-host-checks.sh --behavior-only`: 125 checks
  passed for listening status, persistence, and related behavior. The iOS-only
  coordinator and view passed Swift syntax parsing, not a new iOS build.
