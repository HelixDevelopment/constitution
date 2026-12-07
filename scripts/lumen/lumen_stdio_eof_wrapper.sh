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
#              passed through live and also captured (unbounded, held in an unlinked file) to
#              decide the mapping.
# Exit         0   lumen exited 1 AND its stderr holds the exact line
#                  "Error: server is closing: EOF"
#              4   lumen binary missing, not a regular file, or not executable
#              6   scratch dir / capture file / fifo could not be created (NOT lumen_mcp.sh's 5,
#                  which means a live `lumen index` writer)
#              else lumen's own status, UNCHANGED (other exit-1 causes, 128+n for signals, crashes).
# Signals      SIGTERM, SIGHUP and SIGINT sent to the wrapper are forwarded to lumen (also when
#              they arrive during start-up: the traps are installed before anything is forked, and
#              a forwarded signal is re-sent every 0.2 s, at most 5 times, until lumen is gone);
#              the wrapper waits for lumen and returns its real status (143/129/130 when lumen dies
#              of the signal). lumen is started with SIGINT/SIGQUIT reset to default, because a
#              background child of a non-interactive bash inherits them as IGNORED (and Go keeps
#              an inherited ignore), which made a forwarded INT a no-op.
#              SIGKILL of the wrapper cannot be trapped: where setpriv exists lumen is started
#              with --pdeathsig TERM so it stops too; without setpriv lumen keeps running until
#              its stdin closes (residual, documented).
# Side-effects the scratch dir (0700 under $TMPDIR) exists only for the first few milliseconds:
#              the stderr capture and the fifo are opened and then unlinked, and the dir removed,
#              before lumen starts; so nothing is left even after SIGKILL.
# Known noise  when lumen dies of a signal, bash may print its job-status line on stderr.
# Dependencies bash >= 4.4, mkfifo, mktemp, tee, grep, kill; optional setpriv (util-linux).
#              Target shell is bash (§11.4.67); `bash -n` clean.
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh
#              Guide: docs/scripts/lumen_stdio_eof_wrapper.md
set -uo pipefail

# ---- signal handling FIRST (before any fork), so a start-up signal is never lost ----------------
lpid=""; teepid=""; pending=""; pnum=0
forward() { [ -n "$lpid" ] && kill -s "$1" "$lpid" 2>/dev/null; return 0; }
on_sig() { # $1 name $2 number
    pending="$1"; pnum="$2"; forward "$1"
}
trap 'on_sig TERM 15' TERM
trap 'on_sig HUP 1' HUP
trap 'on_sig INT 2' INT

LUMEN_BIN="${LUMEN_BIN:-$(command -v lumen 2>/dev/null || true)}"
if [ -z "$LUMEN_BIN" ] || [ ! -f "$LUMEN_BIN" ] || [ ! -x "$LUMEN_BIN" ]; then
    echo "lumen_stdio_eof_wrapper: lumen binary missing, not a file, or not executable: '${LUMEN_BIN}'" >&2
    exit 4
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lumen_eof.XXXXXX")" || exit 6
: >"$scratch/err" && exec 6<>"$scratch/err" && mkfifo "$scratch/fifo" || { rm -rf "${scratch:?}"; exit 6; }
# fifo with a reader and a writer opened by US, so no child can ever block in open(); then unlink
exec 3<>"$scratch/fifo" 4<"$scratch/fifo" 5>"$scratch/fifo" || { rm -rf "${scratch:?}"; exit 6; }
rm -rf "${scratch:?}"
exec 3<&-

closefds() { exec 4<&- 5>&- 6<&- 2>&2; }
if [ -n "$pending" ]; then closefds; exit $((128 + pnum)); fi   # PENDING-CHECK

# live stderr pass-through + capture (the capture file is reached through /dev/fd/6)
tee /dev/fd/6 <&4 >&2 5>&- &
teepid=$!

launcher=()
if command -v setpriv >/dev/null 2>&1 && setpriv --pdeathsig TERM true 2>/dev/null; then
    launcher=(setpriv --pdeathsig TERM)
fi
# lumen runs in the background so signals can be forwarded; <&0 keeps the client's stdin; INT/QUIT
# are reset because an async child of a non-interactive bash starts with them ignored.
( trap - INT QUIT; exec "${launcher[@]}" "$LUMEN_BIN" stdio "$@" ) <&0 2>&5 4<&- 5>&- 6<&- &
lpid=$!
exec 4<&- 5>&-           # only lumen and tee hold the fifo ends now; EOF reaches tee when lumen exits
[ -n "$pending" ] && forward "$pending"

rc=0; resent=0
# A signal forwarded in the few microseconds after the fork can hit the new subshell before it has
# dropped the inherited handler (measured: 1 of 120 start-up runs lost the TERM). So a pending
# signal is re-sent every 0.2 s (at most 5 times) until lumen is gone.
while :; do
    if [ -n "$pending" ] && [ "$resent" -lt 5 ]; then
        forward "$pending"; resent=$((resent + 1)); sleep 0.2
        kill -0 "$lpid" 2>/dev/null || { wait "$lpid"; rc=$?; break; }
    else
        wait "$lpid"; rc=$?
        kill -0 "$lpid" 2>/dev/null || break   # still alive = `wait` was interrupted by a trapped signal
    fi
done
# lumen has exited, so the fifo writer is closed: tee drains and ends; wait so the capture is complete
wait "$teepid" 2>/dev/null || true

if [ "$rc" -eq 1 ] && grep -qx 'Error: server is closing: EOF' <&6; then
    exit 0 # MAP-EOF-TO-ZERO
fi
exit "$rc"
