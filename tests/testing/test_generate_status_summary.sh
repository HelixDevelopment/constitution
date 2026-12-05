#!/usr/bin/env bash
# Purpose:  Behavioural test for the section 11.4.56 two-audience Status_Summary generator
#           (`scripts/testing/generate_status_summary.sh` + its engine `.py`).
#
#           The point of the whole file is the pair of properties the audit's F1 row demanded and a
#           hand-made partial pair never had:
#             1. the two pages are GENUINELY DIFFERENT DOCUMENTS -- page 1 carries no section-sign
#                reference, no gate name, no commit hash, no repository path and no backtick, while
#                page 2 carries all of them; and
#             2. the content is DERIVED FROM THE SPECIFIC SOURCE -- two different Status.md files
#                produce two different summaries, so a generator emitting one generic text for every
#                document cannot pass.
#           Both are asserted from the produced FILE, with the test's own independent greps (never by
#           re-running the generator's own regex), which makes the test an independent oracle
#           (section 11.4.245).
#
# Usage:    bash tests/testing/test_generate_status_summary.sh
#           NO_MUTATION=1 bash tests/testing/test_generate_status_summary.sh   # skip section 12
#
# Inputs:   scripts/testing/generate_status_summary.sh, scripts/testing/generate_status_summary.py,
#           scripts/testing/generate_summaries.py (the imported sibling), the real
#           scripts/testing/export_docs_formats.sh (only for the export legs), pandoc + weasyprint
#           (the export legs SKIP loudly, never silently, when they are absent).
#
# Outputs:  one PASS/FAIL line per assertion, a `total:` line, `RESULT: PASS|FAIL`; exit 0 iff every
#           assertion passed.
#
# Side-effects: one sandbox under ${TMPDIR:-/tmp} (removed by a trap, ${VAR:?}-guarded). Never touches
#           a real document: every source and every output lives inside the sandbox.
#
# Dependencies: bash >= 4, python3, grep, sed, mktemp, sha256sum; pandoc + weasyprint for the export
#           legs only (absent -> those legs SKIP with a printed reason).
#
# Cross-references: docs/scripts/generate_status_summary.md, section 11.4.56, 11.4.45, 11.4.44,
#           11.4.60, 11.4.106, 11.4.245, 11.4.201(1), 1.1 (paired mutation: section 12 below).
set -uo pipefail

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
WRAPPER="$REPO/scripts/testing/generate_status_summary.sh"
ENGINE="$REPO/scripts/testing/generate_status_summary.py"
SIBLING="$REPO/scripts/testing/generate_summaries.py"
for f in "$WRAPPER" "$ENGINE" "$SIBLING"; do
    [ -f "$f" ] || { printf 'FATAL: missing %s\n' "$f"; exit 1; }
done

W="$(mktemp -d "${TMPDIR:-/tmp}/gen-status-summary-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0
FAIL=0
SKIP=0
ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
skip() { SKIP=$((SKIP + 1)); printf 'SKIP %s\n' "$1"; }
check() { if [ "${2:-}" = "${3:-}" ]; then ok "$1"; else bad "$1 (expected [${3:-}], got [${2:-}])"; fi; }
has() { case "${2:-}" in *"${3:-}"*) ok "$1" ;; *) bad "$1 (output lacks [$3]: $(printf '%s' "${2:-}" | head -c 300))" ;; esac; }
nhas() { case "${2:-}" in *"${3:-}"*) bad "$1 (output wrongly contains [$3])" ;; *) ok "$1" ;; esac; }

