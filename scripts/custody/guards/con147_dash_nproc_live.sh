#!/usr/bin/env bash
# scripts/custody/guards/con147_dash_nproc_live.sh
#
# Purpose : LIVE regression guard for CON-147 — host_guard.sh read the soft
#           RLIMIT_NPROC with `ulimit -u`, which dash (Debian/Ubuntu /bin/sh)
#           rejects, so run through `sh` the guard reported N=1
#           REASON=unreadable_ulimit and gate_runner.sh serialised every shard
#           plan. The defect is a property of a REAL shell process rejecting a
#           REAL builtin, so this guard OBSERVES that: it runs the DEPLOYED guard
#           under the host's real /bin/sh and reads the guard's own answer. No
#           part of the verdict is inferred from the source text — the pre-fix
#           source reads `ulimit -u`, which LOOKS correct in either shell, and
#           only a live /bin/sh says otherwise.
#
#           The live limit is real: the guard reads the soft "Max processes" value
#           from its own /proc/self/limits at run time.
#
# Usage   : con147_dash_nproc_live.sh [--artifact <path>]
#           --artifact   the host_guard.sh under test. Default: the repository's
#                        own scripts/fastcycle/lib/host_guard.sh. The CON-147
#                        custody pair points this at the artifact the live
#                        deployment target has installed, so the guard runs the
#                        DEPLOYED bytes, not the working tree.
#
# Inputs  : the artifact file; /bin/sh; bash; awk; sed; /proc/self/limits.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent, or the host's
#           /bin/sh ANSWERS `ulimit -u`, in which case the pre-fix defect cannot
#           be observed here and a PASS would be a bluff).
# Side-effects: none — no temporary tree, no files written.
# Deps    : bash, sh (dash), awk, grep, sed.
# Cross-refs: CON-147 (formerly CON-109/CON-117 on the vehicle); the item's own
#           regression test scripts/fastcycle/tests/test_host_guard_red.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 (control-needled instruments).
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path this repository declares.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/lib/host_guard.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

# ── the control needle: the instrument must be able to SEE a live limit ──────
# Reading the soft "Max processes" value from our own /proc/self/limits is the
# same source the fixed guard uses. A zero here means the instrument is blind and
# no later verdict means anything (§11.4.201(7)(b), §11.4.273).
LIVE_SOFT="$(awk '/^Max processes[ \t]/ && NF >= 4 { print $3; exit }' /proc/self/limits 2>/dev/null)"
case "${LIVE_SOFT:-}" in
    ''|*[!0-9]*) bad "N0: the soft Max processes value is unreadable in this process ('${LIVE_SOFT:-}') -- the instrument is blind"
                 LIVE_SOFT="" ;;
    *)           ok "N0: control needle -- this process's own soft Max processes value is readable (${LIVE_SOFT})" ;;
esac

# ── the live defect surface: does /bin/sh reject `ulimit -u`? ───────────────
# Pre-fix, the guard's ONLY source was `ulimit -u`. If the host's /bin/sh answers
# that builtin, the pre-fix defect cannot be observed here at all, so a PASS would
# be a bluff and this guard REFUSES (§11.4.6, §11.4.101).
SH_PATH="$(command -v sh || true)"
SH_REAL=""
[ -n "$SH_PATH" ] && SH_REAL="$(readlink -f "$SH_PATH" 2>/dev/null || printf '%s' "$SH_PATH")"
SH_ULIMIT="$(sh -c 'ulimit -u' 2>&1)"
SH_ULIMIT_RC=$?
if [ "$SH_ULIMIT_RC" -ne 0 ]; then
    ok "N1: the live /bin/sh (${SH_REAL:-unknown}) rejects 'ulimit -u' (rc ${SH_ULIMIT_RC}: ${SH_ULIMIT//$'\n'/ }) -- the pre-fix read had no live source on this host"
else
    bad "N1: the live /bin/sh (${SH_REAL:-unknown}) ANSWERS 'ulimit -u' (${SH_ULIMIT}) -- the pre-fix defect cannot be observed with this shell, refusing rather than passing"
fi

