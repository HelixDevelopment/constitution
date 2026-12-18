#!/usr/bin/env bash
# cm_exported_doc_visually_validated_mutation_test.sh — §1.1 paired mutation test
# for CM-EXPORTED-DOC-VISUALLY-VALIDATED (§11.4.168).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. This test proves the gate CAN fail, by
# changing the CONDITION it asserts (D43: the condition moves, never an artefact
# the gate merely greps) inside disposable scratch trees, and by killing a mutant
# of the gate itself. Every case builds a whole scratch root with its own Markdown
# source and its own rendered twin, so nothing here depends on this repository's
# state and no case can be satisfied by editing a record the gate reads.
#
# ── Cases (both polarities) ─────────────────────────────────────────────────
#   G1 golden-good      source + twin carrying its H1                       => exit 0
#   G2 h1-absent        twin rendered from a DIFFERENT document             => exit 1, named
#   G3 degenerate       twin truncated below the byte floor                 => exit 1, named
#   G4 stale            (advisory by design — must NOT fail the gate)       => exit 0
#   G5 pdf-empty        a zero-text PDF twin                                => exit 1
#   G6 no-twins         a tree with Markdown but no exports                 => exit 3 SKIP
#   G7 extra-doc        two pairs, one broken                                => exit 1 (both counted)
#   G8 no-h1            a source with no H1                                  => exit 1, named
#   G5b/G5c             PDF twin, pdftotext ABSENT: clean HTML => 2 BLIND; HTML defect => 1 FAIL
#   P1 golden PDF       hand-written PDF carrying its H1                     => exit 0
#   P2 pdf-empty        hand-written PDF with no text (every host)           => exit 1 PDF-EMPTY
#   A  mixed            HTML H1-absent + PDF twin + pdftotext absent         => exit 1 (FAIL beats BLIND), disclosure
#   B  corrupt PDF      3000 junk bytes, poppler present                     => exit 1 PDF-UNREADABLE, never "absent"
#   C  mid-run crash    extractor ok on the probe + 1st file, then exit 139  => exit 1 PDF-UNREADABLE
#   C2 broken tool      pdftotext present but exits 127                      => exit 2 BLIND "BROKEN", never "absent"
#   C3 garbage tool     pdftotext exits 0 with garbage text on every call    => exit 2 BLIND "BROKEN" (pins the known-text half of the probe)
#   C4 failing tool     pdftotext prints real text, then exits 1             => exit 2 BLIND "BROKEN" (pins the exit-status half of the probe)
#   L1 LIVE             the real repository                                 => exit 0
#   M1 gate mutant      H1 comparison neutered; G2 must stop failing        => mutant killed
#   M2 gate mutant      the byte floor removed; G3 must stop failing        => mutant killed
#   M3..M7, RMB, RMC, RV1b, RV2b, RV8   see the mutant block: each mutant is asserted DIFFERENT from the
#                       original, run on its OWN explicit fixture (never a stale global)
#                       and required to change that fixture's exit code (G6-R3-2/-3)
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_exported_doc_visually_validated_mutation_test.sh [--quiet]
#   Scratch trees under one mktemp -d, removed on every exit path; the repository
#   is READ only. bash, mktemp, sed, printf, stat, python3 (the mutant builder).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.168, §11.4.201(1), §11.4.18 (guide:
#   docs/scripts/cm_exported_doc_visually_validated_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="${CMXDVV_GATE_UNDER_TEST:-$HERE/cm_exported_doc_visually_validated.sh}"  # override only to replay the RED against an older gate
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0; FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

# make_pair <dir> <source-h1> <twin-h1> <twin-body-bytes>
make_pair() {
    local dir="$1" src_h1="$2" twin_h1="$3" pad="${4:-2000}"
    mkdir -p "$dir/docs"
    printf '# %s\n\nA tracked document.\n' "$src_h1" > "$dir/docs/doc.md"
    { printf '<html><body><h1>%s</h1><p>' "$twin_h1"
      head -c "$pad" /dev/zero | tr '\0' 'x'
      printf '</p></body></html>\n'; } > "$dir/docs/doc.html"
}

