#!/bin/sh
# =============================================================================
# test_multitrack_supervisor_watch_orphan.sh — CON-128 permanent regression
#     guard: `multitrack_supervisor.sh watch` orphaned its `sleep` child when
#     the daemon received SIGTERM.
# -----------------------------------------------------------------------------
# Purpose:
#   `cmd_watch` used to sleep with a FOREGROUND `sleep "$_interval"` and
#   installed no signal traps, so a SIGTERM/SIGINT/SIGHUP to the daemon killed
#   the shell but left the `sleep` child running, reparented to init, for a
#   whole interval (review finding F-PRE-1; measured on the host as
#   `sleep 99872N` processes surviving for days). This test drives the REAL
#   daemon, signals it, and asserts that no process carrying the run's own
#   interval token survives it.
#
#   Why a dedicated test when test_multitrack_supervisor_wiring.sh already has
#   a step (f3): that step lives inside a suite that needs the CONSUMER's RB-05
#   mock fixture and exits 77 (`reason=rb05_mock_absent`) whenever the test
#   runs from a bare constitution checkout (the self-rooted case), so in this
#   repository the orphan property has no runnable guard. This test needs no
#   fixture at all: the daemon's own `sleep` is the only dependency.
#
#   A NOTE ON A PRIOR "CLAIMED" PROOF (section 11.4.226 anti-echo): an audit of
#   2026-12-04 recorded the CON-128 evidence as
#   `(sleep 600 & pid=$!; kill -TERM $pid; sleep 1; kill -0 $pid)` ->
#   "daemon alive: no". That probes an ordinary `sleep`, never the daemon and
#   never its children, so it could not have failed for any change to cmd_watch
#   -- wrong-layer evidence. This test signals the daemon itself and inspects
#   the daemon's OWN children read from /proc, so it goes RED on the pre-fix
#   artifact (proven below, from real git history) and GREEN on the fix.
#
#   MUTANT PHASE (CON-138, review F120-1 / N120-1..3). A GREEN battery that only
#   ever signals SIGTERM cannot see a mutant that removes ONE trap: the wiring
#   test sent only SIGTERM, so `noint` (the INT trap deleted) survived it. This
#   test therefore also builds a mutant of the CURRENT supervisor for EACH of
#   the three signals -- that signal's `trap` line deleted, nothing else --
#   launches it under `env --default-signal=...`, signals it, and REQUIRES the
#   orphan to appear. A mutant that does NOT orphan means the corresponding
#   GREEN case could have passed without its trap (the guard would be
#   decoration), so the mutant phase fails closed. Each mutant is proved to be
#   a real single-line mutation before it runs (exactly one line removed and
#   the copy still parses, section 11.4.115(F): a mutation that did not apply
#   must never be reported as a killed mutant).
#
#   HONEST LIMIT, MEASURED, NOT ASSUMED (section 11.4.201(1) -- a guard must
#   not assert a condition the platform makes impossible): POSIX says signals
#   ignored on entry to a NON-INTERACTIVE shell cannot be trapped, and a
#   non-interactive shell sets SIGINT and SIGQUIT to SIG_IGN for every
#   asynchronous (background) child. `multitrack_bootstrap.sh` launches this
#   daemon as a background job, so in that launch mode `trap ... INT` cannot
#   fire -- measured on this host: the child sees `SigIgn: 0000000000000006`
#   (SIGINT|SIGQUIT) and survives SIGINT. That is shell semantics, NOT a
#   defect in cmd_watch (a background daemon is meant to ignore a terminal's
#   Ctrl-C), so the SIGINT case is exercised under
#   `env --default-signal=INT,TERM,HUP`, which clears the inherited ignore and
#   therefore proves the TRAP ITSELF; the launch-mode limit is recorded as a
#   separate measured note. When `env --default-signal` is unavailable
#   (coreutils < 8.31, busybox) the SIGINT case is an honest SKIP naming the
#   reason, never a FAIL and never a silent PASS.
#
# Usage:
#   sh scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh
#   RED_MODE=1 sh ... (pre-fix artifact only)  |  RED_MODE=0 sh ... (fixed only)
#
# Inputs (env, all optional):
#   RED_MODE        both | 1 | 0 (default both). "1" runs only the pre-fix
#                   (RED) battery, "0" only the current (GREEN) battery.
#   RED_PIN         git commit holding the PRE-FIX supervisor; default is the
#                   parent of 9dc91300 (the commit that introduced the traps
#                   and the backgrounded sleep). An unreachable pin FAILs
#                   closed -- it never silently degrades into a GREEN-only run.
#   MUT_PHASE       1 (default) runs the per-signal mutant phase, 0 skips it
#                   (diagnostics only: a skipped mutant phase is reported as a
#                   SKIP, never as a PASS).
#   WATCH_ORPHAN_EVIDENCE_DIR   override the evidence directory.
#
# Outputs:
#   PASS/FAIL/SKIP lines on stdout and in $EV/results.log; $EV/normalized.txt
#   holding the PID-free result tokens of each GREEN iteration, compared byte
#   for byte across the 3 iterations (section 11.4.50 determinism).
#
# Side-effects:
#   Starts and signals real `multitrack_supervisor.sh watch` daemons under a
#   mktemp -d scratch directory. Every pid this test starts or finds is
#   signalled only after its own /proc children were read, with a single
#   positive pid greater than 1 and never a process group (section 11.4.263).
#   The scratch directory is removed through safe_rm_rf (section 11.4.287(B));
#   when bash or that library is missing nothing is removed (a leaked scratch
#   directory, never an unguarded delete).
#
# Dependencies:
#   sh (POSIX; runs under dash and bash), git (to extract the pre-fix artifact),
#   /proc (Linux) for the children read, pgrep for the token census.
#   $CONST/scripts/lib/safe_rm.sh (optional, bash-only, cleanup only).
#
# Cross-references:
#   scripts/multitrack/multitrack_supervisor.sh (cmd_watch, _sup_watch_stop)
#   scripts/multitrack/test_multitrack_supervisor_wiring.sh (step f3)
#   review F120-1 / N120-1..3 (the wiring test signalled only SIGTERM)
#   Constitution section 11.4.292 (reproduce first), section 11.4.115
#   (RED on the broken artifact), section 11.4.50 (determinism), section
#   11.4.263 (signal safety), section 11.4.287 (delete safety).
#   Workable item CON-128.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

