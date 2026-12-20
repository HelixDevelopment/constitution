#!/usr/bin/env bash
# Measures the §11.4.288 amendment note (3)(a) retirement test in throwaway repositories.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
BASE="${1:?scratch base}"
T="$(mktemp -d "$BASE/cherry.XXXXXX")" || exit 2
trap 'rm -rf "${T:?}"' EXIT
g() { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main -c commit.gpgsign=false "$@"; }
cd "$T" && g init -q up && cd up
echo a >a; g add a; g commit -qm u1; U1=$(git rev-parse HEAD)
cd "$T" && g clone -q up fork && cd fork
echo fix >>a; g commit -qam f1; F1=$(git rev-parse HEAD)
cd "$T/up"; echo b >b; g add b; g commit -qm u2
cd "$T/fork"; g fetch -q origin; g branch -q upmain origin/main
# contribution branch: current upstream base + cherry-pick of f1 (same patch)
g checkout -q -b contrib upmain; g cherry-pick "$F1" >/dev/null
# adapted contribution branch: same fix adapted to the newer base (different patch text)
g checkout -q -b contrib_adapted upmain; echo fix-adapted >>a; g commit -qam f1-adapted
echo "### case 1: contribution = upstream u2 + cherry-pick of f1"
echo '$ git cherry -v main contrib            # round-2 text: no <limit>'; git cherry -v main contrib | sed 's/[0-9a-f]\{40\}/<sha>/'
BASEC=$(git merge-base contrib upmain)
echo '$ git cherry -v main contrib <base>     # round-3 text: <base> = git merge-base contrib <upstream>/main'; git cherry -v main contrib "$BASEC" | sed 's/[0-9a-f]\{40\}/<sha>/'
echo "### case 2: fix adapted to the newer base (different patch-id)"
BASEA=$(git merge-base contrib_adapted upmain)
echo '$ git cherry -v main contrib_adapted <base>'; git cherry -v main contrib_adapted "$BASEA" | sed 's/[0-9a-f]\{40\}/<sha>/'
echo "### case 3: control - a contribution commit that is NOT on the fork's main at all"
g checkout -q -b contrib_lost upmain; echo lost >c; g add c; g commit -qm lost-work
BASEL=$(git merge-base contrib_lost upmain)
echo '$ git cherry -v main contrib_lost <base>'; git cherry -v main contrib_lost "$BASEL" | sed 's/[0-9a-f]\{40\}/<sha>/'
echo "### case 4: the §9.2 fallback for a '+' commit - bundle the contribution branch, verify it, record its sha256"
g bundle create "$T/contrib_adapted.bundle" contrib_adapted 2>/dev/null
echo '$ git bundle verify contrib_adapted.bundle'; g bundle verify "$T/contrib_adapted.bundle" 2>&1 | sed "s#$T/##; s/[0-9a-f]\{40\}/<sha>/"; echo "rc=${PIPESTATUS[0]}"
echo "sha256 recorded: $(sha256sum "$T/contrib_adapted.bundle" | cut -c1-16)... (64 hex in the real record)"
echo '$ git clone <bundle> restored && git -C restored log --oneline -1   # the commit is recoverable'
g clone -q "$T/contrib_adapted.bundle" "$T/restored" -b contrib_adapted 2>&1; git -C "$T/restored" log --format=%s -1
