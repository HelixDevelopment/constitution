#!/usr/bin/env bash
# scripts/custody/guards/con122_skill_session_liveness_live.sh
#
# Purpose : LIVE regression guard for CON-122 — `sa_session_alive` piped
#           /proc/<pid>/environ through `tr '\0' '\n' | grep -qx`: grep -q exits
#           on the first match, tr is still writing, tr dies of SIGPIPE (141),
#           and because the library runs under `set -o pipefail` the pipeline
#           status 141 turns the MATCH into NO MATCH. A LIVE session read as
#           dead whenever its environment took more than one write, its claim
#           was reaped, and deactivate/prune unlinked a skill that session still
#           held.
#
#           The defect is a property of REAL processes: a real live process, a
#           real /proc entry, a real multi-write environment and a real SIGPIPE.
#           Nothing in this verdict is inferred from the source text — the
#           pre-fix reader is textually a correct match, and only a live
#           environment larger than the kernel's pipe buffer makes it fail.
#
#           The precondition is MEASURED, not assumed, and it has TWO parts that
#           both have to come from the live /proc entry (E0):
#             (a) the environ must not fit in one write of the pipe buffer, and
#             (b) the config-dir line must be found BEFORE the writer is done —
#                 i.e. inside the reader's first buffer.
#           Both were measured on the pre-fix artifact on this host: marker
#           first + 368 797 B -> the session reads DEAD 100/100; marker LAST in
#           the same bytes -> it reads ALIVE 30/30, because the reader then
#           consumes everything before it matches and the writer never blocks.
#           That asymmetry IS the defect (a first-match read of a large
#           environment), so the guard builds the environment in the marker-first
#           order and REFUSES (exit 2) rather than passing if it cannot.
#
#           The live session is started BY THIS GUARD, so the observation is
#           reproducible on any host with /proc, and it is stopped on exit.
#
# Usage   : con122_skill_session_liveness_live.sh [--artifact <path>]
#           --artifact   the skill_activation_lib.sh under test. Default: this
#                        repository's scripts/skill_activation/
#                        skill_activation_lib.sh. The CON-122 custody pair points
#                        this at the artifact the live deployment target has
#                        installed, so the guard sources the DEPLOYED bytes.
#
# Inputs  : the artifact file; /proc; bash; python3 (to exec a child with a
#           controlled environment ORDER — bash cannot order its own environ,
#           and the order is part of the live precondition); tr; grep; sleep.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, /proc is absent,
#           or this host cannot produce the multi-write marker-first environment
#           the defect needs, in which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287); one short-lived `sleep` per run, stopped on
#           exit. No recursive delete outside the station.
# Deps    : bash, /proc, python3, tr, grep, sleep, mktemp, sha256sum.
# Cross-refs: CON-122 (the defect was first filed as CON-114 F114-1 and
#           re-minted, §11.4.214); the subject
#           scripts/skill_activation/skill_activation_lib.sh; the item's own
#           suite scripts/skill_activation/test_skill_activation.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273
#           (control-needled instruments), §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path, the config-dir variable the library keys on and the pipe-buffer
#           threshold this repository declares.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/skill_activation/skill_activation_lib.sh}"
PAD_BYTES=122880          # per padding variable (below MAX_ARG_STRLEN, 128 KiB)
PAD_VARS=3                # total live environ ~369 KiB, well over the pipe buffer
MIN_ENVIRON=131072        # the defect needs more than one write out of `tr`

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -d /proc ] || { echo "VERDICT: FAIL this host has no /proc, so the live environ cannot be read at all"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; it is how the live session gets a controlled environment ORDER"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con122-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
LIVE_PIDS=()
cleanup() {
    local p
    for p in "${LIVE_PIDS[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null; done
    safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# start_session <config-dir> <pad-bytes> -> sets SESSION_PID.
# The child is exec'd with an EXPLICITLY ORDERED environment whose first entry
# is the config dir, because bash re-orders its own exported variables and the
# position of the match is half of the defect's precondition.
start_session() {
    local cfg="$1" pad="$2" _wait=0
    SESSION_PID=""
    python3 -I - "$cfg" "$pad" "$PAD_VARS" <<'PY' >/dev/null 2>&1 &
import os, sys
cfg, pad, count = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
env = {"CLAUDE_CONFIG_DIR": cfg}
for i in range(count):
    env["PAD%d" % i] = "x" * pad
os.execve("/bin/sleep", ["sleep", "300"], env)
PY
    SESSION_PID=$!
    LIVE_PIDS+=("$SESSION_PID")
    # Do not read the /proc entry before the child has EXEC'd: until then it
    # still holds this guard's own small environ (measured: 38 B instead of the
    # 368 797 B the session carries), which would measure the wrong state.
    while ! grep -qzxF -- "CLAUDE_CONFIG_DIR=${cfg}" "/proc/${SESSION_PID}/environ" 2>/dev/null; do
        sleep 0.1
        _wait=$((_wait + 1))
        [ "$_wait" -gt 100 ] && return 1
    done
    return 0
}
environ_bytes() { tr '\0' '\n' < "/proc/${1}/environ" 2>/dev/null | wc -c | tr -d ' '; }
environ_first_line() { tr '\0' '\n' < "/proc/${1}/environ" 2>/dev/null | head -1; }

# ask the DEPLOYED library, in a subshell, so `set -uo pipefail` is the
# library's own and never leaks into this guard.
probe() { # $1 config-dir -> the library's own exit status
    ( . "$ARTIFACT" >/dev/null 2>&1; sa_session_alive "$1" ) >/dev/null 2>&1
    return $?
}

CFG_BIG="${STATION}/cfg-big"
CFG_SMALL="${STATION}/cfg-small"
CFG_ABSENT="${STATION}/cfg-absent"

if ! start_session "$CFG_BIG" "$PAD_BYTES"; then
    echo "VERDICT: FAIL could not start the large-environment live session"; exit 2
fi
BIG_PID="$SESSION_PID"
if ! start_session "$CFG_SMALL" 0; then
    echo "VERDICT: FAIL could not start the small-environment live session"; exit 2
fi
SMALL_PID="$SESSION_PID"

BIG_BYTES="$(environ_bytes "$BIG_PID")"
SMALL_BYTES="$(environ_bytes "$SMALL_PID")"
BIG_FIRST="$(environ_first_line "$BIG_PID")"

# ── E0 control needle: BOTH halves of the precondition, read from /proc ─────
# (a) more than one write of output for `tr`, (b) the match inside the reader's
# first buffer. Without both, the pre-fix defect cannot be observed here and a
# PASS would be a bluff, so the guard REFUSES.
NEEDLE_OK=0
MARKER="CLAUDE_CONFIG_DIR=${CFG_BIG}"
case "${BIG_BYTES:-}" in
    ''|*[!0-9]*) bad "E0: the live session's environ size is unreadable ('${BIG_BYTES:-}') -- the instrument is blind" ;;
    *)
        if [ "$BIG_BYTES" -ge "$MIN_ENVIRON" ] && [ "$BIG_FIRST" = "$MARKER" ]; then
            ok "E0: control needle -- the live session's environ is ${BIG_BYTES} B (>= ${MIN_ENVIRON}) AND its first entry is the config dir, so the first-match read of a multi-write environment is reachable on this host"
            NEEDLE_OK=1
        else
            bad "E0: the defect's precondition is not reachable here (environ ${BIG_BYTES} B, want >= ${MIN_ENVIRON}; first entry '${BIG_FIRST:-?}') -- refusing rather than passing"
        fi
        ;;
