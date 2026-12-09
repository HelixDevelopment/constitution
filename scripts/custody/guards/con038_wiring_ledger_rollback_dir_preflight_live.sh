#!/usr/bin/env bash
# scripts/custody/guards/con038_wiring_ledger_rollback_dir_preflight_live.sh
#
# Purpose : LIVE regression guard for CON-038 — `wiring_ledger.py rollback` did
#           not check that the LEDGER DIRECTORY was writable. Its restore
#           preflight only proved that each backed-up path's parent was
#           writable, so on a project whose `.constitution/` state directory is
#           not writable the rollback APPLIED its plan — restoring files,
#           unlinking rows — and only then failed writing the ledger, leaving a
#           HALF-ROLLED-BACK project while the module's own contract says a
#           refusal in preflight changes nothing.
#
#           The defect is a property of a REAL process writing a REAL
#           filesystem: the pre-fix run's exit status is not a fixed value (it is
#           the interpreter's PermissionError path), so the only honest
#           observation is to run the DEPLOYED module against a real project with
#           a genuinely unwritable ledger directory and then look at what is on
#           disk (§11.4.292).
#
#           Two-sided on purpose (§11.4.273): L2 proves the same artifact DOES
#           apply the identical plan when the ledger directory is writable (so
#           L1's "nothing changed" is not the absence of a plan), and L3 records
#           the ledger-directory needle — the permission really is denied — so
#           L1 cannot be explained by a `chmod` that never took effect.
#
# Usage   : con038_wiring_ledger_rollback_dir_preflight_live.sh [--artifact <path>]
#           --artifact   the wiring_ledger.py under test. Default: this
#                        repository's scripts/constitution_ext/wiring_ledger.py.
#                        The CON-038 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3; a writable $TMPDIR. Every project
#           directory, the constitution `--root` and every file are created by
#           this guard inside its own station: they are the real inputs the real
#           module is given, not stand-ins for it.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent, python3 missing), where a
#           PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR (one project directory briefly
#           mode 500 and restored before cleanup), removed on exit through
#           `safe_rm_rf` (§11.4.287). Nothing outside the station is written.
# Deps    : bash, python3, mktemp, sha256sum, the repository's
#           scripts/lib/safe_rm.sh.
# Cross-refs: CON-038 (the defect; landed at 96574e36 — the commit whose PARENT
#           is the pre-fix artifact the RED run deploys);
#           scripts/constitution_ext/wiring_ledger.py (`_need_writable_dir`,
#           `Ledger.rollback`, rule `W-ledger-dir-writable`);
#           docs/qa/con037_con038_con041_closure_2026_12_07/README.md (the
#           closure evidence and its §1.1 mutation);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.201(6),
#           §11.4.226(1)/(2), §11.4.273, §11.4.287, §11.4.289(D), §11.4.292.
# Classification: universal (§11.4.17) — the artifact path is the only project
#           literal, and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/constitution_ext/wiring_ledger.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; the ledger is a python program"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con038-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() {
    [ -d "${STATION}" ] && chmod -R u+rwX "${STATION}" 2>/dev/null
    safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ROOT="${STATION}/root"
mkdir -p "$ROOT" || { echo "VERDICT: FAIL could not build the constitution root"; exit 2; }

# fresh_project <name> -> prints a project dir holding one tracked file that the
# ledgers also RECORD: the rollback preflight only reaches the ledger files'
# directory once a backup actually holds a ledger copy, so the station must own a
# real ledger before the backup (`record` refuses a path it does not own).
fresh_project() {
    local p="${STATION}/$1"
    mkdir -p "$p" || return 1
    printf 'base\n' >"${p}/tracked.txt" || return 1
    printf '%s\n' "$p"
}

# record_then_backup <project> <log> -> exit status; leaves a backup dir behind.
record_then_backup() {
    local proj="$1" log="$2"
    run_ledger "$proj" "${log}.record" record --id guard-1 --producer installer \
        --agent custody-guard --path tracked.txt --kind file || return 1
    run_ledger "$proj" "$log" backup --path tracked.txt
}

# run_ledger <project> <log> <args...> -> exit status; output to the log, which
# lives OUTSIDE the project (the unwritable-state case cannot hold a log).
run_ledger() {
    local proj="$1" log="$2"; shift 2
    ( cd "$proj" && python3 -I "$ARTIFACT" --project "$proj" --root "$ROOT" "$@" ) \
        >"$log" 2>&1
}

# make_half_rolled_back_state <project> -> stages the two things rollback acts on:
# a file whose content drifted after the backup, and a file created after it.
drift_project() {
    local proj="$1"
    printf 'drifted\n' >"${proj}/tracked.txt" || return 1
    printf 'created later\n' >"${proj}/created-later.txt" || return 1
}

