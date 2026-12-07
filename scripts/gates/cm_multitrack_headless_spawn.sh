#!/usr/bin/env bash
# cm_multitrack_headless_spawn.sh — CM-MULTITRACK-HEADLESS-SPAWN gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(1) mandates the HEADLESS SPAWN PRIMITIVE of the multi-track ruler:
# workers launch through native headless `claude -p --output-format stream-json
# --verbose`, the worker's `session_id` is captured from the FIRST `init` event
# and never invented, and success/failure is read from the terminal event's
# `result.is_error` field — NEVER from the process exit code. §11.4.187(2) adds
# the auth-precedence half: every spawn `unset`s any ambient ANTHROPIC_API_KEY
# so a "subscription" worker cannot silently land on pay-per-token billing.
#
# This gate asserts, against the ruler's session launcher
# (`multitrack_sessions.sh`), that the spawn contract is PRESENT in the engine:
#   1. the stream-json headless invocation (`--output-format stream-json`) and
#      `--verbose`, without which `session_id` is not observable at all;
#   2. `session_id` capture (the init-event read);
#   3. the `is_error` terminal verdict — the ONE success signal the anchor
#      permits (exit-code-as-success-signal is a §11.4.6 guess);
#   4. resumption by captured id (`--resume`);
#   5. the ambient-key unset (the §11.4.196 precedence trap).
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# This gate asserts that the CONTRACT IS EXPRESSED in the launcher. It does NOT
# run a real headless worker (that needs live tokens and is the operator-
# scheduled live acceptance window §11.4.187 names), and it does not prove the
# launcher's control flow computes success correctly — no text instrument can.
# The behavioural proof is the launcher's own polarity test
# (`scripts/multitrack/test_multitrack_sessions*.sh`), which this gate does not
# replace. What the gate DOES catch is the regression that matters most: a
# launcher edited back to reading `$?`/exit code loses its `is_error` read and
# FAILs here.
#
# Every "absent" is control-needled (§11.4.273(7)(b)): before any PASS the gate
# must find a token it KNOWS is present through the SAME grep path it used for
# the required tokens; an instrument that cannot see the needle reports BLIND
# (exit 2), never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_headless_spawn.sh [--engine-dir <dir>] [--quiet]
#     --engine-dir <dir>  ruler engine directory (default: MULTITRACK_ENGINE_DIR
#                         env, else the sibling `../multitrack` relative to this
#                         gate script — i.e. constitution/scripts/multitrack/).
#     --quiet             suppress per-token PASS lines.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   MULTITRACK_ENGINE_DIR  env override (--engine-dir wins). Project-agnostic
#                          (§11.4.28): no consumer path is hardcoded.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Per-check PASS/FAIL lines on stdout, a summary line, and a final
#   `VERDICT: PASS|FAIL|BLIND` line that callers parse.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; no network, no commit, no device mutation).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, POSIX grep. Parses clean under bash -n.
#
# ── Cross-references ──────────────────────────────────────────────────────────
#   §11.4.187(1)(2) (headless spawn + auth precedence), §11.4.196(F)
#   (configured ≠ in use — hence an engine-file condition, not a config claim),
#   §11.4.273(7)(b) (control needle), §11.4.201(1) (a reject-everything gate is
#   itself a defect: the pristine engine MUST PASS), §1.1 (paired mutation).
#   Guide: docs/scripts/cm_multitrack_headless_spawn.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — PASS (contract present; needle proven; pristine engine).
#   1 — FAIL (a required part of the spawn contract is absent).
#   2 — BLIND / environment error (engine dir or launcher missing, or the
#       control needle cannot be seen) — never reported as PASS.
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="CM-MULTITRACK-HEADLESS-SPAWN"
LAUNCHER_NAME="multitrack_sessions.sh"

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
        -h|--help)    sed -n '1,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ ! -d "$engine_dir" ]; then
    echo "❌ ${GATE}: BLIND — engine directory not found: $engine_dir"; echo "VERDICT: BLIND"; exit 2
fi
launcher="${engine_dir}/${LAUNCHER_NAME}"
if [ ! -r "$launcher" ]; then
    echo "❌ ${GATE}: BLIND — launcher not readable: ${launcher}"; echo "VERDICT: BLIND"; exit 2
fi

fail=0
pass() { [ -n "$quiet" ] || echo "✅ $1"; }

# ── Control needle (§11.4.273(7)(b)): BEFORE any verdict the instrument must
# prove it can SEE, through the same path it will use below. The needle is a
# token guaranteed present in any real launcher — its own shebang — and the
# same `grep -F` decides presence for both the needle and the required tokens.
if ! grep -qF '#!' "$launcher"; then
    echo "❌ ${GATE}: BLIND — control needle ('#!') not found in ${launcher} through the gate's own read path; the instrument cannot see, so no absence it reports is evidence (§11.4.201(7)(b))"
    echo "VERDICT: BLIND"; exit 2
fi
pass "CONTROL NEEDLE: '#!' visible through the gate's read path (${LAUNCHER_NAME})"

# required <label> <fixed-string> — a fixed-string presence check on the launcher.
required() {
    local label="$1" needle="$2"
    if grep -qF -- "$needle" "$launcher"; then
        pass "${label}: present ('${needle}')"
    else
        echo "❌ ${label}: ABSENT ('${needle}') in ${LAUNCHER_NAME} — §11.4.187(1) spawn contract not expressed"
        fail=1
    fi
}

required "STREAM-JSON"        "stream-json"
required "VERBOSE"            "--verbose"
required "SESSION-ID"         "session_id"
required "RESULT-IS-ERROR"    "is_error"
required "RESUME"             "--resume"
required "AMBIENT-KEY-UNSET"  "unset ANTHROPIC_API_KEY"

echo "----------------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then
    echo "✅ ${GATE}: PASS — headless spawn contract present in ${LAUNCHER_NAME} (6/6 tokens, needle proven)"
    echo "VERDICT: PASS"
    exit 0
fi
echo "❌ ${GATE}: FAIL — the spawn contract is incomplete in ${LAUNCHER_NAME}"
echo "VERDICT: FAIL"
exit 1
