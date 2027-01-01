#!/usr/bin/env bash
# scripts/lib/test_tmp_run_dir.sh — tests of scripts/lib/tmp_run_dir.sh (real invocation, no doubles).
# TMP_RUN_DIR_LIB_UNDER_TEST=<lib> runs the behaviour suites against another copy of the library (RED proofs);
# TMP_RUN_DIR_TEST_ONLY=basic,F1,N,S,mut,mutS runs a subset; TMP_RUN_DIR_S_GROUPS="S3 S5" restricts the S suite to those groups.
# Every case runs a real child bash that sources the helper, under a sandbox TMPDIR created
# here with mktemp -d and removed with a guarded safe_rm_rf at the end.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=safe_rm.sh
. "$HERE/safe_rm.sh"
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); echo "PASS $1"; }
no() { FAIL=$((FAIL+1)); echo "FAIL $1"; }
SB="$(mktemp -d)"; : "${SB:?}"
trap 'safe_rm_rf "${SB:?}" >/dev/null 2>&1' EXIT
# TMP_RUN_DIR_TEST_ONLY=basic,F1,N,S,mut,mutS  runs only those parts (default: all). Used for fast RED/GREEN loops.
ONLY="${TMP_RUN_DIR_TEST_ONLY:-}"
want() { [ -z "$ONLY" ] && return 0; case ",$ONLY," in *",$1,"*) return 0;; esac; return 1; }
left() { find "$1" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l; }
fresh() { local d; d="$(mktemp -d "$SB/case.XXXXXX")"; printf '%s\n' "$d"; }

if want basic; then
# 1. normal exit, nested mktemp in $(...) subshells: nothing left
d="$(fresh)"
TMPDIR="$d" bash -c '. "'"$HERE"'/tmp_run_dir.sh"; tmp_run_dir_init t; a="$(mktemp -d)"; b="$(mktemp -d)"; : > "$a/f"; [ "$TMPDIR" = "$TMP_RUN_DIR" ] || exit 9'
rc=$?
[ "$rc" -eq 0 ] && [ "$(left "$d")" -eq 0 ] && ok "normal exit leaves 0 (rc=$rc)" || no "normal exit left $(left "$d") rc=$rc"

# 2. SIGTERM while running: removed, exit 143
d="$(fresh)"
TMPDIR="$d" bash -c '. "'"$HERE"'/tmp_run_dir.sh"; tmp_run_dir_init t; mktemp -d >/dev/null; : > "$TMP_RUN_DIR/ready"; sleep 30 & wait' &
p=$!
for _ in $(seq 1 50); do [ -e "$(find "$d" -name ready 2>/dev/null | head -1)" ] && break; sleep 0.1; done
[ -n "$(find "$d" -name ready 2>/dev/null | head -1)" ] && ok "control needle: run dir populated before the signal" || no "control needle: never populated"
kill -TERM "$p"; wait "$p"; rc=$?
[ "$rc" -eq 143 ] && [ "$(left "$d")" -eq 0 ] && ok "SIGTERM removes run dir (rc=$rc)" || no "SIGTERM left $(left "$d") rc=$rc"

# 3. SIGINT and SIGHUP likewise
for sg in INT HUP; do
  d="$(fresh)"
  # a background job of a non-interactive bash starts with SIGINT ignored (cannot be trapped): reset it first
  TMPDIR="$d" python3 -I -c 'import signal,os,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp("bash", ["bash","-c",sys.argv[1]])' '. "'"$HERE"'/tmp_run_dir.sh"; tmp_run_dir_init t; mktemp -d >/dev/null; : > "$TMP_RUN_DIR/ready"; while :; do sleep 0.1; done' &
  p=$!
  for _ in $(seq 1 50); do [ -n "$(find "$d" -name ready 2>/dev/null | head -1)" ] && break; sleep 0.1; done
  kill -"$sg" "$p"; { wait "$p"; rc=$?; } 2>/dev/null
  [ "$(left "$d")" -eq 0 ] && ok "SIG$sg removes run dir (rc=$rc)" || no "SIG$sg left $(left "$d") rc=$rc"
done

# 4. SIGKILL cannot be trapped: exactly ONE dir survives (not one per mktemp) — documented limit
d="$(fresh)"
TMPDIR="$d" bash -c '. "'"$HERE"'/tmp_run_dir.sh"; tmp_run_dir_init t; for i in 1 2 3 4 5; do mktemp -d >/dev/null; done; : > "$TMP_RUN_DIR/ready"; while :; do sleep 0.1; done' &
p=$!
for _ in $(seq 1 50); do [ -n "$(find "$d" -name ready 2>/dev/null | head -1)" ] && break; sleep 0.1; done
kill -KILL "$p"; wait "$p" 2>/dev/null
[ "$(left "$d")" -eq 1 ] && ok "SIGKILL leaves exactly 1 dir for 5 mktemps" || no "SIGKILL left $(left "$d") (want 1)"

# 5. TMPDIR restored after cleanup, and idempotent init
d="$(fresh)"
out="$(TMPDIR="$d" bash -c '. "'"$HERE"'/tmp_run_dir.sh"; tmp_run_dir_init t; first="$TMP_RUN_DIR"; tmp_run_dir_init t; [ "$first" = "$TMP_RUN_DIR" ] || echo reinit; tmp_run_dir_cleanup; echo "TMPDIR=$TMPDIR"')"
[ "$out" = "TMPDIR=$d" ] && ok "TMPDIR restored, init idempotent" || no "restore/idempotent: [$out]"

# 6. control needle (known leaker): the same body WITHOUT the helper leaves its dirs
d="$(fresh)"
TMPDIR="$d" bash -c 'mktemp -d >/dev/null; mktemp -d >/dev/null'
[ "$(left "$d")" -eq 2 ] && ok "control needle: bare mktemp leaves 2" || no "control needle failed ($(left "$d"))"

