#!/usr/bin/env bash
# cm_multitrack_fallback_monitor.sh — CM-MULTITRACK-FALLBACK-MONITOR gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(2) mandates per-subscription auth + RATE-LIMIT FALLBACK in the ruler
# engine: a captured rate-limit signature (`isApiErrorMessage` + a 429 status, in
# the camelCase interactive shape `"apiErrorStatus":429` OR the snake_case
# headless shape `"api_error_status":429`) must be recognised, the affected
# track REBOUND onto the next healthy alias, and — when every alias is cooled —
# the track bounded-parked (§11.4.101) rather than hanging. §11.4.196(B) adds
# the reason-class split (`session` / `weekly` / `subscription`) with a
# DIFFERENT operational-again window per class.
#
# This gate asserts the monitor (`multitrack_fallback_monitor.sh`) EXPRESSES
# that contract:
#   1. the 429 signature is matched in the shape-common form (`:429`), so both
#      the interactive camelCase and the headless snake_case result lines match —
#      a camelCase-only matcher matched NO real headless line (measured
#      2026-07-12, and the engine default then never fired);
#   2. the `weekly` and `session` reason classes are distinguished;
#   3. a rebind operation exists (the recovery path is code, not prose).
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# Static, over the engine file: it proves the detection + rebind surface is
# EXPRESSED, not that it fires on a live 429 (that needs live tokens, the
# operator-scheduled acceptance window §11.4.187 names). The behavioural proof
# is the engine's own polarity test
# (`scripts/multitrack/test_multitrack_native_first_fallback.sh`, which
# reproduces the defect in RED mode and exits 0 only when the reproduction
# holds). A `subscription`-class check is NOT asserted here because the monitor
# does not express it in words today — asserting it would be a false FAIL, and
# the honest gap is recorded in the guide instead of being papered over.
#
# Every absence is control-needled (§11.4.273(7)(b)): the same `grep -F` path
# must first find a token known present, else the gate reports BLIND.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_fallback_monitor.sh [--engine-dir <dir>] [--quiet]
#     --engine-dir <dir>  ruler engine directory (default: MULTITRACK_ENGINE_DIR
#                         env, else the sibling `../multitrack`).
#     --quiet             suppress per-token PASS lines.
#
# ── Inputs / Outputs / Side-effects / Dependencies ───────────────────────────
#   MULTITRACK_ENGINE_DIR (env override; --engine-dir wins). Prints per-check
#   PASS/FAIL lines plus a final `VERDICT: PASS|FAIL|BLIND`; read-only; needs
#   only bash + POSIX grep. Parses clean under bash -n.
#
# ── Cross-references ──────────────────────────────────────────────────────────
#   §11.4.187(2), §11.4.196(B) (reason classes + per-class window), §11.4.101
#   (bounded park), §11.4.273(7)(b), §11.4.201(1), §1.1. Guide:
#   docs/scripts/cm_multitrack_fallback_monitor.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL (a part of the fallback contract is absent) · 2 BLIND
#   (engine/monitor missing, or the control needle cannot be seen).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="CM-MULTITRACK-FALLBACK-MONITOR"
MONITOR_NAME="multitrack_fallback_monitor.sh"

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
        -h|--help)    sed -n '1,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ ! -d "$engine_dir" ]; then
    echo "❌ ${GATE}: BLIND — engine directory not found: $engine_dir"; echo "VERDICT: BLIND"; exit 2
fi
monitor="${engine_dir}/${MONITOR_NAME}"
if [ ! -r "$monitor" ]; then
    echo "❌ ${GATE}: BLIND — monitor not readable: ${monitor}"; echo "VERDICT: BLIND"; exit 2
fi

fail=0
pass() { [ -n "$quiet" ] || echo "✅ $1"; }

# Control needle (§11.4.273(7)(b)) — same read path, token known present.
if ! grep -qF '#!' "$monitor"; then
    echo "❌ ${GATE}: BLIND — control needle ('#!') not visible through the gate's own read path in ${monitor}; no absence it reports is evidence"
    echo "VERDICT: BLIND"; exit 2
fi
pass "CONTROL NEEDLE: '#!' visible through the gate's read path (${MONITOR_NAME})"

required() {
    local label="$1" needle="$2"
    if grep -qF -- "$needle" "$monitor"; then
        pass "${label}: present ('${needle}')"
    else
        echo "❌ ${label}: ABSENT ('${needle}') in ${MONITOR_NAME} — §11.4.187(2) fallback contract not expressed"
        fail=1
    fi
}

required "429-SIGNATURE"     ":429"
required "CLASS-WEEKLY"      "weekly"
required "CLASS-SESSION"     "session"
required "REBIND-OPERATION"  "rebind"

echo "----------------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then
    echo "✅ ${GATE}: PASS — 429 detection + session/weekly classes + rebind present in ${MONITOR_NAME} (4/4 tokens, needle proven)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ ${GATE}: FAIL — the rate-limit fallback contract is incomplete in ${MONITOR_NAME}"
echo "VERDICT: FAIL"; exit 1