# ── the observation: the DEPLOYED guard, under the real /bin/sh ─────────────
# FC_GUARD_NPROC pins the core count so the run is deterministic; the thread limit
# is left to the LIVE read, which is exactly the value the defect broke.
run_guard() { # $1 = interpreter
    FC_GUARD_NPROC=64 FC_GUARD_THREADS=0 \
    FC_GUARD_MEM_TOTAL_KB=67108864 FC_GUARD_MEM_AVAIL_KB=67000000 \
    "$1" "$ARTIFACT" 1000000 2>&1
}

SH_OUT="$(run_guard sh)"; SH_OUT_RC=$?
SH_N="$(printf '%s\n' "$SH_OUT" | sed -n 's/^N=//p' | head -1)"
SH_REASON="$(printf '%s\n' "$SH_OUT" | sed -n 's/^REASON=//p' | head -1)"

case "$SH_OUT_RC" in
    0) ok "N2: the deployed guard ran under the real /bin/sh (rc 0)" ;;
    *) bad "N2: the deployed guard failed under the real /bin/sh (rc ${SH_OUT_RC})" "$SH_OUT" ;;
esac

case "${SH_REASON:-}" in
    unreadable_ulimit|unreadable_nproc)
        bad "N3: under the real /bin/sh the guard reports REASON=${SH_REASON} N=${SH_N:-?} -- the live thread limit is still unreadable (the CON-147 defect)" ;;
    '')
        bad "N3: under the real /bin/sh the guard printed no REASON= line" "$SH_OUT" ;;
    *)
        ok "N3: under the real /bin/sh the guard reads a live limit (REASON=${SH_REASON} N=${SH_N:-?})" ;;
esac

# The guard must not fall back to N=1: a serialised plan is the user-visible
# symptom this item names, and N=1 is also what the unreadable path returns.
case "${SH_N:-}" in
    ''|*[!0-9]*) bad "N4: the guard's N under /bin/sh is not a positive integer ('${SH_N:-}')" ;;
    1)           bad "N4: the guard's N under /bin/sh is 1 -- every shard plan would be serialised (the CON-147 symptom)" ;;
    *)           ok "N4: the guard's N under /bin/sh is ${SH_N} (> 1)" ;;
esac

# ── parity: bash must agree, so the fix is not a dash-only special case ─────
BASH_OUT="$(run_guard bash)"
BASH_N="$(printf '%s\n' "$BASH_OUT" | sed -n 's/^N=//p' | head -1)"
BASH_REASON="$(printf '%s\n' "$BASH_OUT" | sed -n 's/^REASON=//p' | head -1)"
if [ -n "${SH_N:-}" ] && [ -n "${BASH_N:-}" ] && [ "$SH_N" = "$BASH_N" ]; then
    ok "N5: the guard gives the same N under bash (${BASH_N}) as under /bin/sh (${SH_N}) -- REASON=${BASH_REASON:-?}"
else
    bad "N5: N differs between /bin/sh (${SH_N:-?}) and bash (${BASH_N:-?}) -- the fix did not make the two shells agree" "$BASH_OUT"
fi

# ── determinism: the same live observation twice must agree (§11.4.50) ──────
SH_OUT2="$(run_guard sh)"
SH_N2="$(printf '%s\n' "$SH_OUT2" | sed -n 's/^N=//p' | head -1)"
SH_REASON2="$(printf '%s\n' "$SH_OUT2" | sed -n 's/^REASON=//p' | head -1)"
if [ "${SH_N:-}" = "${SH_N2:-}" ] && [ "${SH_REASON:-}" = "${SH_REASON2:-}" ]; then
    ok "N6: the live observation is repeatable (N=${SH_N2} REASON=${SH_REASON2})"
else
    bad "N6: the live observation is not repeatable (${SH_N:-?}/${SH_REASON:-?} then ${SH_N2:-?}/${SH_REASON2:-?})"
fi

echo ""
if [ "$LIVE_SOFT" = "" ]; then
    echo "VERDICT: FAIL (control needle blind: no live limit was readable)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; live /bin/sh ${SH_REAL:-unknown}, live soft Max processes ${LIVE_SOFT})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