fi
# 7. F1 (review of TMP-LEAK-07): the signal handler must CLEAN UP and then RE-RAISE the signal, never
#    swallow it with `exit 128+N`. A swallowed SIGINT makes a parent's Ctrl-C a no-op: bash decides
#    "my child exited normally, so it handled the interrupt" and keeps looping. We prove, with a real
#    child driven through python (so the SIGINT disposition is default and the genuine wait status is
#    visible as a NEGATIVE returncode = death by signal), that the process dies BY the signal, the
#    caller observes 130/143/129 and a bash parent loop stops on Ctrl-C, AND the run dir is removed.
SIGPY='
import os, signal, subprocess, sys, time
mode, signame, d, mark, target, lib = sys.argv[1:7]
sig = getattr(signal, "SIG" + signame)
child = ("if [ -e \"$MARK/started\" ]; then : > \"$MARK/ran_second\"; exit 0; fi; : > \"$MARK/started\"; "
         ". \"$LIB\"; tmp_run_dir_init t; mktemp -d >/dev/null; echo $$ > \"$MARK/cpid\"; "
         ": > \"$TMP_RUN_DIR/ready\"; while :; do sleep 0.1; done")
if mode == "direct":
    argv = ["bash", "-c", child]
else:
    pre = "trap : INT; " if os.environ.get("PARENT_TRAP") else ""
    argv = ["bash", "-c", pre + "for i in 1 2; do bash -c \"$CHILD\"; echo \"rc$i=$?\" >> \"$MARK/log\"; done; : > \"$MARK/parent_continued\""]
env = dict(os.environ, TMPDIR=d, MARK=mark, LIB=lib, CHILD=child)
p = subprocess.Popen(argv, env=env, start_new_session=True)
def ready():
    return any("ready" in fs for _, _, fs in os.walk(d))
end = time.time() + 20
while time.time() < end and p.poll() is None and not ready():
    time.sleep(0.02)
if not ready():
    print("rc=NOREADY second=0"); assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL); sys.exit(0)
if target == "group":            # what a terminal does on Ctrl-C: the whole foreground group
    assert p.pid > 1; os.killpg(p.pid, sig)
else:                            # only the child
    cpid = int(open(mark + "/cpid").read()); assert cpid > 1; os.kill(cpid, sig)
try:
    rc = p.wait(timeout=15)
except subprocess.TimeoutExpired:
    assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL); rc = "TIMEOUT"
print("rc=%s second=%d" % (rc, os.path.exists(mark + "/ran_second")))
'
# sigcase <lib> <mode> <sig> <target> [PARENT_TRAP]  -> sets SC_RC SC_SECOND SC_LEFT SC_LOG
sigcase() {
  local lib="$1" mode="$2" sg="$3" tg="$4" pt="${5:-}" d m out
  d="$(fresh)"; m="$(fresh)"
  out="$(TMPDIR="$d" PARENT_TRAP="$pt" python3 -I -c "$SIGPY" "$mode" "$sg" "$d" "$m" "$tg" "$lib" 2>/dev/null)"
  SC_RC="${out#rc=}"; SC_RC="${SC_RC%% *}"; SC_SECOND="${out##*second=}"
  SC_LEFT="$(left "$d")"; SC_LOG="$(cat "$m/log" 2>/dev/null | tr '\n' ' ')"
  safe_rm_rf "${m:?}" >/dev/null 2>&1; safe_rm_rf "${d:?}" >/dev/null 2>&1
}
# sig_suite <lib> <label-prefix>: runs the F1 assertions against <lib>; returns the number of FAILed assertions
sig_suite() {
  local lib="$1" pre="$2" bad=0 sg want
  chk() { if [ "$1" = 0 ]; then [ "$QUIET" = 1 ] || ok "$pre $2"; else [ "$QUIET" = 1 ] || no "$pre $2"; bad=$((bad+1)); fi; }
  for pair in INT:-2:130 TERM:-15:143 HUP:-1:129; do
    sg="${pair%%:*}"; want="${pair#*:}"; want="${want%%:*}"
    sigcase "$lib" direct "$sg" child
    [ "$SC_RC" = "$want" ] && [ "$SC_LEFT" -eq 0 ]; chk $? "SIG$sg: dies BY the signal (returncode $SC_RC, want $want) and leaves $SC_LEFT run dirs"
  done
  # Ctrl-C on a foreground group with a bash parent loop: the parent must STOP (second iteration never runs)
  sigcase "$lib" loop INT group
  [ "$SC_RC" = "-2" ] && [ "$SC_SECOND" = 0 ] && [ "$SC_LEFT" -eq 0 ]; chk $? "Ctrl-C (group SIGINT) stops the parent loop (parent rc $SC_RC, second-iteration ran=$SC_SECOND, left=$SC_LEFT)"
  # NB: a SIGINT sent to the child ONLY does not stop a bash parent loop (bash self-terminates only when it also
  # received SIGINT, which a terminal guarantees by signalling the whole group) - hence the group case above.
  # a caller that handles INT itself observes the conventional status 130; TERM/HUP observed as 143/129 by a continuing parent
  sigcase "$lib" loop INT child 1
  [ "$SC_LOG" = "rc1=130 rc2=0 " ] && [ "$SC_LEFT" -eq 0 ]; chk $? "caller observes 130 for INT [$SC_LOG] left=$SC_LEFT"
  sigcase "$lib" loop TERM child
  [ "$SC_LOG" = "rc1=143 rc2=0 " ] && [ "$SC_LEFT" -eq 0 ]; chk $? "caller observes 143 for TERM [$SC_LOG] left=$SC_LEFT"
  sigcase "$lib" loop HUP child
  [ "$SC_LOG" = "rc1=129 rc2=0 " ] && [ "$SC_LEFT" -eq 0 ]; chk $? "caller observes 129 for HUP [$SC_LOG] left=$SC_LEFT"
  return "$bad"
}
LIBUT="${TMP_RUN_DIR_LIB_UNDER_TEST:-$HERE/tmp_run_dir.sh}"
if want F1; then
QUIET=0; sig_suite "$LIBUT" "F1"; F1_BAD=$?
[ "$F1_BAD" -eq 0 ] || echo "  (F1: $F1_BAD assertion(s) failed against $LIBUT)"
fi