CONST_ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SUP="$CONST_ROOT/scripts/multitrack/multitrack_supervisor.sh"
[ -f "$SUP" ] || { echo "FATAL: not found: $SUP" >&2; exit 91; }
sh -n "$SUP" 2>/dev/null || { echo "FATAL: $SUP fails sh -n" >&2; exit 92; }

RED_PIN=${RED_PIN:-95ba8919}
RED_MODE=${RED_MODE:-both}
case "$RED_MODE" in
    both) PHASES="1 0" ;;
    1)    PHASES="1" ;;
    0)    PHASES="0" ;;
    *) echo "FATAL: RED_MODE must be both, 1 or 0 (got '$RED_MODE')" >&2; exit 2 ;;
esac

command -v pgrep >/dev/null 2>&1 || { echo "FATAL: pgrep is required for the token census" >&2; exit 93; }
[ -d /proc/self ] || { echo "FATAL: /proc is required for the children read" >&2; exit 93; }

RUN_TS=$(date -u +%Y-%m-%dT%H-%M-%SZ)
EV="${WATCH_ORPHAN_EVIDENCE_DIR:-$CONST_ROOT/qa-results/multitrack/watch_orphan_${RUN_TS}-$$}"
mkdir -p "$EV"
RESULTS="$EV/results.log"
: > "$RESULTS"
NORMALIZED="$EV/normalized.txt"
: > "$NORMALIZED"

