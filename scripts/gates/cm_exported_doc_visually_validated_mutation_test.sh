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
#   L1 LIVE             the real repository                                 => exit 0
#   M1 gate mutant      H1 comparison neutered; G2 must stop failing        => mutant killed
#   M2 gate mutant      the byte floor removed; G3 must stop failing        => mutant killed
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_exported_doc_visually_validated_mutation_test.sh [--quiet]
#   Scratch trees under one mktemp -d, removed on every exit path; the repository
#   is READ only. bash, mktemp, sed, printf, stat.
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
GATE_SRC="$HERE/cm_exported_doc_visually_validated.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_mut.XXXXXX")" || exit 1
# Mutant copies of the gate live in a tree shaped like the repository so the gate finds its shared dependency
# library (scripts/lib/setup_dependencies.sh, named by the Roadmap-Item trailer of the commit that added this file) next to them.
trap 'rm -rf -- "${WORK:?}"' EXIT
mkdir -p "$WORK/scripts/gates" && ln -s "$HERE/../lib" "$WORK/scripts/lib" || exit 1

PASSN=0; FAILN=0; SKIPN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }
# skip: an honest SKIP-with-reason. It is counted separately and is NEVER part of the GREEN tally (§11.4.3, §11.4.201).
skip() { SKIPN=$((SKIPN + 1)); echo "  ⏭ SKIP $1"; }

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
# The fixture is made by ps2pdf when that works (with TMPDIR pointed at the work dir, which fixes the measured
# failure above when the ambient TMPDIR is not writable for gs), else by a hand-written one-blank-page PDF (a fixture
# INPUT fed to the real gate, §11.4.289(C)(3)). Whichever is used, pdftotext must READ it as zero text, or the case is a SKIP.
pdf_ok=0
if command -v pdftotext >/dev/null 2>&1; then
    R="$WORK/g5"; make_pair "$R" 'Alpha Report' 'Alpha Report'
    if command -v ps2pdf >/dev/null 2>&1; then
        printf '%%!PS\n%%%%EOF\n' > "$WORK/empty.ps"
        TMPDIR="$WORK" ps2pdf "$WORK/empty.ps" "$R/docs/doc.pdf" >/dev/null 2>&1 || true
    fi
    if [ ! -s "$R/docs/doc.pdf" ]; then
        printf '%s\n' '%PDF-1.4' '1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj' '2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj' \
            '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj' 'trailer<</Root 1 0 R/Size 4>>' '%%EOF' > "$R/docs/doc.pdf"
    fi
    if [ -s "$R/docs/doc.pdf" ] && [ -z "$(pdftotext -q "$R/docs/doc.pdf" - 2>/dev/null | tr -d '[:space:]')" ] && pdftotext -q "$R/docs/doc.pdf" - >/dev/null 2>&1; then
        pdf_ok=1
        rc="$(run_gate "$R")"
        [ "$rc" = 1 ] && ok "G5 mutation: a zero-text PDF twin => exit 1" \
            || bad "G5 mutation: an empty PDF exited ${rc}, expected 1"
    fi
fi
if [ "$pdf_ok" -eq 0 ]; then
    skip "G5: no pdftotext on this host or no readable zero-text PDF fixture, so the PDF arm is NOT exercised here (§11.4.3); not counted as GREEN"
fi

# G5b the dependency seam this change added: without pdftotext on PATH the gate must refuse (never PASS) for a PDF twin
R="$WORK/g5b"; make_pair "$R" 'Alpha Report' 'Alpha Report'
printf '%s\n' '%PDF-1.4' '%%EOF' > "$R/docs/doc.pdf"
NOP="$WORK/nopdf_bin"; mkdir -p "$NOP"
for d in /usr/bin /bin /usr/local/bin; do [ -d "$d" ] || continue; for f in "$d"/*; do b="${f##*/}"; case "$b" in pdftotext*) continue ;; esac; [ -e "$NOP/$b" ] || ln -s "$f" "$NOP/$b" 2>/dev/null || :; done; done
rc="$(PATH="$NOP" run_gate "$R")"
if [ "$rc" = 1 ] || [ "$rc" = 2 ]; then ok "G5b dependency: a PDF twin on a host without pdftotext => exit ${rc} (refuses, never PASS)"
else bad "G5b dependency: a PDF twin without pdftotext exited ${rc}, expected a refusal (1 or 2)"; fi

