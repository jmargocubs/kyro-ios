# Build 22 — live games stay inside their schedule league

An ATP match on the owner’s Build 21 iPhone appeared both in the Live Now
carousel and as a standalone card below the Scores & Schedule date picker.
The schedule was explicitly lifting live games out of their leagues,
regardless of whether the carousel already showed them.

Build 22 leaves Live Now alone and puts **every** schedule game in its
league. Collapsed leagues show a header and the full count for the selected
day. Opening one league shows its games, including live games without a
verified stream, with their original scores, status and details. An event
listed in Live Now can still be found by explicitly opening its league; the
schedule no longer duplicates it by default. Expanding a league does not
close other leagues, and opening a game still uses the existing event page.

## Source, verification and acceptance

- Canonical Kyro X — iOS project, private `jmargocubs/kyro-ios`, local
  `main`, start `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2` at
  `kyro-ios-v1.0.166-build21-dev`. No tracked changes or competing Kyro
  iOS assignment at preflight. All prior IPA and checksum files were kept.
- 120 Sports checks passed. Fixtures verify a matched live event appears
  in the carousel but not in the collapsed schedule, opening a league
  preserves matched and unmatched live events, counts include live games,
  dates exclude other days, and repeated feed identities are not duplicated.
  Ranking digest remains `8900b992155cc1b0`.
- 766 Build 14 playback checks passed. Live TV, Radio, matching, Live Now,
  playback, Search, and the engine inputs were unchanged. Engine pin:
  `f470d8dc610537929c83ef31877287e9d2ad9d28`. Only the schedule row projection,
  tests, build stamp and release documentation changed. This is an iOS view
  policy; no server, Android, Roku, Web or tvOS change is required.
- Latest publicly downloadable package: [Build 21](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build21).
  Its existing IPA SHA-256 is
  `c16941687bea10407d13a565f4f523bd2abfa09902ec63cc6df36aea968298d0`.
  The owner reports the previously tested Build 21 issues fixed apart from
  the duplicate live card. That is not a full playback acceptance; Build 14
  remains the last recorded accepted playback baseline.
- No Build 22 IPA, public publication, source push, simulator or device
  interaction. This assignment stops at compile and packaging readiness:
  the standing IPA policy publishes verified packages automatically, and
  Build 22 publication was not authorized.

## Build 21 catalog blockers — read-only audit

The [live catalog](https://jmargocubs.github.io/feather-apps/source.json)
still lists Build 20. The catalog repository’s `main` includes Build 21
at `3056eacd8a06f5965bd0bf9b7e1f63c72f0b5a95`, and the
[Build 21 IPA](https://github.com/jmargocubs/feather-apps/releases/download/kyro-x-ios-v1.0.166-build21/Kyro-X-iOS-v1.0.166-Build21-Unsigned.ipa)
is public. Two checks failed independently:

1. [Validate](https://github.com/jmargocubs/feather-apps/actions/runs/48633138974):
   `tests/test_publish_parity.py` still expects
   `Kyro-X-Rooms-iOS-v1.0.166-Build1-Unsigned.ipa` for `kyro-rooms`.
   The approved publisher now returns `Kyro-X-iOS-v1.0.166-Build1-Unsigned.ipa`
   and uses the tag `kyro-x-ios-v1.0.166-build1`, not the fixture’s
   `kyro-rooms-ios-v1.0.166-build1-exp4`. The asset assertion failed first;
   the tag expectation is stale too. With approval, align both fixtures and
   rerun the full catalog validation without changing the Build 21 binary or
   weakening parity checks.
2. [Deploy Pages](https://github.com/jmargocubs/feather-apps/actions/runs/48633138936):
   source schema validation passed. Upload finalized `github-pages`
   (artifact `16450635970`) at 19:52:05.543 UTC. Deploy reported no matching
   artifact at 19:52:06.499 UTC. The read-only Actions API lists that artifact,
   unexpired, under the same run. This points to an artifact-discovery
   timing failure, not a missing upload step; why GitHub did not return it
   then is unconfirmed. Once catalog validation is green, retry the normal
   Pages deployment and verify the live feed. If it recurs, investigate an
   artifact-availability check between upload and deploy.

No catalog file was edited, no workflow was rerun and no check was bypassed.

## Owner test

1. Find a live match with a stream, such as the ATP repro. It should appear
   in Live Now, but not as a standalone card below the date picker.
2. Expand that league and another league. Confirm the match is present
   once in its league with a live badge and current score, and that a live
   game without an eligible stream is still available in its own league.
3. Change dates: the leagues should start collapsed and counts should
   correspond to the selected day. Verify the existing date filters,
   Live Now Watch, pinned player and event details still work.