PASS=0; FAIL=0; SKIP=0
pass() { PASS=$((PASS+1)); printf 'PASS: %s [evidence: %s]\n' "$1" "$2" | tee -a "$RESULTS"; }
fail() { FAIL=$((FAIL+1)); printf 'FAIL: %s [evidence: %s]\n' "$1" "$2" | tee -a "$RESULTS"; }
skip() { SKIP=$((SKIP+1)); printf 'SKIP: %s (%s) [evidence: %s]\n' "$1" "$2" "$3" | tee -a "$RESULTS"; }

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mt_watch_orphan.XXXXXX")

# Does `env` support --default-signal (coreutils >= 8.31)? It is the only way
# to clear the SIG_IGN a background job inherits for SIGINT, so without it the
# SIGINT trap cannot be exercised at all and the case degrades to an honest
# SKIP (measured, not guessed).
if env --default-signal=INT true 2>/dev/null; then
    CLEAR_INT=1
else
    CLEAR_INT=0
fi

# _children <pid>: the direct children of <pid> (Linux /proc), one per line.
_children() {
    cat /proc/"$1"/task/*/children 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+$' || true
}
# _sleep_kids <daemon-pid> <token>: the daemon's OWN children whose command line
# is exactly `sleep <token>`. A raw /proc children snapshot also lists
# TRANSIENT pipeline pids (`head`, `grep`, a command substitution), and such a
# pid is gone microseconds later, so classifying "kids_left" from the raw
# snapshot can read a real orphan as clean -- a false GREEN, the section
# 11.4.201(6) false-null measured while reproducing CON-138 (a mutant that had
# orphaned its sleep was reported clean when the sampled child happened to be a
# transient). The token is unique to this run, so identifying the sleep child
# by its own command line is deterministic.
_sleep_kids() {
    for _sk_c in $(_children "$1"); do
        case "$(tr '\0' ' ' < /proc/"$_sk_c"/cmdline 2>/dev/null)" in
            "sleep $2 "*) printf '%s\n' "$_sk_c" ;;
        esac
    done
}
# _ppid <pid>: the current parent pid of <pid>, or empty when it is gone.
_ppid() {
    sed -n 's/^PPid:[[:space:]]*\([0-9][0-9]*\).*/\1/p' /proc/"$1"/status 2>/dev/null | head -n1
}
# _alive <pid>: 0 when the pid still exists. Any pid <= 1 is "not ours".
_alive() {
    case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac
    [ "$1" -gt 1 ] || return 1
    kill -0 "$1" 2>/dev/null
}
# _kill_ours <signal> <pid>: children first, then the pid, each a single
# positive pid greater than 1 (section 11.4.263 -- never a process group).
_kill_ours() {
    _ko_sig=$1; _ko_pid=${2:-}
    _alive "$_ko_pid" || return 0
    for _ko_c in $(_children "$_ko_pid"); do
        _alive "$_ko_c" && kill "-$_ko_sig" "$_ko_c" 2>/dev/null
    done
    kill "-$_ko_sig" "$_ko_pid" 2>/dev/null || true
}
# _tok_pids <token>: pids whose real command line is EXACTLY this run's sleep
# (`sleep <token>`) or this run's daemon (`... multitrack_supervisor.sh watch
# --interval <token>`). The token is unique per run, so nothing else matches;
# pgrep never matches itself; a bare "sleep <token>" cannot match a longer
# sleep of another run because the pattern is end-anchored.
_tok_pids() {
    pgrep -f "^(sleep $1\$|.*multitrack_supervisor\.sh watch --interval $1( |\$))" 2>/dev/null || true
}
_count_tok() {
    _tok_pids "$1" | grep -c . || true
}

PIDS_FILE="$WORK/pids"
: > "$PIDS_FILE"
_record_pid() { printf '%s\n' "$1" >> "$PIDS_FILE"; }