# G5e the instrument is blind, the document is fine (P2-9): a `pdftotext` that is PRESENT but extracts nothing (an exit-0 stub that
# prints nothing, an exit-1 stub) must give exit 2 BLIND and must NOT blame the document ("PDF-EMPTY" / "H1-ABSENT" are verdicts on the
# document). Each stub is a test double of the TOOL fed to the real gate (gate-logic test, §11.4.289(C)(2)); never evidence about poppler.
for stub in 'exit 0' 'exit 1' 'echo WRONGTEXT; exit 0'; do
    R="$WORK/g5e"; rm -rf -- "${R:?}"; make_pair "$R" 'Alpha Report' 'Alpha Report'
    head -c 1500 /dev/zero | tr '\0' ' ' | sed 's/^/%/' > "$R/docs/doc.pdf"
    SB="$WORK/stub_bin"; rm -rf -- "${SB:?}"; mkdir -p "$SB"; printf '#!/bin/sh\n%s\n' "$stub" > "$SB/pdftotext"; chmod +x "$SB/pdftotext"
    rc="$(PATH="$SB:$PATH" run_gate "$R")"
    if [ "$rc" = 2 ] && ! grep -q 'PDF-EMPTY\|H1-ABSENT' "$WORK/out.txt"; then ok "G5e blind instrument ('$stub'): exit 2 BLIND, the document is not blamed"
    else bad "G5e blind instrument ('$stub'): exit ${rc}; output: $(head -c 300 "$WORK/out.txt")"; fi
done

# G5f the instrument works on the control but fails on THIS file: the gate must say "pdftotext exited non-zero" (UNVERIFIED, exit 1),
# never "PDF-EMPTY" (a verdict on the document) (reviewer mutant G5: an extraction failure read as empty text).
R="$WORK/g5f"; rm -rf -- "${R:?}"; make_pair "$R" 'Alpha Report' 'Alpha Report'
head -c 1500 /dev/zero | tr '\0' ' ' | sed 's/^/%/' > "$R/docs/doc.pdf"
SB="$WORK/stub_bin_f"; rm -rf -- "${SB:?}"; mkdir -p "$SB"
printf '#!/bin/sh\ngrep -q "(HLX" "$2" 2>/dev/null || exit 1\nsed -n "s/.*(\\(HLX[0-9A-Za-z]*\\)).*/\\1/p" "$2"\n' > "$SB/pdftotext"; chmod +x "$SB/pdftotext"
rc="$(PATH="$SB:$PATH" run_gate "$R")"
if [ "$rc" = 1 ] && grep -q 'exited non-zero' "$WORK/out.txt" && ! grep -q 'PDF-EMPTY' "$WORK/out.txt"; then ok "G5f extraction fails on this file only: exit 1 UNVERIFIED (non-zero exit), the document is not called empty"
else bad "G5f extraction failure on one file: exit ${rc}; output: $(head -c 300 "$WORK/out.txt")"; fi

# G5d golden-good PDF arm: a PDF twin that CARRIES the source's H1 text must PASS (this is what proves the probe lets a present tool through)
pdf_good=0
if command -v pdftotext >/dev/null 2>&1; then
    R="$WORK/g5d"; make_pair "$R" 'Alpha Report' 'Alpha Report'
    printf '%s\n' '%PDF-1.4' '1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj' '2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj' \
        '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 400 400]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj' \
        '4 0 obj<</Length 44>>stream' 'BT /F1 18 Tf 20 200 Td (Alpha Report) Tj ET' 'endstream endobj' \
        '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj' 'trailer<</Root 1 0 R/Size 6>>' '%%EOF' > "$R/docs/doc.pdf"
    case "$(pdftotext -q "$R/docs/doc.pdf" - 2>/dev/null)" in *"Alpha Report"*) pdf_good=1 ;; esac
