#!/usr/bin/env bash
# Every workflow that checks out the scripts at devops_ref refuses a branch name first
# (CI-034). The test runs the step of each workflow, not a copy of it.
set -euo pipefail
cd "$(dirname "$0")/../.."

STEP="Require an immutable devops_ref (CI-034)"
SHA=0123456789abcdef0123456789abcdef01234567
failed=0

# The script of the step: the lines below "run: |" up to the next empty line.
guard() {
	awk -v step="- name: ${STEP}" 'index($0, step) { found = 1 } found && /^ *$/ { exit } body { print } found && /run: \|/ { body = 1 }' "$1"
}

# expect pass|fail <workflow> <repository> <ref>
expect() {
	local got=pass
	REPO="$3" REF="$4" bash -c "$(guard "$2")" >/dev/null 2>&1 || got=fail
	if [[ "${got}" != "$1" ]]; then
		echo "FAIL $2: '$4' from $3: want $1, got ${got}"
		failed=1
	fi
}

count=0
for file in .github/workflows/*.yml; do
	grep -q 'ref: .*inputs\.devops_ref' "${file}" || continue
	count=$((count + 1))
	step="$(grep -n -m 1 -F "${STEP}" "${file}" | cut -d: -f1 || true)"
	checkout="$(grep -n -m 1 'ref: .*inputs\.devops_ref' "${file}" | cut -d: -f1 || true)"
	if [[ -z "${step}" || "${step}" -gt "${checkout}" ]]; then
		echo "FAIL ${file}: no check before the checkout"
		failed=1
		continue
	fi
	for ref in "${SHA}" 1.10.0; do expect pass "${file}" someone/app "${ref}"; done
	for ref in "" main feature-x 0123456 1.10 1.x.0 "${SHA}0" refs/heads/main 1.10.0-rc; do
		expect fail "${file}" someone/app "${ref}"
	done
	expect pass "${file}" pirlruc/rustdevops ""
	expect fail "${file}" pirlruc/rustdevops main
done
if [[ "${count}" -eq 0 ]]; then
	echo "FAIL no workflow has the input devops_ref"
	failed=1
fi
[[ "${failed}" -eq 0 ]] && echo "devops_ref guard ok (${count} workflows)"
exit "${failed}"
