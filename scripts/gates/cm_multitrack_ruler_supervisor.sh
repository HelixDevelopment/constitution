#!/usr/bin/env bash
# cm_multitrack_ruler_supervisor.sh — CM-MULTITRACK-RULER-SUPERVISOR gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(3) mandates that the ruler's OWN state (per-track alias/session_id/
# worktree/last-verdict) is persisted DURABLY — write-temp-then-rename, NEVER
# tmpfs — so an external watchdog can detect a dead ruler PID and re-hydrate
# every track from the durable state plus the event stream, losing no work
# (§11.4.147 at the ruler layer). `multitrack_supervisor.sh` is that watchdog.
#
# This gate asserts FOUR conditions:
#   1. LIVENESS — the supervisor proves the ruler alive/dead from the process
#      (`kill -0`), never from an assumption (§11.4.180: liveness PROVEN before
#      any reaping);
#   2. RE-HYDRATION — a `rehydrate` path exists (the recovery the durable state
#      is FOR; state nobody re-reads is the §11.4.196(F) configured-≠-in-use
#      failure at the state layer);
#   3. NO TMPFS DEFAULT — the region-marked resolver `>>MRS_NO_TMPFS_DEFAULT`
#      (the block the engine marks "so the gate can assert this exact function
#      body never mentions XDG_RUNTIME_DIR") contains no `XDG_RUNTIME_DIR`, no
#      `/tmp`, `/run`, `/dev/shm` or `/var/tmp`;
#   4. RESOLVED PATH IS DURABLE — executed, not inferred: the supervisor's own
#      `status` is run with the override cleared, and the state file path it
#      RESOLVES must be absolute and outside the volatile filesystems. This is
#      the condition the region marker documents, checked on the value the
#      program actually computes (§11.4.201(12)).
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# Conditions 1-3 are static over the script; condition 4 runs the READ-ONLY
# `status` subcommand (no state is created) so it is a real computed value, not
# a grep. The gate does NOT kill a ruler and watch a re-hydration (destructive —
# the engine's own test `test_multitrack_supervisor.sh` does that in a sandbox,
# in 2 s, and this gate does not replace it).
#
# Every absence is control-needled (§11.4.273(7)(b)): the file's own shebang
# must be visible through the same read path first, else BLIND.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_ruler_supervisor.sh [--engine-dir <dir>] [--quiet]
#     --engine-dir <dir>  ruler engine directory (default: MULTITRACK_ENGINE_DIR
#                         env, else the sibling `../multitrack`).
#     --quiet             suppress per-check PASS lines.
#
# ── Inputs / Outputs / Side-effects / Dependencies ───────────────────────────
#   MULTITRACK_ENGINE_DIR (env; --engine-dir wins). Prints per-check PASS/FAIL
#   lines + `VERDICT: PASS|FAIL|BLIND`. Side-effects: none (status is read-only;
#   MT_RULER_STATE_DIR and XDG_RUNTIME_DIR are cleared for that one call so the
#   DEFAULT resolution is what is measured). bash + POSIX grep. Parses clean
#   under bash -n.
#
# ── Cross-references ──────────────────────────────────────────────────────────
#   §11.4.187(3), §11.4.147 (crashed-agent recovery), §11.4.180 (liveness proven
#   before reaping), §11.4.196(F), §11.4.201(12), §11.4.273(7)(b), §1.1. Guide:
#   docs/scripts/cm_multitrack_ruler_supervisor.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (script missing, needle invisible, or the resolved
#   state path cannot be extracted — never reported as PASS).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="CM-MULTITRACK-RULER-SUPERVISOR"
SUP_NAME="multitrack_supervisor.sh"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# The engine directory is the scan root for every check below, so an ambient value pointing anywhere else forges the
# verdict: only the shipped engine beside this gate is a legitimate target, anything else needs the test switch.
cm_gate_env_set engine_dir MULTITRACK_ENGINE_DIR "${SCRIPT_DIR}/../multitrack" path
quiet=""
while [ $# -gt 0 ]; do
    case "$1" in
        --engine-dir) engine_dir="$2"; shift 2 ;;
        --quiet)      quiet="1"; shift ;;
        -h|--help)    sed -n '1,52p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ ! -d "$engine_dir" ]; then
    echo "❌ ${GATE}: BLIND — engine directory not found: $engine_dir"; echo "VERDICT: BLIND"; exit 2
