#!/usr/bin/env bash
# test_lumen_stdio_eof_wrapper.sh — behaviour tests for scripts/lumen/lumen_stdio_eof_wrapper.sh
#
# Purpose      Prove the wrapper maps ONE shutdown shape (lumen exit 1 + exact stderr line
#              "Error: server is closing: EOF" = request accepted, response dropped, stdout 0 bytes)
#              to exit 0 and changes nothing else.
#   LIVE (real lumen binary, real invocation path, §11.4.289):
#   T05 baseline: bare lumen on an immediate-close request exits 1 + that line (defect reproduced)
#   T01 same input through the wrapper -> exit 0, stderr line passed through, stdout 0 bytes
#   T06 answered session (EOF after the reply) -> exit 0, stdout carries the result, stderr empty
#   T02 `lumen stdio --bogus` (exit 1, different stderr) -> stays 1, stderr passed through
#   T03 lumen killed by SIGKILL mid-session -> stays non-zero (137)
#   T04 binary missing / a directory -> exit 4
#   T08 SIGTERM to the wrapper -> lumen is gone, wrapper exits 143, scratch dir removed
#   T09 SIGHUP to the wrapper -> lumen is gone, wrapper exits 129, scratch dir removed
#   GATE-LOGIC controls on the wrapper's DECISION (stub binaries; unit-class per §11.4.289(C)(2),
#   proves nothing about lumen itself):
#   T07 stub exits: exact line+rc1 -> 0; 'unexpected EOF' -> 1; line+suffix -> 1; rc2+line -> 2;
#       rc1 with no stderr -> 1; two Error lines with the EOF one not last is not special-cased
#   T10 tee-wait under single-core contention: 200 runs of the exact stub must ALL exit 0
# Usage        test_lumen_stdio_eof_wrapper.sh [--mutation-check]   (exit 0 iff all pass)
#   --mutation-check: for each mutant of the wrapper (drop mapping, loose substring, drop tee
#   wait, drop rc==1, drop -x anchor, drop signal forwarding) run this suite against it and
#   require the suite to FAIL; exit 0 iff every mutant is killed (paired §1.1 mutation).
# Env          WRAP_UNDER_TEST  wrapper path override (used by the mutation check)
# Side-effects only under a mktemp -d scratch dir (removed on exit); every process started is reaped.
# Missing lumen binary -> SKIP (never a PASS). Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
ORIG="$HERE/../lumen_stdio_eof_wrapper.sh"
WRAP="${WRAP_UNDER_TEST:-$ORIG}"
SCRATCH="$(mktemp -d)"
PIDS=""
finish() {
    local p; for p in $PIDS; do kill -KILL "$p" 2>/dev/null; done
    exec 8>&- 2>/dev/null
    rm -rf "${SCRATCH:?}"
}
trap finish EXIT

if [ "${1:-}" = "--mutation-check" ]; then
    survived=0; n=0
    run_mutant() { # name sed-expr
        local m="$SCRATCH/m_$1.sh"
        sed "$2" "$ORIG" > "$m"
        if cmp -s "$ORIG" "$m"; then echo "MUTANT $1: NOT APPLIED - FAIL"; survived=$((survived+1)); return; fi
        chmod +x "$m"; n=$((n+1))
        if WRAP_UNDER_TEST="$m" bash "${BASH_SOURCE[0]}" >"$SCRATCH/m_$1.out" 2>&1; then
            echo "MUTANT $1: SURVIVED - FAIL"; survived=$((survived+1))
        else echo "MUTANT $1: KILLED ($(grep -o '^T[0-9]* FAIL' "$SCRATCH/m_$1.out" | tr '\n' ' '))"; fi
    }
    run_mutant drop_mapping    's/^\(\s*\)exit 0 *# MAP-EOF-TO-ZERO.*$/\1: # mutated/'
    run_mutant loose_substring "s/grep -qx 'Error: server is closing: EOF'/grep -q 'server is closing'/"
    run_mutant drop_tee_wait   's/^wait "\$teepid".*$/: # mutated/'
    run_mutant drop_rc_eq_1    's/if \[ "\$rc" -eq 1 \] && grep/if grep/'
    run_mutant drop_x_anchor   "s/grep -qx 'Error: server is closing: EOF'/grep -q 'closing: EOF'/"
    run_mutant drop_forwarding '/^trap .forward /d'
    echo "mutants=$n survived=$survived"; [ "$survived" -eq 0 ]; exit $?