run_gate() { # <root> [gate-path]
    local root="$1" gate="${2:-$GATE_SRC}" rc=0
    "$gate" --root "$root" --quiet >"$WORK/out.txt" 2>&1 || rc=$?
    echo "$rc"
}

# ── G1 golden-good ─────────────────────────────────────────────────────────
R="$WORK/g1"; make_pair "$R" 'Alpha Report' 'Alpha Report'
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: a twin carrying its source's H1 => exit 0" \
    || bad "G1 golden-good: a correct pair exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 the condition: H1 absent from the twin ──────────────────────────────
R="$WORK/g2"; make_pair "$R" 'Alpha Report' 'Beta Report'
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: the twin carries a DIFFERENT document's H1 => exit 1" \
    || bad "G2 mutation: H1-ABSENT exited ${rc}, expected 1 — the gate is decoration"
grep -q "H1-ABSENT" "$WORK/out.txt" && ok "G2 names the violation class (H1-ABSENT)" || bad "G2 did not name H1-ABSENT"
grep -q "doc.html" "$WORK/out.txt" && ok "G2 names the offending path (doc.html)" || bad "G2 did not name doc.html"

# ── G3 degenerate twin ─────────────────────────────────────────────────────
R="$WORK/g3"; make_pair "$R" 'Alpha Report' 'Alpha Report' 10
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: a 10-byte twin (below the 1024 floor) => exit 1" \
    || bad "G3 mutation: a degenerate twin exited ${rc}, expected 1"
grep -q "DEGENERATE" "$WORK/out.txt" && ok "G3 names the violation class (DEGENERATE)" || bad "G3 did not name DEGENERATE"

# ── G4 stale must NOT fail (mtime parity belongs to §11.4.60) ──────────────
R="$WORK/g4"; make_pair "$R" 'Alpha Report' 'Alpha Report'
touch -d '2020-01-01 00:00:00' "$R/docs/doc.html"
rc="$(run_gate "$R")"
if [ "$rc" = 0 ]; then
    ok "G4 polarity: a stale twin is ADVISORY, not a FAIL (mtime parity is §11.4.60's own gate) => exit 0"
else
    bad "G4 polarity: a stale twin exited ${rc}, expected 0 — this gate has taken over the composite gate's mandate"
fi
grep -q "ADVISORY" "$WORK/out.txt" && ok "G4 still PRINTS the staleness as advisory (never silent)" || bad "G4 hid the staleness"

# ── G5 a PDF twin with no extractable text ─────────────────────────────────
# The PDF arm needs a REAL zero-text PDF. MEASURED 2026-12-08 on this host: ps2pdf
# exits 0 but writes nothing (`GPL Ghostscript: Could not open temporary file
# /mnt/DATA7TB/claude-tmp/gs_XXXXXX`), so the case MUST skip-with-reason rather than
# assert against a file that was never created — a skip is honest, a fabricated PDF
# would be the bluff this whole test exists to prevent (§11.4.3 / §11.4.289).
pdf_ok=0
if command -v pdftotext >/dev/null 2>&1 && command -v ps2pdf >/dev/null 2>&1; then
    R="$WORK/g5"; make_pair "$R" 'Alpha Report' 'Alpha Report'
    printf '%%!PS\n%%%%EOF\n' > "$WORK/empty.ps"
    ps2pdf "$WORK/empty.ps" "$R/docs/doc.pdf" >/dev/null 2>&1 || true
    if [ -s "$R/docs/doc.pdf" ]; then
        pdf_ok=1
        rc="$(run_gate "$R")"
        [ "$rc" = 1 ] && ok "G5 mutation: a zero-text PDF twin => exit 1" \
            || bad "G5 mutation: an empty PDF exited ${rc}, expected 1"
    fi
fi
[ "$pdf_ok" -eq 0 ] && ok "G5 skipped-with-reason: no zero-text PDF could be produced on this host (ps2pdf writes nothing), so the PDF arm is not exercised here (§11.4.3)"