# state_of <project> -> a stable digest of the project's tracked-relevant bytes
state_of() {
    ( cd "$1" && { sha256sum tracked.txt created-later.txt 2>/dev/null || true; } | LC_ALL=C sort )
}

# ── prepare the backed-up project ──────────────────────────────────────────
PROJ_RO="$(fresh_project proj_ro)" || { echo "VERDICT: FAIL could not build the project"; exit 2; }
LOG_B="${STATION}/backup_ro.log"
record_then_backup "$PROJ_RO" "$LOG_B"; B_RC=$?
if [ "$B_RC" -ne 0 ] || [ ! -d "$PROJ_RO/.constitution" ]; then
    echo "VERDICT: FAIL the record+backup of the tracked file did not succeed (rc ${B_RC}); the rollback below cannot be exercised: $(head -2 "$LOG_B" | tr '\n' ' ')"
    exit 2
fi
BDIR="$(find "$PROJ_RO/.constitution-install-backup" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -1)"
if [ -z "$BDIR" ]; then
    echo "VERDICT: FAIL the backup directory is absent after a successful backup; the station shape is wrong"
    exit 2
fi
drift_project "$PROJ_RO" || { echo "VERDICT: FAIL could not stage the drift"; exit 2; }
BEFORE_RO="$(state_of "$PROJ_RO")"

# ── L3 needle: the ledger directory really is not writable ─────────────────
chmod 500 "$PROJ_RO/.constitution" || { echo "VERDICT: FAIL could not make the ledger dir read-only"; exit 2; }
NEEDLE_FILE="$PROJ_RO/.constitution/needle.$$"
if ( : >"$NEEDLE_FILE" ) 2>/dev/null; then
    bad "L3: the ledger directory still accepted a write after chmod 500, so this station cannot test the defect (the needle is blind)"
    NEEDLE_OK=0
else
    ok "L3: control needle -- the ledger directory refuses a write after chmod 500, so any partial apply below happens on a directory that really is not writable"
    NEEDLE_OK=1
fi

# ── L1 the defect: preflight must refuse BEFORE anything is applied ────────
LOG_RO="${STATION}/rollback_ro.log"
run_ledger "$PROJ_RO" "$LOG_RO" rollback --backup "$BDIR"; L1_RC=$?
AFTER_RO="$(state_of "$PROJ_RO")"
chmod 700 "$PROJ_RO/.constitution" 2>/dev/null
if [ "$L1_RC" -eq 3 ] && [ "$AFTER_RO" = "$BEFORE_RO" ]; then
    ok "L1: with a ledger directory that is not writable the rollback REFUSES with rc 3 and the project is byte-identical to its pre-rollback state, so the preflight covers the ledger files' own directory"
else
    bad "L1: the rollback ran against an unwritable ledger directory with rc ${L1_RC} and changed the project (before [$(printf '%s' "$BEFORE_RO" | tr '\n' ' ')] after [$(printf '%s' "$AFTER_RO" | tr '\n' ' ')]) -- the preflight never checked the ledger directory's writability, so the apply ran and failed half-way (the CON-038 defect)" "$(head -2 "$LOG_RO" | tr '\n' ' ')"
fi

# ── L2 positive control: the SAME plan does apply when the dir is writable ─
PROJ_OK="$(fresh_project proj_ok)" || { echo "VERDICT: FAIL could not build the project"; exit 2; }
LOG_B2="${STATION}/backup_ok.log"
record_then_backup "$PROJ_OK" "$LOG_B2"; B2_RC=$?
BDIR2="$(find "$PROJ_OK/.constitution-install-backup" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -1)"
if [ "$B2_RC" -ne 0 ] || [ -z "$BDIR2" ]; then
    bad "L2: the control backup did not succeed (rc ${B2_RC}), so this artifact cannot perform the operation at all and L1 proves nothing" "$(head -2 "$LOG_B2" | tr '\n' ' ')"
else
    drift_project "$PROJ_OK" || true
    LOG_OK="${STATION}/rollback_ok.log"
    run_ledger "$PROJ_OK" "$LOG_OK" rollback --backup "$BDIR2"; L2_RC=$?
    if [ "$L2_RC" -eq 0 ] && [ "$(cat "$PROJ_OK/tracked.txt")" = "base" ]; then
        ok "L2: positive control -- the identical rollback plan exits 0 and restores the tracked file when the ledger directory IS writable, so L1's 'nothing changed' is a refusal and not an empty plan"
    else
        bad "L2: the writable-ledger rollback exited ${L2_RC} and left tracked.txt='$(cat "$PROJ_OK/tracked.txt" 2>/dev/null)' -- the plan does not apply here, so L1 cannot be attributed to the ledger directory" "$(head -2 "$LOG_OK" | tr '\n' ' ')"
    fi
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: the unwritable-ledger-directory precondition was never established)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
