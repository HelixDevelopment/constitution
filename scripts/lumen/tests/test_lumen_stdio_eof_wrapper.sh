#!/usr/bin/env bash
# test_lumen_stdio_eof_wrapper.sh — behaviour tests for scripts/lumen/lumen_stdio_eof_wrapper.sh
#
# Purpose      Prove the wrapper maps ONE shutdown shape (lumen exit 1 + exact stderr line
#              "Error: server is closing: EOF" = request accepted, response dropped, stdout 0 bytes)
#              to exit 0, forwards stop signals in every phase, and changes nothing else.
#   LIVE cases (real ory/lumen binary through the wrapper's real invocation path, §11.4.289), run once
#   per available binary (the LUMEN_BIN/PATH one and the newest plugin-cache one; a binary counts
#   only if it carries ory/lumen's Go build info AND answers `version`; each live line is tagged
#   T<nn>@<label> and a "BINARY" line records path, sha256 and version, §11.4.289(D)):
#   T05 bare lumen on an immediate-close request exits 1 + that line (defect reproduced)
#   T01 same input through the wrapper -> exit 0, stderr line passed through, stdout 0 bytes
#   T06 answered session (EOF after the reply) -> exit 0, stdout has the result, stderr empty
#   T02 `lumen stdio --bogus` (exit 1, different stderr) -> stays 1, stderr passed through
#   T03 lumen killed by SIGKILL mid-session -> stays non-zero (137)
#   T08/T09/T11 SIGTERM/SIGHUP/SIGINT to the wrapper -> lumen gone, rc 143/129/130, scratch gone
#   T12 SIGKILL of the wrapper after start-up -> lumen is stopped (pdeathsig), nothing left in $TMPDIR
#   [gate-logic] cases (stub binaries, unit class per §11.4.289(C)(2); they prove the wrapper's
#   decisions, nothing about lumen):
#   T04 binary missing / a directory -> exit 4         T07 exit-status decision table
#   T10 tee-wait under single-core contention (200 runs all exit 0)
#   T14 two concurrent wrappers both succeed (no fixed scratch path)
#   T15 scratch dir cannot be created -> exit 6 (never 0)
#   T16 start-up signal stress: 200 runs, TERM/HUP/INT in rotation 5-40 ms after spawn -> no hang,
#       rc 143/129/130, zero leaked processes and zero leaked scratch dirs
#   T17 LUMEN_BIN unset while a `lumen` is on PATH -> exit 4 and that program never runs
#   T19 precondition of every signal case: HUP/INT/TERM are NOT ignored when the wrapper starts
#       (a test started as `cmd &` from a script inherits INT/QUIT ignored, and bash cannot reset a
#       signal ignored at its own start; the wrapper is therefore started through
#       `env --default-signal`, and T19 fails, naming the mask, if that is not enough)
#   T18 SIGKILL inside the first window (during mkfifo) -> rc 137 and the ONLY leftover is one
#       empty 0700 lumen_eof.* dir holding at most a 0-byte `err` and an empty `fifo`
#   T30-T35 signal x phase matrix, HUP/INT/TERM each, on a RECORDING stub (it logs every signal it
#       receives and exits 41/42/43 on HUP/INT/TERM; lumen's pdeathsig is TERM, so a recorded HUP
#       or INT can only have been forwarded):
#     T30 before the fork (signal sent from a mkfifo hook)      -> rc 128+n, lumen never started
#     T31 after the pending check, before the fork (setpriv probe hook) -> rc 128+n or 41-43, no hang
#     T32 child ignores the first signal                        -> re-sent, rc 41-43, >= 2 deliveries
#     T33 steady state                                          -> rc 41-43, signal recorded, no TERM
#     T34 during the child's own shutdown (stdin closed, child busy ~1 s and ignoring signals)
#                                                               -> rc 9, the child's REAL status
#     T35 a signal outside the forwarded set (USR1)             -> wrapper rc 138, child gets TERM
#   T20 the mutation check is INCONCLUSIVE (exit 2) when LUMEN_BIN is not ory/lumen, and when no
#       ory/lumen binary exists at all (it never reports a kill without a live binary)
#   T21 the mutation check's run classifier (KILLED / SURVIVED / INVALID) on a fixed table
#   T22 the mutation check end to end against a fake suite: survived -> 1, SKIP / unnamed failure
#       -> 2, named failure -> 0, baseline on another binary / failing baseline -> 2
# Usage        test_lumen_stdio_eof_wrapper.sh [--mutation-check]
#              exit 0 all pass; 1 a case failed; 2 INCONCLUSIVE (MUT_EXPECT_SHA mismatch); 77 + last
#              line "SKIP reason=topology_unsupported" when no ory/lumen binary exists (the gate cases
#              still run and a gate failure makes it exit 1, never 77).
#   --mutation-check: pins ONE ory/lumen binary by identity and sha256 (LUMEN_BIN, else the first
#   ory/lumen on PATH; none -> INCONCLUSIVE, exit 2). Runs a BASELINE of each suite in the same mode
#   (it must pass, on the pinned sha), then each mutant. A mutant is KILLED only when the suite exits
#   1 AND names a failing case AND its summary counts it; exit 0 with failed=0 is SURVIVED; anything
#   else (SKIP, crash, timeout, unnamed failure, mutant not applied or not parsing) is INVALID-MUTANT.
#   Exit 0 all killed; 1 any survived; 2 any invalid or the baseline/pin inconclusive.
#   Per-run logs and mutant diffs are kept (MUT_LOG_DIR, else a printed mktemp dir).
# Env          WRAP_UNDER_TEST wrapper path override; LUMEN_BIN first binary; LUMEN_PLUGIN_BIN second
#              binary (set, even empty, to skip the plugin-cache search); MUT_SINGLE_BIN=1 first binary
#              only; MUT_EXPECT_SHA required sha256 of the first binary; RUN_ONLY="live 30 31 ..." run
#              only those cases; MUT_ONLY="name ..." run only those mutants; MUT_LOG_DIR log dir;
#              MUT_TIMEOUT per-run seconds (900); MUT_WSUITE/MUT_MSUITE suite overrides (self-tests).
# Side-effects only under a mktemp -d scratch dir (removed on exit; the mutation logs are kept);
#              every process started is tracked and reaped.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
SELF="$HERE/$(basename -- "${BASH_SOURCE[0]:-$0}")"
ORIG="$HERE/../lumen_stdio_eof_wrapper.sh"
MCP_ORIG="$HERE/../lumen_mcp.sh"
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