# ── PATH shims (hand-made executables; the real pdftotext is never mocked as evidence) ──
# no-poppler shim: every executable of /usr/local/bin, /bin, /usr/bin except pdftotext.
SHIM="$WORK/shim_nopdf"; mkdir -p "$SHIM"
for d in /usr/local/bin /bin /usr/bin; do
    [ -d "$d" ] || continue
    for f in "$d"/*; do
        b="${f##*/}"; [ "$b" = pdftotext ] && continue
        [ -e "$SHIM/$b" ] || ln -s "$f" "$SHIM/$b" 2>/dev/null || true
    done
done
nopdf_probe="$(PATH="$SHIM" command -v pdftotext 2>/dev/null || true)"
REAL_PDFTOTEXT="$(command -v pdftotext 2>/dev/null || true)"
have_pdftotext=0; [ -n "$REAL_PDFTOTEXT" ] && have_pdftotext=1

# mkpdf <file> <text-or-empty>: a hand-written minimal PDF (no Ghostscript needed), padded
# past the 1024-byte floor with a comment so only the PDF text decides the verdict.
mkpdf() {
    local f="$1" txt="$2" content
    if [ -n "$txt" ]; then content="BT /F1 12 Tf 10 50 Td ($txt) Tj ET"; else content=" "; fi
    { printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
      printf '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 100]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n'
      printf '4 0 obj<</Length %s>>stream\n%s\nendstream endobj\n' "${#content}" "$content"
      printf '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\n'
      printf '%%'; head -c 1300 /dev/zero | tr '\0' 'x'; printf '\n'
      printf 'trailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n'; } > "$f"
}

# run_on <root> [gate] [PATH-prefix-dir]: prints the exit code, output in $WORK/out_run.txt
run_on() {
    local root="$1" gate="${2:-$GATE_SRC}" pfx="${3:-}" rc=0
    if [ -n "$pfx" ]; then PATH="$pfx:$PATH" "$gate" --root "$root" --quiet >"$WORK/out_run.txt" 2>&1 || rc=$?
    else "$gate" --root "$root" --quiet >"$WORK/out_run.txt" 2>&1 || rc=$?; fi
    echo "$rc"
}
run_nopdf() { # <root> [gate]
    local root="$1" gate="${2:-$GATE_SRC}" rc=0
    PATH="$SHIM" "$gate" --root "$root" --quiet >"$WORK/out_run.txt" 2>&1 || rc=$?; echo "$rc"
}

# ── G5b PDF twin present, pdftotext ABSENT, clean HTML => BLIND (2), never FAIL ──
# G6-R2-1: a missing optional extractor is an instrument that cannot see (§11.4.201(1)/(6)).
R_G5B="$WORK/g5b"; make_pair "$R_G5B" 'Alpha Report' 'Alpha Report'
head -c 3000 /dev/zero | tr '\0' 'p' > "$R_G5B/docs/doc.pdf"
R_A="$WORK/caseA"; make_pair "$R_A" 'Alpha Report' 'Wrong Heading'; mkpdf "$R_A/docs/doc.pdf" 'Alpha Report'
if [ -n "$nopdf_probe" ]; then
    ok "G5b/G5c/A skipped-with-reason: could not hide pdftotext on this host (shim still finds it) (§11.4.3)"
else
    rc="$(run_nopdf "$R_G5B")"
    [ "$rc" = 2 ] && ok "G5b missing extractor, clean HTML: exit 2 BLIND, not FAIL" || bad "G5b exited ${rc}, expected 2 (BLIND)"
    grep -q "BLIND" "$WORK/out_run.txt" && ok "G5b names BLIND in its verdict line" || bad "G5b printed no BLIND verdict"
    grep -q "absent" "$WORK/out_run.txt" && ok "G5b names the true reason (absent)" || bad "G5b did not say the tool is absent"
    R_G5C="$WORK/g5c"; make_pair "$R_G5C" 'Alpha Report' 'Wrong Heading'
    rc="$(run_nopdf "$R_G5C")"
    [ "$rc" = 1 ] && ok "G5c an HTML defect with no PDF twin still FAILs on a poppler-free host" || bad "G5c exited ${rc}, expected 1"
    # A (G6-R3-1): defect + PDF twin + extractor absent => FAIL, defect printed even with --quiet, arm disclosed
    rc="$(run_nopdf "$R_A")"
    [ "$rc" = 1 ] && ok "A mixed: HTML H1-ABSENT + PDF twin + pdftotext absent => exit 1 (FAIL wins over BLIND)" || bad "A exited ${rc}, expected 1 — a proven defect was masked as BLIND"
    grep -q "H1-ABSENT" "$WORK/out_run.txt" && ok "A prints the defect even with --quiet" || bad "A hid the defect line"
    grep -q "DISCLOSURE" "$WORK/out_run.txt" && ok "A discloses that the PDF arm was not measured" || bad "A did not disclose the unmeasured PDF arm"
    grep -q "DISCLOSURE.*is absent" "$WORK/out_run.txt" && ok "A's disclosure carries its reason (absent)" || bad "A's disclosure lost its reason"
