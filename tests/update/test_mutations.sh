#!/usr/bin/env bash
# tests/update/test_mutations.sh — paired §1.1 mutations: each key guarantee of scripts/update.sh is broken in a
# COPY of the script and the scenario that guards it MUST then fail. A mutation that does not change the copy,
# or a scenario that still passes, is itself a failure of this suite.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; T_NAME=update-mutations; T_QUIET=1
. "$HERE/common.inc"; . "$HERE/scenarios.inc"
set +e
REAL="$UPDATE_SH"; MD=$(mktemp -d "${TMPDIR:-/tmp}/updmut.XXXXXX"); SANDBOXES+=("$MD")
mutate() { # name scenario old new [old2 new2 …] — every pair is replaced (first non-comment occurrence) in a copy
  local name="$1" scen="$2" f="$MD/$1.sh"; shift 2
  # MUT_ONLY=<ERE>: only the mutants whose name matches; MUT_DRY=1: only check that every pattern still applies
  if [ -n "${MUT_ONLY:-}" ] && ! [[ "$name" =~ $MUT_ONLY ]]; then return; fi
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
  [ "${MUT_DRY:-0}" = 1 ] && { ok "mutation $name: pattern applies (dry run)"; return; }
  UPDATE_SH="$f"; T_QUIET=1
  # the scenario runs in a subshell, whose sandboxes the parent's cleanup never sees (a subshell does not run the parent's
  # EXIT trap and its SANDBOXES list is its own copy): it starts from an empty list and removes its own sandboxes itself
  # F8: every mutant run has its own TMPDIR (what a mutant leaves behind is removed with it, never in the real temp directory)
  local mt="$MD/t.$name"; mkdir -p "$mt"
  if ( export TMPDIR="$mt"; T_FAIL=0; T_PASS=0; SANDBOXES=(); "sc_$scen" >/dev/null 2>&1; r=$T_FAIL; cleanup_all; [ "$r" -gt 0 ] ); then
    ok "mutation $name: scenario '$scen' FAILS under the mutation (killed)"; M_KILLED=$((M_KILLED+1))
  else
    nok "mutation $name: scenario '$scen' still passes (SURVIVED)"; M_SURVIVED="$M_SURVIVED $name"
  fi
  UPDATE_SH="$REAL"
  case "$mt" in "$MD"/t.*) rm -rf -- "${mt:?}" ;; esac
}
M_KILLED=0; M_SURVIVED=""
# control: the unmutated script passes every scenario used below (the set is read from this file's mutate lines)
CTRL=$(sed -nE 's/^mutate [A-Za-z0-9_]+ ([a-z_0-9]+) .*/\1/p' "${BASH_SOURCE[0]}" | sort -u)
for s in $CTRL; do
  [ "${MUT_DRY:-0}" = 1 ] && break
  ct="$MD/c.$s"; mkdir -p "$ct"
  ( export TMPDIR="$ct"; T_FAIL=0; SANDBOXES=(); "sc_$s" >/dev/null 2>&1; r=$T_FAIL; cleanup_all; [ "$r" -eq 0 ] ) && ok "control: '$s' passes unmutated" || nok "control: '$s' fails unmutated"
  # F8: a scenario that ends cleanly leaves nothing of the script's own in its TMPDIR (scenarios that kill -9 on purpose are exempt)
  case "$s" in kill9_child|lock_kill9) ;; *) left=$(ls -A "$ct" 2>/dev/null | head -3 | tr '\n' ' '); eq "control: '$s' leaves nothing in TMPDIR" "" "$left" ;; esac
  case "$ct" in "$MD"/c.*) rm -rf -- "${ct:?}" ;; esac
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
mutate VBR_no_collision_check vbr_untracked 'cap coll untracked_collisions "$d" "$pre" "$result"' 'coll=""'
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
mutate M2_dir_to_file_contents_ignored dir2file "      g \"\$d\" -c core.quotepath=off ls-files -z --others -- \"\$p\" >\"\$lf\" 2>/dev/null; rc=\$?" '      : >"$lf"; rc=0'
mutate F2_init_over_unpushed_gitdir moved_submodule '      if [ -n "$MGD_RISK" ]; then' '      if false; then'
mutate M1_relative_tmpdir_kept reltmp '    export TMPDIR="$tabs"' '    :'
mutate M1_tmpdir_inside_repo_allowed reltmp 'case "$tabs/" in "$ROOT_ABS"/*)' 'case "$tabs/" in /nonexistent-update-sh/*)'
# ── round 5: signals in the publish step (A), HEAD after the move (B), saved git directory (C), half-way switch (D),
# dry-run init (G1), and the reviewer's round-4 mutants RM1-RM7, RM11, RM12 (H) ──
mutate A_publish_in_main_shell sig_publish '  xrun 0 ap_publish_child "$f" "$@"; rc=$XRC' '  ap_publish "$@"; rc=$?; printf '"'"'AP_MSG=%q\nAP_FILES=%q\n'"'"' "$AP_MSG" "$AP_FILES" >"$f"'
mutate B_window_commit_unchecked publish_window '  if [ "$cur" != "$res" ]; then
    AP_MSG="another git command moved the branch right after' '  if false; then
    AP_MSG="another git command moved the branch right after'
