#!/usr/bin/env bash
# scripts/custody/guards/con041_backup_refusal_leaves_no_state_live.sh
#
# Purpose : LIVE regression guard for CON-041 — `wiring_ledger.py backup`
#           validated its arguments AFTER it had created state: `key(True)`
#           creates `.constitution/` plus the per-checkout
#           `extensions.state/key`, and `ensure_gitignore()` writes
#           `.constitution/.gitignore`. A refused backup therefore LEFT that
#           state in the consumer's project even though the module's own
#           contract says `rc 3 refused (nothing was changed)`.
#
#           The defect is a property of a REAL process writing a REAL
#           filesystem: the refusal exit code is correct in both revisions, so
#           no exit-code observation can see it — the only honest observation is
#           to run the deployed module against a real project directory and then
#           look at what is on disk (a live side-effect measurement, §11.4.292).
#           Measured on the pre-fix artifact: a rejected `--path` still left
#           `.constitution/.gitignore` and `.constitution/extensions.state/key`
#           behind.
#
#           The observation is two-sided on purpose. L2 proves the same artifact
#           DOES create state on a legitimate backup (so L1's "absent" is not
#           the absence of a broken module), and L3 proves a refusal leaves no
#           state when state creation is impossible anyway (so L1's "present" is
#           caused by the validation ordering, not by the environment).
#
# Usage   : con041_backup_refusal_leaves_no_state_live.sh [--artifact <path>]
#           --artifact   the wiring_ledger.py under test. Default: this
#                        repository's scripts/constitution_ext/wiring_ledger.py.
#                        The CON-041 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3; a writable $TMPDIR. Every project
#           directory, the constitution `--root` and every backed-up file are
#           created by this guard inside its own station: they are the real
#           inputs the real module is given, not stand-ins for it.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, python3 is
#           missing, or the module does not run on this host, in which case a
#           PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR (four project directories
#           inside it, one of them briefly mode 500 and restored before
#           cleanup), removed on exit through `safe_rm_rf` (§11.4.287). Nothing
#           outside the station is written.
# Deps    : bash, python3, mktemp, sha256sum, the repository's
#           scripts/lib/safe_rm.sh.
# Cross-refs: CON-041 (the defect; ownership wave 1 M4); the subject
#           scripts/constitution_ext/wiring_ledger.py and its module docstring
#           contract "rc 3 refused (nothing was changed)"; the ownership design
#           docs/design/extension_engine_ownership_redesign.md section 5.2;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273
#           (control-needled instruments), §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the `.constitution` state directory the module owns.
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

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con041-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() {
    # restore the mode the read-only case drops, or the station cannot be removed
    [ -d "${STATION}/proj_ro" ] && chmod 700 "${STATION}/proj_ro" 2>/dev/null
    safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ROOT="${STATION}/root"
mkdir -p "$ROOT" || { echo "VERDICT: FAIL could not build the constitution root"; exit 2; }

# fresh_project <name> -> prints the project dir; holds one real file and one
# directory (the directory is the argument the module must refuse).
fresh_project() {
    local p="${STATION}/$1"
    mkdir -p "${p}/adir" || return 1
    printf 'consumer file\n' >"${p}/ok.txt" || return 1
    printf '%s\n' "$p"
}

# run_backup <project> <path-arg> <logfile> -> exit status; output to LOGFILE, which
# lives OUTSIDE the project (the read-only case cannot hold a log of its own run).
run_backup() {
    local proj="$1" arg="$2" log="$3"
    ( cd "$proj" && python3 -I "$ARTIFACT" --project "$proj" --root "$ROOT" backup --path "$arg" ) \
        >"$log" 2>&1
}

# state_names <project> -> the entries the module left under .constitution, sorted
state_names() {
    if [ -d "$1/.constitution" ]; then
        ( cd "$1/.constitution" && find . -mindepth 1 | LC_ALL=C sort | tr '\n' ' ' )
    fi
}

# ── E0 control needle: the refusal path is reached at all ──────────────────
PROJ_REFUSE="$(fresh_project proj_refuse)" || { echo "VERDICT: FAIL could not build the project"; exit 2; }
LOG_REFUSE="${STATION}/refuse.log"
run_backup "$PROJ_REFUSE" adir "$LOG_REFUSE"; E0_RC=$?
if [ "$E0_RC" -eq 3 ] && grep -q '^refused:' "$LOG_REFUSE"; then
    ok "E0: control needle -- the backup of a directory is REFUSED with rc 3 and a 'refused:' line, so the refusal path is reached and the state below is what that refusal left"
    NEEDLE_OK=1
else
    bad "E0: the backup of a directory did not refuse with rc 3 (rc ${E0_RC}) -- the refusal path is not reached here, refusing rather than passing" "$(head -1 "$LOG_REFUSE")"
    NEEDLE_OK=0
fi

# ── L1 the defect: a refusal must leave NO state behind ────────────────────
L1_LEFT="$(state_names "$PROJ_REFUSE")"
if [ -z "$L1_LEFT" ]; then
    ok "L1: the refused backup left no .constitution state behind, so 'rc 3 refused (nothing was changed)' is true of the filesystem and not only of the exit code"
else
    bad "L1: the refused backup left state behind (${L1_LEFT}) -- the module created .constitution before it validated its arguments, so every refusal changes the consumer's project (the CON-041 defect)"
fi

# ── L2 positive control: a legitimate backup DOES create state ─────────────
PROJ_OK="$(fresh_project proj_ok)" || { echo "VERDICT: FAIL could not build the project"; exit 2; }
LOG_OK="${STATION}/ok.log"
run_backup "$PROJ_OK" ok.txt "$LOG_OK"; L2_RC=$?
if [ "$L2_RC" -eq 0 ] && [ -d "$PROJ_OK/.constitution" ] && [ -d "$PROJ_OK/.constitution-install-backup" ]; then
    ok "L2: positive control -- a legitimate backup of a regular file exits 0 and materialises .constitution and .constitution-install-backup, so L1's absence is not the absence of a module that never writes"
else
    bad "L2: a legitimate backup did not exit 0 with its state created (rc ${L2_RC}) -- this artifact cannot perform the operation at all, so L1 proves nothing" "$(head -1 "$LOG_OK")"
fi

# ── L3 negative control: the same refusal where state cannot be created ────
PROJ_RO="$(fresh_project proj_ro)" || { echo "VERDICT: FAIL could not build the project"; exit 2; }
LOG_RO="${STATION}/ro.log"
chmod 500 "$PROJ_RO" || { echo "VERDICT: FAIL could not make the project read-only"; exit 2; }
run_backup "$PROJ_RO" adir "$LOG_RO"; L3_RC=$?
chmod 700 "$PROJ_RO" 2>/dev/null
L3_LEFT="$(state_names "$PROJ_RO")"
if [ "$L3_RC" -eq 3 ] && [ -z "$L3_LEFT" ]; then
    ok "L3: negative control -- in a project directory that cannot hold state the same refusal exits 3 and leaves nothing, so an absent .constitution is achievable without the fix and L1's finding is caused by the validation ordering, not by the environment"
else
    bad "L3: the read-only refusal exited ${L3_RC} and left '${L3_LEFT}' -- the control did not behave as the environment requires, so L1 cannot be attributed to the ordering" "$(head -1 "$LOG_RO")"
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: the refusal path under test was never reached)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
