#!/usr/bin/env bash
# scripts/custody/guards/con118_persistent_launch_user_bus_live.sh
#
# Purpose : LIVE regression guard for CON-118 — the persistent-launch suite
#           probed `systemctl --user` without deriving XDG_RUNTIME_DIR, so under
#           the CLEAN environment the full-suite runner gives every unit
#           (`env -i`, no XDG_RUNTIME_DIR) the probe failed although
#           /run/user/<uid>/bus was live: the suite printed SKIP and exited 2,
#           which the runner counts as a FAIL. A present user manager was read
#           as absent by the process that was supposed to prove the fix.
#
#           The defect is a property of REAL processes and a REAL user bus, so
#           this guard OBSERVES it: it runs the DEPLOYED suite as a real bash
#           process under a controlled environment and reads the process's own
#           exit status and RESULT line. No part of the verdict is inferred from
#           the source text; the pre-fix suite is textually reasonable and only
#           a live run under a clean environment distinguishes the two artifacts.
#
#           The variable the guard isolates is the ENVIRONMENT, never the host:
#             L1  the deployed suite under `env -i` (the runner's clean
#                 environment) must find the live bus and run its three cases;
#             L2  the SAME bytes under the SAME clean environment PLUS an
#                 exported XDG_RUNTIME_DIR must also pass -- this is the positive
#                 control: it proves the suite CAN pass on this host and that the
#                 missing variable, not a broken deployment, is what L1 moves;
#             L3  the SAME bytes with the standard runtime dir pointed at a
#                 directory that holds no bus must NOT pass -- the negative
#                 control: the suite refuses honestly when the topology really is
#                 absent, so L1's PASS is not blanket.
#
#           E0 is the instrument's own needle: this host must actually carry a
#           live caller-owned bus, and `systemctl --user` must answer once
#           XDG_RUNTIME_DIR names it. Without both, the defect cannot be
#           observed here and the guard REFUSES (exit 2) instead of passing.
#
# Usage   : con118_persistent_launch_user_bus_live.sh [--artifact <path>]
#           --artifact   the persistent-launch suite under test. Default: this
#                        repository's
#                        scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh.
#                        The CON-118 custody pair points this at the file the
#                        live deployment target installed, so the guard runs the
#                        DEPLOYED bytes against the DEPLOYED support tree.
#
# Inputs  : the artifact file; bash; systemctl / systemd-run (the suite's own
#           dependencies); a live systemd --user bus at /run/user/<uid>/bus
#           owned by this user; `id`; mktemp; sha256sum. The artifact's support
#           tree (scripts/lib/user_bus_env.sh, scripts/multitrack/
#           multitrack_persistent_launch.sh) must sit beside it -- the live
#           deployment target copies it there through the row's `mirrors` field.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent or unreadable,
#           the sanctioned delete helper cannot load, or THIS HOST cannot
#           produce the live-bus precondition, in which case a PASS would be a
#           bluff (§11.4.3 — refuse, never fake).
# Side-effects: one mktemp station under $TMPDIR holding a throwaway HOME,
#           removed on exit through `safe_rm_rf` (§11.4.287). The suite starts
#           and stops its OWN short-lived `systemd-run --user --scope` units
#           (its documented contract); nothing else on the host is touched, and
#           the artifact is never written.
# Deps    : bash, systemd-run, systemctl, id, mktemp, sha256sum.
# Cross-refs: CON-118 (root cause: the capability probe ran without
#           XDG_RUNTIME_DIR; fixed in 258b2bb3, so `258b2bb3^` is the artifact
#           this guard never passed, and follow-ups F110-1..F110-3 moved the
#           derivation into scripts/lib/user_bus_env.sh); the shared helper
#           scripts/lib/user_bus_env.sh (CON-125);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row);
#           docs/scripts/con118_persistent_launch_user_bus_live.md (the
#           §11.4.18 guide); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 / §11.4.201(7)(b)
#           (control-needled instruments), §11.4.201(1) (the accept-direction
#           needle), §11.4.3 (honest SKIP on absent topology).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter; the bus paths and
#           the clean-environment shape are read from the host at run time.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,78p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in bash systemctl systemd-run id; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "VERDICT: FAIL ${bin} is missing, so the suite's topology cannot exist on this host"; exit 2; }
done

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con118-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

FAKE_HOME="${STATION}/home"
NORUNTIME="${STATION}/no-runtime-dir"      # a directory that holds NO bus socket
mkdir -p "$FAKE_HOME" "$NORUNTIME" || { echo "VERDICT: FAIL could not build the station"; exit 2; }
UID_NOW="$(id -u)"
STD_RUNTIME="/run/user/${UID_NOW}"

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# run <extra-env…>: run the DEPLOYED suite as a real process under a CLEAN
# environment (`env -i`, exactly what the full-suite runner gives a unit), with
# the named extra assignments appended. Sets RC and OUT.
run() {
    OUT="$(timeout 300 env -i HOME="$FAKE_HOME" PATH=/usr/bin:/bin "$@" \
        bash "$ARTIFACT" 2>&1)"
    RC=$?
}
summary() { printf '%s' "$OUT" | grep -E '^(--- RESULT:|SKIP:)' | head -1; }