fi

CS="$WORK/shim_crash"; BS="$WORK/shim_broken"; GS="$WORK/shim_garbage"; FS="$WORK/shim_failrc"
if [ "$have_pdftotext" -eq 1 ]; then
    R_P1="$WORK/p1"; make_pair "$R_P1" 'Alpha Report' 'Alpha Report'; mkpdf "$R_P1/docs/doc.pdf" 'Alpha Report'
    rc="$(run_on "$R_P1")"; [ "$rc" = 0 ] && ok "P1 golden PDF: a hand-written PDF carrying its H1 => exit 0" || bad "P1 exited ${rc}, expected 0"
    R_P2="$WORK/p2"; make_pair "$R_P2" 'Alpha Report' 'Alpha Report'; mkpdf "$R_P2/docs/doc.pdf" ''
    rc="$(run_on "$R_P2")"; [ "$rc" = 1 ] && ok "P2 pdf-empty: a hand-written zero-text PDF => exit 1" || bad "P2 exited ${rc}, expected 1"
    grep -q "PDF-EMPTY" "$WORK/out_run.txt" && ok "P2 names PDF-EMPTY" || bad "P2 did not name PDF-EMPTY"
    R_B="$WORK/caseB"; make_pair "$R_B" 'Alpha Report' 'Alpha Report'; head -c 3000 /dev/zero | tr '\0' 'p' > "$R_B/docs/doc.pdf"
    rc="$(run_on "$R_B")"
    [ "$rc" = 1 ] && ok "B corrupt PDF, poppler present => exit 1" || bad "B exited ${rc}, expected 1 — a corrupt twin was not a FAIL"
    grep -q "PDF-UNREADABLE" "$WORK/out_run.txt" && ok "B names PDF-UNREADABLE" || bad "B did not name PDF-UNREADABLE"
    grep -qi "is absent" "$WORK/out_run.txt" && bad "B misreports 'absent' on a host that has the tool" || ok "B never claims the tool is absent"
    mkdir -p "$CS"
    printf '#!/bin/sh\nn=$(cat "%s/count" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/count"\nif [ "$n" -le 2 ]; then exec "%s" "$@"; fi\nexit 139\n' "$CS" "$CS" "$REAL_PDFTOTEXT" > "$CS/pdftotext"; chmod +x "$CS/pdftotext"
    R_C="$WORK/caseC"; make_pair "$R_C" 'Alpha Report' 'Alpha Report'; mkpdf "$R_C/docs/doc.pdf" 'Alpha Report'
    mkdir -p "$R_C/docs2"; printf '# Beta Note\n\nbody\n' > "$R_C/docs2/b.md"
    printf '<html><body><h1>Beta Note</h1>%s</body></html>\n' "$(head -c 2000 /dev/zero | tr '\0' 'b')" > "$R_C/docs2/b.html"; mkpdf "$R_C/docs2/b.pdf" 'Beta Note'
    rc="$(run_on "$R_C" "$GATE_SRC" "$CS")"
    [ "$rc" = 1 ] && ok "C extractor crashes (139) after a good probe and first file => exit 1" || bad "C exited ${rc}, expected 1"
    grep -q "PDF-UNREADABLE" "$WORK/out_run.txt" && ok "C names PDF-UNREADABLE" || bad "C did not name PDF-UNREADABLE"
    grep -qi "is absent" "$WORK/out_run.txt" && bad "C misreports 'absent'" || ok "C never claims the tool is absent"
    mkdir -p "$BS"; printf '#!/bin/sh\nexit 127\n' > "$BS/pdftotext"; chmod +x "$BS/pdftotext"
    R_C2="$WORK/caseC2"; make_pair "$R_C2" 'Alpha Report' 'Alpha Report'; mkpdf "$R_C2/docs/doc.pdf" 'Alpha Report'
    rc="$(run_on "$R_C2" "$GATE_SRC" "$BS")"
    [ "$rc" = 2 ] && ok "C2 pdftotext present but broken (exit 127), clean HTML => exit 2 BLIND" || bad "C2 exited ${rc}, expected 2"
    grep -q "BROKEN" "$WORK/out_run.txt" && ok "C2 says BROKEN (proven by the control probe)" || bad "C2 did not say BROKEN"
    grep -qi "is absent" "$WORK/out_run.txt" && bad "C2 misreports 'absent'" || ok "C2 never claims the tool is absent"
    # C3: exits 0 but returns garbage (known-text half of the probe); C4: real text, then exit 1 (exit-status half)
    mkdir -p "$GS" "$FS"
    printf '#!/bin/sh\necho zzz\nexit 0\n' > "$GS/pdftotext"; chmod +x "$GS/pdftotext"
    printf '#!/bin/sh\n"%s" "$@"\nexit 1\n' "$REAL_PDFTOTEXT" > "$FS/pdftotext"; chmod +x "$FS/pdftotext"
    R_C3="$WORK/caseC3"; make_pair "$R_C3" 'Alpha Report' 'Alpha Report'; mkpdf "$R_C3/docs/doc.pdf" 'Alpha Report'
    rc="$(run_on "$R_C3" "$GATE_SRC" "$GS")"
    [ "$rc" = 2 ] && ok "C3 extractor exits 0 with garbage text, clean HTML => exit 2 BLIND" || bad "C3 exited ${rc}, expected 2"
    grep -q "BROKEN" "$WORK/out_run.txt" && ok "C3 says BROKEN" || bad "C3 did not say BROKEN"
    grep -q "H1-ABSENT" "$WORK/out_run.txt" && bad "C3 reported a false H1-ABSENT defect from a blind extractor" || ok "C3 reports no false defect"
    R_C4="$WORK/caseC4"; make_pair "$R_C4" 'Alpha Report' 'Alpha Report'; mkpdf "$R_C4/docs/doc.pdf" 'Alpha Report'
    rc="$(run_on "$R_C4" "$GATE_SRC" "$FS")"
    [ "$rc" = 2 ] && ok "C4 extractor prints real text but exits 1, clean HTML => exit 2 BLIND" || bad "C4 exited ${rc}, expected 2"
    grep -q "BROKEN" "$WORK/out_run.txt" && ok "C4 says BROKEN" || bad "C4 did not say BROKEN"
    grep -q "PDF-UNREADABLE" "$WORK/out_run.txt" && bad "C4 reported a false PDF-UNREADABLE defect from a failing extractor" || ok "C4 reports no false defect"
