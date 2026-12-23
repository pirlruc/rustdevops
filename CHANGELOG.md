# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.9.0] - 2026-12-23

### Stricter gates

This case passed before and now fails. Check it before you move the pin:

- Each reusable stops when `devops_ref` is not a full commit SHA or a release tag (`X.Y.Z`). A branch name such as `main` ran the scripts of whatever the branch held (CI-034, RDO-REFGUARD-001).

### Changed

- Pins commondevops v6.33.0. The seven files of the suppression checker are the copies of that release, and `check_vendored_copies` compares them on each pull request (RDO-VENDOR-001).

## [1.8.0] - 2026-12-22

### Stricter gates

These cases passed before and now fail. Check them before you move the pin:

- `rust-quality` runs the doctests. `cargo llvm-cov` on stable runs none, so a failing doc example passed (RUST-TEST-001, RDO-PROFILE-001).
- Clippy adds `clippy::undocumented_unsafe_blocks` on top of the caller's lints. An `unsafe` block without a `// SAFETY:` comment fails under `-D warnings` (RUST-SEC-001, CI-051).

### Added

- `rust-quality` warns when `run_machete` is false, because the rust profile requires it (RUST-BUILD-003).
- The `profile` job of `ci.yml` fails when a fallback floor of `rust-gate.sh` differs from the pinned rust profile (CI-022).

### Changed

- `tauri-build` keeps the bundle artifact for 1 day instead of 14 (CI-041, RDO-RETAIN-001). Attach a bundle to a release in the same run.
- Pins commondevops v6.31.0 (CI-034). The `checkout-guardrails` action in the reusables is unchanged since v6.29.0.

### Fixed

- The comment of the signed build in `weekly.yml` said that the fixture signs nothing. Since 1.7.0 it writes a placeholder signature.

## [1.7.0] - 2026-12-21

### Stricter gates

These cases passed before and now fail. Check them before you move the pin:

- `tauri-build.yml` with `signing: true` needs a non-empty `.sig` file next to each bundle. The Tauri CLI signs nothing, and succeeds, when `createUpdaterArtifacts` is off (SC-SIGN-004, RDO-SIGCHECK-001).
- `modules`, `mutants_args`, and `bundles` on several lines: every line after the first was skipped. Each entry now counts (RDO-COMPLETE-001).

### Added

- `rust-quality.yml`, `rust-mutation.yml`, and `rust-miri.yml` take `cargo_features`: `all`, or a list. Clippy, coverage, deny, mutation, and Miri use it. Without it, the clippy step warns about each feature that the default set leaves off (RDO-FEATURES-001).

### Changed

- The CI pins commondevops v6.29.0 and runs the suppression check of the pin (RDO-CMN-003).
- The caller harness and `weekly.yml` run `tauri-build.yml` to the end with `fixtures/tauri`, a stand-in for the Tauri CLI. It writes a signature when it has the key (RDO-TAURITEST-001).

## [1.6.0] - 2026-12-21

`coverage_lines: 0` turned the floor off before. It now means the pinned profile, or 95. Check it before you move the pin.

### Added

- `rust-quality.yml` takes `guardrails_token` and reads the coverage floor at the `docs/guardrails` pin of the caller. Without the token it stays 95 (RDO-FLOOR-001).
- `rust-quality.yml` takes `run_msrv_check`, which fails when `rust-version` differs from the toolchain file (RUST-BUILD-001, RDO-MSRV-001).
- `rust-quality.yml`, `rust-mutation.yml`, and `rust-miri.yml` take `concurrency_suffix`.

### Changed

- `rust-mutation.yml` reads the pinned profile with the shared `checkout-guardrails` action.
- The CI calls commondevops v6.28.0 with the default images, and `security.yml` calls `devops-security-orchestrator`.
- The CI has one job `required` over all others, and `fixtures/harness/cases.yml` has the calls for the caller harness of commondevops.

### Fixed

- Calls for one directory no longer cancel each other when the toolchain differs (RDO-CONC-001).

### Security

- `tauri-build.yml` restores no npm cache when `signing` is true, because another job can write it (RDO-CACHE-001).

## [1.5.0] - 2026-12-21

### Added

- `rust-mutation.yml` runs cargo-mutants and fails under the score floor (RUST-TEST-004). A run without a scored mutant fails.
- `rust-miri.yml` runs Miri on the modules that hold unsafe blocks (RUST-SEC-005). A module without a test fails.
- `weekly.yml` runs both on the fixture of this repository.

## [1.4.0] - 2026-12-21

These cases passed before and now fail. Check them before you move the pin:

- a stale `Cargo.lock` (RUST-BUILD-002)
- a format, lint, test, or license fault in a workspace member below a root package
- a Tauri build that gives no file for a requested bundle type

### Added

- `rust-quality.yml` has the optional checks `run_machete` (RUST-BUILD-003) and `run_semver_checks` (RUST-API-001).
- Both workflows use the toolchain file of the caller. The `toolchain` input applies without one (RUST-BUILD-001).
- `tauri-build.yml` accepts `bundle_path` and `artifact_name`.
- CI injects one fault for each gate and requires a failure.

### Changed

- The cargo tools are checksum-pinned release binaries. The job no longer compiles them.
- cargo-llvm-cov is 0.9.4 and cargo-deny is 0.22.3.
- `dtolnay/rust-toolchain` is gone. rustup on the runner installs the toolchain.
- Self-CI and the weekly security run pin commondevops v6.23.0. CI also checks suppressions, the issue manifest, workflow policy, and CodeQL.
- `docs/guardrails` and `.github/scaffold` are 1.23.0.
- `scripts/check-ci-local.sh` runs every local check and fails when a tool is missing. `scripts/check-ci-docker.sh` is gone (CI-008).
- Dependabot also updates the fixtures.
- `actions/setup-node` is v7.2.0.

### Security

- `tauri-build.yml` passes the signing key to the build only when `signing` is true.

### Fixed

- Two calls in one workflow no longer cancel each other when they work on different directories (CI-058).

## [1.3.0] - 2026-11-24

### Added

- Self-CI calls `ops-repo-ci` from commondevops v6.10.0. A Friday schedule runs the same reusable with Scorecard.
- The Tauri build caches npm from the frontend lockfile.

### Fixed

- The upload-artifact comment names v7.0.2, the tag of the pinned commit.

## [1.2.0] - 2026-11-24

### Added

- `ci.yml` calls `rust-quality` on `fixtures/smoke`.

### Changed

- Self-CI pins commondevops v6.9.0.
- `gitsubmodule` is outside the multi-ecosystem Dependabot group (SC-DEP-004).
- The security policy names private vulnerability reporting.
- `dtolnay/rust-toolchain` carries a version comment.

## [1.1.0] - 2026-11-21

### Added

- `ci.yml` runs doc verification, scaffold verification, secret scanning, and Scorecard.
- Dependabot updates are one multi-ecosystem group.

### Removed

- The unused Dockerfile. Workflows install Rust 1.89.0 with `dtolnay/rust-toolchain`.

### Changed

- `docs/guardrails` is 1.17.0 and `.github/scaffold` is 1.14.0.
- `checkout_token` is passed to the caller checkout.

## [1.0.0] - 2026-11-20

### Added

- `rust-quality.yml` runs fmt, clippy, llvm-cov, cargo-audit, and cargo-deny.
- `tauri-build.yml` builds a Linux bundle. Signing is off unless a key is set.
- Digest-pinned Rust 1.85 and Node 24 CI image running as uid 10001.