# ---- binary identity: a regular executable carrying ory/lumen's Go build info that answers `version`
ORY_MARK="$(printf 'path\tgithub.com/ory/lumen')"
is_ory_lumen() { [ -n "${1:-}" ] && [ -f "$1" ] && [ -x "$1" ] && LC_ALL=C grep -aqF -- "$ORY_MARK" "$1" && timeout 10 "$1" version >/dev/null 2>&1; }
sha_of() { sha256sum <"$1" | cut -d' ' -f1; }
path_ory_lumen() { local c; while IFS= read -r c; do is_ory_lumen "$c" && { printf '%s\n' "$c"; return 0; }; done < <(type -ap lumen 2>/dev/null); return 1; }
newest_plugin_glob() { # highest VERSION (directory name), never the last path in path order
    local p v
    for p in "$HOME"/.claude*/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64; do
        [ -e "$p" ] || continue; v="${p%/bin/lumen-linux-amd64}"; printf '%s\t%s\n' "${v##*/}" "$p"
    done | sort -t$'\t' -k1,1V | tail -1 | cut -f2-
}
# classify_run RC LOG -> "KILLED <ids>" | "SURVIVED" | "INVALID <why>"
classify_run() {
    local rc="$1" log="$2" names failed
    names="$(awk '/^T[0-9]/ { st = ($2 == "[gate-logic]") ? $3 : $2; if (st == "FAIL") printf "%s ", $1 }' "$log" 2>/dev/null)"
    failed="$(grep '^cases=' "$log" 2>/dev/null | tail -1 | sed -n 's/.*failed=\([0-9][0-9]*\).*/\1/p')"
    if [ "$rc" -eq 1 ] && [ -n "$names" ] && [ -n "$failed" ] && [ "$failed" -ge 1 ]; then echo "KILLED ${names% }"
    elif [ "$rc" -eq 0 ] && [ -z "$names" ] && [ "$failed" = 0 ]; then echo "SURVIVED"
    else echo "INVALID rc=$rc failed=${failed:-none} named=${names:-none}"; fi
}

