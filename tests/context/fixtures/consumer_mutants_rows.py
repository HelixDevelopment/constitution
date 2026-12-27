"""tests/context/fixtures/consumer_mutants_rows.py

Purpose : the rows of the WP12 mutant table (see consumer_mutants.py). fill(add, CM) calls add(name, source, kind, old, new) once per mutant.
Usage   : imported by consumer_mutants.py only.
Exit    : n/a (library). Side-effects: none.
Cross-refs: tests/context/test_consumer_mode_mutation.sh, docs/scripts/test_consumer_mode_mutation.md, §1.1.
Classification: universal (§11.4.17).
"""


def fill(add, CM):
    # kind cm = both consumer_mode suites; setup / wire / hook = the suite of that wiring
    add('m1_thin_no_hooks_passes', CM, 'cm', 'if [ "$hk" = 0 ]; then note "ok: $kind with the hooks registered', 'if true; then note "ok: $kind with the hooks registered')
    add('m2_optin_hooks_unchecked', CM, 'cm', '  [ "$hk" = 0 ] || { err "refused: the hooks are not registered', '  true || { err "refused: the hooks are not registered')
    add('m2b_optin_evidence_unchecked', CM, 'cm', '  evidence_ok "$EVID" || {', '  true || {')
    add('m3_pin_to_missing_text', CM, 'cm', 'full_text_ok() { [ -f "$ROOT/$FULLREL" ] && [ -r "$ROOT/$FULLREL" ] && [ -s "$ROOT/$FULLREL" ]; }', 'full_text_ok() { true; }')
    add('m4_pin_without_heading_ok', CM, 'cm', '    elif ! heading_present "$CFR"; then IMP=pinned-noheading', '    elif false; then IMP=pinned-noheading')
    add('r1_backup_hash_unchecked', CM, 'cm', '[ "$(sha "$bak")" = "$before" ] || die "the backup is not byte-identical', 'true || die "the backup is not byte-identical')
    add('r2_write_status_chain_broken', CM, 'cm', '&& printf \'%s\' "$ins" >>"$TMPF" && tail -c', '; printf \'%s\' "$ins" >>"$TMPF" ; tail -c')
    add('r2b_size_not_verified', CM, 'cm', '[ "$tsize" = $(( off + inslen + taillen )) ] || die', 'true || die')
    add('r2c_head_bytes_not_verified', CM, 'cm', '  cmp -s -n "$off" -- "$CF" "$TMPF" \\\n    && printf', '  true \\\n    && printf')
    add('r2d_tail_bytes_not_verified', CM, 'cm', '    && cmp -s -i "$((off + len)):$((off + inslen))" -- "$CF" "$TMPF" \\', '    && true \\')
    add('r3_postcheck_removed', CM, 'cm', '  [ "$IMP" = "$1" ] && return 0\n  err "post-check failed', '  true && return 0\n  err "post-check failed')
    add('r3b_restore_failure_exit_1', CM, 'cm', 'cp -p -- $BAK $CF"\n  exit 4', 'cp -p -- $BAK $CF"\n  exit 1')
    add('r3c_rename_mismatch_exit_1', CM, 'cm', 'cp -p -- $bak $CF"; exit 4; }; exit 1; }', 'cp -p -- $bak $CF"; exit 1; }; exit 1; }')
    add('r4_backup_dir_not_private', CM, 'cm', 'mkdir -p "$sd" && chmod 700 "$sd" ||', 'mkdir -p "$sd" ||')
    # r5 and r5b alone are EQUIVALENT: the two backup hash checks of undo cover each other (defense in depth), so only removing both is observable
    # r5 / r5b (either backup hash check of undo removed) are EQUIVALENT mutants: the two checks cover each other, so they are not listed; see docs
    add('r6_only_sessionstart', CM, 'cm', 'for ev in SessionStart PreToolUse; do', 'for ev in SessionStart; do')
    add('r7_undo_through_symlink', CM, 'cm', '  [ -f "$CF" ] && [ ! -L "$CF" ] || { err "$CF is missing or a symlink; refusing"; return 1; }\n  cur=', '  [ -f "$CF" ] || { err "$CF is missing; refusing"; return 1; }\n  cur=')
    add('r8_in_place_write', CM, 'cm', '  mv -f -- "$TMPF" "$CF" || { rm -f -- "$(STATE_FILE)"; die "rename failed', '  cat -- "$TMPF" >"$CF" || { rm -f -- "$(STATE_FILE)"; die "rename failed')
    add('r9_heading_substring', CM, 'cm', 'if (s == h || index(s, h " ") == 1 || index(s, h "\\t") == 1) f=1', 'if (index(s, h) > 0) f=1')
    add('r10_settings_local_ignored_events', CM, 'cm', '    for s in "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do\n      [ -f "$s" ] || continue\n      while', '    for s in "$ROOT/.claude/settings.json"; do\n      [ -f "$s" ] || continue\n      while')
    add('r10b_settings_local_disable_ignored', CM, 'cm', '  for s in "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do\n    [ -f "$s" ] || continue\n    if jq', '  for s in "$ROOT/.claude/settings.json"; do\n    [ -f "$s" ] || continue\n    if jq')
    add('r11_evidence_project_unbound', CM, 'cm', 'if (pr == root && now - ts <= win', 'if (1 && now - ts <= win')
    add('r11c_evidence_ts_unbound', CM, 'cm', 'if (pr == root && now - ts <= win && ts - now <= 300) ok=1', 'if (pr == root) ok=1')
    add('r11d_evidence_file_age_unbound', CM, 'cm', '  [ "$age" -le "$win" ] && [ "$age" -ge -300 ] || return 1', '  true')
    # r11e (the match regex of the evidence line unanchored) is an EQUIVALENT mutant: the later anchored sub() calls then leave the whole line in pr, which never equals the root
    add('f3b_disable_all_hooks_ignored', CM, 'cm', "jq -e '.disableAllHooks == true'", "jq -e 'false'")
    add('f3d_unknown_form_is_full', CM, 'cm', '*) echo unknown ;; esac\n}', '*) echo full ;; esac\n}')
    add('f3d2_unreadable_table_is_full', CM, 'cm', '{ [ -f "$f" ] && [ -r "$f" ]; } || { echo unknown; return; }', '{ [ -f "$f" ] && [ -r "$f" ]; } || { echo full; return; }')
    add('f3e_fence_ignored', CM, 'cm', '  if (fence != "" || rawseen || htmlblk) next\n}\'', '  if (0) next\n}\'')
    add('f3f_empty_full_text_ok', CM, 'cm', ' && [ -r "$ROOT/$FULLREL" ] && [ -s "$ROOT/$FULLREL" ]; }', ' && [ -r "$ROOT/$FULLREL" ]; }')
    add('f3g_empty_constitution_claude_ok', CM, 'cm', '        if [ -s "$CONST/CLAUDE.md" ]; then', '        if true; then')
    add('f4_bom_dropped', CM, 'cm', 'efbbbf ] && bom="$BOM"', 'efbbbf ] && bom=""')
    add('f7_optin_thin_always_ok', CM, 'cm', 'op_check; rc=$?; return "$rc"; fi', 'return 0; fi')
    add('f8_unquoted_root', CM, 'cm', "QROOT=\"$(printf '%q' \"$ROOT\")\"", 'QROOT="$ROOT"')
    add('f9_dot_slash_not_normalised', CM, 'cm', '  while (substr(r, 1, 2) == "./") r = substr(r, 3)\n  if (substr(r, 1, 1) == "/"', '  if (substr(r, 1, 1) == "/"')
    add('f9b_trailing_space_not_normalised', CM, 'cm', '  sub(/\\r$/, "", s); sub(/[ \\t]+$/, "", s)\n  if (substr(s, 1, 1)', '  sub(/\\r$/, "", s)\n  if (substr(s, 1, 1)')
    add('f9c_symlink_not_read_through', CM, 'cm', 'CFR="$(readlink -f -- "$CF" 2>/dev/null)" || CFR=""; fi', 'CFR=""; fi')
    add('f9d_pointer_not_recognised', CM, 'cm', '  elif pointer_present "$CFR"; then IMP=pointer; fi', '  fi')
    add('f10_pin_through_symlink', CM, 'cm', '  [ -L "$CF" ] && die "$CF is a symlink; refusing to write through it"\n', '')
    add('f11_help_disabled', CM, 'cm', 'case "${1:-}" in -h|--help) sed -n \'2,/^set -uo pipefail$/p\' "$0" | sed \'$d\' | sed \'s/^# \\{0,1\\}//\'; exit 0 ;; esac', ':')
    add('f11b_undo_equal_not_noop', CM, 'cm', '  if [ "$cur" = "$b" ]; then rm -f', '  if false; then rm -f')
    # s_setup_pin_any_dir (the `carriers` directory-name test of hs_ptr_is_pin removed) is an EQUIVALENT mutant: the grep that selects pointer lines only matches `carriers/full/<stem>.full.md`, so no other directory ever reaches the function
    add('s_setup_pin_without_text', 'scripts/setup.sh', 'setup', '  [ -f "$subp/carriers/full/$stem.full.md" ] || return 1', '  true')
    add('s_setup_check_block_off', 'scripts/setup.sh', 'setup', '    if [ -f "$SUB/scripts/context/consumer_mode.sh" ]; then', '    if false; then')
    add('s_setup_pin_not_accepted', 'scripts/setup.sh', 'setup', '(${esc}|carriers/full/${stemesc}\\\\.full\\\\.md)', '(${esc})')
    add('u_update_check_off', 'scripts/update.sh', 'wire', '[ -f "$cdir/scripts/context/consumer_mode.sh" ] && [ "$DRY" = 0 ]; then', 'false; then')
    add('u_update_warn_dropped', 'scripts/update.sh', 'wire', '      *) warn "update.sh: consumer import form: ${_cm_out//$\'\\n\'/ }" ;;', '      *) say "  consumer import form: ${_cm_out//$\'\\n\'/ }" ;;')
    add('u_update_no_timeout', 'scripts/update.sh', 'wire', 'then timeout -k 5 "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$1" check --root "$2" 2>&1; else', 'then bash "$1" check --root "$2" 2>&1; else')
    add('h_hook_no_run_step_nochange', 'scripts/post_update_hook.sh', 'hook', '        run_step check_consumer_mode\n', '')
    add('h_hook_warning_dropped', 'scripts/post_update_hook.sh', 'hook', '        *) warn "consumer import form: ${out//$\'\\n\'/ }"', '        *) info "consumer import form: ${out//$\'\\n\'/ }"')
    add('h_hook_no_timeout', 'scripts/post_update_hook.sh', 'hook', 'out="$(timeout -k 5 "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$cm" check', 'out="$(bash "$cm" check')
    add('h_hook_stdin_attached', 'scripts/post_update_hook.sh', 'hook', '"$cm" check --root "$PROJECT_ROOT" 2>&1 </dev/null)" || rc=$?\n    else', '"$cm" check --root "$PROJECT_ROOT" 2>&1)" || rc=$?\n    else')

    # round 3: fence tracking, hook command cutting, the five reviewer survivors
    add('n15_fence_char_not_matched', CM, 'cm', ' && substr(u, 1, 1) == fence', '')
    add('n16_fence_length_ignored', CM, 'cm', ' && RLENGTH >= flen', '')
    add('n17_closing_info_string_allowed', CM, 'cm', ' && substr(u, RLENGTH + 1) ~ /^[ \\t\\r]*$/', '')
    add('n18_inline_span_opens_fence', CM, 'cm', 'if (!(c == "`" && index(rest, "`")))', 'if (1)')
    add('n3_state_write_failure_ignored', CM, 'cm', '|| die "cannot write the state file; CLAUDE.md is unchanged, backup $bak"', '|| true')
    add('n20_optin_evidence_file_missing_ok', CM, 'cm', '  [ -f "$1" ] || return 1\n  now=', '  now=')
    add('n23_hook_timeout_silent', 'scripts/post_update_hook.sh', 'hook', '        124|137) warn "consumer import form: the check timed out', '        124|137) info "consumer import form: the check timed out')
    add('n24_setup_timeout_branch_dropped', 'scripts/setup.sh', 'setup', '        124|137) hs_warn "consumer import form: the check timed out and was skipped" ;;\n', '')
    add('n25_setup_timeout_fixed', 'scripts/setup.sh', 'setup', 'hs_to "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$SUB/scripts/context/consumer_mode.sh" check', 'hs_to 60 bash "$SUB/scripts/context/consumer_mode.sh" check')
    # WP12 follow-ups: hook wrappers and reachability, exact declared form, list-item fences, CRLF heading, backslash path
    add('fu15_crlf_heading_lf', CM, 'cm', "then heol=$'\\r'; fi", 'then heol=""; fi')
    add('fu16_backslash_root_via_awk_v', CM, 'cm', '  CM_ROOT="$ROOT" awk -v now="$now" -v win="$win" \'\n    BEGIN { root = ENVIRON["CM_ROOT"] }', '  awk -v root="$ROOT" -v now="$now" -v win="$win" \'\n    BEGIN { }')
    # Round 2 of the WP12 follow-ups: the hook recogniser is a closed list (no shell parsing) and the fence reader keeps a container stack.
    # Kind hk = the shapes suite first, then both consumer_mode suites. Rows a1..a12 adopt the 12 mutants of the round-1 independent review;
    # a2/a3/a4/a5/a6/a11 mutated the old reachability and flag parser, which no longer exists, so their behaviours are mutated at the
    # new seams (operator tail, flag, interpreter pairing) and pinned by the 161 executed shapes.
    add('a1_exact_event_ignored', CM, 'hk', '[ "$e" = "$2" ] && [ "$cmd" = "$1" ]', '[ "$cmd" = "$1" ]')
    add('a2_operator_tail_ignored', CM, 'hk', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]}"\n', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]%%[;&|]*}"; p="${p% }"\n')
    add('a3_chain_tail_ignored', CM, 'hk', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]}"\n', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]%% &&*}"\n')
    add('a4_flag_stripped_node_check', CM, 'hk', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]}"\n', '  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]}"; p="${p#-[a-zA-Z-]* }"\n')
    add('a5_nohup_wrapper_accepted', CM, 'hk', '  [[ "$c" =~ $re_cmd ]] || return 1\n', '  c="${c#nohup }"; [[ "$c" =~ $re_cmd ]] || return 1\n')
    add('a6_assignment_prefix_accepted', CM, 'hk', '  [[ "$c" =~ $re_cmd ]] || return 1\n', '  c="${c#*=* }"; [[ "$c" =~ $re_cmd ]] || return 1\n')
    add('a8_five_spaces_is_fence', CM, 'hk', 'if (sp >= 5) { w = 1; fl = "x"; x5 = 1 }', 'if (0) { w = 1; fl = "x"; x5 = 1 }')
    add('a10_heading_always_crlf', CM, 'hk', "head -n1 -- \"$CF\" | grep -q $'\\r$'; then heol", "head -n1 -- \"$CF\" | grep -q .; then heol")
    add('a11_interpreter_not_fitted_to_file', CM, 'hk', '  case "$intr:$rel" in bash:*.sh|bash:*.bash|sh:*.sh|python3:*.py|node:*.js|node:*.mjs|node:*.cjs) ;; *) return 1 ;; esac', '  :')
    add('a12_pointer_root_lost', CM, 'hk', 'BEGIN { root = ENVIRON["CM_ROOT"] } /^> Base', 'BEGIN { } /^> Base')
    add('f3a_comment_hook_accepted', CM, 'hk', "(bash|sh|python3|node) (.+)$'", "(bash|sh|python3|node) ([^ ]+)( #.*)?$'")
    add('f3c_hook_file_not_required', CM, 'hk', '  [ -f "$ROOT/$rel" ] && [ -r "$ROOT/$rel" ] || return 1\n', '')
    add('n21_hook_multiline_command_read', CM, 'hk', ' (test("[\\\\n\\\\r]") | not) and', '')
    add('fu1_timeout_not_a_template', CM, 'hk', "'^(timeout [1-9][0-9]*", "'^(timeoutX [1-9][0-9]*")
    add('fu2_timeout_duration_optional', CM, 'hk', "'^(timeout [1-9][0-9]*[smhd]? )?(bash", "'^(timeout ([1-9][0-9]*[smhd]? )?)?(bash")
    add('fu10_exact_form_any_command', CM, 'hk', '[ "$e" = "$2" ] && [ "$cmd" = "$1" ] && [ -f', '[ "$e" = "$2" ] && [ -f')
    add('fu11_exact_form_file_not_required', CM, 'hk', ' && [ -f "$CONST/$file" ] && [ -r "$CONST/$file" ]; then return 0; fi', '; then return 0; fi')
    add('t1_template_not_tied_to_table', CM, 'hk', '    [ "$decl" = 1 ] && [ "$hit" = 1 ] || return 1\n', '')
    add('t2_marker_not_required', CM, 'hk', '  [[ "$rel" == *"$MARK"* ]] || return 1\n', '')
    add('t3_dotdot_accepted', CM, 'hk', '  case "$rel" in *..*|*//*) return 1 ;; esac\n', '')
    add('t4_unquoted_path_with_space_root', CM, 'hk', '    [[ "$ROOT$ROOT_ARG$ROOT_LOGICAL" =~ [^A-Za-z0-9_./:@%+,=-] ]] && return 1', '    :')
    add('e1_exact_row_not_tied_to_file', CM, 'hk', ' && hook_tied "$cmd" "$REL/$file"; then', '; then')
    add('e2_table_file_dotdot_ok', CM, 'hk', ' && [[ "$file" != *..* ]]', '')
    add('e3_table_last_row_dropped', CM, 'hk', ' || [ -n "$e$cmd$file" ]; do', '; do')
    add('e4_table_crlf_not_cut', CM, 'hk', '    file="${file%$\'\\r\'}"\n', '')
    add('e5_table_absolute_file_ok', CM, 'hk', ' && [[ "$file" != /* ]]', '')
    add('b1_fence_item_stack_not_popped', CM, 'hk', '      while (d > 0 && ci[d] > ind) d--\n', '')
    add('b2_fence_lazy_continuation_dropped', CM, 'hk', '      if (!bs && para && d < d0) d = d0\n', '')
    add('b3_fence_marker_alone_not_item', CM, 'hk', '            if (r ~ /^[ \\t]*$/) { w = 1; fl = ""; empty = 1 }', '            if (0) { w = 1; fl = ""; empty = 1 }')
    add('b4_fence_nested_marker_single', CM, 'hk', '            if (x5 || empty) break\n', '            break\n')
    add('b5_fence_empty_item_not_closed_by_blank', CM, 'hk', 'if (lastempty && d > 0) d--; ', '')
    add('b6_fence_open_in_continuation_not_listed', CM, 'hk', 'flist = (d > 0); fcind = (d > 0) ? ci[d] : 0;', 'flist = ismk; fcind = (d > 0) ? ci[d] : 0;')
    add('b7_fence_tab_columns_ignored', CM, 'hk', 'w += 4 - ((col0 + w) % 4); else break }\n  return w', 'w += 4; else break }\n  return w')
    # fu13 (a list marker indented 4 or more always counts as a list) and fu14 (a list-fence closing line may be indented any amount past the item
    # content) are EQUIVALENT mutants: a line that is still part of the item is indented, so it can never equal an import line, and the first
    # dedented line ends the item and its fence either way; the CommonMark shapes are kept and pinned by cases that document them.
    # Round 3 of the WP12 follow-ups: the 16 mutants of the round-2 independent review (v1..v16, re-expressed on the new code), the new fence
    # helpers (break, heading, quote paragraph, HTML) and the new hook checks (whole seconds, NUL, whole-token tie, symlinked root)
    add('v2_broken_table_is_no_table', CM, 'hk', '[ "$decl" = 1 ] && [ "$hit" = 1 ] || return 1', '[ "$decl" = 0 ] || [ "$hit" = 1 ] || return 1')
    add('v3_sh_runs_bash_file', CM, 'hk', '|sh:*.sh|', '|sh:*.sh|sh:*.bash|')
    add('v4_unreadable_hook_ok', CM, 'hk', '  [ -f "$ROOT/$rel" ] && [ -r "$ROOT/$rel" ] || return 1\n  if [ -f "$CONST/config/ctx_hook_commands.tsv" ]', '  [ -f "$ROOT/$rel" ] || return 1\n  if [ -f "$CONST/config/ctx_hook_commands.tsv" ]')
    add('v5_duration_any_letter', CM, 'hk', "'^(timeout [1-9][0-9]*[smhd]? )?(bash", "'^(timeout [1-9][0-9]*[a-zA-Z]? )?(bash")
    add('v6_leading_dot_path', CM, 'hk', "re_r='^[A-Za-z0-9_][", "re_r='^[A-Za-z0-9_.][")
    add('v7_digits_limit', CM, 'hk', 'mw - 1 > 9', 'mw - 1 > 10')
    # v14 (fcind = ci[1]) is EQUIVALENT: an import counts only at column 0 (norm() refuses any indented line), where every container and so every fence of an item has already ended
    add('v9_code_indent_5', CM, 'hk', 'lead >= 4)', 'lead >= 5)')
    add('v11_para_after_fence_close', CM, 'hk', '{ fence = ""; para = 0; next }', '{ fence = ""; para = 1; next }')
    add('v13_cr_in_empty_marker', CM, 'hk', '            r = substr(fl, mw + 1); sub(/\\r$/, "", r)\n', '            r = substr(fl, mw + 1)\n')
    add('w6_break_mixed_chars', CM, 'hk', '  for (i = 2; i <= n; i++) if (substr(t, i, 1) != c) return 0', '  for (i = 2; i <= n; i++) if (substr(t, i, 1) !~ /[-*_]/) return 0')
    add('w7_break_needs_two', CM, 'hk', '  if (n < 3) return 0\n  c = substr(t, 1, 1)', '  if (n < 2) return 0\n  c = substr(t, 1, 1)')
    add('w9_heading_seven_marks', CM, 'hk', 'str ~ /^(#|##|###|####|#####|######)([ \\t\\r]|$)/', 'str ~ /^#+([ \\t\\r]|$)/')
    add('w13_one_line_comment_opens_block', CM, 'hk', '  if (substr(l, 1, 4) == "<!--") return index(l, "-->") ? 3 : 1', '  if (substr(l, 1, 4) == "<!--") return 1')
    add('w14_html_block_lines_parsed', CM, 'hk', '    else if (htmlblk) {', '    else if (0) {')
    add('w16_timeout_zero_ok', CM, 'hk', "'^(timeout [1-9][0-9]*[smhd]? )?(bash", "'^(timeout [0-9][0-9]*[smhd]? )?(bash")
    add('w17_timeout_fraction_ok', CM, 'hk', "'^(timeout [1-9][0-9]*[smhd]? )?(bash", "'^(timeout [1-9][0-9.]*[smhd]? )?(bash")
    add('w18_nul_command_read', CM, 'hk', ' and (contains("\\u0000") | not)', '')
    add('w19_tie_by_substring', CM, 'hk', "case \"${after:0:1}\" in ''|' '|'\"') return 0 ;; esac", 'case "${after:0:1}" in *) return 0 ;; esac')
    add('w20_tie_before_char_any', CM, 'hk', "case \"${before: -1}\" in ''|' '|'\"'|/) case", 'case "${before: -1}" in *) case')
    add('w21_symlinked_root_not_tested', CM, 'hk', '[[ "$ROOT$ROOT_ARG$ROOT_LOGICAL" =~', '[[ "$ROOT" =~')
    add('w24_item_text_x_is_five_spaces', CM, 'hk', 'if (ismk) para = (!empty && !x5 &&', 'if (ismk) para = (!empty && fl != "x" &&')
    # v8 (an ordered marker 01. interrupts a paragraph like 1.) is an EQUIVALENT mutant: 0 differences in 7000 random documents from the fuzz vocabularies (two seeds, 3000 and 4000), measured in round 4 (the same mutant had 0 in the reviewer's 2500)
    # v10 (the inner break test of the marker loop removed) is an EQUIVALENT mutant: the outer test (not isbreak) already skips the loop for a break line; 0 differences in 7000 random documents, round 4
    add('v12_quote_not_block_start', CM, 'hk', 'if (isheading(fl) || fl ~ /^>/ || isbreak(fl) || hk == 1', 'if (isheading(fl) || isbreak(fl) || hk == 1')
    add('v15_blank_keeps_para', CM, 'hk', 'if (blank) { para = 0; qp = 0; htmlblk = 0;', 'if (blank) { qp = 0; htmlblk = 0;')
    add('v16_heading_keeps_para', CM, 'hk', '      else if (und || isheading(fl) || isbreak(fl) || hk == 1', '      else if (und || isbreak(fl) || hk == 1')
    add('w1_item_heading_is_paragraph', CM, 'hk', '!(isheading(fl) || isbreak(fl) || hk == 1 || hk == 2 || hk == 3)))', '!(isbreak(fl) || hk == 1 || hk == 2 || hk == 3)))')
    add('w2_item_break_is_paragraph', CM, 'hk', '!(isheading(fl) || isbreak(fl) || hk == 1 || hk == 2 || hk == 3)))', '!(isheading(fl) || hk == 1 || hk == 2 || hk == 3)))')
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w3_item_html_is_paragraph', CM, 'hk', '!(isheading(fl) 
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w4_item_quote_is_paragraph', CM, 'hk', '(fl ~ /^>/ ? (q
    add('w5_quote_never_paragraph', CM, 'hk', '      else if (fl ~ /^>/) { para = qpara(fl); qp = para }', '      else if (fl ~ /^>/) { para = 0 }')
    add('w10_raw_html_not_refused', CM, 'hk', 'if (hk == 1 || hk == 4 || (hk == 2 &&', 'if (hk == 4 || (hk == 2 &&')
    add('w11_html_block_not_refused', CM, 'hk', 'else if (hk == 2) htmlblk = 1', 'else if (hk == 2) hk = 2')
    add('w12_html_block_never_ends', CM, 'hk', 'if (blank) { para = 0; qp = 0; htmlblk = 0;', 'if (blank) { para = 0; qp = 0;')
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w15_quote_prefix_html_missed', CM, 'hk', '  while (h ~ 
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w22_html_in_item_not_refused', CM, 'hk', '(hk == 2 && (
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w23_raw_start_in_html_block_missed', CM, 'hk', 'k = htm
    # ROUND 4: row removed (redundant for safety): because the later rules (block quote in a list item, link definition, lone CR, VT/FF) refuse the shapes that killed it, the mutant differs from the script only by
    # refusing LESS, and every extra acceptance was correct (markdown-it agrees): 0 false ok in 12000+ random documents. Original row: add('w25_quote_lazy_marker_not_refused', CM, 'hk', 'if (qp &
    add('w26_quote_fence_not_refused', CM, 'hk', 'if (!code && fl ~ /^>/ && (d > 0 || qfenced(fl))) rawseen = 1', 'if (0) rawseen = 1')
    add('w27_setext_dash_underline_missed', CM, 'hk', '(fl ~ /^=+[ \\t\\r]*$/ || fl ~ /^-+[ \\t\\r]*$/)) und = 1', '(fl ~ /^=+[ \\t\\r]*$/)) und = 1')
    add('w28_type7_interrupts_paragraph', CM, 'hk', '  if (pr) return 0\n', '')
    add('w29_div_not_a_block_name', CM, 'hk', '|div|dl|', '|dl|')
    add('w30_quote_prefix_html_para_known', CM, 'hk', '    if (index(l, "</pre>")', '    if (index(l, "</PRE>")')

    # Round 4 of the WP12 follow-ups: the reviewer's round-3 mutants (n3..n10 on the quote-paragraph, raw HTML and logical-root seams) adopted.
    # With a block quote inside a list item refused outright, a heading or a break in an item quote can no longer reach qpara; n3/n4 are
    # observable only for a quote at the top level, pinned by the R4 shapes
    add('n3_qpara_heading', CM, 'hk', 'if (q == "" || isheading(q) || isbreak(q)', 'if (q == "" || isbreak(q)')
    add('n4_qpara_break', CM, 'hk', 'if (q == "" || isheading(q) || isbreak(q)', 'if (q == "" || isheading(q)')
    add('n8_logical_root_not_tested', CM, 'hk', '"$ROOT$ROOT_ARG$ROOT_LOGICAL"', '"$ROOT$ROOT_ARG"')
    add('n9_textarea_not_raw', CM, 'hk', '/^<(pre|script|style|textarea)', '/^<(pre|script|style)')
    add('n10_details_not_block', CM, 'hk', '|dd|details|', '|dd|')
    add('n14b_item_quote_not_refused', CM, 'hk', 'if (!code && fl ~ /^>/ && (d > 0 || qfenced(fl))) rawseen = 1', 'if (!code && fl ~ /^>/ && (d > 0 || qfenced(fl))) rawseen = 1')
    add('n30_lone_cr_not_refused', CM, 'hk', 'if (s ~ /\\r./) rawseen = 1', 'if (0) rawseen = 1')
    add('n31_linkdef_not_refused', CM, 'hk', 'if (linkdef(fl, d > 0)) rawseen = 1', 'if (0) rawseen = 1')
    add('n32_html_vt_ff_not_a_boundary', CM, 'hk', '/^<(pre|script|style|textarea)([ \\t\\r\\v\\f>]|$)/', '/^<(pre|script|style|textarea)([ \\t\\r>]|$)/')
    add('n33_html_block_name_vt_ff_not_a_boundary', CM, 'hk', 'ul)([ \\t\\r\\v\\f>]|\\/>|$)/) return 2', 'ul)([ \\t\\r>]|\\/>|$)/) return 2')
    add('n5_qpara_empty', CM, 'hk', 'if (q == "" || isheading(q)', 'if (isheading(q)')
    add('n6_quoted_tag_not_refused', CM, 'hk', 'if (l ~ /"/ || index(l, "\\047")) return 4', 'if (0) return 4')
    add('n7_setext_eq_missed', CM, 'hk', '(fl ~ /^=+[ \\t\\r]*$/ || fl ~ /^-+[ \\t\\r]*$/)', '(fl ~ /^-+[ \\t\\r]*$/)')
    add('n11_type7_close_tag_missed', CM, 'hk', ' || l ~ /^<\\/[a-z][a-z0-9-]*[ \\t]*>[ \\t\\r]*$/) return 2', ') return 2')
    add('n12_cdata_not_raw', CM, 'hk', 'if (substr(l, 1, 9) == "<![cdata[") return index(l, "]]>") ? 3 : 1', '')
    add('n13_pi_not_raw', CM, 'hk', 'if (substr(l, 1, 2) == "<?") return index(l, "?>") ? 3 : 1', '')
    add('n14_qfenced_tilde', CM, 'hk', '  return (q ~ /^(```|~~~)/)', '  return (q ~ /^```/)')
    add('n15_setext_any_depth', CM, 'hk', 'if (para && d == d0 && (fl ~ /^=+', 'if (para && (fl ~ /^=+')
    add('n34_linkdef_in_item_accepted', CM, 'hk', '  if (inbox) return 1\n', '')
    add('n35_linkdef_no_destination_accepted', CM, 'hk', '  if (rest == "") return 1\n', '')
    add('n36_linkdef_open_title_accepted', CM, 'hk', '  if (n % 2) return 1\n', '')
