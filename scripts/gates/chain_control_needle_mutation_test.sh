#!/bin/bash
# chain_control_needle_mutation_test.sh — paired §1.1 mutation suite for scripts/gates/lib/chain_control_needle.sh
# (T324, §11.4.194(6)(d), §11.4.201(6)(7), §11.4.276(D)).
#
# Every mutant below is a one-site textual change to a COPY of the library (the tracked library is never
# touched; its sha256 is compared before and after). A mutant is KILLED when the permanent fixture suite
# (chain_control_needle_fixtures_test.sh --lib <copy>) or the library self-test fails on the copy. A mutant that
# does not parse (sh -n) is INVALID, not killed. A SURVIVOR fails this test unless it is listed in the EQUIVALENT
# table with its proof.
#
# The id column keeps the reviewer's round-3 identifier (L01..L18, S01..S08, C01..C04) so the 79-mutant record
# of the round-3 review maps one to one; the old text of the round-2 library no longer exists after the
# tokenizer redesign, so each mutant is RE-EXPRESSED on the property it attacked (carrier decision, heredoc
# class, escape handling, scope extent, count/selection status) and the mapping is the id.
#
# Usage: bash scripts/gates/chain_control_needle_mutation_test.sh [-j N]    (default 3 parallel jobs)
#   exit 0 all mutants killed or proven equivalent | 1 a survivor | 2 harness error
# Dependencies: bash, python3, sh, grep, awk, mktemp, sha256sum.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
LIBSRC=$HERE/lib/chain_control_needle.sh
FIXT=$HERE/chain_control_needle_fixtures_test.sh
ORAC=$HERE/chain_control_needle_oracle_test.sh
JOBS=3
[ "${1:-}" = "-j" ] && JOBS=${2:-3}
command -v python3 >/dev/null 2>&1 || { echo "HARNESS-ERROR python3 absent"; exit 2; }
W=$(mktemp -d "${TMPDIR:-/tmp}/cn_mut.XXXXXX") || exit 2
trap 'rm -rf "${W:?}"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
sum_before=$(sha256sum "$LIBSRC" | cut -d' ' -f1)