# kind<TAB>name<TAB>sed expression ; kind w = the wrapper, m = lumen_mcp.sh (run with its gate cases)
mutant_table() { cat <<'EOF'
w	drop_mapping	s/^\(\s*\)exit 0 *# MAP-EOF-TO-ZERO.*$/\1: # mutated/
w	loose_substring	s/grep -qx 'Error: server is closing: EOF'/grep -q 'server is closing'/
w	drop_tee_wait	s/^wait "\$teepid".*$/: # mutated/
w	drop_rc_eq_1	s/if \[ "\$rc" -eq 1 \] && grep/if grep/
w	drop_x_anchor	s/grep -qx 'Error: server is closing: EOF'/grep -q 'closing: EOF'/
w	drop_forwarding	/^trap .*on_sig /d
w	drop_hup_trap	/^trap 'on_sig HUP 1' HUP$/d
w	drop_int_trap	/^trap 'on_sig INT 2' INT$/d
w	drop_term_trap	/^trap 'on_sig TERM 15' TERM$/d
w	hup_wrong_num	s/^trap 'on_sig HUP 1' HUP$/trap 'on_sig HUP 15' HUP/
w	drop_int_reset	s/trap - INT QUIT; //
w	no_resend	s/"\$resent" -lt 5/"$resent" -lt 0/
w	wait_value_unguarded	s/if \[ "\$intr" -eq 0 \]; then rc=\$w; break; fi/rc=$w; break/
w	drop_final_wait	/# FINAL-WAIT/d
w	skip_wait_loop	s/^while kill -0 "\$lpid" 2>\/dev\/null; do$/while false; do/
w	drop_pending_check	/# PENDING-CHECK$/d
w	fixed_scratch	s|^scratch="\$(mktemp -d .*|scratch="${TMPDIR:-/tmp}/lumen_eof.fixed"; mkdir "$scratch" \|\| exit 6|
w	scratch_fail_ok	/^scratch=/s/|| exit 6/|| exit 0/
w	drop_pdeathsig	s/^\(\s*\)launcher=(setpriv.*$/\1launcher=()/
w	late_traps	/^trap .*on_sig/{H;d}; /^lpid=\$!$/G
w	path_guess	s/^LUMEN_BIN="\${LUMEN_BIN:-}"$/LUMEN_BIN="${LUMEN_BIN:-$(command -v lumen 2>\/dev\/null || true)}"/
w	drop_file_check	s/\[ ! -f "\$LUMEN_BIN" \] || //
m	no_export	/^export LUMEN_BIN$/d
m	bare_exec	s|^exec "\$HERE/lumen_stdio_eof_wrapper.sh"$|exec "$LUMEN_BIN" stdio|
m	drop_f_check	s/\[ -f "\$LUMEN_BIN" \] && \[ -x "\$LUMEN_BIN" \] || die 4/[ -x "$LUMEN_BIN" ] || die 4/
m	sort_by_path	s/^\(\s*\)done | sort -t.*# PLUGIN-PICK$/\1done | cut -f2- | sort -V | tail -1/
m	path_no_identity	s/LUMEN_BIN="\$(path_ory_lumen)"$/LUMEN_BIN="$(command -v lumen 2>\/dev\/null)"/
EOF
}

mutation_check() {
    local pin sha logs wsuite msuite k nm sx v n=0 killed=0 survived=0 invalid=0 need_w=0 need_m=0
    local depth="${MUT_HARNESS_DEPTH:-0}"   # the suite runs this check on itself (T20/T22): never recurse further
    if [ "$depth" -ge 2 ]; then echo "INCONCLUSIVE mutation check nested $depth levels deep: refusing to recurse"; return 2; fi
    wsuite="${MUT_WSUITE:-$SELF}"; msuite="${MUT_MSUITE:-$HERE/test_lumen_mcp.sh}"
    if [ -n "${LUMEN_BIN:-}" ]; then pin="$LUMEN_BIN"; else pin="$(path_ory_lumen || true)"; fi
    if ! is_ory_lumen "$pin"; then
        echo "INCONCLUSIVE no ory/lumen binary to pin (LUMEN_BIN='${LUMEN_BIN:-}', else PATH): a mutant run without a live binary proves nothing"
        echo "mutants=0 killed=0 survived=0 invalid=0 verdict=INCONCLUSIVE"; return 2
    fi
    pin="$(readlink -f "$pin")"; sha="$(sha_of "$pin")"
    echo "PIN path=$pin sha256=$sha version=$(timeout 10 "$pin" version 2>&1 | head -1)"
    if [ -n "${MUT_LOG_DIR:-}" ]; then logs="$MUT_LOG_DIR"; mkdir -p "$logs" || return 2
    else logs="$(mktemp -d "${TMPDIR:-/tmp}/lumen_mut_logs.XXXXXX")" || return 2; fi
    echo "LOGS $logs (kept)"
    mutant_table | while IFS=$'\t' read -r k nm sx; do
        [ -z "${MUT_ONLY:-}" ] || [[ " $MUT_ONLY " == *" $nm "* ]] || continue
        printf '%s\t%s\t%s\n' "$k" "$nm" "$sx"
    done > "$SCRATCH/selected"
    [ -s "$SCRATCH/selected" ] || { echo "INCONCLUSIVE MUT_ONLY='${MUT_ONLY:-}' selects no mutant"; return 2; }
    grep -q '^w' "$SCRATCH/selected" && need_w=1
    grep -q '^m' "$SCRATCH/selected" && need_m=1
    run_suite() { # kind name file -> RUN_RC, log $logs/<name>.log
        if [ "$1" = w ]; then
            env -u RUN_ONLY -u MUT_ONLY -u MUT_LOG_DIR -u MUT_WSUITE -u MUT_MSUITE -u LUMEN_PLUGIN_BIN \
                MUT_HARNESS_DEPTH=$((depth + 1)) MUT_NAME="$2" MUT_SINGLE_BIN=1 LUMEN_BIN="$pin" MUT_EXPECT_SHA="$sha" WRAP_UNDER_TEST="$3" \
                timeout "${MUT_TIMEOUT:-900}" bash "$wsuite" </dev/null >"$logs/$2.log" 2>&1
        else
            env -u RUN_ONLY -u MUT_ONLY -u MUT_LOG_DIR -u MUT_WSUITE -u MUT_MSUITE \
                MUT_HARNESS_DEPTH=$((depth + 1)) MUT_NAME="$2" MCP_GATE_ONLY=1 MCP_UNDER_TEST="$3" \
                timeout "${MUT_TIMEOUT:-900}" bash "$msuite" </dev/null >"$logs/$2.log" 2>&1
        fi
        RUN_RC=$?
    }
    mcp_dir() { # name [sed] -> MFILE: a copy dir holding (mutated) lumen_mcp.sh + the real wrapper
        local d="$SCRATCH/mm_$1"; mkdir -p "$d"; cp "$ORIG" "$d/lumen_stdio_eof_wrapper.sh"
        if [ -n "${2:-}" ]; then sed "$2" "$MCP_ORIG" >"$d/lumen_mcp.sh"; else cp "$MCP_ORIG" "$d/lumen_mcp.sh"; fi
        chmod +x "$d/lumen_mcp.sh" "$d/lumen_stdio_eof_wrapper.sh"; MFILE="$d/lumen_mcp.sh"
    }
    if [ "$need_w" -eq 1 ]; then
        run_suite w baseline_wrapper "$ORIG"; v="$(classify_run "$RUN_RC" "$logs/baseline_wrapper.log")"
        if [ "$v" != SURVIVED ] || ! grep -q '^BINARY ' "$logs/baseline_wrapper.log" \
           || grep '^BINARY ' "$logs/baseline_wrapper.log" | grep -vq "sha256=$sha "; then
            echo "INCONCLUSIVE wrapper-suite baseline did not pass on the pinned binary ($v; log $logs/baseline_wrapper.log)"; return 2
        fi
        echo "BASELINE wrapper suite PASS on sha256=$sha ($(grep '^cases=' "$logs/baseline_wrapper.log" | tail -1))"
    fi
    if [ "$need_m" -eq 1 ]; then
        mcp_dir baseline_mcp; run_suite m baseline_mcp "$MFILE"; v="$(classify_run "$RUN_RC" "$logs/baseline_mcp.log")"
        [ "$v" = SURVIVED ] || { echo "INCONCLUSIVE mcp-suite baseline did not pass ($v; log $logs/baseline_mcp.log)"; return 2; }
        echo "BASELINE mcp suite (gate cases) PASS ($(grep '^cases=' "$logs/baseline_mcp.log" | tail -1))"
    fi
    while IFS=$'\t' read -r k nm sx; do
        n=$((n + 1))
        if [ "$k" = w ]; then MFILE="$SCRATCH/mw_$nm.sh"; sed "$sx" "$ORIG" >"$MFILE"; chmod +x "$MFILE"; src="$ORIG"
        else mcp_dir "$nm" "$sx"; src="$MCP_ORIG"; fi
        if cmp -s "$src" "$MFILE"; then echo "MUTANT $nm: INVALID-MUTANT (the sed did not change the file)"; invalid=$((invalid + 1)); continue; fi
        if ! bash -n "$MFILE" 2>"$logs/$nm.syntax"; then echo "MUTANT $nm: INVALID-MUTANT (does not parse)"; invalid=$((invalid + 1)); continue; fi
        diff "$src" "$MFILE" >"$logs/$nm.diff"
        run_suite "$k" "$nm" "$MFILE"; v="$(classify_run "$RUN_RC" "$logs/$nm.log")"
        case "$v" in
            KILLED*) killed=$((killed + 1)); echo "MUTANT $nm: KILLED by: ${v#KILLED }" ;;
            SURVIVED) survived=$((survived + 1)); echo "MUTANT $nm: SURVIVED - FAIL (log $logs/$nm.log)" ;;
            *) invalid=$((invalid + 1)); echo "MUTANT $nm: INVALID-MUTANT ($v; log $logs/$nm.log)" ;;
        esac
    done < "$SCRATCH/selected"
    if [ "$survived" -gt 0 ]; then v=FAIL; elif [ "$invalid" -gt 0 ]; then v=INCONCLUSIVE; else v=PASS; fi
    echo "mutants=$n killed=$killed survived=$survived invalid=$invalid verdict=$v"
    case "$v" in PASS) return 0 ;; FAIL) return 1 ;; *) return 2 ;; esac
}
if [ "${1:-}" = "--mutation-check" ]; then mutation_check; exit $?; fi