# ── fixtures ------------------------------------------------------------------------------------
# mkdoc <dir> <name> : the SOURCE is created; the output name is fixed by the mandate.
# The source deliberately carries every kind of engineering vocabulary (a section-sign reference, a
# gate name, a commit hash, a repository path and a backticked command), two dated events (one a
# failure) and a table with a PENDING row -- so page 1 has facts to report and page 2 has vocabulary
# to carry, and the two pages cannot be the same document.
mkdoc() {
    local d="$1" title="$2" okword="$3"
    mkdir -p "$d/docs/$4"
    cat >"$d/docs/$4/Status.md" <<EOF
# ${title} — Status
| Field | Value |
|---|---|
| Revision | 4 |
| Last modified | 2026-12-01T00:00:00Z |
| Status | active |
| Status summary | Ledger for the ${title} integration per §11.4.45 and the CM-WIDGET-SYNC gate. |
## Cadence + automation
Run the checker weekly.
| Component | Status | Last checked |
|---|---|---|
| checker installed | PASS | 2026-12-01 |
| agent integration | PENDING | — |
## Event ledger
## 2026-11-30T10:00:00Z — ${okword}
- action: no-op
## 2026-11-29T10:00:00Z — ${title} update FAILED (§11.4 bluff caught)
- see \`scripts/${4}_update.sh\` and commit 8a5f47ab2e0e7a05d1c1652ba5a3475751652062
EOF
}

run() { OUT="$(bash "$WRAPPER" "$@" 2>&1)"; RC=$?; }
count_in_page1() { # <file> <page2-marker> <pattern-with-basic-grep>
    awk -v stop="$2" '$0 == stop {exit} {print}' "$1" | grep -Ec "$3"
}

# ── 1. --write creates the companion with the section 11.4.44 header -----------------------------
F1="$W/a"; mkdoc "$F1" "Widget" "widget version check" widget
run "$F1/docs/widget/Status.md" --root "$F1" --no-export
check "1a --write exits 0" "$RC" "0"
S1="$F1/docs/widget/Status_Summary.md"
[ -f "$S1" ] && ok "1b Status_Summary.md exists beside its source" || bad "1b the companion was not written"
has "1c it carries a Revision header" "$(sed -n '1,4p' "$S1")" "**Revision:** 1"
has "1d it carries a Last modified header" "$(sed -n '1,4p' "$S1")" "**Last modified:**"
has "1e the H1 does not repeat '— Status — Status Summary'" "$(sed -n '1p' "$S1")" "# Widget — Status Summary"
nhas "1f the doubled title is absent" "$(sed -n '1p' "$S1")" "Status — Status Summary"

# ── 2. the two pages are genuinely different documents ------------------------------------------
has "2a page 1 is present and addressed to the domain team" "$(cat "$S1")" "## Page 1 — for the Widget team"
has "2b page 2 is present and addressed to engineers" "$(cat "$S1")" "## Page 2 — for software engineers"
# page 1 = everything BEFORE the page-2 heading (the independent oracle: the test's own awk+grep)
check "2c page 1 carries NO section-sign reference" "$(count_in_page1 "$S1" "## Page 2 — for software engineers" '§')" "0"
check "2d page 1 carries NO gate name" "$(count_in_page1 "$S1" "## Page 2 — for software engineers" 'CM-[A-Z]')" "0"
check "2e page 1 carries NO commit hash" "$(count_in_page1 "$S1" "## Page 2 — for software engineers" '[0-9a-f]{12,}')" "0"
check "2f page 1 carries NO repository path" "$(count_in_page1 "$S1" "## Page 2 — for software engineers" '(docs|scripts|tests|config)/')" "0"
check "2g page 1 carries NO backtick" "$(count_in_page1 "$S1" "## Page 2 — for software engineers" '`')" "0"
# and page 2 DOES carry them -- the vocabulary is not merely deleted everywhere
awk '/^## Page 2 — for software engineers/{f=1} f' "$S1" >"$W/p2.txt"
has "2h page 2 carries the section-sign reference" "$(cat "$W/p2.txt")" "§11.4.45"
has "2i page 2 carries the gate name" "$(cat "$W/p2.txt")" "CM-WIDGET-SYNC"
has "2j page 2 carries the commit hash" "$(cat "$W/p2.txt")" "8a5f47ab2e0e7a05d1c1652ba5a3475751652062"
has "2k page 2 carries the repository path" "$(cat "$W/p2.txt")" "scripts/widget_update.sh"
has "2l page 2 names its own provenance" "$(cat "$W/p2.txt")" "generate_status_summary.sh"
has "2m page 2 records the derivation inventory" "$(cat "$W/p2.txt")" "dated event heading"
has "2n page 2 lists the event ledger with a class per event" "$(cat "$W/p2.txt")" "failed"

# ── 3. page 1 reports the SPECIFIC facts of its source ------------------------------------------
has "3a page 1 counts the failures its source records" "$(cat "$S1")" "1 entry records a failure"
has "3b page 1 names the most recent failure" "$(cat "$S1")" "2026-11-29"
has "3c page 1 reports the pending row a person must decide" "$(cat "$S1")" "marked as pending"
has "3d page 1 says what the page does not tell you" "$(cat "$S1")" "What this page does not tell you"

# ── 4. two different sources produce two different summaries (no generic filler) ------------------
F2="$W/b"; mkdoc "$F2" "Gadget" "gadget sync finished" gadget
run "$F2/docs/gadget/Status.md" --root "$F2" --no-export
S2="$F2/docs/gadget/Status_Summary.md"
[ -f "$S2" ] && ok "4a the second source also gets a companion" || bad "4a no companion for the second source"
AUD1="$(awk '/^## Page 1/{f=1} /^## Page 2/{f=0} f' "$S1" | sed 's/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}//g')"
AUD2="$(awk '/^## Page 1/{f=1} /^## Page 2/{f=0} f' "$S2" | sed 's/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}//g')"
if [ "$AUD1" != "$AUD2" ]; then ok "4b two sources produce two DIFFERENT page-1 documents"; else bad "4b page 1 is identical for two different sources (generic filler)"; fi
has "4c page 1 names its own integration" "$(cat "$S2")" "Gadget"
nhas "4d it does not name the other integration" "$(awk '/^## Page 1/{f=1} /^## Page 2/{f=0} f' "$S2")" "Widget update FAILED"
d1="$(sha256sum "$S1" | cut -d' ' -f1)"
d2="$(sha256sum "$S2" | cut -d' ' -f1)"
if [ "$d1" != "$d2" ]; then ok "4e the two summaries differ byte for byte"; else bad "4e the two summaries are byte-identical"; fi

# ── 5. idempotency and the revision rule ---------------------------------------------------------
run "$F2/docs/gadget/Status.md" --root "$F2" --no-export --quiet
has "5a a no-op run preserves the header and says so" "$OUT" "unchanged (header preserved)"
has "5b the revision stays 1 after a no-op run" "$(sed -n '1,3p' "$S2")" "**Revision:** 1"
printf '\n## 2026-12-02T00:00:00Z — gadget update FAILED again (§11.4 test)\n- rerun\n' >>"$F2/docs/gadget/Status.md"
run "$F2/docs/gadget/Status.md" --root "$F2" --no-export --quiet
has "5c a real source change bumps the revision" "$OUT" "Revision 1 -> 2"
has "5d the revision header reads 2" "$(sed -n '1,3p' "$S2")" "**Revision:** 2"
has "5e page 1 picks the new failure up" "$(cat "$S2")" "2 entries record a failure"

# ── 6. --check -----------------------------------------------------------------------------------
F6="$W/c"; mkdoc "$F6" "Widget" "widget version check" widget
run "$F6/docs/widget/Status.md" --root "$F6" --check
check "6a --check with no companion exits 1" "$RC" "1"
has "6b it reports STALE and names the absence" "$OUT" "does not exist"
run "$F6/docs/widget/Status.md" --root "$F6" --no-export --quiet
run "$F6/docs/widget/Status.md" --root "$F6" --check
check "6c --check on a current companion exits 0" "$RC" "0"
has "6d it reports CURRENT" "$OUT" "CURRENT"
printf '\n## 2026-12-03T00:00:00Z — widget version check\n- no-op\n' >>"$F6/docs/widget/Status.md"
run "$F6/docs/widget/Status.md" --root "$F6" --check
check "6e a source-only change makes the companion STALE (exit 1)" "$RC" "1"
has "6f it says the text differs" "$OUT" "differs from the generated text"
before="$(sha256sum "$F6/docs/widget/Status_Summary.md" | cut -d' ' -f1)"
run "$F6/docs/widget/Status.md" --root "$F6" --check
after="$(sha256sum "$F6/docs/widget/Status_Summary.md" | cut -d' ' -f1)"
check "6g --check writes nothing" "$before" "$after"

# ── 7. refusals ----------------------------------------------------------------------------------
run "$W/nope/Status.md" --root "$W"
check "7a a missing source exits 2" "$RC" "2"
mkdir -p "$W/name"; printf '# Other\n' >"$W/name/Other.md"
run "$W/name/Other.md" --root "$W"
check "7b a source not named Status.md is refused (exit 2)" "$RC" "2"
has "7c the refusal explains the naming rule" "$OUT" "must be named Status.md"
run --help
check "7d --help exits 0" "$RC" "0"
has "7e --help documents the two audiences" "$OUT" "page 1 for the domain team"

# ── 8. the export legs: OFF is announced, ON produces verified siblings --------------------------
F8="$W/d"; mkdoc "$F8" "Widget" "widget version check" widget
run "$F8/docs/widget/Status.md" --root "$F8" --no-export
check "8a --no-export exits 0 and says the Markdown is authoritative" "$RC" "0"
has "8b it announces that no export was requested" "$OUT" "exports NOT requested"
printf 'enabled=1\n' >"$F8/docs/context_dir_marker" 2>/dev/null || true
# switch OFF (the constitution-wide default) -> announced SKIP, never a silent absence
run "$F8/docs/widget/Status.md" --root "$F8"
check "8c with the formats switch OFF the export leg is SKIPPED (exit 3, never 0)" "$RC" "3"
has "8d the skip names the switch" "$OUT" "EXPORT SKIPPED"
if command -v pandoc >/dev/null 2>&1 && command -v weasyprint >/dev/null 2>&1; then
    mkdir -p "$F8/docs/context"
    printf 'enabled=1\n' >"$F8/docs/context/doc_export.policy"
    run "$F8/docs/widget/Status.md" --root "$F8"
    check "8e with the switch ON the export leg succeeds" "$RC" "0"
    for ext in html pdf; do
        f="$F8/docs/widget/Status_Summary.$ext"
        if [ -f "$f" ] && [ "$(stat -c%s "$f")" -gt 1024 ]; then
            ok "8f Status_Summary.$ext exists and is non-degenerate ($(stat -c%s "$f") bytes)"
        else
            bad "8f Status_Summary.$ext missing or degenerate"
        fi
    done
    has "8g the export is reported as current" "$OUT" "exports CURRENT"
    # the two-audience property survives the export: the HTML carries both page headings
    has "8h the HTML carries page 1" "$(cat "$F8/docs/widget/Status_Summary.html")" "Page 1"
    has "8i the HTML carries page 2" "$(cat "$F8/docs/widget/Status_Summary.html")" "Page 2"
else
    skip "8e-8i pandoc/weasyprint absent: the export-ON legs cannot be exercised on this host (printed, never silent)"
fi

# ── 9. the two-audience rule is enforced, not merely intended ------------------------------------
F9="$W/e"; mkdir -p "$F9/docs/widget"
cat >"$F9/docs/widget/Status.md" <<'EOF'
# Plain — Status
## Cadence + automation
Nothing dated is recorded yet.
EOF
run "$F9/docs/widget/Status.md" --root "$F9" --no-export
check "9a a source with no events and no tables still generates (exit 0)" "$RC" "0"
has "9b page 1 states that the record carries no dated entries" "$(cat "$F9/docs/widget/Status_Summary.md")" "no dated entries"
check "9c page 1 still carries no backtick" "$(count_in_page1 "$F9/docs/widget/Status_Summary.md" "## Page 2 — for software engineers" '`')" "0"

# ── 10. determinism ------------------------------------------------------------------------------
F10="$W/f"; mkdoc "$F10" "Widget" "widget version check" widget
SOURCE_DATE_EPOCH=1700000000 bash "$WRAPPER" "$F10/docs/widget/Status.md" --root "$F10" --no-export --quiet >/dev/null 2>&1
h1="$(sha256sum "$F10/docs/widget/Status_Summary.md" | cut -d' ' -f1)"
rm -f "$F10/docs/widget/Status_Summary.md"
SOURCE_DATE_EPOCH=1700000000 bash "$WRAPPER" "$F10/docs/widget/Status.md" --root "$F10" --no-export --quiet >/dev/null 2>&1
h2="$(sha256sum "$F10/docs/widget/Status_Summary.md" | cut -d' ' -f1)"
check "10a two runs from scratch with one SOURCE_DATE_EPOCH are byte-identical" "$h1" "$h2"

# ── 11. curated prose is preserved, not overwritten -----------------------------------------------
F11="$W/g"; mkdoc "$F11" "Widget" "widget version check" widget
cat >>"$F11/docs/widget/Status.md" <<'EOF'
## Plain-language summary
The checker is quiet this week. Nothing needs a decision from you.
EOF
run "$F11/docs/widget/Status.md" --root "$F11" --no-export
has "11a a hand-curated plain-language section is carried verbatim onto page 1" \
    "$(cat "$F11/docs/widget/Status_Summary.md")" "The checker is quiet this week."

# ── 12. the suite is load-bearing: mutate COPIES of the engine ------------------------------------
# Each mutation targets ONE load-bearing property this suite polices:
#   M1 page 1 leaks engineering vocabulary          -> case 2c/2g (or the generator's own refusal)
#   M2 page 2 is dropped (one document, two heads)  -> case 2h/2l
#   M3 page 1 becomes generic (ignores its source)  -> case 4b/4d
if [ -z "${NO_MUTATION:-}" ]; then
    MUT="$W/mut"
    mkdir -p "$MUT/testing"
    cp "$WRAPPER" "$MUT/testing/generate_status_summary.sh"
    cp "$SIBLING" "$MUT/testing/generate_summaries.py"
    cp "$ENGINE" "$MUT/m1.py"
    cp "$ENGINE" "$MUT/m2.py"
    cp "$ENGINE" "$MUT/m3.py"
    python3 - "$MUT" <<'PY'
import sys
mut = sys.argv[1]

def patch(src, dst, old, new):
    text = open(src).read()
    if old not in text:
        raise SystemExit("mutation target not found in %s: %r" % (dst, old[:70]))
    open(dst, "w").write(text.replace(old, new, 1))

# M1: page 1 stops being plain -- it names the anchor it was generated for.
patch(mut + "/m1.py", mut + "/m1.py",
      '    lines: list[str] = [f"## Page 1 — for the {audience} team", ""]',
      '    lines: list[str] = [f"## Page 1 — for the {audience} team (§11.4.56)", ""]')
# M1b: the generator's own leak refusal is removed, so the leak would reach the file.
patch(mut + "/m1.py", mut + "/m1.py",
      '    leak = PAGE1_FORBIDDEN_RE.search(p1)', '    leak = None')
# M2: page 2 is never emitted -- one document with two headings.
patch(mut + "/m2.py", mut + "/m2.py",
      '    p2 = page_two(doc, source_rel, summary_rel, audience)',
      '    p2 = ""')
# M3: page 1 becomes filler -- it ignores every fact it was given, including its audience.
patch(mut + "/m3.py", mut + "/m3.py",
      'def page_one(doc: dict, audience: str, source_name: str) -> str:',
      'def page_one(doc: dict, audience: str, source_name: str) -> str:\n'
      '    return "## Page 1 — for the team\\n\\nEverything is fine.\\n"')
PY
    FM="$W/mutfix"; mkdoc "$FM" "Widget" "widget version check" widget
    run_mut() { # <engine> <source Status.md path> -> OUT/RC on the mutated copy
        cp "$1" "$MUT/testing/generate_status_summary.py"
        OUT="$(bash "$MUT/testing/generate_status_summary.sh" "$2" --root "$W" --no-export 2>&1)"
        RC=$?
    }
    src_summary() { printf '%s/Status_Summary.md' "$(dirname "$1")"; }
    run_mut "$MUT/m1.py" "$FM/docs/widget/Status.md"
    sm="$(src_summary "$FM/docs/widget/Status.md")"
    leak=0
    if [ -f "$sm" ]; then
        leak="$(count_in_page1 "$sm" "## Page 2 — for software engineers" '§')"
    else
        leak="REFUSED"
    fi
    if [ "$RC" -ne 0 ] || [ "$leak" != "0" ]; then
        ok "12 M1 is CAUGHT (page 1 leak: exit $RC, §-references on page 1 = $leak)"
    else
        bad "12 M1 survived (a page-1 leak reached the file unnoticed)"
    fi
    run_mut "$MUT/m2.py" "$FM/docs/widget/Status.md"
    if [ -f "$sm" ] && ! grep -q '^## Page 2 — for software engineers' "$sm"; then
        ok "12 M2 is CAUGHT (page 2 dropped: the summary is one document with two headings)"
    else
        bad "12 M2 survived (dropping page 2 was not observable)"
    fi
    FM2="$W/mutfix2"; mkdoc "$FM2" "Gadget" "gadget sync finished" gadget
    run_mut "$MUT/m3.py" "$FM/docs/widget/Status.md"
    a1="$(awk '/^## Page 1/{f=1} /^## Page 2/{f=0} f' "$sm")"
    run_mut "$MUT/m3.py" "$FM2/docs/gadget/Status.md"
    a2="$(awk '/^## Page 1/{f=1} /^## Page 2/{f=0} f' "$(src_summary "$FM2/docs/gadget/Status.md")")"
    if [ -n "$a1" ] && [ "$a1" = "$a2" ]; then
        ok "12 M3 is CAUGHT (generic filler: two sources produce identical page 1 text)"
    else
        bad "12 M3 survived (a filler page 1 was not observable; a1=[$a1] a2=[$a2])"
    fi
fi

printf '\ntotal: PASS=%d FAIL=%d SKIP=%d\n' "$PASS" "$FAIL" "$SKIP"
if [ "$FAIL" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; fi
printf 'RESULT: FAIL\n'
exit 1
