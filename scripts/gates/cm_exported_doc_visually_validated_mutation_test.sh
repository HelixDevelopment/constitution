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
#   G5 pdf-empty        a hand-written zero-text PDF twin (no Ghostscript)   => exit 1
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
#   C6 hung file        extractor ok on the probe, then hangs                => exit 1 PDF-UNREADABLE 'timed out'
#   MATRIX              every cell of {extractor state} x {HTML} x {PDF} x {pair layout}: 456 cells; the layouts put the varied pair
#                       first, last and in the middle of 1 to 3 pairs (3:first and 3:last added in G6S-R2), in a FIXED walk order (the gate sorts with LC_ALL=C); the
#                       table is complete and consistent, its RULES are executed against every row, decide() equals it, each cell
#                       is run by behaviour (exit, token, machine line, counts, first unmeasured PDF, text). The table-derived
#                       mutants (verdict flips, precedence, probe halves, time limit, disclosure: VF*, PRC*, PRS1, PB1-PB9, UM1-UM7;
#                       the reviewer mutants N1-N6, N5e, RV1b, RV8, RV2b are among them) are killed by a deviating cell or a
#                       decide() row; the cross-pair state-leak mutants (LKR*, R1b, R1c, R27, R1f, LK5-LK12) only by a CELL
#   POS, ORD            the class x position dimension (G6S-R2-1): each of the 8 per-pair FAIL classes (HTML H1-ABSENT, PDF H1-ABSENT,
#                       PDF-UNREADABLE, HTML DEGENERATE, NO-H1, HTML UNVERIFIED, PDF DEGENERATE, PDF-EMPTY) at slot 1, 2 and 3 of a
#                       three-pair tree (24 cells), two members of one class in slots 1 and 3 (8 cells), every ordered pair of two
#                       different classes (56 cells), each checking the exact ordered FAIL lines and the `not rendered from <rel>`
#                       text; plus twelve sibling directories in a scrambled creation order (the sort cannot pass by volume luck).
#                       The reviewer's 23 pair-order / leak mutants (PO1-PO10, LKX1-LKX12, UV1) are killed by these cells or the
#                       matrix, in both locales. CMXDVV_NO_POS_CELLS=1 replays the RED (the mutants against the matrix alone).
#   WALK                (G6S-R3-1/-2, round 4) ONE generated tree of ~50 pairs: the 14 defect classes (the 8 of POS plus SU unreadable source, HDX
#                       tiny HTML with a wrong H1, PDX tiny PDF with wrong text, PX unreadable PDF, PZ 0-byte PDF, R127 an extractor status of 127)
#                       in order, reversed and rotated by five, with clean companions between the blocks (a late-H1 HTML, a symlinked HTML twin),
#                       directory names with a space, in upper case and 80 characters long, a case-tie pair, two Markdown files without a twin, and
#                       an extractor stand-in that DRAINS stdin. Expected output (every live and final FAIL line in order, the '... and K more'
#                       line, the verdict line, the census, the attribution text) is DERIVED from the class table. WALK-ABSENT repeats it with the
#                       extractor absent. RL (a symlinked --root), NL (a newline in a directory name) and TERM (a TERM during the scratch
#                       creation, by a mkdir stand-in that sleeps) are named cells. EVERY gate run gets its own TMPDIR and a closed stdin, and
#                       the scratch directory must be gone afterwards (kills the review's TL1 and the pair-list leaks).
#                       The review's 19 round-3 mutants (P4U P4D P4N P4A C4 C20 MO1 W1 W2 SP1 SY1 UR1 UR2 Z0P DN1 HG1 A127 TL1 CF1) and its
#                       3 controls (K1 K2 K3) are adopted: K1 and K3 are killed by these cells, K2 became a documented equivalent in fix round 2 (block extraction never yields whitespace-only text); SP1/SP1b restate the stdin leak for the array walk;
#                       NLN1 RS1 STL1 TRP1 UNR1 PIPE1 are mutants of the round-4 changes; EQ1 and EQ2 were claimed equivalent in round 4 and are NOT: the stdin axis cell kills them (R4-1, R4-2).
#   AX (round 5)        axes added to the class table, not single cells: defect combinations inside one pair (S x H x P triples, forward and
#                       reversed), the symlink kind of each twin (link, dangling, special, symlinked dir / .md inside the root), near-miss H1 twins,
#                       caller stdin state (closed, open pipe, finite file), an extractor that leaves a writer behind (b1, b2 a TERM-ignoring
#                       session-detached grandchild), scratch growth, extractor-output file creation failure, umask, unique scratch names,
#                       TERM before the scratch directory exists, --root under .fc_worktrees/ or submodules/, --help, a newline in a printed path.
#                       CMXDVV_LIGHT=1 skips the 456-cell matrix and the old-mutant kill checks (iteration aid only, never a proof).
#                       The default extractor limit of every cell is 20 s (G6S-R3-3); only the timeout-state cells, C6, C7, C8 and T1 set 2 s.
#   C8                  a TERM-ignoring grandchild that holds the pipe: still PDF-UNREADABLE 'timed out'; the wait is bounded by its life
#   T1, DV, NP, Z, FN, ND, LO, C7, N2   time-limit value, --decide validation, --no-pdf, 0-byte HTML twin, the 7 fenced trees, the
#                       control needle with a blind extractor, locale-independent order, a TERM-ignoring extractor, no timeout(1)
#   M3..M7, RMB, RV1b, RV2b, RV8   see the mutant block: each mutant is asserted DIFFERENT from the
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
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="${CMXDVV_GATE_UNDER_TEST:-$HERE/cm_exported_doc_visually_validated.sh}"  # override only to replay the RED against an older gate
QUIET=0
# CMXDVV_LIGHT=1: build-check every pre-round-5 mutant and run only the new axis cells and the round-5 mutants (about 15 minutes, NOT a full proof;
# the full run, without the knob, is the evidence).
LIGHT="${CMXDVV_LIGHT:-0}"
[ "${1:-}" = "--quiet" ] && QUIET=1
# The locale is pinned for a reproducible run (G6S-R2-4); the cells do not depend on it (slot names fix the walk order), so the
# guide's second run is `CMXDVV_TEST_LOCALE=en_US.UTF-8 bash <this test>` and the result must not differ.
export LC_ALL="${CMXDVV_TEST_LOCALE:-C}"
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT
# a gate copy (every mutant) finds its HTML helper next to itself, in lib/: link it, or every mutant is BLIND on its HTML arm and is "killed" for the wrong reason
ln -s "$HERE/lib" "$WORK/lib"

# Every gate run gets its OWN private TMPDIR and a closed stdin (G6S-R3-1, R3-2: TL1, PO6). The gate's scratch directory
# must be gone after every run, whatever the verdict, and nothing the gate runs may read this test's stdin.
GTMP="$WORK/gtmp"; mkdir -p "$GTMP"; export TMPDIR="$GTMP"
scratch_after() { # silent: records what a run left in $GTMP in the FILE $WORK/cell_leak (cell_run runs inside $(...)) and removes it
    local l e
    l="$(ls -A "$GTMP" 2>/dev/null)"
    [ -n "$l" ] || return 0
    printf '%s' "$l" > "$WORK/cell_leak"
    for e in "$GTMP"/* "$GTMP"/.[!.]*; do [ -e "$e" ] && rm -rf -- "${e:?}"; done
    return 0
}

PASSN=0; FAILN=0; SKIPN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
skp() { SKIPN=$((SKIPN + 1)); echo "  ⏭ $1"; }   # an honest skip-with-reason: printed always, never counted as a pass (G6S-R1-6)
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
    "$gate" --root "$root" --quiet </dev/null >"$WORK/out.txt" 2>&1 || rc=$?
    scratch_after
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
# A hand-written zero-text PDF (mkpdf, no Ghostscript): MEASURED 2026-12-08 that ps2pdf exits 0 but writes nothing on this host,
# so the case used to skip (G6S-R2-4). It needs only pdftotext; without it the case skips with its reason (§11.4.3 / §11.4.289).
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

if command -v pdftotext >/dev/null 2>&1; then
    R="$WORK/g5"; make_pair "$R" 'Alpha Report' 'Alpha Report'; mkpdf "$R/docs/doc.pdf" ''
    rc="$(run_gate "$R")"
    [ "$rc" = 1 ] && ok "G5 mutation: a zero-text PDF twin => exit 1" || bad "G5 mutation: an empty PDF exited ${rc}, expected 1"
    grep -q "PDF-EMPTY" "$WORK/out.txt" && ok "G5 names PDF-EMPTY" || bad "G5 did not name PDF-EMPTY"
else
    skp "G5 skipped-with-reason: pdftotext is not installed on this host, so no PDF can be opened (§11.4.3)"
fi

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

# run_on <root> [gate] [PATH-prefix-dir]: prints the exit code, output in $WORK/out_run.txt
run_on() {
    local root="$1" gate="${2:-$GATE_SRC}" pfx="${3:-}" rc=0
    if [ -n "$pfx" ]; then PATH="$pfx:$PATH" "$gate" --root "$root" --quiet </dev/null >"$WORK/out_run.txt" 2>&1 || rc=$?
    else "$gate" --root "$root" --quiet </dev/null >"$WORK/out_run.txt" 2>&1 || rc=$?; fi
    scratch_after
    echo "$rc"
}
run_nopdf() { # <root> [gate]
    local root="$1" gate="${2:-$GATE_SRC}" rc=0
    PATH="$SHIM" "$gate" --root "$root" --quiet </dev/null >"$WORK/out_run.txt" 2>&1 || rc=$?; scratch_after; echo "$rc"
}

# ── G5b PDF twin present, pdftotext ABSENT, clean HTML => BLIND (2), never FAIL ──
# G6-R2-1: a missing optional extractor is an instrument that cannot see (§11.4.201(1)/(6)).
R_G5B="$WORK/g5b"; make_pair "$R_G5B" 'Alpha Report' 'Alpha Report'
head -c 3000 /dev/zero | tr '\0' 'p' > "$R_G5B/docs/doc.pdf"
R_A="$WORK/caseA"; make_pair "$R_A" 'Alpha Report' 'Wrong Heading'; mkpdf "$R_A/docs/doc.pdf" 'Alpha Report'
if [ -n "$nopdf_probe" ]; then
    skp "G5b/G5c/A skipped-with-reason: could not hide pdftotext on this host (shim still finds it) (§11.4.3)"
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
    printf '#!/bin/sh\nprintf "<block>\\n<line>\\n<word>zzz</word>\\n</line>\\n</block>\\n"\nexit 0\n' > "$GS/pdftotext"; chmod +x "$GS/pdftotext"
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
    skp "P1/P2/B/C/C2/C3/C4 skipped-with-reason: pdftotext is not installed on this host, so the poppler-present arm is not exercised (§11.4.3)"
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
"$GATE_SRC" --root "$REPO" --quiet </dev/null >"$WORK/live.txt" 2>&1 || rc=$?
case "$rc" in
    0) ok "L1 live: the real repository PASSes (every exported twin opened and carried its H1)" ;;
    3) ok "L1 live: the real repository SKIPs (no exported twins) — an honest SKIP, not a PASS" ;;
    *) bad "L1 live: the real repository exited ${rc}, expected 0 or 3" ;;
esac

# ── Mutants of the gate (each asserted DIFFERENT from the original: a mutant equal to the original is a broken instrument, §11.4.273) ──
mkmut() { # <name> <old> <new>  -> $MUTPATH; rc 0 only when the old text existed and the mutant differs
    MUTPATH="$WORK/mut_${1//[^A-Za-z0-9_.-]/_}.sh"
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
mutant_case() { # <id> <label> <old> <new> <fixture-root> <plain|nopdf|crash|broken|garbage|failrc> <expected-rc>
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
if mkmut M1 'printf '"'"'%s\n'"'"' "$txt" | norm_text | grep -Fx -- "$want" >/dev/null && echo yes || echo no' 'echo yes'; then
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
    # RMC (BLIND decided before FAIL) is now the table-derived mutant PRS1, run on every cell below
    # M7: the disclosure removed
    if mkmut M7 'DISCLOSURE: the PDF arm was NOT measured' 'NOTE: pdf'; then
        run_nopdf "$R_A" "$MUTPATH" >/dev/null
        grep -q DISCLOSURE "$WORK/out_run.txt" && bad "M7 mutant SURVIVED: the disclosure is still printed" || ok "M7 mutant killed: dropping the disclosure removes it from the FAIL line (case A pins it)"
    else bad "M7 mutant could not be built"; fi
    # vacuity guard (G6-R3-2): the intact gate must NOT behave like M3's mutant on its fixture
    rc="$(run_nopdf "$R_G5B")"; [ "$rc" = 2 ] && ok "M3 vacuity guard: the intact gate gives 2 on g5b, so a mutant exit of 0 there is a real difference" || bad "M3 vacuity guard: intact gate exited ${rc} on g5b"
else
    skp "M3/M7 skipped-with-reason: pdftotext could not be hidden on this host (§11.4.3)"
fi

if [ "$have_pdftotext" -eq 1 ]; then
    mutant_case RMB "PDF-EMPTY folded away (case P2)" 'record_fail "$pdf" "PDF-EMPTY' ': "$pdf" "PDF-EMPTY' "$R_P2" plain 0
    mutant_case M4 "per-file extractor failure mapped to BLIND instead of PDF-UNREADABLE (case B)" '*) record_fail "$pdf" "PDF-UNREADABLE' '*) no_extract=1; no_extract_first="$pdf"; : "PDF-UNREADABLE' "$R_B" plain 2
    mutant_case M5 "control probe disabled so a broken tool is trusted (case C2)" 'if [ "$probe_rc" -eq 0 ] && printf' 'if true || printf' "$R_C2" broken 1
    R_M6="$WORK/m6"; make_pair "$R_M6" 'Alpha Report' 'Alpha Report'; mkpdf "$R_M6/docs/doc.pdf" 'Some Other Document'
    rc="$(run_on "$R_M6")"; [ "$rc" = 1 ] && ok "M6 base: a PDF rendered from a different document => exit 1" || bad "M6 base exited ${rc}, expected 1"
    mutant_case RV1b "probe text check removed, exit-status check kept (case C3)" 'grep -F -- "control probe phrase" >/dev/null' "grep -q ''" "$R_C3" garbage 1
    mutant_case RV8 "probe text check weakened to any output (case C3)" 'grep -F -- "control probe phrase" >/dev/null' 'grep -q .' "$R_C3" garbage 1
    mutant_case RV2b "probe exit-status check removed, text check kept (case C4)" '; probe_rc=$?' '; probe_rc=0' "$R_C4" failrc 1
    mutant_case M6 "PDF H1-ABSENT arm neutered" '[ "$pc_out" = "yes" ] || record_fail' '[ "$pc_out" = "yes" ] || : record_fail' "$R_M6" plain 0
else
    skp "RMB/M4/M5/M6/RV1b/RV8/RV2b skipped-with-reason: pdftotext not installed (§11.4.3)"
fi

# ══ THE MATRIX (structural round, G6-R5): every cell of {extractor state} x {HTML outcome} x
# {PDF outcome} x {pair count} against ONE table, scripts/gates/cm_exported_doc_visually_validated_matrix.tsv ══
MATRIX="${CMXDVV_MATRIX:-$HERE/cm_exported_doc_visually_validated_matrix.tsv}"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
export CMXDVV_PDFTOTEXT_TIMEOUT=20   # G6S-R3-3: 20 s for every cell; the timeout-state cells (cell_run) and C6/C7/C8/T1 set 2 explicitly
V_STATES="ok absent broken-127 broken-garbage broken-failrc exit0-empty probe-partial timeout"
V_HTML="clean defect"; V_PDF="valid defective missing unreadable"

# shims for the states that are a PATH-prefix directory (absent is the stripped PATH; ok is the real tool)
mkdir -p "$WORK/sh_broken-127" "$WORK/sh_broken-garbage" "$WORK/sh_broken-failrc" "$WORK/sh_exit0-empty" "$WORK/sh_probe-partial" "$WORK/sh_timeout"
printf '#!/bin/sh\nexit 127\n' > "$WORK/sh_broken-127/pdftotext"
printf '#!/bin/sh\nprintf "<block>\\n<line>\\n<word>zzz</word>\\n</line>\\n</block>\\n"\nexit 0\n' > "$WORK/sh_broken-garbage/pdftotext"
[ "$have_pdftotext" -eq 1 ] && printf '#!/bin/sh\n"%s" "$@"\nexit 1\n' "$REAL_PDFTOTEXT" > "$WORK/sh_broken-failrc/pdftotext"
printf '#!/bin/sh\nexit 0\n' > "$WORK/sh_exit0-empty/pdftotext"
printf '#!/bin/sh\nprintf "<block>\\n<line>\\n<word>Control Probe</word>\\n</line>\\n</block>\\n"\nexit 0\n' > "$WORK/sh_probe-partial/pdftotext"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
printf '#!/bin/sh\nexec sleep 60\n' > "$WORK/sh_timeout/pdftotext"
chmod +x "$WORK"/sh_*/pdftotext 2>/dev/null

state_available() { # <state>: 0 when the host can build this state, else 1 (reason in $WORK/why)
    case "$1" in
        ok)            [ "$have_pdftotext" -eq 1 ] || { echo "pdftotext is not installed"; return 1; } ;;
        absent)        [ -z "$nopdf_probe" ] || { echo "pdftotext cannot be hidden on this host"; return 1; } ;;
        broken-failrc) [ "$have_pdftotext" -eq 1 ] || { echo "the fail-rc shim wraps the real pdftotext, which is not installed"; return 1; } ;;
    esac
    return 0
}

# Pair layouts: every pair sits in its own slot directory s1, s2, s3 and the gate walks files in `LC_ALL=C sort` order, so
# the slot order IS the walk order in every locale. V = the varied pair, K = a clean companion (valid HTML and PDF),
# D = a companion with a clean HTML twin and a DEFECTIVE PDF twin (G6S-R1-1: state set by one pair must not change how
# an earlier or a later pair is measured, so every layout puts companions before AND after the varied pair).
layout_of() { # <pairs> <order> -> the roles in walk order, empty when the combination does not exist
    case "$1:$2" in 1:-) echo V ;; 2:first) echo VK ;; 2:last) echo KV ;; 3:mid) echo KVD ;; 3:midr) echo DVK ;; 3:first) echo VKD ;; 3:last) echo KDV ;; *) echo "" ;; esac
}

# rules_of <state> <html> <pdf> <pairs> <order>: the RULES of the table header, executed. Sets R_fd (defects), R_fu
# (unmeasured arm), R_ex, R_tok, R_first (first PDF twin in walk order, relative), R_k (PDF twins opened and compared).
rules_of() {
    local st="$1" h="$2" p="$3" n="$4" order="$5" roles r i slot name has okst=0
    R_fd=0; R_fu=0; R_first=""; R_k=0; R_ex=3; R_tok=SKIP
    [ "$st" = ok ] && okst=1
    [ "$n" = 0 ] && return 0
    roles="$(layout_of "$n" "$order")"
    [ -n "$roles" ] || { R_ex=9; R_tok=INVALID; return 0; }
    local haspdf=0
    for ((i = 0; i < ${#roles}; i++)); do
        r="${roles:i:1}"; slot="s$((i + 1))"; has=1; name=beta
        case "$r" in
            V) name=doc
               [ "$h" = defect ] && R_fd=$((R_fd + 1))
               [ "$p" = missing ] && has=0
               if [ "$okst" -eq 1 ]; then
                   case "$p" in defective|unreadable) R_fd=$((R_fd + 1)) ;; valid) R_k=$((R_k + 1)) ;; esac
               fi ;;
            K) [ "$okst" -eq 1 ] && R_k=$((R_k + 1)) ;;
            D) name=gamma; [ "$okst" -eq 1 ] && R_fd=$((R_fd + 1)) ;;
        esac
        if [ "$has" -eq 1 ]; then haspdf=1; [ -n "$R_first" ] || R_first="$slot/$name.pdf"; fi
    done
    [ "$okst" -eq 0 ] && [ "$haspdf" -eq 1 ] && R_fu=1
    if   [ "$R_fd" -gt 0 ]; then R_ex=1; R_tok=FAIL
    elif [ "$R_fu" -eq 1 ]; then R_ex=2; R_tok=BLIND
    else R_ex=0; R_tok=PASS; fi
    return 0
}