cat > "$W/mk.py" <<'PYEOF'
import sys, os
lib = open(sys.argv[1]).read(); out = sys.argv[2]
M = [
 # id, old, new
 ("L01_comment_after_ws_only", 'if (W == "") { col = len + 1; return }\n        wadd(c, 1); col++; return', 'if (W == "" && col > 1 && substr(cur, col - 1, 1) ~ /[ \\t]/) { col = len + 1; return }\n        wadd(c, 1); col++; return'),
 ("L02_any_hash_is_comment", 'if (W == "") { col = len + 1; return }\n        wadd(c, 1); col++; return', 'if (1) { col = len + 1; return }\n        wadd(c, 1); col++; return'),
 ("L03_hdcar_colon_only", '(w == ":" || w == "true")) { noarg = 1', 'w == ":") { noarg = 1'),
 ("L04_hdcar_never", 'HDc[hdn] = noarg ? 1 : 0', 'HDc[hdn] = 0'),
 ("L05_hdcar_always", 'HDc[hdn] = noarg ? 1 : 0', 'HDc[hdn] = 1'),
 ("L06_no_dash_tab_strip", 'if (HDs[k]) sub(', 'if (0) sub('),
 ("L07_herestring_not_recognised", 'if (c == "<" && c2 == "<" && c3 == "<") {', 'if (0) {'),
 ("L08_dq_no_escape", 'if (c == "\\\\") { if (col == len) CONT[ln] = 1; emit(substr(cur, col, 2)); col += 2; return }\n    if (c == "\\"") { emit(c); col++; pop(); return }', 'if (0) { if (col == len) CONT[ln] = 1; emit(substr(cur, col, 2)); col += 2; return }\n    if (c == "\\"") { emit(c); col++; pop(); return }'),
 ("L09_outside_no_escape", 'if (c == "\\\\") {\n        if (col == len)', 'if (0) {\n        if (col == len)'),
 ("L10_go_block_kept", 'if (blk) {\n            if (c == "*"', 'if (0) {\n            if (c == "*"'),
 ("L11_go_no_raw", 'if (c == "`") { raw = 1; out = out c; i++; continue }', 'if (0) { raw = 1; out = out c; i++; continue }'),
 ("L12_go_no_str_escape", 'if (c == "\\\\") { out = out substr(line, i, 2); i += 2; continue }', 'if (0) { out = out substr(line, i, 2); i += 2; continue }'),
 ("L13_go_blk_reset_per_line", 'for (i = 1; i <= N; i++) print strip_go(L[i])', 'for (i = 1; i <= N; i++) { blk = 0; print strip_go(L[i]) }'),
 ("L14_dq_no_multiline", 'if (hdn > 0) { um("here-document pending inside a string"); return } nl(); return }', 'um("multi-line string"); return }'),
 ("L15_no_sq", 'if (c == Q) { wmark(); sqspan(); return }\n    if (c == "\\"") { wmark(); emit(c); col++; push("D", 0, ""); return }\n    if (c == "`") { wmark(); bq(); return }\n    if (c == "$") { dollar(1); return }\n    if (c == "#") {', 'if (0) { wmark(); sqspan(); return }\n    if (c == "\\"") { wmark(); emit(c); col++; push("D", 0, ""); return }\n    if (c == "`") { wmark(); bq(); return }\n    if (c == "$") { dollar(1); return }\n    if (c == "#") {'),
 ("L16_hd_prefix_terminator", 'if (t == HD[k]) {', 'if (index(t, HD[k]) == 1) {'),
 ("L17_lang_go_uses_sh", '*.go) _cn_sl=go ;; *) _cn_sl=sh ;; esac\n    awk', '*.go) _cn_sl=sh ;; *) _cn_sl=sh ;; esac\n    awk'),
 ("L18_go_ext_detection_broken", '*.go) _cn_sl=go ;; *) _cn_sl=sh ;; esac\n    awk', '*.gox) _cn_sl=go ;; *) _cn_sl=sh ;; esac\n    awk'),
 ("S01_close_at_first_brace", 'if (scst == 3 && gdepth == 0) close_region() }', 'if (scst == 3) close_region() }'),
 ("S02_never_leave", 'if (scst == 3 && gdepth == 0) close_region() }', '}'),
 ("S03_no_function_kw", 'else if (w == "function") {', 'else if (w == "function_x") {'),
 ("S04a_prefix_header_fnkw", 'wp && w == scope) {', 'wp && index(w, scope) == 1) {'),
 ("S04b_prefix_header_parens", 'else if (scope != "" && w == scope) {', 'else if (scope != "" && index(w, scope) == 1) {'),
 ("S05_never_count_closes", 'else if (w == "}") { if (gdepth > 0) gdepth--; ncp = 0;', 'else if (w == "}") { ncp = 0;'),
 ("S06_print_outside", 'if (i < RSl[r] || i > REl[r]) { S[i] = ""; continue }', 'if (0) { S[i] = ""; continue }'),
 ("S07_scope_ignored", 'if (scope == "") { for (i = 1; i <= N; i++) S[i] = O[i]; joined_print(); return }', 'if (1) { for (i = 1; i <= N; i++) S[i] = O[i]; joined_print(); return }'),
 ("S08_heredoc_body_lexed_as_code", 'if (hdn > 0) heredoc_bodies(); else nl()', 'nl()'),
 ("C01_selection_rc_ignored", 'if [ "$_cn_lrc" -ge 2 ]; then CN_RC=$_cn_lrc; return 0; fi', 'if false; then CN_RC=$_cn_lrc; return 0; fi'),
 ("C02_count_gets_selection_flags", '            -R|-r|--include=*|--exclude=*|--exclude-dir=*|--include-dir=*) ;;', '            --none-x) ;;'),
 ("C03_total_ge0", 'if [ "$_cn_total" -gt 0 ]; then CN_RC=0; else CN_RC=1; fi', 'if [ "$_cn_total" -ge 0 ]; then CN_RC=0; else CN_RC=1; fi'),
 ("C04_strip_bypassed", '_cn_s=$(_cn_strip_file "$_cn_f" "$_cn_scope")', '_cn_s=$(cat "$_cn_f")'),
 # --- properties added by the round-4 redesign (R3-1..R3-4): each is a mutant of a NEW rule
 ("R3-3_count_status_dropped", 'if [ "$_cn_crc" -ge 2 ]; then', 'if [ "$_cn_crc" -ge 99 ]; then'),
 ("R3-1_marker_ignored", 'CN-STRIP-BLIND"$_cn_us"*)\n                IFS=$_cn_ifs', 'CN-STRIP-NEVER"$_cn_us"*)\n                IFS=$_cn_ifs'),
 ("R3-1_um_is_noop", 'function um(r, l) { if (UM == "") { UM = r; UML = (l == "") ? ln : l } halt = 1 }', 'function um(r, l) { }'),
 ("R3-1_unterminated_frame_ok", 'if (fd > 1) um("unterminated construct (quote, substitution or group)", FL[fd])', 'if (0) um("unterminated construct (quote, substitution or group)", FL[fd])'),
 ("R3-2_seam_unclosed_ok", 'else if (scst != 0) um("seam definition not closed before end of file", CSL)', 'else if (0) um("seam definition not closed before end of file", CSL)'),
 ("R3-2_absent_seam_not_blind", 'if (scope != "" && Rn < 1) { mark(', 'if (0) { mark('),
 ("R3-2_first_definition_wins", 'r = Rn\n', 'r = 1\n'),
 ("R3-2_nested_def_accepted", 'if (cdepth != 0 || gdepth != 0 || fd != 1) { um(', 'if (0) { um('),
 ("R3-4_scope_from_env", 'awk -v lang="$_cn_sl" -v scope="$2"', 'awk -v lang="$_cn_sl" -v scope="${CN_SCOPE_FUNC:-$2}"'),
 ("R3-4_lang_from_env", 'case $1 in *.go) _cn_sl=go ;; *) _cn_sl=sh ;; esac\n    awk', 'case $1 in *.go) _cn_sl=go ;; *) _cn_sl=${CN_LANG:-sh} ;; esac\n    awk'),
 ("R3-4_scope_name_unchecked", '[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;', '[0-9]*|*[!A-Za-z0-9_]*) return 0 ;;'),
 ("R3-4_scoped_multi_target_ok", 'if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then', 'if [ "$#" -lt 1 ]; then'),
 ("R3-4_scoped_go_ok", 'case $1 in *.go) CN_DETAIL_EXTRA="a seam scope is shell-only"; return 0 ;; esac', ':'),
 # --- reviewer-authored round-4 mutants RM01..RM20 (re-expressed where the round-5 text changed)
 ("RM01_fnkw_brace_counted", 'begin_candidate(FNSC, FNSL); cmdpos = 0 }', 'begin_candidate(FNSC, FNSL); cmdpos = 1 }'),
 ("RM02_um_clear_always", 'if (ok) UM = ""', 'UM = ""'),
 ("RM03_um_clear_never", 'if (ok) UM = ""', 'if (0) UM = ""'),
 ("RM04_um_scan_parens_form_dropped", 'if (index(line, scope) > 0) { ok = 0; break }', 'if (index(line, "function " scope) > 0) { ok = 0; break }'),
 ("RM05_um_scan_fnkw_form_dropped", 'if (index(line, scope) > 0) { ok = 0; break }', 'if (index(line, scope "(") > 0) { ok = 0; break }'),
 ("RM06_old_arith_not_um", 'if (c2 == "[") { um("old-style $[ ] arithmetic"); return }', 'if (0) { um("old-style $[ ] arithmetic"); return }'),
 ("RM07_candidate_fd_check_dropped", 'if (cdepth != 0 || gdepth != 0 || fd != 1) { um(', 'if (cdepth != 0 || gdepth != 0) { um('),
 ("RM08_candidate_cdepth_check_dropped", 'if (cdepth != 0 || gdepth != 0 || fd != 1) { um(', 'if (gdepth != 0 || fd != 1) { um('),
 ("RM09_candidate_gdepth_check_dropped", 'if (cdepth != 0 || gdepth != 0 || fd != 1) { um(', 'if (cdepth != 0 || fd != 1) { um('),
 ("RM10_for_not_counted", 'else if (w == "for" || w == "select") { cdepth++; ncp = 0 }', 'else if (w == "for" || w == "select") { ncp = 0 }'),
 ("RM11_case_not_counted", 'CSs[cs] = 1; cdepth++; ncp = 0', 'CSs[cs] = 1; ncp = 0'),
 ("RM12_if_not_counted", 'else if (w == "if" || w == "while" || w == "until") { cdepth++; ncp = 1 }', 'else if (w == "while" || w == "until") { cdepth++; ncp = 1 }\n        else if (w == "if") ncp = 1'),
 ("RM13_region_end_col_wide", 'REc[Rn] = length(cur_out); scst = 0', 'REc[Rn] = length(cur_out) + 4096; scst = 0'),
 ("RM14_region_start_col_one", 'RSc[Rn] = CSC }', 'RSc[Rn] = 1 }'),
 ("RM15_marker_head_not_tail", '_cn_last=$(printf \'%s\\n\' "$_cn_s" | tail -n 1)', '_cn_last=$(printf \'%s\\n\' "$_cn_s" | head -n 1)'),
 ("RM16_esac_any_frame", 'if (cs > 0 && CSd[cs] == fd) { cs--;', 'if (cs > 0) { cs--;'),
 ("RM17_halt_ignored", 'while (ln <= N && !halt) {', 'while (ln <= N) {'),
 ("RM18_case_unclosed_ok", 'else if (cs > 0) um("case statement not closed", 1)', 'else if (0) um("case statement not closed", 1)'),
 ("RM19_scope_check_lenient", 'if ! _cn_scope_ok "$_cn_scope"; then', 'if false; then'),
 ("RM20_um_scan_from_line1", 'for (i = UML; i <= N; i++) {', 'for (i = N; i <= N; i++) {'),
 # --- round-5 runtime oracle (cn_certified_emission): each mutant attacks one property of the oracle
 ("O01_emit_lexabsent_not_pass", '        EMIT/*)\n', '        EMIT/PRESENT)\n'),
 ("O02_noemit_lexpresent_is_fail", 'NOEMIT/ABSENT)', 'NOEMIT/ABSENT|NOEMIT/PRESENT)'),
 ("O03_timeout_ignored", 'if [ "$_cn_oc" -eq 124 ] || [ "$_cn_oc" -eq 137 ]; then CN_ORC_STATE=TIMEOUT', 'if [ "$_cn_oc" -eq 9999 ]; then CN_ORC_STATE=TIMEOUT'),
 ("O04_source_phase_stderr_counted", "'. %s >/dev/null 2>&1 </dev/null\\n'", "'. %s </dev/null\\n'"),
 ("O05_poison_ignored", "elif [ -s \"$_cn_od/poisonlog/hit\" ] || grep -q 'CN-POISON-HIT'", "elif false && grep -q 'CN-POISON-HIT'"),
 ("O06_noseam_not_checked", "elif ! grep -q -x 'CN-BEGIN' \"$_cn_od/o/out.$_cn_on\" 2>/dev/null; then CN_ORC_STATE=NOSEAM", "elif false; then CN_ORC_STATE=NOSEAM"),
 ("O07_controls_skipped", 'if [ "$CN_ORC_CTRL" != OK ]; then\n        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the runtime oracle failed its own control', 'if false; then\n        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the runtime oracle failed its own control'),
 ("O08_negative_control_dropped", 'neg|srcphase|srcerr|diag_return|diag_cnf|xtrace) { [ "$_cn_cst" = OK ] &&', 'neg|srcphase|srcerr|diag_return|diag_cnf|xtrace) true || { [ "$_cn_cst" = OK ] &&'),
 ("O09_positive_control_dropped", 'pos_out|pos_err) { [ "$_cn_cst" = OK ] &&', 'pos_out|pos_err) true || { [ "$_cn_cst" = OK ] &&'),
 ("O10_network_not_unshared", '--unshare-all --die-with-parent', '--unshare-user --unshare-pid --unshare-ipc --unshare-uts --unshare-cgroup --die-with-parent'),
 ("O11_root_not_remounted_ro", '    set -- "$@" --remount-ro /\n', ''),
 ("O12_source_pre_filter_dropped", 'cn_certified_absence_noncarrier_scoped "$_cn_es" "$_cn_ef" "$_cn_en" "$_cn_eq" "$_cn_er"\n    CN_LEXICAL_RESULT=$CN_RESULT', 'CN_RESULT=PRESENT\n    CN_LEXICAL_RESULT=$CN_RESULT'),
 ("O13_stdin_and_exec_stdin_open", [' </dev/null >"$_sx_out" 2>"$_sx_err"', "printf 'exec 0</dev/null\\n'\n"], [' >"$_sx_out" 2>"$_sx_err"', ":\n"]),
 ("O14_parse_check_dropped", 'if ! bash -n "$_cn_er" 2>/dev/null; then', 'if false; then'),
 ("O15_env_not_cleared", ['env -i PATH=/usr/bin:/bin bwrap "$@"', '--clearenv '], ['bwrap "$@"', '']),
 # --- v3 structural-replacement mutants: the 30 reviewer library mutants RV01..RV30 re-expressed on the v3 text, plus new ones
 ("RV01_no_die_with_parent", ' --die-with-parent', ''),
 ("RV02_no_pid_namespace", '--unshare-all --die-with-parent', '--unshare-user --unshare-ipc --unshare-uts --unshare-net --unshare-cgroup --die-with-parent'),
 ("RV03_no_new_session", ' --new-session', ''),
 ("RV04_no_ipc_namespace", '--unshare-all --die-with-parent', '--unshare-user --unshare-pid --unshare-uts --unshare-net --unshare-cgroup --die-with-parent'),
 ("RV05_isolation_none_runs_reader", 'if [ "$CN_ORC_ISO" != bwrap ]; then\n        CN_RESULT=INSTRUMENT_BLIND\n        CN_DETAIL="no isolation here', 'if false; then\n        CN_RESULT=INSTRUMENT_BLIND\n        CN_DETAIL="no isolation here'),
 ("RV06_timeout_124_only", 'if [ "$_cn_oc" -eq 124 ] || [ "$_cn_oc" -eq 137 ]; then', 'if [ "$_cn_oc" -eq 124 ]; then'),
 ("RV07_timeout_137_only", 'if [ "$_cn_oc" -eq 124 ] || [ "$_cn_oc" -eq 137 ]; then', 'if [ "$_cn_oc" -eq 137 ]; then'),
 ("RV08_no_kill_after", 'timeout --kill-after=2 "$_sx_budget"', 'timeout "$_sx_budget"'),
 ("RV09_last_state_wins", '            if [ "$CN_ORC_STATE" != OK ]; then return 0; fi\n', '            :\n'),
 ("RV10_first_drive_only", 'for _cn_rd in "$@"; do', 'for _cn_rd in "$1"; do'),
 ("RV11_poison_file_leg_dropped", '[ -s "$_cn_od/poisonlog/hit" ] || grep', 'false || grep'),
 ("RV12_poison_stderr_leg_dropped", "grep -q 'CN-POISON-HIT' \"$_cn_od/o/err.$_cn_on\" \"$_cn_od/o/out.$_cn_on\" 2>/dev/null; then CN_ORC_STATE=POISON", "false; then CN_ORC_STATE=POISON"),
 ("RV13_poison_list_no_git", 'curl wget nc ncat socat telnet ftp ssh scp sftp rsync git sudo', 'curl wget nc ncat socat telnet ftp ssh scp sftp rsync sudo'),
 ("RV14_poison_list_no_ssh", ' ssh scp sftp rsync', ' scp sftp rsync'),
 ("RV15_pos_err_control_dropped", 'pos_out|pos_err) { [ "$_cn_cst" = OK ] && [ "$_cn_cnt" -ge 1 ]; }', 'pos_out) { [ "$_cn_cst" = OK ] && [ "$_cn_cnt" -ge 1 ]; }'),
 ("RV16_srcphase_control_dropped", 'neg|srcphase|srcerr', 'neg|srcerr'),
 ("RV17_noseam_control_dropped", 'noseam|shadow) [ "$_cn_cst" = NOSEAM ]', 'shadow) [ "$_cn_cst" = NOSEAM ]'),
 ("RV18_neg_control_dropped", 'neg|srcphase|srcerr', 'srcphase|srcerr'),
 ("RV19_ctrl_memo_key_without_seam", '_cn_ck="$1|$2|$3|$4|$_cn_orc_budget|$_cn_orc_reps"', '_cn_ck="$1|$3|$4|$_cn_orc_budget|$_cn_orc_reps"'),
 ("RV20_noseam_control_accepts_ok", 'noseam|shadow) [ "$_cn_cst" = NOSEAM ]', 'noseam|shadow) [ "$_cn_cst" = NOSEAM ] || [ "$_cn_cst" = OK ]'),
 ("RV21_emit_needs_two_lines", 'if [ "$CN_COUNT" -gt 0 ]; then CN_ORACLE_RESULT=EMIT', 'if [ "$CN_COUNT" -gt 1 ]; then CN_ORACLE_RESULT=EMIT'),
 ("RV22_grep_error_ignored", 'if [ "$_cn_ocr" -ge 2 ]; then CN_ORC_COUNT=0; return 2; fi', 'if false; then CN_ORC_COUNT=0; return 2; fi'),
 ("RV23_negative_token_check_dropped", '[ "${_cn_nn:-0}" -ne 0 ]', 'false'),
 ("RV24_positive_token_check_dropped", '[ "${_cn_pn:-0}" -lt 1 ] ||', 'false ||'),
 ("RV25_noemit_lexblind_is_fail", 'NOEMIT/ABSENT)', 'NOEMIT/ABSENT|NOEMIT/INSTRUMENT_BLIND)'),
 ("RV26_emit_lexblind_is_blind", '        EMIT/*)\n', '        EMIT/PRESENT|EMIT/ABSENT)\n'),
 ("RV27_noseam_needs_status_97", "case $(declare -F %s 2>/dev/null) in ?*) ;; *) exit 97 ;; esac", "case $(declare -F %s 2>/dev/null) in ?*) ;; *) : ;; esac"),
 ("RV28_source_phase_stdout_counted", "awk 'b { print } !b && $0 == \"CN-BEGIN\" { b = 1 }' \"$_cn_od/o/out.$_cn_on\"", "awk '{ print }' \"$_cn_od/o/out.$_cn_on\""),
 ("RV29_call_phase_stderr_not_counted", "awk 'b { print } !b && $0 == \"CN-BEGIN\" { b = 1 }' \"$_cn_od/o/err.$_cn_on\" 2>/dev/null | grep -v -E '^\\+|^[^ ]+: line [0-9]+: |command not found$|numeric argument required$'", "true"),
 ("RV30_budget_one_second", '_cn_orc_budget=20', '_cn_orc_budget=1'),
 ("O16_diag_lines_counted", "|^[^ ]+: line [0-9]+: |command not found$|numeric argument required$'", "'"),
 ("O17_xtrace_stderr_counted", "grep -v -E '^\\+|", "grep -v -E '"),
 ("O18_xtrace_stdout_counted", "' \"$_cn_od/o/out.$_cn_on\" 2>/dev/null | grep -v '^+'", "' \"$_cn_od/o/out.$_cn_on\" 2>/dev/null"),
 ("O19_canary_dropped", 'if [ "$CN_ORC_STATE" != NOSEAM ] || [ "${CN_ORC_TOTAL:-0}" -ne 0 ]; then', 'if false; then'),
 ("O20_determinism_check_dropped", 'elif [ "$_cn_rsig_now" != "$_cn_rsig" ]; then CN_ORC_STATE=NONDET; return 0; fi', 'fi'),
 ("O21_one_repetition", 'case ${CN_ORC_REPS:-3} in \'\'|*[!0-9]*|0) _cn_orc_reps=3 ;;', 'case ${CN_ORC_REPS:-3} in \'\'|*[!0-9]*|0) _cn_orc_reps=1 ;;'),
 ("O22_no_capability_drop", ' --cap-drop ALL', ''),
 ("O23_no_tmpfs_home", ' --tmpfs /home/user', ''),
 ("O24_reader_dir_writable", '--ro-bind "$_sx_rdir" "$_sx_rdir"', '--bind "$_sx_rdir" "$_sx_rdir"'),
 ("O25_work_dir_readonly", '--bind "$_sx_wd/work" /work', '--ro-bind "$_sx_wd/work" /work'),
 ("O26_abs_path_poison_dropped", 'if [ "$_sx_poison" = 1 ]; then', 'if [ "$_sx_poison" = 9 ]; then'),
 ("O27_drive_state_leaks", '    find "${_cn_od:?}/work" -mindepth 1 -delete 2>/dev/null\n', ''),
 ("O28_alias_hardening_dropped", "        printf '\\\\shopt -u expand_aliases 2>/dev/null\\n'\n        printf '\\\\unalias -a 2>/dev/null\\n'\n", ""),
 ("O29_shadow_unset_dropped", "        printf 'unset -f %s 2>/dev/null\\n' \"$_cn_orc_shadows\"\n", ""),
 ("O30_posix_mode_dropped", "        printf 'set -o posix 2>/dev/null\\n'\n", ""),
 ("O31_trap_clear_dropped", "        printf 'trap - EXIT DEBUG ERR RETURN HUP INT TERM PIPE 2>/dev/null\\n'\n", ""),
 ("O32_xtrace_off_dropped", "        printf 'unset BASH_XTRACEFD 2>/dev/null\\n'\n        printf '{ set +x +v; } 2>/dev/null\\n'\n", ""),
 ("O34_stderr_pre_begin_counted", 'awk \'b { print } !b && $0 == "CN-BEGIN" { b = 1 }\' "$_cn_od/o/err.$_cn_on" 2>/dev/null |', 'cat "$_cn_od/o/err.$_cn_on" 2>/dev/null |'),
 ("O33_pid1_reap_isolated_dropped_proc", ' --proc /proc', ''),
 # --- round-5 lexer properties (R4-1, R4-2, R4-3, R4-7)
 ("R5-1_function_name_brace_not_counted", 'begin_candidate(FNSC, FNSL); cmdpos = 0 }\n        else cmdpos = 1', 'begin_candidate(FNSC, FNSL); cmdpos = 0 }\n        else cmdpos = 0'),
 ("R5-2_arith_for_not_recognised", '(cmdpos || cmdw == "for" || cmdw == "select") && scst == 0', '(cmdpos) && scst == 0'),
 ("R5-2_split_operator_ok", 'um("operator split by a line continuation"); return }', ' }'),
 ("R5-2_quoted_heredoc_flag_ignored", 'HDq[hdn] = hq;', 'HDq[hdn] = 1;'),
 ("R5-2_unquoted_noop_heredoc_expansion_ok", '(HDc[k] && !HDq[k] &&', '(0 && HDc[k] && !HDq[k] &&'),
 ("R5-2_continuation_not_joined", 'while (CONT[j] && j < N && t ~ /\\\\$/)', 'while (0 && CONT[j] && j < N && t ~ /\\\\$/)'),
 ("R5-7_awk_status_ignored", 'if [ "$_cn_src" -ne 0 ]', 'if false'),
 ("R5-7_glob_not_disabled", '_cn_fwas=0; set -f ;;', '_cn_fwas=0; : ;;'),
 ("R3-1_procsub_redirect_pending", 'redirpend = 0; push("C", 0, ""); cmdpos = 1; return }\n        if (c2 == ">"', 'push("C", 0, ""); cmdpos = 1; return }\n        if (c2 == ">"'),
]
for i, (mid, old, new) in enumerate(M):
    olds = old if isinstance(old, list) else [old]
    news = new if isinstance(new, list) else [new]
    bad = [(o, lib.count(o)) for o in olds if lib.count(o) != 1]
    if bad:
        open(os.path.join(out, mid + ".INAPPLICABLE"), "w").write("old text occurs %s times (site %r)\n" % (bad[0][1], bad[0][0][:60]))
        continue
    mut = lib
    for o, nw in zip(olds, news):
        mut = mut.replace(o, nw)
    open(os.path.join(out, mid + ".lib"), "w").write(mut)
