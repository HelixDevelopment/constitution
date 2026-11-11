#!/usr/bin/env bash
# tests/release/test_release_tooling_mutations.sh — paired mutation test (§1.1, §11.4.194(6)(d)) of the
# three release scripts and their suites in tests/release/.
#
# Each mutant is one exact text replacement in a temp copy of a script (the replacement must match
# exactly once, otherwise the mutant is reported STALE and the test fails); the matching suite is then
# run against the copy (TAR_SCRIPT / DRF_SCRIPT / RRE_SCRIPT) and must FAIL. A control copy without a
# change must PASS, so a broken harness cannot read as "all killed".
#
# Mutants: T2-T4, T6, D1, D5 are the reviewer's mutants of docs/qa/review_rel734c_2026_11_11.md,
# adopted verbatim (the same replaced line, CON-227); T5 is the reviewer's mutant "gitea rc 3 reported
# as OK" re-applied to the rc 3 branch rewritten by CON-233; O1-O7 are the fixer's own; round 2 adds F1, F6 and the adopted reviewer mutants R2, R5, R6;
# round 3 adopts the reviewer's N1 (redaction without the g flag), N2 (400-byte cap removed) and N4 (F6 "names
# CHANGELOG.md" satisfied by git's own text; the script's own message is now the one final line, so the same
# mutant is applied to that line) on the single redact-then-cut helper, and adds the fixer's own P1-P10.
#
# Round 4 (structural, CON-234 class): the helper, the temp-file handling and the captured stderr were
# rewritten, so every earlier mutant whose replaced text no longer exists is re-applied to the line that
# now does the same job (named in the comment beside it); the reviewer's round-3 mutants Q1-Q12 are adopted
# (verbatim where their text still exists: Q4, Q5, Q6, Q10; re-applied to the new construct otherwise), and
# the fixer adds S1-S14. A helper mutant is run against tests/release/test_redact_cut.sh first and, when
# that suite passes, against the tag suite (end to end through the real tag script).
#
# Usage: bash tests/release/test_release_tooling_mutations.sh [--only NAME]
# Exit 0 when the control passes and every mutant is killed or (meq lines only) recorded equivalent with its probe;
# last line "RESULT: killed=N survived=M equivalent=E ...". Equivalent mutants: Q12, S11 (round4/equivalence_probe_q12_s11.txt).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
ONLY=""; [ "${1:-}" = "--only" ] && ONLY="${2:-}"
W="$(mktemp -d "${TMPDIR:-/tmp}/rtm_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT INT TERM
killed=0 survived=0 stale=0 ctrl_bad=0 equivalent=0

TAR="$ROOT/scripts/release/tag_and_release.sh"; DRF="$ROOT/scripts/release/derive_release_facts.sh"
RRE="$ROOT/scripts/release/render_release_entry.py"
LIB="$ROOT/scripts/release/redact_cut.sh"; PUB="$ROOT/scripts/release_publish_gitea.sh"
# place SRC (a script, or the helper) into its own directory D with the helper where the scripts look for
# it (beside the release scripts, and under release/ for the publisher); the helper copy is the mutated one
# when SRC is the helper
setup_dir() { # setup_dir D SRC -> prints the path of SRC's copy
  local d="$1" src="$2"; mkdir -p "$d/release"
  case "$src" in *redact_cut.sh) cp -- "$src" "$d/redact_cut.sh"; cp -- "$src" "$d/release/redact_cut.sh"
                  cp -- "$TAR" "$d/tag_and_release.sh"; cp -- "$PUB" "$d/release_publish_gitea.sh"; printf '%s' "$d/redact_cut.sh" ;;
    *) cp -- "$LIB" "$d/redact_cut.sh"; cp -- "$LIB" "$d/release/redact_cut.sh"; cp -- "$src" "$d/$(basename "$src")"; printf '%s' "$d/$(basename "$src")" ;;
  esac
}