fi
if [ "$pdf_good" -eq 1 ]; then
    # pad the file past the byte floor with a PDF comment so only the text/H1 logic decides
    head -c 1500 /dev/zero | tr '\0' ' ' | sed 's/^/%/' >> "$R/docs/doc.pdf"; printf '\n' >> "$R/docs/doc.pdf"
    rc="$(run_gate "$R")"
    [ "$rc" = 0 ] && ok "G5d golden-good PDF: a PDF twin carrying the source's H1 => exit 0 (the dependency probe lets a present pdftotext through)" \
        || bad "G5d golden-good PDF exited ${rc}, expected 0: $(head -c 300 "$WORK/out.txt")"
else
    skip "G5d: pdftotext absent or could not read the hand-written text PDF fixture, so the golden-good PDF case did not run; not counted as GREEN"
fi

# G5g PDF H1-ABSENT (R3-G): a PDF twin rendered from a DIFFERENT document (readable text, but not the source's H1) must FAIL
# and name the PDF; the HTML twin of the same pair is correct, so only the PDF arm can detect it (kills a neutered PDF H1 comparison).
if [ "$pdf_good" -eq 1 ]; then
    R="$WORK/g5g"; make_pair "$R" 'Alpha Report' 'Alpha Report'
    printf '%s\n' '%PDF-1.4' '1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj' '2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj' \
        '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 400 400]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj' \
        '4 0 obj<</Length 44>>stream' 'BT /F1 18 Tf 20 200 Td (Zeta Other)  Tj ET' 'endstream endobj' \
        '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj' 'trailer<</Root 1 0 R/Size 6>>' '%%EOF' > "$R/docs/doc.pdf"
    head -c 1500 /dev/zero | tr '\0' ' ' | sed 's/^/%/' >> "$R/docs/doc.pdf"; printf '\n' >> "$R/docs/doc.pdf"
    rc="$(run_gate "$R")"
    if [ "$rc" = 1 ] && grep -q 'doc.pdf H1-ABSENT' "$WORK/out.txt" && ! grep -q 'doc.html' "$WORK/out.txt"; then
        ok "G5g mutation: a PDF twin of a different document => exit 1, H1-ABSENT names doc.pdf (the HTML twin is not blamed)"
    else bad "G5g PDF H1-ABSENT: exit ${rc}; output: $(head -c 300 "$WORK/out.txt")"; fi
else
    skip "G5g: pdftotext absent or the text PDF fixture unreadable, so the PDF H1-ABSENT case did not run; not counted as GREEN"
fi

# G5c the shared dependency library missing next to the gate => BLIND (exit 2), never a PASS
mkdir -p "$WORK/nolib/scripts/gates"; cp "$GATE_SRC" "$WORK/nolib/scripts/gates/gate.sh"
R="$WORK/g5c"; make_pair "$R" 'Alpha Report' 'Alpha Report'
rc="$(run_gate "$R" "$WORK/nolib/scripts/gates/gate.sh")"
[ "$rc" = 2 ] && ok "G5c dependency library missing => exit 2 BLIND, never PASS" || bad "G5c dependency library missing exited ${rc}, expected 2"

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

# ── M1 mutant: neuter the H1 comparison → G2 must stop failing ─────────────
MUT="$WORK/scripts/gates/mut_h1.sh"
python3 - "$GATE_SRC" "$MUT" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
s = s.replace('''printf '%s' "$txt" | norm | grep -Fq -- "$want" && echo yes || echo no''',
              '''echo yes''')
open(dst, "w").write(s)
PY
chmod +x "$MUT"
R="$WORK/g2"
rc="$(run_gate "$R" "$MUT")"
if [ "$rc" = 0 ]; then
    ok "M1 gate mutant killed: neutering the H1 comparison makes the broken pair pass (exit 0), so case G2 detects it"
