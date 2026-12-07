#!/usr/bin/env bash
# test_lumen_stdio_eof_wrapper.sh — behaviour tests for scripts/lumen/lumen_stdio_eof_wrapper.sh
#
# Purpose      Prove the wrapper maps ONE shutdown shape (lumen exit 1 + exact stderr line
#              "Error: server is closing: EOF" = request accepted, response dropped, stdout 0 bytes)
#              to exit 0, forwards stop signals, and changes nothing else.
#   LIVE cases (real lumen binary through the wrapper's real invocation path, §11.4.289), run once
#   per available binary (the PATH/go-bin one and the newest plugin-cache one; each live line is
#   tagged T<nn>@<label> and a "BINARY" line records path, sha256 and version, §11.4.289(D)):
#   T05 bare lumen on an immediate-close request exits 1 + that line (defect reproduced)
#   T01 same input through the wrapper -> exit 0, stderr line passed through, stdout 0 bytes
#   T06 answered session (EOF after the reply) -> exit 0, stdout has the result, stderr empty
#   T02 `lumen stdio --bogus` (exit 1, different stderr) -> stays 1, stderr passed through
#   T03 lumen killed by SIGKILL mid-session -> stays non-zero (137)
#   T08/T09/T11 SIGTERM/SIGHUP/SIGINT to the wrapper -> lumen gone, rc 143/129/130, scratch gone
#   T12 SIGKILL of the wrapper -> lumen is stopped (pdeathsig) and nothing is left in $TMPDIR
#   [gate-logic] cases (stub binaries, unit class per §11.4.289(C)(2); they prove the wrapper's
#   decisions, nothing about lumen):
#   T04 binary missing / a directory -> exit 4         T07 exit-status decision table
#   T10 tee-wait under single-core contention (200 runs all exit 0)
#   T13 forwarded TERM returns the child's real status (stub exits 7 on TERM) -> 7
#   T14 two concurrent wrappers both succeed (no fixed scratch path)
#   T15 scratch dir cannot be created -> exit 6 (never 0)
#   T16 startup-signal stress: 200 runs, TERM 5-40 ms after spawn -> no hang, rc 143, zero leaked
#       processes and zero leaked scratch dirs
# Usage        test_lumen_stdio_eof_wrapper.sh [--mutation-check]   (exit 0 iff all pass; 77 = SKIP)
#   --mutation-check: for each mutant of the wrapper run this suite (first binary only) and
#   require it to FAIL; exit 0 iff every mutant is killed (paired §1.1 mutation).
# Env          WRAP_UNDER_TEST wrapper path override; LUMEN_BIN first binary override;
#              MUT_SINGLE_BIN=1 test only the first binary (set by the mutation check).
# Side-effects only under a mktemp -d scratch dir (removed on exit); every process started is
#              tracked and reaped. No lumen binary -> prints "SKIP reason=topology_unsupported", exit 77.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
ORIG="$HERE/../lumen_stdio_eof_wrapper.sh"
WRAP="${WRAP_UNDER_TEST:-$ORIG}"
SCRATCH="$(mktemp -d)"
PIDS=""
finish() {
    local p; for p in $PIDS; do kill -KILL "$p" 2>/dev/null; done
    # anything still holding a descriptor inside our scratch tree is ours: stop it
    for p in /proc/[0-9]*; do
        p="${p#/proc/}"; [ "$p" = "$$" ] && continue
        ls -l "/proc/$p/fd" 2>/dev/null | grep -q -- "$SCRATCH/" && kill -KILL "$p" 2>/dev/null
    done
    exec 8>&- 2>/dev/null
    rm -rf "${SCRATCH:?}"
}
trap finish EXIT

