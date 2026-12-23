#!/usr/bin/env bash
# tests/test_full_suite_unit_env_b1_mutations.sh -- paired mutation test (section 1.1) for the unit process state
# and private roots of scripts/full_suite/run_full_suite.py (triage batch B1), run through
# tests/test_full_suite_unit_env_b1.sh (selected with FSR_RUNNER). Same harness shape as
# tests/test_run_full_suite_unit_timeouts_mutations.sh: each mutant is ONE exact replacement in a COPY of the runner tree and
# counts as killed only when the mutated engine compiles, the suite exits non-zero and its log has a line starting `FAIL `.
# The control and the NO-OP mutant (must NOT be killed) must pass.
# ENV  RFS_UT_MUT_JOBS  parallel mutants (default 2)   RFS_UT_MUT_ONLY  comma separated ids
# EXIT 0 every mutant killed as declared and both controls pass; 1 otherwise; 2 setup error.
# EVIDENCE CLASS  gate-logic only (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
root=$(cd "$here/.." && pwd) || exit 2
suite=$here/test_full_suite_unit_env_b1.sh
[ -f "$suite" ] && [ -f "$root/scripts/full_suite/run_full_suite.py" ] || { echo "setup: suite or engine missing" >&2; exit 2; }
# shellcheck source=../scripts/lib/safe_rm.sh
. "$root/scripts/lib/safe_rm.sh" || exit 2
tmp=$(mktemp -d) || exit 2
cleanup() { local st=$?; if ! safe_rm_rf "${tmp:?}"; then echo "CLEANUP REFUSED: $tmp" >&2; exit 2; fi; exit "$st"; }
trap cleanup EXIT
jobs=${RFS_UT_MUT_JOBS:-2}
case "$jobs" in ''|*[!0-9]*|0) echo "setup: RFS_UT_MUT_JOBS must be a positive integer" >&2; exit 2 ;; esac

# id | expected (killed|survives) | old ||| new     (old and new are split at the first "|||")
# UE4/UE5 are DOCUMENTED survivors: subprocess.Popen(restore_signals=True) already restores SIGPIPE and SIGXFSZ before the
# child setup runs, so the explicit entries are defence in depth and removing one is behaviour-equivalent (the test still
# asserts both signals are default, which is what the contract says).
mutants=(
  'UE1 the unit child does not set umask 077|killed|    os.umask(0o077)|||    pass'
  'UE2 SIGHUP is not reset to default in the unit|killed|(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)|||(signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)'
  'UE3 SIGINT is not reset to default in the unit|killed|(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)|||(signal.SIGHUP, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)'
  'UE4 SIGXFSZ entry dropped (equivalent: Popen restores it)|survives|(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)|||(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGPIPE)'
  'UE5 SIGPIPE entry dropped (equivalent: Popen restores it)|survives|(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)|||(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ)'
  'UE6 the child setup is not installed|killed|        preexec_fn=unit_child_setup,|||        preexec_fn=None,'
  'UE7 the HOME chain is made group/world readable (0775)|killed|            os.makedirs(d, mode=0o700, exist_ok=True)|||            os.makedirs(d, mode=0o775, exist_ok=True); os.chmod(d, 0o775); continue'
  'UE8 SIGQUIT is not reset to default in the unit|killed|(signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGXFSZ, signal.SIGPIPE)|||(signal.SIGHUP, signal.SIGINT, signal.SIGXFSZ, signal.SIGPIPE)'
  'UE9 the blocked-signal mask is not reset|killed|    signal.pthread_sigmask(signal.SIG_SETMASK, ())|||    pass'
  'UE10 the runner umask is not restored after unit_env|killed|        os.umask(old_umask)|||        pass'
  'UE11 a missing HOME is not created|killed|        os.makedirs(home, mode=0o700, exist_ok=True)|||        pass'
  'UE12 XDG_RUNTIME_DIR is handed to the unit|killed|            "HOME": home,|||            "XDG_RUNTIME_DIR": "/run/user/x", "HOME": home,'
  'UE0 no-op: a comment appended to the child umask line (must NOT be killed)|survives|    os.umask(0o077)|||    os.umask(0o077)  # no-op'
)

