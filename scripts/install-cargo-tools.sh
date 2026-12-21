#!/usr/bin/env bash
# Install release binaries of the cargo tools by checksum (CI-039).
# Usage: install-cargo-tools.sh <tool>...
# The versions are not managed by Dependabot. Change a version and its
# checksum together, and wait 7 days after a release (SC-DEP-006).
set -euo pipefail
# shellcheck source=scripts/fetch-verified.sh
source "$(dirname "$0")/fetch-verified.sh"

DEST="${CARGO_TOOLS_DIR:-${HOME}/.local/bin}"
GITHUB=https://github.com
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

install_tool() {
	local tool="$1" url sum
	case "${tool}" in
	cargo-llvm-cov)
		url=${GITHUB}/taiki-e/cargo-llvm-cov/releases/download/v0.9.4/cargo-llvm-cov-x86_64-unknown-linux-musl.tar.gz
		sum=bbb821cd0a04d712d80a667724b86139373fdf534e51cdbf158ece6d90613267
		;;
	cargo-audit)
		url=${GITHUB}/rustsec/rustsec/releases/download/cargo-audit%2Fv0.23.0/cargo-audit-x86_64-unknown-linux-musl-v0.23.0.tgz
		sum=4f01c74ed84b2dffd0b1d37012a62cdf2a92c96e25bdf8eec7fcc0d4d3eb7811
		;;
	cargo-deny)
		url=${GITHUB}/EmbarkStudios/cargo-deny/releases/download/0.22.3/cargo-deny-0.22.3-x86_64-unknown-linux-musl.tar.gz
		sum=f035cdae94653ba549241b4ef9e442b35649e9f7f5c1ee462381571763a9ff8c
		;;
	cargo-machete)
		url=${GITHUB}/bnjbvr/cargo-machete/releases/download/v0.10.1/cargo-machete-v0.10.1-x86_64-unknown-linux-musl.tar.gz
		sum=785d381985140ffa172246d82089adeb7f2eb9c774d961c48f77a4494023afb5
		;;
	cargo-mutants)
		# The project has no musl build. This one needs glibc 2.39 (Ubuntu 24.04).
		url=${GITHUB}/sourcefrog/cargo-mutants/releases/download/v27.1.0/cargo-mutants-x86_64-unknown-linux-gnu.tar.gz
		sum=dfe6dc37d0342c891d2829b5a695aa57c2d0edecef7e7d0399a30cc6e206411e
		;;
	cargo-semver-checks)
		url=${GITHUB}/obi1kenobi/cargo-semver-checks/releases/download/v0.52.0/cargo-semver-checks-x86_64-unknown-linux-musl.tar.gz
		sum=4fc67b86b97db25d0bb8b0b0b90210cdf59289c19af5b2ab75e1f6b6c2afc771
		;;
	*)
		echo "error: unknown tool ${tool}" >&2
		return 2
		;;
	esac
	fetch_verified "${url}" "${WORK}/${tool}.tgz" "${sum}"
	mkdir -p "${WORK}/${tool}" "${DEST}"
	tar -xzf "${WORK}/${tool}.tgz" -C "${WORK}/${tool}"
	install -m 0755 "$(find "${WORK}/${tool}" -type f -name "${tool}")" "${DEST}/${tool}"
	echo "installed ${tool}"
}

if [[ $# -eq 0 ]]; then
	echo "usage: install-cargo-tools.sh <tool>..." >&2
	exit 2
fi
for name in "$@"; do
	install_tool "${name}"
done
if [[ -n "${GITHUB_PATH:-}" ]]; then
	echo "${DEST}" >>"${GITHUB_PATH}"
fi