# 7b. N1 / N2 (independent review round 2, 2026-12-03).
#   N1: the re-raise used `kill -s SIG $$`. In a subshell `$$` is the PARENT shell's pid, so a signal aimed at a
#       subshell that had called tmp_run_dir_init killed the PARENT and left the real child alive. We run init in a
#       `( ... )` subshell under a bash parent, signal the SUBSHELL and require: the subshell dies BY the signal
#       (parent sees 128+N), the parent SURVIVES and continues, the subshell pid is really gone, run dir removed.
#   N2: the handler used `trap - EXIT`, silently discarding the caller's EXIT trap on the signal path. We require
#       a caller trap (installed before OR after init) to fire on INT/TERM/HUP and on a normal exit, and the
#       process to still die BY the signal afterwards.
NPY='
import os, signal, subprocess, sys, time
variant, signame, d, mark, lib = sys.argv[1:6]
sig = getattr(signal, "SIG" + signame)
loop = "while :; do sleep 0.1; done"
body = {
  "pre":  "trap \": > \\\"$MARK/caller_trap\\\"\" EXIT; . \"$LIB\"; tmp_run_dir_init t; mktemp -d >/dev/null; echo $BASHPID > \"$MARK/cpid\"; : > \"$TMP_RUN_DIR/ready\"; " + loop,
  "post": ". \"$LIB\"; tmp_run_dir_init t; trap \": > \\\"$MARK/caller_trap\\\"; tmp_run_dir_cleanup\" EXIT; mktemp -d >/dev/null; echo $BASHPID > \"$MARK/cpid\"; : > \"$TMP_RUN_DIR/ready\"; " + loop,
  "sub":  "( . \"$LIB\"; tmp_run_dir_init t; mktemp -d >/dev/null; echo $BASHPID > \"$MARK/cpid\"; : > \"$TMP_RUN_DIR/ready\"; " + loop + " ); echo \"sub=$?\" > \"$MARK/log\"; : > \"$MARK/parent_continued\"",
  "pipe": "{ . \"$LIB\"; tmp_run_dir_init t; mktemp -d >/dev/null; echo $BASHPID > \"$MARK/cpid\"; : > \"$TMP_RUN_DIR/ready\"; " + loop + "; } | cat; echo \"sub=${PIPESTATUS[0]}\" > \"$MARK/log\"; : > \"$MARK/parent_continued\"",
}[variant]
env = dict(os.environ, TMPDIR=d, MARK=mark, LIB=lib)
p = subprocess.Popen(["bash", "-c", body], env=env, start_new_session=True)
def ready():
    return any("ready" in fs for _, _, fs in os.walk(d))
end = time.time() + 20
while time.time() < end and p.poll() is None and not ready():
    time.sleep(0.02)
if not ready():
    print("rc=NOREADY"); assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL); sys.exit(0)
time.sleep(0.2)
cpid = int(open(mark + "/cpid").read()); assert cpid > 1
os.kill(cpid, sig)
try:
    rc = p.wait(timeout=8)
except subprocess.TimeoutExpired:
    rc = "ALIVE"          # the outer shell did not finish: the signal never reached the child, or hit the wrong process
time.sleep(0.3)
try:
    os.kill(cpid, 0); cpid_alive = 1
except ProcessLookupError:
    cpid_alive = 0
except PermissionError:
    cpid_alive = 1
if p.poll() is None or cpid_alive:
    assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL)   # never leave the loop behind
print("rc=%s caller_trap=%d cpid_alive=%d parent_continued=%d" % (rc, os.path.exists(mark + "/caller_trap"), cpid_alive, os.path.exists(mark + "/parent_continued")))
'
# ncase <lib> <variant> <sig> -> NC_RC NC_TRAP NC_ALIVE NC_PARENT NC_LOG NC_LEFT
ncase() {
  local lib="$1" variant="$2" sg="$3" d m out
  d="$(fresh)"; m="$(fresh)"
  out="$(TMPDIR="$d" python3 -I -c "$NPY" "$variant" "$sg" "$d" "$m" "$lib" 2>/dev/null)"
  NC_RC="${out#rc=}"; NC_RC="${NC_RC%% *}"
  NC_TRAP="${out##*caller_trap=}"; NC_TRAP="${NC_TRAP%% *}"
  NC_ALIVE="${out##*cpid_alive=}"; NC_ALIVE="${NC_ALIVE%% *}"
  NC_PARENT="${out##*parent_continued=}"
  NC_LOG="$(cat "$m/log" 2>/dev/null | tr '\n' ' ')"
  NC_LEFT="$(left "$d")"
  safe_rm_rf "${m:?}" >/dev/null 2>&1; safe_rm_rf "${d:?}" >/dev/null 2>&1
}
# n_suite <lib> <label-prefix>: N1 + N2 assertions against <lib>; returns the number of FAILed assertions
n_suite() {
  local lib="$1" pre="$2" bad=0 sg num v
  nchk() { if [ "$1" = 0 ]; then [ "$QUIET" = 1 ] || ok "$pre $2"; else [ "$QUIET" = 1 ] || no "$pre $2"; bad=$((bad+1)); fi; }
  for pair in TERM:143 HUP:129; do
    sg="${pair%%:*}"; num="${pair#*:}"
    for v in sub pipe; do
      ncase "$lib" "$v" "$sg"
      [ "$NC_LOG" = "sub=$num " ] && [ "$NC_PARENT" = 1 ] && [ "$NC_ALIVE" = 0 ] && [ "$NC_LEFT" -eq 0 ]
      nchk $? "N1 $v: SIG$sg to the $v kills the CHILD (parent sees [$NC_LOG] want [sub=$num ]), parent continued=$NC_PARENT, child alive=$NC_ALIVE, left=$NC_LEFT"
    done
  done
  for sg in INT TERM HUP; do
    for v in pre post; do
      ncase "$lib" "$v" "$sg"
      [ "$NC_TRAP" = 1 ] && [ "$NC_LEFT" -eq 0 ] && [ "$NC_ALIVE" = 0 ]
      nchk $? "N2 $v: caller EXIT trap fires on SIG$sg (marker=$NC_TRAP, run dirs left=$NC_LEFT, child alive=$NC_ALIVE, rc=$NC_RC)"
    done
  done
  # the caller trap must not stop the process dying BY the signal (rc is the negative signal number under python)
  ncase "$lib" pre TERM; [ "$NC_RC" = "-15" ]; nchk $? "N2 pre: still dies BY SIGTERM after running the caller trap (rc=$NC_RC want -15)"
  ncase "$lib" post HUP; [ "$NC_RC" = "-1" ]; nchk $? "N2 post: still dies BY SIGHUP after running the caller trap (rc=$NC_RC want -1)"
  return "$bad"
}
if want N; then
QUIET=0; n_suite "$LIBUT" "N"; N_BAD=$?
[ "$N_BAD" -eq 0 ] || echo "  (N1/N2: $N_BAD assertion(s) failed against $LIBUT)"
# N2 on the NORMAL exit path: a pre-installed caller EXIT trap must still fire (chained, not replaced)
d="$(fresh)"; m="$(fresh)"
TMPDIR="$d" MARK="$m" LIB="$LIBUT" bash -c 'trap ": > \"$MARK/caller_trap\"" EXIT; . "$LIB"; tmp_run_dir_init t; mktemp -d >/dev/null; exit 7'; rc=$?
[ "$rc" -eq 7 ] && [ -e "$m/caller_trap" ] && [ "$(left "$d")" -eq 0 ] && ok "N2 normal exit: pre-installed caller trap chained, exit status 7 preserved, 0 left" || no "N2 normal exit: rc=$rc trap=$([ -e "$m/caller_trap" ] && echo 1 || echo 0) left=$(left "$d")"
safe_rm_rf "${m:?}" >/dev/null 2>&1; safe_rm_rf "${d:?}" >/dev/null 2>&1
fi