cleanup() {
    while IFS= read -r _p; do
        [ -n "$_p" ] || continue
        _kill_ours TERM "$_p"
    done < "$PIDS_FILE"
    sleep 1 2>/dev/null || true
    while IFS= read -r _p; do
        [ -n "$_p" ] || continue
        _kill_ours KILL "$_p"
    done < "$PIDS_FILE"
    # Never remove through a variable we did not assign ourselves, and never
    # with a bare recursive delete (section 11.4.287).
    [ -n "${WORK:-}" ] && [ -d "$WORK" ] || return 0
    bash -c '. "$1" && safe_rm_rf "${2:?}"' _cleanup "$CONST_ROOT/scripts/lib/safe_rm.sh" "$WORK" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

# =============================================================================
# Control needle: the fix's own shape is present in the CURRENT file, and
# absent from the pre-fix artifact. Without this, a GREEN battery could pass
# on a file that never had the bug (the census would be blind) and a RED
# battery could pass on a file that already had the fix.
# =============================================================================
_cur_bg=$(grep -c '_sup_sleep_pid=\$!' "$SUP" 2>/dev/null); _cur_bg=${_cur_bg:-0}
_cur_tr=$(grep -c "_sup_watch_stop [0-9]" "$SUP" 2>/dev/null); _cur_tr=${_cur_tr:-0}
if [ "$_cur_bg" -ge 1 ] && [ "$_cur_tr" -ge 3 ]; then
    pass "control: the CURRENT supervisor carries the fix (backgrounded sleep x$_cur_bg, signal traps x$_cur_tr)" "$SUP"
else
    fail "control: the CURRENT supervisor lost the fix (backgrounded sleep x$_cur_bg, traps x$_cur_tr)" "$SUP"
fi

PREFIX_DIR="$WORK/prefix_engine"
mkdir -p "$PREFIX_DIR"
PREFIX_SUP="$PREFIX_DIR/multitrack_supervisor.sh"
if git -C "$CONST_ROOT" rev-parse --verify --quiet "${RED_PIN}^{commit}" >/dev/null 2>&1 \
   && git -C "$CONST_ROOT" show "$RED_PIN:scripts/multitrack/multitrack_supervisor.sh" > "$PREFIX_SUP" 2>/dev/null; then
    _pre_bg=$(grep -c '_sup_sleep_pid=\$!' "$PREFIX_SUP" 2>/dev/null); _pre_bg=${_pre_bg:-0}
    _pre_tr=$(grep -c "_sup_watch_stop [0-9]" "$PREFIX_SUP" 2>/dev/null); _pre_tr=${_pre_tr:-0}
    if [ "$_pre_bg" -eq 0 ] && [ "$_pre_tr" -eq 0 ]; then
        pass "control: the PRE-FIX artifact at $RED_PIN has neither the backgrounded sleep nor a signal trap (the defect is present, so a RED run is possible)" "$PREFIX_SUP"
    else
        fail "control: the artifact at $RED_PIN already carries the fix (backgrounded sleep x$_pre_bg, traps x$_pre_tr) -- RED would be vacuous" "$PREFIX_SUP"
    fi
    PREFIX_OK=1
else
    fail "control: the pre-fix pin $RED_PIN is unreachable, so the RED phase cannot run (fail closed, never a silent GREEN-only run)" "$CONST_ROOT"
    PREFIX_OK=0
fi

# =============================================================================
# _run_case <label> <supervisor path> <signal> <expect: orphan|clean> [clear_int]
#   Starts the real daemon with a per-run token, waits until the token census
#   sees the daemon AND its sleep child (the positive control -- a blind scan
#   would read 0 before and 0 after and prove nothing), reads the daemon's own
#   children from /proc, signals the daemon, and classifies the outcome.
#   clear_int=1 launches it through `env --default-signal=INT,TERM,HUP` so an
#   inherited SIG_IGN cannot mask the trap (see the header's honest limit).
#   Returns 0 on the expected outcome, 1 otherwise; echoes a PID-free summary.
# =============================================================================
_run_case() {
    _rc_label=$1; _rc_sup=$2; _rc_sig=$3; _rc_expect=$4; _rc_clear=${5:-0}
    # Per-case token: TWO cases started inside the same wall-clock second would
    # otherwise share a token (the suffix is the epoch second), and the positive
    # control below could then be satisfied by the PREVIOUS case's leftovers --
    # measured under dash as `nocontrol seen=1 kids=[]`. The sequence number makes
    # every case's token unique (section 11.4.50 determinism, section 11.4.273).
    _CASE_SEQ=$(( ${_CASE_SEQ:-0} + 1 ))
    _rc_tok="9987$$$(date +%s | tail -c 7)${_CASE_SEQ}"
    _rc_state="$WORK/state_$_rc_label"
    _rc_sess="$WORK/sess_$_rc_label"
    _rc_log="$WORK/$_rc_label.log"
    mkdir -p "$_rc_state" "$_rc_sess"
    if [ "$_rc_clear" = "1" ]; then
        MT_RULER_STATE_DIR="$_rc_state" MT_SESSIONS_DIR="$_rc_sess" \
            env --default-signal=INT,TERM,HUP sh "$_rc_sup" watch --interval "$_rc_tok" >"$_rc_log" 2>&1 &
    else
        MT_RULER_STATE_DIR="$_rc_state" MT_SESSIONS_DIR="$_rc_sess" \
            sh "$_rc_sup" watch --interval "$_rc_tok" >"$_rc_log" 2>&1 &
    fi
    _rc_pid=$!
    _record_pid "$_rc_pid"

    # positive control: wait (bounded) until the daemon's sleep child exists
    _rc_seen=0; _rc_i=0
    while [ "$_rc_i" -lt 20 ]; do
        if [ "$(_count_tok "$_rc_tok")" -ge 2 ]; then _rc_seen=1; break; fi
        sleep 0.5 2>/dev/null || sleep 1
        _rc_i=$((_rc_i+1))
    done
    _rc_kids=$(_sleep_kids "$_rc_pid" "$_rc_tok" | tr '\n' ' ')
    if [ "$_rc_seen" != "1" ] || [ -z "$_rc_kids" ]; then
        printf 'nocontrol seen=%s kids=[%s] log=%s\n' "$_rc_seen" "$_rc_kids" "$_rc_log"
        _kill_ours TERM "$_rc_pid"; sleep 1 2>/dev/null || true; _kill_ours KILL "$_rc_pid"
        for _p in $(_tok_pids "$_rc_tok"); do _alive "$_p" && kill -KILL "$_p" 2>/dev/null; done
        return 1
    fi
    _rc_before=$(_count_tok "$_rc_tok")

    kill "-$_rc_sig" "$_rc_pid" 2>/dev/null || true
    # bounded wait for the daemon to be gone (it traps the signal and exits)
    _rc_i=0
    while [ "$_rc_i" -lt 20 ]; do
        _alive "$_rc_pid" || break
        sleep 0.5 2>/dev/null || sleep 1
        _rc_i=$((_rc_i+1))
    done
    _rc_daemon_alive=no; _alive "$_rc_pid" && _rc_daemon_alive=yes
    # The trap kills the sleep child and exits immediately, so the child can
    # still be terminating when the daemon is already gone. Give the recorded
    # children a SHORT BOUNDED window to disappear before a survivor is called
    # an orphan (condition-based waiting; a fixed sleep would be a race, section
    # 11.4.6). The window is far shorter than any real interval, so a genuine
    # orphan (a mutant, or the pre-fix artifact) still fails it.
    _rc_wait=0
    while [ "$_rc_wait" -lt 25 ]; do
        _rc_any=""
        for _k in $_rc_kids; do _alive "$_k" && _rc_any=1; done
        [ -z "$_rc_any" ] && break
        sleep 0.1 2>/dev/null || sleep 1
        _rc_wait=$(( _rc_wait + 1 ))
    done
    _rc_left=""
    for _k in $_rc_kids; do _alive "$_k" && _rc_left="$_rc_left $_k"; done
    _rc_after=$(_count_tok "$_rc_tok")
    _rc_reparented=""
    for _k in $_rc_left; do
        _pp=$(_ppid "$_k")
        if [ -n "$_pp" ] && [ "$_pp" != "$_rc_pid" ]; then _rc_reparented="$_rc_reparented $$_k(ppid=$_pp)"; fi
    done

    # We own every token process of this run: stop the survivors, then assert
    # the census really drains (a blind census would also read 0 here, which is
    # why the positive control above is mandatory).
    for _p in $(_tok_pids "$_rc_tok"); do _alive "$_p" && kill -TERM "$_p" 2>/dev/null; done
    sleep 1 2>/dev/null || true
    for _p in $(_tok_pids "$_rc_tok"); do _alive "$_p" && kill -KILL "$_p" 2>/dev/null; done

    printf 'daemon_alive=%s kids_left=[%s] token_before=%s token_after=%s reparented=[%s] log=%s\n' \
        "$_rc_daemon_alive" "$_rc_left" "$_rc_before" "$_rc_after" "$_rc_reparented" "$_rc_log"

    [ "$_rc_daemon_alive" = "no" ] || return 1
    case "$_rc_expect" in
        orphan) [ -n "$_rc_left" ] ;;   # the defect: a child survives the daemon
        clean)  [ -z "$_rc_left" ] ;;   # the fix: no child survives
        *) return 1 ;;
    esac
}

