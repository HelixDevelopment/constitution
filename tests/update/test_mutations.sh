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
mutate no_autostash dirty_autostash 'rebase --autostash --rebase-merges "$TARGET" 2>&1' 'rebase --rebase-merges "$TARGET" 2>&1'
mutate pushes no_push 'out=$(g "$d" -c rebase.updateRefs=false rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?' 'out=$(g "$d" -c rebase.updateRefs=false rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?; g "$d" push "$TARGET_REMOTE" "HEAD:refs/heads/$TARGET_BRANCH" >/dev/null 2>&1'
mutate no_abort conflict 'local abort_out; abort_out=$(g "$d" rebase --abort 2>&1); local arc=$?' 'local abort_out; abort_out="skipped"; local arc=0'
mutate no_lock lock 'flock -n 9 || return 4' 'true'
mutate dry_run_fetches dry_run 'if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      out=$(gn "$d" fetch' 'if [ "$NOFETCH" = 0 ]; then
      out=$(gn "$d" fetch'
mutate leaks_userinfo sanitiser "-e 's#(://)[^/@[:space:]]*@#\\1#g'" "-e 's#NOPE#NOPE#g'"
# review round 1: the reviewer's surviving mutants MA..MD and one mutation per fix (F0..F14)
mutate MA_abort_restore_unverified abort_unrestored '[ "$arc" -eq 0 ] && [ "$post" = "$pre" ] && [ "$sc_post" = "$sc_pre" ] && ! op_in_progress "$d" >/dev/null || restored=0' 'true || restored=0'
mutate MB_third_dirty_guard third_move 'if [ -n "$dirty" ]; then rec "$rel" SKIPPED "third-party: local changes present' 'if false; then rec "$rel" SKIPPED "third-party: local changes present'
mutate MC_third_diverged_guard third_move 'if ! g "$d" merge-base --is-ancestor "$pre" "$pinned" 2>/dev/null; then' 'if false; then'
mutate MD_index_lock_skip index_lock 'if index_locked "$d"; then rec' 'if false; then rec'
mutate F0_merge_verify_removed merge_evil 'if [ -z "$expect" ] || [ "$ptree" != "$expect" ]; then' 'if false; then'
mutate F0_no_merge_tree_fallback merge_nomergetree 'if ! merge_tree_ok "$d"; then' 'if false; then'
mutate F1_hook_ignores_conflict hook_conflict 'if [ "$UPD_C_CF" -gt 0 ]; then
        say "  scripts/post_update_hook.sh NOT run' 'if false; then
        say "  scripts/post_update_hook.sh NOT run'
mutate F2_detached_rebased_into_copies detached_pushed 'if [ "$unp" -ne "$ahead" ]; then' 'if false; then'
mutate F3_update_refs_not_disabled update_refs '-c rebase.updateRefs=false rebase --autostash' 'rebase --autostash'
mutate F4_ambient_project_root hook_env 'unset PROJECT_ROOT CONST_DIR' 'true'
mutate F5_third_party_initialised init_policy 'if [ "$INITTP" = 0 ] && [ "$mthird" = true ]; then' 'if false; then'
mutate F5_recursive_init_ignored init_policy 'if [ "$INITTP" = 0 ] && [ "$norec" = 1 ]; then' 'if false; then'
mutate F6_git_not_sigint_immune sigint '( trap '\'''\'' INT; exec 9>&-; exec "${GITENV[@]}" "${GBASE[@]}" -C "$d" "$@" )' '( exec 9>&-; exec "${GITENV[@]}" "${GBASE[@]}" -C "$d" "$@" )'
mutate F7_first_remote_wins remote_ahead 'if g "$d" merge-base --is-ancestor "${refs[$best]}" "${refs[$i]}" 2>/dev/null; then' 'if false; then'
mutate F8_ssh_config_overridden ssh_config '[ -n "$(g "$1" config --get core.sshCommand 2>/dev/null)" ] && return 1' 'true'
mutate F9_lock_fd_inherited lock_fd '( trap '\'''\'' INT; exec 9>&-; exec "${GITENV[@]}" "${GBASE[@]}" -C "$d" "$@" )' '( trap '\'''\'' INT; exec "${GITENV[@]}" "${GBASE[@]}" -C "$d" "$@" )'
mutate F10_empty_lock_dir_forever lock_fallback 'elif [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then' 'elif false; then'
mutate F11_checkout_without_HEAD recovery_cmds 'checkout HEAD --$f' 'checkout --$f'
mutate F12_classify_by_remotes classify 'is_own_url "$u"; then skind=own' 'is_own_url "$u $(g "$sabs" remote get-url fork 2>/dev/null)"; then skind=own'
mutate F12_substring_match own_match 'case "/$up/" in *"/$pn/"*) return 0 ;; esac' 'case "$up" in *"$pn"*) return 0 ;; esac'
mutate F13_older_pin_not_flagged pointer_advice 'if g "$cd" merge-base --is-ancestor "$newf" "$oldf" 2>/dev/null; then adv=' 'if false; then adv='
mutate F13_unpushed_not_flagged pointer_advice 'if [ -z "$adv" ] && [ -n "$(g "$cd" rev-list -n1 "$newf" --not --remotes 2>/dev/null)" ]; then' 'if false; then'
mutate F14_watchdog_kill_not_timeout no_timeout 'case "$rc" in 137|143) rc=124 ;; esac' 'true'
finish