fi

FAILED=0; CASES=0
ok()  { CASES=$((CASES+1)); echo "T$1 PASS ${2:-}"; }
bad() { CASES=$((CASES+1)); FAILED=$((FAILED+1)); echo "T$1 FAIL ${2:-}"; }

LUMEN="${LUMEN_BIN:-$(command -v lumen || true)}"
[ -n "$LUMEN" ] || { echo "lumen binary not found - SKIP (never a PASS)"; exit 0; }
export LUMEN_BIN="$LUMEN"
LUMEN_REAL="$(readlink -f "$LUMEN")"
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}'
cd "$SCRATCH" || exit 1

# The defect is a race (EOF before lumen answers); retry (max 40) until it fires, then assert on
# THAT run. Never firing = inconclusive = FAIL, never PASS.
race() { # $@ = command; sets RACE_RC; returns 0 iff stderr had the closing-EOF line
    local i; for i in $(seq 1 40); do
        printf '%s\n' "$INIT" | timeout 20 "$@" >"$SCRATCH/r.o" 2>"$SCRATCH/r.e"; RACE_RC=$?
        grep -qx 'Error: server is closing: EOF' "$SCRATCH/r.e" && return 0
    done; return 1
}

# T05
if race "$LUMEN" stdio && [ "$RACE_RC" -eq 1 ]; then ok 05 "bare lumen: rc=1 + 'closing: EOF' (defect reproduced)"; else bad 05 "defect not reproduced in 40 tries rc=$RACE_RC"; fi

# T01
if race "$WRAP"; then
    if [ "$RACE_RC" -eq 0 ] && [ ! -s "$SCRATCH/r.o" ]; then ok 01 "rc=0, stderr line passed through, stdout 0 bytes (response was dropped upstream)"
    else bad 01 "rc=$RACE_RC stdout_bytes=$(wc -c <"$SCRATCH/r.o") (expected 0 / 0)"; fi
else bad 01 "race never fired in 40 tries - inconclusive"; fi

# T06
{ printf '%s\n' "$INIT"; sleep 1; } | timeout 20 "$WRAP" >"$SCRATCH/6.o" 2>"$SCRATCH/6.e"; rc=$?
if [ "$rc" -eq 0 ] && grep -q '"result"' "$SCRATCH/6.o" && [ ! -s "$SCRATCH/6.e" ]; then ok 06 "answered session: rc=0, stdout passthrough, stderr empty"; else bad 06 "rc=$rc stdout=$(head -c 100 "$SCRATCH/6.o") stderr=$(head -c 100 "$SCRATCH/6.e")"; fi

# T02
timeout 20 "$WRAP" --bogus </dev/null >"$SCRATCH/2.o" 2>"$SCRATCH/2.e"; rc=$?
if [ "$rc" -eq 1 ] && grep -q 'unknown flag: --bogus' "$SCRATCH/2.e"; then ok 02 "rc=1 preserved, stderr passed through"; else bad 02 "rc=$rc stderr=$(head -c 200 "$SCRATCH/2.e")"; fi

