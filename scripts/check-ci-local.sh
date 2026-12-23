#!/bin/sh
# Local CI (CI-008). run-ops-local.sh runs the jobs of ci.yml on this machine, with
# the commondevops version that the workflow pins, and names each job that only
# GitHub can run. The gates that need Rust run in a container.
#
# Usage: sh scripts/check-ci-local.sh
set -eu
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

echo "==> agent instructions"
uv run --no-project --python 3.13 --with pyyaml==6.0.3 python \
	.github/scaffold/scripts/render-agent-instructions.py --check --budget
echo "==> one commondevops pin (CI-034)"
if [ "$(grep -rhoE 'pirlruc/commondevops/[^@]+@[0-9a-f]{40}' .github/workflows | sed 's/.*@//' | sort -u | wc -l)" -ne 1 ]; then
	echo "error: the workflows pin more than one commondevops version" >&2
	exit 1
fi

echo "==> fallback floors equal the pinned profile (CI-022)"
bash scripts/test/profile-drift.sh

echo "==> script tests and injected faults (CI-035)"
bash scripts/test/devops-ref-guard.test.sh
bash scripts/test/tauri-bundles.test.sh
docker build -q -t rustdevops-local - >/dev/null <<'IMAGE'
FROM rust:1.89.0-trixie@sha256:57407b378b2b6e07b48a6135a20c87cc22ea6e249c0acf6cb1833ead3cf116e9
RUN apt-get update -qq && apt-get install -qqy --no-install-recommends jq
IMAGE
# The volumes keep the toolchains and the cargo tools between runs.
docker run --rm -v "${ROOT}:/src:ro" -w /src \
	-v rustdevops-rustup-1.89.0:/usr/local/rustup -v rustdevops-registry:/usr/local/cargo/registry \
	-e RUST_TOOLCHAIN=1.89.0 rustdevops-local bash -c '
		set -euo pipefail
		export PATH="${HOME}/.local/bin:${PATH}"
		rustup component add rustfmt clippy llvm-tools-preview
		bash scripts/install-cargo-tools.sh cargo-llvm-cov cargo-audit cargo-deny cargo-machete cargo-semver-checks cargo-mutants
		bash scripts/test/rust-gate.test.sh'

# gate-tests, profile, and the gates of smoke ran above, with Rust 1.89.0.
sh scripts/run-ops-local.sh .github/workflows/ci.yml --skip smoke gate-tests profile
