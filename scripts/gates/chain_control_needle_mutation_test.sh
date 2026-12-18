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
JOBS=3
[ "${1:-}" = "-j" ] && JOBS=${2:-3}
command -v python3 >/dev/null 2>&1 || { echo "HARNESS-ERROR python3 absent"; exit 2; }
W=$(mktemp -d "${TMPDIR:-/tmp}/cn_mut.XXXXXX") || exit 2
trap 'rm -rf "${W:?}"' EXIT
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
 ("L08_dq_no_escape", 'if (c == "\\\\") { emit(substr(cur, col, 2)); col += 2; return }\n    if (c == "\\"") { emit(c); col++; pop(); return }', 'if (0) { emit(substr(cur, col, 2)); col += 2; return }\n    if (c == "\\"") { emit(c); col++; pop(); return }'),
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
 ("S04a_prefix_header_fnkw", 'if (scope != "" && wp && w == scope) begin_candidate(FNSC, FNSL)', 'if (scope != "" && wp && index(w, scope) == 1) begin_candidate(FNSC, FNSL)'),
 ("S04b_prefix_header_parens", 'else if (scope != "" && w == scope) {', 'else if (scope != "" && index(w, scope) == 1) {'),
 ("S05_never_count_closes", 'else if (w == "}") { if (gdepth > 0) gdepth--; ncp = 0;', 'else if (w == "}") { ncp = 0;'),
 ("S06_print_outside", 'if (i < RSl[r] || i > REl[r]) { print ""; continue }', 'if (0) { print ""; continue }'),
 ("S07_scope_ignored", 'if (scope == "") { for (i = 1; i <= N; i++) print O[i]; return }', 'if (1) { for (i = 1; i <= N; i++) print O[i]; return }'),
 ("S08_heredoc_body_lexed_as_code", 'if (hdn > 0) heredoc_bodies(); else nl()', 'nl()'),
 ("C01_selection_rc_ignored", 'if [ "$_cn_lrc" -ge 2 ]; then CN_RC=$_cn_lrc; return 0; fi', 'if false; then CN_RC=$_cn_lrc; return 0; fi'),
 ("C02_count_gets_selection_flags", '-R|-r|--include=*|--exclude=*|--exclude-dir=*|--include-dir=*) ;;', '--none-x) ;;'),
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
 ("R3-1_procsub_redirect_pending", 'redirpend = 0; push("C", 0, ""); cmdpos = 1; return }\n        if (c2 == ">"', 'push("C", 0, ""); cmdpos = 1; return }\n        if (c2 == ">"'),
]
for i, (mid, old, new) in enumerate(M):
    n = lib.count(old)
    if n != 1:
        open(os.path.join(out, mid + ".INAPPLICABLE"), "w").write("old text occurs %d times\n" % n)
        continue
    open(os.path.join(out, mid + ".lib"), "w").write(lib.replace(old, new))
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
    echo "SURVIVED $m" > "$W/$m.res"
}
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
for m in $ids; do
    r=$(cat "$W/$m.res")
    case $r in
        KILLED*) killed=$((killed + 1)); echo "  [ok]   $r" ;;
        INVALID*) inval=$((inval + 1)); echo "  [FAIL] $r" ;;
        *) surv=$((surv + 1)); echo "  [FAIL] $r" ;;
    esac
done
sum_after=$(sha256sum "$LIBSRC" | cut -d' ' -f1)
if [ "$sum_before" = "$sum_after" ]; then echo "  [ok]   tracked library unchanged (sha256 $sum_before)"; else echo "  [FAIL] tracked library CHANGED during the run"; surv=$((surv + 1)); fi
echo "MUTATION-SUMMARY mutants=$(echo $ids | wc -w) killed=$killed survived=$surv invalid=$inval equivalent_documented=$equiv"
[ "$surv" -eq 0 ] && [ "$inval" -eq 0 ]
