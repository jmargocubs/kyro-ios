# Kyro X iOS audit · Executive summary

Audit of Kyro X iOS Build 14 (`1.0.166 (14)`, commit `95124569` on `kyro/ios`), 2026-12-08.
Read-only: source, the Build 14 release archive, public repository metadata, and nine host test
suites. No app code changed, nothing built, installed or published.

## In plain terms

**Kyro is in good shape where it matters most.** Build 14's playback work is sound: one Live TV
player for everything, pauses that know who caused them, and catch-up seeking that coalesces
presses into a single provider request. Your experience ("nearly instant") matches what the code
and tests show. Keep it; don't rewrite it.

**Seamless time-shifting is feasible now, with no engine change.** Start Over already exists in
the code but is buried in the programme list. Putting a Start Over button in the player is small.
Rewinding directly from live is a medium-sized job that reuses the Build 14 seeking. Two things
must be measured on your phone first: how far behind real time the live picture runs, and how
quickly your provider's archive has the last few minutes. Until a local buffer exists, the first
rewind from live will land about 30 to 60 seconds back, not 10.

**The engine you already have can do instant rewind.** AetherEngine, as pinned, includes a local
DVR window on disk (a quarter of free space, at most 2 GB) and Kyro just doesn't switch it on. The
Build 14 report said this needed an engine change; that was wrong. This is a better path to the
"other IPTV app" feel than adding KSPlayer.

**Don't add KSPlayer.** Its free version no longer runs on a physical iPhone; its last open
iPhone-capable version is 21 months old; its paid licence has monthly minimums. Live rewind is a
paid feature there anyway.

**One issue needs your decision before the next public release: licensing.** Kyro is a fork of
an AGPL app. Rooms Builds 3 to 13 are in your public Nullsign catalog, but their source isn't
published. Kyro's AetherEngine patches aren't published either. Build 14 went to you privately
and is not public. Either keep Kyro private (simplest) or publish matching source next to each
public build. Get qualified legal advice if you stay public.

**Other things worth knowing:**

- Sports Hub's unexpected pause is fixed in code but not yet tested by you on the phone.
- The official app identity (`.rooms` bundle, version 1.0.166) is only produced by a release
  script; the repository on its own builds the old Legacy Migration identity. Track it in a
  config file.
- About 28 MB of the 115 MB app are duplicate translation files inside the two app extensions.
- There are almost no device performance numbers for Rooms. One 15-minute session from you with
  a journal export would set the baseline.
- Status and release documents stopped at Build 157; they don't mention Rooms Builds 9 to 14.

## Top recommendations

1. **Decide distribution (private-only, or public with source)** before publishing again.
2. **Test Sports Hub on Build 14** (three events, five minutes each) and **try Start Over** on
   three channels.
3. **Next build (Build 15): Start Over button, then rewind from live** on catch-up channels.
4. **Then measure** performance on the phone and fix only what misses targets.
5. **Prototype the local DVR window** behind a setting after Build 15 is accepted.

## Where to read more

- Owner-friendly full report: `KYRO-X-IOS-AUDIT-REPORT.md`
- Time-shift detail: `03-PLAYBACK-AND-TIME-SHIFT.md`
- Licensing detail: `09-SECURITY-PRIVACY-LICENSING.md`
- All findings ranked: `11-PRIORITIZED-FINDINGS.md`
- Roadmap: `12-PROPOSED-DEVELOPMENT-ROADMAP.md`