write_html() { # <file> <h1> <pad-char>
    { printf '<html><body><h1>%s</h1><p>' "$2"; head -c 2000 /dev/zero | tr '\0' "$3"; printf '</p></body></html>\n'; } > "$1"
}

build_cell() { # <dir> <html> <pdf> <pairs> <order>
    local dir="$1" h="$2" p="$3" n="$4" order="$5" roles i r sl twin
    if [ "$n" = 0 ]; then mkdir -p "$dir/s1"; printf '# Alpha Report\n' > "$dir/s1/doc.md"; return; fi
    roles="$(layout_of "$n" "$order")"
    for ((i = 0; i < ${#roles}; i++)); do
        r="${roles:i:1}"; sl="$dir/s$((i + 1))"; mkdir -p "$sl"
        case "$r" in
            V)  twin='Alpha Report'; [ "$h" = defect ] && twin='Wrong Heading'
                printf '# Alpha Report\n\nA tracked document.\n' > "$sl/doc.md"; write_html "$sl/doc.html" "$twin" x
                case "$p" in
                    valid)      mkpdf "$sl/doc.pdf" 'Alpha Report' ;;
                    defective)  mkpdf "$sl/doc.pdf" 'Some Other Document' ;;
                    unreadable) head -c 3000 /dev/zero | tr '\0' 'p' > "$sl/doc.pdf" ;;
                esac ;;
            K)  printf '# Beta Note\n\nbody\n' > "$sl/beta.md"; write_html "$sl/beta.html" 'Beta Note' b; mkpdf "$sl/beta.pdf" 'Beta Note' ;;
            D)  printf '# Gamma Note\n\nbody\n' > "$sl/gamma.md"; write_html "$sl/gamma.html" 'Gamma Note' g; mkpdf "$sl/gamma.pdf" 'Some Other Document' ;;
        esac
    done
}

cell_run() { # <gate> <state> <root> -> exit code on stdout, output in $WORK/cell_out.txt (outer 40 s guard: a hang is a deviation)
    local gate="$1" st="$2" root="$3" rc=0 tl=20
    [ "$st" = timeout ] && tl=2   # only the timeout state needs a short limit (G6S-R3-3); every other cell uses 20 s so host load cannot cause a spurious timeout
    rm -f "$WORK/cell_leak"
    case "$st" in
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        ok)     CMXDVV_PDFTOTEXT_TIMEOUT="$tl" timeout 40 "$gate" --root "$root" --quiet </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$? ;;
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        absent) PATH="$SHIM" CMXDVV_PDFTOTEXT_TIMEOUT="$tl" timeout 40 "$gate" --root "$root" --quiet </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$? ;;
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        *)      PATH="$WORK/sh_$st:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT="$tl" timeout 40 "$gate" --root "$root" --quiet </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$? ;;
    esac
    scratch_after
    echo "$rc"
}

# cell_check <gate> <row>: 0 when the gate's behaviour on that cell equals the table row AND the rules; reason in $WORK/cell_why
cell_check() {
    local gate="$1" row="$2" cell st h p n order fd fu ex tok mc mn rc s dir mline
    IFS=$'\t' read -r cell st h p n order fd fu ex tok mc mn <<<"$row"
    dir="$WORK/cells/$cell"
    [ -d "$dir" ] || { mkdir -p "$dir"; build_cell "$dir" "$h" "$p" "$n" "$order"; }
    rules_of "$st" "$h" "$p" "$n" "$order"
    rc="$(cell_run "$gate" "$st" "$dir")"
    [ ! -s "$WORK/cell_leak" ] || { echo "the gate left scratch in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    [ "$rc" = "$ex" ] || { echo "exit $rc, table says $ex" > "$WORK/cell_why"; return 1; }
    mline="^$tok CM-EXPORTED-DOC-VISUALLY-VALIDATED"
    [ "$tok" = BLIND ] && mline="^BLIND CM-EXPORTED-DOC-VISUALLY-VALIDATED UNVERIFIED "   # the machine line names its subclass (G6S-R1-3, R6b)
    grep -q "$mline" "$WORK/cell_out.txt" || { echo "machine verdict line does not match '$mline'" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — $n exported pair(s) discovered" "$WORK/cell_out.txt" || { echo "census does not say $n pair(s)" > "$WORK/cell_why"; return 1; }
    case "$tok" in
        FAIL) grep -Fq -- "$fd defect(s) across $n exported pair(s)" "$WORK/cell_out.txt" || { echo "verdict line lacks '$fd defect(s) across $n exported pair(s)'" > "$WORK/cell_why"; return 1; } ;;
        PASS) grep -Fq -- "$n exported pair(s) opened" "$WORK/cell_out.txt" || { echo "PASS line lacks '$n exported pair(s) opened'" > "$WORK/cell_why"; return 1; }
              grep -Fq -- "PDF-CHECKED=$R_k (" "$WORK/cell_out.txt" || { echo "PASS line lacks 'PDF-CHECKED=$R_k ('" > "$WORK/cell_why"; return 1; } ;;
    esac
    if [ "$fu" = 1 ]; then
        case "$tok" in
            FAIL) s="first unmeasured PDF: $dir/$R_first)" ;;
            BLIND) s="(first: $dir/$R_first)" ;;
        esac
        grep -Fq -- "$s" "$WORK/cell_out.txt" || { echo "output lacks '$s' (the FIRST PDF in walk order)" > "$WORK/cell_why"; return 1; }
    fi
    local IFS_SAVE="$IFS"; IFS='|'
    for s in $mc; do [ "$s" = "-" ] && continue; grep -Fq -- "$s" "$WORK/cell_out.txt" || { IFS="$IFS_SAVE"; echo "output lacks '$s'" > "$WORK/cell_why"; return 1; }; done
    for s in $mn; do [ "$s" = "-" ] && continue; if grep -Fq -- "$s" "$WORK/cell_out.txt"; then IFS="$IFS_SAVE"; echo "output carries forbidden '$s'" > "$WORK/cell_why"; return 1; fi; done
    IFS="$IFS_SAVE"
    return 0
}

matrix_rows() { grep -v '^#' "$MATRIX" | grep -v '^$'; }
# the same rows, round-robin over the extractor states (so a mutant that only a few states can see is met after a handful of cells, not
# after hundreds), and one row per distinct (pairs, defects, unmeasured) fact triple for the decide() check (the verdict is a function of it)
matrix_rows_rr() { matrix_rows | awk -F'\t' '{ if (!($2 in n)) order[++k] = $2; n[$2]++; r[$2, n[$2]] = $0; if (n[$2] > m) m = n[$2] } END { for (i = 1; i <= m; i++) for (j = 1; j <= k; j++) if ((order[j], i) in r) print r[order[j], i] }'; }
matrix_facts() { matrix_rows | awk -F'\t' '!seen[$5 FS $7 FS $8]++'; }

# ══ THE CLASS x POSITION DIMENSION (G6S-R2-1). Class inventory, closed: the eight per-pair FAIL classes the gate records
# (the gate source's header lists them; each has one builder and one expected line below). Every class is planted in slot 1, 2
# and 3 of a three-pair tree with clean neighbours (24 cells), two members of one class in slots 1 and 3 (8 cells), and every
# ordered pair of two different classes in slots 1 and 3 (56 cells). Per cell: exit 1, the machine line, the census, the defect
# count, and the EXACT ORDERED list of `FAIL: <slot>/<file> <CLASS>` lines (so a lost, extra, repeated or reordered line, and a
# class that hides a later one, are all seen), plus the `not rendered from <rel>` text of the H1 classes. Extractor `ok` only. ══
POS_CLASSES="HA PA PU HD NH HU PD PE"
pos_spec() { # <class> -> "<ext> <CLASS-TOKEN>"
    case "$1" in HA) echo "html H1-ABSENT" ;; PA) echo "pdf H1-ABSENT" ;; PU) echo "pdf PDF-UNREADABLE" ;; HD) echo "html DEGENERATE" ;;
        NH) echo "md NO-H1" ;; HU) echo "html UNVERIFIED" ;; PD) echo "pdf DEGENERATE" ;; PE) echo "pdf PDF-EMPTY" ;; esac
}
mkpdf_small() { # a valid hand-written PDF below the 1024-byte floor, carrying <text>
    local f="$1" txt="$2" content="BT /F1 12 Tf 10 50 Td ($2) Tj ET"
    { printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
      printf '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 100]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n'
      printf '4 0 obj<</Length %s>>stream\n%s\nendstream endobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\n' "${#content}" "$content"
      printf 'trailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n'; } > "$f"
}
pos_slot() { # <dir> <slot-number> <class|K>
    local sl="$1/s$2" cls="$3"
    mkdir -p "$sl"
    if [ "$cls" = K ]; then
        printf '# Beta Note\n\nbody\n' > "$sl/beta.md"; write_html "$sl/beta.html" 'Beta Note' b; mkpdf "$sl/beta.pdf" 'Beta Note'; return
    fi
    printf '# Alpha Report\n\nA tracked document.\n' > "$sl/doc.md"; write_html "$sl/doc.html" 'Alpha Report' x; mkpdf "$sl/doc.pdf" 'Alpha Report'
    case "$cls" in
        HA) write_html "$sl/doc.html" 'Wrong Heading' x ;;
        PA) mkpdf "$sl/doc.pdf" 'Some Other Document' ;;
        PU) head -c 3000 /dev/zero | tr '\0' 'p' > "$sl/doc.pdf" ;;
        HD) printf '<html><body><h1>Alpha Report</h1></body></html>\n' > "$sl/doc.html" ;;
        NH) printf 'no heading here\n' > "$sl/doc.md" ;;
        HU) chmod 000 "$sl/doc.html" ;;
        PD) mkpdf_small "$sl/doc.pdf" 'Alpha Report' ;;
        PE) mkpdf "$sl/doc.pdf" '' ;;
    esac
}
# pos_check <gate> <id> <c1> <c2> <c3>: 0 when the gate's behaviour equals the expectation derived from the class inventory
pos_check() {
    local gate="$1" id="$2" dir="$WORK/pos/$2" i c spec ext tok want_seq="" got_seq extra="" nd=0 rc
    shift 2
    if [ ! -d "$dir" ]; then i=0; for c in "$@"; do i=$((i + 1)); pos_slot "$dir" "$i" "$c"; done; fi
    i=0
    for c in "$@"; do
        i=$((i + 1)); [ "$c" = K ] && continue
        spec="$(pos_spec "$c")"; ext="${spec% *}"; tok="${spec#* }"; nd=$((nd + 1))
        want_seq="${want_seq}s$i/doc.$ext $tok"$'\n'
        case "$c" in HA|PA) extra="${extra}not rendered from s$i/doc.md"$'\n' ;; esac
    done
    rc="$(cell_run "$gate" ok "$dir")"
    [ ! -s "$WORK/cell_leak" ] || { echo "the gate left scratch in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    [ "$rc" = 1 ] || { echo "exit $rc, expected 1" > "$WORK/cell_why"; return 1; }
    grep -q '^FAIL CM-EXPORTED-DOC-VISUALLY-VALIDATED' "$WORK/cell_out.txt" || { echo "no machine FAIL line" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — 3 exported pair(s) discovered" "$WORK/cell_out.txt" || { echo "census does not say 3 pair(s)" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "$nd defect(s) across 3 exported pair(s)" "$WORK/cell_out.txt" || { echo "verdict line lacks '$nd defect(s) across 3 exported pair(s)'" > "$WORK/cell_why"; return 1; }
    got_seq="$(grep '^FAIL: ' "$WORK/cell_out.txt" | sed -E 's#^FAIL: [^ ]*/([A-Za-z0-9]+/[^ /]+) ([A-Z0-9-]+).*#\1 \2#')"$'\n'
    [ "$got_seq" = "$want_seq" ] || { printf 'FAIL lines (ordered) were [%s], expected [%s]' "$(echo $got_seq)" "$(echo $want_seq)" > "$WORK/cell_why"; return 1; }
    while IFS= read -r c; do [ -n "$c" ] || continue
        grep -Fq -- "$c" "$WORK/cell_out.txt" || { echo "output lacks '$c' (the attribution text of the defective pair)" > "$WORK/cell_why"; return 1; }; done <<<"$extra"
    grep -q 'DISCLOSURE' "$WORK/cell_out.txt" && { echo "a DISCLOSURE appeared with a working extractor" > "$WORK/cell_why"; return 1; }
    return 0
}
# the 88 cells, as "<id> <c1> <c2> <c3>" lines
pos_rows() {
    local c d p
    for c in $POS_CLASSES; do for p in 1 2 3; do
        case "$p" in 1) echo "pos.$c.s1 $c K K" ;; 2) echo "pos.$c.s2 K $c K" ;; 3) echo "pos.$c.s3 K K $c" ;; esac; done; done
    for c in $POS_CLASSES; do echo "pos2.$c.s1s3 $c K $c"; done
    for c in $POS_CLASSES; do for d in $POS_CLASSES; do [ "$c" = "$d" ] || echo "posx.$c.$d $c K $d"; done; done
}
pos_usable() { # <row>: 0 unless the row needs the HU class and this host cannot make an unreadable file (running as root)
    case " $1 " in *" HU "*) [ "$POS_HU_OK" = 1 ] ;; *) return 0 ;; esac
}
POS_HU_OK=1
if [ "$have_pdftotext" -eq 1 ]; then
    mkdir -p "$WORK/hu_probe"; : > "$WORK/hu_probe/f"; chmod 000 "$WORK/hu_probe/f"; [ -r "$WORK/hu_probe/f" ] && POS_HU_OK=0
fi
# ORD (G6S-R2-4, PO7): twelve sibling directories created in a scrambled order, so neither the creation order nor a file system's raw
# directory order equals the C order on any volume; the FAIL lines must come in C order, and so must the first unmeasured PDF.
ORD_NAMES="d05 d02 d11 d09 d01 d07 d12 d10 d03 d08 d04 d06"
ord_build() { # <dir>
    local n; for n in $ORD_NAMES; do
        mkdir -p "$1/$n"; printf '# Alpha Report\n\nbody\n' > "$1/$n/doc.md"; write_html "$1/$n/doc.html" 'Alpha Report' x; mkpdf "$1/$n/doc.pdf" 'Alpha Report'
        case "$n" in d02|d06|d11) write_html "$1/$n/doc.html" 'Wrong Heading' x ;; esac
    done
}
ord_check() { # <gate> -> 0 when the three FAIL lines are in C order and (state absent, when available) the first unmeasured PDF is d01
    local gate="$1" dir="$WORK/ord" rc got
    [ -d "$dir" ] || ord_build "$dir"
    rc="$(cell_run "$gate" ok "$dir")"
    [ ! -s "$WORK/cell_leak" ] || { echo "the gate left scratch in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    [ "$rc" = 1 ] || { echo "exit $rc, expected 1" > "$WORK/cell_why"; return 1; }
    got="$(grep '^FAIL: ' "$WORK/cell_out.txt" | sed -E 's#^FAIL: [^ ]*/([A-Za-z0-9]+)/[^ /]+ ([A-Z0-9-]+).*#\1 \2#' | tr '\n' ',')"
    [ "$got" = "d02 H1-ABSENT,d06 H1-ABSENT,d11 H1-ABSENT," ] || { echo "FAIL lines were [$got], expected the three H1-ABSENT lines in C order d02,d06,d11" > "$WORK/cell_why"; return 1; }
    if state_available absent >/dev/null; then
        rc="$(cell_run "$gate" absent "$dir")"
        [ ! -s "$WORK/cell_leak" ] || { echo "the gate left scratch in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
        [ "$rc" = 1 ] && grep -Fq -- "first unmeasured PDF: $dir/d01/doc.pdf)" "$WORK/cell_out.txt" || { echo "absent state: exit $rc, the first unmeasured PDF is not d01/doc.pdf" > "$WORK/cell_why"; return 1; }
    fi
    return 0
}


# ══ THE WALK, ROOT-LINK, NEWLINE AND TERM CELLS (G6S-R3-1, -2, -4, -7, -8). The walk is ONE generated tree of ~50 pairs: the 14 defect
# classes in order, in reverse and rotated by five (so every class sits early, late and in the middle), clean companions (a late-H1 HTML,
# a symlinked HTML twin) between the blocks, directory names with a space, upper case and 80 characters, a case-tie pair (90_Bx before
# 90_ax in C order, the other way under `sort -f`), two Markdown files without a twin, and ONE extractor stand-in that DRAINS stdin and
# answers 127 for one class. Expected output is derived from the class table by the rules below, never typed per cell. ══
WALK_ALL="HA PA PU HD NH HU PD PE SU HDX PDX PX PZ R127"
walk_spec() { # <class> -> "<ext> <TOKEN>[|<ext> <TOKEN>...]" in the order the gate records them for one pair
    case "$1" in
        HA) echo "html H1-ABSENT" ;; PA) echo "pdf H1-ABSENT" ;; PU) echo "pdf PDF-UNREADABLE" ;; HD) echo "html DEGENERATE" ;;
        NH) echo "md NO-H1" ;; HU) echo "html UNVERIFIED" ;; PD) echo "pdf DEGENERATE" ;; PE) echo "pdf PDF-EMPTY" ;;
        SU) echo "md UNVERIFIED" ;; HDX) echo "html DEGENERATE|html H1-ABSENT" ;; PDX) echo "pdf DEGENERATE|pdf H1-ABSENT" ;;
        PX) echo "pdf PDF-UNREADABLE" ;; PZ) echo "pdf DEGENERATE|pdf PDF-UNREADABLE" ;; R127) echo "pdf PDF-UNREADABLE" ;;
        *) echo "" ;;
    esac
}
walk_avail() { local c; for c in $WALK_ALL; do case "$c" in HU|SU|PX) [ "$POS_HU_OK" = 1 ] || continue ;; esac; printf '%s ' "$c"; done; }
walk_kinds() { # one kind per line in walk order: block 1, K HL, block 2 (reversed), SYC K, block 3 (rotated by 5), HL K
    local -a a=($(walk_avail)) r=() b3=()
    local i n=${#a[@]}
    for ((i = n - 1; i >= 0; i--)); do r+=("${a[i]}"); done
    for ((i = 0; i < n; i++)); do b3+=("${a[(i + 5) % n]}"); done
    printf '%s\n' "${a[@]}" K HL "${r[@]}" SYC K "${b3[@]}" HL K
}
walk_pair() { # <slot-dir> <kind>
    local sl="$1" k="$2"
    mkdir -p "$sl"
    printf '# Alpha Report\n\nA tracked document.\n' > "$sl/doc.md"; write_html "$sl/doc.html" 'Alpha Report' x; mkpdf "$sl/doc.pdf" 'Alpha Report'
    case "$k" in
        HA)  write_html "$sl/doc.html" 'Wrong Heading' x ;;
        PA)  mkpdf "$sl/doc.pdf" 'Some Other Document' ;;
        PU)  head -c 3000 /dev/zero | tr '\0' 'p' > "$sl/doc.pdf" ;;
        HD)  printf '<html><body><h1>Alpha Report</h1></body></html>\n' > "$sl/doc.html" ;;
        NH)  printf 'no heading here\n' > "$sl/doc.md" ;;
        HU)  chmod 000 "$sl/doc.html" ;;
        PD)  mkpdf_small "$sl/doc.pdf" 'Alpha Report' ;;
        PE)  mkpdf "$sl/doc.pdf" '' ;;
        SU)  chmod 000 "$sl/doc.md" ;;
        HDX) printf '<html><body><h1>Wrong Heading</h1></body></html>\n' > "$sl/doc.html" ;;
        PDX) mkpdf_small "$sl/doc.pdf" 'Some Other Document' ;;
        PX)  chmod 000 "$sl/doc.pdf" ;;
        PZ)  : > "$sl/doc.pdf" ;;
        HL)  { printf '<html><body><p>'; head -c 6000 /dev/zero | tr '\0' 'q'; printf '</p><h1>Alpha Report</h1></body></html>\n'; } > "$sl/doc.html" ;;
        SYC) rm -f -- "$sl/doc.html"; ln -s "$WORK/walk_targets/real.html" "$sl/doc.html" ;;
        K)   printf '# Beta Note\n\nbody\n' > "$sl/doc.md"; write_html "$sl/doc.html" 'Beta Note' b; mkpdf "$sl/doc.pdf" 'Beta Note' ;;
    esac
}
walk_plan() { # <dir>: fills WALK_NAMES ("<kind>|<dirname>"), WALK_EXP ("<dirname>|<file>|<TOKEN>"), WALK_ATTR, WALK_PAIRS, WALK_MD, WALK_FIRSTPDF
    local i=0 k name sfx spec ent x tk
    local -a ents
    WALK_NAMES=(); WALK_EXP=(); WALK_ATTR=(); WALK_PAIRS=0; WALK_MD=0; WALK_FIRSTPDF=""
    while IFS= read -r k; do
        i=$((i + 1))
        case $((i % 4)) in 0) sfx="" ;; 1) sfx=" sp ace" ;; 2) sfx="_UPPER" ;; 3) sfx="_$(printf 'L%.0s' $(seq 1 80))" ;; esac
        name="$(printf '%02d' "$i")_cls-$k$sfx"
        WALK_NAMES+=("$k|$name"); WALK_PAIRS=$((WALK_PAIRS + 1))
        spec="$(walk_spec "$k")"
        if [ -n "$spec" ]; then
            IFS='|' read -ra ents <<<"$spec"
            for ent in "${ents[@]}"; do
                x="${ent%% *}"; tk="${ent#* }"
                WALK_EXP+=("$name|doc.$x|$tk")
                case "$tk" in H1-ABSENT) WALK_ATTR+=("not rendered from $name/doc.md") ;; esac
            done
        fi
        [ -n "$WALK_FIRSTPDF" ] || case "$k" in NH|SU) ;; *) WALK_FIRSTPDF="$name" ;; esac
    done < <(walk_kinds)
    WALK_NAMES+=("HA|90_Bx" "PA|90_ax"); WALK_PAIRS=$((WALK_PAIRS + 2))
    WALK_EXP+=("90_Bx|doc.html|H1-ABSENT" "90_ax|doc.pdf|H1-ABSENT")
    WALK_ATTR+=("not rendered from 90_Bx/doc.md" "not rendered from 90_ax/doc.md")
    WALK_MD=$((WALK_PAIRS + 2))
}
walk_build() { # <dir>
    local dir="$1" e k name
    mkdir -p "$WORK/walk_targets"; write_html "$WORK/walk_targets/real.html" 'Alpha Report' r
    for e in "${WALK_NAMES[@]}"; do k="${e%%|*}"; name="${e#*|}"; walk_pair "$dir/$name" "$k"; done
    mkdir -p "$dir/00_lone" "$dir/91_lone"; printf '# Lone Note\n' > "$dir/00_lone/note.md"; printf '# Lone Note\n' > "$dir/91_lone/note.md"
}
if [ "$have_pdftotext" -eq 1 ]; then
    mkdir -p "$WORK/sh_walk"
    printf '#!/bin/sh\ncat >/dev/null\ncase "$*" in *cls-R127*) exit 127 ;; esac\nexec "%s" "$@"\n' "$REAL_PDFTOTEXT" > "$WORK/sh_walk/pdftotext"; chmod +x "$WORK/sh_walk/pdftotext"
