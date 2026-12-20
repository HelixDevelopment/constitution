#!/usr/bin/env bash
# test_no_sigpipe_grep_check.sh -- CON-539: the SIGPIPE false PASS of
# `! grep -v PAT FILE | grep -q .` under `set -o pipefail`, and the census
# that keeps the unsafe form out of tests/security.
#
# Purpose: hold the control for the CON-539 fix. The construct
#
#     ! grep -v -x PAT FILE | grep -q .
#
# is meant to assert "FILE holds no line except PAT". Under `set -o pipefail`
# it can report PASS for a file that DOES hold such a line: the right-hand
# `grep -q .` exits at its first selected line and closes the pipe, the
# left-hand `grep -v` takes SIGPIPE and dies with 141, `pipefail` makes 141 the
# pipeline status, and `!` turns that non-zero into a success. The race needs a
# reader that exits early and a writer with enough left to write, so it is
# silent on the two-or-three-line logs the security tests used and loud on a
# large one.
#
# The fix is the one-grep form `! grep -q -v -x PAT FILE`, which selects the
# same lines with no downstream reader, so no SIGPIPE is possible.
#
# Cases:
#  1. the OLD form false-passes on a large violating log  (the defect: control)
#  2. the OLD form fails on a small violating log          (why it went unseen)
#  3. the NEW form fails on the large violating log        (the fix works)
#  4. the NEW form passes on a log that holds only PAT     (golden-FALSE, §11.4.201(1))
#  5. census: no file under tests/security/ uses the old form any more, with a
#     control needle proving the census instrument can see the pattern at all
#     (§11.4.201(7)(b), §11.4.273)
#
# Gate-logic test only (§11.4.289): it exercises grep and the checked-in files,
# nothing else.
#
# Usage: bash tests/security/test_no_sigpipe_grep_check.sh
# Exit: 0 every case holds; 1 a case failed; 2 environment error.
# Cross-ref: CON-539 · §11.4.201(1) · §11.4.201(7)(b) · §11.4.273 · §11.4.289
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SEC_DIR="$here/tests/security"
[ -d "$SEC_DIR" ] || { echo "env: $SEC_DIR missing" >&2; exit 2; }
for t in grep wc; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done

tmp="$(mktemp -d)" || { echo "env: mktemp failed" >&2; exit 2; }
trap 'rm -rf "${tmp:?}"' EXIT
n=0; bad=0
ok(){  n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; }

PAT="ok line"
# A violating log big enough that the writer cannot finish before the reader
# exits: 200 000 selected lines is ~2 MB, far beyond one pipe buffer (64 KiB).
{ printf '%s\n' "$PAT"; i=0; while [ "$i" -lt 200000 ]; do printf 'BAD %s\n' "$i"; i=$((i+1)); done; } >"$tmp/big.log"
# The shape the security tests actually used: one line pat, one violating line.
printf '%s\nBAD LINE\n%s\n' "$PAT" "$PAT" >"$tmp/small.log"
# A log that holds ONLY the pattern line: every assertion below must PASS here.
printf '%s\n%s\n' "$PAT" "$PAT" >"$tmp/clean.log"

# The two instruments under test, each in a subshell carrying the security
# tests' own shell options (line 19 of test_forge_branch_protect.sh, line 23 of
# test_github_actions_inventory_disable.sh).
old_form(){ ( set -uo pipefail
  if ! grep -v -x "$PAT" "$1" | grep -q .; then echo PASS; else echo FAIL; fi ); }
new_form(){ ( set -uo pipefail
  if ! grep -q -v -x "$PAT" "$1"; then echo PASS; else echo FAIL; fi ); }

r="$(old_form "$tmp/big.log")"
[ "$r" = PASS ] && ok "1 old form false-passes on a 200 000-line violating log (the CON-539 defect is real)" \
                || nok "1 old form reported '$r' on the big violating log; the defect this test guards is gone (re-derive CON-539)"

r="$(old_form "$tmp/small.log")"
[ "$r" = FAIL ] && ok "2 old form correctly FAILs on a 3-line violating log (why the defect went unseen)" \
                || nok "2 old form reported '$r' on the small violating log"

r="$(new_form "$tmp/big.log")"
[ "$r" = FAIL ] && ok "3 new one-grep form FAILs on the same big violating log (the fix)" \
                || nok "3 new form reported '$r' on the big violating log: it still false-passes"

r="$(new_form "$tmp/clean.log")"
[ "$r" = PASS ] && ok "4 golden-FALSE: new form PASSes a log holding only the pattern line" \
                || nok "4 new form reported '$r' on the clean log (a check that refuses every log)"

# ---- census: the unsafe form is gone from tests/security ---------------------
# The unsafe shape is a `grep -v ... | grep -q` pipeline (the writer can take
# SIGPIPE). The safe form has no pipe.
# A CARRIER is not the thing (§11.4.201(7)(a)): a line whose first non-blank
# character is `#` only MENTIONS the shape, and this file carries it on purpose
# (old_form above is the control that proves the defect is real), so both are
# excluded by construction rather than by a hand-kept allowlist.
census_old(){
  awk 'BEGIN{c=0}
       /^[[:space:]]*#/{next}
       /grep -v[^|]*\|[[:space:]]*grep -q/{printf "%s:%d:%s\n", FILENAME, FNR, $0}' "$1" 2>/dev/null
}
hits="$tmp/hits.txt"
: >"$hits"
for f in "$SEC_DIR"/*.sh; do
  [ -f "$f" ] || continue
  [ "$(basename "$f")" = "$(basename "${BASH_SOURCE[0]:-$0}")" ] && continue
  census_old "$f" >>"$hits"
done
c="$(wc -l <"$hits")"
[ "$c" -eq 0 ] && ok "5 census: no tests/security file pipes grep -v into grep -q (CON-539)" \
               || { nok "5 census: $c SIGPIPE-unsafe 'grep -v … | grep -q' site(s) remain in tests/security"; sed 's/^/     | /' "$hits" | head -20; }

# Control needle (§11.4.201(7)(b), §11.4.273): the SAME census instrument, on a
# fixture that carries the unsafe form as CODE, must see it. A zero above is
# evidence only because this needle is found — and the needle also proves the
# comment exclusion does not blind the instrument to a real site.
{ printf '# a comment mentioning grep -v PAT | grep -q .\n'; printf 'x() { ! grep -v -x PAT F | grep -q .; }\n'; } >"$tmp/needle.sh"
cn="$(census_old "$tmp/needle.sh" | wc -l)"
[ "$cn" -eq 1 ] && ok "6 control needle: the census sees the unsafe form in code and skips the comment carrier" \
                || nok "6 control needle: the census found $cn site(s) in a fixture holding exactly one (0 = blind, 2 = the comment exclusion is wrong); case 5 proves nothing"

echo "RESULT: $((n-bad))/$n passed"
[ "$bad" -eq 0 ]