# mutate NAME SRC OLD NEW -> prints the path of the mutated copy, or nothing when OLD is not found once
mutate() {
  local d="$W/$1" out
  out="$(setup_dir "$d" "$2")"
  python3 -I - "$2" "$out" "$3" "$4" <<'PY' || return 1
import sys
src, out, old, new = sys.argv[1:5]  # out is the copy placed by setup_dir; it is rewritten with the replacement
s = open(src, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(1)
open(out, "w", encoding="utf-8").write(s.replace(old, new))
PY
  printf '%s' "$out"
}
suite_for() { case "$1" in *tag_and_release.sh) echo "TAR_SCRIPT $HERE/test_tag_and_release.sh" ;;
  *redact_cut.sh) echo "TAR_SCRIPT $HERE/test_tag_and_release.sh" ;;
  *release_publish_gitea.sh) echo "PUBLISH_SCRIPT $HERE/test_publish_gitea.sh" ;;
  *derive_release_facts.sh) echo "DRF_SCRIPT $HERE/test_derive_release_facts.sh" ;;
  *render_release_entry.py) echo "RRE_SCRIPT $HERE/test_render_release_entry.sh" ;; esac; }
runs() { # runs SCRIPTCOPY ORIGINAL -> rc of the matching suite against the copy
  local v t c="$1" tmp; read -r v t <<<"$(suite_for "$2")"
  # every suite run gets its own TMPDIR inside $W, so files a mutant leaves behind (a kept run directory,
  # persisted stderr) are removed with $W and never pile up in the caller's TMPDIR
  tmp="$(mktemp -d "$W/tmp.XXXXXX")"; : "${tmp:?}"
  # a helper mutant: its own unit suite first, then the tag suite against the tag script beside it
  case "$2" in *redact_cut.sh)
    env TMPDIR="$tmp" RC_LIB="$1" bash "$HERE/test_redact_cut.sh" >"$W/last.out" 2>&1 || return 1
    c="$(dirname "$1")/tag_and_release.sh" ;; esac
  env TMPDIR="$tmp" "$v=$c" bash "$t" >"$W/last.out" 2>&1
}

# control: unmodified copies pass their suites
for f in "$TAR" "$DRF" "$RRE" "$PUB" "$LIB"; do
  [ -n "$ONLY" ] && [ "$ONLY" != control ] && continue
  cpy="$(setup_dir "$W/ctrl_$(basename "$f")" "$f")"
  if runs "$cpy" "$f"; then echo "PASS control $(basename "$f") passes its suite"
  else ctrl_bad=$((ctrl_bad+1)); echo "FAIL control $(basename "$f") does not pass its suite: $(tail -n 1 "$W/last.out")"; fi
done

m() { # m NAME SRC OLD NEW
  [ -n "$ONLY" ] && [ "$ONLY" != "$1" ] && return 0
  local p; p="$(mutate "$1" "$2" "$3" "$4")" || { stale=$((stale+1)); echo "FAIL $1 STALE: the replaced text is not found exactly once in $(basename "$2")"; return 0; }
  if runs "$p" "$2"; then survived=$((survived+1)); echo "FAIL $1 SURVIVED ($(tail -n 1 "$W/last.out"))"
  else killed=$((killed+1)); echo "PASS $1 killed ($(grep -m1 '^FAIL' "$W/last.out" | cut -c1-120))"; fi
}

meq() { # meq NAME SRC OLD NEW EVIDENCE: a mutant recorded as EQUIVALENT (no observable difference) with the
  # probe that shows why; it must still apply exactly once, and it is re-run every time so a later change
  # that makes it killable is reported (then turn it into an m line with a killing test)
  [ -n "$ONLY" ] && [ "$ONLY" != "$1" ] && return 0
  local p; p="$(mutate "$1" "$2" "$3" "$4")" || { stale=$((stale+1)); echo "FAIL $1 STALE: the replaced text is not found exactly once in $(basename "$2")"; return 0; }
  if runs "$p" "$2"; then equivalent=$((equivalent+1)); echo "PASS $1 equivalent, survives as recorded (evidence: $5)"
  else killed=$((killed+1)); echo "PASS $1 killed although recorded equivalent: review the record ($(grep -m1 '^FAIL' "$W/last.out" | cut -c1-120))"; fi
}

