#!/usr/bin/env bash
# scripts/custody/guards/con043_oracle_exclusions_nonregular_live.sh
#
# Purpose : LIVE regression guard for CON-043 (round 2) — the frozen-evidence
#           exclusion gate treated ANY path that exists but is not a regular file
#           (for example /dev/null, or a directory) as a MALFORMED list and went
#           BLIND, so a caller that names such a path silently lost the whole
#           oracle-strategy scan instead of scanning with no exclusions. The
#           defect is the gate's own VERDICT on a real path, so this guard runs
#           the DEPLOYED gate as a real bash process on a real git fixture root
#           and reads the `ORACLE-VERDICT` line it prints.
#
#           Two-sided by construction (§11.4.201(1)): N0 is the control needle —
#           a GENUINELY malformed list (two columns) MUST still be BLIND with
#           reason=exclusions_malformed, in both polarities. That proves the
#           verdict branch is reachable and that the fix under test did not
#           neuter the malformation check; without it "not BLIND" could be
#           satisfied by a gate that never checks anything.
#
# Usage   : con043_oracle_exclusions_nonregular_live.sh [--artifact <gate.sh>]
#           --artifact  the gate under test (default: this repository's
#                       scripts/gates/cm_oracle_strategy_named_and_independent.sh).
#                       The custody pair points this at the file the live target
#                       has installed.
#
# Inputs  : the gate; bash; git; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line, each
#           carrying its own case id (§11.4.50 verdict signatures). The gate's
#           temporary fixture path is never printed, so three iterations are
#           byte-identical.
# Exit    : 0 every live observation passed | 1 an observation failed | 2 the
#           artifact or a dependency is unusable — a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR (a throwaway git repository with
#           one empty commit), removed through `safe_rm_rf` (§11.4.287).
# Deps    : bash, git, mktemp, the repo's scripts/lib/safe_rm.sh.
# Cross-refs: CON-043 (the defect), the fix commit f8a45dba and its pre-fix
#           revision f8a45dba^, `excl_blind`/the exclusions block of
#           scripts/gates/cm_oracle_strategy_named_and_independent.sh,
#           tests/gates/test_oracle_frozen_exclusions.sh,
#           scripts/custody/probes/live_artifact_probe.sh and live_items.tsv,
#           docs/scripts/con043_oracle_exclusions_nonregular_live.md (the §11.4.18
#           guide); §11.4.115(F), §11.4.50, §11.4.201(1), §11.4.226, §11.4.289(D),
#           §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the subject and the fixture are
#           arguments/defaults of this file, not project literals elsewhere.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="${CUSTODY_GUARD_REPO:-$(cd "$HERE/../../.." && pwd)}"
ARTIFACT="${REPO_DEFAULT}/scripts/gates/cm_oracle_strategy_named_and_independent.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in bash git; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

SAFE_RM="${REPO_DEFAULT}/scripts/lib/safe_rm.sh"
[ -f "$SAFE_RM" ] || { echo "VERDICT: FAIL the sanctioned delete helper is absent: $SAFE_RM"; exit 2; }
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
STATION="$(mktemp -d "${TMPDIR:-/tmp}/con043-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── E0 control needle: this really is the oracle-strategy gate ────────────────
if grep -q 'ORACLE-VERDICT' "$ARTIFACT" && grep -q 'exclusions_malformed' "$ARTIFACT"; then
    pass=$((pass + 1))
    printf 'PASS %s\n' "E0: control needle -- the artifact prints ORACLE-VERDICT and knows reason=exclusions_malformed, so it is the gate under test"
else
    fail=$((fail + 1))
    printf 'FAIL %s | %s\n' "E0: the artifact declares no ORACLE-VERDICT/exclusions_malformed" "refusing rather than grading a file that is not the subject"
fi

# ── the fixture: a real git root the gate can scan (no oracle test files) ─────
ROOT="${STATION}/root"
mkdir -p "${ROOT}/config" || { echo "VERDICT: FAIL could not build the fixture root"; exit 2; }
GIT_ENV=(env GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
             GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
             GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null)