FAILED=0; LIVE=0; GATE=0; TAG=""; KIND=live; LIVE_RAN=0
ok()  { [ "$KIND" = live ] && LIVE=$((LIVE+1)) || GATE=$((GATE+1)); echo "T$1$TAG PASS ${2:-}"; }
bad() { [ "$KIND" = live ] && LIVE=$((LIVE+1)) || GATE=$((GATE+1)); FAILED=$((FAILED+1)); echo "T$1$TAG FAIL ${2:-}"; }
want() { [ -z "${RUN_ONLY:-}" ] || [[ " $RUN_ONLY " == *" $1 "* ]]; }

# ---- how the wrapper under test is started: with HUP/INT/QUIT/TERM at their defaults ---------------
# A test started as an async job of a non-interactive shell inherits SIGINT/SIGQUIT IGNORED, and
# bash cannot reset a signal that was ignored when it started (`trap - INT` is then a no-op), so a
# wrapper started from such a test would ignore INT itself and every INT case would fail for a reason
# that is not the wrapper's (measured: a detached run gave T11 rc=999 with SigIgn=0x6). `env
# --default-signal` resets the dispositions at exec time; T19 checks the result.
DEFSIG=()
if env --default-signal=HUP,INT,QUIT,TERM true 2>/dev/null; then DEFSIG=(env --default-signal=HUP,INT,QUIT,TERM); fi
# sig_ign_at_start : prints the SigIgn mask a program started exactly like the wrapper would see
sig_ign_at_start() {
    ( trap - INT QUIT HUP TERM; exec "${DEFSIG[@]}" grep -m1 '^SigIgn:' /proc/self/status ) </dev/null 2>/dev/null &
    wait "$!"
}

