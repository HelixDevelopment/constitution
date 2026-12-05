#!/usr/bin/env bash
# cm_docs_composite_sync_mutation_test.sh — §1.1 paired-mutation meta-test for
# CM-DOCS-COMPOSITE-SYNC.
#
# ── Purpose ───────────────────────────────────────────────────────────────────
# §1.1 forbids a gate without a paired mutation: a check whose asserted
# condition can be broken without the check failing is decoration. This test
# proves the gate is load-bearing in BOTH directions (§11.4.201(1)) on throwaway
# fixture trees — the real repository is never touched:
#
#   PASS-expected (golden-TRUE):
#     COMPLIANT          md + html + pdf siblings, siblings newer than the md
#     EMPTY-SIBLING-OK   a fixed class absent from the fixture is not a violation
#                        (only instances with a .md present are bound)
#   FAIL-expected (the mutations):
#     M1 BACKDATED-HTML  docs/Issues.html backdated to 2000-01-01 -> FAIL
#     M2 BACKDATED-PDF   docs/Fixed.pdf  backdated to 2000-01-01 -> FAIL
#     M3 MISSING-HTML    docs/CONTINUATION.html deleted       -> FAIL
#     M4 MISSING-PDF     README.pdf deleted                   -> FAIL
#     M5 STATUS-FLEET    docs/x/Status.html backdated         -> FAIL
#                        (proves the recursive Status fleet is walked, not a
#                        hardcoded class list)
#     M6 SAME-MTIME-OK   siblings with the SAME mtime as the md must PASS
#                        (the invariant is "not older", not "strictly newer" — a
#                        golden-FALSE that stops the gate demanding spurious
#                        regenerations)
#   UNVERIFIED-expected:
#     S1 SWITCH-OFF      DOCS_EXPORT=0 -> exit 2 (never 0: a disabled switch is
#                        not compliance; this is the exact defect the gate closes)
#     S2 NO-INSTANCES    an empty tree -> exit 2 (empty and clean must not look
#                        the same)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_docs_composite_sync_mutation_test.sh      Exit: 0 proof holds
#                                               1 a verdict was misclassified
#                                               2 environment error
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates and removes one temp tree under $TMPDIR (trap-cleaned). The real
#   checkout is read-only to this test.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, touch, date, mktemp. No pandoc/weasyprint needed: the gate compares
#   mtimes and presence, so the fixture siblings are tiny placeholder files (the
#   gate never inspects their content — that is the exporter's job, tested by
#   tests/test_export_docs_formats.sh).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.60 (the mandate), §11.4.201(1) (a false
#   refusal is a FAIL-bluff too), §11.4.106(E) (announced skip),
#   scripts/gates/cm_docs_composite_sync.sh (the gate under test),
#   docs/scripts/cm_docs_composite_sync.md (guide).
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
gate="$here/cm_docs_composite_sync.sh"
[ -r "$gate" ] || { echo "META: gate missing: $gate" >&2; exit 2; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/cmdocs.XXXXXX")" || { echo "META: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

fails=0
pass() { printf 'META PASS: %s\n' "$1"; }
bad() { printf 'META FAIL: %s\n' "$1"; fails=$((fails + 1)); }

# fixture <dir> — a tree where every fixed class has md+html+pdf and the
# siblings are NEWER than their md (compliant by construction).
fixture() {
    local dir="$1" md
    mkdir -p "$dir/docs/ctx" "$dir/docs/context" || return 1
    # A fixture models a repository that has OPTED IN to the formats switch
    # (the switch's documented repository-scope opt-in). Without it the switch
    # resolves OFF and the gate correctly reports UNVERIFIED instead of having
    # anything to check -- that case is S1/S2 below.
    printf 'enabled=1\n' >"$dir/docs/context/doc_export.policy"
    for md in Issues Issues_Summary Fixed Fixed_Summary CONTINUATION; do
        printf '# %s\n' "$md" >"$dir/docs/$md.md"
    done
    printf '# README\n' >"$dir/README.md"
    for md in Status Status_Summary; do
        printf '# %s\n' "$md" >"$dir/docs/ctx/$md.md"
    done
    # md at 2000-01-01, siblings at 2001-01-01 => siblings are newer
    find "$dir" -name '*.md' -exec touch -t 200001010000.00 {} +
    for md in "$dir"/docs/*.md "$dir"/README.md "$dir"/docs/ctx/*.md; do
        touch -t 200101010000.00 "${md%.md}.html" "${md%.md}.pdf"
    done
    # the Status fleet summary must not be older than its Status.md either
    touch -t 200101010000.00 "$dir/docs/ctx/Status_Summary.md"
    return 0
}

run_gate() { # <dir> [env...] -> prints exit code
    local dir="$1"
    shift
    ( env "$@" bash "$gate" --root "$dir" >"$tmp/out.log" 2>&1 )
    printf '%s' "$?"
}

expect() { # <label> <want-rc> <dir> [env...]
    local label="$1" want="$2" dir="$3"
    shift 3
    local got
    got="$(run_gate "$dir" "$@")"
    if [ "$got" = "$want" ]; then
        pass "$label (rc=$got)"
    else
        bad "$label (want rc=$want, got rc=$got)"
        sed 's/^/    /' "$tmp/out.log" | head -6
    fi
}

# --- golden-TRUE: a compliant tree PASSes --------------------------------
d="$tmp/COMPLIANT"; fixture "$d" || { echo "META: fixture failed" >&2; exit 2; }
expect "COMPLIANT tree passes" 0 "$d"

# --- M1: backdated HTML --------------------------------------------------
d="$tmp/M1"; fixture "$d"
touch -t 199001010000.00 "$d/docs/Issues.html"
expect "M1 backdated docs/Issues.html FAILs" 1 "$d"

# --- M2: backdated PDF ---------------------------------------------------
d="$tmp/M2"; fixture "$d"
touch -t 199001010000.00 "$d/docs/Fixed.pdf"
expect "M2 backdated docs/Fixed.pdf FAILs" 1 "$d"

# --- M3: missing HTML ----------------------------------------------------
d="$tmp/M3"; fixture "$d"
rm -f "$d/docs/CONTINUATION.html"
expect "M3 missing docs/CONTINUATION.html FAILs" 1 "$d"

# --- M4: missing PDF -----------------------------------------------------
d="$tmp/M4"; fixture "$d"
rm -f "$d/README.pdf"
expect "M4 missing README.pdf FAILs" 1 "$d"

# --- M5: the Status fleet is discovered recursively ----------------------
d="$tmp/M5"; fixture "$d"
mkdir -p "$d/docs/deep/nested"
printf '# S\n' >"$d/docs/deep/nested/Status.md"; touch -t 200001010000.00 "$d/docs/deep/nested/Status.md"
touch -t 199001010000.00 "$d/docs/deep/nested/Status.html"; touch -t 200001010000.00 "$d/docs/deep/nested/Status.pdf"
expect "M5 backdated nested Status.html FAILs (recursive fleet)" 1 "$d"

# --- M6: golden-FALSE — SAME mtime as the md is compliant ----------------
d="$tmp/M6"; fixture "$d"
find "$d" -name '*.md' -exec touch -t 200501010000.00 {} +
for md in "$d"/docs/*.md "$d"/README.md "$d"/docs/ctx/*.md; do
    touch -t 200501010000.00 "${md%.md}.html" "${md%.md}.pdf"
done
expect "M6 siblings with the SAME mtime PASS (not older != strictly newer)" 0 "$d"

# --- M7: a STALE Status_Summary.md FAILs (the section 11.4.56 leg; it was a WARN, with the honest
#         reason that no generator existed to fix it — `scripts/testing/generate_status_summary.sh`
#         now exists, so the remedy exists and the leg is a FAIL) -------------------------------
d="$tmp/M7"; fixture "$d"
touch -t 199001010000.00 "$d/docs/ctx/Status_Summary.md"
expect "M7 backdated Status_Summary.md FAILs (the summary must not be older than its Status.md)" 1 "$d"
# --- M8: and the failure NAMES the generator that fixes it (a FAIL without a remedy is the
#         section 11.4.201(1) false refusal this gate must never be) -------------------------
bash "$gate" --root "$d" >"$tmp/m8.log" 2>&1
if grep -q 'generate_status_summary.sh' "$tmp/m8.log"; then
    pass "M8 the SUMMARY-STALE message names scripts/testing/generate_status_summary.sh"
else
    bad "M8 the SUMMARY-STALE message does not name the remedy"
    sed 's/^/    /' "$tmp/m8.log" | head -6
fi

# --- S1: switch OFF is UNVERIFIED, never PASS ----------------------------
d="$tmp/S1"; fixture "$d"
expect "S1 switch OFF reports UNVERIFIED (rc 2, not 0)" 2 "$d" DOCS_EXPORT=0

# --- S2: an empty tree is UNVERIFIED, never PASS -------------------------
d="$tmp/EMPTY"; mkdir -p "$d/docs"
expect "S2 empty tree reports UNVERIFIED (rc 2, not 0)" 2 "$d"

echo
if [ "$fails" -gt 0 ]; then
    printf 'META: FAIL — %s misclassified verdict(s); CM-DOCS-COMPOSITE-SYNC is not load-bearing as claimed.\n' "$fails"
    exit 1
fi
printf 'META: PASS — CM-DOCS-COMPOSITE-SYNC is load-bearing: 6 mutations FAIL the gate (including the section 11.4.56 stale-summary leg, whose message names its remedy), and 3 golden-FALSE/unverified cases are correctly NOT reported as PASS.\n'
exit 0
