#!/usr/bin/env bash
# Run one gate of rust-quality in the current directory.
# Usage: rust-gate.sh toolchain|msrv|fmt|clippy|coverage|doctest|audit|deny|machete|semver|mutation|miri
#
# Env:
#   RUST_TOOLCHAIN   toolchain for a caller without a toolchain file
#   COVERAGE_LINES   line floor for coverage. 0 reads PROFILE, or uses 95 (RUST-TEST-002)
#   SEMVER_BASELINE  tag or commit to compare with. Empty uses crates.io
#   MUTATION_SCORE   score floor for mutation. 0 reads PROFILE, or uses 70
#   PROFILE          rust profile.thresholds.yml at the pin of the caller, or empty
#   MUTANTS_ARGS     more arguments for cargo mutants, for example -p my-crate
#   MIRI_TOOLCHAIN   dated nightly for miri
#   MIRI_MODULES     modules that hold unsafe blocks
#   CARGO_FEATURES   "all", a list such as "member/extra other", or empty for the default features
# A list takes spaces and line breaks.
set -euo pipefail

# cargo-semver-checks 0.52.0 needs rustc 1.93 or later, for any MSRV.
SEMVER_TOOLCHAIN=1.93.0

# Split a list on spaces and line breaks into the array named by $1.
read_list() {
	read -r -d '' -a "$1" <<<"${2:-}" || true
}

# Feature arguments for cargo, from CARGO_FEATURES (RDO-FEATURES-001).
FEATURES=()
read_list wanted "${CARGO_FEATURES:-}"
if [[ "${wanted[*]:-}" == all ]]; then
	FEATURES=(--all-features)