if [ "${1:-}" = "--mutation-check" ]; then
    survived=0; n=0
    run_mutant() { # name sed-expr
        local m="$SCRATCH/m_$1.sh"
        [ -z "${MUT_ONLY:-}" ] || [[ " $MUT_ONLY " == *" $1 "* ]] || return 0   # MUT_ONLY="a b": run just those
        sed "$2" "$ORIG" > "$m"
        if cmp -s "$ORIG" "$m"; then echo "MUTANT $1: NOT APPLIED - FAIL"; survived=$((survived+1)); return; fi
        chmod +x "$m"; n=$((n+1))
        if MUT_SINGLE_BIN=1 WRAP_UNDER_TEST="$m" bash "${BASH_SOURCE[0]}" >"$SCRATCH/m_$1.out" 2>&1; then
            echo "MUTANT $1: SURVIVED - FAIL"; survived=$((survived+1))
        else echo "MUTANT $1: KILLED ($(grep -oE '^T[0-9]+[^ ]* FAIL' "$SCRATCH/m_$1.out" | tr '\n' ' '))"; fi
    }
    run_mutant drop_mapping      's/^\(\s*\)exit 0 *# MAP-EOF-TO-ZERO.*$/\1: # mutated/'
    run_mutant loose_substring   "s/grep -qx 'Error: server is closing: EOF'/grep -q 'server is closing'/"
    run_mutant drop_tee_wait     's/^wait "\$teepid".*$/: # mutated/'
    run_mutant drop_rc_eq_1      's/if \[ "\$rc" -eq 1 \] && grep/if grep/'
    run_mutant drop_x_anchor     "s/grep -qx 'Error: server is closing: EOF'/grep -q 'closing: EOF'/"
    run_mutant drop_forwarding   '/^trap .*on_sig /d'
    # with setpriv present, pdeathsig alone also removes lumen when the wrapper dies of an unhandled INT, so the INT
    # trap is observationally equivalent on its own (measured: survived); it is only load-bearing together with it
    run_mutant drop_int_trap     '/^trap .*on_sig INT/d;s/^\(\s*\)launcher=(setpriv.*$/\1launcher=()/'
    run_mutant drop_int_reset    's/trap - INT QUIT; //'
    run_mutant drop_kill0_loop   's/^\(\s*\)kill -0 "\$lpid" 2>\/dev\/null || break .*$/\1break/'
    run_mutant fixed_scratch     's|^scratch="\$(mktemp -d .*|scratch="${TMPDIR:-/tmp}/lumen_eof.fixed"; mkdir "$scratch" \|\| exit 6|'
    run_mutant scratch_fail_ok   '/^scratch=/s/|| exit 6/|| exit 0/'
    run_mutant drop_pdeathsig    's/^\(\s*\)launcher=(setpriv.*$/\1launcher=()/'
    run_mutant late_traps        '/^trap .*on_sig/{h;d}'
    echo "mutants=$n survived=$survived"; [ "$survived" -eq 0 ]; exit $?
fi

FAILED=0; LIVE=0; GATE=0; TAG=""; KIND=live
ok()  { [ "$KIND" = live ] && LIVE=$((LIVE+1)) || GATE=$((GATE+1)); echo "T$1$TAG PASS ${2:-}"; }
bad() { [ "$KIND" = live ] && LIVE=$((LIVE+1)) || GATE=$((GATE+1)); FAILED=$((FAILED+1)); echo "T$1$TAG FAIL ${2:-}"; }

# ---- binaries: PATH/override one first, newest plugin-cache one second --------------------------
BINS=""; LABELS=""
b1="${LUMEN_BIN:-$(command -v lumen 2>/dev/null || true)}"
b2="$(ls -1d "$HOME"/.claude*/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64 2>/dev/null | sort -V | tail -1)"
[ -n "$b1" ] && { BINS="$b1"; LABELS="path"; }
if [ -n "$b2" ] && [ -x "$b2" ] && [ "${MUT_SINGLE_BIN:-0}" != 1 ]; then
    if [ -z "$b1" ] || [ "$(sha256sum <"$b1" | cut -d' ' -f1)" != "$(sha256sum <"$b2" | cut -d' ' -f1)" ]; then
        BINS="$BINS $b2"; LABELS="$LABELS plugin"
    fi