# start_wrapper N : wrapper with a held-open stdin fifo; sets WP, LP (lumen child), TMPD
start_wrapper() {
    local n="$1"; TMPD="$SCRATCH/tmp$n"; mkdir "$TMPD"; mkfifo "$SCRATCH/in$n"
    exec 8<>"$SCRATCH/in$n"                      # parent holds the write end: closing it ends the child in every path
    TMPDIR="$TMPD" "$WRAP" <"$SCRATCH/in$n" >"$SCRATCH/o$n" 2>"$SCRATCH/e$n" &
    WP=$!; PIDS="$PIDS $WP"; LP=""
    local i p; for i in $(seq 1 100); do
        for p in $(pgrep -P "$WP" 2>/dev/null); do
            [ "$(readlink -f "/proc/$p/exe" 2>/dev/null)" = "$LUMEN_REAL" ] && LP="$p"
        done
        [ -n "$LP" ] && break; sleep 0.1
    done
    [ -n "$LP" ] && PIDS="$PIDS $LP"
}
gone() { local i; for i in $(seq 1 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done; return 1; }

# T03
start_wrapper 3
if [ -n "$LP" ]; then
    kill -KILL "$LP"; wait "$WP" 2>/dev/null; rc=$?
    if [ "$rc" -ne 0 ]; then ok 03 "SIGKILL of lumen stays non-zero (rc=$rc)"; else bad 03 "rc=$rc"; fi
else bad 03 "could not find the wrapper's own lumen child"; fi
exec 8>&-

# T08 / T09 signals to the wrapper
for sig in TERM HUP; do
    num=$([ "$sig" = TERM ] && echo 08 || echo 09); want=$([ "$sig" = TERM ] && echo 143 || echo 129)
    start_wrapper "$num"
    if [ -n "$LP" ]; then
        kill -s "$sig" "$WP"
        gone "$LP"; lg=$?; wait "$WP" 2>/dev/null; rc=$?
        left="$(ls -A "$TMPD" 2>/dev/null | wc -l)"
        if [ "$lg" -eq 0 ] && [ "$rc" -eq "$want" ] && [ "$left" -eq 0 ]; then ok "$num" "SIG$sig: lumen gone, wrapper rc=$rc, scratch removed"
        else bad "$num" "SIG$sig: lumen_gone_rc=$lg wrapper_rc=$rc (want $want) scratch_entries=$left"; fi
    else bad "$num" "could not find the wrapper's own lumen child"; fi
    exec 8>&-
done

# T04
LUMEN_BIN="$SCRATCH/nonexistent" "$WRAP" </dev/null >/dev/null 2>&1; r1=$?
LUMEN_BIN="$SCRATCH" "$WRAP" </dev/null >/dev/null 2>&1; r2=$?
if [ "$r1" -eq 4 ] && [ "$r2" -eq 4 ]; then ok 04 "missing binary / directory -> rc=4"; else bad 04 "rc=$r1/$r2"; fi

# T07 gate-logic controls (stubs)
stub() { printf '#!/bin/sh\n%s\nexit %s\n' "$2" "$3" > "$SCRATCH/stub_$1"; chmod +x "$SCRATCH/stub_$1"; }
E='Error: server is closing: EOF'
stub exact 'printf "%s\n" "'"$E"'" >&2' 1
stub unexpected 'printf "%s\n" "Error: server is closing: unexpected EOF" >&2' 1
stub suffix 'printf "%s\n" "'"$E"' (write: broken pipe)" >&2' 1
stub rc2 'printf "%s\n" "'"$E"'" >&2' 2
stub nostderr ':' 1
stub twoerr 'printf "%s\n%s\n" "'"$E"'" "Error: other" >&2' 1
res=""
for s in exact unexpected suffix rc2 nostderr twoerr; do
    LUMEN_BIN="$SCRATCH/stub_$s" "$WRAP" </dev/null >/dev/null 2>&1; res="$res $?"
done
if [ "${res# }" = "0 1 1 2 1 0" ]; then ok 07 "decision controls rc: exact/unexpected/suffix/rc2/nostderr/twoerr = ${res# }"; else bad 07 "got '${res# }' want '0 1 1 2 1 0'"; fi

# T10 tee-wait under single-core contention
core="$(taskset -cp $$ 2>/dev/null | sed 's/.*: //; s/[,-].*//')"
if [ -n "$core" ]; then
    taskset -c "$core" bash -c 'while :; do :; done' & BUSY=$!; PIDS="$PIDS $BUSY"
    nz=0; for i in $(seq 1 200); do
        LUMEN_BIN="$SCRATCH/stub_exact" taskset -c "$core" "$WRAP" </dev/null >/dev/null 2>&1 || nz=$((nz+1))
    done
    kill -KILL "$BUSY" 2>/dev/null; wait "$BUSY" 2>/dev/null
    if [ "$nz" -eq 0 ]; then ok 10 "200/200 exact-stub runs exit 0 on core $core under contention"; else bad 10 "$nz/200 runs non-zero (capture read before tee finished)"; fi
else bad 10 "taskset unavailable - inconclusive"; fi

echo "cases=$CASES failed=$FAILED"; [ "$FAILED" -eq 0 ]