# --- reviewer mutants of the v73.4 review, verbatim (T2-T6, D1, D5); T5 re-applied to the CON-233 rc 3 line ---
m T2 "$TAR" 'is_ok() { local s; s="$(remote_state "$1")"; [ "$s" = "$SHA $TAGOBJ $SHA" ]; }' \
            'is_ok() { local s; s="$(remote_state "$1")"; [ "${s%% *}" = "$SHA" ]; }'
m T3 "$TAR" '    [ "$ro" = "$(git rev-parse "refs/tags/$TAG")" ] || abort "$r has a different $TAG object ($ro); never replaced (§11.4.113)"' \
            '    true'
m T4 "$TAR" '[ -z "$(git status --porcelain --untracked-files=normal 2>/dev/null)" ] || abort "working tree is not clean"' 'true'
m T6 "$TAR" '[ "$(git rev-parse HEAD)" = "$SHA" ] || abort "HEAD $(git rev-parse HEAD) != $SHA"' 'true'
GT='        3) if printf '"'"'%s\n'"'"' "$gerr" | grep -q '"'"'^SKIPPED-NO-TOKEN:'"'"'; then gap'
m T5 "$TAR" "$GT" '        3) if true; then printf "OK RELEASE $spec SKIPPED-OR-REFUSED rc=3 (token absent or precondition)"; gap'
m D1 "$DRF" "coalesce(closure_date,'') > '\$PREV_DATE'" "coalesce(closure_date,'') >= '\$PREV_DATE'"
m D5 "$DRF" "(reproduction_state!='UNSET' or investigation_state!='UNSET')" "(reproduction_state!='UNSET' )"
# --- fixer's earlier mutants; O1, O2 re-applied to the round-4 lines (captured stderr in a variable) ---
FP='    printf '"'"'%s\n'"'"' "$(printf '"'"'%s'"'"' "$ferr" | rc_redact_cut 400)"'
m O1 "$TAR" "$FP" '    printf '"'"'%s\n'"'"' "$ferr"'
m O2 "$TAR" "$GT" '        3) if true; then gap'
m O3 "$DRF" 'if [ -e "$QFAIL" ]; then' 'if false; then'
m O4 "$DRF" 'q() { sqlite3 -readonly -batch -noheader "$DB" "$1" || { echo query >>"$QFAIL"; return 1; }; }' 'q() { sqlite3 -readonly -batch -noheader "$DB" "$1"; }'
m O7 "$DRF" 'qa() { sqlite3 -readonly -batch -noheader -ascii "$DB" "$1" || { echo query >>"$QFAIL"; return 1; }; }' 'qa() { sqlite3 -readonly -batch -noheader -ascii "$DB" "$1"; }'
m O5 "$DRF" 'exec 4>&1 >"$DBDIR/out"' 'exec 4>&1'
m O6 "$RRE" '    if unrendered:' '    if False:'
# --- round 2: F1 (cut before redacting), R2, R5, F6; R6 (gitea temp file kept) re-applied as "the captured
# gitea stderr is persisted in the run directory and never removed" ---
m F1 "$TAR" "$FP" '    printf '"'"'%s\n'"'"' "$(printf '"'"'%s'"'"' "$ferr" | head -c 400 | rc_redact_cut 400)"'
m R2 "$TAR" "grep -q '^SKIPPED-NO-TOKEN:'; then gap" "grep -q 'SKIPPED-NO-TOKEN'; then gap"
m R5 "$DRF" '"$DBDIR/out" "$DBDIR/qfail" "$EXTERR"; do' '"$DBDIR/qfail" "$EXTERR"; do'
m R6 "$TAR" '      gerr="$(bash scripts/release_publish_gitea.sh "${args[@]}" 2>&1 >/dev/null)"; rc=$?' \
            '      gerr="$(bash scripts/release_publish_gitea.sh "${args[@]}" 2>&1 >/dev/null)"; rc=$?; printf "%s" "$gerr" >"$RUNDIR/gitea.err"'
m F6 "$DRF" 'git cat-file -e "$B:CHANGELOG.md" 2>/dev/null || echo changelog >>"$QFAIL"' 'git cat-file -e "$B:CHANGELOG.md" 2>/dev/null || :'
# --- round 3: N1, N2, N4, P1-P10, re-applied to the round-4 helper and lines where the old text is gone ---
m N1 "$LIB" 'k = index(w, "="); S = S + k; L = L - k; put("<redacted>"); pos = S + 10; continue }' \
            'k = index(w, "="); S = S + k; L = L - k; put("<redacted>"); break }'          # one parameter per line only