fi
[ -n "$BINS" ] || { echo "SKIP reason=topology_unsupported (no lumen binary found)"; exit 77; }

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
# start_wrapper N : wrapper with a held-open stdin fifo (the parent's write end is NOT inherited);
# sets WP, LP (the wrapper's own lumen child, found by ppid + exe path), TMPD
start_wrapper() {
    local n="$1"; TMPD="$SCRATCH/tmp$n"; mkdir "$TMPD"; mkfifo "$SCRATCH/in$n"
    exec 8<>"$SCRATCH/in$n"
    # an async job of a non-interactive bash starts with INT/QUIT ignored (and a nohup parent ignores HUP), which a real client does not
    # do; reset them (the subshell execs, so $! is the wrapper pid)
    ( trap - INT QUIT HUP TERM; export TMPDIR="$TMPD"; exec "$WRAP" ) <"$SCRATCH/in$n" >"$SCRATCH/o$n" 2>"$SCRATCH/e$n" 8>&- &
    WP=$!; PIDS="$PIDS $WP"; LP=""
    local i p; for i in $(seq 1 100); do
        for p in $(pgrep -P "$WP" 2>/dev/null); do
            [ "$(readlink -f "/proc/$p/exe" 2>/dev/null)" = "$LUMEN_REAL" ] && LP="$p"
        done
        [ -n "$LP" ] && break; sleep 0.1
    done
    [ -n "$LP" ] && PIDS="$PIDS $LP"
    return 0
}
gone() { local i; for i in $(seq 1 50); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done; return 1; }
# reap_wp : wait (bounded, 5 s) for $WP; a wrapper that does not stop is killed and reported rc=999
reap_wp() {
    local i; for i in $(seq 1 50); do kill -0 "$WP" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$WP" 2>/dev/null; then kill -KILL "$WP" 2>/dev/null; wait "$WP" 2>/dev/null; REAP_RC=999; return; fi
    wait "$WP" 2>/dev/null; REAP_RC=$?
}
entries() { ls -A "$1" 2>/dev/null | wc -l; }

live_suite() { # $1 binary $2 label
    export LUMEN_BIN="$1"; LUMEN_REAL="$(readlink -f "$1")"; TAG="@$2"; KIND=live
    echo "BINARY label=$2 path=$LUMEN_REAL sha256=$(sha256sum <"$1" | cut -d' ' -f1) version=$("$1" version 2>&1 | head -1)"
    if race "$LUMEN_BIN" stdio && [ "$RACE_RC" -eq 1 ]; then ok 05 "bare lumen: rc=1 + 'closing: EOF' (defect reproduced)"; else bad 05 "defect not reproduced in 40 tries rc=$RACE_RC"; fi
    if race "$WRAP"; then
        if [ "$RACE_RC" -eq 0 ] && [ ! -s "$SCRATCH/r.o" ]; then ok 01 "rc=0, stderr line passed through, stdout 0 bytes (response was dropped upstream)"
        else bad 01 "rc=$RACE_RC stdout_bytes=$(wc -c <"$SCRATCH/r.o") (expected 0 / 0)"; fi
    else bad 01 "race never fired in 40 tries - inconclusive"; fi
    { printf '%s\n' "$INIT"; sleep 1; } | timeout 20 "$WRAP" >"$SCRATCH/6.o" 2>"$SCRATCH/6.e"; local rc=$?
    if [ "$rc" -eq 0 ] && grep -q '"result"' "$SCRATCH/6.o" && [ ! -s "$SCRATCH/6.e" ]; then ok 06 "answered session: rc=0, stdout passthrough, stderr empty"; else bad 06 "rc=$rc stdout=$(head -c 100 "$SCRATCH/6.o") stderr=$(head -c 100 "$SCRATCH/6.e")"; fi
    timeout 20 "$WRAP" --bogus </dev/null >"$SCRATCH/2.o" 2>"$SCRATCH/2.e"; rc=$?
    if [ "$rc" -eq 1 ] && grep -q 'unknown flag: --bogus' "$SCRATCH/2.e"; then ok 02 "rc=1 preserved, stderr passed through"; else bad 02 "rc=$rc stderr=$(head -c 200 "$SCRATCH/2.e")"; fi

    start_wrapper "3$2"
    if [ -n "$LP" ]; then
        kill -KILL "$LP"; reap_wp; rc=$REAP_RC
        if [ "$rc" -ne 0 ]; then ok 03 "SIGKILL of lumen stays non-zero (rc=$rc)"; else bad 03 "rc=$rc"; fi
    else bad 03 "could not find the wrapper's own lumen child"; fi
    exec 8>&-

    local sig num want lg left
    for sig in TERM HUP INT; do
        case $sig in TERM) num=08; want=143;; HUP) num=09; want=129;; INT) num=11; want=130;; esac
        start_wrapper "$num$2"
        if [ -n "$LP" ]; then
            kill -s "$sig" "$WP"
            gone "$LP"; lg=$?; reap_wp; rc=$REAP_RC
            left="$(entries "$TMPD")"
            if [ "$lg" -eq 0 ] && [ "$rc" -eq "$want" ] && [ "$left" -eq 0 ]; then ok "$num" "SIG$sig: lumen gone, wrapper rc=$rc, scratch removed"
            else bad "$num" "SIG$sig: lumen_gone_rc=$lg wrapper_rc=$rc (want $want) scratch_entries=$left"; fi
        else bad "$num" "could not find the wrapper's own lumen child"; fi
        exec 8>&-
    done

    if command -v setpriv >/dev/null 2>&1; then
        start_wrapper "12$2"
        if [ -n "$LP" ]; then
            kill -KILL "$WP"; wait "$WP" 2>/dev/null
            gone "$LP"; lg=$?; left="$(entries "$TMPD")"
            if [ "$lg" -eq 0 ] && [ "$left" -eq 0 ]; then ok 12 "SIGKILL of the wrapper: lumen stopped, scratch empty"; else bad 12 "lumen_gone_rc=$lg scratch_entries=$left"; fi
        else bad 12 "could not find the wrapper's own lumen child"; fi
        exec 8>&-
    else echo "T12$TAG SKIP reason=topology_unsupported (no setpriv)"; fi
}

