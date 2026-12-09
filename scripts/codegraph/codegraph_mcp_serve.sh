#!/usr/bin/env bash
# scripts/codegraph/codegraph_mcp_serve.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The ONE command every agent's MCP configuration should launch for CodeGraph.
#   `codegraph serve --mcp` on its own is NOT safe to register: by default the
#   server starts a FILE WATCHER that auto-syncs (WRITES) the index and it
#   daemonises past its parent, so an agent that merely opens a read-only query
#   session can collide with an in-flight `codegraph_safe.sh` index run and, in
#   the incident that motivated this wrapper, killed ~85 minutes of index work
#   with "database is locked" and left a stray daemon behind.
#
#   This wrapper makes the MCP server a TRUE READER:
#     * `--no-watch`        ALWAYS passed, never optional — no auto-sync, so the
#                           server never writes the index (§11.4.80 one writer)
#     * `--no-telemetry`    ALWAYS passed — no usage telemetry leaves the host
#                           (§11.4.10 / measured per-host FACT, never assumed)
#     * the project path    resolved once, absolutely, so the server indexes the
#                           tree the agent is actually working in
#   The write path stays exactly where it belongs: scripts/codegraph/
#   codegraph_safe.sh, the single writer entry (§11.4.80(5)).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   codegraph_mcp_serve.sh [--project DIR] [--bin PATH] [--print-command] [-h]
#
#     --project DIR      project root to serve (default: $CODEGRAPH_MCP_PROJECT,
#                        else the git top level of $PWD, else $PWD)
#     --bin PATH         codegraph executable (default: $CODEGRAPH_BIN, else
#                        `codegraph` on PATH)
#     --print-command    print the exact argv this wrapper would exec and exit 0
#                        (used by the installer and by tests to assert the
#                        read-only flags without launching a server)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Default mode: execs the server on stdio (MCP transport). Nothing else on
#   stdout — an MCP client reads framing from it, so no banner is ever printed.
#   --print-command: one TAB-separated line: BIN<TAB>arg<TAB>arg…
#   Diagnostics (missing binary, unresolvable project) go to stderr.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  --print-command succeeded, or the caller's -h
#   2  usage error, codegraph binary absent, or the project root is not a directory
#   *  otherwise the server's own exit status (exec'd, not wrapped)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes NOTHING: no index write (that is --no-watch), no lock, no temp file,
#   no telemetry. Reads the project root's git metadata to resolve the path.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git (optional, project-root discovery), the codegraph CLI.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.275 (structural index reachable to every agent + the one-writer rule),
#   §11.4.78, §11.4.80(4)-(8), §11.4.201 (fail loudly, never silently degrade),
#   §11.4.289 (no stubs — the server launched is the real tool), §11.4.10.
#   Writer seam: scripts/codegraph/codegraph_safe.sh.
#   Registered by: scripts/agent_extensions/install_agent_extensions.sh
#   Docs: docs/scripts/codegraph_mcp_serve.md, docs/guides/agent_extensions_installer.md
#   Tests: tests/extensions/test_codegraph_mcp_serve.sh
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

PROJECT=${CODEGRAPH_MCP_PROJECT:-}
BIN=${CODEGRAPH_BIN:-}
PRINT_ONLY=0

usage() { sed -n '2,58p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --project) PROJECT=${2:-}; [ -n "$PROJECT" ] || { echo "codegraph_mcp_serve: --project needs a value" >&2; exit 2; }; shift 2 ;;
        --bin)     BIN=${2:-};     [ -n "$BIN" ]     || { echo "codegraph_mcp_serve: --bin needs a value" >&2; exit 2; }; shift 2 ;;
        --print-command) PRINT_ONLY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "codegraph_mcp_serve: unknown argument: $1" >&2; exit 2 ;;
    esac
done

# ── resolve the project root ────────────────────────────────────────────────
if [ -z "$PROJECT" ]; then
    PROJECT=$PWD
    if command -v git >/dev/null 2>&1; then
        _top=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) || _top=""
        [ -n "$_top" ] && PROJECT=$_top
    fi
fi
PROJECT=$(cd -- "$PROJECT" 2>/dev/null && pwd -P) || {
    echo "codegraph_mcp_serve: project root is not a directory: ${PROJECT:-<empty>}" >&2
    exit 2
}

# ── resolve the binary ──────────────────────────────────────────────────────
if [ -z "$BIN" ]; then
    BIN=$(command -v codegraph 2>/dev/null) || BIN=""
fi
if [ -z "$BIN" ] || [ ! -x "$BIN" ]; then
    echo "codegraph_mcp_serve: the codegraph CLI was not found (set CODEGRAPH_BIN or --bin)" >&2
    exit 2
fi

# The read-only flag set is a CONTRACT, not a default: a missing --no-watch turns
# this server back into an index WRITER (§11.4.80) and a missing --no-telemetry
# silently ships usage data off the host. Asserted here so --print-command and
# the real exec can never drift apart.
ARGS=(serve --mcp --no-watch --no-telemetry --path "$PROJECT")

if [ "$PRINT_ONLY" -eq 1 ]; then
    printf '%s' "$BIN"
    for a in "${ARGS[@]}"; do printf '\t%s' "$a"; done
    printf '\n'
    exit 0
fi

exec "$BIN" "${ARGS[@]}"
