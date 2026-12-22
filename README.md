# rustdevops

Reusable GitHub Actions quality gates for Rust projects and Tauri bundles.

`rust-quality.yml` checks every member of a Cargo workspace: `cargo fmt`, clippy with warnings denied, `cargo llvm-cov` (line floor 95, or the pinned guardrails profile), `cargo audit`, and `cargo deny`. `cargo machete`, `cargo semver-checks`, and a check of `rust-version` are optional inputs. `rust-mutation.yml` and `rust-miri.yml` are for a weekly schedule. `tauri-build.yml` builds a Linux bundle. Signing is off unless the caller sets `signing: true` and provides `TAURI_SIGNING_PRIVATE_KEY`.

```yaml
jobs:
  rust-quality:
    permissions:
      contents: read
    uses: pirlruc/rustdevops/.github/workflows/rust-quality.yml@1.8.0
    with:
      devops_ref: 1.8.0
```

The `rust-toolchain.toml` of the caller sets the toolchain. Without that file it is Rust 1.89.0, or the `toolchain` input. WebKit libraries for a Tauri bundle are installed on the GitHub runner.

## Documentation

- [Workflows](docs/workflows.md)