mutate C_gitdir_read_inside gitdir_gone 'mgv() { local v="$1" m="$2"; shift 2; gv "$v" / --git-dir="$m" --work-tree=/ "$@"; }' 'mgv() { local v="$1" m="$2"; shift 2; gv "$v" "$m" "$@"; }' \
  '    MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory $(san "$mgd") exists but' '    : MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory $(san "$mgd") exists but'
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
  # XKEEP9=1' '  :
  # XKEEP9=1'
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
mutate REL_url_not_resolved relative_url 'cap pru parent_remote_url "$d"; cap u resolve_url "$pru" "$u"' ':'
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
mutate MC_third_diverged_guard third_move '  is_anc "$d" "$pre" "$pinned"; a2=$?' '  a2=0'
mutate MD_index_lock_skip index_lock '    0) rec "$rel" SKIPPED "index.lock is held (another git process, or a stale lock); state unchanged"; return ;;' '    0) ;;'
mutate F0_no_merge_tree_fallback merge_nomergetree 'if [ "$mtrc" -ne 0 ]; then' 'if false; then'
mutate F1_hook_ignores_conflict hook_conflict 'if [ "$UPD_C_CF" -gt 0 ]; then
        say "  scripts/post_update_hook.sh NOT run' 'if false; then
        say "  scripts/post_update_hook.sh NOT run'
mutate F2_detached_rebased_into_copies detached_pushed 'if [ "$unp" -ne "$ahead" ]; then' 'if false; then'
mutate F3_update_refs_enabled update_refs 'local -a rcfg=(-c rebase.updateRefs=false' 'local -a rcfg=(-c rebase.updateRefs=true'
mutate F4_ambient_project_root hook_env 'unset PROJECT_ROOT CONST_DIR' 'true'
mutate F7_first_remote_wins remote_ahead '    is_anc "$d" "${refs[$best]}" "${refs[$i]}"; arc=$?' '    arc=1'
mutate F8_ssh_config_overridden ssh_config '  [ -n "$sc" ] && return 1' '  :'
mutate F13_older_pin_not_flagged pointer_advice '        is_anc "$cd" "$newf" "$oldf"; anc=$?' '        anc=1'
mutate F13_unpushed_not_flagged pointer_advice '      if [ -z "$adv" ]; then
        if ! gv unp "$cd" rev-list -n1 "$newf" --not --remotes; then' '      if false; then
        if ! gv unp "$cd" rev-list -n1 "$newf" --not --remotes; then'
mutate F14_watchdog_kill_not_timeout no_timeout 'case "$rc" in 137|143) rc=124 ;; esac' 'true'
# ── round 6 (U-01b): the structural fix and the round-5 survivors ──
mutate NM1_post_switch_head_check_removed head_moved_switch '  # B: HEAD must still be the result once the work tree holds it
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)' '  # B: HEAD must still be the result once the work tree holds it
  cur="$res"'
mutate NM2_post_apply_head_check_removed head_moved_apply '  # B: and still the result after the uncommitted changes were re-applied
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)' '  # B: and still the result after the uncommitted changes were re-applied
  cur="$res"'
