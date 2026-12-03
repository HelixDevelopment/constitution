#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/testing/update_readme_doc_links.sh (§11.4.57 / §11.4.212).
#           Runs the REAL script against a synthetic repository fixture, so the header parsing,
#           the marker splice, idempotency and the honesty paths are exercised end to end rather
#           than asserted from reading the source.
# Usage:    bash tests/testing/test_update_readme_doc_links.sh
# Inputs:   scripts/testing/update_readme_doc_links.sh
# Outputs:  one PASS/FAIL line per check + a total line; exit 0 iff every check passed
# Side-effects: writes only inside a mktemp -d fixture removed by the trap
# Dependencies: bash, awk, sed, cmp, sha256sum, mktemp
# Cross-references: docs/scripts/update_readme_doc_links.md, §11.4.44, §11.4.57, §11.4.212
set -uo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/scripts/testing/update_readme_doc_links.sh"
[ -f "$SRC" ] || { printf 'FATAL: generator not found at %s\n' "$SRC"; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/readme-links-test.XXXXXX")" || exit 1
trap 'rm -rf "${WORK:?}"' EXIT

pass=0 fail=0
ok()  { pass=$((pass+1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

# make_fixture <dir> — a minimal but realistic repo: three header forms, one missing header,
# one Status pair, an existing README with a marker block that must be replaced not duplicated.
make_fixture() {
    local f="$1"
    mkdir -p "$f/scripts/testing" "$f/docs/codegraph"
    cp "$SRC" "$f/scripts/testing/update_readme_doc_links.sh"
    chmod +x "$f/scripts/testing/update_readme_doc_links.sh"

    printf '# Issues\n\n## CON-001 — a thing\n\n**Status:** Queued\n' >"$f/docs/Issues.md"
    printf '# Fixed\n\n## CON-002 — another\n\n**Status:** Fixed\n' >"$f/docs/Fixed.md"

    # bold form
    { printf '# Issues Summary\n\n**Revision:** 7\n**Last modified:** 2026-01-02T03:04:05Z\n\n## body\n'; } \
        >"$f/docs/Issues_Summary.md"
    # table form
    { printf '# Fixed Summary\n\n| Field | Value |\n|---|---|\n| Revision | 4 |\n| Last modified | 2026-02-03T04:05:06Z |\n\n## body\n'; } \
        >"$f/docs/Fixed_Summary.md"
    # table form with the "Written" alias
    { printf '# CONTINUATION\n\n| Field | Value |\n|---|---|\n| Revision | 6 |\n| Written | 2026-03-04 05:06 UTC |\n'; } \
        >"$f/docs/CONTINUATION.md"
    # status pair, table form, and one sibling html that DOES exist
    { printf '# Status\n\n| Field | Value |\n|---|---|\n| Revision | 3 |\n| Last modified | 2026-04-05T06:07:08Z |\n'; } \
        >"$f/docs/codegraph/Status.md"
    printf '# Status Summary\n\n**Revision:** 2\n**Last modified:** 2026-04-05T06:07:08Z\n' \
        >"$f/docs/codegraph/Status_Summary.md"
    : >"$f/docs/codegraph/Status_Summary.html"

    { printf '# Fixture README\n\nIntro text that must survive.\n\n'
      printf '<!-- doc-link-section:begin -->\n## STALE HEADING\n\n| stale | rows |\n'
      printf '<!-- doc-link-section:end -->\n\nTrailing text that must survive.\n'; } >"$f/README.md"
}

section() { awk '/doc-link-section:begin/,/doc-link-section:end/' "$1"; }

# --- 1. apply against a fixture with all three header forms -----------------
F1="$WORK/f1"; make_fixture "$F1"
 _out="$(cd "$F1" && bash scripts/testing/update_readme_doc_links.sh 2>&1)"; rc=$?
check "missing §11.4.44 header makes the run exit 3" "$rc" "3"

sec1="$(section "$F1/README.md")"
check "bold form parsed (revision)"        "$(printf '%s' "$sec1" | grep -c '| 2026-01-02T03:04:05Z | 7 |')" "1"
check "table form parsed (revision)"       "$(printf '%s' "$sec1" | grep -c '| 2026-02-03T04:05:06Z | 4 |')" "1"
check "'Written' alias parsed"             "$(printf '%s' "$sec1" | grep -c '| 2026-03-04 05:06 UTC | 6 |')" "1"
check "document with no header renders a dash, never a guess" \
      "$(printf '%s' "$sec1" | grep -c '^| Issues | — | — |')" "1"
check "Status pair discovered and labelled by path" "$(printf '%s' "$sec1" | grep -c '| codegraph/Status |')" "1"
check "an existing .html sibling is linked"  "$(printf '%s' "$sec1" | grep -c '(docs/codegraph/Status_Summary.html)')" "1"
check "an absent .pdf sibling is a dash"     "$(printf '%s' "$sec1" | grep -c '(docs/codegraph/Status_Summary.pdf)')" "0"

# --- 2. the splice replaces the stale block and preserves the rest ----------
grep -q 'STALE HEADING' "$F1/README.md" && bad "stale block was removed" || ok "stale block was removed"
grep -q 'Intro text that must survive' "$F1/README.md" && ok "text before the block preserved" || bad "text before the block preserved"
grep -q 'Trailing text that must survive' "$F1/README.md" && ok "text after the block preserved" || bad "text after the block preserved"
check "exactly one begin marker after the splice" "$(grep -cF 'doc-link-section:begin' "$F1/README.md")" "1"
check "exactly one end marker after the splice"   "$(grep -cF 'doc-link-section:end' "$F1/README.md")" "1"

# --- 3. idempotency: a second run must not change a byte -------------------
h1="$(sha256sum "$F1/README.md" | cut -d' ' -f1)"
(cd "$F1" && bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1)
h2="$(sha256sum "$F1/README.md" | cut -d' ' -f1)"
check "second run is byte-identical" "$h2" "$h1"

# --- 4. --check reports clean vs drift ------------------------------------
(cd "$F1" && bash scripts/testing/update_readme_doc_links.sh --check >/dev/null 2>&1); rc=$?
check "--check on a fresh render exits 3 (missing header still reported)" "$rc" "3"

F2="$WORK/f2"; make_fixture "$F2"
# Give every document a header so the only remaining signal is drift.
printf '# Issues\n\n**Revision:** 1\n**Last modified:** 2026-01-01T00:00:00Z\n' >"$F2/docs/Issues.md"
printf '# Fixed\n\n**Revision:** 1\n**Last modified:** 2026-01-01T00:00:00Z\n'  >"$F2/docs/Fixed.md"
(cd "$F2" && bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1); rc=$?
check "all headers present -> apply exits 0" "$rc" "0"
(cd "$F2" && bash scripts/testing/update_readme_doc_links.sh --check >/dev/null 2>&1); rc=$?
check "--check on an up-to-date README exits 0" "$rc" "0"
# Real drift is a DOCUMENT moving on while the table still shows the old revision — appending
# prose outside the markers is not drift and must not be treated as such.
printf '# Issues Summary\n\n**Revision:** 8\n**Last modified:** 2026-01-02T03:04:05Z\n\n## body\n' >"$F2/docs/Issues_Summary.md"
h_before="$(sha256sum "$F2/README.md" | cut -d' ' -f1)"
(cd "$F2" && bash scripts/testing/update_readme_doc_links.sh --check >/dev/null 2>&1); rc=$?
check "--check exits 1 when the table no longer matches the documents" "$rc" "1"
check "--check wrote nothing" "$(sha256sum "$F2/README.md" | cut -d' ' -f1)" "$h_before"

# --- 5. a README with no markers gets the section appended, nothing lost ---
F3="$WORK/f3"; make_fixture "$F3"
printf '# Fixture README\n\nOnly a title and one line.\n' >"$F3/README.md"
(cd "$F3" && bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1)
grep -q 'Only a title and one line' "$F3/README.md" && ok "existing README content preserved when appending" || bad "existing README content preserved when appending"
check "section appended when no markers existed" "$(grep -cF 'doc-link-section:begin' "$F3/README.md")" "1"

# --- 6. paired mutation (§1.1): break the revision regex, the test must notice ---
F4="$WORK/f4"; make_fixture "$F4"
MUT="$F4/scripts/testing/update_readme_doc_links.sh"
MUT_RC=0
python3 - "$MUT" <<'PY' || MUT_RC=$?
import sys
p = sys.argv[1]
lines = open(p).read().split("\n")
# Index-based so no backslash matching is involved: find the print_rev() body and blank the
# line that parses the bold form, leaving the table-form branch alive.
try:
    i = next(k for k, l in enumerate(lines) if l.startswith("print_rev() {"))
    j = next(k for k in range(i, min(i + 8, len(lines))) if "sed -n" in lines[k])
except StopIteration:
    sys.exit(9)                      # fail closed: an unapplied mutation must never read as a kill
lines[j] = "    : # MUTANT: the bold-form revision parse was removed"
open(p, "w").write("\n".join(lines))
PY
check "mutation applied to the generator" "$MUT_RC" "0"
mutated_ok=0
(cd "$F4" && bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1)
if section "$F4/README.md" | grep -q '| 2026-01-02T03:04:05Z | 7 |'; then
    mutated_ok=1   # the bold-form revision survived, i.e. the mutant was NOT killed
fi
check "mutant dropping the bold-form revision regex is killed (its row loses revision 7)" "$mutated_ok" "0"

# Restore and confirm the unmutated script still parses it (proves the check above is about
# the mutation, not about the fixture being broken).
cp "$SRC" "$MUT"; chmod +x "$MUT"
(cd "$F4" && bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1)
section "$F4/README.md" | grep -q '| 2026-01-02T03:04:05Z | 7 |' \
    && ok "restored script parses the bold form again" \
    || bad "restored script parses the bold form again"

printf '\ntotal: PASS=%d FAIL=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; else printf 'RESULT: FAIL\n'; exit 1; fi