# T19 runs first whenever a signal case runs, so a blocked signal is named before the cases fail
sigcases=0; for c in 19 live 16 18 30 31 32 33 34 35; do want "$c" && sigcases=1; done
if [ "$sigcases" -eq 1 ]; then
    TAG=" [gate-logic]"; KIND=gate
    line="$(sig_ign_at_start)"; hex="${line##*[[:space:]]}"
    if [[ "$hex" =~ ^[0-9a-fA-F]{16}$ ]]; then
        m=$((16#$hex)); blocked=""
        (( m & (1 << 0) )) && blocked="$blocked HUP"; (( m & (1 << 1) )) && blocked="$blocked INT"; (( m & (1 << 14) )) && blocked="$blocked TERM"
        if [ -z "$blocked" ]; then ok 19 "HUP/INT/TERM not ignored at the wrapper's start (SigIgn=$hex, launcher: ${DEFSIG[*]:-plain exec})"
        else bad 19 "ignored at the wrapper's start:$blocked (SigIgn=$hex; env --default-signal ${DEFSIG[*]:+used}${DEFSIG[*]:-unavailable}): every signal case below is invalid"; fi
    else bad 19 "could not read the SigIgn mask (got '${line:-nothing}')"; fi
    TAG=""; KIND=live
fi

# ---- binaries: LUMEN_BIN/PATH one first, newest plugin-cache one second; identity-checked ---------
BINS=""; LABELS=""; b1=""; b2=""
if [ -n "${LUMEN_BIN:-}" ]; then
    if is_ory_lumen "$LUMEN_BIN"; then b1="$LUMEN_BIN"; else echo "NOTE LUMEN_BIN='$LUMEN_BIN' is not ory/lumen (no Go build-info line, or 'version' fails): not tested"; fi
else b1="$(path_ory_lumen || true)"; fi
if [ -n "${MUT_EXPECT_SHA:-}" ]; then
    got=""; [ -n "$b1" ] && got="$(sha_of "$b1")"
    [ "$got" = "$MUT_EXPECT_SHA" ] || { echo "INCONCLUSIVE first binary sha256 '${got:-none}' != pinned '$MUT_EXPECT_SHA'"; exit 2; }
fi
if [ "${MUT_SINGLE_BIN:-0}" != 1 ]; then
    if [ -n "${LUMEN_PLUGIN_BIN+x}" ]; then b2="$LUMEN_PLUGIN_BIN"; else b2="$(newest_plugin_glob)"; fi
    if [ -n "$b2" ] && ! is_ory_lumen "$b2"; then echo "NOTE plugin binary '$b2' is not ory/lumen: not tested"; b2=""; fi
fi
[ -n "$b1" ] && { BINS="$b1"; LABELS="path"; }
if [ -n "$b2" ] && { [ -z "$b1" ] || [ "$(sha_of "$b1")" != "$(sha_of "$b2")" ]; }; then BINS="$BINS $b2"; LABELS="$LABELS plugin"; fi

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
    ( trap - INT QUIT HUP TERM; export TMPDIR="$TMPD"; exec "${DEFSIG[@]}" "$WRAP" ) <"$SCRATCH/in$n" >"$SCRATCH/o$n" 2>"$SCRATCH/e$n" 8>&- &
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
    export LUMEN_BIN="$1"; LUMEN_REAL="$(readlink -f "$1")"; TAG="@$2"; KIND=live; LIVE_RAN=1
    echo "BINARY label=$2 path=$LUMEN_REAL sha256=$(sha_of "$1") version=$("$1" version 2>&1 | head -1)"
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
            if [ "$lg" -eq 0 ] && [ "$left" -eq 0 ]; then ok 12 "SIGKILL of the wrapper after start-up: lumen stopped, scratch empty"; else bad 12 "lumen_gone_rc=$lg scratch_entries=$left"; fi
        else bad 12 "could not find the wrapper's own lumen child"; fi
        exec 8>&-
    else echo "T12$TAG SKIP reason=topology_unsupported (no setpriv)"; fi
}

if want live; then
    for i in $(seq 1 "$(echo $BINS | wc -w)"); do
        live_suite "$(echo $BINS | cut -d' ' -f"$i")" "$(echo $LABELS | cut -d' ' -f"$i")"
    done
fi

# ---- gate-logic cases ----------------------------------------------------------------------------
TAG=" [gate-logic]"; KIND=gate
stub() { printf '#!/bin/sh\n%s\nexit %s\n' "$2" "$3" > "$SCRATCH/stub_$1"; chmod +x "$SCRATCH/stub_$1"; }
E='Error: server is closing: EOF'
stub exact 'printf "%s\n" "'"$E"'" >&2' 1
if want 04; then
    LUMEN_BIN="$SCRATCH/nonexistent" "$WRAP" </dev/null >/dev/null 2>&1; r1=$?
    LUMEN_BIN="$SCRATCH" "$WRAP" </dev/null >/dev/null 2>&1; r2=$?
    if [ "$r1" -eq 4 ] && [ "$r2" -eq 4 ]; then ok 04 "missing binary / directory -> rc=4"; else bad 04 "rc=$r1/$r2"; fi
fi

if want 07; then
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
fi

if want 10; then
    core="$(taskset -cp $$ 2>/dev/null | sed 's/.*: //; s/[,-].*//')"
    if [ -n "$core" ]; then
        taskset -c "$core" bash -c 'while :; do :; done' & BUSY=$!; PIDS="$PIDS $BUSY"
        nz=0; for i in $(seq 1 200); do
            LUMEN_BIN="$SCRATCH/stub_exact" taskset -c "$core" "$WRAP" </dev/null >/dev/null 2>&1 || nz=$((nz+1))
        done
        kill -KILL "$BUSY" 2>/dev/null; wait "$BUSY" 2>/dev/null
        if [ "$nz" -eq 0 ]; then ok 10 "200/200 exact-stub runs exit 0 on core $core under contention"; else bad 10 "$nz/200 runs non-zero (capture read before tee finished)"; fi
    else bad 10 "taskset unavailable - inconclusive"; fi
fi

# T14 two concurrent wrappers
printf '#!/bin/sh\nsleep 1\nexit 0\n' > "$SCRATCH/stub_sleep1"; chmod +x "$SCRATCH/stub_sleep1"
if want 14; then
    LUMEN_BIN="$SCRATCH/stub_sleep1" "$WRAP" </dev/null >/dev/null 2>&1 & A=$!
    LUMEN_BIN="$SCRATCH/stub_sleep1" "$WRAP" </dev/null >/dev/null 2>&1 & B=$!
    wait "$A"; ra=$?; wait "$B"; rb=$?
    if [ "$ra" -eq 0 ] && [ "$rb" -eq 0 ]; then ok 14 "two concurrent wrappers both exit 0"; else bad 14 "rc=$ra/$rb"; fi
fi

# T15 scratch dir cannot be created
if want 15; then
    TMPDIR="$SCRATCH/does-not-exist" LUMEN_BIN="$SCRATCH/stub_exact" "$WRAP" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" -eq 6 ]; then ok 15 "scratch creation failure -> rc=6"; else bad 15 "rc=$rc (want 6)"; fi
fi

# T16 start-up signal stress, HUP/INT/TERM in rotation (the wrapper is started like a real client starts it:
# INT/QUIT/HUP/TERM at their defaults, not ignored)
if want 16; then
    ST="$SCRATCH/st"; mkdir "$ST"; hung=0; badrc=0; badlist=""; leakdir=0; n16=200
    for i in $(seq 1 "$n16"); do
        case $((i % 3)) in 0) s=TERM; w=143;; 1) s=HUP; w=129;; *) s=INT; w=130;; esac
        d="$ST/$i"; mkdir -p "$d/tmp"; mkfifo "$d/in"; exec 8<>"$d/in"
        ( trap - INT QUIT HUP TERM; export TMPDIR="$d/tmp" LUMEN_BIN="$SCRATCH/stub_sleep1"; exec "${DEFSIG[@]}" "$WRAP" ) <"$d/in" >/dev/null 2>&1 8>&- & WP=$!
        sleep "0.0$(printf '%02d' $((5 + (i * 7) % 36)))"
        kill -s "$s" "$WP" 2>/dev/null
        for j in $(seq 1 50); do kill -0 "$WP" 2>/dev/null || break; sleep 0.1; done
        if kill -0 "$WP" 2>/dev/null; then hung=$((hung+1)); kill -KILL "$WP" 2>/dev/null; fi
        wait "$WP" 2>/dev/null; rc=$?
        [ "$rc" -eq "$w" ] || { badrc=$((badrc+1)); badlist="$badlist ${i}:$s:rc$rc"; }
        exec 8>&-
        [ "$(entries "$d/tmp")" -ne 0 ] && leakdir=$((leakdir+1))
    done
    sleep 1.5
    leakproc=0
    for p in /proc/[0-9]*; do
        p="${p#/proc/}"; [ "$p" = "$$" ] && continue
        if ls -l "/proc/$p/fd" 2>/dev/null | grep -q -- "$ST/"; then leakproc=$((leakproc+1)); kill -KILL "$p" 2>/dev/null; fi
    done
    if [ "$hung" -eq 0 ] && [ "$badrc" -eq 0 ] && [ "$leakdir" -eq 0 ] && [ "$leakproc" -eq 0 ]; then ok 16 "$n16 runs (TERM/HUP/INT): no hang, rc 143/129/130, 0 leaked scratch dirs, 0 leaked processes"
    else bad 16 "hung=$hung bad_rc=$badrc[$badlist ] leaked_dirs=$leakdir leaked_procs=$leakproc (of $n16)"; fi
