#!/usr/bin/env bash
# CI-022: a caller without guardrails_token gets the fallback numbers of
# rust-gate.sh. Each one must equal its key in the pinned rust profile.
# Usage: bash scripts/test/profile-drift.sh   (from the root, with docs/guardrails checked out)
set -euo pipefail

PROFILE=docs/guardrails/rust/profile.thresholds.yml
GATE=scripts/rust-gate.sh
status=0
checked=0
# read_floor <guardrail> "<input>" <key> <fallback>
while read -r key fallback; do
	checked=$((checked + 1))
	want="$(sed -n "s/^${key}:[[:space:]]*\([0-9.]*\).*/\1/p" "${PROFILE}")"
	if [[ "${want}" != "${fallback}" ]]; then
		echo "::error::CI-022: ${GATE}: ${key} falls back to ${fallback}, the profile says ${want:-nothing}" >&2
		status=1
	fi
done < <(sed -n 's/.*read_floor [A-Z0-9-]* "[^"]*" \([a-z_]*\) \([0-9.]*\)).*/\1 \2/p' "${GATE}")
if [[ "${checked}" -eq 0 ]]; then
	echo "::error::CI-022: no fallback was found in ${GATE}, so nothing was compared" >&2
	exit 1
fi
[[ "${status}" -eq 0 ]] && echo "profile drift: ${checked} fallbacks equal ${PROFILE}"
exit "${status}"
