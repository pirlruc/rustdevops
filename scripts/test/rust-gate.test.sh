#!/usr/bin/env bash
# Inject one fault at a time into the workspace fixture. Each gate must pass on
# the clean fixture and fail on its fault. Needs cargo and the cargo tools.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GATE="${ROOT}/scripts/rust-gate.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
unset RUSTUP_TOOLCHAIN
failed=0

# expect pass|fail <name> <gate> [fault command run inside the copy] [line floor]
expect() {
	local want="$1" name="$2" gate="$3" fault="${4:-:}" floor="${5-95}" got=pass
	local dir="${WORK}/${name}"
	cp -R "${ROOT}/fixtures/workspace" "${dir}"
	rm -rf "${dir}/target"
	(cd "${dir}" && eval "${fault}")
	(cd "${dir}" && COVERAGE_LINES="${floor}" bash "${GATE}" "${gate}") >"${dir}.log" 2>&1 || got=fail
	if [[ "${got}" == "${want}" ]]; then
		echo "ok   ${name}"
	else
		echo "FAIL ${name}: want ${want}, got ${got}"
		tail -n 20 "${dir}.log"
		failed=1
	fi
}

for gate in fmt clippy coverage doctest audit deny machete; do
	expect pass "clean-${gate}" "${gate}"
done
expect fail fmt-member fmt "printf 'pub fn  spaced(){}\n' >>member/src/lib.rs"
expect fail clippy-member clippy "printf 'pub fn unused_arg() { let x = 1; }\n' >>member/src/lib.rs"
expect fail test-member coverage "sed -i 's/, 3);/, 4);/' member/src/lib.rs"
expect fail coverage-member coverage "printf 'pub fn idle(v: i32) -> i32 {\n    v\n}\n' >>member/src/lib.rs"
expect fail coverage-no-floor coverage ":" ""
# RUST-TEST-001. llvm-cov on stable runs no doctest, so the doctest gate does.
expect fail doctest-broken doctest "printf '/// \x60\x60\x60\n/// assert_eq!(member::add(1, 1), 3);\n/// \x60\x60\x60\npub fn documented() {}\n' >>member/src/lib.rs"
expect pass doctest-no-library doctest "rm -rf src member Cargo.lock && printf '[package]\nname = \"app\"\nversion = \"0.1.0\"\nedition = \"2021\"\n' >Cargo.toml && mkdir src && echo 'fn main() {}' >src/main.rs"
grep -q 'no library target' "${WORK}/doctest-no-library.log" || {
	echo "FAIL doctest-no-library: the skip is not reported"
	failed=1
}
# RUST-SEC-001. An unsafe block states its invariant.
expect fail clippy-unsafe-comment clippy "sed -i '/SAFETY/d' member/src/raw.rs; test \"\$(grep -c SAFETY member/src/raw.rs)\" = 0"
expect fail coverage-no-code coverage ": >src/lib.rs; : >member/src/lib.rs"
expect fail stale-lock clippy "sed -i 's/^version = \"0.1.0\"/version = \"0.2.0\"/' Cargo.toml"
# smallvec 1.6.0 has RUSTSEC-2021-0003.
expect fail advisory audit "printf '\n[[package]]\nname = \"smallvec\"\nversion = \"1.6.0\"\nsource = \"registry+https://github.com/rust-lang/crates.io-index\"\n' >>Cargo.lock"
expect fail unused-dependency machete "sed -i 's/member::add(value, value)/value * 2/' src/lib.rs"
expect fail license deny "sed -i 's/license = \"MIT\"/license = \"GPL-3.0-only\"/' member/Cargo.toml"

# A floor of 0 reads the pinned profile, or uses 95. The fault leaves about 80%.
idle="printf 'pub fn idle(v: i32) -> i32 {\n    v\n}\n' >>member/src/lib.rs"
expect pass coverage-default coverage ":" 0
expect fail coverage-default-fault coverage "${idle}" 0
expect fail coverage-over-100 coverage ":" 101
echo 'statement_coverage: 10  # test' >"${WORK}/profile.yml"
PROFILE="${WORK}/profile.yml" expect pass coverage-profile coverage "${idle}" 0
PROFILE="${WORK}/profile.yml" expect fail coverage-input-wins coverage "${idle}" 95
echo 'other: 1' >"${WORK}/profile.yml"
PROFILE="${WORK}/profile.yml" expect fail coverage-profile-without-key coverage ":" 0

