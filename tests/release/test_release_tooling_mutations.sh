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
# as OK" re-applied to the rc 3 branch rewritten by CON-233; O1-O7 are the fixer's own; round 2 adds F1, F6 and the adopted reviewer mutants R2, R5, R6.
#
# Usage: bash tests/release/test_release_tooling_mutations.sh [--only NAME]
# Exit 0 when the control passes and every mutant is killed; last line "RESULT: killed=N survived=M ...".
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
ONLY=""; [ "${1:-}" = "--only" ] && ONLY="${2:-}"
W="$(mktemp -d "${TMPDIR:-/tmp}/rtm_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT INT TERM
killed=0 survived=0 stale=0 ctrl_bad=0

TAR="$ROOT/scripts/release/tag_and_release.sh"; DRF="$ROOT/scripts/release/derive_release_facts.sh"
RRE="$ROOT/scripts/release/render_release_entry.py"

# mutate NAME SRC OLD NEW -> prints the path of the mutated copy, or nothing when OLD is not found once
mutate() {
  local out="$W/$1.${2##*.}"
  python3 -I - "$2" "$out" "$3" "$4" <<'PY' || return 1
import sys
src, out, old, new = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(1)
open(out, "w", encoding="utf-8").write(s.replace(old, new))
PY
  printf '%s' "$out"
}
suite_for() { case "$1" in *tag_and_release.sh) echo "TAR_SCRIPT $HERE/test_tag_and_release.sh" ;;
  *derive_release_facts.sh) echo "DRF_SCRIPT $HERE/test_derive_release_facts.sh" ;;
  *render_release_entry.py) echo "RRE_SCRIPT $HERE/test_render_release_entry.sh" ;; esac; }
runs() { # runs SCRIPTCOPY ORIGINAL -> rc of the matching suite against the copy
  local v t; read -r v t <<<"$(suite_for "$2")"
  env "$v=$1" bash "$t" >"$W/last.out" 2>&1
}

# control: unmodified copies pass their suites
for f in "$TAR" "$DRF" "$RRE"; do
  [ -n "$ONLY" ] && [ "$ONLY" != control ] && continue
  cp -- "$f" "$W/ctrl_$(basename "$f")"
  if runs "$W/ctrl_$(basename "$f")" "$f"; then echo "PASS control $(basename "$f") passes its suite"
  else ctrl_bad=$((ctrl_bad+1)); echo "FAIL control $(basename "$f") does not pass its suite: $(tail -n 1 "$W/last.out")"; fi
done

m() { # m NAME SRC OLD NEW
  [ -n "$ONLY" ] && [ "$ONLY" != "$1" ] && return 0
  local p; p="$(mutate "$1" "$2" "$3" "$4")" || { stale=$((stale+1)); echo "FAIL $1 STALE: the replaced text is not found exactly once in $(basename "$2")"; return 0; }
  if runs "$p" "$2"; then survived=$((survived+1)); echo "FAIL $1 SURVIVED ($(tail -n 1 "$W/last.out"))"
  else killed=$((killed+1)); echo "PASS $1 killed ($(grep -m1 '^FAIL' "$W/last.out" | cut -c1-120))"; fi
}

# --- reviewer mutants, verbatim ---
m T2 "$TAR" 'is_ok() { local s; s="$(remote_state "$1")"; [ "$s" = "$SHA $TAGOBJ $SHA" ]; }' \
            'is_ok() { local s; s="$(remote_state "$1")"; [ "${s%% *}" = "$SHA" ]; }'
m T3 "$TAR" '    [ "$ro" = "$(git rev-parse "refs/tags/$TAG")" ] || abort "$r has a different $TAG object ($ro); never replaced (§11.4.113)"' \
            '    true'
m T4 "$TAR" '[ -z "$(git status --porcelain --untracked-files=normal 2>/dev/null)" ] || abort "working tree is not clean"' 'true'
m T6 "$TAR" '[ "$(git rev-parse HEAD)" = "$SHA" ] || abort "HEAD $(git rev-parse HEAD) != $SHA"' 'true'
m T5 "$TAR" '        3) if grep -q '"'"'^SKIPPED-NO-TOKEN:'"'"' "$gerr"; then gap "RELEASE $spec SKIPPED-NO-TOKEN (gitea token variable not set)"' \
            '        3) if true; then printf "OK RELEASE $spec SKIPPED-OR-REFUSED rc=3 (token absent or precondition)"'
m D1 "$DRF" "coalesce(closure_date,'') > '\$PREV_DATE'" "coalesce(closure_date,'') >= '\$PREV_DATE'"
m D5 "$DRF" "(reproduction_state!='UNSET' or investigation_state!='UNSET')" "(reproduction_state!='UNSET' )"
# --- own mutants ---
m O1 "$TAR" "printf '%s\\n' \"\$(sed -E 's#(://)[^/@[:space:]]*@#\\1<redacted>@#g' \"\${TMPDIR:-/tmp}/tar_fetch.\$\$\" | head -c 400)\";" "printf '%s\\n' \"\$(head -c 400 \"\${TMPDIR:-/tmp}/tar_fetch.\$\$\")\";"
m O2 "$TAR" "        3) if grep -q '^SKIPPED-NO-TOKEN:' \"\$gerr\"; then" '        3) if true; then'
m O3 "$DRF" '[ -e "$QFAIL" ] && die "a tracker query failed (see the sqlite3 error above); no facts printed" 3' 'true'
m O4 "$DRF" 'q() { sqlite3 -readonly -batch -noheader "$DB" "$1" || { : >"$QFAIL"; return 1; }; }' 'q() { sqlite3 -readonly -batch -noheader "$DB" "$1"; }'
m O7 "$DRF" 'qa() { sqlite3 -readonly -batch -noheader -ascii "$DB" "$1" || { : >"$QFAIL"; return 1; }; }' 'qa() { sqlite3 -readonly -batch -noheader -ascii "$DB" "$1"; }'
m O5 "$DRF" 'exec 4>&1 >"$DBDIR/out"' 'exec 4>&1'
m O6 "$RRE" '    if unrendered:' '    if False:'

# --- round 2: F1 (cut before redacting) and the adopted reviewer mutants R2, R5, R6, F6 ---
m F1 "$TAR" "printf '%s\\n' \"\$(sed -E 's#(://)[^/@[:space:]]*@#\\1<redacted>@#g' \"\${TMPDIR:-/tmp}/tar_fetch.\$\$\" | head -c 400)\";" "printf '%s\\n' \"\$(head -c 400 \"\${TMPDIR:-/tmp}/tar_fetch.\$\$\" | sed -E 's#(://)[^/@[:space:]]*@#\\1<redacted>@#g')\";"
m R2 "$TAR" "if grep -q '^SKIPPED-NO-TOKEN:' \"\$gerr\"; then gap" "if grep -q 'SKIPPED-NO-TOKEN' \"\$gerr\"; then gap"
m R5 "$DRF" '"$DBDIR/out" "$DBDIR/qfail"; do' '"$DBDIR/qfail"; do'
m R6 "$TAR" '      rm -f -- "$gerr" ;;' '      true ;;'
m F6 "$DRF" 'git cat-file -e "$B:CHANGELOG.md" 2>/dev/null || { : >"$QFAIL";' 'git cat-file -e "$B:CHANGELOG.md" 2>/dev/null || { :;'

echo "RESULT: killed=$killed survived=$survived stale=$stale control_failures=$ctrl_bad"
[ "$survived" -eq 0 ] && [ "$stale" -eq 0 ] && [ "$ctrl_bad" -eq 0 ]