elif [[ ${#wanted[@]} -gt 0 ]]; then
	FEATURES=(--features "$(printf '%s\n' "${wanted[@]}" | paste -sd, -)")
fi

# Without CARGO_FEATURES, name each feature of a member that the default set leaves off.
warn_features() {
	local off set="${CARGO_FEATURES:-}"
	[[ -z "${set//[[:space:]]/}" ]] || return 0
	off="$(cargo metadata --no-deps --format-version 1 | jq -r '
		.workspace_members as $members | .packages[] | select(.id as $id | $members | index($id))
		| .name as $name | (.features.default // []) as $on
		| .features | keys[] | select(. != "default" and (($on | index(.)) | not)) | "\($name)/\(.)"')"
	if [[ -n "${off}" ]]; then
		echo "::warning::RUST-BUILD-001: these features are not checked: $(tr '\n' ' ' <<<"${off}")Set cargo_features" >&2
	fi
}

# Print the toolchain file of the caller, or nothing. rustup reads it from the
# current directory or a parent.
toolchain_file() {
	local dir="${PWD}"
	while true; do
		for name in rust-toolchain.toml rust-toolchain; do
			if [[ -f "${dir}/${name}" ]]; then
				echo "${dir}/${name}"
				return
			fi
		done
		[[ "${dir}" == / ]] && return
		dir="$(dirname "${dir}")"
	done
}

# Print a score floor.
# Usage: read_floor <guardrail> <input> <key in PROFILE> <org default>
read_floor() {
	local floor="$2"
	if [[ "${floor}" == 0 ]]; then
		floor="$4"
		if [[ -n "${PROFILE:-}" ]]; then
			floor="$(sed -n "s/^$3:[[:space:]]*\([0-9.]*\).*/\1/p" "${PROFILE}")"
		fi
	fi
	if [[ ! "${floor}" =~ ^[0-9]+(\.[0-9]+)?$ ]] || ! awk -v f="${floor}" 'BEGIN { exit !(f > 0 && f <= 100) }'; then
		echo "::error::$1: the floor is not a percentage: '${floor}'" >&2
		return 1
	fi
	echo "${floor}"
}

# RUST-BUILD-001. The toolchain file of the caller wins.
setup_toolchain() {
	local file
	file="$(toolchain_file)"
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

# RUST-BUILD-001. The minimum version is the one that the gates compile with.
msrv() {
	local file channel wrong
	file="$(toolchain_file)"
	if [[ -z "${file}" ]]; then
		echo "::error::RUST-BUILD-001: no toolchain file to compare rust-version with" >&2
		exit 1
	fi
	channel="$(sed -n 's/^[[:space:]]*channel[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "${file}")"
	# The old format of rust-toolchain has only the version.
	[[ -n "${channel}" ]] || channel="$(tr -d '[:space:]' <"${file}")"
	if [[ ! "${channel}" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
		echo "::error::RUST-BUILD-001: ${file} names no version: '${channel}'" >&2
		exit 1
	fi
	# 1.89 and 1.89.0 are equal.
	wrong="$(cargo metadata --no-deps --format-version 1 | jq -r --arg want "${channel}" '
		def full: if . == null then "none" elif test("^[0-9]+\\.[0-9]+$") then . + ".0" else . end;
		.packages[] | select((.rust_version | full) != ($want | full)) | "\(.name): \(.rust_version // "none")"')"
	if [[ -n "${wrong}" ]]; then
		echo "::error::RUST-BUILD-001: rust-version is not ${channel}, the version in ${file}" >&2
		echo "${wrong}" >&2
		exit 1
	fi
	echo "rust-version is ${channel} in every package"
}

coverage() {
	local floor
	floor="$(read_floor RUST-TEST-002 "${COVERAGE_LINES:-}" statement_coverage 95)" || exit 1
	# One call. A separate "llvm-cov report" leaves out the workspace members.
	local report lines
	report="$(mktemp)"
	cargo llvm-cov --workspace --locked "${FEATURES[@]}" --json --summary-only --output-path "${report}"
	lines="$(jq -r '.data[0].totals.lines | "\(.count) \(.percent)"' "${report}")"
	jq -r '.data[0].files[] | "\(.summary.lines.percent * 100 | round / 100)%  \(.filename)"' "${report}"
	if [[ ! "${lines}" =~ ^[1-9][0-9]*\ [0-9.]+$ ]]; then
		echo "::error::RUST-TEST-002: the coverage report has no lines" >&2
		exit 1
	fi
	echo "line coverage ${lines#* } (floor ${floor})"
	if ! awk -v got="${lines#* }" -v min="${floor}" 'BEGIN { exit !(got + 0 >= min + 0) }'; then
		echo "::error::RUST-TEST-002: line coverage is below the floor" >&2
		exit 1
	fi
}

# RUST-TEST-001. cargo llvm-cov on stable runs no doctest, so run them here.
doctest() {
	local libraries
	libraries="$(cargo metadata --no-deps --format-version 1 | jq '[
		.workspace_members as $members | .packages[] | select(.id as $id | $members | index($id))
		| .targets[] | select(any(.kind[]; IN("lib", "rlib", "dylib", "proc-macro")))] | length')"
	if [[ "${libraries}" -eq 0 ]]; then
		echo "RUST-TEST-001: the workspace has no library target, so it has no doctest to run"
		return 0
	fi
	cargo test --doc --workspace --locked "${FEATURES[@]}"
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
	local floor args=() status=0 caught missed
	floor="$(read_floor RUST-TEST-004 "${MUTATION_SCORE:-0}" mutation_score_min 70)" || exit 1
	read_list args "${MUTANTS_ARGS:-}"
	rm -rf mutants.out
	cargo mutants --workspace --colors never --cargo-arg=--locked "${FEATURES[@]}" "${args[@]}" || status=$?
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
	read_list modules "${MIRI_MODULES:-}"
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
		cargo "+${MIRI_TOOLCHAIN}" miri test --workspace --locked "${FEATURES[@]}" -- "${module}" | tee "${log}"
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
msrv) msrv ;;
fmt) cargo fmt --all --check ;;
clippy)
	warn_features
	# RUST-SEC-001: on top of the caller's lints, each unsafe block names its invariant.
	cargo clippy --workspace --all-targets --locked "${FEATURES[@]}" -- -D warnings -W clippy::undocumented_unsafe_blocks
	;;
coverage) coverage ;;
doctest) doctest ;;
audit) cargo audit ;;
deny) cargo deny --workspace --locked "${FEATURES[@]}" check ;;
machete) cargo machete ;;
semver) semver ;;
mutation) mutation ;;
miri) miri ;;
*)
	echo "usage: rust-gate.sh toolchain|msrv|fmt|clippy|coverage|doctest|audit|deny|machete|semver|mutation|miri" >&2
	exit 2
	;;
esac
