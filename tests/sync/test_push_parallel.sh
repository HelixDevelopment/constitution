#!/usr/bin/env bash
# tests/sync/test_push_parallel.sh -- S10: parallel, time-limited, resumable, never-forced push_all_upstreams.sh.
# Local bare remotes only (temp dir); no network; no real remote is ever touched. Cases P1..P6 + paired mutations X1/X2.
# Eight upstreams: u3 slow (hook sleeps past the limit), u5 refusing, u7 diverged, the rest fast-forwardable (1 s hook).
# Cases P13-P15 (R3-1 retry-phase signals, R3-4 retry bound, R3-2 --help), X9-X11 mutants; P7 (F1/N2 signals TERM/INT/HUP), P11/P12 (N1 alias retry, real refusal), X5-X8 mutants; P7, P8 (F2 git-env), P9 (F4-F6 option values), P10 (F9 landed-then-timeout, peak concurrency).
# Exit 0 all expectations met · 1 a case differed · 2 environment fault.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); P="$HERE/../../scripts/sync/push_all_upstreams.sh"
[ -f "$P" ] || { echo "tool missing" >&2; exit 2; }
T=$(mktemp -d) || exit 2; trap 'rm -rf "${T:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
FAIL=0; PASS=0
expect() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "PASS $1 (=$3)"; else FAIL=$((FAIL+1)); echo "FAIL $1 want=$2 got=$3"; fi; }
W="$T/w"; git init -q -b main "$W"; echo 1 > "$W/f"; git -C "$W" add f; git -C "$W" commit -qm c1; C1=$(git -C "$W" rev-parse HEAD)
echo 2 >> "$W/f"; git -C "$W" commit -qam c2; C2=$(git -C "$W" rev-parse HEAD)
git -C "$W" checkout -q -b side "$C1"; echo s > "$W/g"; git -C "$W" add g; git -C "$W" commit -qm side; SIDE=$(git -C "$W" rev-parse HEAD); git -C "$W" checkout -q main
hook() { local n="${1:?}"; printf '#!/bin/sh\n%s\n' "$2" > "$T/u${n}.git/hooks/pre-receive"; chmod +x "$T/u${n}.git/hooks/pre-receive"; }
recreate() { # recreate N SHA [hookbody] -- never a force push: the bare remote is rebuilt
  local n="${1:?}" d; d="${T:?}/u${n}.git"; rm -rf "${d:?}"; git init -q --bare -b main "$d"; git -C "$W" push -q "$d" "$2:refs/heads/main"
  if [ -n "${3:-}" ]; then hook "$n" "$3"; fi; return 0; }
setup() { # setup FASTHOOK SLOWHOOK
  local n
  for n in 1 2 3 4 5 6 7 8; do git -C "$W" remote remove "r$n" 2>/dev/null; recreate "$n" "$C1" "$1"; git -C "$W" remote add "r$n" "$T/u$n.git"; done
  recreate 3 "$C1" "$2"; recreate 5 "$C1" 'echo REFUSED-BY-HOOK >&2; exit 1'; recreate 7 "$SIDE" ''; }
