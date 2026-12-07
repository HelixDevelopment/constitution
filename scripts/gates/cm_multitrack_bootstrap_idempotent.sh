#!/usr/bin/env bash
# cm_multitrack_bootstrap_idempotent.sh — CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(4) mandates ONE IDEMPOTENT bootstrap command that wires the whole
# ruler out of the box, auto-invoked on every constitution pull. Idempotence is
# a MECHANICAL property, not a claim: a second run must be a byte-stable no-op.
# The property is decided by two conditions in the bootstrap itself:
#   1. REPEATABLE CREATION — every directory it creates is created with `mkdir -p`
#      (a bare `mkdir` fails EEXIST on the second run, which is precisely how an
#      "idempotent" bootstrap stops being idempotent);
#   2. EXISTENCE GUARD — it recognises work already done (`already` / `no-op`
#      markers) instead of unconditionally reapplying it.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# A static instrument over the script text. It proves the idempotence
# MECHANISMS are present; it does not execute the bootstrap (which installs a
# cwd-hook symlink and validates a consumer config — running it from a gate
# would mutate the host, §11.4.287). The behavioural proof is the engine's own
# polarity test `scripts/multitrack/test_multitrack_bootstrap.sh`, which builds
# its sandbox and asserts the second-run no-op; this gate does not replace it.
#
# Every absence is control-needled (§11.4.273(7)(b)): the same `grep -F` path
# must first find a token known present, else BLIND.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_bootstrap_idempotent.sh [--engine-dir <dir>] [--quiet]
#     --engine-dir <dir>  ruler engine directory (default: MULTITRACK_ENGINE_DIR
#                         env, else the sibling `../multitrack`).
#     --quiet             suppress per-token PASS lines.
#
# ── Inputs / Outputs / Side-effects / Dependencies ───────────────────────────
#   MULTITRACK_ENGINE_DIR (env; --engine-dir wins). Prints per-check PASS/FAIL
#   lines and a final `VERDICT: PASS|FAIL|BLIND`. Read-only; bash + POSIX grep.
#   Parses clean under bash -n.
#
# ── Cross-references ──────────────────────────────────────────────────────────
#   §11.4.187(4), §11.4.273(7)(b), §11.4.201(1), §11.4.287 (no host mutation
#   from a gate), §1.1. Guide: docs/scripts/cm_multitrack_bootstrap_idempotent.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (engine/bootstrap missing, or needle not visible).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT"
BOOTSTRAP_NAME="multitrack_bootstrap.sh"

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
        -h|--help)    sed -n '1,48p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ ! -d "$engine_dir" ]; then
    echo "❌ ${GATE}: BLIND — engine directory not found: $engine_dir"; echo "VERDICT: BLIND"; exit 2
fi
boot="${engine_dir}/${BOOTSTRAP_NAME}"
if [ ! -r "$boot" ]; then
    echo "❌ ${GATE}: BLIND — bootstrap not readable: ${boot}"; echo "VERDICT: BLIND"; exit 2
fi

fail=0
pass() { [ -n "$quiet" ] || echo "✅ $1"; }

if ! grep -qF '#!' "$boot"; then
    echo "❌ ${GATE}: BLIND — control needle ('#!') not visible through the gate's own read path in ${boot}; no absence it reports is evidence"
    echo "VERDICT: BLIND"; exit 2
fi
pass "CONTROL NEEDLE: '#!' visible through the gate's read path (${BOOTSTRAP_NAME})"

required() {
    local label="$1" needle="$2"
    if grep -qF -- "$needle" "$boot"; then
        pass "${label}: present ('${needle}')"
    else
        echo "❌ ${label}: ABSENT ('${needle}') in ${BOOTSTRAP_NAME} — §11.4.187(4) idempotence mechanism not expressed"
        fail=1
    fi
}

required "REPEATABLE-MKDIR"  "mkdir -p"
required "NOOP-MARKER"       "no-op"
required "EXISTS-GUARD"      "already"

# Parseability: a bootstrap that does not parse cannot run twice at all (§11.4.67).
if bash -n "$boot" 2>/dev/null; then
    pass "PARSEABILITY: ${BOOTSTRAP_NAME} parses clean under bash -n"
else
    echo "❌ PARSEABILITY: ${BOOTSTRAP_NAME} fails bash -n"; fail=1
fi

echo "----------------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then
    echo "✅ ${GATE}: PASS — repeatable creation + no-op marker + existence guard present in ${BOOTSTRAP_NAME} (needle proven)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ ${GATE}: FAIL — the bootstrap's idempotence mechanism is incomplete in ${BOOTSTRAP_NAME}"
echo "VERDICT: FAIL"; exit 1