fi

# T17 the wrapper never guesses the binary from PATH
if want 17; then
    mkdir -p "$SCRATCH/p17"; printf '#!/bin/sh\n: >"%s"\nexit 0\n' "$SCRATCH/ran17" > "$SCRATCH/p17/lumen"; chmod +x "$SCRATCH/p17/lumen"
    env -u LUMEN_BIN PATH="$SCRATCH/p17:$PATH" "$WRAP" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" -eq 4 ] && [ ! -e "$SCRATCH/ran17" ]; then ok 17 "LUMEN_BIN unset -> rc 4, the 'lumen' on PATH never ran"
    else bad 17 "rc=$rc (want 4) ran_path_lumen=$([ -e "$SCRATCH/ran17" ] && echo yes || echo no)"; fi
fi

# ---- signal x phase matrix on a recording stub ---------------------------------------------------
RSTUB="$SCRATCH/stub_rec"
cat > "$RSTUB" <<'EOF'
#!/bin/sh
# recording stub: logs argv and every signal it handles; HUP/INT/TERM -> exit 41/42/43
echo "start $*" >>"$REC"
rec() { echo "sig $1" >>"$REC"; }
case "${STUB_MODE:-steady}" in
steady)
    trap 'rec HUP; exit 41' HUP; trap 'rec INT; exit 42' INT; trap 'rec TERM; exit 43' TERM
    : >"$REC.ready"; while :; do sleep 0.05; done ;;
firstignored)
    n=0; h() { n=$((n + 1)); rec "$1"; [ "$n" -ge 2 ] && exit "$2"; }
    trap 'h HUP 41' HUP; trap 'h INT 42' INT; trap 'h TERM 43' TERM
    : >"$REC.ready"; while :; do sleep 0.05; done ;;
shutdown)
    trap 'rec HUP' HUP; trap 'rec INT' INT; trap 'rec TERM' TERM
    : >"$REC.ready"; cat >/dev/null; echo shutting >>"$REC"
    i=0; while [ "$i" -lt 20 ]; do sleep 0.05; i=$((i + 1)); done; exit 9 ;;
esac
EOF
chmod +x "$RSTUB"
REAL_MKFIFO="$(command -v mkfifo)"; REAL_SETPRIV="$(command -v setpriv 2>/dev/null || true)"
HK="$SCRATCH/hooks"; mkdir -p "$HK/mkfifo" "$HK/setpriv"
# the hooks signal their parent (the wrapper) at a chosen moment, then run the real tool
printf '#!/bin/sh\n[ -n "${HOOK_SIG:-}" ] && kill -s "$HOOK_SIG" "$PPID"\nexec "%s" "$@"\n' "$REAL_MKFIFO" > "$HK/mkfifo/mkfifo"
printf '#!/bin/sh\nif [ -n "${HOOK_SIG:-}" ] && [ "$*" = "--pdeathsig TERM true" ]; then kill -s "$HOOK_SIG" "$PPID"; fi\nexec "%s" "$@"\n' "$REAL_SETPRIV" > "$HK/setpriv/setpriv"
chmod +x "$HK/mkfifo/mkfifo" "$HK/setpriv/setpriv"
MN=0
mstart() { # MODE [PATH-prefix] [HOOK_SIG] -> WP, MD, REC
    MD="$SCRATCH/mx$MN"; MN=$((MN + 1)); mkdir -p "$MD/tmp"; mkfifo "$MD/in"; REC="$MD/rec"; exec 8<>"$MD/in"
    ( trap - INT QUIT HUP TERM; export TMPDIR="$MD/tmp" REC STUB_MODE="$1" HOOK_SIG="${3:-}" LUMEN_BIN="$RSTUB"
      [ -n "${2:-}" ] && export PATH="$2:$PATH"; exec "${DEFSIG[@]}" "$WRAP" ) <"$MD/in" >"$MD/o" 2>"$MD/e" 8>&- &
    WP=$!; PIDS="$PIDS $WP"
}
waitfile() { local i; for i in $(seq 1 100); do [ -e "$1" ] && return 0; sleep 0.05; done; return 1; }
signum() { case $1 in HUP) echo 1;; INT) echo 2;; TERM) echo 15;; esac; }
stubrc() { case $1 in HUP) echo 41;; INT) echo 42;; TERM) echo 43;; esac; }
siglines() { grep -c "^sig $2\$" "$1" 2>/dev/null; }