for i in $(seq 1 "$(echo $BINS | wc -w)"); do
    live_suite "$(echo $BINS | cut -d' ' -f"$i")" "$(echo $LABELS | cut -d' ' -f"$i")"
done

# ---- gate-logic cases ----------------------------------------------------------------------------
TAG=" [gate-logic]"; KIND=gate
LUMEN_BIN="$SCRATCH/nonexistent" "$WRAP" </dev/null >/dev/null 2>&1; r1=$?
LUMEN_BIN="$SCRATCH" "$WRAP" </dev/null >/dev/null 2>&1; r2=$?
if [ "$r1" -eq 4 ] && [ "$r2" -eq 4 ]; then ok 04 "missing binary / directory -> rc=4"; else bad 04 "rc=$r1/$r2"; fi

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
if [ "${res# }" = "0 1 1 2 1 0" ]; then ok 07 "rc exact/unexpected/suffix/rc2/nostderr/twoerr = ${res# }"; else bad 07 "got '${res# }' want '0 1 1 2 1 0'"; fi

core="$(taskset -cp $$ 2>/dev/null | sed 's/.*: //; s/[,-].*//')"
if [ -n "$core" ]; then
    taskset -c "$core" bash -c 'while :; do :; done' & BUSY=$!; PIDS="$PIDS $BUSY"
    nz=0; for i in $(seq 1 200); do
        LUMEN_BIN="$SCRATCH/stub_exact" taskset -c "$core" "$WRAP" </dev/null >/dev/null 2>&1 || nz=$((nz+1))
    done
    kill -KILL "$BUSY" 2>/dev/null; wait "$BUSY" 2>/dev/null
    if [ "$nz" -eq 0 ]; then ok 10 "200/200 exact-stub runs exit 0 on core $core under contention"; else bad 10 "$nz/200 runs non-zero (capture read before tee finished)"; fi
else bad 10 "taskset unavailable - inconclusive"; fi

