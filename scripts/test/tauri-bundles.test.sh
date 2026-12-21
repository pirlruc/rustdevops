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

expect() {
	local want="$1" got=pass
	shift
	BUNDLE_DIR="$1" BUNDLES="$2" bash "${WORK}/check.sh" >/dev/null 2>&1 || got=fail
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

# A cache that another job can write must not reach a signed build.
for line in "cache: \${{ !inputs.signing && 'npm' || '' }}" "package-manager-cache: \${{ !inputs.signing }}"; do
	grep -qF " ${line}" "${WORKFLOW}" || {
		echo "FAIL ${WORKFLOW} has no '${line}'"
		failed=1
	}
done

# Another job can write the npm cache, so a signed build must not restore it.
if ! grep -qF "cache: \${{ !inputs.signing && 'npm' || '' }}" "${WORKFLOW}" ||
	! grep -qF "package-manager-cache: false" "${WORKFLOW}"; then
	echo "FAIL a signed build restores the npm cache"
	failed=1
fi
[[ "${failed}" -eq 0 ]] && echo "tauri bundle tests ok"
exit "${failed}"
