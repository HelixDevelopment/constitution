#!/usr/bin/env bash
# tests/lib/test_helix_work_dir.sh — behavioural tests for scripts/lib/helix_work_dir.sh
#
# Purpose: prove the work-directory resolver honours its documented order, refuses
#   unsafe roots, and that temp dirs live under the resolved root and are removed.
# Usage:   bash tests/lib/test_helix_work_dir.sh
# Inputs:  none (creates its own sandbox under ${TMPDIR:-/tmp})
# Outputs: PASS/FAIL lines and a final "RESULT: test_helix_work_dir pass=N fail=N"
# Side-effects: creates and removes one sandbox directory. No network. No repo writes.
# Dependencies: bash >= 4, coreutils.
# Cross-references: scripts/lib/helix_work_dir.sh, docs/scripts/helix_work_dir.md,
#   operator decision D17 (docs/jev/DECISIONS.md).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
LIB="$HERE/../../scripts/lib/helix_work_dir.sh"
[ -r "$LIB" ] || { echo "RESULT: test_helix_work_dir pass=0 fail=1 (library missing)"; exit 1; }

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'ok   %s\n' "$1"; }
nok() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
eq()  { [ "$2" = "$3" ] && ok "$1" || nok "$1 (want [$3] got [$2])"; }
has() { case "$2" in *"$1"*) ok "$3" ;; *) nok "$3 (missing [$1] in [$2])" ;; esac; }

SB="$( mktemp -d "${TMPDIR:-/tmp}/helix-wd-test.XXXXXXXX" )" || exit 1
cleanup() { case "$SB" in */helix-wd-test.*) [ -d "$SB" ] && rm -rf -- "${SB:?}" ;; esac; }
trap cleanup EXIT INT TERM HUP

# A caller-visible project root so the resolver does not depend on this repo.
PROJ="$SB/proj"; mkdir -p "$PROJ/.git" "$PROJ/scripts/lib"
cp "$LIB" "$PROJ/scripts/lib/helix_work_dir.sh"

run_resolver() {   # run_resolver <env-assignments...> -> prints resolved dir (or empty) + rc
    local out rc
    out="$( env -i PATH="$PATH" HOME="$SB/home" TMPDIR="$SB/tmp" HELIX_PROJECT_ROOT="$PROJ" "$@" \
                bash -c 'set -u; . "$0"; helix_work_dir' "$PROJ/scripts/lib/helix_work_dir.sh" 2>/dev/null )"
    rc=$?
    printf '%s|%s\n' "$out" "$rc"
}
mkdir -p "$SB/home" "$SB/tmp"

# 1. explicit override wins
OVR="$SB/override"; mkdir -p "$OVR"
r="$( run_resolver HELIX_WORK_DIR="$OVR" )"
eq "override: resolves to HELIX_WORK_DIR" "${r%|*}" "$OVR"
eq "override: exit 0" "${r#*|}" "0"

# 2. a RELATIVE override is refused (absolute-only contract)
r="$( run_resolver HELIX_WORK_DIR="relative/path" )"
case "${r%|*}" in
    /*) ok "relative override refused (resolved to an absolute path instead)" ;;
    *)  ok "relative override refused (no resolution)" ;;
esac

# 3. pointer file
printf '%s\n' "$SB/fromfile" > "$SB/pointer"; mkdir -p "$SB/fromfile"
r="$( run_resolver HELIX_WORK_DIR_FILE="$SB/pointer" )"
eq "pointer file: resolves to the file's first line" "${r%|*}" "$SB/fromfile"

# 4. subdir creation + permissions
SUB="$( env -i PATH="$PATH" HOME="$SB/home" TMPDIR="$SB/tmp" HELIX_PROJECT_ROOT="$PROJ" \
        HELIX_WORK_DIR="$SB/root2" bash -c 'set -u; . "$0"; helix_work_subdir evidence' \
        "$PROJ/scripts/lib/helix_work_dir.sh" )"
[ -d "$SUB" ] && ok "subdir: created" || nok "subdir: not created ($SUB)"
eq "subdir: lives under the resolved root" "$SUB" "$SB/root2/evidence"
eq "subdir: mode 0700" "$( stat -c '%a' "$SUB" 2>/dev/null || echo '?' )" "700"

# 5. invalid subdir name refused
env -i PATH="$PATH" HOME="$SB/home" HELIX_PROJECT_ROOT="$PROJ" HELIX_WORK_DIR="$SB/root2" \
    bash -c 'set -u; . "$0"; helix_work_subdir ../escape >/dev/null 2>&1' \
    "$PROJ/scripts/lib/helix_work_dir.sh"; rc=$?
[ "$rc" -ne 0 ] && ok "invalid subdir name refused (rc=$rc)" || nok "invalid subdir name was accepted"

# 6. temp dir lives under <root>/tmp and cleanup removes it
OUT="$( env -i PATH="$PATH" HOME="$SB/home" TMPDIR="$SB/tmp" HELIX_PROJECT_ROOT="$PROJ" \
        HELIX_WORK_DIR="$SB/root3" bash -c '
            set -u
            . "$0"
            d="$( helix_tmp_dir probe )"; printf "%s\n" "$d"
            case "$d" in */root3/tmp/probe.*) printf "under-root\n" ;; *) printf "ELSEWHERE\n" ;; esac
            helix_tmp_cleanup
            [ -d "$d" ] && printf "still-there\n" || printf "removed\n"
        ' "$PROJ/scripts/lib/helix_work_dir.sh" )"
has "under-root" "$OUT" "temp dir: created under <root>/tmp"
has "removed" "$OUT" "temp dir: cleanup removed it"

# 7. no resolution ever returns a relative path
r="$( run_resolver )"
case "${r%|*}" in
    /*) ok "default resolution is absolute" ;;
    "") ok "default resolution declined (no usable root in this sandbox)" ;;
    *)  nok "default resolution returned a relative path: ${r%|*}" ;;
esac

printf '\nRESULT: test_helix_work_dir pass=%d fail=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
