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

## security.yml

Every Friday, the shared workflows scan secrets, code, and dependencies, run Scorecard (advisory), and check the token expiry.
This repository publishes no image, so no image is scanned.

## rust-quality.yml

| Order | Step | Input | Fails when |
| --- | --- | --- | --- |
| 1 | Format | none | `cargo fmt` would change a member |
| 2 | Clippy | none | A member has a warning, or `Cargo.lock` is stale |
| 3 | Test with coverage | `coverage_lines` | A test fails, or the line coverage of the workspace is under the floor |
| 4 | Audit | none | `cargo audit` finds a vulnerability |
| 5 | Deny | none | An advisory, a license, a ban, or a source breaks `deny.toml` |
| 6 | Unused dependencies | `run_machete` | A dependency is unused |
| 7 | Public API | `run_semver_checks`, `semver_baseline` | The public API breaks without a major version |

Steps 6 and 7 run only when their input is true. The public API step compares with `semver_baseline`, or with crates.io when that is empty. cargo-semver-checks needs a newer compiler, so that step uses its own toolchain and does not change the one of the caller.

The cargo tools are release binaries, checked by SHA-256.

## tauri-build.yml

Builds a Linux bundle and uploads it as `artifact_name`. The build fails when `Cargo.lock` is stale or when a bundle type in `bundles` gives no file.

Set `bundle_path` when `src-tauri` is a member of a Cargo workspace, because the bundle is then in the target directory of the workspace. Give parallel calls different values for `artifact_name`.

With `signing: true` the job requires `TAURI_SIGNING_PRIVATE_KEY`. Otherwise the build does not receive the key.
