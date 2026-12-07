#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_multitrack_bind_on_start.sh — CM-MULTITRACK-BIND-ON-START gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.187(4) mandates that the ruler wires itself "out of the box (cwd-hook
# install, config validation, reconciliation)", and §11.4.187(4) again that "the
# `conductor:`-designated alias is NEVER bound into a track worktree (the
# resolver returns nothing for it) so the conductor always runs from the main
# checkout". Two files carry that binding contract:
#   A. `multitrack_cwd_hook.sh` — the hook that binds a session to its track on
#      START: it exposes an install path (`--install` → a symlink under
#      `~/.local/bin` the agent toolkit calls on cwd change) and writes the
#      session binding into the ruler registry (`registry`);
#   B. `multitrack_resolve_worktree.sh` — the resolver, which must carry the
#      `conductor` exclusion so the conductor is never displaced into a track.
# BOTH files must express their half; a hook nothing installs is the
# §11.4.196(F) configured-≠-in-use state, and a resolver without the conductor
# guard silently binds the conductor into a worktree.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# Static over the two engine files: it proves the binding surface and the
# conductor exclusion are EXPRESSED, not that a given host has the symlink
# installed (that is the consumer's install step, and a gate that demanded it
# would fail on a fresh clone — the §11.4.201(1) false-positive refusal).
#
# Every absence is control-needled (§11.4.273(7)(b)): per FILE, the same
# `grep -F` path must first find a token known present in that file, else BLIND.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_bind_on_start.sh [--engine-dir <dir>] [--quiet]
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
#   §11.4.187(4), §11.4.196(F) (configured ≠ in use), §11.4.273(7)(b),
#   §11.4.201(1), §1.1. Guide: docs/scripts/cm_multitrack_bind_on_start.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (a file is missing or a needle cannot be seen).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="CM-MULTITRACK-BIND-ON-START"
HOOK_NAME="multitrack_cwd_hook.sh"
RESOLVER_NAME="multitrack_resolve_worktree.sh"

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
        -h|--help)    sed -n '1,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ ! -d "$engine_dir" ]; then
    echo "❌ ${GATE}: BLIND — engine directory not found: $engine_dir"; echo "VERDICT: BLIND"; exit 2
fi
hook="${engine_dir}/${HOOK_NAME}"
resolver="${engine_dir}/${RESOLVER_NAME}"
for f in "$hook" "$resolver"; do
    if [ ! -r "$f" ]; then
        echo "❌ ${GATE}: BLIND — not readable: ${f}"; echo "VERDICT: BLIND"; exit 2
    fi
    if ! grep -qF '#!' "$f"; then
        echo "❌ ${GATE}: BLIND — control needle ('#!') not visible through the gate's own read path in ${f}; no absence it reports is evidence"
        echo "VERDICT: BLIND"; exit 2
    fi
    [ -n "$quiet" ] || echo "✅ CONTROL NEEDLE: '#!' visible in $(basename "$f")"
done

fail=0
pass() { [ -n "$quiet" ] || echo "✅ $1"; }
required_in() { # <file> <label> <needle>
    local f="$1" label="$2" needle="$3"
    if grep -qF -- "$needle" "$f"; then
        pass "${label}: present ('${needle}') in $(basename "$f")"
    else
        echo "❌ ${label}: ABSENT ('${needle}') in $(basename "$f") — §11.4.187(4) bind-on-start contract not expressed"
        fail=1
    fi
}

required_in "$hook"     "INSTALL-ENTRY"       "--install"
required_in "$hook"     "PATH-INSTALL-TARGET" ".local/bin"
required_in "$hook"     "REGISTRY-WRITE"      "registry"
required_in "$resolver" "CONDUCTOR-EXCLUSION" "conductor"

echo "----------------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then
    echo "✅ ${GATE}: PASS — hook install path + registry binding + conductor exclusion present (4/4 tokens across 2 files, needles proven)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ ${GATE}: FAIL — the bind-on-start contract is incomplete across the hook and resolver"
echo "VERDICT: FAIL"; exit 1
