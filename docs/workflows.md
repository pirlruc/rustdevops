# Workflows

Callers pin a workflow and pass the same value as `devops_ref`.

The `rust-toolchain.toml` or `rust-toolchain` file of the caller sets the toolchain, also from a parent directory. Without a file, the `toolchain` input applies. Its default is 1.89.0.

## ci.yml

Runs on pull request and on push to `main`.

| Job | What it runs |
| --- | --- |
| pins | `common-pins-verify`. Needs no token, so Dependabot pull requests get it too |
| ops | `ops-repo-ci`: infra lint, docs, secrets and SAST, Scorecard (advisory), ignore dates, schedule liveness (advisory), workflow policy |
| suppressions | `common-suppression-diff` |
| scaffold | `common-scaffold-verify` |
| codeql | `common-codeql` for Rust and Actions |
| smoke | `rust-quality.yml` on `fixtures/workspace`, a root package with one member |
| gate-tests | Tests of the scripts, with one injected fault for each gate |
| profile | `scripts/test/profile-drift.sh`: each fallback floor of `rust-gate.sh` equals the pinned rust profile (CI-022). Needs `GUARDRAILS_READ_TOKEN`, so Dependabot pull requests skip it |
| required | Passes when no other job failed. A job that was skipped counts as passed |

## security.yml

Every Friday, the shared workflows scan secrets, code, and dependencies, run Scorecard (advisory), and check the token expiry.
This repository publishes no image, so no image is scanned.

## weekly.yml

Every Friday, `rust-mutation.yml` and `rust-miri.yml` run on `fixtures/workspace`, and `tauri-build.yml` runs on `fixtures/tauri` with `signing: true` and a placeholder key. The stand-in then writes a placeholder signature, which the job requires.

## rust-quality.yml

| Order | Step | Input | Fails when |
| --- | --- | --- | --- |
| 0 | Minimum Rust version | `run_msrv_check` | `rust-version` of a member is missing or differs from the toolchain file, or there is no toolchain file |
| 1 | Format | none | `cargo fmt` would change a member |
| 2 | Clippy | none | A member has a warning, an `unsafe` block has no `// SAFETY:` comment, or `Cargo.lock` is stale |
| 3 | Test with coverage | `coverage_lines` | A test fails, or the line coverage of the workspace is under the floor |
| 4 | Doctests | none | A doc example fails. A workspace without a library target has none, and the step says so |
| 5 | Audit | none | `cargo audit` finds a vulnerability |
| 6 | Deny | none | An advisory, a license, a ban, or a source breaks `deny.toml` |
| 7 | Unused dependencies | `run_machete` | A dependency is unused |
| 8 | Public API | `run_semver_checks`, `semver_baseline` | The public API breaks without a major version |

Steps 0, 7, and 8 run only when their input is true. The job warns when `run_machete` is false, because the rust profile requires it (RUST-BUILD-003).

Clippy adds `clippy::undocumented_unsafe_blocks` on top of the caller's lints, so each `unsafe` block states its invariant (RUST-SEC-001, CI-051). `cargo llvm-cov` on a stable toolchain runs no doctest, so step 4 runs them (RUST-TEST-001). The public API step compares with `semver_baseline`, or with crates.io when that is empty. cargo-semver-checks needs a newer compiler, so that step uses its own toolchain and does not change the one of the caller.

The coverage floor is `coverage_lines` when it is over 0. Otherwise it is `statement_coverage` of the rust profile at the `docs/guardrails` pin of the caller, when the caller passes the secret `guardrails_token`. Without both it is 95, the org default. The `profile` job of `ci.yml` fails when that number differs from the pinned profile.

The cargo tools are release binaries, checked by SHA-256.

### Features

Without `cargo_features`, the gates compile the default features, and the clippy step warns about each feature of a member that is left off. `cargo_features: all` checks every feature. A list such as `member/extra other` checks those. Clippy, coverage, deny, mutation, and Miri use the value. The public API step keeps the defaults of cargo-semver-checks.

A list input takes spaces and line breaks.

### Parallel calls

Calls for different directories or toolchains run side by side. When both are equal, give each call its own `concurrency_suffix`, or the later one cancels the other. `rust-mutation.yml` and `rust-miri.yml` have the same input. `tauri-build.yml` uses `artifact_name`.

## rust-mutation.yml

Runs cargo-mutants on the workspace. Call it from a schedule, not from a pull request.

The score is the share of caught and timed-out mutants. Mutants that do not compile do not count. The job fails when the score is under the floor, when no mutant was scored, or when the tests fail before any mutation.

The floor is `mutation_score` when it is over 0. Otherwise it is `mutation_score_min` of the rust profile at the `docs/guardrails` pin of the caller, when the caller passes the secret `guardrails_token`. Without both it is 70. `mutants_args` limits a long run, for example to one package.

## rust-miri.yml

Runs the tests of each module in `modules` with Miri. List the modules that hold unsafe blocks. Each entry is a filter on the test names. The job fails when Miri finds undefined behavior or when an entry matches no test.

`miri_toolchain` must be a dated nightly. Miri cannot run a call into C.

## tauri-build.yml

Builds a Linux bundle and uploads it as `artifact_name`, kept for 1 day (CI-041). A caller that needs the bundle later attaches it to a release in the same run. The build fails when `Cargo.lock` is stale or when a bundle type in `bundles` gives no file.

Set `bundle_path` when `src-tauri` is a member of a Cargo workspace, because the bundle is then in the target directory of the workspace. Give parallel calls different values for `artifact_name`.

With `signing: true` the job requires `TAURI_SIGNING_PRIVATE_KEY` and a non-empty `.sig` file next to each bundle. The Tauri CLI writes them only when `createUpdaterArtifacts` is on in `tauri.conf.json`. Without `signing: true` the build does not receive the key. A signed build restores no npm cache.