else
    ok "P1/P2/B/C/C2 skipped-with-reason: pdftotext is not installed on this host, so the poppler-present arm is not exercised (§11.4.3)"
fi

# ── G6 no twins at all => SKIP, never a vacuous PASS ───────────────────────
R="$WORK/g6"; mkdir -p "$R/docs"; printf '# Only A Source\n' > "$R/docs/solo.md"
rc="$(run_gate "$R")"
[ "$rc" = 3 ] && ok "G6 no-twins: a tree with no exports => exit 3 SKIP, never PASS" \
    || bad "G6 no-twins: expected exit 3, got ${rc}"

# ── G7 one broken pair among two ───────────────────────────────────────────
R="$WORK/g7"; make_pair "$R" 'Alpha Report' 'Alpha Report'
mkdir -p "$R/docs"
printf '# Gamma Note\n\nbody\n' > "$R/docs/g.md"
printf '<html><body><h1>Wrong Heading</h1>%s</body></html>\n' "$(head -c 2000 /dev/zero | tr '\0' 'y')" > "$R/docs/g.html"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G7 mutation: one of two pairs broken => exit 1" \
    || bad "G7 mutation: a half-broken tree exited ${rc}, expected 1"
grep -q "g.html" "$WORK/out.txt" && ok "G7 names the broken pair (g.html)" || bad "G7 did not name g.html"