# T13 stub that handles TERM by exiting 7: the wrapper must report 7, not 143
printf '#!/bin/sh\ntrap "exit 7" TERM\n: >"$READY"\nwhile :; do sleep 0.1; done\n' > "$SCRATCH/stub_trapterm"; chmod +x "$SCRATCH/stub_trapterm"
rm -f "$SCRATCH/ready13"; mkfifo "$SCRATCH/in13"; exec 8<>"$SCRATCH/in13"
READY="$SCRATCH/ready13" LUMEN_BIN="$SCRATCH/stub_trapterm" "$WRAP" <"$SCRATCH/in13" >/dev/null 2>&1 8>&- & WP=$!; PIDS="$PIDS $WP"
for i in $(seq 1 100); do [ -e "$SCRATCH/ready13" ] && break; sleep 0.1; done
kill -s TERM "$WP"; reap_wp; rc=$REAP_RC; exec 8>&-
if [ "$rc" -eq 7 ]; then ok 13 "forwarded TERM returns the child's own status (7)"; else bad 13 "rc=$rc (want 7)"; fi

# T14 two concurrent wrappers
printf '#!/bin/sh\nsleep 1\nexit 0\n' > "$SCRATCH/stub_sleep1"; chmod +x "$SCRATCH/stub_sleep1"
LUMEN_BIN="$SCRATCH/stub_sleep1" "$WRAP" </dev/null >/dev/null 2>&1 & A=$!
LUMEN_BIN="$SCRATCH/stub_sleep1" "$WRAP" </dev/null >/dev/null 2>&1 & B=$!
wait "$A"; ra=$?; wait "$B"; rb=$?
if [ "$ra" -eq 0 ] && [ "$rb" -eq 0 ]; then ok 14 "two concurrent wrappers both exit 0"; else bad 14 "rc=$ra/$rb"; fi

# T15 scratch dir cannot be created
TMPDIR="$SCRATCH/does-not-exist" LUMEN_BIN="$SCRATCH/stub_exact" "$WRAP" </dev/null >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 6 ]; then ok 15 "scratch creation failure -> rc=6"; else bad 15 "rc=$rc (want 6)"; fi

# T16 startup-signal stress
ST="$SCRATCH/st"; mkdir "$ST"; hung=0; badrc=0; badlist=""; leakdir=0; n16=200
for i in $(seq 1 "$n16"); do
    d="$ST/$i"; mkdir -p "$d/tmp"; mkfifo "$d/in"; exec 8<>"$d/in"
    TMPDIR="$d/tmp" LUMEN_BIN="$SCRATCH/stub_sleep1" "$WRAP" <"$d/in" >/dev/null 2>&1 8>&- & WP=$!
    sleep "0.0$(printf '%02d' $((5 + (i * 7) % 36)))"
    kill -s TERM "$WP" 2>/dev/null
    for j in $(seq 1 50); do kill -0 "$WP" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$WP" 2>/dev/null; then hung=$((hung+1)); kill -KILL "$WP" 2>/dev/null; fi
    wait "$WP" 2>/dev/null; rc=$?
    case "$rc" in 143) ;; *) badrc=$((badrc+1)); badlist="$badlist ${i}:rc$rc";; esac
    exec 8>&-
    [ "$(entries "$d/tmp")" -ne 0 ] && leakdir=$((leakdir+1))
done
sleep 1.5
leakproc=0
for p in /proc/[0-9]*; do
    p="${p#/proc/}"; [ "$p" = "$$" ] && continue
    if ls -l "/proc/$p/fd" 2>/dev/null | grep -q -- "$ST/"; then leakproc=$((leakproc+1)); kill -KILL "$p" 2>/dev/null; fi
done
if [ "$hung" -eq 0 ] && [ "$badrc" -eq 0 ] && [ "$leakdir" -eq 0 ] && [ "$leakproc" -eq 0 ]; then ok 16 "$n16 runs: no hang, all rc=143, 0 leaked scratch dirs, 0 leaked processes"
else bad 16 "hung=$hung bad_rc=$badrc[$badlist ] leaked_dirs=$leakdir leaked_procs=$leakproc (of $n16)"; fi

echo "cases=$((LIVE+GATE)) live=$LIVE gate_logic=$GATE failed=$FAILED"; [ "$FAILED" -eq 0 ]