elif [ "$rc" = 2 ]; then
    ok "M1 gate mutant killed: neutering the H1 comparison trips the gate's own control needle (exit 2 BLIND)"
else
    bad "M1 gate mutant: expected exit 0 or 2, got ${rc} — the harness would not notice a broken gate"
fi

# ── M2 mutant: remove the byte floor → G3 must stop failing ────────────────
MUT2="$WORK/scripts/gates/mut_floor.sh"
python3 - "$GATE_SRC" "$MUT2" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
s = s.replace('min_bytes=1024', 'min_bytes=0')
open(dst, "w").write(s)
PY
chmod +x "$MUT2"
R="$WORK/g3"
rc="$(run_gate "$R" "$MUT2")"
if [ "$rc" = 0 ]; then
    ok "M2 gate mutant killed: removing the byte floor makes the degenerate twin pass (exit 0), so case G3 detects it"
else
    bad "M2 gate mutant: with the floor removed the degenerate twin still exited ${rc}, expected 0 — G3 is not load-bearing"
fi


# ── M3 mutant: an extraction failure on a file is read as "empty text" → G5f must stop passing ──
MUT3="$WORK/scripts/gates/mut_blame.sh"
python3 - "$GATE_SRC" "$MUT3" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
n = s.count('2>/dev/null)" || return 4')
assert n == 1, n
open(dst, "w").write(s.replace('2>/dev/null)" || return 4', '2>/dev/null)" || true'))
PY
chmod +x "$MUT3"
rc="$(PATH="$WORK/stub_bin_f:$PATH" run_gate "$WORK/g5f" "$MUT3")"
if [ "$rc" = 1 ] && grep -q 'PDF-EMPTY' "$WORK/out.txt"; then ok "M3 gate mutant killed: reading an extraction failure as empty text blames the document (PDF-EMPTY), so case G5f detects it"
else bad "M3 gate mutant: expected exit 1 with PDF-EMPTY, got ${rc} — G5f is not load-bearing"; fi

# ── M4 mutant: the control extraction is not asked (presence is enough) → G5e must stop being BLIND ──
MUT4="$WORK/scripts/gates/mut_presence.sh"
python3 - "$GATE_SRC" "$MUT4" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
n = s.count('    if sd_pdftotext_usable; then pdf_tool_ok=1;')
assert n == 1, n
open(dst, "w").write(s.replace('    if sd_pdftotext_usable; then pdf_tool_ok=1;', '    if sd_have_tool pdftotext; then pdf_tool_ok=1;'))
PY
chmod +x "$MUT4"
R="$WORK/g5e"; rm -rf -- "${R:?}"; make_pair "$R" 'Alpha Report' 'Alpha Report'
head -c 1500 /dev/zero | tr '\0' ' ' | sed 's/^/%/' > "$R/docs/doc.pdf"
SB="$WORK/stub_bin"; rm -rf -- "${SB:?}"; mkdir -p "$SB"; printf '#!/bin/sh\nexit 0\n' > "$SB/pdftotext"; chmod +x "$SB/pdftotext"
rc="$(PATH="$SB:$PATH" run_gate "$R" "$MUT4")"
if [ "$rc" = 1 ] && grep -q 'PDF-EMPTY' "$WORK/out.txt"; then ok "M4 gate mutant killed: presence-only probing lets a blind tool blame the document (PDF-EMPTY), so case G5e detects it"
else bad "M4 gate mutant: expected exit 1 with PDF-EMPTY, got ${rc} — G5e is not load-bearing"; fi

echo
if [ "$FAILN" -eq 0 ]; then
    if [ "$SKIPN" -gt 0 ]; then
        echo "  $PASSN/$PASSN cases GREEN, $SKIPN SKIPPED (not counted as GREEN) — the gate is pair-mutation-proven only for the cases that ran (§1.1)"
    else
        echo "  $PASSN/$PASSN cases GREEN — the gate is pair-mutation-proven (§1.1)"
    fi
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