fi
sup="${engine_dir}/${SUP_NAME}"
if [ ! -r "$sup" ]; then
    echo "❌ ${GATE}: BLIND — supervisor not readable: ${sup}"; echo "VERDICT: BLIND"; exit 2
fi

fail=0
pass() { [ -n "$quiet" ] || echo "✅ $1"; }

if ! grep -qF '#!' "$sup"; then
    echo "❌ ${GATE}: BLIND — control needle ('#!') not visible through the gate's own read path in ${sup}; no absence it reports is evidence"
    echo "VERDICT: BLIND"; exit 2
fi
pass "CONTROL NEEDLE: '#!' visible through the gate's read path (${SUP_NAME})"

# ── 1. LIVENESS ──────────────────────────────────────────────────────────────
if grep -qF 'kill -0' "$sup"; then
    pass "LIVENESS: 'kill -0' proof present"
else
    echo "❌ LIVENESS: ABSENT ('kill -0') — the supervisor would act on an unproven liveness signal (§11.4.180)"; fail=1
fi

# ── 2. RE-HYDRATION ──────────────────────────────────────────────────────────
if grep -qi 'rehydrate' "$sup"; then
    pass "REHYDRATION: 'rehydrate' path present"
else
    echo "❌ REHYDRATION: ABSENT ('rehydrate') — durable state nothing re-reads recovers nothing"; fail=1
fi

# ── 3. NO TMPFS DEFAULT (the engine's own region marker) ─────────────────────
region="$(sed -n '/>>MRS_NO_TMPFS_DEFAULT/,/<<MRS_NO_TMPFS_DEFAULT/p' "$sup")"
if [ -z "$region" ]; then
    echo "❌ NO-TMPFS-DEFAULT: the region marker >>MRS_NO_TMPFS_DEFAULT/<<MRS_NO_TMPFS_DEFAULT is absent — the assertable unit is gone, so the no-tmpfs default cannot be checked at all"
    fail=1
else
    bad=""
    for pat in 'XDG_RUNTIME_DIR' '/tmp' '/run' '/dev/shm' '/var/tmp'; do
        if grep -qF -- "$pat" <<<"$region"; then bad="${bad} '${pat}'"; fi
    done
    if [ -z "$bad" ]; then
        pass "NO-TMPFS-DEFAULT: the region-marked resolver mentions none of XDG_RUNTIME_DIR//tmp//run//dev/shm//var/tmp"
    else
        echo "❌ NO-TMPFS-DEFAULT: the region-marked resolver mentions${bad} — a tmpfs default loses the ruler state on reboot (§11.4.187(3))"
        fail=1
    fi
fi

# ── 4. RESOLVED PATH IS DURABLE (executed, not inferred) ─────────────────────
resolved_out="$(env -u MT_RULER_STATE_DIR -u XDG_RUNTIME_DIR bash "$sup" status 2>&1)"
resolved_path="$(sed -n 's/.*(\(\/[^)]*\)).*/\1/p' <<<"$resolved_out" | tail -n 1)"
if [ -z "$resolved_path" ]; then
    echo "❌ ${GATE}: BLIND — the supervisor's own 'status' printed no absolute state path (output: $(printf '%s' "$resolved_out" | head -n 1)); no verdict on durability is possible"
    echo "VERDICT: BLIND"; exit 2
fi
case "$resolved_path" in
    /tmp/*|/run/*|/dev/shm/*|/var/tmp/*)
        echo "❌ RESOLVED-DURABLE: 'status' resolves the state file to a VOLATILE path: ${resolved_path}"; fail=1 ;;
    *)
        pass "RESOLVED-DURABLE: 'status' resolves the state file to ${resolved_path} (absolute, outside /tmp /run /dev/shm /var/tmp)" ;;
esac

echo "----------------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then
    echo "✅ ${GATE}: PASS — liveness proof + rehydration + durable (non-tmpfs) ruler state, statically AND on the resolved value"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ ${GATE}: FAIL — the ruler supervisor's durable-state contract is incomplete in ${SUP_NAME}"
echo "VERDICT: FAIL"; exit 1