for s in HUP INT TERM; do
    n="$(signum "$s")"; sr="$(stubrc "$s")"
    if want 30; then # before the fork
        mstart steady "$HK/mkfifo" "$s"; reap_wp; rc=$REAP_RC; exec 8>&-
        if [ "$rc" -eq $((128 + n)) ] && [ ! -e "$REC" ] && [ "$(entries "$MD/tmp")" -eq 0 ]; then ok "30-$s" "before the fork: rc $rc, child never started, scratch removed"
        else bad "30-$s" "rc=$rc (want $((128 + n))) child_started=$([ -e "$REC" ] && echo yes || echo no) scratch_entries=$(entries "$MD/tmp")"; fi
    fi
    if want 31; then # after the pending check, before the fork
        if [ -n "$REAL_SETPRIV" ]; then
            mstart steady "$HK/setpriv" "$s"; reap_wp; rc=$REAP_RC; exec 8>&-
            other="$(grep '^sig ' "$REC" 2>/dev/null | grep -vx "sig $s")"
            if { [ "$rc" -eq $((128 + n)) ] || [ "$rc" -eq "$sr" ]; } && [ -z "$other" ] && [ "$(entries "$MD/tmp")" -eq 0 ]; then ok "31-$s" "between pending check and fork: rc $rc, no hang"
            else bad "31-$s" "rc=$rc (want $((128 + n)) or $sr) other_signals='$other' scratch_entries=$(entries "$MD/tmp")"; fi
        else echo "T31-$s$TAG SKIP reason=topology_unsupported (no setpriv to hook)"; fi
    fi
    if want 32; then # child ignores the first signal
        mstart firstignored; waitfile "$REC.ready"; kill -s "$s" "$WP"; reap_wp; rc=$REAP_RC; exec 8>&-
        c="$(siglines "$REC" "$s")"
        if [ "$rc" -eq "$sr" ] && [ "${c:-0}" -ge 2 ]; then ok "32-$s" "first signal ignored by the child, re-sent: rc $rc, $c deliveries"
        else bad "32-$s" "rc=$rc (want $sr) deliveries=${c:-0} (want >= 2)"; fi
    fi
    if want 33; then # steady state
        mstart steady; waitfile "$REC.ready"; kill -s "$s" "$WP"; reap_wp; rc=$REAP_RC; exec 8>&-
        c="$(siglines "$REC" "$s")"; t="$(siglines "$REC" TERM)"
        if [ "$rc" -eq "$sr" ] && [ "${c:-0}" -ge 1 ] && { [ "$s" = TERM ] || [ "${t:-0}" -eq 0 ]; } && [ "$(entries "$MD/tmp")" -eq 0 ]; then ok "33-$s" "steady state: forwarded (child recorded SIG$s), rc $rc = the child's status"
        else bad "33-$s" "rc=$rc (want $sr) recorded_$s=${c:-0} recorded_TERM=${t:-0} scratch_entries=$(entries "$MD/tmp")"; fi
    fi
    if want 34; then # during the child's own shutdown
        mstart shutdown; waitfile "$REC.ready"; exec 8>&-
        for i in $(seq 1 100); do grep -qx shutting "$REC" 2>/dev/null && break; sleep 0.02; done
        kill -s "$s" "$WP"; reap_wp; rc=$REAP_RC
        c="$(siglines "$REC" "$s")"
        if [ "$rc" -eq 9 ] && [ "${c:-0}" -ge 1 ]; then ok "34-$s" "during the child's shutdown: forwarded, rc 9 = the child's real status"
        else bad "34-$s" "rc=$rc (want 9) recorded_$s=${c:-0}"; fi
    fi
done
if want 35; then # outside the forwarded set
    if [ -n "$REAL_SETPRIV" ]; then
        mstart steady; waitfile "$REC.ready"; kill -s USR1 "$WP"; reap_wp; rc=$REAP_RC
        for i in $(seq 1 60); do grep -qx 'sig TERM' "$REC" 2>/dev/null && break; sleep 0.05; done; exec 8>&-
        if [ "$rc" -eq 138 ] && grep -qx 'sig TERM' "$REC"; then ok 35 "USR1 is not forwarded: wrapper rc 138, the child got TERM from pdeathsig"
        else bad 35 "rc=$rc (want 138) child_got_TERM=$(grep -qx 'sig TERM' "$REC" 2>/dev/null && echo yes || echo no)"; fi
    else echo "T35$TAG SKIP reason=topology_unsupported (no setpriv)"; fi
fi

# T18 the narrowed SIGKILL claim: a SIGKILL inside the first window leaves exactly one empty 0700 dir
if want 18; then
    mstart steady "$HK/mkfifo" KILL; reap_wp; rc=$REAP_RC; exec 8>&-; sleep 0.3
    dirs="$(ls -A "$MD/tmp" 2>/dev/null)"; okent=1; detail=""
    if [ "$(printf '%s\n' "$dirs" | grep -c '^lumen_eof\.')" -eq 1 ] && [ "$(entries "$MD/tmp")" -eq 1 ]; then
        dd="$MD/tmp/$dirs"; mode="$(stat -c %a "$dd")"
        for f in $(ls -A "$dd"); do
            case "$f" in err) [ -f "$dd/err" ] && [ ! -s "$dd/err" ] || okent=0 ;; fifo) [ -p "$dd/fifo" ] || okent=0 ;; *) okent=0 ;; esac
            detail="$detail $f"
        done
    else mode="none"; okent=0; fi
    if [ "$rc" -eq 137 ] && [ "$mode" = 700 ] && [ "$okent" -eq 1 ] && [ ! -e "$REC" ]; then ok 18 "SIGKILL in the first window: rc 137, one empty 0700 dir (entries:${detail:- none})"
    else bad 18 "rc=$rc (want 137) leftover='$(printf '%s' "$dirs" | tr '\n' ' ')' mode=$mode entries:${detail:- none} child_started=$([ -e "$REC" ] && echo yes || echo no)"; fi
fi

# ---- the mutation check's own logic ---------------------------------------------------------------
if want 20; then
    H="$SCRATCH/h20"; mkdir -p "$H/bin"
    printf '#!/bin/sh\necho "usage: notlumen" >&2\nexit 2\n' >"$H/notlumen"; chmod +x "$H/notlumen"
    env -u RUN_ONLY MUT_ONLY=drop_mapping MUT_LOG_DIR="$H/logs_a" LUMEN_BIN="$H/notlumen" bash "$SELF" --mutation-check >"$H/a.out" 2>&1; ra=$?
    env -u RUN_ONLY -u LUMEN_BIN MUT_ONLY=drop_mapping MUT_LOG_DIR="$H/logs_b" PATH="$H/bin:/usr/bin:/bin" bash "$SELF" --mutation-check >"$H/b.out" 2>&1; rb=$?
    if [ "$ra" -eq 2 ] && grep -q '^INCONCLUSIVE' "$H/a.out" && [ ! -e "$H/logs_a" ]; then ok 20a "LUMEN_BIN not ory/lumen -> INCONCLUSIVE, exit 2, nothing run"
    else bad 20a "rc=$ra out='$(head -c 200 "$H/a.out" | tr '\n' ' ')'"; fi
    if [ "$rb" -eq 2 ] && grep -q '^INCONCLUSIVE' "$H/b.out" && [ ! -e "$H/logs_b" ]; then ok 20b "no ory/lumen binary at all -> INCONCLUSIVE, exit 2, nothing run"
    else bad 20b "rc=$rb out='$(head -c 200 "$H/b.out" | tr '\n' ' ')'"; fi