PYEOF
python3 -I "$W/mk.py" "$LIBSRC" "$W" || { echo "HARNESS-ERROR mutant generation failed"; exit 2; }
inap=$(ls "$W"/*.INAPPLICABLE 2>/dev/null | wc -l)
if [ "$inap" -gt 0 ]; then
    for f in "$W"/*.INAPPLICABLE; do echo "INAPPLICABLE $(basename "$f" .INAPPLICABLE): $(cat "$f")"; done
    echo "HARNESS-ERROR $inap mutant(s) did not apply to exactly one site"; exit 2
fi

# baseline: both suites GREEN on the tracked library (a RED baseline would make every mutant look killed)
bash "$FIXT" --lib "$LIBSRC" > "$W/base.fx" 2>&1 || { echo "HARNESS-ERROR baseline fixture suite is not GREEN"; tail -3 "$W/base.fx"; exit 2; }
sh "$LIBSRC" --selftest > "$W/base.st" 2>&1 || { echo "HARNESS-ERROR baseline selftest is not GREEN"; exit 2; }

run_one() { # run_one <id>
    m=$1; L=$W/$m.lib
    if ! sh -n "$L" 2>/dev/null; then echo "INVALID $m (does not parse)" > "$W/$m.res"; return; fi
    timeout 300 bash "$FIXT" --lib "$L" > "$W/$m.fx" 2>&1
    _rc=$?
    if [ "$_rc" -eq 124 ] || [ "$_rc" -eq 137 ]; then
        # a mutant that makes the stripper loop forever is detected as a HANG: the suite never completes (an observable failure)
        echo "KILLED  $m by hang (fixture suite exceeded 300 s; the stripper no longer terminates)" > "$W/$m.res"; return
    fi
    if [ "$_rc" -ne 0 ]; then
        echo "KILLED  $m by fixtures ($(grep -c '^BAD' "$W/$m.fx") BAD rows)" > "$W/$m.res"; return
    fi
    if ! sh "$L" --selftest > "$W/$m.st" 2>&1; then echo "KILLED  $m by selftest" > "$W/$m.res"; return; fi
    timeout 900 bash "$ORAC" --lib "$L" --quick --stop-on-bad > "$W/$m.or" 2>&1
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        # a kill needs an observed BAD row; a timeout or a crash without one is NOT counted (it would reward slowness or a broken harness)
        if grep -q '^BAD' "$W/$m.or"; then echo "KILLED  $m by the oracle test ($(grep -c '^BAD' "$W/$m.or") BAD rows)" > "$W/$m.res"
        else echo "SURVIVED $m (oracle test failed with rc=$_rc but printed no BAD row: not a proven kill)" > "$W/$m.res"; fi
        return
    fi
    echo "SURVIVED $m" > "$W/$m.res"
}
if [ -n "${CN_MUT_ONLY:-}" ]; then   # developer filter: only mutants whose id matches this extended regex
    for _f in "$W"/*.lib; do _b=${_f##*/}; _b=${_b%.lib}; printf '%s\n' "$_b" | grep -Eq "$CN_MUT_ONLY" || rm -f "$_f"; done
