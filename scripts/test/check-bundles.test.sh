#!/usr/bin/env bash
# check-bundles.sh accepts only a complete set of bundles.
set -euo pipefail

CHECK="$(cd "$(dirname "$0")/.." && pwd)/check-bundles.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/deb" "${WORK}/rpm" "${WORK}/appimage"
echo x >"${WORK}/deb/app.deb"
: >"${WORK}/rpm/app.rpm"
failed=0

expect() {
	local want="$1" got=pass
	shift
	bash "${CHECK}" "$@" >/dev/null 2>&1 || got=fail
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
[[ "${failed}" -eq 0 ]] && echo "check-bundles tests ok"
exit "${failed}"