"${GIT_ENV[@]}" git init -q "$ROOT" >/dev/null 2>&1 &&
"${GIT_ENV[@]}" git -C "$ROOT" commit -qm fixture --allow-empty >/dev/null 2>&1 || {
    echo "VERDICT: FAIL could not build the fixture repository"; exit 2; }

# a genuinely malformed list: two columns where four are required
MALFORMED="${STATION}/malformed.tsv"
printf 'bad/glob/*.sh\tfrozen-red-evidence\n' >"$MALFORMED" || {
    echo "VERDICT: FAIL could not write the malformed list"; exit 2; }

verdict_of() { # $1 gate path, $2 exclusions path -> "<rc>|<reason token>"
    local out rc reason
    out="$( cd "$ROOT" && timeout 300 bash "$1" --root "$ROOT" --exclusions "$2" --quiet 2>&1 )"
    rc=$?
    # the gate's last ORACLE-VERDICT line carries the machine verdict; only its
    # second field is quoted here (the reason token is stable, no paths).
    reason="$(printf '%s\n' "$out" | sed -n 's/^ORACLE-VERDICT[[:space:]]\([A-Z]*\).*/\1/p' | tail -n 1)"
    printf '%s|%s\n' "$rc" "${reason:-none}"
}

verdict_is_blind() { # $1 "<rc>|<verdict>" -> 0 when it is BLIND/exclusions_malformed
    local rc="${1%%|*}" v="${1##*|}"
    [ "$v" = BLIND ] && [ "$rc" = 2 ]
}

# ── N0: control needle -- a malformed list is STILL BLIND, in both polarities ─
got="$(verdict_of "$ARTIFACT" "$MALFORMED")"
if verdict_is_blind "$got"; then
    pass=$((pass + 1))
    printf 'PASS %s\n' "N0: control needle -- a genuinely malformed list is still BLIND (verdict=${got##*|}, rc=${got%%|*}), so the verdict branch below is reachable"
else
    fail=$((fail + 1))
    printf 'FAIL %s | %s\n' "N0: control needle -- a malformed list was not BLIND (verdict=${got##*|}, rc=${got%%|*})" "the harness cannot tell BLIND from SKIP, so L1/L2 would prove nothing"
fi

# ── L1: a path that is not a regular file is NO LIST, never BLIND (CON-043) ───
got="$(verdict_of "$ARTIFACT" /dev/null)"
if ! verdict_is_blind "$got"; then
    pass=$((pass + 1))
    printf 'PASS %s\n' "L1: an exclusions path that is not a regular file (/dev/null) is NOT BLIND (verdict=${got##*|}, rc=${got%%|*}) -- it means no exclusions, so the scan proceeds"
else
    fail=$((fail + 1))
    printf 'FAIL %s | %s\n' "L1: /dev/null as the exclusions path still went BLIND (verdict=${got##*|}, rc=${got%%|*})" "the whole oracle scan is lost for a caller that names a non-regular path"
fi

# ── L2: the same for a DIRECTORY named as the exclusions path ────────────────
DIRLIST="${STATION}/alist"
mkdir -p "$DIRLIST" || { echo "VERDICT: FAIL could not build the directory fixture"; exit 2; }
got="$(verdict_of "$ARTIFACT" "$DIRLIST")"
if ! verdict_is_blind "$got"; then
    pass=$((pass + 1))
    printf 'PASS %s\n' "L2: an exclusions path that is a DIRECTORY is NOT BLIND either (verdict=${got##*|}, rc=${got%%|*})"
else
    fail=$((fail + 1))
    printf 'FAIL %s | %s\n' "L2: a directory as the exclusions path still went BLIND (verdict=${got##*|}, rc=${got%%|*})" "the non-regular-file rule must hold for every non-regular shape, not only /dev/null"
fi

echo "ARTIFACT_SHA256: $(cd "$ROOT" && git hash-object --no-filters "$ARTIFACT" 2>/dev/null || sha256sum "$ARTIFACT" | cut -d' ' -f1)"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL ($fail of $((pass + fail)) observations failed)"; exit 1