fi
ids=$(cd "$W" && ls ./*.lib | sed 's|^\./||; s|\.lib$||')
running=0
for m in $ids; do
    run_one "$m" &
    running=$((running + 1))
    if [ "$running" -ge "$JOBS" ]; then wait -n 2>/dev/null || wait; running=$((running - 1)); fi
done
wait
killed=0; surv=0; inval=0; equiv=0
# EQUIVALENT table: id -> proof (only mutants for which the proof below holds).
#   L07_herestring_not_recognised: NOT equivalent here (the guard no longer exists; the re-expressed mutant
#   disables the here-string rule of the new tokenizer and is killed by s03/s04). The round-3 L07 (delete the
#   dead '<<<' guard of the round-2 lexer) has no counterpart: that code is gone.
eq_proof() { # eq_proof <id> -> prints the proof text for a mutant proved equivalent, nothing otherwise
    case $1 in
      RM01_fnkw_brace_counted) printf '%s' 'the mutated assignment (cmdpos after the scope name in a "function NAME" header) is dead: begin_candidate() sets scst=1 and the next word_event takes the scst branch, which assigns cmdpos=1 itself or ends in um(); every operator character assigns cmdpos on its own. Measured, not proved by exhaustion: 12 header variants (brace on the next line, ";", "&", "|", "( )", comment, double blank line, quoted word) and all 211 corpus fixtures give identical lexical and oracle results on the mutant and the original.' ;;
      RM16_esac_any_frame) printf '%s' 'the two conditions differ only when a command-position "esac" sits in a frame that has no open case; bash rejects that text ("syntax error near unexpected token esac"), and cn_certified_emission runs bash -n before the lexical half, so the difference is unreachable through the gates. An "esac" in pattern position (c1..c3 probes) is INSTRUMENT_BLIND for both. Argued from the grammar plus measured on the probes; not an exhaustive proof.' ;;
      O28_alias_hardening_dropped) printf '%s' 'the two removed lines (shopt -u expand_aliases, unalias -a) are redundant defence in depth: the generated script runs `set -o posix` then `set +o posix` before any harness line is parsed, and leaving posix mode turns expand_aliases off in a non-interactive bash, so no alias a reader defined can expand afterwards. Measured on this bash: a reader that sets expand_aliases and alias printf=true, followed by set -o posix / set +o posix, leaves a later printf unexpanded, while without the posix toggle the same printf is swallowed; O30 (posix toggle dropped) is killed. Measured, not proved from the bash source: a bash that keeps expand_aliases across that toggle would make the mutant non-equivalent, and row OC-alias-on-printf-seam-still-found would then kill it' ;;
    esac
}
for m in $ids; do
    r=$(cat "$W/$m.res")
    case $r in
        KILLED*) killed=$((killed + 1)); echo "  [ok]   $r" ;;
        INVALID*) inval=$((inval + 1)); echo "  [FAIL] $r" ;;
        SURVIVED*)
            _p=$(eq_proof "$m")
            if [ -n "$_p" ]; then equiv=$((equiv + 1)); echo "  [ok]   EQUIVALENT $m, proof: $_p"
            else surv=$((surv + 1)); echo "  [FAIL] $r"; fi ;;
        *) surv=$((surv + 1)); echo "  [FAIL] $r" ;;
    esac
done
sum_after=$(sha256sum "$LIBSRC" | cut -d' ' -f1)
if [ "$sum_before" = "$sum_after" ]; then echo "  [ok]   tracked library unchanged (sha256 $sum_before)"; else echo "  [FAIL] tracked library CHANGED during the run"; surv=$((surv + 1)); fi
echo "MUTATION-SUMMARY mutants=$(echo $ids | wc -w) killed=$killed survived=$surv invalid=$inval equivalent_documented=$equiv"
[ "$surv" -eq 0 ] && [ "$inval" -eq 0 ]