# 7c. ROUND 4 (structural, §11.4.276(E)(3)): S-1..S-7 + RM-D. The class behind rounds 1-3 was "the library assumes bash
#     (not POSIX mode), no `set -e`, top-level init, absolute TMPDIR". Every group below drives a REAL child bash
#     through the real library and asserts BEHAVIOUR (never text). Signals are injected deterministically by the
#     child itself (kill -TERM $BASHPID, or from inside a `safe_rm_rf` seam), so no case depends on timing.
#   S1 subshell init must not run the parent's display-inherited EXIT trap; foreign instances never touch the owner's dir
#   S2 `set -e` callers still get their chained EXIT trap (normal exit, signal, errexit trip)
#   S3 a signal DURING cleanup (normal-exit path, second signal on the signal path, failed first removal) leaks nothing,
#      runs the caller's trap exactly once; a real `rm -rf` interrupted by a group signal leaks nothing; an unremovable
#      run dir is announced on stderr
#   S4 POSIX-mode bash: no `-` executed as a command, exit status preserved, caller trap chained
#   S5 non-bash shells refuse loudly; no-$BASHPID still dies BY the signal; a failed re-raise is announced
#   S6 relative TMPDIR: made absolute, cleaned, original restored; a bad one fails loudly
#   S7 double source keeps the first run dir and the chained caller trap
#   RMD a caller trap that itself calls `exit 3` still ends the process BY the signal
SH_OPTS=""
sh_run() { # <body>  -> SC_RC SC_OUT SC_ERR SC_LEFT (entries left in the sandbox TMPDIR) SC_D SC_M
  SC_D="$(fresh)"; SC_M="$(fresh)"
  # shellcheck disable=SC2086
  SC_OUT="$(TMPDIR="$SC_D" MARK="$SC_M" LIB="$SLIB" bash $SH_OPTS -c "$1" 2>"$SC_M/stderr")"; SC_RC=$?
  SC_ERR="$(cat "$SC_M/stderr")"; SC_LEFT="$(left "$SC_D")"
}
sh_py() { # <body> -> like sh_run but SC_RC is the python returncode: NEGATIVE = died BY that signal
  SC_D="$(fresh)"; SC_M="$(fresh)"
  SC_RC="$(TMPDIR="$SC_D" MARK="$SC_M" LIB="$SLIB" python3 -I -c 'import os,subprocess,sys
p = subprocess.run(["bash", "-c", sys.argv[1]], stderr=open(os.environ["MARK"] + "/stderr", "w"))
print(p.returncode)' "$1")"
  SC_OUT=""; SC_ERR="$(cat "$SC_M/stderr")"; SC_LEFT="$(left "$SC_D")"
}
mk() { cat "$SC_M/$1" 2>/dev/null; }
has() { [ -e "$SC_M/$1" ]; }
cnt() { local n; n="$({ wc -l < "$SC_M/$1"; } 2>/dev/null)"; printf '%s' "${n:-0}"; }

# real `rm -rf` interrupted by a GROUP signal (the 6/6 leak of review round 3 was this shape): 30000 files in the run
# dir, the child exits (cleanup starts), the harness sees the first unlink (dir mtime moves) and signals the whole group.
SIGRM='
import os, signal, subprocess, sys, time
d, m, lib = sys.argv[1:4]
body = (". \"$LIB\"; tmp_run_dir_init s; mkdir \"$TMP_RUN_DIR/big\"; i=0; "
        "while [ $i -lt 30000 ]; do : > \"$TMP_RUN_DIR/big/f$i\"; i=$((i+1)); done; "
        "echo \"$TMP_RUN_DIR\" > \"$MARK/rd\"; : > \"$MARK/ready\"; "
        "while [ ! -e \"$MARK/go\" ]; do sleep 0.01; done; exit 0")
env = dict(os.environ, TMPDIR=d, MARK=m, LIB=lib)
p = subprocess.Popen(["bash", "-c", body], env=env, start_new_session=True, stderr=subprocess.DEVNULL)
end = time.time() + 60
while time.time() < end and p.poll() is None and not os.path.exists(m + "/ready"):
    time.sleep(0.02)
if not os.path.exists(m + "/ready"):
    assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL); print("inject=NOREADY rc=NA"); sys.exit(0)