[ "${HPT_ENVCHECK:-0}" = 1 ] && { setup 'true' 'true'; exit 0; }  # F2 self-check mode: only builds the sandbox
tip() { git -C "$T/u$1.git" rev-parse main 2>/dev/null; }
now() { date +%s.%N; }
# P1 mixed: slow(timeout) + refusing + diverged + 5 fast
setup 'sleep 1' 'sleep 8'  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
o=$(bash "$P" --repo "$W" --sha "$C2" --apply --jobs 8 --push-timeout 3 2>&1); rc=$?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
expect "P1a closure refused (rc 1) while upstreams are pending/refused/diverged" 1 "$rc"
printf '%s' "$o" | grep -q "^TIMEOUT .*u3.git" && r=1 || r=0; expect "P1b slow upstream u3 named TIMEOUT" 1 "$r"
printf '%s' "$o" | grep -q "^BLOCKED .*u5.git.*REFUSED-BY-HOOK" && r=1 || r=0; expect "P1c refusing upstream u5 named BLOCKED with its refusal" 1 "$r"
printf '%s' "$o" | grep -Eq "DIVERGED.*u7.git" && r=1 || r=0; expect "P1d diverged upstream u7 named DIVERGED" 1 "$r"
ok=1; for n in 1 2 4 6 8; do [ "$(tip $n)" = "$C2" ] || ok=0; done; expect "P1e five fast upstreams carry the sha (rev-parse in each bare remote)" 1 "$ok"
ok=1; { [ "$(tip 3)" = "$C1" ] && [ "$(tip 5)" = "$C1" ] && [ "$(tip 7)" = "$SIDE" ]; } || ok=0; expect "P1f pending/refused/diverged upstreams unchanged (nothing forced)" 1 "$ok"
printf '%s' "$o" | grep -c '^PUSHED' | grep -qx 5 && r=1 || r=0; expect "P1g exactly 5 PUSHED lines" 1 "$r"
# P2 resumable: unblock u3, u5; second run redoes only the pending ones
hook 3 'true'; rm -f "$T/u5.git/hooks/pre-receive"
o=$(bash "$P" --repo "$W" --sha "$C2" --apply --push-timeout 5 2>&1); rc=$?
expect "P2a resume: still rc 1 (u7 diverged)" 1 "$rc"
pl=$(printf '%s' "$o" | grep '^PUSHED' | sed -E 's#.*/(u[0-9])\.git.*#\1#' | sort | tr '\n' ' ')
expect "P2b resume pushes only the pending u3 u5" "u3 u5 " "$pl"
recreate 7 "$C1"
o=$(bash "$P" --repo "$W" --sha "$C2" --apply 2>&1); rc=$?; expect "P2c closure (rc 0) once every upstream reads back the sha" 0 "$rc"
printf '%s' "$o" | grep -c '^PUSHED' | grep -qx 1 && r=1 || r=0; expect "P2d third run pushed only u7" 1 "$r"
# P3 negative control: nothing owed -> rc 0, no push lines
o=$(bash "$P" --repo "$W" --sha "$C2" --apply 2>&1); rc=$?; expect "P3a all current -> rc 0" 0 "$rc"
printf '%s' "$o" | grep -Eq '^(PUSHED|BLOCKED|TIMEOUT)' && r=0 || r=1; expect "P3b all current -> no push attempted" 1 "$r"
# P4 no force construct anywhere in the tool
grep -nE 'push.*(--force|force-with-lease|--mirror|--no-verify|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|["'"'"'[:space:]]\+|:\+)' "$P" | grep -vE '^[0-9]+:[[:space:]]*#' >/dev/null && r=0 || r=1; expect "P4 no force construct in the tool" 1 "$r"
# P5 timing: 8 upstreams each behind and 1 s slow, jobs 1 (sequential) vs jobs 8, 3 runs each, same remotes
tm() { local a b; setup 'sleep 1' 'sleep 1'; recreate 5 "$C1" 'sleep 1'; recreate 7 "$C1" 'sleep 1'; a=$(now); bash "$P" --repo "$W" --sha "$C2" --apply --jobs "$1" >/dev/null 2>&1; b=$(now); echo "$b - $a" | bc; }  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
SEQ=(); PAR=(); for i in 1 2 3; do SEQ+=("$(tm 1)"); PAR+=("$(tm 8)"); done
echo "INFO sequential wall s (8 upstreams, 1 s hook each): ${SEQ[*]}"; echo "INFO parallel   wall s (jobs 8): ${PAR[*]}"
ok=1; for i in 0 1 2; do [ "$(echo "${PAR[$i]} * 2 < ${SEQ[$i]}" | bc)" = 1 ] || ok=0; done; expect "P5 parallel wall < half the sequential wall in each of 3 runs" 1 "$ok"
# P6 usage errors
bash "$P" --repo "$W" --sha "$C2" --jobs 0 >/dev/null 2>&1; expect "P6a --jobs 0 -> 2" 2 $?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
bash "$P" --repo "$W" --sha "$C2" --push-timeout x >/dev/null 2>&1; expect "P6b --push-timeout x -> 2" 2 $?