mutate NM3_unreported_child_counts_as_success kill9_child 'nothing was discarded: inspect the repository"; AP_FILES=""; rc=3' 'nothing was discarded: inspect the repository"; AP_FILES=""; rc=0'
# NM5 (cancellable) and NM6 (child does not ignore signals) are EACH equivalent alone (two independent layers: the child is in its own
# process group so a group signal misses it, and it ignores TERM/HUP/INT when the cancel does reach it); only both removed cut the step
mutate NM56_publish_child_cancellable_and_signals_default sig_publish 'xrun 0 ap_publish_child "$f" "$@"' 'xrun 1 ap_publish_child "$f" "$@"' \
  "  trap '' INT TERM HUP
  ap_publish" '  ap_publish'
mutate NM7_gitdir_head_unreadable_fail_open gitdir_head_bad '    MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory $(san "$mgd") exists but its HEAD could not be read' '    : MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory $(san "$mgd") exists but its HEAD could not be read'
mutate NM8_old_status_unreadable_fail_open old_status_bad '      MGD_RISK="${MGD_RISK:+$MGD_RISK; }the status of the old checkout $MGD_OLD could not be read"' '      :'
mutate NM9_child_drops_conflict_files apply_after_publish "printf 'AP_MSG=%q\nAP_FILES=%q\nAP_END=1\n' \"\$AP_MSG\" \"\$AP_FILES\"" "printf 'AP_MSG=%q\nAP_END=1\n' \"\$AP_MSG\""
mutate NM10_apply_index_fallback_removed apply_index_fallback 'out=$(g "$d" stash apply --index "$st" 2>&1) || out=$(g "$d" stash apply "$st" 2>&1); rc=$?' 'out=$(g "$d" stash apply --index "$st" 2>&1); rc=$?'
mutate NM11_third_checkout_cancellable third_write_complete 'xg 0 "$d" checkout --detach "$pinned"' 'xg 1 "$d" checkout --detach "$pinned"'
mutate R6_final_check_publish_removed final_check '  # @final-check publish
  [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped after the check; nothing changed"; return; }' '  # @final-check publish'
mutate R6_final_check_third_removed final_check '  # @final-check third
  [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped before the move; nothing changed"; return; }' '  # @final-check third'
mutate R6_final_check_init_removed final_check '      # @final-check init
      [ "$INTERRUPTED" = 1 ] && { matches_only "$srel" && rec "$srel" INTERRUPTED "stopped before the initialisation; nothing changed"; return; }' '      # @final-check init'
mutate R6_capture_in_publish_window markers_static '  # @final-check publish
  [ "$INTERRUPTED" = 1 ]' '  # @final-check publish
  local _x; _x=$(date); [ "$INTERRUPTED" = 1 ]'
mutate R6_capture_in_third_window markers_static '  # @final-check third
  [ "$INTERRUPTED" = 1 ]' '  # @final-check third
  local _x; _x=$(date); [ "$INTERRUPTED" = 1 ]'
mutate R6_capture_in_init_window markers_static '      # @final-check init
      [ "$INTERRUPTED" = 1 ]' '      # @final-check init
      local _x; _x=$(date); [ "$INTERRUPTED" = 1 ]'
mutate R6_third_branch_read_by_capture capture_audit 'gv tbr "$d" symbolic-ref -q --short HEAD; trc=$?' 'tbr=$(g "$d" symbolic-ref -q --short HEAD 2>/dev/null); trc=$?'
mutate R6_gitdir_path_read_by_capture capture_audit '  gv __fp "$2" rev-parse --git-path "$3" && [ -n "$__fp" ]' '  __fp=$(g "$2" rev-parse --git-path "$3" 2>/dev/null) && [ -n "$__fp" ]'
mutate R6_snapshot_head_unvalidated snapshot_valid "  case \"\$3\" in ''|*[!0-9a-f]*) return 1 ;; esac
  [ \"\${#3}\" -ge 40 ] || return 1" '  :'
mutate R6_snapshot_path_unvalidated snapshot_valid '  [ -n "$1" ] && [ -n "$2" ] || return 1' '  :'
mutate R6_old_checkout_not_entered_is_absent old_noaccess '    elif path_maybe_present "$old"; then' '    elif false; then'
mutate R6_gitdir_path_empty_is_none init_sig '  if ! gitpath_v mgd "$d" "modules/$name"; then' '  if false; then'
mutate R6_end_marker_not_required result_file 'if [ "$last" = "AP_END=1" ]; then' 'if [ -n "$last" ]; then'
mutate R6_lock_fd_not_kept_by_child lock_kill9 'XKEEP9=1 apply_result' 'apply_result'
mutate R6_stale_run_dir_kept lock_kill9 '    rt_reap_stale
  fi' '    :
  fi'
mutate R6_run_dir_not_removed tmp_clean 'rt_cleanup() {' 'rt_cleanup() { return 0;'
# review round 6 reviewer mutants (RV1..RV7) and the class "a failed deciding read is never read as no"
mutate RV1_head_read_error_as_detached rv_head_symref '  [ "$prc" -le 1 ] || { rec "$rel" FAILED "cannot read HEAD, state unchanged"; return; }' '  :'
mutate RV2_umask_not_restored rv_umask '    umask 077; : >"$SNAP" 2>/dev/null; local c=$?; umask "${UMASK0:-0022}"' '    umask 077; : >"$SNAP" 2>/dev/null; local c=$?'
mutate RV3_reap_live_run_dirs rv_reap '    kill -0 "$p" 2>/dev/null && continue' '    :'
mutate RV4_gitdir_config_error_ignored rv_gitdir_cfg '  if [ "$rc" -gt 1 ]; then MGD_RISK=' '  if false; then MGD_RISK='
mutate RV6_hook_after_interrupt rv_hook_int '        if [ "$INTERRUPTED" = 1 ]; then
          say "  scripts/post_update_hook.sh NOT run: the run was interrupted"
        else' '        if false; then
          say "  scripts/post_update_hook.sh NOT run: the run was interrupted"
        else'
mutate RV7_third_head_read_error_ignored rv_third_symref '  [ "$trc" -le 1 ] || { rec "$rel" FAILED "cannot read HEAD, state unchanged"; return; }' '  :'
mutate U01c_ancestry_invariant failsweep_R '  if [ "$cls" = UPDATE ]; then is_anc "$d" "$pre" "$result"; anc=$?; else is_anc "$d" "$TARGET" "$result"; anc=$?; fi' '  anc=0'
mutate U01c_remote_list_failure_is_no_remote failsweep_R '  all=$(g "$d" remote 2>/dev/null) || return 2' '  all=$(g "$d" remote 2>/dev/null)'
mutate U01c_xguard_removed markers_static 'if [ "${XGUARD:-0}" = 1 ] && [ "$INTERRUPTED" = 1 ]; then' 'if false; then'
mutate U01c_capture_unlisted reads_census '  gv __fp "$2" rev-parse --git-path "$3" && [ -n "$__fp" ]' '  __fp=$(g "$2" rev-parse --git-path "$3" 2>/dev/null) && [ -n "$__fp" ]'
# ── round 3 (review round 2): R2-1 hidden edits, R2-2 unreadable walk reads, R2-3 git-path read, R2-4 dry-run objects, R2-6 the three
# surviving reviewer-mutant shapes (unwritable snapshot, restore path with a space, unmerged files without an operation) ──
mutate R3_hidden_edit_not_refused hidden_edit 'if [ "$herc" -eq 1 ]; then rec "$rel" SKIPPED "$(hidden_refusal "$HIDDEN_LIST")"; return; fi' ':'
mutate R3_hidden_edit_not_detected hidden_edit '      [ "$cur" = "$blob" ] || why="edited"' '      :'
mutate R3_hidden_symlink_ignored hidden_edit '        cmp -s -- "$tf" "$bf" || why="symbolic link target changed"' '        :'
mutate R3_hidden_deleted_ignored hidden_edit '    elif [ "$st" -eq 1 ]; then why="deleted"' '    elif [ "$st" -eq 1 ]; then :'
mutate R3_hidden_not_rechecked_at_publish hidden_late '  hidden_edits "$d"; rc=$?
  if [ "$rc" -ne 0 ]; then' '  rc=0
  if [ "$rc" -ne 0 ]; then'
mutate R3_hidden_unchecked_for_third third_hidden '  if [ "$herc" -eq 1 ]; then rec "$rel" SKIPPED "third-party: $(hidden_refusal "$HIDDEN_LIST")"; return; fi' ':'
# review round 2, residual 1: when `git ls-files -v` itself FAILS, the helper must answer "cannot tell" (2), never "no hidden
# edits" (0). Returning 0 drops the refusal and lets the update overwrite the edit — hidden_unreadable forces the failure at
# the check before the first write AND at the publish step, so this single mutant is caught at both call sites.
mutate R3_hidden_list_fail_is_none hidden_unreadable '  g "$d" ls-files -v -z >"$lf" 2>/dev/null || { rm -f -- "${lf:?}"; return 2; }' '  g "$d" ls-files -v -z >"$lf" 2>/dev/null || { rm -f -- "${lf:?}"; return 0; }'
# review round 2, residual 2: the DECISION is that a SKIPPED (including a hidden edit) does not fail the run and the exit code
# stays 0; counting it as FAILED breaks the documented contract that hidden_edit(A) and the docs-sync unit check pin.
mutate R4_hidden_skip_counted_as_failed hidden_edit 'if [ "$herc" -eq 1 ]; then rec "$rel" SKIPPED "$(hidden_refusal "$HIDDEN_LIST")"; return; fi' 'if [ "$herc" -eq 1 ]; then rec "$rel" FAILED "$(hidden_refusal "$HIDDEN_LIST")"; return; fi'
mutate R3_gitmodules_unreadable_is_none walk_unreadable '  if [ "$gst" -ne 0 ]; then rec "$rel" FAILED "cannot read .gitmodules (it exists but is not a readable file), so its submodules were not followed"; return; fi' '  if [ "$gst" -ne 0 ]; then return; fi'
mutate R3_gitmodules_unexaminable_is_absent walk_unreadable '  path_state "$f"; st=$?
  [ "$st" -eq 1 ] && return 1
  return 2' '  return 1'
mutate R3_path_eacces_is_absent walk_unreadable '*"No such file or directory"*|*"Not a directory"*) return 1 ;; esac
  return 2' '*"No such file or directory"*|*"Not a directory"*) return 1 ;; esac
  return 1'
mutate R3_manifest_unreadable_is_none walk_unreadable '  if [ ! -f "$f" ]; then path_state "$f"; st=$?; [ "$st" -eq 1 ] && { printf '"'"'%s'"'"' '"'"'- -'"'"'; return 0; }; return 1; fi' '  [ -f "$f" ] || { printf '"'"'%s'"'"' '"'"'- -'"'"'; return 0; }'
mutate R3_cfg_exit1_with_error_is_no_key failsweep_cfg '  if [ "$__rc" -eq 1 ] && [ -z "$__err" ]; then return 1; fi' '  if [ "$__rc" -eq 1 ]; then return 1; fi'
mutate R3_gitpath_failure_is_none gitpath_fail '    gitpath_v fp "$d" "$p" || return 2' '    gitpath_v fp "$d" "$p" || return 1'
mutate R3_gitpath_failure_is_locked gitpath_fail '  gitpath_v fp "$1" index.lock || return 2' '  gitpath_v fp "$1" index.lock || return 0'
mutate R3_merge_tree_before_temp_objects dry_merge_objects 'expect=$(g "$d" merge-tree --write-tree "$TARGET" "$pre" 2>/dev/null)' 'expect=$(OBJENV=(); g "$d" merge-tree --write-tree "$TARGET" "$pre" 2>/dev/null)'
mutate R3_snapshot_write_failure_ignored snapshot_unwritable '  snapshot_append || { rec "$rel" FAILED "cannot write the safety snapshot; nothing changed"; return; }
  XGUARD=1 XKEEP9=1 apply_result' '  snapshot_append
  XGUARD=1 XKEEP9=1 apply_result'
mutate R3_unmerged_files_not_refused unmerged_noop '  if [ -n "$umv" ]; then rec "$rel" SKIPPED "unmerged files present; resolve them first"; return; fi' ':'
mutate R3_restore_head_unchecked restore_fields 'or not re.fullmatch(r"[0-9a-f]{40,64}", d["head"]) or' 'or'
mutate R3_restore_path_unquoted restore_fields '    p = shlex.quote(d["path"])' '    p = d["path"]'
mutate R3_restore_option_branch_printed restore_fields ' or d.get("branch", "").startswith("-"):' ':'
mutate R3_advice_empty_gitdir restore_advice "\${MGD_DIR:+e.g. git --git-dir=\$(printf '%q' \"\$MGD_DIR\") branch keep-work HEAD, or push it}" "e.g. git --git-dir=\$(printf '%q' \"\$MGD_DIR\") branch keep-work HEAD, or push it"
echo "MUTANTS: killed=$M_KILLED survived=[${M_SURVIVED# }]"
finish
