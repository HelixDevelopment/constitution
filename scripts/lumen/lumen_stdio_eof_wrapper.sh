#!/usr/bin/env bash
# ============================================================================
# lumen_stdio_eof_wrapper.sh — run `lumen stdio`, mapping ONLY its clean-EOF shutdown to exit 0
# ============================================================================
# Purpose      ory/lumen's MCP server (`lumen stdio`) answers a normal client hang-up (stdin EOF)
#              with exit status 1 and the stderr line "Error: server is closing: EOF". A client
#              that closes the pipe on purpose then reports "lumen exited with status 1". This
#              wrapper treats exactly that shutdown as success. Upstream report draft:
#              docs/upstream/ory_lumen_stdio_eof_exit_status.md (not posted).
# Usage        lumen_stdio_eof_wrapper.sh [lumen-stdio-args...]
# Inputs       LUMEN_BIN   lumen binary (default: `lumen` on PATH)
#              stdin       MCP JSON-RPC stream, passed through unchanged
# Outputs      stdout: lumen's stdout, unbuffered pass-through. stderr: lumen's stderr, passed
#              through live (and also kept in a private scratch file to decide the mapping).
# Exit         0   lumen exited 1 AND its stderr contains the exact line
#                  "Error: server is closing: EOF"
#              4   lumen binary missing / not executable (nothing is mapped)
#              else lumen's own status, UNCHANGED (other exit 1 causes, signals 128+n, crashes).
# Side-effects one mktemp -d scratch dir (0700) holding a fifo + stderr capture, removed on exit.
# Limits       Signals sent to the wrapper are not forwarded to lumen while it runs (bash runs
#              traps after the child exits); kill the lumen child, or close stdin, to stop it.
# Dependencies bash >= 4.4, mkfifo, mktemp, tee, grep. bash-only script (arrays/pipefail);
#              target shell is bash, checked with bash -n (§11.4.67).
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh
set -uo pipefail
LUMEN_BIN="${LUMEN_BIN:-$(command -v lumen 2>/dev/null || true)}"
if [ -z "$LUMEN_BIN" ] || [ ! -x "$LUMEN_BIN" ]; then
    echo "lumen_stdio_eof_wrapper: lumen binary missing or not executable: '${LUMEN_BIN}'" >&2
    exit 4
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lumen_eof.XXXXXX")" || exit 5
errf="$scratch/err"
trap 'rm -rf "${scratch:?}"' EXIT
mkfifo "$scratch/fifo" || exit 5
# live stderr pass-through + capture, via a fifo so the tee pid is known (no process substitution)
tee "$errf" <"$scratch/fifo" >&2 &
teepid=$!

"$LUMEN_BIN" stdio "$@" 2>"$scratch/fifo"
rc=$?
# lumen has exited, fifo writer closed: tee drains and ends; wait so the capture file is complete
wait "$teepid" 2>/dev/null || true

if [ "$rc" -eq 1 ] && grep -qx 'Error: server is closing: EOF' "$errf"; then
    exit 0 # MAP-EOF-TO-ZERO
fi
exit "$rc"
