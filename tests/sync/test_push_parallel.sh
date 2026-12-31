#!/usr/bin/env bash
# tests/sync/test_push_parallel.sh -- S10: parallel, time-limited, resumable, never-forced push_all_upstreams.sh.
# Local bare remotes only (temp dir); no network; no real remote is ever touched. Cases P1..P6 + paired mutations X1/X2.
# Eight upstreams: u3 slow (hook sleeps past the limit), u5 refusing, u7 diverged, the rest fast-forwardable (1 s hook).
# Cases P7 (F1 signal), P8 (F2 git-env), P9 (F4-F6 option values), P10 (F9 landed-then-timeout, peak concurrency).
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

# P7 (F1) interrupt: signalling the tool terminates its background pushes; no upstream receives the sha afterwards
setup 'sleep 6' 'sleep 6'; recreate 5 "$C1" 'sleep 6'; recreate 7 "$C1" 'sleep 6'  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
bash "$P" --repo "$W" --sha "$C2" --apply --jobs 8 --push-timeout 60 >/dev/null 2>&1 & tp=$!  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
sleep 2; kill -TERM "$tp" 2>/dev/null; wait "$tp" 2>/dev/null; rc=$?  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
[ "$rc" != 0 ] && r=1 || r=0; expect "P7a interrupted tool exits non-zero" 1 "$r"
sleep 9; ok=1; for n in 1 2 3 4 5 6 7 8; do [ "$(tip $n)" = "$C2" ] && ok=0; done; expect "P7b no upstream received the sha after the interrupt window" 1 "$ok"  # host-limit: test-fixture S10 test parameter, not a host-capacity limit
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
echo "RESULT pass=$PASS fail=$FAIL"; [ "$FAIL" = 0 ]