# P7 (F1/N2) interrupt: TERM, INT and HUP each terminate the background pushes, rc 130, no leftover temp dir, nothing lands afterwards
sigrun() { # sigrun TOOL SIG -> "rc=N landed=K leftover=L"; the tool starts with default signal dispositions (a plain `&` job ignores INT)
  local tool="$1" sig="$2" td tp rc landed leftover n
  td=$(mktemp -d "${T:?}/sigtmp.XXXXXX"); setup 'sleep 4' 'sleep 4'; recreate 5 "$C1" 'sleep 4'; recreate 7 "$C1" 'sleep 4'  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  TMPDIR="$td" python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT,signal.SIG_DFL); os.execvp("bash",["bash"]+sys.argv[1:])' "$tool" --repo "$W" --sha "$C2" --apply --jobs 8 --push-timeout 60 >/dev/null 2>&1 & tp=$!  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  sleep 1.5; kill -"$sig" "$tp" 2>/dev/null; wait "$tp" 2>/dev/null; rc=$?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  sleep 6; landed=0; for n in 1 2 3 4 5 6 7 8; do [ "$(tip $n)" = "$C2" ] && landed=$((landed+1)); done  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  leftover=$(ls -A "$td" | wc -l); echo "rc=$rc landed=$landed leftover=$leftover"; }
