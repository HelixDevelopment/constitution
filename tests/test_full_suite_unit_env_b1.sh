#!/usr/bin/env bash
# tests/test_full_suite_unit_env_b1.sh -- the process state and the private roots scripts/full_suite/run_full_suite.py
# gives every unit (triage batch B1, CON-PENDING-TRIAGE-B1).
#
# Oracle strategy: SPECIFIED (the runner guide: a unit runs with umask 077, 0700 HOME/TMPDIR roots and the default
# SIGHUP/SIGINT/SIGQUIT/SIGXFSZ/SIGPIPE actions and an empty blocked-signal mask, whatever the runner inherited) + DERIVED (the unit reports what it sees: the
# umask from /proc/self/status, the mode of every directory of its HOME/TMPDIR chain, the ignored-signal mask SigIgn from
# /proc/self/status). The runner is started under the HOSTILE state of the measured incident: umask 0002 and SIGHUP/SIGINT
# ignored (the state `nohup` / `&` leave behind). Negative control: the same probe unit run directly from this hostile
# shell must see the hostile state (else the fixture proves nothing). Paired mutations:
# tests/test_full_suite_unit_env_b1_mutations.sh (FSR_RUNNER selects the runner under test). Every failing check prints a
# line that starts with `FAIL `. EVIDENCE CLASS gate-logic (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/rfs_unitenv.XXXXXX") || exit 2
: "${T:?}"
export FULL_SUITE_TMPDIR="$T"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
UT_TMO=30  # host-limit: test-fixture per-unit timer of tiny synthetic units (they finish in well under a second; not a host capacity limit)
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
mkroot(){ mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init; }
sut(){ local f="$1/$2"; mkdir -p "$(dirname "$f")"; shift 2; { echo '#!/usr/bin/env bash'; printf '%s\n' "$@"; } > "$f"; }
gen(){ bash "$R" --root "$1" --generate-manifest --write >/dev/null 2>&1; gitc "$1" add -A; gitc "$1" commit -q -m manifest; }
verdict(){ python3 -I -c 'import json,sys
v=""
for l in open(sys.argv[1]+"/results.jsonl"):
    o=json.loads(l)
    if o.get("path")==sys.argv[2]: v=str(o.get("verdict"))
print(v)' "$1" "$2" 2>/dev/null; }
# the hostile launch state of the measured incident: umask 0002, SIGHUP and SIGINT ignored (nohup / background job)
# plus SIGQUIT ignored, SIGUSR1 blocked, XDG_RUNTIME_DIR and DBUS_SESSION_BUS_ADDRESS set (a desktop session's state)
hostile(){ ( umask 0002; trap '' HUP INT QUIT; export XDG_RUNTIME_DIR=/run/user/hostile DBUS_SESSION_BUS_ADDRESS=unix:path=/hostile
  exec python3 -I -c 'import os,signal,sys
signal.pthread_sigmask(signal.SIG_BLOCK, [signal.SIGUSR1])
os.execvp(sys.argv[1], sys.argv[1:])' "$@" ); }
run(){ local r=$1 o=$2; shift 2; hostile bash "$R" --root "$r" --out "$o" "$@" >"$o.log" 2>&1; RC=$?; }

B="$T/b"; mkroot "$B"
# umask: the unit's own umask is 077
sut "$B" tests/a/test_umask.sh 'm=$(awk "/^Umask:/{print \$2}" /proc/self/status)' '[ "$m" = 0077 ] || { echo "umask is $m"; exit 1; }' 'echo "passed=1 failed=0"'
# private roots: HOME, TMPDIR and every directory the runner made in them are 0700 and owned by the caller
sut "$B" tests/a/test_private_roots.sh 'bad=0' \
  'for d in "$HOME" "$TMPDIR" "$HOME/.config" "$HOME/.cache" "$HOME/.local" "$HOME/.local/share" "$HOME/.local/state"; do' \
  '  mode=$(stat -c %a "$d") || { echo "no $d"; bad=1; continue; }' \
  '  [ "$mode" = 700 ] || { echo "$d mode $mode"; bad=1; }' \
  'done' '[ "$bad" = 0 ] || exit 1' 'echo "passed=1 failed=0"'
# a file the unit creates is owner-only
sut "$B" tests/a/test_new_file.sh 'f=$TMPDIR/x; : > "$f"; m=$(stat -c %a "$f")' '[ "$m" = 600 ] || { echo "new file mode $m"; exit 1; }' 'echo "passed=1 failed=0"'
# signals: SIGHUP (bit 1) and SIGINT (bit 2) are not ignored; SIGXFSZ (bit 25) and SIGPIPE (bit 13) are default too. The mask is read from /proc/$$ (the unit's own shell), never /proc/self (the awk child ignores SIGPIPE itself)
sut "$B" tests/a/test_signals.sh 'ig=$(awk "/^SigIgn:/{print \$2}" /proc/$$/status)' \
  'bk=$(awk "/^SigBlk:/{print \$2}" /proc/$$/status); [ $(( 0x$bk >> 9 & 1 )) = 0 ] || { echo "SIGUSR1 still blocked (SigBlk=$bk)"; exit 1; }' \
  'for b in 1 2 13 25; do [ $(( 0x$ig >> (b-1) & 1 )) = 0 ] || { echo "signal $b ignored (SigIgn=$ig)"; exit 1; }; done' 'echo "passed=1 failed=0"'
# a unit that INSTALLS its own handler still works (the reset is to default, not to a blocked state)
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
sut "$B" tests/a/test_trap_works.sh 'trap "echo got; exit 0" HUP' 'kill -HUP $$' 'sleep 2' 'echo "not reached"; exit 1'
# a desktop-session variable of the runner is not handed to the unit
sut "$B" tests/a/test_no_session_vars.sh '[ -z "${XDG_RUNTIME_DIR:-}" ] || { echo "XDG_RUNTIME_DIR leaked"; exit 1; }' '[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] || { echo "DBUS leaked"; exit 1; }' 'echo "passed=1 failed=0"'
# SIGQUIT is checked from a python unit: bash 5.3 itself ignores SIGQUIT in every script, so a bash unit cannot show it
sut "$B" tests/a/test_quit.py 'import re' 'm = re.search(r"SigIgn:\s+([0-9a-f]+)", open("/proc/self/status").read())' 'assert not (int(m.group(1), 16) >> 2) & 1, "SIGQUIT ignored " + m.group(1)' 'print("passed=1 failed=0")'
sed -i '1s|.*|#!/usr/bin/env python3|' "$B/tests/a/test_quit.py"
gen "$B"

# negative control: the probe, run from the hostile shell WITHOUT the runner, sees the hostile state
chk "control: the hostile launch state really has umask 0002" "$(hostile bash -c 'awk "/^Umask:/{print \$2}" /proc/self/status')" "0002"
chk "control: the hostile launch state really ignores SIGHUP and SIGINT" "$(hostile bash -c 'ig=$(awk "/^SigIgn:/{print \$2}" /proc/$$/status); echo $(( 0x$ig & 3 ))')" "3"

run "$B" "$T/o" --include-heavy --timeout "$UT_TMO"
chk "the unit runs with umask 077 under a runner started with umask 0002" "$(verdict "$T/o" tests/a/test_umask.sh)" "PASS"
chk "HOME, TMPDIR and the XDG directories are 0700" "$(verdict "$T/o" tests/a/test_private_roots.sh)" "PASS"
chk "a file the unit creates is owner-only" "$(verdict "$T/o" tests/a/test_new_file.sh)" "PASS"
chk "SIGHUP, SIGINT, SIGPIPE, SIGXFSZ are not ignored in a unit of a runner started under nohup" "$(verdict "$T/o" tests/a/test_signals.sh)" "PASS"
chk "a unit may install its own SIGHUP handler and receive it" "$(verdict "$T/o" tests/a/test_trap_works.sh)" "PASS"
chk "SIGQUIT is not ignored in a unit of a runner that ignores it" "$(verdict "$T/o" tests/a/test_quit.py)" "PASS"
chk "XDG_RUNTIME_DIR and DBUS_SESSION_BUS_ADDRESS of the runner are absent from the unit environment" "$(verdict "$T/o" tests/a/test_no_session_vars.sh)" "PASS"

# unit_env itself: a HOME that does not exist yet is created 0700 (review F1), and the runner's own umask is restored
ENGINE="$(dirname "$R")/full_suite/run_full_suite.py"
python3 -I - "$ENGINE" "$T" <<'PY' >"$T/fn.out" 2>&1
import importlib.util, os, stat, sys
spec = importlib.util.spec_from_file_location("fsr", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
home = os.path.join(sys.argv[2], "nohome")
before = os.umask(0o022); os.umask(before)
os.umask(0o022)
env = m.unit_env(home, "tok", "bash", [], None, None)
after = os.umask(0o022)
print("missing-home", oct(stat.S_IMODE(os.stat(home).st_mode)), oct(stat.S_IMODE(os.stat(env["TMPDIR"]).st_mode)))
print("umask-restored", oct(after))
PY
chk "unit_env creates a missing HOME with mode 0700 and its TMPDIR 0700" "$(grep '^missing-home' "$T/fn.out")" "missing-home 0o700 0o700"
chk "unit_env restores the runner's own umask" "$(grep '^umask-restored' "$T/fn.out")" "umask-restored 0o22"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
