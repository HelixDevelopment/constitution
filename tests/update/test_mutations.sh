#!/usr/bin/env bash
# tests/update/test_mutations.sh — paired §1.1 mutations: each key guarantee of scripts/update.sh is broken in a
# COPY of the script and the scenario that guards it MUST then fail. A mutation that does not change the copy,
# or a scenario that still passes, is itself a failure of this suite.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; T_NAME=update-mutations; T_QUIET=1
. "$HERE/common.inc"; . "$HERE/scenarios.inc"
set +e
REAL="$UPDATE_SH"; MD=$(mktemp -d "${TMPDIR:-/tmp}/updmut.XXXXXX"); SANDBOXES+=("$MD")
mutate() { # name scenario old new [old2 new2 …] — every pair is replaced (first non-comment occurrence) in a copy
  local name="$1" scen="$2" f="$MD/$1.sh"; shift 2
  python3 -I - "$REAL" "$f" "$@" <<'PY'
import sys
s=open(sys.argv[1]).read(); a=sys.argv[3:]
for k in range(0,len(a),2):
    old,new=a[k],a[k+1]; i=0
    while True:
        i=s.find(old,i)
        if i<0: sys.exit(3)
        ls=s.rfind("\n",0,i)+1
        if not s[ls:i].lstrip().startswith("#"): break   # never mutate a comment
        i+=1
    s=s[:i]+new+s[i+len(old):]
open(sys.argv[2],"w").write(s)
PY
  [ $? -eq 0 ] || { nok "mutation $name: pattern not found in script (stale mutation)"; return; }
  cmp -s "$REAL" "$f" && { nok "mutation $name: the copy is unchanged"; return; }
  UPDATE_SH="$f"; T_QUIET=1
  # the scenario runs in a subshell, whose sandboxes the parent's cleanup never sees (a subshell does not run the parent's
  # EXIT trap and its SANDBOXES list is its own copy): it starts from an empty list and removes its own sandboxes itself
  if ( T_FAIL=0; T_PASS=0; SANDBOXES=(); "sc_$scen" >/dev/null 2>&1; r=$T_FAIL; cleanup_all; [ "$r" -gt 0 ] ); then
    ok "mutation $name: scenario '$scen' FAILS under the mutation (killed)"; M_KILLED=$((M_KILLED+1))
  else
    nok "mutation $name: scenario '$scen' still passes (SURVIVED)"; M_SURVIVED="$M_SURVIVED $name"
  fi
  UPDATE_SH="$REAL"
}
M_KILLED=0; M_SURVIVED=""
# control: the unmutated script passes every scenario used below (the set is read from this file's mutate lines)
CTRL=$(sed -nE 's/^mutate [A-Za-z0-9_]+ ([a-z_0-9]+) .*/\1/p' "${BASH_SOURCE[0]}" | sort -u)
for s in $CTRL; do
  ( T_FAIL=0; SANDBOXES=(); "sc_$s" >/dev/null 2>&1; r=$T_FAIL; cleanup_all; [ "$r" -eq 0 ] ) && ok "control: '$s' passes unmutated" || nok "control: '$s' fails unmutated"
done
# ── apply / no-push / lock / dry-run / sanitiser ──
mutate no_autostash dirty_autostash 'out=$(g "$d" stash apply --index "$st" 2>&1) || out=$(g "$d" stash apply "$st" 2>&1); rc=$?' 'out=""; rc=0'
mutate pushes no_push 'apply_result "$d" "$pre" "$result" "$brn" "$stash" "$on"; local arc=$?' 'apply_result "$d" "$pre" "$result" "$brn" "$stash" "$on"; local arc=$?; g "$d" push "$TARGET_REMOTE" "HEAD:refs/heads/$TARGET_BRANCH" >/dev/null 2>&1'
mutate no_lock lock 'flock -n 9 || return 4' 'true'
mutate dry_run_fetches dry_run 'if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      gnx 1 "$d" fetch' 'if [ "$NOFETCH" = 0 ]; then
      gnx 1 "$d" fetch'