fi
walk_check() { # <gate> <ok|absent> [walk|ax|axr]: 0 when the gate's whole output on the tree equals the expectation derived from the class table
    local gate="$1" st="$2" tree="${3:-walk}" rc=0 e nm file tok i n m pre shimd="$WORK/sh_walk"
    local dir="$WORK/$tree"
    local -a exp=() live=() final=()
    [ "$tree" = walk ] || shimd="$WORK/sh_ax"
    "${tree}_plan" "$dir"; [ -d "$dir" ] || "${tree}_build" "$dir"
    for e in "${WALK_EXP[@]}"; do
        IFS='|' read -r nm file tok <<<"$e"
        if [ "$st" = absent ]; then case "$file" in *.pdf) [ "$tok" = DEGENERATE ] || [ "$tok" = UNVERIFIED ] || continue ;; esac; fi
        exp+=("$e")
    done
    n=${#exp[@]}
    rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    if [ "$st" = absent ]; then PATH="$SHIM" timeout 120 "$gate" --root "$dir" </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    else PATH="$shimd:$PATH" timeout 120 "$gate" --root "$dir" </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?; fi
    scratch_after
    [ "$rc" = 1 ] || { echo "$tree($st): exit $rc, expected 1" > "$WORK/cell_why"; return 1; }
    [ ! -s "$WORK/cell_leak" ] || { echo "walk($st): the gate left scratch in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    mapfile -t live < <(grep '^   FAIL: ' "$WORK/cell_out.txt")
    [ "${#live[@]}" -eq "$n" ] || { echo "walk($st): ${#live[@]} live FAIL lines, expected $n" > "$WORK/cell_why"; return 1; }
    for ((i = 0; i < n; i++)); do
        IFS='|' read -r nm file tok <<<"${exp[i]}"
        pre="   FAIL: $dir/$nm/$file $tok "
        case "${live[i]}" in "$pre"*) ;; *) echo "walk($st): live FAIL line $((i + 1)) is [${live[i]:0:160}], expected it to start [${pre:0:160}]" > "$WORK/cell_why"; return 1 ;; esac
    done
    m=$n; [ "$m" -le 20 ] || m=20
    mapfile -t final < <(grep '^FAIL: ' "$WORK/cell_out.txt")
    [ "${#final[@]}" -eq "$m" ] || { echo "walk($st): the final FAIL block has ${#final[@]} lines, expected $m (the first 20 of $n)" > "$WORK/cell_why"; return 1; }
    for ((i = 0; i < m; i++)); do
        IFS='|' read -r nm file tok <<<"${exp[i]}"
        pre="FAIL: $dir/$nm/$file $tok "
        case "${final[i]}" in "$pre"*) ;; *) echo "walk($st): final FAIL line $((i + 1)) is [${final[i]:0:160}], expected it to start [${pre:0:160}]" > "$WORK/cell_why"; return 1 ;; esac
    done
    if [ "$n" -gt 20 ]; then grep -Fxq -- "   ... and $((n - 20)) more" "$WORK/cell_out.txt" || { echo "walk($st): no exact '... and $((n - 20)) more' line" > "$WORK/cell_why"; return 1; }
    else grep -q -- '\.\.\. and [0-9]* more' "$WORK/cell_out.txt" && { echo "walk($st): a '... and K more' line with only $n defects" > "$WORK/cell_why"; return 1; }; fi
    grep -Fq -- "$n defect(s) across $WALK_PAIRS exported pair(s)" "$WORK/cell_out.txt" || { echo "walk($st): the verdict line lacks '$n defect(s) across $WALK_PAIRS exported pair(s)'" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — $WALK_PAIRS exported pair(s) discovered of $WALK_MD Markdown file(s)" "$WORK/cell_out.txt" || { echo "walk($st): the census does not say $WALK_PAIRS pairs of $WALK_MD Markdown files" > "$WORK/cell_why"; return 1; }
    if [ "$st" = absent ]; then
        grep -Fq -- "first unmeasured PDF: $dir/$WALK_FIRSTPDF/doc.pdf)" "$WORK/cell_out.txt" || { echo "walk($st): the DISCLOSURE does not name $WALK_FIRSTPDF/doc.pdf as the first unmeasured PDF" > "$WORK/cell_why"; return 1; }
    else
        grep -q 'DISCLOSURE' "$WORK/cell_out.txt" && { echo "walk($st): a DISCLOSURE appeared with a working extractor" > "$WORK/cell_why"; return 1; }
        for e in "${WALK_ATTR[@]}"; do grep -Fq -- "$e" "$WORK/cell_out.txt" || { echo "walk($st): output lacks '$e'" > "$WORK/cell_why"; return 1; }; done
    fi
    return 0
}
# a symlinked --root must be walked (G6S-R3-4): a defective pair under it is a FAIL (1), never a SKIP (3) with 0 files
rootlink_check() { # <gate>
    local gate="$1" rc=0 base="$WORK/rl"
    if [ ! -d "$base" ]; then mkdir -p "$base/real/docs"; printf '# Alpha Report\n\nbody\n' > "$base/real/docs/doc.md"; write_html "$base/real/docs/doc.html" 'Wrong Heading' x; ln -s real "$base/link"; fi
    rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    timeout 60 "$gate" --root "$base/link" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?
    scratch_after
    [ "$rc" = 1 ] || { echo "symlinked --root: exit $rc, expected 1 (a defective pair under it), not a SKIP with 0 files" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — 1 exported pair(s) discovered of 1 Markdown file(s)" "$WORK/cell_out.txt" || { echo "symlinked --root: the census does not say 1 pair of 1 file" > "$WORK/cell_why"; return 1; }
    [ ! -s "$WORK/cell_leak" ] || { echo "symlinked --root: scratch left: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    return 0
}
# a newline in a directory name must not split a path (G6S-R3-8): the pair under it is measured and counted
nl_check() { # <gate>
    local gate="$1" rc=0 base="$WORK/nl" d
    d="$base/a"$'\n'"b"
    if [ ! -d "$base" ]; then
        mkdir -p "$d" "$base/z"
        printf '# Alpha Report\n\nbody\n' > "$d/doc.md"; write_html "$d/doc.html" 'Wrong Heading' x
        printf '# Alpha Report\n\nbody\n' > "$base/z/doc.md"; write_html "$base/z/doc.html" 'Alpha Report' x
    fi
    rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    timeout 60 "$gate" --root "$base" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?
    scratch_after
    [ "$rc" = 1 ] || { echo "newline in a directory name: exit $rc, expected 1" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — 2 exported pair(s) discovered of 2 Markdown file(s)" "$WORK/cell_out.txt" || { echo "newline in a directory name: the census does not say 2 pairs of 2 files (a pair was split or dropped)" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "1 defect(s) across 2 exported pair(s)" "$WORK/cell_out.txt" || { echo "newline in a directory name: the verdict line lacks '1 defect(s) across 2 exported pair(s)'" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "H1-ABSENT" "$WORK/cell_out.txt" || { echo "newline in a directory name: the defective pair under it was not reported" > "$WORK/cell_why"; return 1; }
    [ ! -s "$WORK/cell_leak" ] || { echo "newline in a directory name: scratch left: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    return 0
}
# a TERM at ANY instant must leave no scratch (G6S-R3-7): a mkdir stand-in sleeps right after the real mkdir, the TERM lands in that window
REAL_MKDIR="$(command -v mkdir 2>/dev/null || true)"
term_check() { # <gate>
    local gate="$1" t="$WORK/termcell" tmp="$WORK/termtmp" gp i seen=0 left e
    if [ ! -d "$t" ]; then
        mkdir -p "$t/shim" "$t/tree/d" "$tmp"
        printf '#!/bin/sh\n%s "$@"; rc=$?\nsleep 3\nexit $rc\n' "$REAL_MKDIR" > "$t/shim/mkdir"; chmod +x "$t/shim/mkdir"
        printf '# Alpha Report\n\nbody\n' > "$t/tree/d/doc.md"; write_html "$t/tree/d/doc.html" 'Alpha Report' x
    fi
    for e in "$tmp"/* "$tmp"/.[!.]*; do [ -e "$e" ] && rm -rf -- "${e:?}"; done
    PATH="$t/shim:$PATH" TMPDIR="$tmp" "$gate" --root "$t/tree" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 &
    gp=$!
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        [ -n "$(ls -A "$tmp" 2>/dev/null)" ] && { seen=1; break; }; sleep 0.2
    done
    kill -TERM "$gp" 2>/dev/null; wait "$gp" 2>/dev/null
    [ "$seen" -eq 1 ] || { echo "TERM cell: the gate never created its scratch directory in 5 s" > "$WORK/cell_why"; return 1; }
    left="$(ls -A "$tmp" 2>/dev/null)"
    if [ -n "$left" ]; then
        for e in "$tmp"/* "$tmp"/.[!.]*; do [ -e "$e" ] && rm -rf -- "${e:?}"; done
        echo "TERM cell: a TERM during the scratch creation left '$left' behind (the trap was not set first)" > "$WORK/cell_why"; return 1
    fi
    return 0
}
# ── ROUND-5 AXES (G6S-R4-1 ... R4-14): the WALK class table gains AXES, not single cells ───────────────────────────────────────────
# axis S (source): ok NH SU | axis H (HTML twin): ok HA HD HDX HU, a dangling link HL, symlinks SYG (to a good twin) SYT (to a tiny one) SYW (to
# a wrong one) SYD (to a directory) SYS (to /dev/stdin), near-miss H1 twins NMF NMM NML NMP NMS (first / middle / last word changed, prefix, suffix)
# and NMX (a LONGER twin that merely contains the H1: since round 6 a defect, whole-line equality) | axis P (PDF twin): the same kinds plus none, PE PU PD PDX PZ PX R127 | the
# COMBINATIONS of defects inside one pair | the caller's stdin (closed, an open pipe, a finite file) | an extractor that leaves a writer behind.
# The expectation for every pair is DERIVED by ax_derive from its (S,H,P) triple, never written per cell.
AX_H1='Release Notes For Version Two'
ax_kinds() { # prints one "S H P" triple per line, in the forward order (the reversed tree prints them backwards)
    local S H P
    echo "ok ok ok"
    for S in NH SU; do for H in HD HDX HU; do for P in PD PA PE PU; do echo "$S $H $P"; done; done; done
    for H in HA HD HDX HU; do for P in PA PU PD PE PDX PZ; do echo "ok $H $P"; done; done
    echo "ok ok PX"; echo "ok ok R127"; echo "ok HDX PX"
    for H in NMF NMM NML NMP NMS NMX; do echo "ok $H ok"; echo "ok ok $H"; done
    for H in HL SYG SYT SYW SYD SYS; do echo "ok $H ok"; done
    for P in none PL SYG SYT SYW SYD SYS; do echo "ok ok $P"; done
}
ax_usable() { # <S> <H> <P>: 1 unless the triple needs a file this host cannot make unreadable (running as root)
    [ "$POS_HU_OK" = 1 ] && return 0
    [ "$1" = SU ] || [ "$2" = HU ] || [ "$3" = PX ] && return 1
    return 0
}
ax_derive() { # <S> <H> <P> -> "<ext> <TOKEN>" lines in the order the gate records them for one pair
    local S="$1" H="$2" P="$3"
    case "$H" in HD|HDX|SYT) echo "html DEGENERATE" ;; esac
    case "$S" in NH) echo "md NO-H1"; return ;; SU) echo "md UNVERIFIED"; return ;; esac
    case "$H" in HU|HL|SYD|SYS) echo "html UNVERIFIED" ;; HA|HDX|SYW|NMF|NMM|NML|NMP|NMS|NMX) echo "html H1-ABSENT" ;; esac
    case "$P" in
        none) ;;
        PL|SYD|SYS) echo "pdf UNVERIFIED" ;;
        PD) echo "pdf DEGENERATE" ;; SYT) echo "pdf DEGENERATE" ;; PDX) echo "pdf DEGENERATE"; echo "pdf H1-ABSENT" ;;
        PZ) echo "pdf DEGENERATE"; echo "pdf PDF-UNREADABLE" ;;
        PA|SYW|NMF|NMM|NML|NMP|NMS|NMX) echo "pdf H1-ABSENT" ;;
        PE) echo "pdf PDF-EMPTY" ;; PU|PX|R127) echo "pdf PDF-UNREADABLE" ;;
    esac
}
ax_reaches_pdf() { # <S> <P>: 0 when the pair reaches the extractor arm with a regular PDF twin (the first such pair is the first unmeasured PDF)
    [ "$1" = ok ] || return 1
    case "$2" in none|PL|SYD|SYS) return 1 ;; esac
    return 0
}
ax_text_of() { case "$1" in NMF) echo 'Delivery Notes For Version Two' ;; NMM) echo 'Release Notes To Version Two' ;; NML) echo 'Release Notes For Version One' ;;
    NMP) echo 'Release Notes For Version' ;; NMS) echo 'Notes For Version Two' ;; NMX) echo 'Annual Release Notes For Version Two Final' ;; esac; }
ax_plan() { # <dir>: fills WALK_NAMES ("S H P|dirname"), WALK_EXP, WALK_ATTR, WALK_PAIRS, WALK_MD, WALK_FIRSTPDF (the same names walk_check reads)
    local i=0 S H P name ent x tk line
    local -a triples=()
    WALK_NAMES=(); WALK_EXP=(); WALK_ATTR=(); WALK_PAIRS=0; WALK_MD=0; WALK_FIRSTPDF=""
    while IFS= read -r line; do
        # shellcheck disable=SC2086
        set -- $line; ax_usable "$1" "$2" "$3" && triples+=("$line")
    done < <(ax_kinds)
    if [ "${AX_REV:-0}" = 1 ]; then local -a r=(); for ((i = ${#triples[@]} - 1; i >= 0; i--)); do r+=("${triples[i]}"); done; triples=("${r[@]}"); fi
    i=0
    for line in "${triples[@]}"; do
        # shellcheck disable=SC2086
        set -- $line; S="$1"; H="$2"; P="$3"
        i=$((i + 1)); name="$(printf '%03d' "$i")_S-${S}_H-${H}_P-${P}"
        WALK_NAMES+=("$line|$name"); WALK_PAIRS=$((WALK_PAIRS + 1))
        while IFS= read -r ent; do
            [ -n "$ent" ] || continue
            x="${ent%% *}"; tk="${ent#* }"
            WALK_EXP+=("$name|doc.$x|$tk")
            [ "$tk" != H1-ABSENT ] || WALK_ATTR+=("not rendered from $name/doc.md")
        done < <(ax_derive "$S" "$H" "$P")
        [ -n "$WALK_FIRSTPDF" ] || { ax_reaches_pdf "$S" "$P" && WALK_FIRSTPDF="$name"; }
    done
    WALK_MD=$WALK_PAIRS
}
ax_targets() {
    local t="$WORK/ax_targets"; [ -d "$t" ] && return 0
    mkdir -p "$t/dir"
    write_html "$t/good.html" "$AX_H1" g; write_html "$t/wrong.html" 'Wrong Heading' w
    printf '<html><body><h1>%s</h1></body></html>\n' "$AX_H1" > "$t/tiny.html"
    mkpdf "$t/good.pdf" "$AX_H1"; mkpdf "$t/wrong.pdf" 'Some Other Document'; mkpdf_small "$t/tiny.pdf" "$AX_H1"
}
ax_pair() { # <slot-dir> <S> <H> <P>
    local sl="$1" S="$2" H="$3" P="$4" t="$WORK/ax_targets" txt
    mkdir -p "$sl"
    printf '# %s\n\nbody\n' "$AX_H1" > "$sl/doc.md"; write_html "$sl/doc.html" "$AX_H1" x; mkpdf "$sl/doc.pdf" "$AX_H1"
    case "$H" in
        HA) write_html "$sl/doc.html" 'Wrong Heading' x ;;
        HD) printf '<html><body><h1>%s</h1></body></html>\n' "$AX_H1" > "$sl/doc.html" ;;
        HDX) printf '<html><body><h1>Wrong Heading</h1></body></html>\n' > "$sl/doc.html" ;;
        HU) chmod 000 "$sl/doc.html" ;;
        HL) rm -f -- "$sl/doc.html"; ln -s "$WORK/ax_missing/none.html" "$sl/doc.html" ;;
        SYG) rm -f -- "$sl/doc.html"; ln -s "$t/good.html" "$sl/doc.html" ;;
        SYT) rm -f -- "$sl/doc.html"; ln -s "$t/tiny.html" "$sl/doc.html" ;;
        SYW) rm -f -- "$sl/doc.html"; ln -s "$t/wrong.html" "$sl/doc.html" ;;
        SYD) rm -f -- "$sl/doc.html"; ln -s "$t/dir" "$sl/doc.html" ;;
        SYS) rm -f -- "$sl/doc.html"; ln -s /dev/stdin "$sl/doc.html" ;;
        NM?) txt="$(ax_text_of "$H")"; write_html "$sl/doc.html" "$txt" x ;;
    esac
    case "$P" in
        none) rm -f -- "$sl/doc.pdf" ;;
        PA) mkpdf "$sl/doc.pdf" 'Some Other Document' ;;
        PU) head -c 3000 /dev/zero | tr '\0' 'p' > "$sl/doc.pdf" ;;
        PD) mkpdf_small "$sl/doc.pdf" "$AX_H1" ;;
        PE) mkpdf "$sl/doc.pdf" '' ;;
        PDX) mkpdf_small "$sl/doc.pdf" 'Some Other Document' ;;
        PZ) : > "$sl/doc.pdf" ;;
        PX) chmod 000 "$sl/doc.pdf" ;;
        PL) rm -f -- "$sl/doc.pdf"; ln -s "$WORK/ax_missing/none.pdf" "$sl/doc.pdf" ;;
        SYG) rm -f -- "$sl/doc.pdf"; ln -s "$t/good.pdf" "$sl/doc.pdf" ;;
        SYT) rm -f -- "$sl/doc.pdf"; ln -s "$t/tiny.pdf" "$sl/doc.pdf" ;;
        SYW) rm -f -- "$sl/doc.pdf"; ln -s "$t/wrong.pdf" "$sl/doc.pdf" ;;
        SYD) rm -f -- "$sl/doc.pdf"; ln -s "$t/dir" "$sl/doc.pdf" ;;
        SYS) rm -f -- "$sl/doc.pdf"; ln -s /dev/stdin "$sl/doc.pdf" ;;
        NM?) txt="$(ax_text_of "$P")"; mkpdf "$sl/doc.pdf" "$txt" ;;
    esac
    case "$S" in NH) printf 'no heading here\n' > "$sl/doc.md" ;; SU) chmod 000 "$sl/doc.md" ;; esac
}
ax_build() { # <dir>
    local dir="$1" e t name S H P
    ax_targets
    for e in "${WALK_NAMES[@]}"; do t="${e%%|*}"; name="${e#*|}"; read -r S H P <<<"$t"; ax_pair "$dir/$name" "$S" "$H" "$P"; done
}
axr_plan() { AX_REV=1; ax_plan "$@"; AX_REV=0; }
axr_build() { AX_REV=1; ax_plan "$1"; ax_build "$1"; AX_REV=0; }
if [ "$have_pdftotext" -eq 1 ]; then
    mkdir -p "$WORK/sh_ax"
    printf '#!/bin/sh\ncat >/dev/null\ncase "$*" in *_P-R127*) exit 127 ;; esac\nexec "%s" "$@"\n' "$REAL_PDFTOTEXT" > "$WORK/sh_ax/pdftotext"; chmod +x "$WORK/sh_ax/pdftotext"
fi
ax_all_check() { # <gate>: the axis cells on this gate; sets AX_WHY and returns 1 on the first deviation
    local g="$1"
    AX_WHY=""
    walk_check "$g" ok ax || { AX_WHY="axis combos/symlink/near-miss ($(cat "$WORK/cell_why"))"; return 1; }
    walk_check "$g" ok axr || { AX_WHY="axis reversed ($(cat "$WORK/cell_why"))"; return 1; }
    if state_available absent >/dev/null; then walk_check "$g" absent ax || { AX_WHY="axis combos (extractor absent) ($(cat "$WORK/cell_why"))"; return 1; }; fi
    local f
    for f in stdin_check symdir_check frt_check left_check mkt_check umask_check uniq_check termpre_check help_check nlline_check mb_check; do
        "$f" "$g" || { AX_WHY="axis ${f%_check} ($(cat "$WORK/cell_why"))"; return 1; }
    done
    return 0
}
# caller stdin: closed, an open pipe with unread lines, a finite file. The gate must neither BLIND nor consume a caller line; an HTML twin
# that is a symlink to /dev/stdin is a non-regular defect in EVERY state (G6S-R4-1, R4-2).
stdin_check() { # <gate>
    local gate="$1" d="$WORK/axs" fifo st t rc rest i out="$WORK/axs/out.txt"
    if [ ! -d "$d" ]; then
        mkdir -p "$d/ta/docs" "$d/tb/docs"
        printf '# Alpha Report\n\nbody\n' > "$d/ta/docs/doc.md"; write_html "$d/ta/docs/doc.html" 'Alpha Report' x; mkpdf "$d/ta/docs/doc.pdf" 'Alpha Report'
        printf '# Alpha Report\n\nbody\n' > "$d/tb/docs/doc.md"; ln -s /dev/stdin "$d/tb/docs/doc.html"
        mkfifo "$d/fifo"
        for i in 1 2 3 4 5; do printf 'caller line %s %s\n' "$i" "$(head -c 300 /dev/zero | tr '\0' 'c')"; done > "$d/lines.txt"
    fi
    [ "$have_pdftotext" -eq 1 ] || return 0
    fifo="$d/fifo"
    for st in closed pipe file; do
        for t in ta tb; do
            rc=0; rest=""
            rm -f "$WORK/cell_leak"
            case "$st" in
                # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                closed) PATH="$WORK/sh_walk:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=6 timeout 60 "$gate" --root "$d/$t" >"$out" 2>&1 <&- || rc=$? ;;
                pipe) exec 7<>"$fifo"; cat "$d/lines.txt" >&7
                      # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                      PATH="$WORK/sh_walk:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=6 timeout 60 "$gate" --root "$d/$t" >"$out" 2>&1 <&7 || rc=$?
                      # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                      timeout 1 cat <&7 >"$d/rest.txt"; exec 7>&-; rest="$(cat "$d/rest.txt")" ;;
                # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                file) { PATH="$WORK/sh_walk:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=6 timeout 60 "$gate" --root "$d/$t" >"$out" 2>&1 || rc=$?; cat >"$d/rest.txt"; } <"$d/lines.txt"; rest="$(cat "$d/rest.txt")" ;;
            esac
            scratch_after
            if [ "$t" = ta ]; then
                [ "$rc" = 0 ] || { echo "stdin ($st): a clean pair exited $rc, expected 0 (the gate was BLIND or hung on a caller's stdin)" > "$WORK/cell_why"; return 1; }
            else
                [ "$rc" = 1 ] && grep -q 'doc.html UNVERIFIED' "$out" && ! grep -Eq 'doc.html (H1-ABSENT|DEGENERATE)' "$out" \
                    || { echo "stdin ($st): an HTML twin that is a link to /dev/stdin exited $rc / was not reported as UNVERIFIED alone: $(grep -m2 'FAIL' "$out" | cut -c1-120 | tr '\n' ' ')" > "$WORK/cell_why"; return 1; }
            fi
            if [ "$st" != closed ]; then
                [ "$(printf '%s\n' "$rest" | grep -c '^caller line')" = 5 ] || { echo "stdin ($st): the gate consumed the caller's stdin (only $(printf '%s\n' "$rest" | grep -c '^caller line') of 5 lines left)" > "$WORK/cell_why"; return 1; }
            fi
        done
    done
    return 0
}
# a symlinked directory and a symlinked .md INSIDE the root are neither descended nor counted (G6S-R4-6: find -H, not -L)
symdir_check() { # <gate>
    local gate="$1" d="$WORK/symdir" rc=0
    if [ ! -d "$d" ]; then
        mkdir -p "$d/root/a" "$d/outside/b" "$d/root/c"
        printf '# Alpha Report\n\nbody\n' > "$d/root/a/doc.md"; write_html "$d/root/a/doc.html" 'Alpha Report' x
        printf '# Alpha Report\n\nbody\n' > "$d/outside/b/doc.md"; write_html "$d/outside/b/doc.html" 'Wrong Heading' x
        ln -s ../outside "$d/root/linkdir"
        printf '# Alpha Report\n\nbody\n' > "$d/outside/src.md"; ln -s ../../outside/src.md "$d/root/c/ln.md"; write_html "$d/root/c/ln.html" 'Wrong Heading' x
    fi
    rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    timeout 60 "$gate" --root "$d/root" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?
    scratch_after
    [ "$rc" = 0 ] || { echo "symlinked directory/.md inside the root: exit $rc, expected 0 (they are not followed)" > "$WORK/cell_why"; return 1; }
    grep -Fq -- "census — 1 exported pair(s) discovered of 1 Markdown file(s)" "$WORK/cell_out.txt" || { echo "symlinked directory/.md inside the root: the census does not say 1 pair of 1 file" > "$WORK/cell_why"; return 1; }
    return 0
}
# a --root that sits UNDER a fenced directory name is still measured; the fence applies below the root (G6S-R4-11)
frt_check() { # <gate>
    local gate="$1" d="$WORK/frt" r rc
    if [ ! -d "$d" ]; then
        for r in .fc_worktrees/x submodules/y; do
            mkdir -p "$d/$r/docs" "$d/$r/node_modules/n"
            printf '# Alpha Report\n\nbody\n' > "$d/$r/docs/doc.md"; write_html "$d/$r/docs/doc.html" 'Wrong Heading' x
            printf '# Alpha Report\n' > "$d/$r/node_modules/n/f.md"; write_html "$d/$r/node_modules/n/f.html" 'Wrong Heading' x
        done
    fi
    for r in .fc_worktrees/x submodules/y; do
        rc=0; rm -f "$WORK/cell_leak"
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        timeout 60 "$gate" --root "$d/$r" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?
        scratch_after
        [ "$rc" = 1 ] || { echo "--root under $r: exit $rc, expected 1 (a defective pair, not a SKIP with a false reason)" > "$WORK/cell_why"; return 1; }
        grep -Fq -- "census — 1 exported pair(s) discovered of 1 Markdown file(s)" "$WORK/cell_out.txt" || { echo "--root under $r: the census does not say 1 pair of 1 file (the nested fence must still apply)" > "$WORK/cell_why"; return 1; }
    done
    return 0
}
# an extractor that LEAVES A WRITER BEHIND must not contaminate the next pair's output (G6S-R4-3), and no per-extraction file may survive
left_check() { # <gate>
    local gate="$1" d="$WORK/left" rc t out="$WORK/cell_out.txt"
    [ "$have_pdftotext" -eq 1 ] || return 0
    if [ ! -d "$d" ]; then
        mkdir -p "$d/b1/a" "$d/b1/b" "$d/b2/a" "$d/b2/b" "$d/sh1" "$d/sh2" "$d/sh3" "$d/sh3/t"
        for t in b1 b2; do
            printf '# Alpha Report\n\nbody\n' > "$d/$t/a/doc.md"; write_html "$d/$t/a/doc.html" 'Alpha Report' x; mkpdf "$d/$t/a/doc.pdf" 'Alpha Report'
            printf '# Beta Note Title\n\nbody\n' > "$d/$t/b/doc.md"; write_html "$d/$t/b/doc.html" 'Beta Note Title' x; mkpdf "$d/$t/b/doc.pdf" 'Beta Note Title'
        done
        # b1: A's extraction leaves a writer that fires 1 s later; B's extraction is slow and then prints something short
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        printf '#!/bin/sh\nc="%s/sh1/count"; n=$(cat "$c" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$c"\ncase $n in 1) printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n" ;; 2) printf "<block>\\n<line>\\n<word>Alpha Report</word>\\n</line>\\n</block>\\n"; ( sleep 1; printf "<block>\\n<line>\\n<word>Beta Note Title</word>\\n</line>\\n</block>\\n" ) & ;; *) sleep 3; printf "<block>\\n<line>\\n<word>W</word>\\n</line>\\n</block>\\n" ;; esac\nexit 0\n' "$d" > "$d/sh1/pdftotext"
        # b2: A's extraction ignores TERM and leaves a session-detached writer that fires after the limit; B is slow
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        printf '#!/bin/sh\nc="%s/sh2/count"; n=$(cat "$c" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$c"\ncase $n in 1) printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n" ;; 2) trap "" TERM; setsid sh -c '"'"'sleep 7; printf "<block>\\n<line>\\n<word>xx Beta Note Title</word>\\n</line>\\n</block>\\n"'"'"' & while :; do sleep 1; done ;; *) sleep 3; printf "<block>\\n<line>\\n<word>W</word>\\n</line>\\n</block>\\n" ;; esac\nexit 0\n' "$d" > "$d/sh2/pdftotext"
        # growth: the number of entries in the gate's scratch directory must be the same at every extraction
        printf '#!/bin/sh\nc="%s/sh3/count"; n=$(cat "$c" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "$c"\ncase $n in 1) printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n" ;; *) o=$(readlink /proc/$$/fd/1 2>/dev/null); [ -f "$o" ] && ls -A "$(dirname "$o")" | wc -l >> "%s/sh3/counts"; printf "<block>\\n<line>\\n<word>Alpha Report</word>\\n</line>\\n</block>\\n" ;; esac\nexit 0\n' "$d" "$d" > "$d/sh3/pdftotext"
        chmod +x "$d/sh1/pdftotext" "$d/sh2/pdftotext" "$d/sh3/pdftotext"
        mkdir -p "$d/b3/a" "$d/b3/b" "$d/b3/c"
        for t in a b c; do printf '# Alpha Report\n\nbody\n' > "$d/b3/$t/doc.md"; write_html "$d/b3/$t/doc.html" 'Alpha Report' x; mkpdf "$d/b3/$t/doc.pdf" 'Alpha Report'; done
    fi
    rm -f "$d/sh1/count" "$d/sh2/count" "$d/sh3/count" "$d/sh3/counts"
    rc=0; rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    PATH="$d/sh1:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=10 timeout 60 "$gate" --root "$d/b1" </dev/null >"$out" 2>&1 || rc=$?; scratch_after
    { [ "$rc" = 1 ] && grep -Fq -- "b/doc.pdf H1-ABSENT" "$out" && ! grep -Fq -- "a/doc.pdf" "$out"; } || { echo "leftover writer (b1): exit $rc; pair B's H1-ABSENT must be reported alone (the writer left by pair A must not reach pair B's output)" > "$WORK/cell_why"; return 1; }
    if command -v setsid >/dev/null 2>&1; then
        rc=0; rm -f "$WORK/cell_leak"
        # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
        PATH="$d/sh2:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=4 timeout 90 "$gate" --root "$d/b2" </dev/null >"$out" 2>&1 || rc=$?; scratch_after
        { [ "$rc" = 1 ] && grep -Fq -- "a/doc.pdf PDF-UNREADABLE" "$out" && grep -Fq -- "b/doc.pdf H1-ABSENT" "$out" && grep -Fq -- "2 defect(s)" "$out"; } || { echo "leftover writer (b2, a TERM-ignoring session-detached grandchild): exit $rc; expected A's PDF-UNREADABLE and B's H1-ABSENT (2 defects)" > "$WORK/cell_why"; return 1; }
    fi
    rc=0; rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    PATH="$d/sh3:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=10 timeout 60 "$gate" --root "$d/b3" --quiet </dev/null >"$out" 2>&1 || rc=$?; scratch_after
    [ -s "$d/sh3/counts" ] || { echo "growth: the extractor never saw a regular output file in a scratch directory (the per-extraction file is gone or is not a file)" > "$WORK/cell_why"; return 1; }
    [ "$(sort -u "$d/sh3/counts" | wc -l)" = 1 ] || { echo "growth: the scratch directory holds a different number of entries at successive extractions ($(tr '\n' ' ' < "$d/sh3/counts")), so a per-extraction file survives" > "$WORK/cell_why"; return 1; }
    [ ! -s "$WORK/cell_leak" ] || { echo "growth: scratch left in TMPDIR: $(cat "$WORK/cell_leak")" > "$WORK/cell_why"; return 1; }
    return 0
}
# the extractor-output file cannot be made: the PDF twin is unmeasured, which is BLIND, never a pass (G6S-R4-3)
mkt_check() { # <gate>
    local gate="$1" d="$WORK/mkt" rc=0 real
    [ "$have_pdftotext" -eq 1 ] || return 0
    real="$(command -v mktemp 2>/dev/null || true)"; [ -n "$real" ] || return 0
    if [ ! -d "$d" ]; then
        mkdir -p "$d/shim" "$d/tree/a"
        printf '#!/bin/sh\ncase "$*" in *extract.*) exit 1 ;; esac\nexec "%s" "$@"\n' "$real" > "$d/shim/mktemp"; chmod +x "$d/shim/mktemp"
        printf '# Alpha Report\n\nbody\n' > "$d/tree/a/doc.md"; write_html "$d/tree/a/doc.html" 'Alpha Report' x; mkpdf "$d/tree/a/doc.pdf" 'Alpha Report'
    fi
    rm -f "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    PATH="$d/shim:$PATH" timeout 60 "$gate" --root "$d/tree" </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?; scratch_after
    { [ "$rc" = 2 ] && grep -q 'no scratch file' "$WORK/cell_out.txt"; } || { echo "no extractor-output file: exit $rc, expected 2 BLIND naming the scratch file" > "$WORK/cell_why"; return 1; }
    return 0
}
# the scratch directory is private (0700) and its files 0600 whatever the caller's umask (G6S-R4-9: RA3); two runs sharing one TMPDIR do not collide (RA9)
umask_check() { # <gate>
    local gate="$1" d="$WORK/umk" rc=0 o m
    [ "$have_pdftotext" -eq 1 ] || return 0
    if [ ! -d "$d" ]; then
        mkdir -p "$d/sh" "$d/tree/a"
        printf '#!/bin/sh\no=$(readlink /proc/$$/fd/1 2>/dev/null); if [ -f "$o" ]; then echo "$(stat -c %%a "$(dirname "$o")") $(stat -c %%a "$o")" >> "%s/modes"; fi\ncat >/dev/null\nexec "%s" "$@"\n' "$d" "$REAL_PDFTOTEXT" > "$d/sh/pdftotext"; chmod +x "$d/sh/pdftotext"
        printf '# Alpha Report\n\nbody\n' > "$d/tree/a/doc.md"; write_html "$d/tree/a/doc.html" 'Alpha Report' x; mkpdf "$d/tree/a/doc.pdf" 'Alpha Report'
    fi
    rm -f "$d/modes" "$WORK/cell_leak"
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    ( umask 022; PATH="$d/sh:$PATH" timeout 60 "$gate" --root "$d/tree" </dev/null >"$WORK/cell_out.txt" 2>&1 ) || rc=$?; scratch_after
    [ "$rc" = 0 ] || { echo "umask 022 run: exit $rc, expected 0" > "$WORK/cell_why"; return 1; }
    [ -s "$d/modes" ] || { echo "umask 022 run: the extractor never saw an output file to measure" > "$WORK/cell_why"; return 1; }
    while read -r m o; do
        { [ "$m" = 700 ] && [ "$o" = 600 ]; } || { echo "umask 022 run: scratch directory mode $m / output file mode $o, expected 700 / 600" > "$WORK/cell_why"; return 1; }
    done < "$d/modes"
    return 0
}
uniq_check() { # <gate>
    local gate="$1" d="$WORK/uniq" r1=0 r2=0 p1 p2 tmp="$WORK/uniq/tmp"
    [ "$have_pdftotext" -eq 1 ] || return 0
    if [ ! -d "$d" ]; then
        mkdir -p "$d/sh" "$d/tree/a" "$tmp"
        printf '#!/bin/sh\nsleep 2\ncat >/dev/null\nexec "%s" "$@"\n' "$REAL_PDFTOTEXT" > "$d/sh/pdftotext"; chmod +x "$d/sh/pdftotext"
        printf '# Alpha Report\n\nbody\n' > "$d/tree/a/doc.md"; write_html "$d/tree/a/doc.html" 'Alpha Report' x; mkpdf "$d/tree/a/doc.pdf" 'Alpha Report'
    fi
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    ( PATH="$d/sh:$PATH" TMPDIR="$tmp" timeout 60 "$gate" --root "$d/tree" --quiet </dev/null >"$d/o1.txt" 2>&1 ) & p1=$!
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    ( PATH="$d/sh:$PATH" TMPDIR="$tmp" timeout 60 "$gate" --root "$d/tree" --quiet </dev/null >"$d/o2.txt" 2>&1 ) & p2=$!
    wait "$p1" || r1=$?; wait "$p2" || r2=$?
    [ -z "$(ls -A "$tmp" 2>/dev/null)" ] || { rm -rf -- "${tmp:?}"/* ; echo "two concurrent runs left scratch behind" > "$WORK/cell_why"; return 1; }
    { [ "$r1" = 0 ] && [ "$r2" = 0 ]; } || { echo "two concurrent runs sharing one TMPDIR: exits $r1 and $r2, expected 0 and 0 (the scratch name is not unique per run)" > "$WORK/cell_why"; return 1; }
    return 0
}
# a TERM that lands BEFORE the scratch directory exists must still leave nothing once it is made (G6S-R4-8)
termpre_check() { # <gate>
    local gate="$1" t="$WORK/termpre" tmp="$WORK/termpre/tmp" gp i seen=0 left e
    if [ ! -d "$t" ]; then
        mkdir -p "$t/shim" "$t/tree/d" "$tmp"
        printf '#!/bin/sh\n: > "%s/started"\nsleep 3\n%s "$@"; rc=$?\n: > "%s/done"\nexit $rc\n' "$t" "$REAL_MKDIR" "$t" > "$t/shim/mkdir"; chmod +x "$t/shim/mkdir"
        printf '# Alpha Report\n\nbody\n' > "$t/tree/d/doc.md"; write_html "$t/tree/d/doc.html" 'Alpha Report' x
    fi
    rm -f "$t/started" "$t/done"
    for e in "$tmp"/* "$tmp"/.[!.]*; do [ -e "$e" ] && rm -rf -- "${e:?}"; done
    PATH="$t/shim:$PATH" TMPDIR="$tmp" "$gate" --root "$t/tree" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 &
    gp=$!
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    for i in $(seq 1 50); do [ -e "$t/started" ] && { seen=1; break; }; sleep 0.1; done
    kill -TERM "$gp" 2>/dev/null; wait "$gp" 2>/dev/null
    [ "$seen" -eq 1 ] || { echo "TERM-before cell: the gate never started creating its scratch directory" > "$WORK/cell_why"; return 1; }
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    for i in $(seq 1 60); do [ -e "$t/done" ] && break; sleep 0.1; done
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    sleep 0.3
    left="$(ls -A "$tmp" 2>/dev/null)"
    if [ -n "$left" ]; then for e in "$tmp"/* "$tmp"/.[!.]*; do [ -e "$e" ] && rm -rf -- "${e:?}"; done; echo "TERM-before cell: a TERM during the scratch creation left '$left' behind" > "$WORK/cell_why"; return 1; fi
    return 0
}
help_check() { # <gate>: --help prints the header block (it printed nothing before G6S-R4)
    local out
    out="$("$1" --help 2>&1 </dev/null)"
    printf '%s\n' "$out" | head -3 | grep -q 'CM-EXPORTED-DOC-VISUALLY-VALIDATED' || { echo "--help does not start with the gate's header (got: $(printf '%s' "$out" | head -2 | tr '\n' ' ' | cut -c1-100))" > "$WORK/cell_why"; return 1; }
    return 0
}
# a path with a newline in it prints as ONE FAIL line carrying the two characters \n (G6S-R4-12)
nlline_check() { # <gate>
    local gate="$1" rc=0
    nl_check "$gate" || return 1
    rm -f "$WORK/cell_leak"; "$gate" --root "$WORK/nl" --no-pdf </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?; scratch_after
    [ "$(grep -c '^   FAIL: ' "$WORK/cell_out.txt")" = 1 ] && grep -Fq -- 'a\nb/doc.html H1-ABSENT' "$WORK/cell_out.txt" || { echo "a newline in a path is not shown as one FAIL line with the characters \\n" > "$WORK/cell_why"; return 1; }
    return 0
}
# mkpdf3 <file> <text1> <text2> <text3>: a hand-written one-page PDF with THREE blocks, all in the same type size, far apart (pdftotext reads three
# blocks). Every other readable PDF of this test has one text operator, so a matcher that only changes with several blocks was unreachable (G6V2-D-1, RV5).
mkpdf3() {
    local f="$1" content
    content="BT /F1 24 Tf 10 350 Td ($2) Tj ET BT /F1 24 Tf 10 200 Td ($3) Tj ET BT /F1 24 Tf 10 50 Td ($4) Tj ET"
    { printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
      printf '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 400]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n'
      printf '4 0 obj<</Length %s>>stream\n%s\nendstream endobj\n' "${#content}" "$content"
      printf '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\n'
      printf '%%'; head -c 1300 /dev/zero | tr '\0' 'x'; printf '\n'
      printf 'trailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n'; } > "$f"
}
# mb_check <gate>: a PDF whose first largest-type block is NOT the H1 (blocks: Intro, Other Title, Alpha Report, one size) must FAIL: the identity is the
# first remaining largest-type block, never any largest-type block (RV5, the round-3 regression)
mb_check() { # <gate>
    local gate="$1" rc=0 r="$WORK/mb"
    if [ ! -d "$r" ]; then make_pair "$r" 'Alpha Report' 'Alpha Report'; mkpdf3 "$r/docs/doc.pdf" 'Intro' 'Other Title' 'Alpha Report'; fi
    "$gate" --root "$r" --quiet </dev/null >"$WORK/cell_out.txt" 2>&1 || rc=$?; scratch_after
    [ "$rc" = 1 ] && grep -q 'PDF' "$WORK/cell_out.txt" || { echo "a PDF whose first largest-type block is another title exited ${rc}, expected 1 (FAIL)" > "$WORK/cell_why"; return 1; }
    return 0
}
xcell_kill() { # sets XC_KILLER to the first walk / root-link / newline / TERM cell the gate at $MUTPATH deviates on; empty when none
    XC_KILLER=""; XC_RAN=0   # XC_RAN=1 only when the cells below were actually run (G6S-R5-5: "no cell ran" is not "no cell killed it")
    [ "${CMXDVV_NO_POS_CELLS:-0}" = 1 ] && return 0
    [ "$have_pdftotext" -eq 1 ] || return 0
    XC_RAN=1
    walk_check "$MUTPATH" ok || { XC_KILLER="cell walk ($(cat "$WORK/cell_why"))"; return 0; }
    if state_available absent >/dev/null; then walk_check "$MUTPATH" absent || { XC_KILLER="cell walk-absent ($(cat "$WORK/cell_why"))"; return 0; }; fi
    rootlink_check "$MUTPATH" || { XC_KILLER="cell rootlink ($(cat "$WORK/cell_why"))"; return 0; }
    nl_check "$MUTPATH" || { XC_KILLER="cell newline ($(cat "$WORK/cell_why"))"; return 0; }
    term_check "$MUTPATH" || { XC_KILLER="cell term ($(cat "$WORK/cell_why"))"; return 0; }
    ax_all_check "$MUTPATH" || { XC_KILLER="cell $AX_WHY"; return 0; }
    return 0
}

# ── T1 time-limit value (G6S-R1-2, R3): 0 would switch the limit off, 007 is ambiguous, abc / 1.5 are not integers ──
t1_bad=0
for v in 0 007 abc 1.5 -3; do
    rc=0; CMXDVV_PDFTOTEXT_TIMEOUT="$v" "$GATE_SRC" --root "$WORK/g1" --quiet </dev/null >"$WORK/out_t1.txt" 2>&1 || rc=$?
    { [ "$rc" = 2 ] && grep -q "^BLIND CM-EXPORTED-DOC-VISUALLY-VALIDATED USAGE" "$WORK/out_t1.txt"; } || { t1_bad=1; echo "    CMXDVV_PDFTOTEXT_TIMEOUT=$v gave exit $rc, expected 2 BLIND USAGE"; }
done
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
rc=0; CMXDVV_PDFTOTEXT_TIMEOUT=5 "$GATE_SRC" --root "$WORK/g1" --quiet </dev/null >"$WORK/out_t1.txt" 2>&1 || rc=$?
[ "$t1_bad" -eq 0 ] && [ "$rc" = 0 ] && ok "T1 time-limit value: 0, 007, abc, 1.5 and -3 are refused as BLIND USAGE; 5 is accepted" || bad "T1 time-limit value validation (rc for 5: $rc)"

# ── DV --decide argument validation (G6S-R1-3, R20) ──
dv_bad=0
for args in "1 x 0" "1 -1 0" "a b c" "1 1" "1" "" "1.5 0 0"; do
    rc=0; "$GATE_SRC" --decide $args </dev/null >"$WORK/out_dv.txt" 2>&1 || rc=$?
    { [ "$rc" = 2 ] && grep -q "^BLIND CM-EXPORTED-DOC-VISUALLY-VALIDATED USAGE" "$WORK/out_dv.txt" && ! grep -Eq '^[0-3] [A-Z]+$' "$WORK/out_dv.txt"; } || { dv_bad=1; echo "    --decide $args gave exit $rc, expected 2 BLIND USAGE and no verdict"; }
done
rc=0; got="$("$GATE_SRC" --decide 1 0 0 2>&1)" || rc=$?
[ "$dv_bad" -eq 0 ] && [ "$rc" = 0 ] && [ "$got" = "0 PASS" ] && ok "DV --decide: non-integer, negative, missing and empty arguments are BLIND USAGE; '1 0 0' answers '0 PASS'" || bad "DV --decide validation (good call gave '$got' rc $rc)"

# ── NP --no-pdf (G6S-R1-3, R19 / R19b) ──
R_NP="$WORK/np"; make_pair "$R_NP" 'Alpha Report' 'Alpha Report'; mkpdf "$R_NP/docs/doc.pdf" 'Some Other Document'
rc=0; "$GATE_SRC" --root "$R_NP" --quiet --no-pdf </dev/null >"$WORK/out_np.txt" 2>&1 || rc=$?
[ "$rc" = 0 ] && ok "NP --no-pdf: a tree with a defective PDF twin passes when PDFs are declared out of scope" || bad "NP --no-pdf exited ${rc}, expected 0"
grep -q "PDF-CHECKED=0 (PDF arm out of scope by --no-pdf)" "$WORK/out_np.txt" && grep -q "PDF twins NOT in scope" "$WORK/out_np.txt" \
    && ok "NP --no-pdf says so on its scope line and its PASS note (PDF-CHECKED=0)" || bad "NP --no-pdf did not disclose the scope gap"
if [ "$have_pdftotext" -eq 1 ]; then
    rc="$(run_on "$R_NP")"; [ "$rc" = 1 ] && ok "NP base: the same tree without --no-pdf FAILs (so --no-pdf is what changed the verdict)" || bad "NP base exited ${rc}, expected 1"
else skp "NP base skipped-with-reason: pdftotext is not installed (§11.4.3)"; fi

# ── Z a 0-byte HTML twin is DEGENERATE, never silently undiscovered (G6S-R1-3, R5b) ──
R_Z="$WORK/zero"; mkdir -p "$R_Z/docs"; printf '# Alpha Report\n\nbody\n' > "$R_Z/docs/doc.md"; : > "$R_Z/docs/doc.html"
rc="$(run_gate "$R_Z")"
[ "$rc" = 1 ] && grep -q "DEGENERATE (0 bytes" "$WORK/out.txt" && ok "Z a 0-byte HTML twin => exit 1 DEGENERATE (0 bytes)" || bad "Z a 0-byte twin exited ${rc}, expected 1 DEGENERATE"

# ── FN scope fence (G6S-R1-3, R5): a defective pair under every fenced tree must NOT be measured ──
R_FN="$WORK/fence"; make_pair "$R_FN" 'Alpha Report' 'Alpha Report'
for fd in .git/x docs/qa/ev submodules/vendor node_modules/n third_party/t .codegraph/c .fc_worktrees/w; do
    mkdir -p "$R_FN/$fd"; printf '# Alpha Report\n' > "$R_FN/$fd/f.md"; write_html "$R_FN/$fd/f.html" 'Wrong Heading' x
done
rc="$(run_gate "$R_FN")"
[ "$rc" = 0 ] && grep -q "census — 1 exported pair(s) discovered" "$WORK/out.txt" && ok "FN the 7 fenced trees (.git, docs/qa, submodules, node_modules, third_party, .codegraph, .fc_worktrees) are not measured" \
    || bad "FN a fenced tree was measured: exit ${rc}, expected 0 with exactly 1 pair"

# ── ND the control needle (G6S-R1-3, R9): an instrument whose grep says yes to everything must be BLIND, never PASS ──
mkdir -p "$WORK/sh_grepyes"; printf '#!/bin/sh\ncat >/dev/null\nexit 0\n' > "$WORK/sh_grepyes/grep"; chmod +x "$WORK/sh_grepyes/grep"
nd_run() { local gate="$1" rc=0; PATH="$WORK/sh_grepyes:$PATH" "$gate" --root "$WORK/g1" --quiet --no-pdf </dev/null >"$WORK/out_nd.txt" 2>&1 || rc=$?; echo "$rc"; }
rc="$(nd_run "$GATE_SRC")"
[ "$rc" = 2 ] && grep -q "^BLIND CM-EXPORTED-DOC-VISUALLY-VALIDATED BLIND " "$WORK/out_nd.txt" && grep -q "control needle FAILED" "$WORK/out_nd.txt" \
    && ok "ND a blind extractor (grep answers yes to everything) => exit 2 BLIND, control needle FAILED, never PASS" || bad "ND blind extractor exited ${rc}, expected 2 BLIND (control needle)"

# ── LO file order is locale independent (G6S-R1-5): docs/ before docs2/ in every locale, the C order ──
R_LO="$WORK/locale"
for d in docs docs2; do mkdir -p "$R_LO/$d"; printf '# Alpha Report\n' > "$R_LO/$d/f.md"; write_html "$R_LO/$d/f.html" 'Wrong Heading' x; done
lo_order() { # <gate> -> 0 when docs/f.html is reported before docs2/f.html under the host's UTF-8 locale
    local gate="$1" a b
    LC_ALL="$LO_LOCALE" "$gate" --root "$R_LO" </dev/null >"$WORK/out_lo.txt" 2>&1
    a="$(grep -n 'docs/f.html H1-ABSENT' "$WORK/out_lo.txt" | head -1 | cut -d: -f1)"; b="$(grep -n 'docs2/f.html H1-ABSENT' "$WORK/out_lo.txt" | head -1 | cut -d: -f1)"
    [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]
}
LO_LOCALE="$(locale -a 2>/dev/null | grep -i -m1 -E '^en_US\.utf-?8$' || true)"
if [ -n "$LO_LOCALE" ]; then
    if (export LC_ALL="$LO_LOCALE"; [ "$(printf 'docs2/x\ndocs/x\n' | sort | head -1)" = "docs2/x" ]); then
        lo_order "$GATE_SRC" && ok "LO the gate reports docs/ before docs2/ under $LO_LOCALE (a locale whose own sort puts docs2/ first)" || bad "LO the gate's file order follows the locale ($LO_LOCALE)"
    else skp "LO skipped-with-reason: $LO_LOCALE does not sort docs2/ before docs/ on this host, so the pin cannot be distinguished here (§11.4.3)"; LO_LOCALE=""; fi
else skp "LO skipped-with-reason: no en_US UTF-8 locale is installed on this host (§11.4.3)"; fi

# ── C7 an extractor that IGNORES TERM is still bounded by the kill-after (G6S-R1-2, R15 / R23): status 137 is reported as timed out ──
mkdir -p "$WORK/sh_ignterm"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
printf '#!/bin/sh\nn=$(cat "%s/sh_ignterm/count" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/sh_ignterm/count"\nif [ "$n" -le 1 ]; then printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n"; exit 0; fi\ntrap "" TERM\ni=0; while [ $i -lt 15 ]; do sleep 1; i=$((i+1)); done\n' "$WORK" "$WORK" > "$WORK/sh_ignterm/pdftotext"; chmod +x "$WORK/sh_ignterm/pdftotext"
R_C7="$WORK/c7"; build_cell "$R_C7" clean valid 1 -
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
c7_run() { local gate="$1" rc=0 t0=$SECONDS; rm -f "$WORK/sh_ignterm/count"; PATH="$WORK/sh_ignterm:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=2 timeout 40 "$gate" --root "$R_C7" --quiet </dev/null >"$WORK/out_c7.txt" 2>&1 || rc=$?; C7_SECS=$((SECONDS - t0)); C7_RC=$rc; }
c7_run "$GATE_SRC"; rc="$C7_RC"
if [ "$rc" = 1 ] && grep -q "PDF-UNREADABLE" "$WORK/out_c7.txt" && grep -q "timed out" "$WORK/out_c7.txt" && [ "$C7_SECS" -le 11 ]; then
    ok "C7 a TERM-ignoring extractor is killed after the kill-after and reported 'timed out' (${C7_SECS}s <= 11s; without the kill-after it would run 15s)"
else bad "C7 a TERM-ignoring extractor: exit ${rc}, ${C7_SECS}s, expected exit 1 PDF-UNREADABLE 'timed out' within 11s"; fi

# ── C8 a TERM-ignoring GRANDCHILD that outlives the limit (G6S-R2-2, tightened G6S-R3-5) ──
# MEASURED (review G6S-R3): with the extractor's output read through a pipe, a 15 s TERM-ignoring grandchild held the gate 15.4 s
# standalone (6.8 s inside a 6 s outer limit). The gate now writes the extractor output to a FILE, so nothing it waits on stays open:
# it returns at the limit plus the kill-after (2 + 2 s here) while the 25 s grandchild lives on. The case requires exit 1
# PDF-UNREADABLE 'timed out' AND a return within 12 s, so the pipe form (25 s) is killed (mutant PIPE1).
mkdir -p "$WORK/sh_gchild"
printf '#!/bin/sh\nn=$(cat "%s/sh_gchild/count" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/sh_gchild/count"\nif [ "$n" -le 1 ]; then printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n"; exit 0; fi\ntrap "" TERM\nsleep 25\n' "$WORK" "$WORK" > "$WORK/sh_gchild/pdftotext"; chmod +x "$WORK/sh_gchild/pdftotext"
c8_check() { # <gate>: 0 when the gate still reports 'timed out' and returns within 12 s; sets C8_SECS, C8_RC
    local gate="$1" rc=0 t0
    rm -f "$WORK/sh_gchild/count" "$WORK/cell_leak"; t0=$SECONDS
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    PATH="$WORK/sh_gchild:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=2 timeout 60 "$gate" --root "$R_C7" --quiet </dev/null >"$WORK/out_c8.txt" 2>&1 || rc=$?
    C8_SECS=$((SECONDS - t0)); C8_RC=$rc; scratch_after
    [ "$rc" = 1 ] && grep -q "PDF-UNREADABLE" "$WORK/out_c8.txt" && grep -q "timed out" "$WORK/out_c8.txt" && [ "$C8_SECS" -le 12 ]
}
if [ "$have_pdftotext" -eq 1 ]; then
    if c8_check "$GATE_SRC"; then
        ok "C8 a TERM-ignoring grandchild (25 s) outliving the limit: exit 1 PDF-UNREADABLE 'timed out', and the gate returned in ${C8_SECS}s <= 12s (output goes to a file, no pipe is held)"
    else bad "C8 grandchild case: exit ${C8_RC}, ${C8_SECS}s, expected exit 1 PDF-UNREADABLE 'timed out' within 12s"; fi
else skp "C8 skipped-with-reason: pdftotext is not installed (§11.4.3)"; fi

# ── N2 no timeout(1) binary: one notice per arm, the PDF arm still runs, the HTML arm is BLIND (G6S-R1-2, R4; round 6) ──
if [ "$have_pdftotext" -eq 1 ]; then
    SHIM_NT="$WORK/shim_notimeout"; mkdir -p "$SHIM_NT"
    for d in /usr/local/bin /bin /usr/bin; do
        [ -d "$d" ] || continue
        for f in "$d"/*; do b="${f##*/}"; [ "$b" = timeout ] && continue; [ -e "$SHIM_NT/$b" ] || ln -s "$f" "$SHIM_NT/$b" 2>/dev/null || true; done
    done
    R_N2="$WORK/n2"; make_pair "$R_N2" 'Alpha Report' 'Alpha Report'; mkpdf "$R_N2/docs/doc.pdf" 'Alpha Report'
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    if [ -z "$(PATH="$SHIM_NT" command -v timeout 2>/dev/null)" ]; then
        rc=0; PATH="$SHIM_NT" "$GATE_SRC" --root "$R_N2" --quiet </dev/null >"$WORK/out_n2.txt" 2>&1 || rc=$?
        [ "$rc" = 2 ] && grep -c "HTML arm CANNOT run" "$WORK/out_n2.txt" | grep -qx 1 && grep -c "PDF extractor runs without a time limit" "$WORK/out_n2.txt" | grep -qx 1 && ok "N2 no timeout(1): the PDF arm says so and still opens the PDF, the HTML arm is BLIND (exit 2), one notice per arm" || bad "N2 no timeout(1): exit ${rc}, expected 2 with the PDF notice once and 'HTML arm CANNOT run' once"
    else skp "N2 skipped-with-reason: timeout(1) could not be hidden on this host (§11.4.3)"; fi
    rc="$(run_on "$R_N2")"; { [ "$rc" = 0 ] && ! grep -q "no timeout(1) binary" "$WORK/out_run.txt"; } && ok "N2 base: with timeout(1) present there is no such notice" || bad "N2 base printed the notice with timeout present (exit ${rc})"
else skp "N2 skipped-with-reason: pdftotext is not installed (§11.4.3)"; fi

# (1) the table is COMPLETE: exactly the cross product of the vocabularies, none missing, none twice
V_LAYOUTS="1.- 2.first 2.last 3.mid 3.midr 3.first 3.last"
want_ids="$( { for st in $V_STATES; do echo "$st.-.-.0.-"; for h in $V_HTML; do for p in $V_PDF; do for lo in $V_LAYOUTS; do echo "$st.$h.$p.${lo}"; done; done; done; done; } | LC_ALL=C sort)"
have_ids="$(matrix_rows | cut -f1 | LC_ALL=C sort)"
[ -f "$MATRIX" ] && [ "$want_ids" = "$have_ids" ] && ok "MATRIX complete: the table holds exactly the $(echo "$want_ids" | wc -l) cells of the cross product (incl. every pair layout), none missing, none twice" \
    || bad "MATRIX incomplete or inconsistent: table cells differ from the cross product of the vocabularies"
bad_row=0
while IFS=$'\t' read -r cell st h p n order fd fu ex tok mc mn; do
    [ "$cell" = "$st.$h.$p.$n.$order" ] || { bad_row=1; echo "    row id $cell does not match its fields"; }
    case "$tok:$ex" in PASS:0|FAIL:1|BLIND:2|SKIP:3) ;; *) bad_row=1; echo "    row $cell: token $tok and exit $ex disagree" ;; esac
    # the RULES, executed (G6S-R1-4): a row edited against them is a defect of the table itself
    rules_of "$st" "$h" "$p" "$n" "$order"
    [ "$R_fd:$R_fu:$R_ex:$R_tok" = "$fd:$fu:$ex:$tok" ] || { bad_row=1; echo "    row $cell: rules derive defects=$R_fd unmeasured=$R_fu exit=$R_ex token=$R_tok, row says $fd/$fu/$ex/$tok"; }
done < <(matrix_rows)
[ "$bad_row" -eq 0 ] && ok "MATRIX rows internally consistent (id equals fields; token equals exit; every row equals what the table's RULES derive)" || bad "MATRIX has inconsistent rows"

# (2) the gate's precedence function agrees with the table's fact columns, for every row
dec_bad=0
while IFS=$'\t' read -r cell st h p n order fd fu ex tok mc mn; do
    got="$("$GATE_SRC" --decide "$n" "$fd" "$fu" 2>/dev/null)"
    [ "$got" = "$ex $tok" ] || { dec_bad=1; echo "    decide $n $fd $fu gave '$got', table row $cell says '$ex $tok'"; }
done < <(matrix_rows)
[ "$dec_bad" -eq 0 ] && ok "MATRIX decide(): the gate's precedence function equals the table on every row (FAIL beats BLIND, SKIP first)" || bad "MATRIX decide() disagrees with the table"

if [ "$LIGHT" = 0 ]; then
# (3) every cell, by behaviour: a real fixture, a real run, exit + header token + machine line + counts + text checked against its row
declare -A SKIPPED_STATE
n_run=0; n_cell_bad=0
while IFS= read -r row; do
    cell="${row%%$'\t'*}"; st="$(cut -f2 <<<"$row")"
    if reason="$(state_available "$st")"; then
        n_run=$((n_run + 1))
        if ! cell_check "$GATE_SRC" "$row"; then n_cell_bad=$((n_cell_bad + 1)); bad "MATRIX cell $cell: $(cat "$WORK/cell_why")"; fi
    else SKIPPED_STATE[$st]="$reason"; fi
done < <(matrix_rows)
[ "$n_cell_bad" -eq 0 ] && ok "MATRIX behaviour: $n_run cells built as real fixtures and run, every one matched its row (exit, header token, machine line, counts, first unmeasured PDF, text)"
echo "  ⏱ matrix sections so far: ${SECONDS}s"
for st in "${!SKIPPED_STATE[@]}"; do skp "MATRIX state '$st' skipped-with-reason: ${SKIPPED_STATE[$st]} (§11.4.3)"; done

# (3b) the class x position cells (G6S-R2-1) and the order fixture, on the intact gate
if [ "$have_pdftotext" -eq 1 ]; then
    n_pos=0; n_pos_bad=0; n_pos_skip=0
    while IFS= read -r row; do
        pos_usable "$row" || { n_pos_skip=$((n_pos_skip + 1)); continue; }
        n_pos=$((n_pos + 1))
        # shellcheck disable=SC2086
        pos_check "$GATE_SRC" ${row} || { n_pos_bad=$((n_pos_bad + 1)); bad "POS cell ${row%% *}: $(cat "$WORK/cell_why")"; }
    done < <(pos_rows)
    [ "$n_pos_bad" -eq 0 ] && ok "POS class x position: $n_pos cells (8 classes at slot 1, 2 and 3; two of one class; every ordered pair of two classes) built as real fixtures, each matched its expected ordered FAIL lines and attribution text"
    [ "$n_pos_skip" -eq 0 ] || skp "POS $n_pos_skip cells skipped-with-reason: this host cannot make an unreadable HTML twin (running as root) (§11.4.3)"
    if ord_check "$GATE_SRC"; then ok "ORD twelve sibling directories in a scrambled creation order: FAIL lines and the first unmeasured PDF come in C order"
    else bad "ORD sibling order: $(cat "$WORK/cell_why")"; fi
else skp "POS/ORD skipped-with-reason: pdftotext is not installed (§11.4.3)"; fi

fi
# (3c) the walk, root-link, newline and TERM cells, on the intact gate (G6S-R3-1, -2, -4, -7, -8)
if [ "$have_pdftotext" -eq 1 ]; then
    if walk_check "$GATE_SRC" ok; then ok "WALK ${WALK_PAIRS} pairs / ${#WALK_EXP[@]} defect lines (14 classes in order, reversed and rotated; space, upper-case and 80-character names; a late-H1 and a symlinked HTML twin; a case-tie pair; a stdin-draining extractor; one class answering 127): every live and final FAIL line, the '... and K more' line, the verdict line, the census and the attribution text matched the class table; no scratch left"
    else bad "WALK: $(cat "$WORK/cell_why")"; fi
    if state_available absent >/dev/null; then
        if walk_check "$GATE_SRC" absent; then ok "WALK-ABSENT the same tree with the extractor absent: only the HTML defects and the PDF byte-floor defects are proven, the first unmeasured PDF is named (NH/SU pairs skip the PDF arm)"
        else bad "WALK-ABSENT: $(cat "$WORK/cell_why")"; fi
    else skp "WALK-ABSENT skipped-with-reason: pdftotext cannot be hidden on this host (§11.4.3)"; fi
    if rootlink_check "$GATE_SRC"; then ok "RL a symlinked --root is walked: a defective pair under it is exit 1, not a SKIP with 0 files"; else bad "RL: $(cat "$WORK/cell_why")"; fi
    if nl_check "$GATE_SRC"; then ok "NL a directory name with a newline: both pairs are discovered and the defect under it is reported"; else bad "NL: $(cat "$WORK/cell_why")"; fi
    if term_check "$GATE_SRC"; then ok "TERM a TERM during the scratch creation leaves nothing in TMPDIR (the trap is set before the first mktemp-class call)"; else bad "TERM: $(cat "$WORK/cell_why")"; fi
    if ax_all_check "$GATE_SRC"; then ok "AXES (round 5) $(ax_plan "$WORK/ax"; echo "$WALK_PAIRS") pairs of S x H x P triples (source defects x HTML defects x PDF defects combined; symlink, dangling and special twins; near-miss H1 twins) forward and reversed, caller stdin closed / pipe / file, symlinked directory and .md inside the root, --root under a fenced name, leftover writers, scratch file, umask, concurrent runs, TERM before the scratch exists, --help, newline path line: every cell matched"
    else bad "AXES: $AX_WHY"; fi
else skp "WALK/RL/NL/TERM/AXES skipped-with-reason: pdftotext is not installed (§11.4.3)"; fi

# (4) per-file hang: extractor fine on the probe and on nothing after (probe then sleep) => FAIL PDF-UNREADABLE "timed out"
mkdir -p "$WORK/sh_hang1"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
printf '#!/bin/sh\nn=$(cat "%s/sh_hang1/count" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/sh_hang1/count"\nif [ "$n" -le 1 ]; then printf "<block>\\n<line>\\n<word>Control Probe Phrase</word>\\n</line>\\n</block>\\n"; exit 0; fi\nexec sleep 60\n' "$WORK" "$WORK" > "$WORK/sh_hang1/pdftotext"; chmod +x "$WORK/sh_hang1/pdftotext"
R_H="$WORK/hang1"; build_cell "$R_H" clean valid 1 -; rm -f "$WORK/sh_hang1/count"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
rc="$(PATH="$WORK/sh_hang1:$PATH" CMXDVV_PDFTOTEXT_TIMEOUT=2 timeout 40 "$GATE_SRC" --root "$R_H" --quiet </dev/null >"$WORK/cell_out.txt" 2>&1; echo $?)"
[ "$rc" = 1 ] && grep -q "PDF-UNREADABLE" "$WORK/cell_out.txt" && grep -q "timed out" "$WORK/cell_out.txt" \
    && ok "C6 per-file hang after a good probe => exit 1 PDF-UNREADABLE, 'timed out' stated" || bad "C6 per-file hang: exit ${rc}, expected 1 PDF-UNREADABLE timed out"

echo "  ⏱ before mutants: ${SECONDS}s"
# (5) MECHANICAL MUTANTS, derived from the table: every verdict decide() can give is flipped to every other, every
# condition of the precedence order is dropped or swapped, and every part of the probe decision is removed or weakened
# (the reviewer mutants N1, N1b, N2, N3, N4, N5, N5e, N6, RV1b, RV8, RV2b are among them). A mutant survives only
# if EVERY cell and the decide() check still match their rows; the first deviating cell is the kill source.
matrix_kill() { # <id> <label> : MUTPATH already built
    local id="$1" label="$2" row cell got killer=""
    [ "$LIGHT" = 0 ] || { skp "$id mutant built; its kill check is skipped under CMXDVV_LIGHT=1 (not a full proof)"; return; }
    while IFS=$'\t' read -r cell st h p n order fd fu ex tok mc mn; do
        got="$("$MUTPATH" --decide "$n" "$fd" "$fu" 2>/dev/null)"
        [ "$got" = "$ex $tok" ] || { killer="decide() on row $cell"; break; }
    done < <(matrix_facts)
    if [ -z "$killer" ]; then
        while IFS= read -r row; do
            cell="${row%%$'\t'*}"; st="$(cut -f2 <<<"$row")"
            state_available "$st" >/dev/null || continue
            cell_check "$MUTPATH" "$row" || { killer="cell $cell ($(cat "$WORK/cell_why"))"; break; }
        done < <(matrix_rows_rr)
    fi
    [ -n "$killer" ] || { pos_kill; killer="$POS_KILLER"; }
    if [ -n "$killer" ]; then ok "$id mutant killed: $label — by $killer"
    elif [ "$have_pdftotext" -eq 0 ]; then skp "$id mutant not killed here: the PDF cells cannot run without pdftotext, so no survival is claimed (§11.4.3)"
    else bad "$id mutant SURVIVED: $label — every cell and decide() still matched the table"; fi
}
# cross-pair state-leak mutants (G6S-R1-1): per-pair state that changes how a LATER (or earlier) pair is measured. A killer
# that is only decide() or a named case does not count: the leak must be seen by a matrix CELL (a real fixture, a real run).
pos_kill() { # sets POS_KILLER to the first class x position cell (or ORD) the mutant at $MUTPATH deviates on; empty when none
    local row id
    POS_KILLER=""
    [ "${CMXDVV_NO_POS_CELLS:-0}" = 1 ] && return 0   # only to replay the RED (the mutants against the matrix alone)
    [ "$have_pdftotext" -eq 1 ] || return 0
    xcell_kill; [ -z "$XC_KILLER" ] || { POS_KILLER="$XC_KILLER"; return 0; }
    while IFS= read -r row; do
        pos_usable "$row" || continue
        id="${row%% *}"
        # shellcheck disable=SC2086
        pos_check "$MUTPATH" $row || { POS_KILLER="cell $id ($(cat "$WORK/cell_why"))"; return 0; }
    done < <(pos_rows)
    ord_check "$MUTPATH" || POS_KILLER="cell ord ($(cat "$WORK/cell_why"))"
    return 0
}
leak_mutant2() { # <id> <label> <old1> <new1> <old2> <new2>: two edits in one mutant (the review's two-part mutants)
    if ! mkmut "$1" "$3" "$4"; then bad "$1 mutant could not be built (first edit)"; return; fi
    local first="$WORK/mut2_first_${1//[^A-Za-z0-9_.-]/_}.sh"; cp -- "$MUTPATH" "$first"
    if ! GATE_SRC="$first" mkmut "$1" "$5" "$6"; then bad "$1 mutant could not be built (second edit)"; return; fi
    leak_run "$1" "$2"
}
leak_mutant() { # <id> <label> <old> <new>
    if ! mkmut "$1" "$3" "$4"; then bad "$1 mutant could not be built: the replaced text is absent or equals its replacement (broken instrument)"; return; fi
    leak_run "$1" "$2"
}
leak_run() { # <id> <label>: MUTPATH already built
    local row cell killer=""
    [ "$LIGHT" = 0 ] || { skp "$1 mutant built; its kill check is skipped under CMXDVV_LIGHT=1 (not a full proof)"; return; }
    pos_kill; killer="$POS_KILLER"
    [ -n "$killer" ] || while IFS= read -r row; do
        cell="${row%%$'\t'*}"
        state_available "$(cut -f2 <<<"$row")" >/dev/null || continue
        cell_check "$MUTPATH" "$row" || { killer="cell $cell ($(cat "$WORK/cell_why"))"; break; }
    done < <(matrix_rows_rr)
    if [ -n "$killer" ]; then ok "$1 leak mutant killed: $2 — by $killer"
    elif [ "$have_pdftotext" -eq 0 ]; then skp "$1 mutant not killed here: the PDF cells cannot run without pdftotext, so no survival is claimed (§11.4.3)"
    else bad "$1 leak mutant SURVIVED: $2 — every matrix cell still matched its row"; fi
}
matrix_mutant() { # <id> <label> <old> <new>
    if mkmut "$1" "$3" "$4"; then matrix_kill "$1" "$2"; else bad "$1 mutant could not be built: the replaced text is absent or equals its replacement (broken instrument)"; fi
}
# verdict flips, derived from the four outputs of decide()
VERDICTS='3 SKIP|0 PASS|1 FAIL|2 BLIND'
dec_line_of() { case "$1" in "3 SKIP") echo 'if   [ "$1" -eq 0 ]; then echo "3 SKIP"';; "1 FAIL") echo 'elif [ "$2" -gt 0 ]; then echo "1 FAIL"';; "2 BLIND") echo 'elif [ "$3" -eq 1 ]; then echo "2 BLIND"';; "0 PASS") echo 'else echo "0 PASS"';; esac; }
IFS='|' read -ra VL <<<"$VERDICTS"
for from in "${VL[@]}"; do
    for to in "${VL[@]}"; do
        [ "$from" = "$to" ] && continue
        old="$(dec_line_of "$from")"; new="${old/\"$from\"/\"$to\"}"
        matrix_mutant "VF[${from// /-}->${to// /-}]" "decide() answers '$to' where the table says '$from'" "$old" "$new"
    done