big = open(m + "/rd").read().strip() + "/big"
m0 = os.stat(big).st_mtime_ns
open(m + "/go", "w").close()
inject = "MISS"
while time.time() < end and p.poll() is None:
    try:
        if os.stat(big).st_mtime_ns != m0:
            assert p.pid > 1; os.killpg(p.pid, signal.SIGTERM)
            try: n = len(os.listdir(big))
            except OSError: n = 0
            inject = "OK(partial=%d)" % n if n > 0 else "MISS"
            break
    except OSError:
        break
    time.sleep(0.001)
try:
    rc = p.wait(timeout=30)
except subprocess.TimeoutExpired:
    assert p.pid > 1; os.killpg(p.pid, signal.SIGKILL); rc = "TIMEOUT"
print("inject=%s rc=%s" % (inject, rc))
'

s_suite() { # <lib> <label-prefix> [groups...|all]: returns the number of FAILed assertions
  local lib="$1" pre="$2" groups="${3:-all}" bad=0 out inj
  SLIB="$lib"
  schk() { if [ "$1" = 0 ]; then [ "$QUIET" = 1 ] || ok "$pre $2"; else [ "$QUIET" = 1 ] || no "$pre $2"; bad=$((bad+1)); fi; }
  sg() { [ "$groups" = all ] && return 0; case " $groups " in *" $1 "*) return 0;; esac; return 1; }
  local B_PT='trap '"'"'echo $BASHPID >> "$MARK/ptrap"'"'"' EXIT; : > "$MARK/ptrap"; echo $BASHPID > "$MARK/pp"'
  local SEAM='eval "_real_$(declare -f safe_rm_rf)"'

  if sg S1; then
    # S-1: the parent's EXIT trap belongs to the parent. Run init in ( ) and in $( ): it must run once, in the parent only.
    sh_run "$B_PT"'; ( . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null ); wc -l < "$MARK/ptrap" > "$MARK/after"'
    [ "$(mk after)" = 0 ] && [ "$(mk ptrap | tr -d ' \n')" = "$(mk pp)" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S1 ( ): parent EXIT trap does not run in the subshell (lines after subshell=$(mk after) want 0; final [$(mk ptrap | tr '\n' ' ')] want only parent pid $(mk pp); left=$SC_LEFT)"
    sh_run "$B_PT"'; x="$( . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; echo hi )"; wc -l < "$MARK/ptrap" > "$MARK/after"'
    [ "$(mk after)" = 0 ] && [ "$(mk ptrap | tr -d ' \n')" = "$(mk pp)" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S1 \$( ): parent EXIT trap does not run in the command substitution (after=$(mk after) want 0; final [$(mk ptrap | tr '\n' ' ')]; left=$SC_LEFT)"
    sh_run "$B_PT"'; ( . "$LIB"; tmp_run_dir_init s; kill -TERM $BASHPID; sleep 5 ); echo "sub=$?" > "$MARK/log"; wc -l < "$MARK/ptrap" > "$MARK/after"'
    [ "$(mk log)" = "sub=143" ] && [ "$(mk after)" = 0 ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S1 SIGTERM to the subshell: dies BY it ($(mk log)), parent trap not run there (after=$(mk after) want 0), left=$SC_LEFT"
    sh_run '( trap '"'"': > "$MARK/own"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null )'
    has own && [ "$SC_LEFT" -eq 0 ]
    schk $? "S1 control: a trap the SUBSHELL itself installed before init IS chained (own=$(has own && echo yes || echo no), left=$SC_LEFT)"
    sh_run '. "$LIB"; tmp_run_dir_init s; R="$TMP_RUN_DIR"; ( _tmp_run_dir_exit ); [ -d "$R" ] && : > "$MARK/alive1"; ( _tmp_run_dir_on_signal TERM 15 ) 2>/dev/null; [ -d "$R" ] && : > "$MARK/alive2"'
    has alive1 && has alive2 && [ "$SC_LEFT" -eq 0 ]
    schk $? "S1 a FOREIGN shell instance running the EXIT handler / signal handler never removes the owner's run dir (alive1=$(has alive1 && echo y || echo n) alive2=$(has alive2 && echo y || echo n)), owner still cleans at exit (left=$SC_LEFT)"
  fi

  if sg S2; then
    sh_run 'set -e; trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; exit 7'
    [ "$SC_RC" -eq 7 ] && has caller && [ "$SC_LEFT" -eq 0 ]
    schk $? "S2 set -e, pre-init trap, exit 7: rc=$SC_RC want 7, caller trap ran=$(has caller && echo yes || echo NO), left=$SC_LEFT"
    sh_run 'set -e; trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; kill -TERM $$; sleep 5'
    [ "$SC_RC" -eq 143 ] && has caller && [ "$SC_LEFT" -eq 0 ]
    schk $? "S2 set -e, pre-init trap, SIGTERM: rc=$SC_RC want 143, caller trap ran=$(has caller && echo yes || echo NO), left=$SC_LEFT"
    sh_run 'set -e; . "$LIB"; tmp_run_dir_init s; trap '"'"': > "$MARK/caller"; tmp_run_dir_cleanup'"'"' EXIT; kill -TERM $$; sleep 5'
    [ "$SC_RC" -eq 143 ] && has caller && [ "$SC_LEFT" -eq 0 ]
    schk $? "S2 set -e, POST-init trap, SIGTERM: rc=$SC_RC want 143, caller trap ran=$(has caller && echo yes || echo NO), left=$SC_LEFT"
    sh_run 'set -e; trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; false; : > "$MARK/notreached"'
    [ "$SC_RC" -eq 1 ] && has caller && ! has notreached && [ "$SC_LEFT" -eq 0 ]
    schk $? "S2 set -e, a command FAILS (errexit trips): rc=$SC_RC want 1, caller trap ran=$(has caller && echo yes || echo NO), notreached=$(has notreached && echo yes || echo no), left=$SC_LEFT"
    # S2 (round 4): errexit safety must cover OUR OWN cleanup too, not only the chained trap. The first removal
    # attempt fails while the caller runs under set -e; without `set +e` around our work errexit aborts the handler,
    # so the run dir leaks AND the caller's trap never runs. Measured before/after on this very case: leaked=1 rc=1.
    sh_run 'set -e; trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; '"$SEAM"'; safe_rm_rf() { if [ ! -e "$MARK/failed" ]; then : > "$MARK/failed"; return 1; fi; _real_safe_rm_rf "$@"; }; exit 0'
    [ "$SC_RC" -eq 0 ] && has failed && has caller && [ "$SC_LEFT" -eq 0 ]
    schk $? "S2 set -e, the FIRST removal attempt FAILS: our own cleanup still retries and the chain runs (rc=$SC_RC want 0, first-attempt-failed=$(has failed && echo yes || echo no), caller trap ran=$(has caller && echo yes || echo NO), left=$SC_LEFT want 0)"
  fi

  if sg S3; then
    # seam: the REAL safe_rm_rf is kept as _real_safe_rm_rf; the wrapper injects the event deterministically
    sh_run 'trap '"'"'echo ran >> "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; '"$SEAM"'; safe_rm_rf() { if [ ! -e "$MARK/sent" ]; then : > "$MARK/sent"; kill -TERM "$BASHPID"; fi; _real_safe_rm_rf "$@"; }; exit 0'
    [ "$SC_RC" -eq 143 ] && [ "$SC_LEFT" -eq 0 ] && [ "$(cnt caller)" -eq 1 ]
    schk $? "S3 normal exit, SIGTERM lands DURING the removal: rc=$SC_RC want 143, left=$SC_LEFT want 0, caller trap ran $(cnt caller)x want 1"
    sh_run 'trap '"'"'echo ran >> "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; '"$SEAM"'; safe_rm_rf() { if [ ! -e "$MARK/sent" ]; then : > "$MARK/sent"; kill -TERM "$BASHPID"; fi; _real_safe_rm_rf "$@"; }; kill -TERM $$; sleep 5'
    [ "$SC_RC" -eq 143 ] && [ "$SC_LEFT" -eq 0 ] && [ "$(cnt caller)" -eq 1 ]
    schk $? "S3 SECOND SIGTERM during the signal path's removal: rc=$SC_RC want 143, left=$SC_LEFT want 0, caller trap ran $(cnt caller)x want 1"
    sh_run '. "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; '"$SEAM"'; safe_rm_rf() { if [ ! -e "$MARK/failed" ]; then : > "$MARK/failed"; return 1; fi; _real_safe_rm_rf "$@"; }; exit 0'
    [ "$SC_RC" -eq 0 ] && has failed && [ "$SC_LEFT" -eq 0 ] && [ -z "$SC_ERR" ]
    schk $? "S3 the first removal attempt FAILS: it is retried SILENTLY and succeeds (rc=$SC_RC, first attempt failed=$(has failed && echo yes || echo no), left=$SC_LEFT want 0, stderr=[${SC_ERR:0:50}] want empty)"
    sh_run '. "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; safe_rm_rf() { return 1; }; exit 0'
    [ "$SC_RC" -eq 0 ] && [ "$SC_LEFT" -eq 1 ] && grep -q "could not remove run dir" <<<"$SC_ERR"
    schk $? "S3 an unremovable run dir is ANNOUNCED on stderr, never silent (rc=$SC_RC, left=$SC_LEFT want 1, stderr=[${SC_ERR:0:70}])"
    # a real rm -rf interrupted by a group signal; up to 4 attempts to land the signal mid-removal (control needle: inject=OK)
    inj="MISS"; out=""
    for _i in 1 2 3 4; do
      SC_D="$(fresh)"; SC_M="$(fresh)"
      out="$(python3 -I -c "$SIGRM" "$SC_D" "$SC_M" "$SLIB" 2>/dev/null)"
      inj="${out#inject=}"; inj="${inj%% *}"
      case "$inj" in OK*) break;; esac
    done
    SC_LEFT="$(left "$SC_D")"
    case "$inj" in OK*) [ "$SC_LEFT" -eq 0 ];; *) false;; esac
    schk $? "S3 REAL rm -rf of 30000 files interrupted by a group SIGTERM leaves 0 run dirs (injection landed mid-removal: $inj; python said [$out]; left=$SC_LEFT)"
  fi

  if sg S4; then
    SH_OPTS="--posix"
    sh_run 'set -e; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; exit 0'
    [ "$SC_RC" -eq 0 ] && [ -z "$SC_ERR" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S4 POSIX mode + set -e, exit 0: rc=$SC_RC want 0, stderr=[${SC_ERR:0:80}] want empty, left=$SC_LEFT"
    sh_run 'trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; exit 3'
    [ "$SC_RC" -eq 3 ] && has caller && [ -z "$SC_ERR" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S4 POSIX mode, pre-init caller trap, exit 3: rc=$SC_RC want 3, caller trap ran=$(has caller && echo yes || echo no), stderr=[${SC_ERR:0:80}], left=$SC_LEFT"
    SH_OPTS=""
  fi

  if sg S5; then
    for shl in dash "busybox sh"; do
      command -v "${shl%% *}" >/dev/null 2>&1 || { [ "$QUIET" = 1 ] || ok "$pre S5 SKIP ($shl not installed: reason hardware_not_present-class, tool absent)"; continue; }
      SC_D="$(fresh)"; SC_M="$(fresh)"
      SC_OUT="$(TMPDIR="$SC_D" LIB="$lib" $shl -c '. "$LIB"; echo "after-source rc=$?"; echo "TMP_RUN_DIR=[${TMP_RUN_DIR:-}]"' 2>"$SC_M/stderr")"; SC_ERR="$(cat "$SC_M/stderr")"; SC_LEFT="$(left "$SC_D")"
      grep -q "after-source rc=1" <<<"$SC_OUT" && grep -q "supports bash only" <<<"$SC_ERR" && [ "$SC_LEFT" -eq 0 ] && ! grep -qi "bad substitution" <<<"$SC_ERR"
      schk $? "S5 $shl: refuses loudly (out=[$(tr '\n' ' ' <<<"$SC_OUT")] err=[${SC_ERR:0:60}]), creates nothing (left=$SC_LEFT)"
    done
    sh_py 'unset BASHPID; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; kill -TERM $$; sleep 5'
    [ "$SC_RC" = "-15" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "S5 no \$BASHPID (bash<4 simulated): still dies BY SIGTERM (returncode $SC_RC want -15), left=$SC_LEFT"
    sh_run '. "$LIB"; tmp_run_dir_init s; kill() { return 1; }; /bin/kill -TERM $$; sleep 5'
    [ "$SC_RC" -eq 143 ] && grep -q "could not re-raise SIGTERM" <<<"$SC_ERR" && [ "$SC_LEFT" -eq 0 ]
    schk $? "S5 when the re-raise itself fails the difference is ANNOUNCED (rc=$SC_RC want 143, stderr=[${SC_ERR:0:80}]), left=$SC_LEFT"
  fi

  if sg S6; then
    sh_run 'cd "$MARK"; mkdir rel; TMPDIR=rel; . "$LIB"; tmp_run_dir_init s; echo "$TMP_RUN_DIR" > "$MARK/rd"; mktemp -d >/dev/null; : > "$TMP_RUN_DIR/ready"'
    case "$(mk rd)" in "$SC_M"/rel/s.*) inside=1;; *) inside=0;; esac
    [ "$inside" = 1 ] && [ "$(left "$SC_M/rel")" -eq 0 ] && [ -z "$SC_ERR" ]
    schk $? "S6 relative TMPDIR=rel: run dir is absolute and inside rel (rd=[$(mk rd)]), cleaned (left in rel=$(left "$SC_M/rel") want 0), stderr=[${SC_ERR:0:60}]"
    sh_run 'cd "$MARK"; TMPDIR=nonexistent_rel; . "$LIB"; tmp_run_dir_init s; echo "init_rc=$?"'
    grep -q "init_rc=1" <<<"$SC_OUT" && grep -q "relative and is not a directory" <<<"$SC_ERR"
    schk $? "S6 relative TMPDIR that is not a directory: init fails loudly (out=[$SC_OUT] err=[${SC_ERR:0:70}])"
    sh_run 'cd "$MARK"; mkdir rel; TMPDIR=rel; . "$LIB"; tmp_run_dir_init s; tmp_run_dir_cleanup; echo "TMPDIR=$TMPDIR"'
    [ "$SC_OUT" = "TMPDIR=rel" ] && [ "$(left "$SC_M/rel")" -eq 0 ]
    schk $? "S6 the caller's original (relative) TMPDIR is restored after cleanup and the run dir is gone (out=[$SC_OUT], left in rel=$(left "$SC_M/rel"))"
  fi

  if sg S7; then
    sh_run 'trap '"'"': > "$MARK/caller"'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; first="$TMP_RUN_DIR"; . "$LIB"; { [ "$TMP_RUN_DIR" = "$first" ] && [ -d "$first" ]; } && : > "$MARK/kept"; tmp_run_dir_init s2; [ "$TMP_RUN_DIR" = "$first" ] || : > "$MARK/changed"'
    has kept && ! has changed && has caller && [ "$SC_LEFT" -eq 0 ]
    schk $? "S7 sourcing twice keeps the first run dir (kept=$(has kept && echo y || echo n), changed=$(has changed && echo y || echo n)), the caller trap still runs (=$(has caller && echo y || echo n)), left=$SC_LEFT"
  fi

  if sg RMD; then
    sh_py 'trap '"'"'exit 3'"'"' EXIT; . "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; kill -TERM $$; sleep 5'
    [ "$SC_RC" = "-15" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "RMD pre-init caller trap calls exit 3 + SIGTERM: still dies BY SIGTERM (returncode $SC_RC want -15), left=$SC_LEFT"
    sh_py '. "$LIB"; tmp_run_dir_init s; mktemp -d >/dev/null; trap '"'"'tmp_run_dir_cleanup; exit 3'"'"' EXIT; kill -TERM $$; sleep 5'
    [ "$SC_RC" = "-15" ] && [ "$SC_LEFT" -eq 0 ]
    schk $? "RMD post-init caller trap calls exit 3 + SIGTERM: still dies BY SIGTERM (returncode $SC_RC want -15), left=$SC_LEFT"
  fi
  return "$bad"
}
if want S; then
  QUIET=0; s_suite "$LIBUT" "S" "${TMP_RUN_DIR_S_GROUPS:-all}"; S_BAD=$?
  [ "$S_BAD" -eq 0 ] || echo "  (S: $S_BAD assertion(s) failed against $LIBUT)"
fi
# 8. paired mutations: each fix, disabled in a scratch copy of the library, MUST be caught by its suite.
#    mutpy <label> <suite: F1 | N | S:<groups>> <min-failing-assertions> <exact old text> <exact new text>
#    Exact-text replacement (not sed): the old text must occur EXACTLY once, so a library edit that renames a line
#    makes the mutation fail loudly ("could not apply") instead of silently testing the unmutated library.
mutpy() {
  local label="$1" suite="$2" want="$3" old="$4" new="$5" mut mbad
  mut="$(fresh)"
  cp "$HERE/safe_rm.sh" "$HERE/protected_paths.list" "$mut/" 2>/dev/null
  if ! OLD="$old" NEW="$new" python3 -I -c 'import os, sys
s = open(sys.argv[1]).read(); o = os.environ["OLD"]; n = os.environ["NEW"]
assert s.count(o) == 1, "old text occurs %d times (want exactly 1)" % s.count(o)
assert o != n
open(sys.argv[2], "w").write(s.replace(o, n))' "$HERE/tmp_run_dir.sh" "$mut/tmp_run_dir.sh" 2>"$mut/err"; then
    no "mutation $label: could not apply it ($(tail -1 "$mut/err"))"
  else
    QUIET=1
    case "$suite" in
      F1) sig_suite "$mut/tmp_run_dir.sh" "$label";;
      N) n_suite "$mut/tmp_run_dir.sh" "$label";;
      S:*) s_suite "$mut/tmp_run_dir.sh" "$label" "${suite#S:}";;
    esac; mbad=$?
    QUIET=0
    [ "$mbad" -ge "$want" ] && ok "mutation $label is caught: the mutated copy tripped $mbad assertion(s) (want >= $want)" || no "mutation $label SURVIVED ($mbad failing assertions, want >= $want)"
  fi
  safe_rm_rf "${mut:?}" >/dev/null 2>&1
}
if want mut; then
  # F1: the re-raise removed -> the pre-fix swallowing `exit 128+N`
  mutpy "F1-swallow-signal" F1 3 $'  _tmp_run_dir_reraise "$1"\n' ''
  # N1: re-raise aimed at $$ (the parent shell inside a subshell) instead of $BASHPID
  mutpy "N1-kill-dollar-dollar" N 4 '    kill -s "$1" "$BASHPID"' '    kill -s "$1" $$'
  # N2: the caller's EXIT trap is not run on the signal path (the old `trap - EXIT` behaviour)
  mutpy "N2-drop-caller-trap-on-signal" N 6 '    if [ -n "$ecmd" ]; then' '    if false; then'
  # N2: a caller trap installed BEFORE init is replaced instead of chained
  mutpy "N2-replace-not-chain" N 3 '  if [ "$cur" != "_tmp_run_dir_exit" ]; then _TMP_RUN_DIR_PREV_EXIT="$cur"; fi' '  :'