mutate leaks_userinfo sanitiser "-e 's#(://)[^/@[:space:]]*@#\\1#g'" "-e 's#NOPE#NOPE#g'"
# ── verify-before-rewrite (N1a/N2/NM3) ──
mutate VBR_rebase_in_user_tree conflict 'GIT_LFS_SKIP_SMUDGE=1 xg 1 "$VWT" "${rcfg[@]}" rebase --no-autostash' 'GIT_LFS_SKIP_SMUDGE=1 xg 1 "$d" "${rcfg[@]}" rebase --no-autostash'
mutate VBR_no_dirty_check stash_conflict 'if [ "$sarc" -ne 0 ] || [ -n "$files" ]; then' 'if false; then'
mutate VBR_dirty_without_worktree dirty_autostash 'if [ "$cls" = REBASE ] || [ -n "$dirty" ]; then
    VTMP=' 'if [ "$cls" = REBASE ]; then
    VTMP='
mutate VBR_no_collision_check vbr_untracked 'coll=$(untracked_collisions "$d" "$pre" "$result")' 'coll=""'
mutate MA_cas_fail_no_restore abort_unrestored '    ap_drop "$d" "$st" || return 3
    return 2
  fi
  # B: between the move' '    return 2
  fi
  # B: between the move'
# HM_no_head_precheck (precheck removed, CAS kept): with an EMPTY concurrent commit the swap refuses with the same "HEAD
# moved" text, so head_moved cannot tell them apart; a concurrent commit that CHANGES the tree (head_moved_tree) can: without
# the precheck the change check runs first and reports "uncommitted changes appeared" / "changed", never "HEAD moved".
mutate HM_no_head_precheck head_moved_tree '[ "$cur" = "$pre" ] || { AP_MSG="HEAD moved' 'true || { AP_MSG="HEAD moved'
mutate HM_no_precheck_no_cas head_moved '[ "$cur" = "$pre" ] || { AP_MSG="HEAD moved' 'true || { AP_MSG="HEAD moved' \
  'update-ref -m "$5" HEAD "$3" "$4"' 'update-ref -m "$5" HEAD "$3"'
mutate HM_cas_only head_moved_cas 'update-ref -m "$5" HEAD "$3" "$4"' 'update-ref -m "$5" HEAD "$3"'
mutate EVIL_merge_verify_removed merge_evil 'if [ -z "$expect" ] || [ "$ptree" != "$expect" ]; then' 'if false; then'
mutate DV_objects_written dry_verify 'OBJENV=(GIT_OBJECT_DIRECTORY="$VTMP/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$robj")' 'OBJENV=()'
mutate DV_no_verification dry_verify 'if [ "$cls" = REBASE ] || [ -n "$dirty" ]; then
    VTMP=' 'if false; then
    VTMP='
mutate GPG_stop_as_conflict gpg_fail '          if [ -n "$files" ]; then
            fl=' '          if true; then
            fl='
# ── round 3 review: the publish step (apply_result) at every failure exit, a real concurrent writer each (F1, T1-T4) ──
mutate F1_tree_reset_before_cas head_moved_cas 'if ! ap_move "$d" "$brn" "$res" "$pre" "update.sh: onto $on"; then' 'if g "$d" read-tree --reset -u "$pre" >/dev/null 2>&1 && ! ap_move "$d" "$brn" "$res" "$pre" "update.sh: onto $on"; then'
mutate R1_stash_index_dropped staged_split 'out=$(g "$d" stash apply --index "$st" 2>&1) || out=$(g "$d" stash apply "$st" 2>&1); rc=$?' 'out=$(g "$d" stash apply "$st" 2>&1); rc=$?'
mutate R2_changed_check_removed edit_during_check 'ap_same_changes() { g "$1" diff' 'ap_same_changes() { return 0; g "$1" diff'
mutate R2b_recheck_after_move_removed edit_at_cas '  if { [ -n "$st" ] && ! ap_same_changes "$d" "$st"; } || { [ -z "$st" ] && ! ap_clean "$d" "$pre"; }; then' '  if false; then'
mutate ST_store_failure_ignored stash_store_refused '|| { AP_MSG="could not save your uncommitted changes' '|| true || { AP_MSG="could not save your uncommitted changes'
mutate RF_reset_fail_no_restore reset_fails '      ap_restore "$d" "$st" || return 3
      return 2
    fi
  fi' '      return 2
    fi
  fi'
