# Workflows

The Rust toolchain is 1.89.0 in `rust-quality.yml` and `tauri-build.yml`.

## ci.yml

Runs on pull request and on push to `main`.

| Job | What it runs |
| --- | --- |
| pins | `common-pins-verify`. Needs no token, so Dependabot pull requests get it too |
| ops | `ops-repo-ci`: infra lint, docs, secrets and SAST, Scorecard (advisory), ignore dates, schedule liveness (advisory), workflow policy |
| suppressions | `common-suppression-diff` |
| scaffold | `common-scaffold-verify` |
| codeql | `common-codeql` for Rust and Actions |
| smoke | `rust-quality.yml` on `fixtures/smoke` |

## security.yml

Every Friday, the shared workflows scan secrets, code, and dependencies, run Scorecard (advisory), and check the token expiry.
This repository publishes no image, so no image is scanned.

## rust-quality.yml

Clippy denies warnings. Coverage fails under 95% lines. `cargo audit` and `cargo deny` run after the tests.