mkcopy() { # mkcopy <dest-root> : the runner tree
  mkdir -p "$1/scripts" || return 1
  cp "$root/scripts/run_full_suite.sh" "$1/scripts/" && cp -R "$root/scripts/full_suite" "$1/scripts/full_suite" && cp -R "$root/scripts/lib" "$1/scripts/lib"
}
apply() { # apply <engine> <old> <new>: exactly one occurrence
  python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
n = s.count(old)
if n != 1:
    sys.stderr.write("stale mutant: %d matches for %r\n" % (n, old[:70])); sys.exit(1)
open(p, "w").write(s.replace(old, new))
PY
}
one_mutant() {
  local i=$1 m id rest want old new d a pc fl verdict
  m=${mutants[$i]}; id=${m%% *}
  rest=${m#*|}; want=${rest%%|*}; rest=${rest#*|}; old=${rest%%|||*}; new=${rest#*|||}
  d=$tmp/m$i; mkcopy "$d" || { echo "FAIL $id: no copy"; return; }
  if ! apply "$d/scripts/full_suite/run_full_suite.py" "$old" "$new" 2>"$d/err"; then echo "FAIL $id: $(cat "$d/err")"; return; fi
  python3 -I -m py_compile "$d/scripts/full_suite/run_full_suite.py" 2>"$d/pc" && pc=ok || pc=BROKEN
  FSR_RUNNER=$d/scripts/run_full_suite.sh bash "$suite" >"$d/log" 2>&1; a=$?
  grep -q '^FAIL ' "$d/log" && fl=yes || fl=no
  verdict=PASS
  if [ "$pc" != ok ]; then verdict=FAIL
  elif [ "$want" = killed ] && { [ "$a" = 0 ] || [ "$fl" != yes ]; }; then verdict=FAIL
  elif [ "$want" = survives ] && [ "$a" != 0 ]; then verdict=FAIL; fi
  echo "$verdict $id: compiles=$pc suite-rc=$a fail-line=$fl (expected $want) first-failure=$(grep -m1 '^FAIL' "$d/log" | cut -c6-80)"
}
fail=0
mkcopy "$tmp/ctl" || exit 2
FSR_RUNNER=$tmp/ctl/scripts/run_full_suite.sh bash "$suite" >"$tmp/ctl.log" 2>&1; a=$?
if [ "$a" = 0 ]; then echo "PASS control: the unmutated runner copy passes the suite"; else echo "FAIL control: suite rc=$a: $(grep -m1 '^FAIL' "$tmp/ctl.log")"; fail=1; fi
sel=()
for i in "${!mutants[@]}"; do
  id=${mutants[$i]%% *}
  if [ -n "${RFS_UT_MUT_ONLY:-}" ]; then case ",$RFS_UT_MUT_ONLY," in *",$id,"*) ;; *) continue ;; esac; fi
  sel+=("$i")
done
export -f one_mutant mkcopy apply
export tmp root suite
printf '%s\n' "${mutants[@]}" >"$tmp/mutants.txt"
printf '%s\n' "${sel[@]}" | xargs -P "$jobs" -I{} bash -c 'mapfile -t mutants <"$tmp/mutants.txt"; one_mutant "$1" >"$tmp/v$1"' _ {}
for i in "${sel[@]}"; do
  if [ -f "$tmp/v$i" ]; then cat "$tmp/v$i"; grep -q '^PASS' "$tmp/v$i" || fail=1
  else echo "FAIL ${mutants[$i]%% *}: no verdict"; fail=1; fi
done
echo "RESULT: mutants=${#sel[@]} $([ "$fail" = 0 ] && echo 'all as declared' || echo 'FAILED')"
[ "$fail" = 0 ]
