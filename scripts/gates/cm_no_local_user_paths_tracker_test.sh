#!/usr/bin/env bash
# cm_no_local_user_paths_tracker_test.sh — CON-584: the live tracker stays clean
# under ordinary use, so CM-NO-LOCAL-USER-PATHS needs no exclusion row for it.
#
# Purpose:   copy the tracked workable-items database into a scratch git
#            repository, run an ordinary add, update and export with the tracked
#            engine binary, and run the gate there with an EMPTY exclusion list
#            for the real account name. A control run proves the gate reads the
#            exported files (a word every export holds must make it FAIL).
# Usage:     cm_no_local_user_paths_tracker_test.sh
# Inputs:    WORKABLE_ITEMS_BIN (test seam; default: the tracked binary).
# Outputs:   one line per case and a `RESULT:` line. The name is never printed.
# Exit:      0 all cases as expected · 1 a case differed · 2 could not run.
# Side effects: a private temporary directory, removed on exit.
# Dependencies: bash, git, python3, pandoc, weasyprint, pdftotext.
set -uo pipefail
# §11.4.201: an ambient repository-locating GIT_* variable must not redirect git
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BIN="${WORKABLE_ITEMS_BIN:-$ROOT/scripts/workable-items/bin/workable-items}"
GATE="$HERE/cm_no_local_user_paths.sh"
blind() { echo "BLIND: $1"; echo "RESULT: BLIND"; exit 2; }
[ -x "$BIN" ] || blind "no engine binary"
unset HELIX_LOCAL_USER
T="$(mktemp -d)" || blind "mktemp failed"
trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/repo/docs"
cp "$ROOT/docs/workable_items.db" "$T/repo/docs/" || blind "no tracker database"
: > "$T/none.tsv"
db="$T/repo/docs/workable_items.db"
"$BIN" add --db "$db" --title "scratch path masking probe item" \
  --description "a scratch item added only to exercise an ordinary add, update and export" \
  Task Low > "$T/add.log" 2>&1 || blind "add failed: $(tail -1 "$T/add.log")"
id="$(grep -oE '[A-Z]{3}-[0-9]+' "$T/add.log" | head -1)"
[ -n "$id" ] || blind "add printed no id"
"$BIN" update --db "$db" --id "$id" --severity Medium > "$T/update.log" 2>&1 || blind "update failed: $(tail -1 "$T/update.log")"
"$BIN" export --db "$db" --out-dir "$T/repo/docs" --formats > "$T/export.log" 2>&1 || blind "export failed: $(tail -1 "$T/export.log")"
for f in Issues.md Issues.html Issues.pdf Issues.docx Fixed.md Fixed.html Fixed.pdf Fixed.docx; do
  [ -s "$T/repo/docs/$f" ] || blind "export wrote no $f"
done
git -C "$T/repo" init -q && git -C "$T/repo" add -A || blind "git failed"
fail=0
expect() { # <case> <wanted exit>
  local rc="$2" got
  "$GATE" --root "$T/repo" --exclusions "$T/none.tsv" > "$T/$1.log" 2>&1; got=$?
  if [ "$got" = "$rc" ]; then echo "ok $1 (exit $got)"; else
    echo "NOT OK $1: exit $got, wanted $rc"; grep -E '^(HIT|OWED|STALE|SUMMARY|VERDICT)' "$T/$1.log"; fail=1; fi
}
expect ordinary_add_update_export_is_clean 0
HELIX_LOCAL_USER=scratch expect control_gate_reads_the_tracker 1
for f in workable_items.db Issues.docx Issues.pdf; do
  grep -qF "$f" "$T/control_gate_reads_the_tracker.log" && echo "ok control_names_$f" || { echo "NOT OK control did not reach $f"; fail=1; }
done
[ "$fail" -eq 0 ] && { echo "RESULT: PASS"; exit 0; }
echo "RESULT: FAIL"; exit 1