m N2 "$LIB" 'awk -v max="$n"' 'awk -v max=40000'                                            # byte cap removed
m N4 "$DRF" "grep -q '^changelog\$' \"\$QFAIL\" && printf 'derive_release_facts: CHANGELOG.md is missing at the base %s; no facts printed\\n' \"\$B\" >&3" "grep -q '^changelog\$' \"\$QFAIL\" && printf 'derive_release_facts: no facts printed\\n' >&3"
m P1 "$TAR" 'oneline() { printf '"'"'%s'"'"' "$1" | tr '"'"'\n'"'"' '"'"' '"'"' | rc_redact_cut "$2"; }' \
            'oneline() { printf '"'"'%s'"'"' "$1" | tr '"'"'\n'"'"' '"'"' '"'"' | head -c "$2"; }'
m P2 "$LIB" '      line = $0; low = tolower(line)' '      line = substr($0, 1, max); low = tolower(line)'   # cut before redacting
m P3 "$LIB" 'match(substr(low, i + 3), /@[^@]*$/)' 'match(substr(low, i + 3), /@/)'                   # stop at the first "@"
m P4 "$PUB" "\$(tr -d '\\r' < \"\$W/err.out\" | rc_redact_cut 300)" "\$(tr -d '\\r' < \"\$W/err.out\" | head -c 300)"
m P5 "$TAR" '  [ -f "$EXTERR" ] && rc_redact_cut 2000 mark <"$EXTERR" >&3' '  [ -f "$EXTERR" ] && cat "$EXTERR" >&3'
m P6 "$TAR" "grep -v '^SKIPPED-NO-TOKEN:' | head -n 1 | rc_redact_cut 200))" "grep -v '^SKIPPED-NO-TOKEN:' | head -n 1 | head -c 200))"
m P7 "$TAR" "$FP" '    printf '"'"'%s\n'"'"' "$(printf '"'"'%s'"'"' "$ferr" | head -c 400)"'
m P8 "$TAR" 'if [ -n "${OK[$r]:-}" ]; then printf '"'"'INFO %s: tag pushed only' 'if true; then printf '"'"'INFO %s: tag pushed only'
m P9 "$DRF" '[ -f "$EXTERR" ] && rc_redact_cut 2000 mark <"$EXTERR" >&3;' '[ -f "$EXTERR" ] && cat "$EXTERR" >&3;'
m P10 "$PUB" '[ -f "$W/ext.err" ] && rc_redact_cut 2000 mark <"$W/ext.err" >&3;' '[ -f "$W/ext.err" ] && cat "$W/ext.err" >&3;'

