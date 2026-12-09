# Kyro X — iOS and tvOS cross-platform audit

**Status:** documentation-only audit. No application source, engine, dependency,
signing, packaging or provider state was changed. No build, simulator, device
or network-to-provider action was performed.

**Date:** 2026-12-08
**Repository:** `jmargocubs/Kyro` (shared silo at `~/.t3/scratch/kyro-silo`)

This directory compares the two permanent Kyro X client worktrees and records
what each platform has, where they differ, which differences are intentional,
which improvements should be ported, and how to keep the two from drifting
again. It is the cross-platform companion to the existing iOS-only audit in
`docs/kyro-development/audit/`.

## Read in this order

| # | Document | What it answers |
|---|---|---|
| 0 | [00-EXECUTIVE-SUMMARY.md](00-EXECUTIVE-SUMMARY.md) | The result in plain terms and the decisions the owner must make. |
| 1 | [01-IOS-FEATURE-INVENTORY.md](01-IOS-FEATURE-INVENTORY.md) | Every user-facing iOS feature and its state. |
| 2 | [02-TVOS-FEATURE-INVENTORY.md](02-TVOS-FEATURE-INVENTORY.md) | Every user-facing tvOS feature and its state. |
| 3 | [03-FEATURE-PARITY-MATRIX.md](03-FEATURE-PARITY-MATRIX.md) | The matrix, readable, with the machine-readable files. |
| 4 | [04-PLAYBACK-ARCHITECTURE.md](04-PLAYBACK-ARCHITECTURE.md) | Engines, session ownership, the shared player layer, and protected paths. |
| 5 | [05-PERFORMANCE.md](05-PERFORMANCE.md) | Measured versus suspected performance, per platform. |
| 6 | [06-RADIO.md](06-RADIO.md) | The deepest comparison: Marquee Experimental 11 versus iOS Radio. |
| 7 | [07-BUGFIX-PARITY.md](07-BUGFIX-PARITY.md) | Which fixes and regressions exist on only one platform. |
| 8 | [08-SHARED-CODE-OPPORTUNITIES.md](08-SHARED-CODE-OPPORTUNITIES.md) | Identical, near-identical and duplicated code; what is safe to share. |
| 9 | [09-PORTING-BACKLOG.md](09-PORTING-BACKLOG.md) | Prioritized P0–P3 backlog in both directions. |
| 10 | [10-COORDINATED-ROADMAPS.md](10-COORDINATED-ROADMAPS.md) | Recommended iOS Build 17/18/19 and tvOS milestones. |
| 11 | [11-DEVELOPMENT-POLICY.md](11-DEVELOPMENT-POLICY.md) | The ongoing cross-platform workflow proposal. |
| 12 | [12-LIMITATIONS.md](12-LIMITATIONS.md) | What was not verified and how to verify it. |
| — | [feature-parity.csv](feature-parity.csv) | Machine-readable matrix (CSV). |
| — | [feature-parity.json](feature-parity.json) | Machine-readable matrix (JSON). |

## Preflight record (required seven-point check)

Both worktrees were inspected read-only. Owner modifications present at audit
time were left untouched.

| Item | iOS | tvOS |
|---|---|---|
| Project | Kyro X — iOS | Kyro X — tvOS |
| Platform | iPhone / iPad | Apple TV |
| Worktree | `~/.t3/worktrees/kyro-ios` | `~/.t3/worktrees/kyro-tvos` |
| Canonical branch | `kyro/ios` | `kyro/tvos` |
| HEAD | `a550bf859767d7fd3fa7ad9d09388c97926ec483` | `0a4baf6fe7265f616560fcd8ac1c36e28e9c961a` |
| Latest dev baseline | tag `kyro-ios-v1.0.166-build17-dev` points at HEAD; version 1.0.166 (17) | 3 commits past tag `kyro-tvos-marquee-exp10-rollback`; includes Experimental 11 (`68a6f020`, `f2552ccd`, `0a4baf6f`); release config version 1.0.0 build 11 |
| Uncommitted changes | `M AGENTS.md`; untracked `artifacts-build10.uSoBrQ/`, `artifacts-build12.HAugyy/`, `data/` (preserved) | `M AGENTS.md`; untracked `.dev-bridge/` (preserved) |
| Latest physical acceptance | Build 14 accepted (Builds 15/16 rejected); Build 17 packaging held for review | Experimental 10 published (`db18d29b`); Experimental 11 acceptance checklist not yet recorded as run |

The iOS HEAD exactly matches the assignment's expected Build 17 source
`a550bf859767d7fd3fa7ad9d09388c97926ec483`.

## Evidence labels

Every claim below carries one of these:

- **Confirmed** — read directly in tracked source or a tracked document.
- **Implemented** — code exists and is wired; host tests or docs corroborate.
- **Measured** — a host-side measurement is recorded somewhere in the repo.
- **Suspected** — inferred from code shape; not measured.
- **Requires device** — cannot be settled without the owner's phone or Apple TV.
- **Owner decision** — needs a product or licensing decision, not code.

## Important methodological caveat

The two worktrees are checkouts of the same repository but on branches with
**independent histories** (`kyro/ios` and `kyro/tvos`). A file that exists with
the same path on both branches can be byte-identical, drifted, or reflect a
different product (Rooms vs Marquee). File counts and hash comparisons in this
audit describe the two *branch snapshots*, not only platform differences. This
is why the audit relies on architecture, docs and representative files rather
than raw diff totals. See [12-LIMITATIONS.md](12-LIMITATIONS.md).

## What this audit is not

- It is not an implementation plan with committed code.
- It does not recommend a shared-core rewrite.
- It does not authorise a build, IPA, publication, device install or provider
  query.
- It does not treat newer code as better. The owner-tested iOS Build 14
  playback path (restored in Build 17) is treated as protected.
