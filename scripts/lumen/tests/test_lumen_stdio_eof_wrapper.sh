#!/usr/bin/env bash
# test_lumen_stdio_eof_wrapper.sh — LIVE behaviour tests for scripts/lumen/lumen_stdio_eof_wrapper.sh
#
# Purpose      Prove, against the REAL lumen binary through the wrapper's REAL invocation path, that
#              the wrapper maps ONLY (exit 1 + stderr line "Error: server is closing: EOF") to exit 0
#              and changes nothing else:
#   T01 initialize then stdin EOF            -> wrapper exit 0, stderr still passed through, stdout has the initialize result
#   T02 exit 1 with a DIFFERENT stderr       -> stays exit 1, stderr passed through (no masking)
#   T03 server killed by SIGKILL mid-session -> stays non-zero (137), never 0
#   T04 real lumen binary missing            -> non-zero (4), nothing mapped
#   T06 answered session (server replies before EOF) -> rc 0, stdout passed through, stderr empty
#   T05 baseline: the bare binary on T01 input exits 1 (proves T01 exercises the defect, §11.4.292)
# No test double: the binary under test is the real one (§11.4.289). Missing binary -> SKIP, never PASS.
# Usage        test_lumen_stdio_eof_wrapper.sh [--mutation-check]   (exit 0 iff all pass)
#              --mutation-check: runs the suite against a mutated copy of the wrapper (mapping
#              removed) and exits 0 iff that copy FAILS T01 (paired §1.1 mutation).
# Side-effects writes only under a mktemp -d scratch dir (removed on exit). Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="${WRAP_UNDER_TEST:-$HERE/../lumen_stdio_eof_wrapper.sh}"
SCRATCH="$(mktemp -d)"; trap 'rm -rf "${SCRATCH:?}"' EXIT

if [ "${1:-}" = "--mutation-check" ]; then
    M="$SCRATCH/mutant.sh"
    # mutation: the mapping decision is removed (rc passes straight through)
    sed 's/^\(\s*\)exit 0 *# MAP-EOF-TO-ZERO.*$/\1: # mutated/' "$WRAP" > "$M"
    cmp -s "$WRAP" "$M" && { echo "MUTATION NOT APPLIED (marker missing) - FAIL"; exit 1; }
    chmod +x "$M"
    if WRAP_UNDER_TEST="$M" bash "${BASH_SOURCE[0]}" >"$SCRATCH/m.out" 2>&1; then
        echo "MUTANT SURVIVED: suite passed with mapping removed - FAIL"; exit 1
    fi
    grep -q '^T01 FAIL' "$SCRATCH/m.out" && { echo "MUTANT KILLED (T01 FAIL as required)"; exit 0; }
    echo "mutant failed but not on T01:"; cat "$SCRATCH/m.out"; exit 1
fi

FAILED=0; CASES=0
ok()  { CASES=$((CASES+1)); echo "T$1 PASS ${2:-}"; }
bad() { CASES=$((CASES+1)); FAILED=$((FAILED+1)); echo "T$1 FAIL ${2:-}"; }

LUMEN="${LUMEN_BIN:-$(command -v lumen || true)}"
[ -n "$LUMEN" ] || { echo "lumen binary not found - SKIP (never a PASS)"; exit 0; }
export LUMEN_BIN="$LUMEN"
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}'
cd "$SCRATCH" || exit 1

# The defect is a race (EOF arriving before lumen answers): measured, an immediate close yields rc=1
# only on some runs. So T05/T01 retry (max 40) until the race fires, then assert on THAT run; if it
# never fires the test is INCONCLUSIVE (FAIL, never PASS).
race() { # $1 = command ...; sets RACE_RC, RACE_ERR; returns 0 iff stderr had the closing-EOF line
    local i; for i in $(seq 1 40); do
        printf '%s\n' "$INIT" | "$@" >"$SCRATCH/r.o" 2>"$SCRATCH/r.e"; RACE_RC=$?
        grep -qx 'Error: server is closing: EOF' "$SCRATCH/r.e" && return 0
    done; return 1
}
# T05 baseline (the defect itself)
if race "$LUMEN" stdio && [ "$RACE_RC" -eq 1 ]; then ok 05 "bare lumen: rc=1 + 'closing: EOF' (defect reproduced)"; else bad 05 "defect not reproduced in 40 tries rc=$RACE_RC"; fi