done
# precedence: drop or swap conditions
matrix_mutant PRC1 "decide() ignores zero pairs" 'if   [ "$1" -eq 0 ]; then echo "3 SKIP"' 'if   false; then echo "3 SKIP"'
matrix_mutant PRC2 "decide() ignores proven defects" 'elif [ "$2" -gt 0 ]; then echo "1 FAIL"' 'elif false; then echo "1 FAIL"'
matrix_mutant PRC3 "decide() ignores the unmeasured arm" 'elif [ "$3" -eq 1 ]; then echo "2 BLIND"' 'elif false; then echo "2 BLIND"'
matrix_mutant PRS1 "BLIND beats FAIL (the G6-R3-1 order)" 'elif [ "$2" -gt 0 ]; then echo "1 FAIL"
    elif [ "$3" -eq 1 ]; then echo "2 BLIND"' 'elif [ "$3" -eq 1 ]; then echo "2 BLIND"
    elif [ "$2" -gt 0 ]; then echo "1 FAIL"'
# (FAIL-beats-SKIP is not a mutant: zero pairs cannot carry a defect, so swapping those two conditions changes no reachable verdict; recorded as an equivalent mutant, never counted as killed)
# probe decision: remove or weaken each half
PROBE='if [ "$probe_rc" -eq 0 ] && printf '"'"'%s'"'"' "$probe_out" | norm | grep -F -- "control probe phrase" >/dev/null; then'
matrix_mutant PB1 "probe exit status ignored (RV2b-class)" 'if [ "$probe_rc" -eq 0 ] && printf' 'if true && printf'
matrix_mutant PB2 "probe text ignored (RV1b)" 'grep -F -- "control probe phrase" >/dev/null' "grep -q ''"
matrix_mutant PB3 "probe text weakened to any output (RV8)" 'grep -F -- "control probe phrase" >/dev/null' 'grep -q .'
matrix_mutant PB4 "probe text weakened to a partial phrase (N1b, G6-R5-2)" 'grep -F -- "control probe phrase" >/dev/null' 'grep -F -- "control probe" >/dev/null'
matrix_mutant PB5 "probe text weakened to one word (N1)" 'grep -F -- "control probe phrase" >/dev/null' 'grep -F -- "control" >/dev/null'
matrix_mutant PB6 "probe output not normalised (N2)" 'printf '"'"'%s'"'"' "$probe_out" | norm | grep -F --' 'printf '"'"'%s'"'"' "$probe_out" | grep -F --'
matrix_mutant PB7 "probe status test loosened to -le 1 (N3)" 'if [ "$probe_rc" -eq 0 ] && printf' 'if [ "$probe_rc" -le 1 ] && printf'
matrix_mutant PB8 "probe halves joined with OR (N4)" 'if [ "$probe_rc" -eq 0 ] && printf' 'if [ "$probe_rc" -eq 0 ] || printf'
matrix_mutant PB9 "no time limit on the extractor" 'if [ -n "$timeout_bin" ]; then "$timeout_bin"' 'if false; then "$timeout_bin"'
# unmeasured-arm handling
matrix_mutant UM1 "BLIND pre-empts FAIL when the tool is broken (N5)" 'read -r _ v_tok <<<' '[ "$pdf_state" = broken ] && [ "$no_extract" -eq 1 ] && blind UNVERIFIED "$pdf_state_why"
read -r v_exit v_tok <<<'
matrix_mutant UM2 "BLIND at the moment the state is set to broken (N5e)" 'on the control probe PDF and did not return its known text"' 'on the control probe PDF and did not return its known text"; blind UNVERIFIED "$pdf_state_why"'
matrix_mutant UM3 "disclosure only for an absent tool (N6)" '[ "$no_extract" -eq 1 ] && disclosure=' '[ "$no_extract" -eq 1 ] && [ "$pdf_state" = absent ] && disclosure='
matrix_mutant UM4 "disclosure dropped entirely" '[ "$no_extract" -eq 1 ] && disclosure=' '[ "$no_extract" -eq 99 ] && disclosure='
matrix_mutant UM5 "a PDF twin never counts as unmeasured" 'no_extract=1; [ -n "$no_extract_first" ] ||' 'no_extract=0; [ -n "$no_extract_first" ] ||'
matrix_mutant UM6 "PASS message claims a PDF check it did not make" 'PDF-CHECKED=$n_pdf_checked' 'PDF-CHECKED=$n_pairs'

