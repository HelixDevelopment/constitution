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
# Usage        LUMEN_BIN=/path/to/lumen lumen_stdio_eof_wrapper.sh [lumen-stdio-args...]
# Inputs       LUMEN_BIN   lumen binary, REQUIRED. Never guessed from PATH: a different program
#                          named `lumen` exists on real hosts. lumen_mcp.sh exports the binary it
#                          resolved.
#              stdin       MCP JSON-RPC stream, passed to lumen unchanged
# Outputs      stdout: lumen's stdout (direct fd, no buffering stage). stderr: lumen's stderr,
#              passed through live and also captured (unbounded, held in an unlinked file) to
#              decide the mapping.
# Exit         0   lumen exited 1 AND its stderr holds the exact line
#                  "Error: server is closing: EOF"
#              4   LUMEN_BIN unset, missing, not a regular file, or not executable
#              6   scratch dir / capture file / fifo could not be created (NOT lumen_mcp.sh's 5,
#                  which means a live `lumen index` writer)
#              128+n  a forwarded signal n arrived before lumen was started (lumen never runs)
#              else lumen's own status, UNCHANGED (other exit-1 causes, 128+n for signals, crashes).
# Signals      FORWARDED: SIGHUP, SIGINT, SIGTERM, in every phase:
#                before lumen is forked  -> the wrapper exits 128+n itself, lumen is never started
#                                           (the traps are installed before anything is forked);
#                after the fork          -> forwarded to lumen and re-sent every 0.2 s, at most 5
#                                           times, while lumen lives (a signal can land before
#                                           lumen can handle it, or lumen can ignore the first);
#                steady state / during lumen's own shutdown -> forwarded; the wrapper then waits
#                                           and returns lumen's REAL status (an interrupted `wait`
#                                           value is never taken as the status).
#              lumen is started with SIGINT/SIGQUIT reset to default, because a background child
#              of a non-interactive bash inherits them as IGNORED (and Go keeps an inherited
#              ignore), which made a forwarded INT a no-op.
#              NOT FORWARDED: every other signal. It acts on the wrapper by its default action;
#              SIGKILL cannot be trapped at all. Where setpriv exists lumen runs under
#              --pdeathsig TERM, so when the wrapper dies lumen receives TERM (not the original
#              signal); without setpriv lumen keeps running until its stdin closes (residual).
#              IGNORED AT START: a signal already ignored when the wrapper starts stays ignored. bash
#              can neither trap nor reset it, so the wrapper does not react to it and lumen inherits
#              it ignored (the caller chose that). A script that starts the wrapper as `cmd &`
#              passes SIGINT/SIGQUIT ignored; use `env --default-signal` to start it with defaults.
# Side-effects a 0700 scratch dir under $TMPDIR holds the capture file and the fifo only until
#              both are opened; they are unlinked and the dir removed BEFORE tee or lumen is
#              started, so no data is ever written there. A SIGKILL inside that first window
#              (a few milliseconds) leaves the empty dir behind (it can hold a 0-byte `err` and
#              an empty `fifo`); measured round 4: 119 of 200 SIGKILLs 0-19 ms after spawn, load
#              about 28. A SIGKILL after the window leaves nothing.
# Known noise  when lumen dies of a signal, bash may print its job-status line on stderr.
# Dependencies bash >= 4.4, mkfifo, mktemp, tee, grep, sleep; optional setpriv (util-linux).
#              The status read after an interrupted `wait` relies on bash keeping a reaped
#              child's status for `wait PID` (measured on bash 5.3.9). Target shell is bash
#              (§11.4.67); `bash -n` clean.
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh
#              Guide: docs/scripts/lumen_stdio_eof_wrapper.md
set -uo pipefail

# ---- signal handling FIRST (before any fork), so a start-up signal is never lost ----------------
lpid=""; teepid=""; pending=""; pnum=0; intr=0
forward() { [ -n "$lpid" ] && kill -s "$1" "$lpid" 2>/dev/null; return 0; }
on_sig() { # $1 name $2 number
    pending="$1"; pnum="$2"; intr=1; forward "$1"
}
trap 'on_sig TERM 15' TERM
trap 'on_sig HUP 1' HUP
trap 'on_sig INT 2' INT

LUMEN_BIN="${LUMEN_BIN:-}"
if [ -z "$LUMEN_BIN" ] || [ ! -f "$LUMEN_BIN" ] || [ ! -x "$LUMEN_BIN" ]; then
    echo "lumen_stdio_eof_wrapper: LUMEN_BIN unset, or not an executable regular file: '${LUMEN_BIN}'" >&2
    exit 4
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lumen_eof.XXXXXX")" || exit 6
: >"$scratch/err" && exec 6<>"$scratch/err" && mkfifo "$scratch/fifo" || { rm -rf "${scratch:?}"; exit 6; }
# fifo with a reader and a writer opened by US, so no child can ever block in open(); then unlink
exec 3<>"$scratch/fifo" 4<"$scratch/fifo" 5>"$scratch/fifo" || { rm -rf "${scratch:?}"; exit 6; }
rm -rf "${scratch:?}"
exec 3<&-

closefds() { exec 4<&- 5>&- 6<&-; }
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

# ---- wait for lumen ------------------------------------------------------------------------------
# A pending signal (one that arrived at any time so far, including before the fork) is sent to
# lumen at once and re-sent every 0.2 s, at most 5 times, while lumen lives: a signal sent in the
# microseconds after the fork can hit the new subshell before it has dropped the inherited
# handler (measured: 1 of 120 start-up runs lost the TERM), and a child may ignore the first one.
# `wait PID` returns early (128+n) when a trapped signal arrives, and that value is NOT lumen's
# status. So a status is taken from a `wait` only when no signal arrived during it (intr stayed
# 0); otherwise, once lumen is gone, one more `wait PID` returns lumen's real, saved status.
rc=""; resent=0
while kill -0 "$lpid" 2>/dev/null; do
    if [ -n "$pending" ] && [ "$resent" -lt 5 ]; then
        forward "$pending"; resent=$((resent + 1)); sleep 0.2
    else
        intr=0; wait "$lpid"; w=$?
        if [ "$intr" -eq 0 ]; then rc=$w; break; fi   # WAIT-NOT-INTERRUPTED
    fi
done
[ -n "$rc" ] || { wait "$lpid"; rc=$?; }              # FINAL-WAIT: lumen is gone
# lumen has exited, so the fifo writer is closed: tee drains and ends; wait so the capture is complete
wait "$teepid" 2>/dev/null || true

if [ "$rc" -eq 1 ] && grep -qx 'Error: server is closing: EOF' <&6; then
    exit 0 # MAP-EOF-TO-ZERO
fi
exit "$rc"