# T01
if race "$WRAP"; then
    if [ "$RACE_RC" -eq 0 ]; then ok 01 "rc=0 with stderr 'closing: EOF' passed through"; else bad 01 "rc=$RACE_RC (expected 0)"; fi
else bad 01 "race never fired in 40 tries - inconclusive"; fi

# T06 normal long-lived behaviour: server has time to answer, EOF afterwards -> rc 0, stdout carries result, no stderr
{ printf '%s\n' "$INIT"; sleep 1; } | "$WRAP" >"$SCRATCH/6.o" 2>"$SCRATCH/6.e"; rc=$?
if [ "$rc" -eq 0 ] && grep -q '"result"' "$SCRATCH/6.o" && [ ! -s "$SCRATCH/6.e" ]; then ok 06 "answered session: rc=0, stdout passthrough, stderr empty"; else bad 06 "rc=$rc stdout=$(head -c 100 "$SCRATCH/6.o") stderr=$(head -c 100 "$SCRATCH/6.e")"; fi

# T02 different stderr, exit 1
"$WRAP" --bogus </dev/null >"$SCRATCH/2.o" 2>"$SCRATCH/2.e"; rc=$?
if [ "$rc" -eq 1 ] && grep -q 'unknown flag: --bogus' "$SCRATCH/2.e"; then ok 02 "rc=1 preserved, stderr passed through"; else bad 02 "rc=$rc stderr=$(head -c 200 "$SCRATCH/2.e")"; fi

# T03 SIGKILL of the server while stdin stays open
mkfifo "$SCRATCH/in"
( exec 9<>"$SCRATCH/in"; "$WRAP" <&9 >"$SCRATCH/3.o" 2>"$SCRATCH/3.e"; echo $? >"$SCRATCH/3.rc" ) &
SUP=$!
for _ in $(seq 1 50); do pgrep -f "^$LUMEN stdio" -P "$(pgrep -P "$SUP" | head -1)" >/dev/null 2>&1 && break; sleep 0.1; done
# find the real lumen process: a descendant of the supervisor whose exe is the lumen binary
LP=""
for _ in $(seq 1 50); do
    for p in $(pgrep -a -f 'stdio' | awk '{print $1}'); do
        [ "$(readlink -f "/proc/$p/exe" 2>/dev/null)" = "$(readlink -f "$LUMEN")" ] && \
        [ "$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')" != "" ] && LP="$p"
    done
    [ -n "$LP" ] && break; sleep 0.1
done
# restrict to our own: it must be a descendant of SUP
own=""; q="$LP"
while [ -n "$q" ] && [ "$q" != 1 ]; do [ "$q" = "$SUP" ] && own=1 && break; q="$(ps -o ppid= -p "$q" 2>/dev/null | tr -d ' ')"; done
if [ -n "$LP" ] && [ -n "$own" ]; then
    kill -KILL "$LP"; wait "$SUP" 2>/dev/null
    rc="$(cat "$SCRATCH/3.rc" 2>/dev/null)"
    if [ -n "$rc" ] && [ "$rc" -ne 0 ]; then ok 03 "SIGKILL stays non-zero (rc=$rc)"; else bad 03 "rc='$rc'"; fi
else
    kill "$SUP" 2>/dev/null; bad 03 "could not locate own lumen child (LP=$LP)"
fi

# T04 binary missing
LUMEN_BIN="$SCRATCH/nonexistent" "$WRAP" </dev/null >/dev/null 2>"$SCRATCH/4.e"; rc=$?
if [ "$rc" -eq 4 ]; then ok 04 "missing binary -> rc=4"; else bad 04 "rc=$rc"; fi

echo "cases=$CASES failed=$FAILED"; [ "$FAILED" -eq 0 ]