# RUST-BUILD-001. rust-version of every member equals the toolchain file.
version="$(rustc --version | cut -d' ' -f2)"
same="sed -i 's/^rust-version.*/rust-version = \"${version%.*}\"/' Cargo.toml member/Cargo.toml"
file="${same}; printf '[toolchain]\nchannel = \"${version}\"\n' >rust-toolchain.toml"
expect pass msrv-equal msrv "${file}"
expect pass msrv-plain-file msrv "${same}; echo ${version} >rust-toolchain"
expect fail msrv-member msrv "${file}; sed -i 's/^rust-version.*/rust-version = \"1.70\"/' member/Cargo.toml"
expect fail msrv-missing msrv "${file}; sed -i '/^rust-version/d' member/Cargo.toml"
expect fail msrv-no-file msrv "${same}"
expect fail msrv-channel-name msrv "${same}; echo stable >rust-toolchain"

# The baseline is the commit before the change.
commit='git init -q . && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base'
export SEMVER_BASELINE=HEAD
expect pass semver-same semver "${commit}"
expect fail semver-break semver "${commit}; sed -i 's/pub fn double/pub fn twice/' src/lib.rs"

# The toolchain file wins over the input. An empty input needs a file.
RUST_TOOLCHAIN=0.0.0 expect pass toolchain-file toolchain "printf '[toolchain]\nchannel = \"%s\"\n' \"\$(rustc --version | cut -d' ' -f2)\" >rust-toolchain.toml"
RUST_TOOLCHAIN='' expect fail toolchain-none toolchain

export MIRI_TOOLCHAIN=nightly-2026-12-12
MIRI_MODULES=raw expect pass miri-clean miri
MIRI_MODULES=raw expect fail miri-undefined-behaviour miri "sed -i 's/as_ptr()/as_ptr().add(9)/' member/src/raw.rs"
MIRI_MODULES='raw nothing' expect fail miri-no-test miri
MIRI_MODULES='' expect fail miri-no-module miri
MIRI_MODULES=raw MIRI_TOOLCHAIN=nightly expect fail miri-floating-toolchain miri

# A list on several lines keeps every entry (RDO-COMPLETE-001).
MIRI_MODULES=$'raw\nnothing' expect fail miri-second-line miri
MUTANTS_ARGS=$'-p member\n-f none.rs' expect fail mutation-second-line mutation

# Code behind a feature is checked with CARGO_FEATURES. Without it, a warning names the feature.
gated="printf '\n[features]\nextra = []\n' >>member/Cargo.toml"
hidden="${gated}; printf '\n#[cfg(feature = \"extra\")]\npub fn gated() -> i32 {\n    \"text\"\n}\n' >>member/src/lib.rs"
expect pass features-warning clippy "${hidden}"
grep -q '::warning::.*member/extra' "${WORK}/features-warning.log" || {
	echo "FAIL features-warning: no warning names member/extra"
	failed=1
}
expect pass features-no-warning clippy
if grep -q '::warning::' "${WORK}/features-no-warning.log"; then
	echo "FAIL features-no-warning: a workspace without features has a warning"
	failed=1
fi
CARGO_FEATURES=all expect pass features-clean clippy "${gated}"
for gate in clippy coverage mutation; do
	CARGO_FEATURES=all expect fail "features-all-${gate}" "${gate}" "${hidden}"
done
CARGO_FEATURES=$'\nmember/extra' expect fail features-list clippy "${hidden}"
CARGO_FEATURES=member/none expect fail features-unknown clippy "${gated}"
CARGO_FEATURES=all expect pass features-deny deny "${gated}"
CARGO_FEATURES=all MIRI_MODULES=raw expect fail features-miri miri "${hidden}"

weak="sed -i 's/assert_eq!(add(1, 2), 3);/add(1, 2);/; s/pub mod raw;//' member/src/lib.rs"
expect pass mutation-clean mutation
MUTANTS_ARGS='-p member' expect fail mutation-weak-test mutation "${weak}"
MUTATION_SCORE=101 expect fail mutation-bad-floor mutation
MUTANTS_ARGS='-f none.rs' expect fail mutation-nothing mutation
expect fail mutation-broken-test mutation "sed -i 's/, 3);/, 4);/' member/src/lib.rs"
echo 'mutation_score_min: 100  # test' >"${WORK}/profile.yml"
PROFILE="${WORK}/profile.yml" expect pass mutation-profile mutation
echo 'other: 1' >"${WORK}/profile.yml"
PROFILE="${WORK}/profile.yml" expect fail mutation-profile-without-key mutation

exit "${failed}"
