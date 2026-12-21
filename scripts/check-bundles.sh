#!/usr/bin/env bash
# Fail when a requested Tauri bundle was not built (CI-035).
# Usage: check-bundles.sh <bundle directory> <comma-separated types>
set -euo pipefail

dir="$1"
IFS=', ' read -r -a types <<<"$2"
if [[ ${#types[@]} -eq 0 ]]; then
	echo "::error::no bundle type was requested" >&2
	exit 1
fi
status=0
for type in "${types[@]}"; do
	case "${type}" in
	deb | rpm) pattern="*.${type}" ;;
	appimage) pattern="*.AppImage" ;;
	*)
		echo "::error::unknown Linux bundle type ${type}" >&2
		exit 2
		;;
	esac
	found="$(find "${dir}/${type}" -maxdepth 1 -type f -name "${pattern}" -size +0 2>/dev/null || true)"
	if [[ -z "${found}" ]]; then
		echo "::error::no ${pattern} in ${dir}/${type}" >&2
		status=1
	else
		echo "${found}"
	fi
done
exit "${status}"