for sg in TERM INT HUP; do expect "P7 $sg: rc 130, no sha landed, empty private TMPDIR" "rc=130 landed=0 leftover=0" "$(sigrun "$P" $sg)"; done
# P8 (F2) a caller's GIT_DIR must not redirect the test's git calls into a victim repo
V="$T/victim"; git init -q -b main "$V"; echo v > "$V/v"; git -C "$V" add v; git -C "$V" commit -qm v
before=$(git -C "$V" config -l | sort | md5sum)
GIT_DIR="$V/.git" HPT_ENVCHECK=1 bash "$0" >/dev/null 2>&1
after=$(git -C "$V" config -l | sort | md5sum); [ "$before" = "$after" ] && r=1 || r=0; expect "P8 GIT_DIR victim repo config untouched" 1 "$r"
# P9 (F4/F5/F6) option values
for v in 00 08 000; do bash "$P" --repo "$W" --sha "$C2" --jobs "$v" >/dev/null 2>&1; expect "P9 --jobs $v -> 2" 2 $?; bash "$P" --repo "$W" --sha "$C2" --push-timeout "$v" >/dev/null 2>&1; expect "P9 --push-timeout $v -> 2" 2 $?; done
HELIX_PUSH_TIMEOUT=0x bash "$P" --repo "$W" --sha "$C2" >/dev/null 2>&1; expect "P9 invalid HELIX_PUSH_TIMEOUT -> 2" 2 $?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
setup 'true' 'sleep 8'  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
o=$(HELIX_PUSH_TIMEOUT=2 bash "$P" --repo "$W" --sha "$C2" --apply 2>&1); printf '%s' "$o" | grep -q "^TIMEOUT .*u3.git" && r=1 || r=0; expect "P9 HELIX_PUSH_TIMEOUT=2 times out the slow upstream" 1 "$r"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
printf '%s' "$o" | grep -q "within 2s" && r=1 || r=0; expect "P9 timeout value from env shown" 1 "$r"
# P10a (F9) landed-then-timeout: the sha lands, the post-receive hook outlasts the limit -> still TIMEOUT and rc 1
setup 'true' 'true'; recreate 3 "$C1" ''; printf '#!/bin/sh\nsleep 8\n' > "$T/u3.git/hooks/post-receive"; chmod +x "$T/u3.git/hooks/post-receive"; recreate 5 "$C1" ''; recreate 7 "$C1" ''
o=$(bash "$P" --repo "$W" --sha "$C2" --apply --push-timeout 3 2>&1); rc=$?
printf '%s' "$o" | grep -q "^TIMEOUT .*u3.git" && r=1 || r=0; expect "P10a landed-then-timeout reported TIMEOUT" 1 "$r"
expect "P10a landed-then-timeout stays rc 1 (conservative, F7)" 1 "$rc"
[ "$(tip 3)" = "$C2" ] && r=1 || r=0; expect "P10a the sha did land on u3 (read-back would show it)" 1 "$r"
# P10b (F9) peak concurrency: --jobs 1 never runs two at once; --jobs 8 does run several
pk() { local j="$1" n tool="${2:-$P}"; setup 'true' 'true'; for n in 1 2 3 4 5 6 7 8; do recreate "$n" "$C1" "d='$T/cc'; mkdir -p \$d; touch \$d/\$\$; ls \$d | wc -l >> '$T/peak.log'; sleep 1; rm -f \$d/\$\$"; done; rm -rf "${T:?}/cc" "${T:?}/peak.log"; bash "$tool" --repo "$W" --sha "$C2" --apply --jobs "$j" >/dev/null 2>&1; sort -n "$T/peak.log" | tail -1; }  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
expect "P10b --jobs 1 peak concurrency is 1" 1 "$(pk 1)"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
expect "P10b --jobs 2 peak concurrency is 2" 2 "$(pk 2)"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
m=$(pk 8); [ "${m:-0}" -ge 3 ] && r=1 || r=0; expect "P10b --jobs 8 runs several at once (peak $m)" 1 "$r"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
# P11 (N1) alias: two declared URLs name ONE repository (symlink); the concurrent loser is rejected but the sha landed -> rc 0 via the sequential retry
A="$T/w2"; git clone -q "$W" "$A"; git -C "$A" remote remove origin
mkalias() { local d="${T:?}/ua.git"; rm -rf "${d:?}" "${T:?}/ub.git"; git init -q --bare -b main "$d"; git -C "$W" push -q "$d" "$C1:refs/heads/main"; printf '#!/bin/sh\nsleep 1\n' > "$d/hooks/pre-receive"; chmod +x "$d/hooks/pre-receive"; ln -s "$d" "$T/ub.git"; git -C "$A" remote remove ra 2>/dev/null; git -C "$A" remote remove rb 2>/dev/null; git -C "$A" remote add ra "$d"; git -C "$A" remote add rb "$T/ub.git"; }  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
aliasrun() { local tool="$1"; mkalias; bash "$tool" --repo "$A" --sha "$C2" --apply --jobs 8 >"$T/alias.out" 2>&1; echo "rc=$? tip=$(git -C "$T/ua.git" rev-parse main)"; }
for i in 1 2 3; do expect "P11 alias run $i: rc 0 and the sha landed" "rc=0 tip=$C2" "$(aliasrun "$P")"; done
grep -q '^RETRY' "$T/alias.out" && r=1 || r=0; expect "P11 the loser is reported RETRY (retry accepted)" 1 "$r"
# P12 (N1) a genuinely rejecting remote still refuses after the retry: rc 1, BLOCKED, hook ran twice, nothing landed
setup 'true' 'true'; recreate 5 "$C1" "echo hit >> '$T/rej.log'; echo REFUSED-BY-HOOK >&2; exit 1"; recreate 7 "$C1" ''; rm -f "$T/rej.log"
o=$(bash "$P" --repo "$W" --sha "$C2" --apply 2>&1); rc=$?
expect "P12a real refusal stays rc 1 after the retry" 1 "$rc"
printf '%s' "$o" | grep -q "^BLOCKED .*u5.git.*REFUSED-BY-HOOK" && r=1 || r=0; expect "P12b refusing upstream still BLOCKED" 1 "$r"
expect "P12c the refusing hook saw exactly the first push and ONE retry" 2 "$(wc -l < "$T/rej.log")"
[ "$(tip 5)" = "$C1" ] && r=1 || r=0; expect "P12d refused upstream unchanged (never forced)" 1 "$r"
# P13 (R3-1) signals during the RETRY phase: u5 refuses the wave push (1st hook call), then its retry runs slowly (2nd call sleeps 6 s and would ACCEPT)
retrysig() { # retrysig TOOL SIG [TIMEOUT] -> "rc=N landed5=K alive=A leftover=L"
  local tool="$1" sig="$2" td tp rc l5 alive leftover
  td=$(mktemp -d "${T:?}/rsigtmp.XXXXXX"); setup 'true' 'true'; rm -f "$T/cnt5"
  recreate 5 "$C1" "n=\$(cat '$T/cnt5' 2>/dev/null || echo 0); echo \$((n+1)) > '$T/cnt5'; if [ \$n = 0 ]; then echo REF >&2; exit 1; fi; sleep 6; exit 0"; recreate 7 "$C1" ''  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  TMPDIR="$td" python3 -I -c 'import os,signal,sys; signal.signal(signal.SIGINT,signal.SIG_DFL); os.execvp("bash",["bash"]+sys.argv[1:])' "$tool" --repo "$W" --sha "$C2" --apply --jobs 8 --push-timeout "${3:-60}" >/dev/null 2>&1 & tp=$!  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  sleep 3; kill -"$sig" "$tp" 2>/dev/null; wait "$tp" 2>/dev/null; rc=$?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  alive=$(pgrep -fc "git -C $W push $T/u5.git" || true); sleep 9; [ "$(tip 5)" = "$C2" ] && l5=1 || l5=0  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
  leftover=$(ls -A "$td" | wc -l); echo "rc=$rc landed5=$l5 alive=$alive leftover=$leftover"; }
