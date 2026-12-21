#!/usr/bin/env bash
# The bundle step of tauri-build.yml accepts only a complete set of bundles.
# The test runs the step from the workflow file, so the two cannot differ.
set -euo pipefail

WORKFLOW="$(cd "$(dirname "$0")/../.." && pwd)/.github/workflows/tauri-build.yml"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
awk '/- name: / { on = 0 } /- name: Require every requested bundle/ { step = 1 } on { sub(/^ {10}/, ""); print } step && /run: \|/ { on = 1; step = 0 }' \
	"${WORKFLOW}" >"${WORK}/check.sh"
grep -q BUNDLE_DIR "${WORK}/check.sh" || {
	echo "FAIL the bundle step is not in ${WORKFLOW}"
	exit 1
}
mkdir -p "${WORK}/deb" "${WORK}/rpm" "${WORK}/appimage"
echo x >"${WORK}/deb/app.deb"
: >"${WORK}/rpm/app.rpm"
failed=0

# expect pass|fail <bundle directory> <bundles> [signing]
expect() {
	local want="$1" got=pass
	shift
	BUNDLE_DIR="$1" BUNDLES="$2" SIGNING="${3:-false}" bash "${WORK}/check.sh" >/dev/null 2>&1 || got=fail
	if [[ "${got}" != "${want}" ]]; then
		echo "FAIL want ${want}, got ${got}: $*"
		failed=1
	fi
}
expect pass "${WORK}" deb
expect fail "${WORK}" "deb,rpm"
expect fail "${WORK}" appimage
expect fail "${WORK}" ""
expect fail "${WORK}" msi
expect fail "${WORK}/missing" deb
expect fail "${WORK}" $'deb\nrpm'
expect fail "${WORK}" $'deb,\nappimage\n'
expect pass "${WORK}" $'deb\n'

# The Tauri CLI signs nothing, and succeeds, when the updater is not enabled.
expect fail "${WORK}" deb true
: >"${WORK}/deb/app.deb.sig"
expect fail "${WORK}" deb true
echo x >"${WORK}/deb/app.deb.sig"
expect pass "${WORK}" deb true
echo x >"${WORK}/rpm/app.rpm"
expect fail "${WORK}" "deb rpm" true
# Each bundle needs its own signature.
echo x >"${WORK}/deb/other.deb"
expect fail "${WORK}" deb true
expect pass "${WORK}" deb

# The stand-in signs only with the key.
# The stand-in signs only with the key. A stub answers for cargo.
command -v node >/dev/null || {
	echo "FAIL node is not on PATH"
	exit 1
}
mkdir "${WORK}/bin" "${WORK}/app"
printf '#!/bin/sh\necho "cargo stub"\n' >"${WORK}/bin/cargo"
chmod +x "${WORK}/bin/cargo"
cp "${WORKFLOW%/.github/*}/fixtures/tauri/tauri.js" "${WORK}/app/tauri.js"
out="${WORK}/app/src-tauri/target/release/bundle"
stand_in() { (cd "${WORK}/app" && PATH="${WORK}/bin:${PATH}" node tauri.js build --bundles deb -- --locked >/dev/null); }
stand_in
expect fail "${out}" deb true
TAURI_SIGNING_PRIVATE_KEY=x stand_in
expect pass "${out}" deb true

# A cache that another job can write must not reach a signed build.
for line in "cache: \${{ !inputs.signing && 'npm' || '' }}" "package-manager-cache: \${{ !inputs.signing }}"; do
	grep -qF " ${line}" "${WORKFLOW}" || {
		echo "FAIL ${WORKFLOW} has no '${line}'"
		failed=1
	}
done
[[ "${failed}" -eq 0 ]] && echo "tauri bundle tests ok"
exit "${failed}"
