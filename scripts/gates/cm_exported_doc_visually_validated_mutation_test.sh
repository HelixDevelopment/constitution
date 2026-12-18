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

# ── G5b PDF twin present but pdftotext ABSENT => BLIND (exit 2), never FAIL ──
# G6-R2-1: a missing optional extractor is an instrument that cannot see, not a defect of
# the tree (§11.4.201(1) false-positive refusal / (6) false-null). The PATH shim below holds
# every executable of /usr/bin and /bin except pdftotext, so the gate runs on a poppler-free host.
SHIM="$WORK/shim_nopdf"; mkdir -p "$SHIM"
for d in /usr/local/bin /bin /usr/bin; do
    [ -d "$d" ] || continue
    for f in "$d"/*; do
        b="${f##*/}"; [ "$b" = pdftotext ] && continue
        [ -e "$SHIM/$b" ] || ln -s "$f" "$SHIM/$b" 2>/dev/null || true
    done
done
nopdf_probe="$(PATH="$SHIM" command -v pdftotext 2>/dev/null || true)"
R="$WORK/g5b"; make_pair "$R" 'Alpha Report' 'Alpha Report'
head -c 3000 /dev/zero | tr '\0' 'p' > "$R/docs/doc.pdf"
run_nopdf() { local gate="${1:-$GATE_SRC}" rc=0; PATH="$SHIM" "$gate" --root "$R" --quiet >"$WORK/out8.txt" 2>&1 || rc=$?; echo "$rc"; }
if [ -n "$nopdf_probe" ]; then
    ok "G5b skipped-with-reason: could not hide pdftotext on this host (shim still finds it), so the missing-extractor path is not exercised (§11.4.3)"
else
    rc="$(run_nopdf)"
    [ "$rc" = 2 ] && ok "G5b missing extractor: a PDF twin with pdftotext absent => exit 2 BLIND, not FAIL"         || bad "G5b missing extractor: exited ${rc}, expected 2 (BLIND) — a missing tool reads as a defect of the tree"
    grep -q "BLIND" "$WORK/out8.txt" && ok "G5b names BLIND and the missing tool in its verdict line" || bad "G5b printed no BLIND verdict"
    R9="$WORK/g5c"; make_pair "$R9" 'Alpha Report' 'Wrong Heading'
    rc9=0; PATH="$SHIM" "$GATE_SRC" --root "$R9" --quiet >"$WORK/out8b.txt" 2>&1 || rc9=$?
    [ "$rc9" = 1 ] && ok "G5c polarity: a real HTML defect with no PDF twin still FAILs (exit 1) on a poppler-free host"         || bad "G5c polarity: exited ${rc9}, expected 1"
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

# ── M1 mutant: neuter the H1 comparison → G2 must stop failing ─────────────
MUT="$WORK/mut_h1.sh"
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
MUT2="$WORK/mut_floor.sh"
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

# ── M3 mutant: the missing-extractor path reverts to record_fail → G5b must stop seeing BLIND ──
MUT3="$WORK/mut_noblind.sh"
python3 - "$GATE_SRC" "$MUT3" <<'PY'
import sys,re
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
s = s.replace('no_extract=1', 'no_extract=0')
open(dst, "w").write(s)
PY
chmod +x "$MUT3"
if [ -z "$nopdf_probe" ]; then
    rc="$(run_nopdf "$MUT3")"
    [ "$rc" = 1 ] && ok "M3 gate mutant killed: disabling the missing-extractor flag turns BLIND back into FAIL (exit 1), so G5b detects it"         || bad "M3 gate mutant: exited ${rc}, expected 1 — G5b is not load-bearing"
else
    ok "M3 skipped-with-reason: G5b was not exercised on this host (§11.4.3)"
fi

echo
if [ "$FAILN" -eq 0 ]; then
    echo "  $PASSN/$PASSN cases GREEN — the gate is pair-mutation-proven (§1.1)"
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
