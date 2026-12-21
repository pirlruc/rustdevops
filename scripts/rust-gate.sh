#!/usr/bin/env bash
# Run one gate of rust-quality in the current directory.
# Usage: rust-gate.sh toolchain|fmt|clippy|coverage|audit|deny|machete|semver
#
# Env:
#   RUST_TOOLCHAIN   toolchain for a caller without a toolchain file
#   COVERAGE_LINES   line floor for coverage (RUST-TEST-002)
#   SEMVER_BASELINE  tag or commit to compare with. Empty uses crates.io
set -euo pipefail

# cargo-semver-checks 0.52.0 needs rustc 1.93 or later, for any MSRV.
SEMVER_TOOLCHAIN=1.93.0

# RUST-BUILD-001. The toolchain file of the caller wins. rustup reads it from
# the current directory or a parent.
setup_toolchain() {
	local dir="${PWD}" file=""
	while [[ -z "${file}" ]]; do
		for name in rust-toolchain.toml rust-toolchain; do
			[[ -f "${dir}/${name}" ]] && file="${dir}/${name}"
		done
		[[ "${dir}" == / ]] && break
		dir="$(dirname "${dir}")"
	done
	if [[ -n "${file}" ]]; then
		echo "toolchain file: ${file}"
	else
		: "${RUST_TOOLCHAIN:?no toolchain file and no toolchain input}"
		rustup toolchain install "${RUST_TOOLCHAIN}" --profile minimal --no-self-update
		rustup override set "${RUST_TOOLCHAIN}"
	fi
	# Installs the toolchain of the file when it is missing.
	rustc --version || rustup toolchain install --no-self-update
	rustup component add rustfmt clippy llvm-tools-preview
	rustup show active-toolchain
}

coverage() {
	if [[ ! "${COVERAGE_LINES:-}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
		echo "::error::RUST-TEST-002: the line floor is not a number: '${COVERAGE_LINES:-}'" >&2
		exit 1
	fi
	# One call. A separate "llvm-cov report" leaves out the workspace members.
	local report lines
	report="$(mktemp)"
	cargo llvm-cov --workspace --locked --json --summary-only --output-path "${report}"
	lines="$(jq -r '.data[0].totals.lines | "\(.count) \(.percent)"' "${report}")"
	jq -r '.data[0].files[] | "\(.summary.lines.percent * 100 | round / 100)%  \(.filename)"' "${report}"
	if [[ ! "${lines}" =~ ^[1-9][0-9]*\ [0-9.]+$ ]]; then
		echo "::error::RUST-TEST-002: the coverage report has no lines" >&2
		exit 1
	fi
	echo "line coverage ${lines#* } (floor ${COVERAGE_LINES})"
	if ! awk -v got="${lines#* }" -v min="${COVERAGE_LINES}" 'BEGIN { exit !(got + 0 >= min + 0) }'; then
		echo "::error::RUST-TEST-002: line coverage is below the floor" >&2
		exit 1
	fi
}

semver() {
	local args=()
	rustup toolchain install "${SEMVER_TOOLCHAIN}" --profile minimal --no-self-update
	if [[ -n "${SEMVER_BASELINE:-}" ]]; then
		args+=(--baseline-rev "${SEMVER_BASELINE}")
	fi
	# The tool leaves its baseline in the target directory and then finds every
	# package twice. A fresh directory avoids that.
	CARGO_TARGET_DIR="$(mktemp -d)" RUSTUP_TOOLCHAIN="${SEMVER_TOOLCHAIN}" \
		cargo semver-checks --workspace "${args[@]}"
}

case "${1:-}" in
toolchain) setup_toolchain ;;
fmt) cargo fmt --all --check ;;
clippy) cargo clippy --workspace --all-targets --locked -- -D warnings ;;
coverage) coverage ;;
audit) cargo audit ;;
deny) cargo deny --workspace --locked check ;;
machete) cargo machete ;;
semver) semver ;;
*)
	echo "usage: rust-gate.sh toolchain|fmt|clippy|coverage|audit|deny|machete|semver" >&2
	exit 2
	;;
esac