# ── G8 a source with no H1 ─────────────────────────────────────────────────
R="$WORK/g8"; mkdir -p "$R/docs"
printf 'no heading here\n' > "$R/docs/headless.md"
printf '<html><body><h1>anything</h1>%s</body></html>\n' "$(head -c 2000 /dev/zero | tr '\0' 'z')" > "$R/docs/headless.html"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G8 mutation: a source with no H1 => exit 1 (nothing can be validated against it)" \
    || bad "G8 mutation: a headless source exited ${rc}, expected 1"
grep -q "NO-H1" "$WORK/out.txt" && ok "G8 names the violation class (NO-H1)" || bad "G8 did not name NO-H1"

# ── L1 the real repository ─────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
case "$rc" in
    0) ok "L1 live: the real repository PASSes (every exported twin opened and carried its H1)" ;;
    3) ok "L1 live: the real repository SKIPs (no exported twins) — an honest SKIP, not a PASS" ;;
    *) bad "L1 live: the real repository exited ${rc}, expected 0 or 3" ;;
esac

# ── Mutants of the gate (each asserted DIFFERENT from the original: a mutant equal to the original is a broken instrument, §11.4.273) ──
mkmut() { # <name> <old> <new>  -> $MUTPATH; rc 0 only when the old text existed and the mutant differs
    MUTPATH="$WORK/mut_$1.sh"
    python3 - "$GATE_SRC" "$MUTPATH" "$2" "$3" <<'PY' || return 1
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
if old not in s or old == new:
    sys.exit(1)
open(dst, "w").write(s.replace(old, new))
PY
    chmod +x "$MUTPATH"; cmp -s "$GATE_SRC" "$MUTPATH" && return 1
    return 0
}
mutant_case() { # <id> <label> <old> <new> <fixture-root> <plain|nopdf|crash|broken> <expected-rc>
    local id="$1" label="$2" old="$3" new="$4" root="$5" kind="$6" want="$7" rc
    if ! mkmut "$id" "$old" "$new"; then bad "$id mutant could not be built: the replaced text is absent from the gate or equals its replacement (broken instrument)"; return; fi
    case "$kind" in
        nopdf)  rc="$(run_nopdf "$root" "$MUTPATH")" ;;
        crash)  rc="$(run_on "$root" "$MUTPATH" "$CS")" ;;
        broken) rc="$(run_on "$root" "$MUTPATH" "$BS")" ;;
        garbage) rc="$(run_on "$root" "$MUTPATH" "$GS")" ;;
        failrc) rc="$(run_on "$root" "$MUTPATH" "$FS")" ;;
        *)      rc="$(run_on "$root" "$MUTPATH")" ;;
    esac
    if [ "$rc" = "$want" ]; then ok "$id mutant killed: $label (own fixture exit $rc)"
    else bad "$id mutant SURVIVED: $label — expected exit $want on its own fixture, got $rc"; fi
}

# M1: H1 comparison neutered (fixture g2)
if mkmut M1 'printf '"'"'%s'"'"' "$txt" | norm | grep -Fq -- "$want" && echo yes || echo no' 'echo yes'; then
    rc="$(run_on "$WORK/g2" "$MUTPATH")"
    case "$rc" in
        0) ok "M1 gate mutant killed: neutering the H1 comparison makes the broken pair pass (exit 0)" ;;
        2) ok "M1 gate mutant killed: neutering the H1 comparison trips the control needle (exit 2 BLIND)" ;;
        *) bad "M1 gate mutant: expected exit 0 or 2, got ${rc}" ;;
    esac
else bad "M1 mutant could not be built (broken instrument)"; fi
# M2: byte floor removed (fixture g3)
mutant_case M2 "removing the byte floor makes the degenerate twin pass" 'min_bytes=1024' 'min_bytes=0' "$WORK/g3" plain 0