# ══ (5b) CROSS-PAIR STATE-LEAK MUTANTS (G6S-R1-1). One class: a per-pair outcome changes how another pair is measured. The
# generic rows reset or poison, at the top of every pair, one variable per pair; the named rows are the reviewer's R1b, R27, R1f.
# Each must be killed by a matrix CELL (a real fixture in a fixed walk order), in every locale. ══
PAIRTOP='    rel="${md#$root/}"'
for kv in 'no_extract=0' 'no_extract_first=""' 'n_pdf_checked=0' 'n_fail=0' 'fail_lines=""' 'pdf_state=ok' '[ "$n_fail" -gt 0 ] && break'; do
    leak_mutant "LKR[${kv%%=*}]" "'$kv' at the top of every pair" "$PAIRTOP" "$PAIRTOP
    $kv"
done
leak_mutant R1b "after a per-file PDF H1 miss the extractor is marked broken for every later pair (reviewer R1b)" 'n_pdf_checked=$((n_pdf_checked + 1)); [ "$pc_out" = "yes" ] ||' 'n_pdf_checked=$((n_pdf_checked + 1)); [ "$pc_out" = "yes" ] || pdf_state=broken; [ "$pc_out" = "yes" ] ||'
leak_mutant R1c "after a per-file PDF-UNREADABLE the extractor is marked broken for every later pair (R1)" '(corrupt, truncated, or an extractor fault; the cause is not determined here) (§11.4.168)" ;;' '(corrupt, truncated, or an extractor fault; the cause is not determined here) (§11.4.168)"; pdf_state=broken ;;'
leak_mutant R27 "a pair with no PDF twin switches the PDF arm off for every later pair (reviewer R27)" '    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then' '    [ -f "${md%.md}.pdf" ] || do_pdf=0
    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then'