for sg in TERM INT HUP; do expect "P13 retry-phase $sg: rc 130, push stopped, sha not landing after exit, no push process alive, empty TMPDIR" "rc=130 landed5=0 alive=0 leftover=0" "$(retrysig "$P" $sg)"; done
# P14 (R3-4/R3-3) a hanging RETRY is bounded by the push timeout: TIMEOUT line, rc 1, well under the hook's 30 s
setup 'true' 'true'; rm -f "$T/cnt5"; recreate 5 "$C1" "n=\$(cat '$T/cnt5' 2>/dev/null || echo 0); echo \$((n+1)) > '$T/cnt5'; if [ \$n = 0 ]; then echo REF >&2; exit 1; fi; sleep 30; exit 0"; recreate 7 "$C1" ''  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
retryhang() { local a b o rc; a=$(now); o=$(bash "$1" --repo "$W" --sha "$C2" --apply --push-timeout 2 2>&1); rc=$?; b=$(now); local el; el=$(echo "$b - $a" | bc); printf '%s' "$o" | grep -q "^TIMEOUT .*u5.git" && t=1 || t=0; [ "$(echo "$el < 15" | bc)" = 1 ] && q=1 || q=0; echo "rc=$rc timeout=$t quick=$q"; }  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
expect "P14 hanging retry: TIMEOUT line, rc 1, finished in <15 s" "rc=1 timeout=1 quick=1" "$(retryhang "$P")"
# P15 (R3-2) --help prints the whole header (line 2 up to and including the Classification line) and exits 0
exp=$(sed -n '2,/^# Classification/p' "$P"); got=$(bash "$P" --help); rc=$?
expect "P15a --help rc 0" 0 "$rc"; [ "$got" = "$exp" ] && [ "$(printf '%s\n' "$got" | tail -1 | cut -c1-16)" = "# Classification" ] && r=1 || r=0; expect "P15b --help prints the whole header incl. the last (Classification) line" 1 "$r"
printf '%s' "$got" | grep -q "SAFETY" && printf '%s' "$got" | grep -q "^# Classification" && r=1 || r=0; expect "P15c --help contains the SAFETY block and the classification" 1 "$r"
# X paired mutations: a mutant of the tool must make the test's own expectations fail
mkmut() { sed -E "$2" "$P" > "$T/$1.sh"; sed -i 's#^HERE=.*#HERE='"$(dirname "$P")"'#' "$T/$1.sh"; cmp -s "$P" "$T/$1.sh" && return 1; return 0; }
mkmut x1 's#push "\$url" "\$SHA:#push -f "$url" "+$SHA:#'; expect "X1 mutant differs from the tool" 0 $?
FRE='push.*(--force|force-with-lease|--mirror|--no-verify|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|["'"'"'[:space:]]\+|:\+)'
grep -nE "$FRE" "$T/x1.sh" | grep -vE '^[0-9]+:[[:space:]]*#' >/dev/null && r=1 || r=0; expect "X1 the P4 force regex flags the force-push mutant (P4 would FAIL)" 1 "$r"
# X3/X4 (F9) reviewer mutants: off-by-one throttle and a TIMEOUT that no longer counts as a refusal must be caught
mkmut x3 's#-ge "\$JOBS"#-gt "$JOBS"#'; expect "X3 off-by-one mutant differs" 0 $?
expect "X3 mutant runs 2 at once under --jobs 1 (P10b would FAIL)" 2 "$(pk 1 "$T/x3.sh")"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
mkmut x4 '/124\|137\)/ s#; BLOCK=1;;#;;#'; expect "X4 mutant differs" 0 $?
setup 'true' 'true'; recreate 3 "$C1" ''; printf '#!/bin/sh\nsleep 8\n' > "$T/u3.git/hooks/post-receive"; chmod +x "$T/u3.git/hooks/post-receive"; recreate 5 "$C1" ''; recreate 7 "$C1" ''
bash "$T/x4.sh" --repo "$W" --sha "$C2" --apply --push-timeout 3 >/dev/null 2>&1; expect "X4 TIMEOUT-ignoring mutant returns 0 on landed-then-timeout (P10a would FAIL)" 0 $?
setup 'true' 'true'; recreate 5 "$C1" 'exit 1'
mkmut x2 's#^exit "\$rc2"#exit 0#'; expect "X2 mutant differs from the tool" 0 $?
bash "$T/x2.sh" --repo "$W" --sha "$C2" --apply >/dev/null 2>&1; expect "X2 refusal-ignoring mutant returns 0 though u5/u7 pending (P1a would FAIL)" 0 $?
# X5 (N1) no-retry mutant: must fail P11/P12 expectations
mkmut x5 's#case "\$prc" in 0\|124\|137\) ;; \*\)#case "$prc" in *) ;; *)#'; expect "X5 no-retry mutant differs" 0 $?
expect "X5 no-retry mutant fails the alias case (P11 would FAIL)" "rc=1 tip=$C2" "$(aliasrun "$T/x5.sh")"
setup 'true' 'true'; recreate 5 "$C1" "echo hit >> '$T/rej.log'; exit 1"; rm -f "$T/rej.log"; bash "$T/x5.sh" --repo "$W" --sha "$C2" --apply >/dev/null 2>&1
expect "X5 no-retry mutant: hook sees one push only (P12c would FAIL)" 1 "$(wc -l < "$T/rej.log")"
# X6 (N2) signal mutants: no forwarding in one(), INT dropped from the main trap, pid>1 guard dropped
mkmut x6 '/trap .kill -TERM "\$tp" 2>\/dev\/null. TERM INT HUP/d'; expect "X6 no-forwarding mutant differs" 0 $?
r=$(sigrun "$T/x6.sh" TERM); [ "$r" != "rc=130 landed=0 leftover=0" ] && r=1 || r=0; expect "X6 no-forwarding mutant killed by P7" 1 "$r"
mkmut x7 "s#exit 130' INT TERM HUP#exit 130' TERM HUP#"; expect "X7 INT-dropped mutant differs" 0 $?
r=$(sigrun "$T/x7.sh" INT); [ "$r" != "rc=130 landed=0 leftover=0" ] && r=1 || r=0; expect "X7 INT-dropped mutant killed by P7" 1 "$r"
mkmut x8 's#\[ "\$p" -gt 1 \] \&\& ##'; expect "X8 pid-guard-dropped mutant differs" 0 $?
grep -q '\[ "\$p" -gt 1 \]' "$P" && ! grep -q '\[ "\$p" -gt 1 \]' "$T/x8.sh" && r=1 || r=0; expect "X8 pid>1 guard present in the tool, absent in the mutant (static check: a pid <= 1 cannot be injected safely)" 1 "$r"
# X9 (R3-1) trap reset before the retry phase (the round-3 defect): must be killed by P13
mkmut x9 's#^  PIDS=\(\)  \#.*#  PIDS=(); trap - INT TERM HUP#'; expect "X9 trap-reset mutant differs" 0 $?
r=$(retrysig "$T/x9.sh" TERM); [ "$r" != "rc=130 landed5=0 alive=0 leftover=0" ] && r=1 || r=0; expect "X9 trap-reset mutant killed by P13 (TERM)" 1 "$r"
# X10 (R3-3, round-3 mutant R5) retry/push without the time limit: must be killed by P14
mkmut x10 's#timeout -k 5 "\$PTO" ##'; expect "X10 no-timeout mutant differs" 0 $?
setup 'true' 'true'; rm -f "$T/cnt5"; recreate 5 "$C1" "n=\$(cat '$T/cnt5' 2>/dev/null || echo 0); echo \$((n+1)) > '$T/cnt5'; if [ \$n = 0 ]; then echo REF >&2; exit 1; fi; sleep 30; exit 0"; recreate 7 "$C1" ''  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
r=$(retryhang "$T/x10.sh"); [ "$r" != "rc=1 timeout=1 quick=1" ] && r=1 || r=0; expect "X10 no-timeout mutant killed by P14" 1 "$r"
# X11 (R3-2) a hard-coded --help range that misses the header tail: must be killed by P15
mkmut x11 "s#sed -n '2,/\^\# Classification/p'#sed -n '2,18p'#"; expect "X11 help-range mutant differs" 0 $?
got=$(bash "$T/x11.sh" --help); [ "$got" != "$exp" ] && r=1 || r=0; expect "X11 help-range mutant killed by P15" 1 "$r"
echo "RESULT pass=$PASS fail=$FAIL"; [ "$FAIL" = 0 ]
