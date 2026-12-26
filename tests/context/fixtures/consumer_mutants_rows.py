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
    add('f3e_fence_ignored', CM, 'cm', '  if (fence != "") next\n}\'', '  if (0) next\n}\'')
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
    add('a2_operator_tail_ignored', CM, 'hk', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]}"\n', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]%%[;&|]*}"; p="${p% }"\n')
    add('a3_chain_tail_ignored', CM, 'hk', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]}"\n', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]%% &&*}"\n')
    add('a4_flag_stripped_node_check', CM, 'hk', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]}"\n', '  intr="${BASH_REMATCH[3]}"; p="${BASH_REMATCH[4]}"; p="${p#-[a-zA-Z-]* }"\n')
    add('a5_nohup_wrapper_accepted', CM, 'hk', '  [[ "$c" =~ $re_cmd ]] || return 1\n', '  c="${c#nohup }"; [[ "$c" =~ $re_cmd ]] || return 1\n')
    add('a6_assignment_prefix_accepted', CM, 'hk', '  [[ "$c" =~ $re_cmd ]] || return 1\n', '  c="${c#*=* }"; [[ "$c" =~ $re_cmd ]] || return 1\n')
    add('a8_five_spaces_is_fence', CM, 'hk', 'if (sp >= 5) { w = 1; fl = "x" }', 'if (0) { w = 1; fl = "x" }')
    add('a10_heading_always_crlf', CM, 'hk', "head -n1 -- \"$CF\" | grep -q $'\\r$'; then heol", "head -n1 -- \"$CF\" | grep -q .; then heol")
    add('a11_interpreter_not_fitted_to_file', CM, 'hk', '  case "$intr:$rel" in bash:*.sh|bash:*.bash|sh:*.sh|python3:*.py|node:*.js|node:*.mjs|node:*.cjs) ;; *) return 1 ;; esac', '  :')
    add('a12_pointer_root_lost', CM, 'hk', 'BEGIN { root = ENVIRON["CM_ROOT"] } /^> Base', 'BEGIN { } /^> Base')
    add('f3a_comment_hook_accepted', CM, 'hk', "(bash|sh|python3|node) (.+)$'", "(bash|sh|python3|node) ([^ ]+)( #.*)?$'")
    add('f3c_hook_file_not_required', CM, 'hk', '  [ -f "$ROOT/$rel" ] && [ -r "$ROOT/$rel" ] || return 1\n', '')
    add('n21_hook_multiline_command_read', CM, 'hk', '| select(type == "string" and (test("[\\\\n\\\\r]") | not))', '')
    add('fu1_timeout_not_a_template', CM, 'hk', "'^(timeout [0-9]+", "'^(timeoutX [0-9]+")
    add('fu2_timeout_duration_optional', CM, 'hk', "'^(timeout [0-9]+(\\.[0-9]+)?[smhd]? )?(bash", "'^(timeout ([0-9]+(\\.[0-9]+)?[smhd]? )?)?(bash")
    add('fu10_exact_form_any_command', CM, 'hk', '[ "$e" = "$2" ] && [ "$cmd" = "$1" ] && [ -f', '[ "$e" = "$2" ] && [ -f')
    add('fu11_exact_form_file_not_required', CM, 'hk', ' && [ -f "$CONST/$file" ] && [ -r "$CONST/$file" ]; then return 0; fi', '; then return 0; fi')
    add('t1_template_not_tied_to_table', CM, 'hk', '    [ "$decl" = 1 ] && [ "$hit" = 1 ] || return 1\n', '')
    add('t2_marker_not_required', CM, 'hk', '  [[ "$rel" == *"$MARK"* ]] || return 1\n', '')
    add('t3_dotdot_accepted', CM, 'hk', '  case "$rel" in *..*|*//*) return 1 ;; esac\n', '')
    add('t4_unquoted_path_with_space_root', CM, 'hk', '    [[ "$ROOT" =~ [^A-Za-z0-9_./:@%+,=-] ]] && return 1', '    :')
    add('e1_exact_row_not_tied_to_file', CM, 'hk', ' && [[ "$cmd" == *"$REL/$file"* ]]; then', '; then')
    add('e2_table_file_dotdot_ok', CM, 'hk', ' && [[ "$file" != *..* ]]', '')
    add('e3_table_last_row_dropped', CM, 'hk', ' || [ -n "$e$cmd$file" ]; do', '; do')
    add('e4_table_crlf_not_cut', CM, 'hk', '    file="${file%$\'\\r\'}"\n', '')
    add('e5_table_absolute_file_ok', CM, 'hk', ' && [[ "$file" != /* ]]', '')
    add('b1_fence_item_stack_not_popped', CM, 'hk', '      while (d > 0 && ci[d] > ind) d--\n', '')
    add('b2_fence_lazy_continuation_dropped', CM, 'hk', '      if (!bs && para && d < d0) d = d0\n', '')
    add('b3_fence_marker_alone_not_item', CM, 'hk', '            if (r ~ /^[ \\t]*$/) { w = 1; fl = ""; empty = 1 }', '            if (0) { w = 1; fl = ""; empty = 1 }')
    add('b4_fence_nested_marker_single', CM, 'hk', '            if (fl == "x" || empty) break\n', '            break\n')
    add('b5_fence_empty_item_not_closed_by_blank', CM, 'hk', 'if (lastempty && d > 0) d--; ', '')
    add('b6_fence_open_in_continuation_not_listed', CM, 'hk', 'flist = (d > 0); fcind = (d > 0) ? ci[d] : 0;', 'flist = ismk; fcind = (d > 0) ? ci[d] : 0;')
    add('b7_fence_tab_columns_ignored', CM, 'hk', 'w += 4 - ((col0 + w) % 4); else break }\n  return w', 'w += 4; else break }\n  return w')
    # fu13 (a list marker indented 4 or more always counts as a list) and fu14 (a list-fence closing line may be indented any amount past the item
    # content) are EQUIVALENT mutants: a line that is still part of the item is indented, so it can never equal an import line, and the first
    # dedented line ends the item and its fence either way; the CommonMark shapes are kept and pinned by cases that document them.