leak_mutant R1f "a per-file failure after an earlier success counts as an unmeasured arm (reviewer R1f)" '*) record_fail "$pdf" "PDF-UNREADABLE' '*) [ "$n_pdf_checked" -gt 0 ] && { no_extract=1; [ -n "$no_extract_first" ] || no_extract_first="$pdf"; }; record_fail "$pdf" "PDF-UNREADABLE'
leak_mutant LK5 "a proven defect switches the PDF arm off for later pairs" '    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then' '    if [ "$do_pdf" -eq 1 ] && [ "$n_fail" -eq 0 ] && [ -f "${md%.md}.pdf" ]; then'
leak_mutant LK6 "the first unmeasured PDF is overwritten by each later one" 'no_extract=1; [ -n "$no_extract_first" ] || no_extract_first="$pdf"' 'no_extract=1; no_extract_first="$pdf"'
leak_mutant LK7 "the first pair's H1 is reused for every later pair" '    h1="$(h1_of "$md")"' '    [ -n "${h1:-}" ] || h1="$(h1_of "$md")"'
leak_mutant LK8 "the PDF-checked count is set to 1 instead of incremented" 'n_pdf_checked=$((n_pdf_checked + 1))' 'n_pdf_checked=1'
leak_mutant LK9 "the pair count is set to 1 instead of incremented" 'n_pairs=$((n_pairs + 1))' 'n_pairs=1'
leak_mutant LK10 "the PDF arm is switched off after the first PDF twin was handled" 'psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"' 'psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"; do_pdf=2'
leak_mutant LK11 "a proven defect makes the extractor unmeasured for later pairs" 'record_fail() { local p=' 'record_fail() { pdf_state=broken; local p='
leak_mutant LK12 "an unmeasured flag is only set while no defect is recorded yet" 'no_extract=1; [ -n "$no_extract_first" ] ||' '[ "$n_fail" -eq 0 ] && no_extract=1; [ -n "$no_extract_first" ] ||'

