# 12 · Known limitations and unverified findings

This audit is deliberately honest about what source inspection can and cannot
prove. Anything below marked **unverified** must not be treated as a defect or
an improvement until it is checked.

## 1. Method limits

- **Read-only source inspection.** No build, simulator, device, provider, or
  network-to-provider action was performed for this audit.
- **Two independent histories.** `kyro/ios` and `kyro/tvos` diverged at the
  branch level, not only at the platform level. File-level diffs and hash
  counts describe the snapshots, not purely platform need. See README.
- **No live provider catalogue.** The tvOS Experimental 11 document itself
  notes the live provider catalogue was not available on the Mac; its findings
  use a fixture. The iOS provider credentials were not read (forbidden).
- **No performance baseline.** All performance claims are host-side or
  labelled estimates.
- **No device acceptance** for Build 17 or tvOS Experimental 11 was performed
  by this audit.

## 2. Unverified findings (do not act without checking)

| Finding | Status | How to verify |
|---|---|---|
| iOS still has an unlicensed album-art path (iTunes) | **Confirmed in source** (partial policy) | Trace all radio artwork fetches; confirm with owner licensing decision |
| iOS XMPlaylist identity keeps "radio" for name-only matches | **Confirmed in source** (`key()` filters only siriusxm/sirius/xm; guide/deeplink match mitigates) | Test a "Radio: <Holiday Channel>" name without a matching guide ID |
| iOS lacks "Show All N" / possible-music tier | **Confirmed** in radio tree strings | `rg` the iOS radio tree |
| Sports automatic fallback maturity differs | **Suspected** | Device test both platforms on a failing feed |
| Sports directory needed on tvOS | **Owner decision** | Ask whether Marquee users need team browse |
| Settings backup desired on tvOS | **Owner decision** | Roadmap already defers it |
| Shared networking drift is harmful | **Suspected** | Reconcile one file behind tests; measure double-fix rate |
| Transport relay needed on iOS | **Suspected not needed** | Check iOS provider stream types; do not port blindly |
| Radio metadata first-track latency | **Unmeasured on device** | Use Exp 11 journal lines on Apple TV |
| Long-session memory growth | **Suspected** | 30-minute session with RSS/memory warnings |

## 3. Areas not fully inventoried

- **macOS target.** `Screens/` includes a `macOS` folder and a `SiloMac` target;
  it was not in scope for this iOS/tvOS comparison beyond noting shared files.
- **Widgets/Top Shelf internals.** Surface-level only.
- **Notifications/APNs.** Present on both; not compared in depth.
- **Audiobook parity.** Both have `Screens/Audio`; detailed feature parity was
  not line-audited.
- **Test coverage equivalence.** Counts are given (471 vs 363) but no coverage
  percentage was computed.
- **Licensing.** The cross-platform licensing analysis is in the iOS audit
  (`docs/kyro-development/audit/09-SECURITY-PRIVACY-LICENSING.md`); this audit
  only flags the engine-patch and album-art differences.

## 4. Things this audit did not verify

- That the owner's Build 17 source matches the Build 17 IPA byte-for-byte
  (the build record does; this audit did not rebuild).
- That tvOS Experimental 11 was actually published or accepted (docs show it
  as pre-publication with acceptance pending).
- That the two PrivacyInfo manifests being identical means identical runtime
  data collection (they declare the same APIs; actual calls were not traced).
- That the shared player Swift files behave identically under the two
  different engine pins.

## 5. Recommended verification sequence

1. Owner reads 00 and 09; accepts or rejects the port list.
2. Run the iOS Build 17 device checklist (including the open Sports pause).
3. Run the tvOS Experimental 11 acceptance checklist.
4. One performance session per platform (05).
5. Re-audit the confirmed items; leave the suspected ones until measured.

## 6. Owner modifications preserved

At audit time both worktrees had local owner changes (iOS `AGENTS.md`,
untracked artifact/data directories; tvOS `AGENTS.md`, `.dev-bridge/`). They
were not touched. The only writes made by this audit are the files in
`docs/kyro-development/cross-platform-audit/` in the iOS worktree.
