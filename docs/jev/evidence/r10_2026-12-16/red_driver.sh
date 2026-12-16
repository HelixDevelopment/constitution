#!/usr/bin/env bash
# red_driver.sh <scripts-commit> <tests-commit> <label> <test file> [case ids...]   (case ids only for the adaptive suite)
# Reproducible RED driver (round 9). Builds a throw-away mini repository under a mktemp dir from `git archive`:
#   tests/jev      at <tests-commit>   (the NEW tests)
#   scripts/jev    at <scripts-commit> (the OLD, pre-fix scripts)
# then runs only the listed cases of <test file> there, without the mutant table, and prints one RED log. A case that fails here
# on the old scripts and passes on the new ones is a RED test (§11.4.115); a case that passes on both is NOT RED (it pins a
# behaviour that was already right, or a mutant) and the README says so. Live suite never runs; no network; nothing is written
# outside the mktemp dir. Needs: git, tar, bash, jq, python3. Run from anywhere inside the repository.
set -uo pipefail
[ "$#" -ge 4 ] || { echo "usage: red_driver.sh <scripts-commit> <tests-commit> <label> <test file> [case ids...]" >&2; exit 2; }
SC="$1"; TC="$2"; LABEL="$3"; TF="$4"; shift 4
REPO="$(git rev-parse --show-toplevel)" || exit 2
W="$(mktemp -d)" || exit 2
case "$W" in /tmp/*|/var/tmp/*|"${TMPDIR:-/tmp}"/*|/mnt/*) ;; *) echo "refusing odd scratch dir $W" >&2; exit 2 ;; esac
trap 'rm -rf -- "${W:?}"' EXIT
git -C "$REPO" archive "$TC" tests/jev | tar -x -C "$W" || exit 2
git -C "$REPO" archive "$SC" scripts/jev | tar -x -C "$W" || exit 2
echo "# RED run: label=$LABEL scripts=$(git -C "$REPO" rev-parse --short "$SC") tests=$(git -C "$REPO" rev-parse --short "$TC") file=$TF cases=$*"
if [ "$#" -gt 0 ]; then export JEV_ADAPTIVE_CASES="$*" JEV_ADAPTIVE_SKIP_MUTANTS=1; fi
nice -n 10 bash "$W/tests/jev/$TF" 2>&1 | grep -vE '^ok [0-9]+ - '
exit "${PIPESTATUS[0]}"
