# AI agent handoff — rustdevops

Reusable Rust quality and Tauri Linux bundle workflows. Callers pin a commit or tag and pass the same value as `devops_ref`.

## Pins

| Item | Value |
|------|-------|
| Published tag | 1.9.0. Read the commit with `git rev-list -n1 1.9.0` |
| guardrails | 1.23.0 (`dbf920f7bdf22f763221895a05be995aa1bb6bc5`) |
| github-scaffold | 1.23.0 (`6147210a9d803e4d94833f325843cd50dc27fa9b`), archetype `infra` |
| commondevops | v6.33.0 (`f7932e71ccde0323e83423dc58a2633d8d1a6341`). The seven suppression files in `scripts/` are its copies; re-vendor them with every pin move (`check_vendored_copies`) |

## Commands

```bash
sh scripts/check-ci-local.sh
# Every reusable from another repository, before a tag. Use the commondevops commit that the workflows pin:
python <commondevops>/scripts/caller_harness.py push --source pirlruc/rustdevops --root .
```

It needs Docker, git, npm, and uv. `run-ops-local.sh` runs the jobs of `ci.yml` with commondevops at the pinned commit and names the jobs that only GitHub can run.

## Known pitfalls

`scripts/install-cargo-tools.sh` pins the cargo tools by version and checksum. Dependabot does not see them. Change both values together, 7 days or more after the release (SC-DEP-006). An old cargo-deny stops when the advisory database gets a new field, so keep it current.

cargo-semver-checks 0.52 needs rustc 1.93, so `rust-gate.sh` gives it a separate toolchain and a fresh target directory.

`cargo llvm-cov report` as a second step leaves out the workspace members. `rust-gate.sh` reads one JSON report.

The Miri nightly is pinned in `rust-miri.yml`, `weekly.yml` uses that default, and `rust-gate.test.sh` names it again. Check that a new date has the miri component. The cargo-mutants binary needs glibc 2.39, so the local test image is Debian trixie.

A list input takes spaces and line breaks. `rust-gate.sh` reads it with `read_list`. `tauri-bundles.test.sh` runs on the host, because it needs Node, and the gate test image has none.

The tests are in `scripts/test/`. A new gate needs a clean case and a fault in `rust-gate.test.sh`. The default toolchain is 1.89.0 because `rusqlite` 0.41, which bundles the patched SQLite, needs it.

`tauri-build` 1.0.1 installs `libxdo-dev`. Without it the Linux bundle fails with `cannot find -lxdo`. `fixtures/tauri` stands in for the Tauri CLI in the harness and in `weekly.yml`. It compiles nothing, so test a change of the system libraries or of the build command in Docker with a real Tauri project.

CodeQL reports a checkout with a `*ref*` input in a reusable workflow that no job here calls (`actions/untrusted-checkout/medium`). `tauri-build` therefore checks out no scripts. Give a new workflow with scripts a self-test in this repository.

Dependabot clones the private submodules with `DEPENDABOT_GITHUB_TOKEN` through the `github-private` registry (CI-056).

A caller must grant every permission that the called workflow requests (CI-028, CI-031). With one missing, the run fails at startup with no jobs.

The `ci-lint` and `ci-supply-chain` images are private packages. This repository has read access in the settings of each package. Without it, the container jobs stop with `manifest unknown`. `ops-repo-ci` needs `mount_runner_git: true` with them, or gitleaks fails because the image has no git. Scorecard fails in a `security.yml` run on a feature branch, because it supports only `main`.

Run `issues-sync.py` right after a merge that marks a task as done. The scaffold job on `main` fails while a done item is still open on GitHub. Rerun the job after the sync.

The scaffold sync rewrites `scripts/check-submodule-pins.sh`: it drops the scaffold check and keeps old values. Restore the file after a sync.

The default branch requires `required / aggregate`, so every failed job blocks a merge. A new job in `ci.yml` goes into its `needs`, or `check_workflow_jobs` fails.

The fallback floors of `rust-gate.sh` (`read_floor … <key> <fallback>`) must equal the pinned rust profile. `scripts/test/profile-drift.sh` checks them in local CI and in the `profile` job. A guardrails bump that changes the profile fails there until the fallback changes too.

The Rust complexity limit (`max_cyclomatic_complexity`) has no tool until guardrails GR-RUST-CPLX-001 decides one. Do not add one here before that.

Docker Desktop shares only the home folder: helper files for a container go under `~/.cache`, not `/tmp`.

Every reusable tests `devops_ref` in the step "Require an immutable devops_ref (CI-034)" before its checkout. `scripts/test/devops-ref-guard.test.sh` runs the step of each workflow, so a new reusable needs the same step.

*Last updated: 2026-12-23. Wave 21: 1.9.0, commondevops v6.33.0, devops_ref guard.*