fi
if want 21; then
    mism=""; i21=0
    c21() { # want rc log-text
        i21=$((i21 + 1)); printf '%s\n' "$3" >"$SCRATCH/c21.log"; local got; got="$(classify_run "$2" "$SCRATCH/c21.log")"
        case "$got" in "$1"*) ;; *) mism="$mism #$i21:got[$got]" ;; esac
    }
    c21 "KILLED T05@path" 1 $'T05@path FAIL x\ncases=3 live=1 gate_logic=2 failed=1'
    c21 "KILLED T07" 1 $'T07 [gate-logic] FAIL x\ncases=3 live=0 gate_logic=3 failed=1'
    c21 "KILLED T08a T09" 1 $'T08a [gate-logic] FAIL x\nT09 [gate-logic] FAIL y\ncases=8 failed=2'
    c21 "SURVIVED" 0 $'T01 PASS a\ncases=1 live=1 gate_logic=0 failed=0'
    c21 "INVALID" 77 $'cases=2 live=0 gate_logic=2 failed=0\nSKIP reason=topology_unsupported'
    c21 "INVALID" 124 'T01 PASS a'
    c21 "INVALID" 1 'bash: line 3: syntax error near unexpected token'
    c21 "INVALID" 1 'T05@path FAIL x'
    c21 "INVALID" 0 $'T05@path FAIL x\ncases=1 live=1 gate_logic=0 failed=1'
    c21 "INVALID" 2 "INCONCLUSIVE first binary sha256 'x' != pinned 'y'"
    c21 "INVALID" 1 $'T12@path SKIP reason=topology_unsupported\ncases=1 live=1 gate_logic=0 failed=0'
    if [ -z "$mism" ]; then ok 21 "classifier: $i21/$i21 table rows (named FAIL+summary -> KILLED; SKIP/crash/timeout/unnamed -> INVALID)"
    else bad 21 "mismatches:$mism"; fi
fi
if want 22; then
    H="$SCRATCH/h22"; mkdir -p "$H"
    printf '#!/bin/sh\n[ "$1" = version ] && { echo "lumen fake-ory"; exit 0; }\nexit 3\n: <<X\n%s\nX\n' "$ORY_MARK" >"$H/orylumen"; chmod +x "$H/orylumen"
    cat >"$H/fakesuite.sh" <<'EOF'
#!/usr/bin/env bash
sha="${MUT_EXPECT_SHA:-none}"; [ "$FAKE_MODE" = othersha ] && sha=0000
echo "BINARY label=path path=$LUMEN_BIN sha256=$sha version=fake"
if [ "$MUT_NAME" = baseline_wrapper ] || [ "$FAKE_MODE" = allpass ]; then
    [ "$FAKE_MODE" = basefail ] && { echo "T01@path FAIL base"; echo "cases=1 live=1 gate_logic=0 failed=1"; exit 1; }
    echo "T01@path PASS"; echo "cases=1 live=1 gate_logic=0 failed=0"; exit 0
fi
case "$FAKE_MODE" in
    skip) echo "cases=1 live=0 gate_logic=1 failed=0"; echo "SKIP reason=topology_unsupported"; exit 77 ;;
    killnamed) echo "T15 [gate-logic] FAIL x"; echo "cases=1 live=0 gate_logic=1 failed=1"; exit 1 ;;
    killunnamed) echo "boom"; exit 1 ;;
esac
EOF
    chmod +x "$H/fakesuite.sh"; mism=""
    for row in "allpass 1 SURVIVED" "skip 2 INVALID-MUTANT" "killnamed 0 KILLED by: T15" "killunnamed 2 INVALID-MUTANT" "othersha 2 INCONCLUSIVE" "basefail 2 INCONCLUSIVE"; do
        m="${row%% *}"; rest="${row#* }"; wrc="${rest%% *}"; wtxt="${rest#* }"
        env -u RUN_ONLY FAKE_MODE="$m" MUT_WSUITE="$H/fakesuite.sh" MUT_ONLY=drop_mapping MUT_LOG_DIR="$H/logs_$m" LUMEN_BIN="$H/orylumen" \
            bash "$SELF" --mutation-check >"$H/$m.out" 2>&1; r=$?
        { [ "$r" -eq "$wrc" ] && grep -qF -- "$wtxt" "$H/$m.out"; } || mism="$mism $m:rc$r"
        # an inconclusive baseline must stop the check before any mutant runs
        if [ "$wtxt" = INCONCLUSIVE ] && grep -q '^MUTANT ' "$H/$m.out"; then mism="$mism $m:ran-mutants-after-a-bad-baseline"; fi
    done
    if [ -z "$mism" ]; then ok 22 "mutation check end to end: survived->1, SKIP/unnamed->2, named kill->0, other sha / failing baseline->2"
    else bad 22 "mismatches:$mism"; fi
fi

echo "cases=$((LIVE+GATE)) live=$LIVE gate_logic=$GATE failed=$FAILED"
[ "$FAILED" -eq 0 ] || exit 1
if [ "$LIVE_RAN" -eq 0 ] && want live; then echo "SKIP reason=topology_unsupported (no ory/lumen binary: live cases not run; the gate-logic cases above passed)"; exit 77; fi
exit 0
