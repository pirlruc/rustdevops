#!/usr/bin/env bash
# Run one gate of rust-quality in the current directory.
# Usage: rust-gate.sh toolchain|fmt|clippy|coverage|audit|deny|machete|semver|mutation|miri
#
# Env:
#   RUST_TOOLCHAIN   toolchain for a caller without a toolchain file
#   COVERAGE_LINES   line floor for coverage (RUST-TEST-002)
#   SEMVER_BASELINE  tag or commit to compare with. Empty uses crates.io
#   MUTATION_SCORE   score floor for mutation. 0 reads PROFILE, or uses 70
#   PROFILE          rust profile.thresholds.yml at the pin of the caller, or empty
#   MUTANTS_ARGS     more arguments for cargo mutants, for example -p my-crate
#   MIRI_TOOLCHAIN   dated nightly for miri
#   MIRI_MODULES     space-separated modules that hold unsafe blocks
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

# RUST-TEST-004. score = (caught + timeout) / (caught + timeout + missed)
mutation() {
	local floor="${MUTATION_SCORE:-0}" args=() status=0 caught missed
	if [[ "${floor}" == 0 ]]; then
		floor=70
		if [[ -n "${PROFILE:-}" ]]; then
			floor="$(sed -n 's/^mutation_score_min:[[:space:]]*\([0-9.]*\).*/\1/p' "${PROFILE}")"
		fi
	fi
	if [[ ! "${floor}" =~ ^[0-9]+(\.[0-9]+)?$ ]] || ! awk -v f="${floor}" 'BEGIN { exit !(f > 0 && f <= 100) }'; then
		echo "::error::RUST-TEST-004: the score floor is not a percentage: '${floor}'" >&2
		exit 1
	fi
	read -r -a args <<<"${MUTANTS_ARGS:-}"
	rm -rf mutants.out
	cargo mutants --workspace --colors never --cargo-arg=--locked "${args[@]}" || status=$?
	# 2 means missed mutants and 3 means timeouts. The score judges both.
	if [[ ! "${status}" =~ ^[023]$ ]]; then
		echo "::error::RUST-TEST-004: cargo mutants failed with ${status}" >&2
		exit 1
	fi
	if [[ ! -f mutants.out/outcomes.json ]]; then
		echo "::error::RUST-TEST-004: no mutant was tested" >&2
		exit 1
	fi
	caught="$(jq '.caught + .timeout' mutants.out/outcomes.json)"
	missed="$(jq '.missed' mutants.out/outcomes.json)"
	if [[ $((caught + missed)) -eq 0 ]]; then
		echo "::error::RUST-TEST-004: no mutant was scored" >&2
		exit 1
	fi
	awk -v c="${caught}" -v m="${missed}" -v f="${floor}" 'BEGIN {
		score = 100 * c / (c + m)
		printf "mutation score %.2f (floor %s), %d of %d mutants caught\n", score, f, c, c + m
		exit !(score >= f)
	}' | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" || {
		echo "::error::RUST-TEST-004: the mutation score is below the floor" >&2
		exit 1
	}
}

# RUST-SEC-005. A module without a test passes in Miri, so count the tests.
miri() {
	local modules=() module log passed
	read -r -a modules <<<"${MIRI_MODULES:-}"
	if [[ ${#modules[@]} -eq 0 ]]; then
		echo "::error::RUST-SEC-005: name the modules that hold unsafe blocks" >&2
		exit 1
	fi
	if [[ ! "${MIRI_TOOLCHAIN:-}" =~ ^nightly-[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
		echo "::error::RUST-SEC-005: the toolchain is not a dated nightly: '${MIRI_TOOLCHAIN:-}'" >&2
		exit 1
	fi
	rustup toolchain install "${MIRI_TOOLCHAIN}" --profile minimal --component miri,rust-src --no-self-update
	log="$(mktemp)"
	for module in "${modules[@]}"; do
		cargo "+${MIRI_TOOLCHAIN}" miri test --workspace --locked -- "${module}" | tee "${log}"
		passed="$(awk '/^test result: ok/ { sum += $4 } END { print sum + 0 }' "${log}")"
		if [[ "${passed}" -eq 0 ]]; then
			echo "::error::RUST-SEC-005: no test ran for ${module}" >&2
			exit 1
		fi
		echo "${module}: ${passed} tests passed in Miri"
	done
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
mutation) mutation ;;
miri) miri ;;
*)
	echo "usage: rust-gate.sh toolchain|fmt|clippy|coverage|audit|deny|machete|semver|mutation|miri" >&2
	exit 2
	;;
esac