mutate R5_switch_fail_no_restore switch_fails '    ap_restore "$d" "$st" || return 3
    # D: a switch' '    # D: a switch'
mutate R6_switch_fail_no_rollback switch_fails '    ap_back "$d" "$brn" "$pre" "$res" || { [ -n "$st" ] && AP_MSG=' '    true || { [ -n "$st" ] && AP_MSG='
mutate AP_apply_fail_claims_success apply_after_publish 'if [ "$rc" -ne 0 ] || [ -n "$AP_FILES" ]; then [ -n "$AP_FILES" ] ||' 'if false; then [ -n "$AP_FILES" ] ||'
mutate R7_parent_file_collision_ignored parent_file '      [ "${q%/*}" = "$q" ] && break' '      break'
mutate M2_dir_to_file_contents_ignored dir2file "      g \"\$d\" -c core.quotepath=off ls-files -z --others -- \"\$p\" 2>/dev/null | tr '\\0' '\\n'" '      :'
mutate F2_init_over_unpushed_gitdir moved_submodule '      if [ -n "$MGD_RISK" ]; then' '      if false; then'
mutate M1_relative_tmpdir_kept reltmp '    export TMPDIR="$tabs"' '    :'
mutate M1_tmpdir_inside_repo_allowed reltmp 'case "$tabs/" in "$ROOT_ABS"/*)' 'case "$tabs/" in /nonexistent-update-sh/*)'
# ── round 5: signals in the publish step (A), HEAD after the move (B), saved git directory (C), half-way switch (D),
# dry-run init (G1), and the reviewer's round-4 mutants RM1-RM7, RM11, RM12 (H) ──
mutate A_publish_in_main_shell sig_publish '  xrun 0 ap_publish_child "$f" "$@"; rc=$XRC' '  ap_publish "$@"; rc=$?; printf '"'"'AP_MSG=%q\nAP_FILES=%q\n'"'"' "$AP_MSG" "$AP_FILES" >"$f"'
mutate B_window_commit_unchecked publish_window '  if [ "$cur" != "$res" ]; then
    AP_MSG="another git command moved the branch right after' '  if false; then
    AP_MSG="another git command moved the branch right after'
mutate C_gitdir_read_inside gitdir_gone 'mg() { local m="$1"; shift; g / --git-dir="$m" --work-tree=/ "$@"; }' 'mg() { local m="$1"; shift; g "$m" "$@"; }' \
  '    MGD_RISK="its saved git directory $(san "$mgd") exists but' '    : MGD_RISK="its saved git directory $(san "$mgd") exists but'
mutate D_halfway_switch_unreported switch_halfway '    if [ -z "$st" ] && ! ap_clean "$d" "$pre"; then' '    if false; then'
mutate G1_dry_run_skips_gitdir_check moved_submodule_dry '      module_gitdir_check "$d" "$name" "$sabs" "$spin"
      if [ -n "$MGD_RISK" ]; then' '      [ "$DRY" = 1 ] || module_gitdir_check "$d" "$name" "$sabs" "$spin"
      if [ -n "$MGD_RISK" ]; then'
