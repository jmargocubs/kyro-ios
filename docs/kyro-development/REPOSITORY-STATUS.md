# Kyro X iOS Repository Status

The migration snapshot below was verified 2026-12-08. For the current
development checkpoint, local artifact evidence and physical acceptance
status, see the [current iOS roadmap](../../ROADMAP.md#release-state).
This is a provenance record, not an authorization to package or publish.

## Canonical development environment

- T3 project: `Kyro X — iOS` (`mcp:dcd4fad3-4e37-4b9f-a2e9-1cb893003b9d`)
- Permanent checkout: `~/.t3/projects/kyro-ios`
- Private repository: `https://github.com/jmargocubs/kyro-ios`
- Canonical branch: `main`
- Migrated source checkpoint: Build 18, commit
  `5c3f0e8851d23adfba0ef353b8a4861a7c2081cc`, tag
  `kyro-ios-v1.0.166-build18-dev` (source fingerprint
  `8d80498475ecb0a11ae26de7ce20be6992c5ae112b902b32e4b890c39d439cc3`).
- Permanent idle T3 conversation: [Kyro X iOS — Development](t3-thread://v2/6e4d805b-e1f7-4973-807d-c600bdfb8c2b/mcp:launch:2603467e24f673fa9f88e5bbd9804fe63d105d66efb1ced85fdd589d52316331)
  (thread `mcp:launch:2603467e24f673fa9f88e5bbd9804fe63d105d66efb1ced85fdd589d52316331`).
- T3 default: Local mode; GPT-6.2 Sol, medium reasoning, default service tier.
- Development Bridge route: `kyro-ios`; route remains suspended. No queued task
  was dispatched by this migration.

## Release-state ledger

- Latest development checkpoint: Build 18 source above. The checkpoint was
  reported as successfully compiled unsigned Release, but this migration did not
  rebuild or re-verify that result.
- Latest packaged: Build 17, private; awaiting physical acceptance (per existing
  project record).
- Latest owner-confirmed physical playback baseline: Build 14, tag
  `kyro-ios-v1.0.166-build14-dev`.
- These are distinct states. This repository migration does not change app
  identity, release artifacts, or acceptance status.

## Repository and automation

The canonical Git remote `origin` is `jmargocubs/kyro-ios`. The historical
shared repository `jmargocubs/Kyro`, its branches, tags, worktrees, and recovery
material were retained separately and were not modified by this documentation
record. The new repository is private; GitHub Actions are disabled and no
workflow was dispatched for this migration. The permanent conversation is idle
and has not been assigned development work.