fi
if want mutS; then
  # S-1: read the EXIT trap BEFORE installing any trap of our own (the display-inherited parent trap is then chained)
  mutpy "S1-read-exit-trap-before-signal-traps" "S:S1" 2 \
$'  trap \'_tmp_run_dir_on_signal INT 2\' INT\n  trap \'_tmp_run_dir_on_signal TERM 15\' TERM\n  trap \'_tmp_run_dir_on_signal HUP 1\' HUP\n  cur="$(_tmp_run_dir_exit_trap_cmd)"\n' \
$'  cur="$(_tmp_run_dir_exit_trap_cmd)"\n  trap \'_tmp_run_dir_on_signal INT 2\' INT\n  trap \'_tmp_run_dir_on_signal TERM 15\' TERM\n  trap \'_tmp_run_dir_on_signal HUP 1\' HUP\n'
  mutpy "S1-no-owner-check-in-exit-handler" "S:S1" 1 '  if [ "${BASHPID:-$$}" != "${_TMP_RUN_DIR_OWNER:-}" ]; then return "$rc"; fi' '  :'
  mutpy "S1-no-owner-check-in-signal-handler" "S:S1" 1 $'  if [ "${BASHPID:-$$}" = "${_TMP_RUN_DIR_OWNER:-}" ]; then\n    trap \'\' INT TERM HUP' $'  if true; then\n    trap \'\' INT TERM HUP'
  # S-2: the chained caller trap behind a failing `(exit N)` (errexit kills the handler before the eval)
  mutpy "S2-chain-behind-failing-subshell(exit path)" "S:S2" 2 '    if (exit "$rc"); then eval "$prev"; else eval "$prev"; fi' '    (exit "$rc"); eval "$prev"'
  mutpy "S2-chain-behind-failing-subshell(signal path)" "S:S2" 2 '      ( if (exit $((128 + $2))); then eval "$ecmd"; else eval "$ecmd"; fi )' '      ( (exit $((128 + $2))); eval "$ecmd" )'
  # S-2 (round 4): our OWN cleanup ran under the caller's errexit -> a failed removal aborted the handler (leak + no chain)
  mutpy "S2-no-sete-in-our-own-cleanup" "S:S2" 1 $'  set +e\n  # S-1: act only in the shell instance that installed us' $'  # S-1: act only in the shell instance that installed us'
  # RM-D: the caller's trap runs in the CURRENT shell (an `exit 3` inside it swallows the signal)
  mutpy "RMD-caller-trap-without-subshell" "S:RMD" 2 '      ( if (exit $((128 + $2))); then eval "$ecmd"; else eval "$ecmd"; fi )' '      if (exit $((128 + $2))); then eval "$ecmd"; else eval "$ecmd"; fi'
  # S-3
  mutpy "S3-forget-path-before-removal" "S:S3" 2 $'  [ -n "$d" ] || return 0\n  # safe_rm_rf refuses' $'  [ -n "$d" ] || return 0\n  TMP_RUN_DIR=""\n  # safe_rm_rf refuses'
  mutpy "S3-do-not-ignore-signals-during-handler" "S:S3" 1 $'    trap \'\' INT TERM HUP\n    ecmd=' $'    ecmd='
  mutpy "S3-single-removal-attempt" "S:S3" 1 '  for i in 1 2 3; do' '  for i in 1; do'
  mutpy "S3-silent-unremovable" "S:S3" 1 '    echo "tmp_run_dir: could not remove run dir $d (left behind); reason follows" >&2' '    :'
  # S-4
  mutpy "S4-posix-dash-executed" "S:S4" 1 '  if [ "$cmd" = "-" ]; then cmd=""; fi' '  :'
  # S-5
  mutpy "S5-no-bash-guard" "S:S5" 2 'if [ -z "${BASH_VERSION:-}" ]; then' 'if false; then'
  mutpy "S5-no-sh-fallback-reraise" "S:S5" 1 $'    sh -c \'kill -s "$0" "$PPID"\' "$1"' '    :'
  mutpy "S5-silent-failed-reraise" "S:S5" 1 '  echo "tmp_run_dir: could not re-raise' '  : "tmp_run_dir: could not re-raise'
  # S-6
  mutpy "S6-relative-tmpdir-not-normalised" "S:S6" 1 '       base="$abs" ;;' '       : ;;'
  mutpy "S6-restore-caller-TMPDIR-before-removal" "S:S6" 1 '  export TMPDIR="${_TMP_RUN_DIR_BASE:-/tmp}"' $'  if [ -n "${_TMP_RUN_DIR_OLD_TMPDIR:-}" ]; then export TMPDIR="$_TMP_RUN_DIR_OLD_TMPDIR"; else unset TMPDIR; fi'
  # S-7
  mutpy "S7-no-double-source-guard" "S:S7" 1 'if [ -n "${_TMP_RUN_DIR_LOADED:-}" ]; then return 0; fi' ':'
fi

echo "RESULT: test_tmp_run_dir pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
