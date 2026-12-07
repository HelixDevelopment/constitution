#!/usr/bin/env bash
# ============================================================================
# lumen_stdio_eof_wrapper.sh — run `lumen stdio`, mapping ONE known shutdown shape to exit 0
# ============================================================================
# Purpose      ory/lumen v0.0.42 (built with modelcontextprotocol/go-sdk v1.3.1) exits 1 and prints
#              "Error: server is closing: EOF" (plus the cobra usage block) in exactly this case:
#              the client sent a request, then closed stdin BEFORE the server wrote the response.
#              The SDK drops that response (stdout stays 0 bytes) and returns an error that
#              wraps EOF. A client that hangs up on purpose then sees "exit status 1".
#              A hang-up with nothing in flight already exits 0 (no mapping needed).
#              This wrapper reports success ONLY for that shape. It does NOT recover the dropped
#              response, and it makes the wrapper report 0 for a request whose answer was lost.
#              Upstream cause + report draft: docs/upstream/ory_lumen_stdio_eof_exit_status.md
#              (draft, not posted). Retire this wrapper once lumen ships go-sdk >= v1.8.0.
# Usage        lumen_stdio_eof_wrapper.sh [lumen-stdio-args...]
# Inputs       LUMEN_BIN   lumen binary (default: `lumen` on PATH)
#              stdin       MCP JSON-RPC stream, passed to lumen unchanged
# Outputs      stdout: lumen's stdout (direct fd, no buffering stage). stderr: lumen's stderr,
#              passed through live and also captured in a private scratch file for the decision.
# Exit         0   lumen exited 1 AND its stderr holds the exact line
#                  "Error: server is closing: EOF"
#              4   lumen binary missing, not a regular file, or not executable
#              5   scratch dir / fifo could not be created
#              else lumen's own status, UNCHANGED (other exit-1 causes, 128+n for signals, crashes).
# Signals      SIGTERM, SIGHUP and SIGINT sent to the wrapper are forwarded to lumen; the wrapper
#              waits for lumen to exit and returns its status (143/129/130 when lumen dies of it),
#              and removes its scratch dir only after lumen and the stderr tee are gone.
# Side-effects one mktemp -d scratch dir (0700, under $TMPDIR) with a fifo + stderr capture,
#              removed on exit (rm -rf of a "${scratch:?}" path; the wrapper stays standalone, so
#              it does not source scripts/lib/safe_rm.sh).
# Known noise  when lumen dies of a signal, bash may print its job-status line on stderr.
# Dependencies bash >= 4.4, mkfifo, mktemp, tee, grep, kill. Target shell is bash (§11.4.67);
#              `bash -n` clean.
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh
set -uo pipefail
LUMEN_BIN="${LUMEN_BIN:-$(command -v lumen 2>/dev/null || true)}"
if [ -z "$LUMEN_BIN" ] || [ ! -f "$LUMEN_BIN" ] || [ ! -x "$LUMEN_BIN" ]; then
    echo "lumen_stdio_eof_wrapper: lumen binary missing, not a file, or not executable: '${LUMEN_BIN}'" >&2
    exit 4
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lumen_eof.XXXXXX")" || exit 5
errf="$scratch/err"
lpid=""; teepid=""
cleanup() { rm -rf "${scratch:?}"; }
trap cleanup EXIT
mkfifo "$scratch/fifo" || exit 5

# live stderr pass-through + capture via a fifo, so the tee pid is known (no process substitution)
tee "$errf" <"$scratch/fifo" >&2 &
teepid=$!

# lumen runs in the background so signals can be forwarded; <&0 keeps the client's stdin
# (a background job would otherwise get /dev/null).
"$LUMEN_BIN" stdio "$@" <&0 2>"$scratch/fifo" &
lpid=$!
forward() { kill -s "$1" "$lpid" 2>/dev/null; }   # FORWARD-SIGNALS
trap 'forward TERM' TERM
trap 'forward HUP' HUP
trap 'forward INT' INT

rc=0
wait "$lpid"; rc=$?
# a trapped signal interrupts `wait`; keep waiting until lumen is really gone
while kill -0 "$lpid" 2>/dev/null; do wait "$lpid"; rc=$?; done
# lumen has exited, the fifo writer is closed: tee drains and ends; wait so the capture is complete
wait "$teepid" 2>/dev/null || true

if [ "$rc" -eq 1 ] && grep -qx 'Error: server is closing: EOF' "$errf"; then
    exit 0 # MAP-EOF-TO-ZERO
fi
exit "$rc"
