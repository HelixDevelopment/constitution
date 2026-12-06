#!/usr/bin/env bash
# cm_readme_doc_link_section_present_mutation_test.sh — paired §1.1 meta-test for
# cm_readme_doc_link_section_present.sh (CM-README-DOC-LINK-SECTION-PRESENT, §11.4.57).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL: every check it claims to perform must be able to FAIL
# on a tree that violates exactly that property, and the gate must never refuse a
# tree that satisfies §11.4.57 (a false-positive refusal is a §11.4.201(1)
# FAIL-bluff of the same severity as a false pass). Each fixture is a scratch
# project root holding only a README.md; the real repository is never modified
# (§11.4.84).
#
# Cases (golden):
#   G1 a valid §11.4.57 section                        -> exit 0
#   G2 no markers at all                                -> exit 1
#   G3 only the begin marker                            -> exit 1
#   G4 markers inverted                                 -> exit 1
#   G5 heading without the literal 'Tracked-Items'      -> exit 1
#   G6 table missing the 'Revision' column              -> exit 1
#   G7 README.md absent                                 -> exit 1
#
# Paired mutations (each is a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control   — the identity copy passes every case (the harness
#                            itself is not the reason a mutant is caught)
#   GM1 heading check disabled      -> G5 must be caught
#   GM2 inverted-marker check disabled -> G4 must be caught
#   GM3 column check disabled       -> G6 must be caught
#   GM4 missing-README returns 0    -> G7 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_readme_doc_link_section_present_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_README_DOCLINK_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants; it never affects the real gate's verdict logic,
#   which reads only --root).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). Read-only w.r.t. the repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, grep, sed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.57, §11.4.201(1)/(7)(b), §11.4.6,
#   §11.4.18 (the gate's guide: docs/scripts/cm_readme_doc_link_section_present.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_README_DOCLINK_GATE_UNDER_TEST:-$HERE/cm_readme_doc_link_section_present.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_readme_doclink_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# fixture <dir> <mode> : build a README.md for one case
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d"
    case "$mode" in
        valid)
            cat > "$d/README.md" <<'MD'
# Project
![Badge](https://img.shields.io/badge/x-green)
<!-- doc-link-section:begin -->
## Tracked-Items + Status Documents
| Document | Last modified | Revision | Markdown | HTML | PDF |
|---|---|---|---|---|---|
| Issues | 2026-12-06T00:00:00Z | 1 | [md](docs/Issues.md) | — | — |
<!-- doc-link-section:end -->
## Documentation Map
MD
            ;;
        no-markers)
            cat > "$d/README.md" <<'MD'
# Project
## Tracked-Items + Status Documents
| Document | Last modified | Revision | Markdown | HTML | PDF |
|---|---|---|---|---|---|
MD
            ;;
        only-begin)
            cat > "$d/README.md" <<'MD'
# Project
<!-- doc-link-section:begin -->
## Tracked-Items + Status Documents
| Document | Last modified | Revision | Markdown | HTML | PDF |
MD
            ;;
        inverted)
            cat > "$d/README.md" <<'MD'
# Project
<!-- doc-link-section:end -->
## Tracked-Items + Status Documents
| Document | Last modified | Revision | Markdown | HTML | PDF |
<!-- doc-link-section:begin -->
MD
            ;;
        wrong-heading)
            cat > "$d/README.md" <<'MD'
# Project
<!-- doc-link-section:begin -->
## Status documents
| Document | Last modified | Revision | Markdown | HTML | PDF |
<!-- doc-link-section:end -->
MD
            ;;
        missing-column)
            cat > "$d/README.md" <<'MD'
# Project
<!-- doc-link-section:begin -->
## Tracked-Items + Status Documents
| Document | Last modified | Markdown | HTML | PDF |
|---|---|---|---|---|
<!-- doc-link-section:end -->
MD
            ;;
        no-readme) : ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

# expect <case-id> <expected-rc> <fixture-mode> <gate>
expect() {
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 valid         "$g"
    expect G2 1 no-markers    "$g"
    expect G3 1 only-begin    "$g"
    expect G4 1 inverted      "$g"
    expect G5 1 wrong-heading "$g"
    expect G6 1 missing-column "$g"
    expect G7 1 no-readme     "$g"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_heading_check_disabled \
    "    fail \"C2 no markdown heading contains the literal 'Tracked-Items' — the section §11.4.57 mandates is absent\"" \
    "    : \"C2 check disabled by the mutation harness\""
mutate GM2_inverted_check_disabled \
    '        fail "C5 markers are inverted or coincident (begin line $b, end line $e) — no replaceable region exists"' \
    '        : "C5 check disabled by the mutation harness"'
mutate GM3_column_check_disabled \
    '                fail "C6 the marked region'"'"'s table is missing column(s):$missing"' \
    '                : "C6 check disabled by the mutation harness"'
mutate GM4_missing_readme_passes \
    '    fail "C1 README.md present at $README — §11.4.57'"'"'s canonical index has no home"' \
    '    exit 0'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