# (5b2) THE REVIEWER'S PAIR-ORDER AND LEAK MUTANTS (G6S-R2-1: PO1-PO10, LKX1-LKX12, UV1, taken from the review's diffs). Each must
# be killed by a CELL (a real fixture, a real run), in every locale; they were all unkilled or killed only by a named case before.
NL=$'\n'
H1SRC='H1-ABSENT — the source H1 '"'"'$h1'"'"' does not appear in the rendered bytes, so this twin was not rendered from $rel (§11.4.168)"'
PDEG='record_fail "$pdf" "DEGENERATE ($psz bytes < floor $min_bytes) (§11.4.168)"'
TXTH='    hc_out="$(text_carries "$html" "$h1" html)"; hrc=$?'
TXTP='            pc_out="$(text_carries "$pdf" "$h1" pdf)"; prc=$?'
leak_mutant PO1 "the HTML byte floor applies to the first pair only" '    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html"' '    [ "$n_pairs" -gt 1 ] || [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html"'
leak_mutant PO2 "the NO-H1 check applies to the first pair only" '    if [ -z "$h1" ]; then' '    if [ -z "$h1" ] && [ "$n_pairs" -eq 1 ]; then'
leak_mutant PO3 "the PDF byte floor applies to the first PDF only" '        [ "$psz" -ge "$min_bytes" ] || '"$PDEG" '        [ -n "${po3_seen:-}" ] || [ "$psz" -ge "$min_bytes" ] || '"$PDEG"'; po3_seen=1'
leak_mutant PO4 "PDF-EMPTY is recorded for the first pair only" '3) record_fail "$pdf" "PDF-EMPTY' '3) [ "$n_pairs" -gt 1 ] || record_fail "$pdf" "PDF-EMPTY'
leak_mutant PO5 "the HTML H1 check is skipped from the third pair on" "$TXTH" '    hc_out="$(text_carries "$html" "$h1" html)"; hrc=$?; [ "$n_pairs" -lt 3 ] || { hc_out=yes; hrc=0; }'
leak_mutant PO6 "the walk order is reversed" 'total_md="${#pairs_arr[@]}"' 'total_md="${#pairs_arr[@]}"'"$NL"'po6_r=(); for ((po6_i = ${#pairs_arr[@]} - 1; po6_i >= 0; po6_i--)); do po6_r+=("${pairs_arr[po6_i]}"); done; pairs_arr=("${po6_r[@]}")'
leak_mutant PO7 "the walk order is the raw directory order (the sort removed)" '-print0 2>/dev/null | LC_ALL=C sort -z >"$pairs_file" \' '-print0 2>/dev/null >"$pairs_file" \'
leak_mutant PO8 "the HTML check is skipped for the second pair" "$TXTH" '    hc_out="$(text_carries "$html" "$h1" html)"; hrc=$?; [ "$n_pairs" -ne 2 ] || { hc_out=yes; hrc=0; }'
leak_mutant PO9 "the PDF arm runs for the first two pairs only" '    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then' '    if [ "$n_pairs" -le 2 ] && [ "$do_pdf" -eq 1 ] && [ -f "${md%.md}.pdf" ]; then'
leak_mutant PO10 "a per-file PDF failure from the third pair on counts as checked" "$TXTP" "$TXTP$NL"'            [ "$n_pairs" -ge 3 ] && [ "$prc" -ne 0 ] && { prc=0; pc_out=yes; }'
leak_mutant LKX1 "a later HTML H1-ABSENT is not recorded after the first" 'no)  record_fail "$html" "'"$H1SRC"' ;;' 'no)  [ -n "${lkx1:-}" ] || record_fail "$html" "'"$H1SRC"'; lkx1=1 ;;'
leak_mutant LKX2 "after the first per-file PDF failure later failing PDFs count as checked" "$TXTP" "$TXTP$NL"'            case "$prc" in 0) ;; *) [ -n "${lkx2:-}" ] && { prc=0; pc_out=yes; }; lkx2=1 ;; esac'
leak_mutant LKX3 "the first pair's HTML size is reused for later pairs" '    sz="$(stat -L -c %s "$html" 2>/dev/null || echo 0)"' '    sz="${sz:-$(stat -L -c %s "$html" 2>/dev/null || echo 0)}"'
leak_mutant LKX4 "the first PDF's size is reused for later PDFs" '        psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"' '        psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"; psz="${lkx4_psz:-$psz}"; lkx4_psz="$psz"'
leak_mutant LKX5 "a source without an H1 stops the walk" 'so no twin can be validated against it"'"$NL"'        continue' 'so no twin can be validated against it"'"$NL"'        break'
leak_mutant LKX6 "after a DEGENERATE HTML twin the byte floor is off" '    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"' '    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || { min_bytes=0; record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"; }'
leak_mutant LKX7 "the FAIL lines keep only the last one" 'fail_lines="${fail_lines}FAIL: $p $m"' 'fail_lines="FAIL: $p $m"'
leak_mutant LKX8 "the FAIL lines are de-duplicated by class" 'fail_lines="${fail_lines}FAIL: $p $m"$'"'"'\n'"'" 'case "$fail_lines" in *"${2%% —*}"*) ;; *) fail_lines="${fail_lines}FAIL: $p $m"$'"'"'\n'"'"' ;; esac'
leak_mutant LKX9 "every PDF is judged against the first pair's H1" "$TXTP" '            lkx9_h1="${lkx9_h1:-$h1}"'"$NL"'            pc_out="$(text_carries "$pdf" "$lkx9_h1" pdf)"; prc=$?'
leak_mutant LKX10 "the first pair's relative path is reused in later FAIL text" '    rel="${md#$root/}"' '    rel="${md#$root/}"; rel="${lkx10_rel:-$rel}"; lkx10_rel="$rel"'
leak_mutant2 LKX11 "after an HTML H1-ABSENT a later PDF failure counts as checked" 'no)  record_fail "$html" "'"$H1SRC"' ;;' 'no)  record_fail "$html" "'"$H1SRC"'; lkx11=1 ;;' "$TXTP" "$TXTP$NL"'            [ -n "${lkx11:-}" ] && [ "$prc" -ne 0 ] && { prc=0; pc_out=yes; }'
leak_mutant2 LKX12 "after a PDF-UNREADABLE later HTML checks are skipped" "$TXTH" '    hc_out="$(text_carries "$html" "$h1" html)"; hrc=$?; [ -z "${lkx12:-}" ] || { hc_out=yes; hrc=0; }' "$TXTP" "$TXTP$NL"'            case "$prc" in 0|3) ;; *) lkx12=1 ;; esac'
if [ "$POS_HU_OK" -eq 1 ]; then
    leak_mutant UV1 "an unreadable HTML twin is not recorded" '*)   record_fail "$html" "UNVERIFIED' '*)   : record_fail "$html" "UNVERIFIED'
else skp "UV1 skipped-with-reason: this host cannot make an unreadable file (running as root), so the HU class cells cannot run (§11.4.3)"; fi

# (5b3) THE REVIEWER'S ROUND-3 MUTANTS (G6S-R3-2): all 19 (P4U P4D P4N P4A C4 C20 MO1 W1 W2 SP1 SY1 UR1 UR2 Z0P DN1 HG1 A127 TL1 CF1) and
# the three controls (K1 K2 K3), re-expressed against the round-4 gate text, plus the mutants of the round-4 changes (LEAK1/LEAK2 = the
# review's SP1 restated for the array walk, NLN1, RS1, STL1, TRP1, UNR1, PIPE1). Each is killed by a CELL: the walk (the late-position and
# the long-list mutants), a pos/matrix cell, the root-link / newline / TERM cells or the tightened C8. The ones that cannot be killed are
# listed as EQ* and CONFIRMED equivalent: they must SURVIVE every cell, otherwise the equivalence claim is wrong and the case fails.
mkmutn() { # <name> <old1> <new1> [<old2> <new2> ...] -> $MUTPATH; rc 0 only when every old text existed exactly once and the mutant differs
    local name="$1"; shift
    MUTPATH="$WORK/mut_${name//[^A-Za-z0-9_.-]/_}.sh"
    python3 - "$GATE_SRC" "$MUTPATH" "$@" <<'PY' || return 1
import sys
src, dst = sys.argv[1:3]
args = sys.argv[3:]
s = open(src).read()
for i in range(0, len(args), 2):
    old, new = args[i], args[i + 1]
    if s.count(old) != 1 or old == new:
        sys.exit(1)
    s = s.replace(old, new)
open(dst, "w").write(s)
PY
    chmod +x "$MUTPATH"; cmp -s "$GATE_SRC" "$MUTPATH" && return 1
    return 0
}
leak_mutantn() { # <id> <label> <old1> <new1> ...: any number of edits
    local id="$1" label="$2"; shift 2
    if ! mkmutn "$id" "$@"; then bad "$id mutant could not be built: an old text is absent, occurs more than once, or equals its replacement (broken instrument)"; return; fi
    leak_run "$id" "$label"
}
equiv_mutant() { # <id> <label> <old1> <new1> ...: must SURVIVE the walk and the named cells (a documented equivalent), otherwise the claim is false
    local id="$1" label="$2"; shift 2
    if ! mkmutn "$id" "$@"; then bad "$id equivalent mutant could not be built (broken instrument)"; return; fi
    xcell_kill
    if [ "$XC_RAN" -eq 0 ]; then skp "$id equivalence not checked: no cell ran (no pdftotext, or CMXDVV_NO_POS_CELLS=1); it is neither confirmed nor refuted (G6S-R5-5)"; return; fi
    if [ -n "$XC_KILLER" ]; then bad "$id was documented as EQUIVALENT ($label) but a cell KILLED it — $XC_KILLER — so the equivalence claim is wrong"
    else ok "$id confirmed EQUIVALENT: $label — it survives the walk with a stdin-draining extractor and every named cell, as the design predicts"; fi
}
HTMLDEG='    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"'
PDFDEG='        [ "$psz" -ge "$min_bytes" ] || record_fail "$pdf" "DEGENERATE ($psz bytes < floor $min_bytes) (§11.4.168)"'
PDFA='[ "$pc_out" = "yes" ] || record_fail "$pdf" "H1-ABSENT'
HTMLSKIP='    { [ -e "$html" ] || [ -L "$html" ]; } || continue'
PDFIF='    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then'
PDFUNR_TAIL='(corrupt, truncated, or an extractor fault; the cause is not determined here) (§11.4.168)" ;;'
leak_mutant P4U "a per-file PDF failure from the fourth pair on counts as checked (review P4U)" "$TXTP" "$TXTP$NL"'            [ "$n_pairs" -ge 4 ] && [ "$prc" -ne 0 ] && { prc=0; pc_out=yes; }'
leak_mutant P4D "the HTML byte floor is off from the fourth pair on (review P4D)" "$HTMLDEG" '    [ "$n_pairs" -ge 4 ] || [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"'
leak_mutant P4N "the NO-H1 check is off from the fourth pair on (review P4N)" '    if [ -z "$h1" ]; then' '    if [ -z "$h1" ] && [ "$n_pairs" -lt 4 ]; then'
leak_mutant P4A "a PDF H1-ABSENT is not recorded from the fourth pair on (review P4A)" "$PDFA" '[ "$pc_out" = "yes" ] || [ "$n_pairs" -ge 4 ] || record_fail "$pdf" "H1-ABSENT'
leak_mutant C4 "no more than three defects are recorded (review C4)" 'record_fail() { local p=' 'record_fail() { [ "$n_fail" -ge 3 ] && return 0; local p='
leak_mutant C20 "the final FAIL block is cut at three lines (review C20)" "printf '%s' \"\$fail_lines\" | head -20" "printf '%s' \"\$fail_lines\" | head -3"
leak_mutant MO1 "the '... and K more' count is off by one (review MO1)" 'echo "   ... and $((n_fail - 20)) more"' 'echo "   ... and $((n_fail - 19)) more"'
leak_mutant W1 "a DEGENERATE HTML twin ends the pair, so its H1 is never checked (review W1)" "$HTMLDEG" '    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || { record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"; continue; }'
leak_mutant W2 "a DEGENERATE PDF twin ends the pair, so its H1 is never checked (review W2)" "$PDFDEG" '        [ "$psz" -ge "$min_bytes" ] || { record_fail "$pdf" "DEGENERATE ($psz bytes < floor $min_bytes) (§11.4.168)"; continue; }'
leak_mutantn SP1 "the walk reads its list on stdin again and the extractor and the loop are no longer shielded (the review's SP1, restated: the loop is the old read loop)" \
    'for md in "${pairs_arr[@]}"; do' "while IFS= read -r -d '' md; do" 'done </dev/null' 'done <"$pairs_file"' \
    '"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@" </dev/null; else pdftotext "$@" </dev/null; fi' '"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@"; else pdftotext "$@"; fi'
leak_mutantn SP1b "the same, and the visited-count assertion is removed too (the stdin leak then silently measures fewer pairs)" \
    'for md in "${pairs_arr[@]}"; do' "while IFS= read -r -d '' md; do" 'done </dev/null' 'done <"$pairs_file"' \
    '"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@" </dev/null; else pdftotext "$@" </dev/null; fi' '"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@"; else pdftotext "$@"; fi' \
    '[ "$n_seen" -eq "$total_md" ] ||' ': ||'
leak_mutant SY1 "a symlinked HTML twin is not discovered (review SY1)" "$HTMLSKIP" '    { [ -e "$html" ] && [ ! -L "$html" ]; } || continue'
leak_mutant UR1 "a pair whose source is unreadable is not discovered (review UR1)" "$HTMLSKIP" '    { [ -e "$html" ] && [ -r "$md" ]; } || continue'
leak_mutant UR2 "an unreadable PDF twin is not looked at (review UR2)" "$PDFIF" '    if [ "$do_pdf" -eq 1 ] && [ -r "${md%.md}.pdf" ]; then'
leak_mutant Z0P "a 0-byte PDF twin is not looked at (review Z0P)" "$PDFIF" '    if [ "$do_pdf" -eq 1 ] && [ -s "${md%.md}.pdf" ]; then'
leak_mutant DN1 "pairs with a file name already seen are dropped (review DN1, restated for the array walk)" '    h1="$(h1_of "$md")"' '    case "|${dn1:-}|" in *"|${md##*/}|"*) continue ;; esac; dn1="${dn1:-}|${md##*/}"'"$NL"'    h1="$(h1_of "$md")"'
leak_mutant HG1 "only the first 4096 bytes of an HTML twin reach the helper (review HG1, restated for the helper call)" '      exec "$timeout_bin" -k 2 "$html_timeout" "$html_py" -I "$html_helper" "$1" ) </dev/null' '      head -c 4096 -- "$1" >"$needle_dir/hg1.html" 2>/dev/null; exec "$timeout_bin" -k 2 "$html_timeout" "$html_py" -I "$html_helper" "$needle_dir/hg1.html" ) </dev/null'
leak_mutantn A127 "a per-file extractor status of 127 is read as an unmeasured arm instead of PDF-UNREADABLE (review A127)" \
    '*) record_fail "$pdf" "PDF-UNREADABLE' '*) if [ "${pc_out:-}" = 127 ]; then no_extract=1; [ -n "$no_extract_first" ] || no_extract_first="$pdf"; else record_fail "$pdf" "PDF-UNREADABLE' \
    "$PDFUNR_TAIL" "${PDFUNR_TAIL% ;;}; fi ;;"