mutate RM1_ap_drop_any_entry theirs_stash 'if [ "$(g "$1" rev-parse -q --verify refs/stash 2>/dev/null)" = "$2" ] && g "$1" stash drop -q >/dev/null 2>&1; then return 0; fi' 'if g "$1" stash drop -q >/dev/null 2>&1; then return 0; fi'
mutate RM12_final_drop_unconditional theirs_stash '    ap_drop "$d" "$st"    # only the entry' '    g "$d" stash drop -q >/dev/null 2>&1    # only the entry'
mutate RM2_old_checkout_dirty_ignored olddirty '    elif [ -n "$st" ]; then' '    elif false; then'
mutate RM3_unpushed_check_fails_open gitdir_unreadable '|| unp="?"' '|| unp=""'
mutate RM4_restore_unverified partial_reset '    ap_same_changes "$d" "$st" || { AP_MSG="$AP_MSG; your uncommitted changes are SAFE' '    true || { AP_MSG="$AP_MSG; your uncommitted changes are SAFE'
mutate RM5_index_part_of_change_check_dropped stage_during_check 'ap_same_changes() { g "$1" diff --cached --quiet --ignore-submodules=all "$2^2" -- 2>/dev/null && g "$1" diff --quiet' 'ap_same_changes() { g "$1" diff --quiet'
mutate RM6_tmpdir_equal_root_allowed tmpdir_root 'case "$tabs/" in "$ROOT_ABS"/*)' 'case "$tabs/" in "$ROOT_ABS"/?*)'
mutate RM7_switch_fail_restore_failure_ignored switch_fails_dirty_back '    ap_restore "$d" "$st" || return 3
    # D: a switch' '    ap_restore "$d" "$st"
    # D: a switch'
mutate RM11_restore_over_dirty_tree switch_fails_dirty_back '    if ap_clean "$d" HEAD; then' '    if true; then'
# ── interrupt model (N5/N6/F6) ──
mutate INT_not_recorded sigint_hookfree 'on_signal() { INTERRUPTED=1; }' 'on_signal() { :; }'
mutate INT_no_trap sigint 'trap on_signal INT TERM HUP' 'trap - INT TERM HUP'
mutate INT_no_kill_group sigint 'then killed=1; kill_group "$pid"; fi' 'then killed=1; fi'
mutate INT_no_kill_group_term interrupt 'then killed=1; kill_group "$pid"; fi' 'then killed=1; fi'
mutate INT_no_own_group sigint_init '  set -m
  if declare -F' '  :
  if declare -F'