# ── E0 control needle: THIS host really carries a live caller-owned bus ─────
# Two conditions, both read from the host at run time: a bus socket owned by
# this user at the standard runtime dir, and `systemctl --user` answering once
# XDG_RUNTIME_DIR names it. Without both, a "PASS" below could come from a
# suite that never reached its bus probe, so the guard REFUSES.
NEEDLE_OK=0
if [ -S "${STD_RUNTIME}/bus" ] && [ -O "${STD_RUNTIME}/bus" ]; then
    if env -i HOME="$FAKE_HOME" PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$STD_RUNTIME" \
        systemctl --user list-units >/dev/null 2>&1; then
        ok "E0: control needle -- ${STD_RUNTIME}/bus is a socket owned by this user AND \`systemctl --user\` answers with XDG_RUNTIME_DIR naming it, so 'a present bus read as absent' is observable here"
        NEEDLE_OK=1
    else
        bad "E0: ${STD_RUNTIME}/bus exists and is ours, but \`systemctl --user\` does not answer even with XDG_RUNTIME_DIR set -- this host's user manager is not reachable, so the defect cannot be observed here (refusing rather than passing)"
    fi
else
    bad "E0: this host has no caller-owned bus socket at ${STD_RUNTIME}/bus, so the live-bus precondition does not exist (refusing rather than passing)"
fi
if [ "$NEEDLE_OK" -ne 1 ]; then
    echo ""
    echo "VERDICT: FAIL (control needle blind: this host cannot carry the live user bus the defect needs)"
    exit 2
fi

# ── L1: the defect — the DEPLOYED suite under the runner's clean environment ─
run
L1_SUMMARY="$(summary)"
case "$OUT" in
    *"RESULT: PASS=3 FAIL=0"*)
        ok "L1: the deployed suite finds the LIVE user bus under \`env -i\` (no XDG_RUNTIME_DIR) and runs its three cases (${L1_SUMMARY})" ;;
    *)
        bad "L1: the deployed suite did not pass under the clean environment (rc ${RC}; ${L1_SUMMARY:-no RESULT/SKIP line}) -- a present user bus is read as absent and the runner counts the exit as a FAIL (the CON-118 defect)" ;;
esac

# ── L2: positive control — the SAME bytes, the same clean env, one variable ──
# With XDG_RUNTIME_DIR exported the pre-fix probe works, so this case must hold
# for BOTH artifacts: it isolates the missing variable as the cause of L1 and
# proves the deployment itself is runnable here.
run XDG_RUNTIME_DIR="$STD_RUNTIME"
L2_SUMMARY="$(summary)"
case "$OUT" in
    *"RESULT: PASS=3 FAIL=0"*)
        ok "L2: positive control -- the same bytes pass with XDG_RUNTIME_DIR exported under the same clean environment (${L2_SUMMARY}), so the missing variable is the variable L1 moves and the deployment is runnable" ;;
    *)
        bad "L2: the deployed suite does not pass even with XDG_RUNTIME_DIR exported (rc ${RC}; ${L2_SUMMARY:-no RESULT/SKIP line}) -- the deployment cannot run here at all, so L1 proves nothing" ;;
esac

# ── L3: negative control — a topology that really is absent must NOT pass ────
# UB_STD_RUNTIME_DIR points the bus search at a directory with no socket, so no
# bus exists as far as the suite can see. A PASS here would mean the suite
# reports success without a bus, which would make L1's PASS blanket rather than
# a real observation of the live manager.
run UB_STD_RUNTIME_DIR="$NORUNTIME"
L3_SUMMARY="$(summary)"
if [ "$RC" -ne 0 ]; then
    ok "L3: negative control -- with the runtime dir pointed at a directory holding no bus the suite does NOT pass (rc ${RC}; ${L3_SUMMARY:-no RESULT/SKIP line}), so a PASS is not blanket-true"
else
    bad "L3: the suite PASSED although no bus was reachable at the standard runtime dir (rc 0; ${L3_SUMMARY:-no RESULT/SKIP line}) -- its PASS is blanket-true and proves nothing about the live manager"
fi

# ── L4: determinism — the same live observation twice must agree ────────────
run; a="${RC}:${L1_SUMMARY}"
run; b="${RC}:${L1_SUMMARY}"
if [ "$a" = "$b" ]; then
    ok "L4: the live observation is repeatable (identical rc and RESULT line on two runs under the clean environment)"
else
    bad "L4: the live observation is not repeatable ('${a}' then '${b}')"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed suite observed as a real process under a clean environment, artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