# --- round 4: the reviewer's round-3 mutants Q1-Q12 (verbatim where the text still exists) ---
R3L='      if ((i = index(low, "://")) > 0 && match(substr(low, i + 3), /@[^@]*$/)) {'
m Q1 "$LIB" "$R3L" '      if ((i = index(low, "://")) > 0 && index(substr(low, i + 3), ":") == 0 && match(substr(low, i + 3), /@[^@]*$/)) {'   # a userinfo with ":" escapes
m Q2 "$LIB" "$R3L" '      if ((i = index(low, "://")) > 0 && match(substr(low, i + 3, 65), /@[^@]*$/)) {'      # "@" only within 64 bytes
m Q3 "$TAR" '  rm -f -- "$EXTERR" "$NOTES"' '  rm -f -- "$NOTES"'
m Q4 "$TAR" 'exec 3>&2 2>"$EXTERR"' 'exec 3>&2'
m Q5 "$PUB" 'exec 3>&2 2>"$W/ext.err"; DIE_FD=3' 'exec 3>&2; DIE_FD=3'
m Q6 "$DRF" 'EXTERR="$DBDIR/exterr"; exec 3>&2 2>"$EXTERR"; DIE_FD=3' 'EXTERR="$DBDIR/exterr"; exec 3>&2; DIE_FD=3'
FC='  ferr="$(git fetch -q --no-tags "$r" refs/heads/main 2>&1 >/dev/null)"; frc=$?'
m Q7 "$TAR" "$FC" "$FC"'; printf "%s" "$ferr" >"$RUNDIR/fetch.err"'                               # raw fetch stderr kept after a success
m Q8 "$TAR" "$FP" '    printf "%s" "$ferr" >"$RUNDIR/fetch.err"
'"$FP"                                                                                            # ... after a failed fetch
PC='  perr="$(git push --atomic "$r" "$SHA:refs/heads/main" "refs/tags/$TAG:refs/tags/$TAG" 2>&1 >/dev/null)"; prc=$?'
m Q9 "$TAR" "$PC" "$PC"'; printf "%s" "$perr" >"$RUNDIR/push.err"'                                # raw push stderr kept
m Q10 "$PUB" '"$W/resp.out" "$W/err.out" "$W/ext.err"; rmdir' '"$W/resp.out" "$W/ext.err"; rmdir'
m Q11 "$LIB" "$R3L" '      if ((i = index(low, "://")) > 0 && substr(low, i - 4, 4) ~ /^(http|ttps)$/ && match(substr(low, i + 3), /@[^@]*$/)) {'   # https?:// only
SIGT="trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM"
meq Q12 "$PUB" "$SIGT" ':' 'docs/qa/con227_234_2026_11_11/round4/equivalence_probe_q12_s11.txt'   # bash 5.3 runs the EXIT trap on an untrapped TERM/HUP too: no leftover either way

# --- round 4: the fixer's own mutants on the new design ---
m S1 "$LIB" '      if (match(low, /(^|[^a-z0-9_-])' '      if (0 && match(low, /(^|[^a-z0-9_-])'                     # header rule R1 off
m S2 "$LIB" '      each("bearer[' '      if (0) each("bearer['                                                    # bearer rule R2 off
m S3 "$LIB" '      each("[^ \t' '      if (0) each("[^ \t'                                                      # scheme-less rule R4 off
m S4 "$LIB" '(token|secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)=' '(secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)='   # "token" names dropped
m S5 "$LIB" '        rest = substr(low, pos, lim - pos + 1)' '        rest = substr(line, pos, lim - pos + 1)'   # case-sensitive names
m S6 "$LIB" '      each("(gh[pousr]_' '      if (0) each("(gh[pousr]_'                                                 # token shapes R6 off
m S7 "$LIB" "LC_ALL=C tr -d '\\000' | LC_ALL=C awk" "tr -d '\\000' | awk"                                     # caller locale used
m S8 "$LIB" "LC_ALL=C tr -d '\\000' | LC_ALL=C awk" "LC_ALL=C awk"                                             # NUL bytes kept
m S9 "$LIB" '    END { if (dropped > 0 && mark != "")' '    END { if (0)'                                         # no truncation line
m S10 "$TAR" '  rmdir -- "$RUNDIR" 2>/dev/null ||' '  false ||'                                                 # run directory kept
meq S11 "$TAR" "$SIGT" ':' 'docs/qa/con227_234_2026_11_11/round4/equivalence_probe_q12_s11.txt'   # bash 5.3 runs the EXIT trap on an untrapped TERM/HUP too: no leftover either way
m S12 "$TAR" '"$(oneline "$merr" 300)"' '""'                                                                  # fallback reason dropped (I-1)
m S13 "$TAR" 'GIT_TRACE_REDACT=1; export GIT_TRACE_REDACT' ':'                                                 # caller's GIT_TRACE_REDACT=0 kept
m S14 "$PUB" "printf '%s' \"\$NEWID\" | grep -Eq '^[0-9]+\$' || die" 'true || die'                                  # server id printed unvalidated (I-4)
m S15 "$LIB" '      lim += length(r) - L' '      :'                                                       # stale scan window (found by the two-parameter case)
m S16 "$LIB" 'while (pos <= lim) {' 'while (pos <= lim && pos < 2) {'                                         # only the first match of each rule

echo "RESULT: killed=$killed survived=$survived equivalent=$equivalent stale=$stale control_failures=$ctrl_bad"
[ "$survived" -eq 0 ] && [ "$stale" -eq 0 ] && [ "$ctrl_bad" -eq 0 ]
