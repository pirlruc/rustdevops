# AI agent handoff — rustdevops

Reusable Rust quality and Tauri Linux bundle workflows. Callers pin a commit or tag and pass the same value as `devops_ref`.

## Pins

| Item | Value |
|------|-------|
| Published tag | 1.3.0 (`9d9177e06147e390d51d1f506f9897272fc89cc7`) |
| guardrails | 1.23.0 (`dbf920f7bdf22f763221895a05be995aa1bb6bc5`) |
| github-scaffold | 1.23.0 (`6147210a9d803e4d94833f325843cd50dc27fa9b`), archetype `infra` |
| commondevops | v6.23.0 (`2fe57b6a983d618da9560966d8f31cb88e3e1537`) |
| Toolchain action | `dtolnay/rust-toolchain@39008827e6b4319a349e9a42dfc90579dd25f1ca` |

## Commands

```bash
sh scripts/check-ci-local.sh
```

It needs Docker, git, npm, and uv, and it fails when one is missing. The policy checks and tool versions come from commondevops at the `ops-repo-ci` pin.

## Known pitfalls

`cargo install` of llvm-cov, audit, and deny is pinned by version and runs on the GitHub runner. Windows, macOS, and updater signing stay inputs on `tauri-build`. The quality and Tauri workflows use rustc 1.89. cargo-audit is 0.23.0 and cargo-deny is 0.21.0. cargo-deny 0.18 cannot parse current advisory-db entries such as RUSTSEC-2026-0245. cargo-deny 0.22 needs rustc 1.95. 0.21.2 cannot parse current advisory-db entries such as RUSTSEC-2026-0245. `rusqlite` 0.41, which bundles the patched SQLite, needs 1.89.

`tauri-build` 1.0.1 installs `libxdo-dev`. Without it the Linux bundle fails with `cannot find -lxdo`. The workflow is `workflow_call` only. This repo has no Tauri app, so a `workflow_dispatch` smoke would fail at `npm ci`. The upload-artifact pin in that file is v7 and shipped in 1.2.0.

Dependabot clones the private submodules with `DEPENDABOT_GITHUB_TOKEN` through the `github-private` registry (CI-056).

A caller must grant every permission that the called workflow requests (CI-028, CI-031). With one missing, the run fails at startup with no jobs.

The `ci-lint` and `ci-supply-chain` images are private packages that this repository cannot pull, so CI passes the public runner image. `devops-security-orchestrator` has no image input, so `security.yml` calls its parts.

The scaffold sync rewrites `scripts/check-submodule-pins.sh`: it drops the scaffold check and keeps old values. Restore the file after a sync.

*Last updated: 2026-12-21. Wave 9: current guardrails, scaffold, and shared gates.*