leak_mutant TL1 "the exit trap is removed, so the scratch directory is left behind (review TL1)" 'trap cleanup EXIT' 'trap - EXIT'
leak_mutant CF1 "the walk order is case-folded (review CF1)" '-print0 2>/dev/null | LC_ALL=C sort -z >"$pairs_file" \' '-print0 2>/dev/null | LC_ALL=C sort -z -f >"$pairs_file" \'
leak_mutant K1 "pairs whose H1 was already seen are dropped (review control K1)" '    h1="$(h1_of "$md")"' '    h1="$(h1_of "$md")"; case "|${k1_seen:-}|" in *"|$h1|"*) continue ;; esac; k1_seen="${k1_seen:-}|$h1"'
# K2 was killed by a PDF whose plain text was only line breaks. Since fix round 2 the extractor output is block markup and a text-less PDF has NO block, so the text is the empty string
# and this whitespace test is reached with nothing to strip: the two forms accept the same states. Documented equivalent, confirmed to SURVIVE every cell.
equiv_mutant K2 "the text-present test strips only spaces: block extraction never yields whitespace-only text, only an empty string (review control K2, restated for fix round 2)" "[ -n \"\$(printf '%s' \"\$txt\" | tr -d '[:space:]')\" ] || return 3" "[ -n \"\$(printf '%s' \"\$txt\" | tr -d ' ')\" ] || return 3"

# RM04 (review G6V2-C): dropping the &lt; / &gt; decoding of PDF words is a documented equivalent. A title containing `<` or `>` is a defect of the HTML arm first
# (the tag-stripping normaliser removes the span between the two characters, so the HTML twin never carries it), so the pair FAILs before the PDF arm decides anything.
# RV5 (review G6V2-D): the round-3 regression restored (any largest-type block may carry the identity). Killed by the multi-block cell (mb_check).
leak_mutant RV5 "any largest-type block may carry the PDF identity (reviewer mutant RV5)" '{ print (T[i] == want ? "yes" : "no"); exit }' '{ if (T[i] == want) { print "yes"; exit } }'
equiv_mutant RM04 "the PDF words keep &lt; and &gt; encoded: a source H1 with angle brackets already FAILs on the HTML arm (reviewer mutant RM04, documented equivalent)" 'gsub(/&lt;/, "<", w); gsub(/&gt;/, ">", w); ' ''
leak_mutant K3 "an unreadable HTML twin is not discovered (review control K3)" "$HTMLSKIP" '    [ -r "$html" ] || continue'
# the round-4 changes, each a mutant
leak_mutantn NLN1 "the walk list is newline-delimited again, so a newline in a directory name splits a path (R3-8)" \
    '-print0 2>/dev/null | LC_ALL=C sort -z >"$pairs_file" \' '-print 2>/dev/null | LC_ALL=C sort >"$pairs_file" \' "mapfile -d '' -t all_md" 'mapfile -t all_md'
leak_mutant RS1 "find does not follow a --root that is itself a symlink (R3-4)" 'find -H "$root" -name' 'find "$root" -name'
leak_mutant STL1 "a symlinked HTML twin is measured by its link size (R3-6)" 'sz="$(stat -L -c %s "$html" 2>/dev/null || echo 0)"' 'sz="$(stat -c %s "$html" 2>/dev/null || echo 0)"'
# TRP1 (arming the exit trap after the creation-time handlers are cleared) was documented here as an EQUIVALENT in round 5. It is NOT (G6S-R5-4): a TERM
# delivered exactly between `trap - HUP INT TERM` and the late `trap cleanup EXIT` ends the shell with the scratch directory left behind. It is killed by
# signal injection in cm_exported_doc_visually_validated_reviewer_mutants_test.sh (mutant TRP1, probe termtrap).
leak_mutant UNR1 "an unreadable source is not told apart from a source with no H1 (R3-10)" 'if [ "$src_unreadable" -eq 1 ]; then' 'if false; then'
# PIPE1: the extractor output goes through a pipe the gate waits on again (G6S-R3-5): killed by the tightened C8
if [ "$have_pdftotext" -eq 1 ]; then
    if mkmut PIPE1 'pdf_run -q -bbox-layout -l "$PDF_PAGES" "$f" - >"$xf" 2>/dev/null; xrc=$?' 'pdf_run -q -bbox-layout -l "$PDF_PAGES" "$f" - 2>/dev/null | cat >"$xf"; xrc=${PIPESTATUS[0]}'; then
        if c8_check "$MUTPATH"; then bad "PIPE1 mutant SURVIVED: with the extractor output back on a pipe C8 still returned in ${C8_SECS}s"
        else ok "PIPE1 mutant killed by C8: with the output back on a pipe the gate waited ${C8_SECS}s (exit ${C8_RC}) for the grandchild, the intact gate returns in about 4 s"; fi
    else bad "PIPE1 mutant could not be built"; fi
fi
# documented equivalents (must survive): the loop's own `done </dev/null` shields the extractor, and the array walk reads no stdin at all
# EQ1 and EQ2 of round 4 were CLAIMED equivalent; they are not (G6S-R4-1, R4-2): both are killed by the stdin cell, see the round-5 section below

# (5c) mutants of the named cases added for G6S-R1-2/-3/-5/-6
if mkmut R3 "case \"\$pdf_timeout\" in ''|*[!0-9]*|0*) blind" "case \"\$pdf_timeout\" in ''|*[!0-9]*) blind"; then
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    rc=0; CMXDVV_PDFTOTEXT_TIMEOUT=0 timeout 40 "$MUTPATH" --root "$WORK/g1" --quiet </dev/null >"$WORK/out_t1.txt" 2>&1 || rc=$?; [ "$rc" = 2 ] && bad "R3 mutant SURVIVED: a time limit of 0 is still refused" || ok "R3 mutant killed: without the value check a limit of 0 is accepted (exit $rc, the intact gate says 2)"
else bad "R3 mutant could not be built"; fi
if mkmut R3b "''|*[!0-9]*|0*) blind USAGE \"CMXDVV" "''|*[!0-9]*|00*) blind USAGE \"CMXDVV"; then
    # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
    rc=0; CMXDVV_PDFTOTEXT_TIMEOUT=0 timeout 40 "$MUTPATH" --root "$WORK/g1" --quiet </dev/null >"$WORK/out_t1.txt" 2>&1 || rc=$?; [ "$rc" = 2 ] && bad "R3b mutant SURVIVED: a limit of 0 is still refused" || ok "R3b mutant killed: with a weakened leading-zero rule a limit of 0 is accepted (exit $rc)"
else bad "R3b mutant could not be built"; fi
if mkmut R20 "case \"\${2:-}\${3:-}\${4:-}\" in ''|*[!0-9]*) blind USAGE" "case \"\${2:-}\${3:-}\${4:-}\" in '') blind USAGE"; then
    rc=0; "$MUTPATH" --decide 1 x 0 </dev/null >"$WORK/out_dv.txt" 2>&1 || rc=$?; [ "$rc" = 2 ] && bad "R20 mutant SURVIVED: --decide still refuses a non-integer" || ok "R20 mutant killed: without the digit check '--decide 1 x 0' no longer gives BLIND USAGE (exit $rc)"
else bad "R20 mutant could not be built"; fi
mutant_case R5b "the HTML twin discovery requires non-empty instead of existing (Z)" '{ [ -e "$html" ] || [ -L "$html" ]; } || continue' '[ -s "$html" ] || continue' "$R_Z" plain 3
if mkmut R9 'if [ "$needle_h1" != "needle document title" ] || [ "$needle_seen" != "no" ]; then' 'if false; then'; then
    rc="$(nd_run "$MUTPATH")"; [ "$rc" = 0 ] && ok "R9 mutant killed on ND: with the needle off a blind extractor PASSes (exit 0), the intact gate says exit 2" || bad "R9 mutant SURVIVED on ND (exit $rc)"
else bad "R9 mutant could not be built"; fi
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
np_run() { local gate="$1" rc=0; timeout 40 "$gate" --root "$R_NP" --quiet --no-pdf </dev/null >"$WORK/out_np.txt" 2>&1 || rc=$?; echo "$rc"; }
if mkmut R19 '--no-pdf)    do_pdf=0; shift ;;' '--no-pdf)    shift ;;'; then
    rc="$(np_run "$MUTPATH")"; [ "$rc" = 0 ] && bad "R19 mutant SURVIVED: --no-pdf still passes a defective-PDF tree" || ok "R19 mutant killed: with --no-pdf ignored the defective PDF twin is judged (exit $rc, the intact gate says 0)"
else bad "R19 mutant could not be built"; fi
if mkmut R19b 'PDF-CHECKED=0 (PDF arm out of scope by --no-pdf)' 'PDF-CHECKED=1 (PDF arm out of scope by --no-pdf)'; then
    np_run "$MUTPATH" >/dev/null; grep -q "PDF-CHECKED=0 (PDF arm out of scope by --no-pdf)" "$WORK/out_np.txt" && bad "R19b mutant SURVIVED" || ok "R19b mutant killed: the changed --no-pdf PASS note is seen by case NP"
else bad "R19b mutant could not be built"; fi
if mkmut R10 'else echo "0 PASS"; fi' 'else echo "9 WAT"; fi'; then
    rc="$(run_on "$WORK/g1" "$MUTPATH")"; [ "$rc" = 2 ] && grep -q "unknown token" "$WORK/out_run.txt" && ok "R10 the gate refuses an unknown decide() token as BLIND instead of reading it as a pass (exit 2)" || bad "R10 an unknown decide() token exited ${rc}, expected 2 BLIND"
else bad "R10 mutant could not be built"; fi
for f in .git/ docs/qa/ submodules/ node_modules/ third_party/ .codegraph/ .fc_worktrees/; do
    mutant_case "FNm[$f]" "the fence for */$f* dropped (FN)" "*/${f}*" "*/zz_none_${f}*" "$R_FN" plain 1
done
if [ -n "$LO_LOCALE" ]; then
    if mkmut LOm '| LC_ALL=C sort -z >"$pairs_file"' '| sort -z >"$pairs_file"'; then
        lo_order "$MUTPATH" && bad "LOm mutant SURVIVED: the file order follows the locale and the test did not see it" || ok "LOm mutant killed: without the LC_ALL=C pin docs2/ is reported before docs/ under $LO_LOCALE"
    else bad "LOm mutant could not be built"; fi
fi

# (5d) ROUND-5 MUTANTS (G6S-R4-1 ... R4-14). Each belongs to an AXIS and MUST be killed by the cell of that axis (xmutant names it); the
# cells run on the mutant itself, so a mutant that no axis cell can see is reported SURVIVED. The two former "equivalents" EQ1 and EQ2
# are here as ordinary mutants, killed by the stdin cell (caller stdin is an axis now, which the round-4 model left out).
xcell_run() { # <cell> <gate> -> 0 when the gate passes the cell; the reason is in $WORK/cell_why
    case "$1" in
        ax) walk_check "$2" ok ax ;; axr) walk_check "$2" ok axr ;; axabs) walk_check "$2" absent ax ;;
        walk) walk_check "$2" ok ;; rl) rootlink_check "$2" ;; nl) nl_check "$2" ;; term) term_check "$2" ;;
        stdin) stdin_check "$2" ;; symdir) symdir_check "$2" ;; frt) frt_check "$2" ;; left) left_check "$2" ;; mkt) mkt_check "$2" ;;
        umask) umask_check "$2" ;; uniq) uniq_check "$2" ;; termpre) termpre_check "$2" ;; help) help_check "$2" ;; nlline) nlline_check "$2" ;;
    esac
}
xmutant() { # <id> <label> <cell> <old1> <new1> [<old2> <new2> ...]: killed when the NAMED axis cell deviates on the mutant
    local id="$1" label="$2" cell="$3"; shift 3
    if ! mkmutn "$id" "$@"; then bad "$id mutant could not be built: an old text is absent, occurs more than once, or equals its replacement (broken instrument)"; return; fi
    if [ "$have_pdftotext" -eq 0 ] && [ "$cell" != help ] && [ "$cell" != frt ] && [ "$cell" != symdir ] && [ "$cell" != term ] && [ "$cell" != termpre ] && [ "$cell" != nlline ]; then
        skp "$id mutant not run: cell '$cell' needs pdftotext (§11.4.3)"; return
    fi
    if xcell_run "$cell" "$MUTPATH"; then bad "$id mutant SURVIVED: $label — the '$cell' cell still passed"
    else ok "$id mutant killed: $label — by cell '$cell' ($(cat "$WORK/cell_why" | cut -c1-150))"; fi
}
PDFRUN_OLD='"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@" </dev/null; else pdftotext "$@" </dev/null; fi'
PDFRUN_NEW='"$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@"; else pdftotext "$@"; fi'
# --- axis: caller stdin (R4-1, R4-2) ---
xmutant EQ1 "no </dev/null on pdf_run (formerly claimed equivalent, R4-1): the control probe and every extraction read the caller's stdin" stdin "$PDFRUN_OLD" "$PDFRUN_NEW"
xmutant EQ2 "no </dev/null on the walk loop (formerly claimed equivalent, R4-2): an HTML twin that is a link to /dev/stdin is read as the caller's stdin" stdin 'done </dev/null' 'done'
xmutant EQ12 "neither redirect (the caller's stdin reaches the extractor and the loop)" stdin "$PDFRUN_OLD" "$PDFRUN_NEW" 'done </dev/null' 'done'
# --- axis: twin kinds and symlinks (R4-4, R4-7, R4-10) ---
xmutant RA1 "the PDF byte floor measures the link, not its target (stat without -L)" ax 'psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"' 'psz="$(stat -c %s "$pdf" 2>/dev/null || echo 0)"'
xmutant RA2 "a non-regular HTML twin gets a DEGENERATE line (the regular-file guard of the byte floor is gone)" ax '[ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] ||' '[ "$sz" -ge "$min_bytes" ] ||'
xmutant RB3a "the HTML DEGENERATE line is dropped when the source has no H1" ax '[ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] ||' '[ -z "$h1" ] || [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] ||'
xmutant RB3b "the HTML DEGENERATE line is dropped when the source is unreadable" ax '[ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] ||' '[ "$src_unreadable" -eq 1 ] || [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] ||'
xmutant DG1 "a dangling or special HTML twin is not discovered (-f instead of -e or -L)" ax '    { [ -e "$html" ] || [ -L "$html" ]; } || continue' '    [ -f "$html" ] || continue'
xmutant DG2 "a non-regular PDF twin is not reported (the arm is entered only for regular files)" ax '    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then' '    if [ "$do_pdf" -eq 1 ] && [ -f "${md%.md}.pdf" ]; then'
xmutant DG3 "a non-regular PDF twin is read as if it were a file (the UNVERIFIED arm is gone)" ax '        if [ ! -f "$pdf" ]; then' '        if false; then'
xmutant DG4 "an HTML twin that cannot be read as a regular file is read anyway" ax '*)   record_fail "$html" "UNVERIFIED' '*)   : record_fail "$html" "UNVERIFIED'
# --- axis: defect combinations inside one pair (R4-7) ---
xmutant CB1 "a source with no H1 does not end its pair (the twins are judged anyway)" ax 'so no twin can be validated against it"'"$NL"'        continue' 'so no twin can be validated against it"'"$NL"'        :'
xmutant CB2 "an unreadable source does not end its pair" ax '(§11.4.168)"'"$NL"'        continue' '(§11.4.168)"'"$NL"'        :'
# --- axis: near-miss H1 twins (R4-5) ---
NMOLD='grep -Fx -- "$want" >/dev/null && echo yes || echo no'
xmutant RB5a "only the first 12 characters of the H1 are compared" ax "$NMOLD" 'grep -F -- "${want:0:12}" >/dev/null && echo yes || echo no'
xmutant RB5b "only the last 12 characters of the H1 are compared" ax "$NMOLD" 'grep -F -- "${want: -12}" >/dev/null && echo yes || echo no'
xmutant RB5c "only the middle of the H1 is compared" ax "$NMOLD" 'grep -F -- "${want:6:12}" >/dev/null && echo yes || echo no'
xmutant RB5d "only the first word of the H1 is compared" ax "$NMOLD" 'grep -F -- "${want%% *}" >/dev/null && echo yes || echo no'
xmutant RB5e "only the last word of the H1 is compared" ax "$NMOLD" 'grep -F -- "${want##* }" >/dev/null && echo yes || echo no'
# --- axis: symlinks inside the root, the fence under a fenced root (R4-6, R4-11) ---
xmutant RA7a "find follows every symlink (-L, not -H)" symdir 'find -H "$root" -name' 'find -L "$root" -name'
xmutant RA7b "a symlinked .md counts as a document (-type l allowed)" symdir "-name '*.md' -type f -print0" "-name '*.md' \\( -type f -o -type l \\) -print0"
xmutant FR1 "the fence is matched against the absolute path (a root under a fenced name is emptied)" frt 'case "/${_p#"$root"/}" in' 'case "$_p" in'
# --- axis: a writer the extractor leaves behind, the per-extraction file (R4-3) ---
xmutant LW1 "one shared extractor-output file, never removed (the review's contamination)" left 'xf="$(mktemp -- "$needle_dir/extract.XXXXXX" 2>/dev/null)" || { echo 1; return 5; }' 'xf="$needle_dir/extract.out"' 'rm -f -- "$xf"' ':'
xmutant LW2 "the per-extraction file is made but never removed (the scratch grows)" left 'rm -f -- "$xf"' ':'
xmutant LW3 "a shared extractor-output file, removed after each read (no mktemp: the failure to make a file is never seen)" mkt 'xf="$(mktemp -- "$needle_dir/extract.XXXXXX" 2>/dev/null)" || { echo 1; return 5; }' 'xf="$needle_dir/extract.out"'
xmutant LW4 "a failure to make the extractor-output file is read as 'no text' (the case arm for status 5 is gone)" mkt '5) [ -n "$unm_scratch" ] || unm_scratch="no scratch file' '5) record_fail "$pdf" "PDF-EMPTY — no scratch file'
# --- axis: the scratch directory (R4-8, R4-9) ---
xmutant UM7 "the scratch directory takes the caller's umask (no private 0700)" umask 'umask 077; mkdir -- "$needle_dir" )' 'mkdir -- "$needle_dir" )'
xmutant UQ1 "a fixed scratch name: two runs sharing one TMPDIR collide" uniq 'needle_dir="${TMPDIR:-/tmp}/cmxdvv_needle.$$.${RANDOM}${RANDOM}"' 'needle_dir="${TMPDIR:-/tmp}/cmxdvv_needle.fixed"'
xmutant TP1 "no creation-time TERM flag: a TERM ends the shell before the mkdir child returns" termpre "trap 'term_seen=129' HUP; trap 'term_seen=130' INT; trap 'term_seen=143' TERM" ':'
# --- axis: --help and the printed path (R4-12, and the --help defect found in round 5) ---
xmutant HP1 "--help prints nothing (the header strip starts at line 1)" help "awk 'NR<=2 { next }" "awk 'NR<=99999 { next }"
xmutant NLL1 "a newline in a path is printed raw, over two lines" nlline 'local p="${1//$'"'"'\n'"'"'/\\n}" m="${2//$'"'"'\n'"'"'/\\n}"' 'local p="$1" m="$2"'
# --- documented EQUIVALENT (R4-13): RA8 ---
# n_seen counts the iterations of `for md in "${pairs_arr[@]}"`, total_md is the length of that same array, so n_seen <= total_md at the end
# of the loop on every path (it is incremented once per element and nothing else changes it): `-ge` and `-eq` accept the same states, and
# an early end of the loop (n_seen < total_md) is refused by both. No input, locale or stdin state separates them; the mutant must SURVIVE
# every cell under every locale and stdin state, or this claim is false.
equiv_mutant RA8 "the visited-count test uses -ge instead of -eq: n_seen can never exceed total_md (one increment per array element), so the two accept the same states" '[ "$n_seen" -eq "$total_md" ]' '[ "$n_seen" -ge "$total_md" ]'

echo
if [ "$FAILN" -eq 0 ]; then
    echo "  $PASSN/$PASSN cases GREEN ($SKIPN skipped-with-reason, never counted as passes) — the gate is pair-mutation-proven (§1.1)"
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