mutate INT_rebase_check_ignored sigint_hookfree 'if [ "$INTERRUPTED" = 1 ]; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped during the rebase check' 'if false; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped during the rebase check'
mutate INT_worktree_left interrupt 'g "$r" worktree remove --force --force "$w" >/dev/null 2>&1' ':'
mutate F9_lock_fd_inherited_g lock_fd "( trap '' INT TERM HUP; exec 9>&-; set -m" "( trap '' INT TERM HUP; set -m"
mutate F9_lock_fd_inherited_x lock_fd '( exec 9>&-; trap - INT TERM HUP; exec "$@" )' '( trap - INT TERM HUP; exec "$@" )'
mutate NM9_hook_lock_fd hook_lock_fd '          exec 9>&-' '          :'
# ── classification / init policy (N3, own-org, relative URLs) ──
mutate N3_third_nested_initialised third_nested 'if [ "$INITTP" = 0 ] && [ "$kind" = third ]; then' 'if false; then'
mutate F5_third_party_initialised init_policy 'if [ "$INITTP" = 0 ] && [ "$mthird" = true ]; then' 'if false; then'
mutate F5_recursive_init_ignored init_policy 'if [ "$INITTP" = 0 ] && [ "$norec" = 1 ]; then' 'if false; then'
mutate F12_classify_by_remotes classify 'is_own_url "$u"; then skind=own' 'is_own_url "$u $(g "$sabs" remote get-url fork 2>/dev/null)"; then skind=own'
mutate F12_substring_match own_match 'case "/$up/" in *"/$pn/"*) return 0 ;; esac' 'case "$up" in *"$pn"*) return 0 ;; esac'
mutate NS_org_matches_repo_name own_match 'ns="/${up%/*}/"' 'ns="/$up/"'
mutate REL_url_not_resolved relative_url 'u=$(resolve_url "$(parent_remote_url "$d")" "$u")' ':'
# ── advice (N4, F11) ──
mutate N4_advice_drops_rebase_merges merge_advice 'rebase --autostash --rebase-merges $on"' 'rebase --autostash $on"'
mutate F11_stash_advice_wrong recovery_cmds 'echo "      git -C $qd stash   # re-run' 'echo "      git -C $qd stash list   # re-run'
# ── environment, state dir, printed text ──
mutate NM_git_config_env_kept git_config_env 'GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT; do unset' 'GIT_CONFIG; do unset'
mutate NM8_git_env_kept git_env 'for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE ' 'for _ge_v in '
mutate SD_chmod_user_dir state_dir '[ "$user" = 1 ] || chmod 700 -- "$base"' 'chmod 700 -- "$base"'
mutate SD_eager_snapshot state_dir 'SNAP="$STATE_DIR/$(date -u +%Y%m%dT%H%M%SZ)-$$.jsonl"' 'SNAP="$STATE_DIR/$(date -u +%Y%m%dT%H%M%SZ)-$$.jsonl"; : >"$SNAP"'
mutate RS_rec_unsanitised rec_sanitise "rel=\$(printf '%s' \"\$1\" | LC_ALL=C tr -d '\\000-\\037\\177'); det=\$(printf '%s' \"\${3:-}\" | LC_ALL=C tr -d '\\000-\\037\\177')" 'rel="$1"; det="${3:-}"'
mutate F10_empty_lock_dir_forever lock_fallback 'elif [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then' 'elif false; then'
mutate LK_refused_run_frees_lock lock_fallback 'if [ "$LOCK_OWNED" = 1 ] && [ -n "$LOCK_DIR" ]; then' 'if [ -n "$LOCK_DIR" ]; then'
# ── earlier rounds (still load-bearing) ──
mutate MB_third_dirty_guard third_move 'if [ -n "$dirty" ]; then rec "$rel" SKIPPED "third-party: local changes present' 'if false; then rec "$rel" SKIPPED "third-party: local changes present'
mutate MC_third_diverged_guard third_move 'if ! g "$d" merge-base --is-ancestor "$pre" "$pinned" 2>/dev/null; then' 'if false; then'
mutate MD_index_lock_skip index_lock 'if index_locked "$d"; then rec' 'if false; then rec'
mutate F0_no_merge_tree_fallback merge_nomergetree 'if ! merge_tree_ok "$d"; then' 'if false; then'
mutate F1_hook_ignores_conflict hook_conflict 'if [ "$UPD_C_CF" -gt 0 ]; then
        say "  scripts/post_update_hook.sh NOT run' 'if false; then
        say "  scripts/post_update_hook.sh NOT run'
mutate F2_detached_rebased_into_copies detached_pushed 'if [ "$unp" -ne "$ahead" ]; then' 'if false; then'
mutate F3_update_refs_enabled update_refs 'local -a rcfg=(-c rebase.updateRefs=false' 'local -a rcfg=(-c rebase.updateRefs=true'
mutate F4_ambient_project_root hook_env 'unset PROJECT_ROOT CONST_DIR' 'true'
mutate F7_first_remote_wins remote_ahead 'if g "$d" merge-base --is-ancestor "${refs[$best]}" "${refs[$i]}" 2>/dev/null; then' 'if false; then'
mutate F8_ssh_config_overridden ssh_config '[ -n "$(g "$1" config --get core.sshCommand 2>/dev/null)" ] && return 1' 'true'
mutate F13_older_pin_not_flagged pointer_advice 'if g "$cd" merge-base --is-ancestor "$newf" "$oldf" 2>/dev/null; then adv=' 'if false; then adv='
mutate F13_unpushed_not_flagged pointer_advice 'if [ -z "$adv" ] && [ -n "$(g "$cd" rev-list -n1 "$newf" --not --remotes 2>/dev/null)" ]; then' 'if false; then'
mutate F14_watchdog_kill_not_timeout no_timeout 'case "$rc" in 137|143) rc=124 ;; esac' 'true'
echo "MUTANTS: killed=$M_KILLED survived=[${M_SURVIVED# }]"
finish