# =============================================================================
# RED — the pre-fix artifact. The daemon must die (the old shell had no trap,
# so the default SIGTERM action terminates it) and its `sleep` child must
# SURVIVE, reparented away from the daemon: the recorded signature
# "orphan sleep <token> with a new ppid after the daemon died".
# =============================================================================
if [ "$PREFIX_OK" = "1" ]; then
    case " $PHASES " in
    *" 1 "*)
        _red_out=$(_run_case red_term "$PREFIX_SUP" TERM orphan)
        _red_rc=$?
        printf '%s\n' "$_red_out" > "$EV/red_term.txt"
        if [ "$_red_rc" = "0" ]; then
            pass "RED: the pre-fix supervisor at $RED_PIN dies on SIGTERM and leaves its 'sleep' child alive, reparented (the defect reproduces on the real pre-fix artifact)" "$EV/red_term.txt"
        else
            fail "RED: expected the pre-fix artifact to orphan its sleep child on SIGTERM; got: $_red_out" "$EV/red_term.txt"
        fi
        ;;
    esac
fi

# =============================================================================
# GREEN — the current artifact, three signals, three runs.
# =============================================================================
case " $PHASES " in
*" 0 "*)
    _iter=1
    while [ "$_iter" -le 3 ]; do
        for _sig in TERM INT HUP; do
            _clear=0
            [ "$_sig" = "INT" ] && _clear=$CLEAR_INT
            if [ "$_sig" = "INT" ] && [ "$CLEAR_INT" != "1" ]; then
                skip "GREEN(SIGINT, iteration $_iter): the trap cannot be exercised because 'env --default-signal' is unavailable, so the background job's inherited SIG_IGN for SIGINT cannot be cleared" "env_default_signal_absent" "$SUP"
                echo "SIGINT=not_exercisable" >> "$NORMALIZED"
                continue
            fi
            _g_out=$(_run_case "green_${_sig}_i${_iter}" "$SUP" "$_sig" clean "$_clear")
            _g_rc=$?
            printf '%s\n' "$_g_out" > "$EV/green_${_sig}_i${_iter}.txt"
            if [ "$_g_rc" = "0" ]; then
                pass "GREEN(SIG$_sig, iteration $_iter): the daemon stops its own sleep child on SIG$_sig -- no token process survives it ($_g_out)" "$EV/green_${_sig}_i${_iter}.txt"
                echo "SIG$_sig=clean" >> "$NORMALIZED"
            else
                fail "GREEN(SIG$_sig, iteration $_iter): a token process survived SIG$_sig, or the census was blind; got: $_g_out" "$EV/green_${_sig}_i${_iter}.txt"
                echo "SIG$_sig=ORPHAN_OR_BLIND" >> "$NORMALIZED"
            fi
        done
        _iter=$((_iter+1))
    done

    # The launch-mode limit, recorded as MEASURED evidence rather than
    # asserted (section 11.4.6 / 11.4.201): a daemon started as a background
    # job of a non-interactive shell inherits SIGINT ignored, so its INT trap
    # cannot fire in that mode. Reading the child's own SigIgn mask proves the
    # claim on THIS host instead of quoting POSIX.
    _note_tok="9989$$$(date +%s | tail -c 7)"
    MT_RULER_STATE_DIR="$WORK/state_note" MT_SESSIONS_DIR="$WORK/sess_note" \
        sh "$SUP" watch --interval "$_note_tok" >"$WORK/note.log" 2>&1 &
    _note_pid=$!
    _record_pid "$_note_pid"
    sleep 1 2>/dev/null || true
    _note_sigign=$(grep -m1 '^SigIgn:' /proc/"$_note_pid"/status 2>/dev/null | awk '{print $2}')
    _note_alive_before=no; _alive "$_note_pid" && _note_alive_before=yes
    kill -INT "$_note_pid" 2>/dev/null || true
    sleep 1 2>/dev/null || true
    _note_alive_after_int=no; _alive "$_note_pid" && _note_alive_after_int=yes
    _kill_ours TERM "$_note_pid"
    sleep 1 2>/dev/null || true
    _kill_ours KILL "$_note_pid"
    printf 'launch_mode: SigIgn=%s alive_before_int=%s alive_after_int=%s\n' \
        "${_note_sigign:-?}" "$_note_alive_before" "$_note_alive_after_int" > "$EV/launch_mode_int.txt"
    # Reported as a MEASURED fact either way, never as a pass/fail on a decoded
    # mask (decoding a 64-bit SigIgn hex in POSIX sh is itself a false-null
    # trap): the observation is behavioural -- did a plain background-job
    # daemon survive SIGINT? If it did, the INT trap is inert in the bootstrap
    # launch mode (POSIX: signals ignored on entry to a non-interactive shell
    # cannot be trapped) and the SIGINT case above exercised the trap under
    # --default-signal instead. If it did not, the trap is reachable there too.
    if [ "$_note_alive_before" != "yes" ]; then
        skip "launch-mode note: the plain background daemon did not stay up long enough to be signalled, so the launch mode could not be measured" "daemon_not_up" "$EV/launch_mode_int.txt"
    elif [ "$_note_alive_after_int" = "yes" ]; then
        pass "launch-mode note (measured): a plain background-job daemon (SigIgn=${_note_sigign:-?}) survives SIGINT -- its INT trap is inert in the bootstrap launch mode, which is shell semantics, not a cmd_watch defect (the trap itself is proven above under --default-signal)" "$EV/launch_mode_int.txt"
    else
        pass "launch-mode note (measured): a plain background-job daemon (SigIgn=${_note_sigign:-?}) exits on SIGINT, so the INT trap is reachable in the bootstrap launch mode too" "$EV/launch_mode_int.txt"
    fi

    # --once must not leave a sleep child behind either (the loop returns
    # before it sleeps, so a regression that started the sleep first would
    # surface here).
    _once_tok="9988$$$(date +%s | tail -c 7)"
    MT_RULER_STATE_DIR="$WORK/state_once" MT_SESSIONS_DIR="$WORK/sess_once" \
        sh "$SUP" watch --once --interval "$_once_tok" >"$WORK/once.log" 2>&1
    _once_rc=$?
    _once_left=$(_count_tok "$_once_tok")
    if [ "$_once_rc" = "0" ] && [ "${_once_left:-1}" -eq 0 ]; then
        pass "GREEN(--once): a one-shot watch exits 0 and leaves no process carrying its interval token (left=$_once_left)" "$WORK/once.log"
        echo "once=clean" >> "$EV/once.txt"
    else
        fail "GREEN(--once): rc=$_once_rc, token processes left=${_once_left:-?}" "$WORK/once.log"
        echo "once=LEAKED_OR_FAILED" >> "$EV/once.txt"
    fi

    # determinism (section 11.4.50): the 3 iterations x 3 signals must agree
    # byte for byte (the --once case is compared separately so its single line
    # can never skew this count).
    _uniq=$(sort -u "$NORMALIZED" | wc -l)
    _total=$(wc -l < "$NORMALIZED")
    if [ "$_uniq" -eq 3 ] && [ "$_total" -eq 9 ]; then
        pass "determinism: 3 iterations x 3 signals produced identical results ($_total token lines, $_uniq distinct: SIGTERM/SIGINT/SIGHUP all clean)" "$NORMALIZED"
    else
        fail "determinism: expected 9 matching result lines over 3 distinct signals, got $_total lines / $_uniq distinct" "$NORMALIZED"
    fi
    ;; 
