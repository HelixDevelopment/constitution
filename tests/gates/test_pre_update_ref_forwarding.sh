#!/usr/bin/env bash
# tests/gates/test_pre_update_ref_forwarding.sh -- the consumer post-update path hands the validated pre-update commit to the
# CM-HOST-LIMITS-DERIVED gate as --pre-update-ref (review m1m2 round 2, R2-2).
#   The gate no longer reads CONSTITUTION_UPDATE_OLD_REF (round-1 F1: an ambient variable must not widen the base). A consumer update
#   (`git submodule update`: HEAD == trunk, no ORIG_HEAD) then compared the tree with itself and the sweep went BLIND (an ERROR in
#   post_update_hook.sh). Seam: post_update_hook.sh STEP 5e validates the range (both ids full hex and real commits) and passes
#   `--pre-update-ref <old>` to verify-all-constitution-rules.sh; the sweep forwards it ONLY to registry rows whose args column
#   carries the token @PRE_UPDATE_REF@ (the token and its flag are dropped when no value was given).
# REAL scripts (sweep, hook, gate, git); the only stubs are recorders standing in for the OTHER checks of the sweep/hook (gate-logic
# tests, §11.4.289(C)(2)).
#   A1..A3 sweep forwarding     A4 real registry row declares the token    N1 control needle (recorder ran)
#   B1..B3 hook forwarding (env valid / absent / not a commit)
#   C1..C3 consumer-shaped fixture (HEAD == trunk, no ORIG_HEAD, env set): gate alone BLIND; with the flag PASS; through the real sweep row PASS;
#          C4 the ambient variable alone still does not widen the base
#   M1..M3 paired mutants: hook drops the flag / sweep stops substituting / sweep forwards the token unconditionally
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _v in $(compgen -e); do case "$_v" in GIT_*) unset "$_v" ;; esac; done
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; : "${sb:?}"; trap 'rm -rf -- "${sb:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass+1)); echo "PASS $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
HEX40='^[0-9a-f]{40}$'
# --- consumer-shaped fixture: A then B (HEAD, main), no ORIG_HEAD
fx="$sb/fx"; mkdir -p "$fx/scripts" "$fx/config/host_limits"
git -C "$fx" init -q -b main
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
printf '# host-limit-control-needle: timeout 7 (corpus walk control)\n' >"$fx/scripts/control.sh"; printf 'x=2\n' >"$fx/scripts/a.sh"; : >"$fx/config/host_limits/baseline.tsv"
git -C "$fx" add -A; git -C "$fx" commit -q -m A; A="$(git -C "$fx" rev-parse HEAD)"
printf 'x=3\n' >"$fx/scripts/a.sh"; git -C "$fx" commit -q -am B; B="$(git -C "$fx" rev-parse HEAD)"
git -C "$fx" rev-parse -q --verify ORIG_HEAD >/dev/null 2>&1 && echo "setup error: ORIG_HEAD exists"
# --- a root for the sweep with a recorder gate; registry row args come from the argument
mksweep() { # <dir> <row-args> ; copies the REAL sweep and its libs
  local d="$1"; mkdir -p "$d/scripts/lib" "$d/scripts/gates" "$d/config"
  cp "$src/scripts/verify-all-constitution-rules.sh" "$d/scripts/"; cp "$src"/scripts/lib/constitution_rule_audits.sh "$src"/scripts/lib/gate_timing_store.sh "$d/scripts/lib/" 2>/dev/null
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >"$PWD/argv.txt"\nexit 0\n' >"$d/scripts/gates/stub.sh"
  printf '# check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nSTUB-PRE\t§test\tgate\tscripts/gates/stub.sh\t-\tstub\t%s\n' "$2" >"$d/config/constitution_rules_sweep.tsv"
  : >"$d/config/constitution_rules_sweep_exceptions.tsv"
}
sweep() { local d="$1"; shift; (cd "$d" && env -i PATH=/usr/bin:/bin HOME="$sb" bash scripts/verify-all-constitution-rules.sh --root "$d" --only STUB-PRE --timing-store off --quiet "$@" 2>&1); }
mksweep "$sb/s1" '--pre-update-ref @PRE_UPDATE_REF@'
o1="$(sweep "$sb/s1" --pre-update-ref "$A")"; r1=$?
[ "$r1" = 0 ] && [ "$(cat "$sb/s1/argv.txt" 2>/dev/null)" = "--pre-update-ref $A" ]; chk $? "A1 sweep --pre-update-ref <id>: the row's gate receives exactly '--pre-update-ref <id>'"
rm -f "$sb/s1/argv.txt"; o2="$(sweep "$sb/s1")"; r2=$?
[ "$r2" = 0 ] && [ -e "$sb/s1/argv.txt" ] && [ -z "$(tr -d ' \n' <"$sb/s1/argv.txt")" ]; chk $? "A2 sweep without the flag: token and its flag dropped (gate receives no arguments, no literal @PRE_UPDATE_REF@)"
sweep "$sb/s1" --pre-update-ref 'abc' >/dev/null; r3=$?
[ "$r3" = 4 ]; chk $? "A3 sweep --pre-update-ref with a non-id value: usage error rc 4, nothing run"
awk -F'\t' '$1=="CM-HOST-LIMITS-DERIVED"{print $7}' "$src/config/constitution_rules_sweep.tsv" | grep -qx -- '--pre-update-ref @PRE_UPDATE_REF@'; chk $? "A4 the real registry row of CM-HOST-LIMITS-DERIVED declares '--pre-update-ref @PRE_UPDATE_REF@'"
[ -e "$sb/s1/argv.txt" ]; chk $? "N1 control needle: the recorder gate really ran through the sweep"
# --- hook: real post_update_hook.sh against a throwaway constitution dir whose sweep is a recorder
mkhook() { # <dir> <hook-file>
  local c="$1/const" p="$1/proj"; mkdir -p "$c/scripts/gates" "$p"; cp "$2" "$c/scripts/post_update_hook.sh"; echo '# c' >"$c/Constitution.md"
  # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >"%s/sweep_argv.txt"\necho "SWEEP-RESULT|PASS|checks=1|pass=1|fail=0|blind=0|skip=0|timeout=0|store_fail=0"\nexit 0\n' "$1" >"$c/scripts/verify-all-constitution-rules.sh"
  git -C "$c" init -q -b main; git -C "$c" add -A; git -C "$c" commit -q -m a; git -C "$c" commit -q --allow-empty -m b
}
runhook() { local d="$1"; shift; rm -f "$d/sweep_argv.txt"; (cd "$d/proj" && env -i PATH=/usr/bin:/bin HOME="$sb" "$@" CONST_DIR="$d/const" PROJECT_ROOT="$d/proj" bash "$d/const/scripts/post_update_hook.sh" >"$d/hook.out" 2>&1); }
mkhook "$sb/h1" "$src/scripts/post_update_hook.sh"
o="$(git -C "$sb/h1/const" rev-parse HEAD~1)"; n="$(git -C "$sb/h1/const" rev-parse HEAD)"
runhook "$sb/h1" CONSTITUTION_UPDATE_OLD_REF="$o" CONSTITUTION_UPDATE_NEW_REF="$n"
grep -q -- "--pre-update-ref $o" "$sb/h1/sweep_argv.txt" 2>/dev/null; chk $? "B1 hook with a valid range: the sweep receives --pre-update-ref <old commit>"
runhook "$sb/h1"
[ -e "$sb/h1/sweep_argv.txt" ] && ! grep -q -- '--pre-update-ref' "$sb/h1/sweep_argv.txt"; chk $? "B2 hook without the range variables: no --pre-update-ref (the sweep still ran)"
runhook "$sb/h1" CONSTITUTION_UPDATE_OLD_REF="$(printf '0%.0s' $(seq 40))" CONSTITUTION_UPDATE_NEW_REF="$n"
[ -e "$sb/h1/sweep_argv.txt" ] && ! grep -q -- '--pre-update-ref' "$sb/h1/sweep_argv.txt"; chk $? "B3 hook with an id that is not a commit: not forwarded"
# --- the consumer-shaped fixture with the REAL gate
GATE="$src/scripts/gates/cm_host_limits_derived.sh"
g0="$(env -i PATH=/usr/bin:/bin HOME="$sb" CONSTITUTION_UPDATE_OLD_REF="$A" bash "$GATE" --root "$fx" 2>&1)"; c0=$?
[ "$c0" = 2 ] && echo "$g0" | grep -q 'VERDICT: BLIND' && echo "$g0" | grep -q 'BASE-IS-HEAD'; chk $? "C1 gate with no flag, HEAD == trunk, no ORIG_HEAD, ambient CONSTITUTION_UPDATE_OLD_REF set: BLIND (the variable is not read)"
g1="$(env -i PATH=/usr/bin:/bin HOME="$sb" bash "$GATE" --root "$fx" --pre-update-ref "$A" 2>&1)"; c1=$?
[ "$c1" = 0 ] && echo "$g1" | grep -q 'VERDICT: PASS' && echo "$g1" | grep -q "pre-update commit(s) $A"; chk $? "C2 gate with --pre-update-ref <A>: PASS with a real comparison (base widened to A)"
# C3: through the real sweep row: the real row args, a wrapper runner that points the real gate at the fixture
mkdir -p "$sb/s2/scripts/gates" "$sb/s2/scripts/lib" "$sb/s2/config"
cp "$src/scripts/verify-all-constitution-rules.sh" "$sb/s2/scripts/"; cp "$src"/scripts/lib/constitution_rule_audits.sh "$src"/scripts/lib/gate_timing_store.sh "$sb/s2/scripts/lib/" 2>/dev/null
printf '#!/usr/bin/env bash\nexec bash "%s" --root "%s" "$@"\n' "$GATE" "$fx" >"$sb/s2/scripts/gates/wrap.sh"
realargs="$(awk -F'\t' '$1=="CM-HOST-LIMITS-DERIVED"{print $7}' "$src/config/constitution_rules_sweep.tsv")"
printf '# h\nSTUB-PRE\t§test\tgate\tscripts/gates/wrap.sh\t-\tstub\t%s\n' "$realargs" >"$sb/s2/config/constitution_rules_sweep.tsv"; : >"$sb/s2/config/constitution_rules_sweep_exceptions.tsv"
s_with="$(cd "$sb/s2" && env -i PATH=/usr/bin:/bin HOME="$sb" bash scripts/verify-all-constitution-rules.sh --root "$sb/s2" --only STUB-PRE --timing-store off --pre-update-ref "$A" 2>&1)"
s_without="$(cd "$sb/s2" && env -i PATH=/usr/bin:/bin HOME="$sb" bash scripts/verify-all-constitution-rules.sh --root "$sb/s2" --only STUB-PRE --timing-store off 2>&1)"
echo "$s_with" | grep -q '^SWEEP|STUB-PRE|PASS|' && echo "$s_without" | grep -q '^SWEEP|STUB-PRE|BLIND|'; chk $? "C3 real sweep row + real gate on the consumer-shaped fixture: PASS with the flag, BLIND without it"
c4="$(env -i PATH=/usr/bin:/bin HOME="$sb" CONSTITUTION_UPDATE_OLD_REF="$A" CONSTITUTION_UPDATE_NEW_REF="$B" bash "$GATE" --root "$fx" 2>&1)"; c4r=$?
[ "$c4r" = 2 ]; chk $? "C4 both range variables in the ambient environment, no flag: still BLIND (the variable alone never widens the base)"
# --- paired mutants
cp "$src/scripts/post_update_hook.sh" "$sb/hook_m1.sh"
python3 -I - "$sb/hook_m1.sh" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
t = re.sub(r'(?m)^.*--pre-update-ref.*\n', '', s)
assert t != s; open(p, 'w').write(t)
PY
chk $? "M0a mutant M1 built (the hook's --pre-update-ref lines removed)"
mkhook "$sb/h2" "$sb/hook_m1.sh"; o2="$(git -C "$sb/h2/const" rev-parse HEAD~1)"; n2="$(git -C "$sb/h2/const" rev-parse HEAD)"
runhook "$sb/h2" CONSTITUTION_UPDATE_OLD_REF="$o2" CONSTITUTION_UPDATE_NEW_REF="$n2"
! grep -q -- '--pre-update-ref' "$sb/h2/sweep_argv.txt" 2>/dev/null; chk $? "M1 paired mutant (hook drops the flag): B1 would FAIL"
mksweep "$sb/s3" '--pre-update-ref @PRE_UPDATE_REF@'
python3 -I - "$sb/s3/scripts/verify-all-constitution-rules.sh" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
t = s.replace('PRE_UPDATE_REF', 'PRE_UPDATE_REF_X', s.count('PRE_UPDATE_REF')) if False else re.sub(r'(?m)^.*\$\{args//@PRE_UPDATE_REF@/.*\n', '', s)
assert t != s; open(p, 'w').write(t)
PY
chk $? "M0b mutant M2 built (the sweep's token substitution removed)"
sweep "$sb/s3" --pre-update-ref "$A" >/dev/null
! grep -qx -- "--pre-update-ref $A" "$sb/s3/argv.txt" 2>/dev/null; chk $? "M2 paired mutant (sweep stops substituting): A1 would FAIL"
mksweep "$sb/s4" '--pre-update-ref @PRE_UPDATE_REF@'
python3 -I - "$sb/s4/scripts/verify-all-constitution-rules.sh" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
t = s.replace('${args//--pre-update-ref @PRE_UPDATE_REF@/}', '${args}')
assert t != s; open(p, 'w').write(t)
PY
chk $? "M0c mutant M3 built (the sweep's token drop removed)"
sweep "$sb/s4" >/dev/null
grep -q '@PRE_UPDATE_REF@' "$sb/s4/argv.txt" 2>/dev/null; chk $? "M3 paired mutant (token forwarded literally when no value): A2 would FAIL"
echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" = 0 ]
