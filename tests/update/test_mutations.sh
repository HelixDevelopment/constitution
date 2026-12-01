#!/usr/bin/env bash
# tests/update/test_mutations.sh — paired §1.1 mutations: each key guarantee of scripts/update.sh is broken in a
# COPY of the script and the scenario that guards it MUST then fail. A mutation that does not change the copy,
# or a scenario that still passes, is itself a failure of this suite.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; T_NAME=update-mutations; T_QUIET=1
. "$HERE/common.inc"; . "$HERE/scenarios.inc"
set +e
REAL="$UPDATE_SH"; MD=$(mktemp -d "${TMPDIR:-/tmp}/updmut.XXXXXX"); SANDBOXES+=("$MD")
mutate() { # name scenario python-replace-old python-replace-new
  local name="$1" scen="$2" old="$3" new="$4" f="$MD/$1.sh"
  python3 -I - "$REAL" "$f" "$old" "$new" <<'PY'
import sys
s=open(sys.argv[1]).read(); old=sys.argv[3]; i=0
while True:
    i=s.find(old,i)
    if i<0: sys.exit(3)
    ls=s.rfind("\n",0,i)+1
    if not s[ls:i].lstrip().startswith("#"): break   # never mutate a comment
    i+=1
open(sys.argv[2],"w").write(s[:i]+sys.argv[4]+s[i+len(old):])
PY
  [ $? -eq 0 ] || { nok "mutation $name: pattern not found in script (stale mutation)"; return; }
  local before=$T_FAIL; UPDATE_SH="$f"; T_QUIET=1
  ( T_FAIL=0; T_PASS=0; "sc_$scen" >/dev/null 2>&1; [ "$T_FAIL" -gt 0 ] ) && ok "mutation $name: scenario '$scen' FAILS under the mutation (guard is load-bearing)" || nok "mutation $name: scenario '$scen' still passes (guard is decoration)"
  UPDATE_SH="$REAL"
}
# control: the unmutated script passes the scenarios used below
for s in dirty_autostash no_push conflict lock dry_run no_secrets sanitiser; do
  ( T_FAIL=0; "sc_$s" >/dev/null 2>&1; [ "$T_FAIL" -eq 0 ] ) && ok "control: '$s' passes unmutated" || nok "control: '$s' fails unmutated"
done
mutate no_autostash dirty_autostash 'rebase --autostash --rebase-merges' 'rebase --rebase-merges'
mutate pushes no_push 'out=$(g "$d" rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?' 'out=$(g "$d" rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?; g "$d" push "$TARGET_REMOTE" "HEAD:refs/heads/$TARGET_BRANCH" >/dev/null 2>&1'
mutate no_abort conflict 'local abort_out; abort_out=$(g "$d" rebase --abort 2>&1); local arc=$?' 'local abort_out; abort_out="skipped"; local arc=0'
mutate no_lock lock 'flock -n 9 || return 4' 'true'
mutate dry_run_fetches dry_run 'if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      out=$(gn "$d" fetch' 'if [ "$NOFETCH" = 0 ]; then
      out=$(gn "$d" fetch'
mutate leaks_userinfo sanitiser "-e 's#(://)[^/@[:space:]]*@#\\1#g'" "-e 's#NOPE#NOPE#g'"
finish