esac

# =============================================================================
# MUTANT PHASE (CON-138) -- each signal's `trap` line deleted in turn.
#   The paired mutation for a trap is "delete THAT trap": the daemon then dies
#   on that signal and its `sleep` child survives, which is the CON-128 defect.
#   The guard must therefore observe an ORPHAN for every removed trap; a mutant
#   that stays clean means the GREEN case for that signal passes without the
#   trap it is supposed to defend (decoration, section 11.4.201(1)).
#   Every mutation is first proved real: exactly ONE line removed and the copy
#   still parses. A mutation that did not apply FAILs -- it is never reported as
#   a killed mutant (section 11.4.115(F)).
# =============================================================================
if [ "${MUT_PHASE:-1}" != "1" ]; then
    skip "mutant phase: MUT_PHASE=0 requested, so no per-signal trap mutant was run (diagnostics only -- never a PASS)" "mut_phase_disabled" "$SUP"
else
    _sup_src_lines=$(wc -l < "$SUP")
    for _mu in TERM:143:0 INT:130:$CLEAR_INT HUP:129:0; do
        _mu_sig=${_mu%%:*}; _mu_rest=${_mu#*:}; _mu_rc=${_mu_rest%%:*}; _mu_clear=${_mu_rest##*:}
        if [ "$_mu_sig" = "INT" ] && [ "$CLEAR_INT" != "1" ]; then
            skip "mutant SIGINT (INT trap deleted): the mutant's trap cannot be exercised because 'env --default-signal' is unavailable" "env_default_signal_absent" "$SUP"
            continue
        fi
        _mu_dir="$WORK/mut_${_mu_sig}"
        mkdir -p "$_mu_dir"
        _mu_sup="$_mu_dir/multitrack_supervisor.sh"
        grep -vF "trap '_sup_watch_stop ${_mu_rc}' ${_mu_sig}" "$SUP" > "$_mu_sup"
        _mu_removed=$(( _sup_src_lines - $(wc -l < "$_mu_sup") ))
        if [ "$_mu_removed" -ne 1 ]; then
            fail "mutant SIG$_mu_sig: deleting the '$_mu_sig' trap removed $_mu_removed lines, expected exactly 1 -- the mutation did not apply, so nothing about the guard was proved" "$_mu_sup"
            continue
        fi
        if ! sh -n "$_mu_sup" 2>/dev/null; then
            fail "mutant SIG$_mu_sig: the mutated copy fails sh -n, so this mutant proves nothing" "$_mu_sup"
            continue
        fi
        _mu_out=$(_run_case "mut_${_mu_sig}" "$_mu_sup" "$_mu_sig" orphan "$_mu_clear")
        _mu_rc_got=$?
        printf '%s\n' "$_mu_out" > "$EV/mutant_${_mu_sig}.txt"
        if [ "$_mu_rc_got" = "0" ]; then
            pass "mutant SIG$_mu_sig: with ONLY the '$_mu_sig' trap deleted the daemon dies and leaves its sleep child alive (reparented), so the GREEN SIG$_mu_sig case cannot pass without that trap (the mutant is killed) -- $_mu_out" "$EV/mutant_${_mu_sig}.txt"
        else
            fail "mutant SIG$_mu_sig: deleting the '$_mu_sig' trap did NOT orphan the sleep child, so the GREEN SIG$_mu_sig case does not depend on the trap -- the mutant survives and the guard is decoration. got: $_mu_out" "$EV/mutant_${_mu_sig}.txt"
        fi
    done
fi

printf '\n=== %s: pass=%s fail=%s skip=%s (RED_MODE=%s) ===\n' \
    "$(basename "$0")" "$PASS" "$FAIL" "$SKIP" "$RED_MODE" | tee -a "$RESULTS"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