if [ -z "$nopdf_probe" ]; then
    # M3: unmeasured-arm flag disabled; explicit fixture g5b, where the intact gate gives 2 and the mutant a silent 0
    mutant_case M3 "disabling the unmeasured-arm flag turns BLIND into a silent PASS on g5b" 'no_extract=1; [ -n "$no_extract_first" ] ||' 'no_extract=0; [ -n "$no_extract_first" ] ||' "$R_G5B" nopdf 0
    # RMC: BLIND decided before FAIL (the round-2 order) => case A flips 1 -> 2
    mutant_case RMC "BLIND decided before FAIL masks the mixed defect (case A)" 'if [ "$n_fail" -gt 0 ]; then
    printf' 'if [ "$no_extract" -eq 1 ]; then blind UNVERIFIED "masked"; fi
if [ "$n_fail" -gt 0 ]; then
    printf' "$R_A" nopdf 2
    # M7: the disclosure removed
    if mkmut M7 'DISCLOSURE: the PDF arm was NOT measured' 'NOTE: pdf'; then
        run_nopdf "$R_A" "$MUTPATH" >/dev/null
        grep -q DISCLOSURE "$WORK/out_run.txt" && bad "M7 mutant SURVIVED: the disclosure is still printed" || ok "M7 mutant killed: dropping the disclosure removes it from the FAIL line (case A pins it)"
    else bad "M7 mutant could not be built"; fi
    # vacuity guard (G6-R3-2): the intact gate must NOT behave like M3's mutant on its fixture
    rc="$(run_nopdf "$R_G5B")"; [ "$rc" = 2 ] && ok "M3 vacuity guard: the intact gate gives 2 on g5b, so a mutant exit of 0 there is a real difference" || bad "M3 vacuity guard: intact gate exited ${rc} on g5b"
else
    ok "M3/RMC/M7 skipped-with-reason: pdftotext could not be hidden on this host (§11.4.3)"
fi

if [ "$have_pdftotext" -eq 1 ]; then
    mutant_case RMB "PDF-EMPTY folded away (case P2)" 'record_fail "$pdf" "PDF-EMPTY' ': "$pdf" "PDF-EMPTY' "$R_P2" plain 0
    mutant_case M4 "per-file extractor failure mapped to BLIND instead of PDF-UNREADABLE (case B)" '*) record_fail "$pdf" "PDF-UNREADABLE' '*) no_extract=1; no_extract_first="$pdf"; : "PDF-UNREADABLE' "$R_B" plain 2
    mutant_case M5 "control probe disabled so a broken tool is trusted (case C2)" 'if [ "$probe_rc" -eq 0 ] && printf' 'if true || printf' "$R_C2" broken 1
    R_M6="$WORK/m6"; make_pair "$R_M6" 'Alpha Report' 'Alpha Report'; mkpdf "$R_M6/docs/doc.pdf" 'Some Other Document'
    rc="$(run_on "$R_M6")"; [ "$rc" = 1 ] && ok "M6 base: a PDF rendered from a different document => exit 1" || bad "M6 base exited ${rc}, expected 1"
    mutant_case RV1b "probe text check removed, exit-status check kept (case C3)" 'grep -Fq -- "control probe phrase"' "grep -q ''" "$R_C3" garbage 1
    mutant_case RV8 "probe text check weakened to any output (case C3)" 'grep -Fq -- "control probe phrase"' 'grep -q .' "$R_C3" garbage 1
    mutant_case RV2b "probe exit-status check removed, text check kept (case C4)" '2>/dev/null)"; probe_rc=$?' '2>/dev/null)"; probe_rc=0' "$R_C4" failrc 1
    mutant_case M6 "PDF H1-ABSENT arm neutered" '[ "$pc_out" = "yes" ] || record_fail' '[ "$pc_out" = "yes" ] || : record_fail' "$R_M6" plain 0
else
    ok "RMB/M4/M5/M6 skipped-with-reason: pdftotext not installed (§11.4.3)"
fi

echo
if [ "$FAILN" -eq 0 ]; then
    echo "  $PASSN/$PASSN cases GREEN — the gate is pair-mutation-proven (§1.1)"
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