esac

# ── L1 the defect: a LIVE session with a multi-write environ must be alive ──
L1_DEAD=0
for _ in 1 2 3; do
    probe "$CFG_BIG"; [ $? -eq 1 ] && L1_DEAD=$((L1_DEAD + 1))
done
if [ "$L1_DEAD" -eq 0 ]; then
    ok "L1: a LIVE session with a ${BIG_BYTES} B environment reads as ALIVE (0/3 reads as dead) -- the match survives the pipe under pipefail"
else
    bad "L1: a LIVE session with a ${BIG_BYTES} B environment reads as DEAD ${L1_DEAD}/3 times under pipefail -- its claim would be reaped and its skill unlinked (the CON-122 defect)"
fi

# ── L2 positive control: the SAME reader on a small environ finds it ────────
# Below the pipe buffer the whole `tr` output fits in one write, so tr never
# blocks and even the pre-fix reader matches. A zero here means the reader
# cannot see a live session at all, which would make L1 meaningless.
L2_DEAD=0
for _ in 1 2 3; do
    probe "$CFG_SMALL"; [ $? -eq 1 ] && L2_DEAD=$((L2_DEAD + 1))
done
if [ "$L2_DEAD" -eq 0 ]; then
    ok "L2: positive control -- the same reader finds a LIVE session with a ${SMALL_BYTES} B environment (0/3 dead), so write volume is the variable and L1 is not a blind reader"
else
    bad "L2: the reader reports a LIVE small-environment session as dead ${L2_DEAD}/3 times -- it cannot see a live session at all, so L1 proves nothing here"
fi

# ── L3 negative control: a config dir nothing names must read as dead ───────
probe "$CFG_ABSENT"; L3_RC=$?
case "$L3_RC" in
    1) ok "L3: negative control -- a config dir no process names reads as DEAD (rc 1), so the reader is not blanket-alive" ;;
    0) bad "L3: a config dir no process names reads as ALIVE -- the liveness proof is blanket-true and proves nothing" ;;
    *) bad "L3: a config dir no process names returned rc ${L3_RC} instead of 1 (dead)" ;;
esac

echo ""
if [ "$NEEDLE_OK" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: this host cannot produce the first-match multi-write environment the defect needs)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; live target pids ${BIG_PID}/${SMALL_PID}, artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
