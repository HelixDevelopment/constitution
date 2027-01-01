#!/usr/bin/env bash
# cm_fixed_column_alignment_mutation_test.sh — §1.1 paired mutation test for
# CM-FIXED-COLUMN-ALIGNMENT.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves scripts/gates/cm_fixed_column_alignment.sh CAN fail, and that each of
# its five §11.4.19 invariants is load-bearing. Per D43 every mutation plants a
# REAL violation inside a private scratch TREE (a copy of the consumer's closed
# tracker, summary, exports, generator and wrapper), never by rewriting a
# document the gate reads in place. Per §11.4.201(1) a golden-FALSE case proves
# the gate does not refuse a clean tree.
#
# Cases: M0 unmutated tree PASSes · M1 golden-FALSE clean scratch PASS ·
#        M2 `**Type:**` removed from an item ⇒ FAIL · M3 `**Status:**` removed
#        ⇒ FAIL · M4 the `Type` column removed from the summary header ⇒ FAIL
#        · M5 an export deleted ⇒ FAIL · M6 an export backdated ⇒ FAIL ·
#        M7 no closed tracker ⇒ SKIP 3 · M8 zero item headings ⇒ BLIND 2.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_fixed_column_alignment_mutation_test.sh [--root DIR] [--quiet]
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate under test + the consumer's tracker/summary/exports/generator/
#   wrapper (read-only, copied into a mktemp tree). CM_FCA_* variables are
#   honoured by the gate and default to the same paths this test copies.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   One `✅`/`❌` line per case, then the §1.1 verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Writes only under a mktemp dir, removed on exit. bash, cp, touch, python3.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.19, §11.4.201(1)/(6), §11.4.115(F), CM-FIXED-COLUMN-ALIGNMENT,
#   docs/scripts/cm_fixed_column_alignment.md, §11.4.18.
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 a case misbehaved · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_fixed_column_alignment.sh"
ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "cm_fixed_column_alignment_mutation_test: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "root not found: $ROOT" >&2; exit 2; }
[ -f "$GATE" ] || { echo "gate missing: $GATE" >&2; exit 2; }

FIXED="${CM_FCA_FIXED:-docs/Fixed.md}"
SUMMARY="${CM_FCA_SUMMARY:-docs/Fixed_Summary.md}"
GENERATOR="${CM_FCA_GENERATOR:-scripts/testing/generate_summaries.sh,scripts/testing/generate_fixed_summary.sh,scripts/testing/generate_summaries.py}"
SYNC_WRAPPER="${CM_FCA_SYNC_WRAPPER:-scripts/testing/sync_issues_docs.sh}"
FORMATS="${CM_FCA_FORMATS:-html pdf}"

FAILS=0
say() { [ "$QUIET" -eq 1 ] || echo "$@"; }
ok()  { say "✅ $1"; }
bad() { echo "❌ $1"; FAILS=$((FAILS + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_fca_mut.XXXXXX")" || { echo "cannot mkdir" >&2; exit 2; }
trap 'rm -rf -- "${WORK:?}"' EXIT

# run_gate <tree> -> exit code
run_gate() {
    CM_FCA_ROOT="$1" CM_FCA_FIXED="$FIXED" CM_FCA_SUMMARY="$SUMMARY" \
    CM_FCA_GENERATOR="$GENERATOR" CM_FCA_SYNC_WRAPPER="$SYNC_WRAPPER" \
        bash "$GATE" --root "$1" --quiet >/dev/null 2>&1
    echo $?
}

# make_tree <name> -> path ; copies the four subject files plus wiring
make_tree() {
    local d="$WORK/$1" gen
    mkdir -p "$d/$(dirname "$FIXED")" "$d/$(dirname "$SUMMARY")" \
             "$d/$(dirname "$SYNC_WRAPPER")"
    cp -- "$ROOT/$FIXED" "$d/$FIXED"
    [ -f "$ROOT/$SUMMARY" ] && cp -- "$ROOT/$SUMMARY" "$d/$SUMMARY"
    for fmt in $FORMATS; do
        [ -f "$ROOT/${FIXED%.md}.$fmt" ] && cp -- "$ROOT/${FIXED%.md}.$fmt" "$d/${FIXED%.md}.$fmt"
        [ -f "$ROOT/${SUMMARY%.md}.$fmt" ] && cp -- "$ROOT/${SUMMARY%.md}.$fmt" "$d/${SUMMARY%.md}.$fmt"
    done
    [ -f "$ROOT/$SYNC_WRAPPER" ] && cp -- "$ROOT/$SYNC_WRAPPER" "$d/$SYNC_WRAPPER"
    IFS=',' read -r -a cands <<< "$GENERATOR"
    for cand in "${cands[@]}"; do
        cand="${cand# }"; cand="${cand% }"
        if [ -f "$ROOT/$cand" ]; then
            mkdir -p "$d/$(dirname "$cand")"; cp -- "$ROOT/$cand" "$d/$cand"; break
        fi
    done
    # Export-mtime ordering is a property of HOW the files reached the disk, not of their content: a fresh clone or
    # checkout writes them in arbitrary order, so a render can be older than its Markdown with no defect in either. The
    # copy therefore starts from a normalised, honest "render produced after its Markdown" state (touch, scratch tree
    # only; the consumer tree is never written). Cases that need a stale/absent render plant it AFTER this (M5, M6).
    for fmt in $FORMATS; do
        [ -f "$d/${FIXED%.md}.$fmt" ] && touch -- "$d/${FIXED%.md}.$fmt"
        [ -f "$d/${SUMMARY%.md}.$fmt" ] && touch -- "$d/${SUMMARY%.md}.$fmt"
    done
    echo "$d"
}

# M0 judges the CONTENT of the consumer's real tracker and exports (needles reachable, no violation in real files) on a
# scratch copy whose export mtimes are normalised. Running the gate on the live checkout made M0 depend on checkout mtime
# order and failed in every fresh clone (triage batch B1); a real mtime defect of the live tree is still caught by the
# gate run itself on the live tree (pre-build sweep), which this test does not replace.
M0T="$(make_tree m0_consumer_copy)"
rc=$(run_gate "$M0T")
if [ "$rc" -eq 0 ]; then ok "M0 unmutated consumer content (scratch copy, export mtimes normalised): gate PASSes (needles reachable)"
else bad "M0 unmutated consumer content returned ${rc}, expected 0"; fi

T="$(make_tree clean)"
rc=$(run_gate "$T")
if [ "$rc" -eq 0 ]; then ok "M1 golden-FALSE: clean scratch tree ⇒ exit 0 (no false refusal)"
else bad "M1 clean scratch tree returned ${rc}, expected 0 (§11.4.201(1))"; fi

for spec in "type:^\\*\\*Type:\\*\\*" "status:^\\*\\*Status:\\*\\*"; do
    kind="${spec%%:*}"; pattern="${spec#*:}"
    N="$(make_tree "mut_${kind}")"
    python3 - "$N/$FIXED" "$pattern" <<'PY'
import sys, re
path, pattern = sys.argv[1], sys.argv[2]
lines = open(path, encoding='utf-8').read().splitlines()
for i, l in enumerate(lines):
    if re.match(pattern, l):
        lines[i] = ''
        break
open(path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
    rc=$(run_gate "$N")
    if [ "$rc" -eq 1 ]; then ok "M2/M3 MUTATION: the ${kind} field removed from an item ⇒ exit 1"
    else bad "M2/M3 ${kind} removed returned ${rc}, expected 1 — that invariant is not load-bearing"; fi
done

N="$(make_tree mut_column)"
python3 - "$N/$SUMMARY" <<'PY'
import sys
path = sys.argv[1]
lines = open(path, encoding='utf-8').read().splitlines()
for i, l in enumerate(lines):
    if l.startswith('|'):
        cells = [c for c in l.split('|')]
        out = []
        dropped = False
        for c in cells:
            if not dropped and c.strip() == 'Type':
                dropped = True
                continue
            out.append(c)
        lines[i] = '|'.join(out)
        break
open(path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(run_gate "$N")
if [ "$rc" -eq 1 ]; then ok "M4 MUTATION: the Type column removed from the summary header ⇒ exit 1"
else bad "M4 column removal returned ${rc}, expected 1"; fi

N="$(make_tree mut_export_missing)"
for fmt in $FORMATS; do rm -f -- "$N/${SUMMARY%.md}.$fmt"; break; done
rc=$(run_gate "$N")
if [ "$rc" -eq 1 ]; then ok "M5 MUTATION: a summary export deleted ⇒ exit 1"
else bad "M5 deleted export returned ${rc}, expected 1"; fi

N="$(make_tree mut_export_stale)"
first_fmt=""
for fmt in $FORMATS; do first_fmt="$fmt"; break; done
if [ -n "$first_fmt" ] && [ -f "$N/${FIXED%.md}.$first_fmt" ]; then
    touch -d '2000-01-01T00:00:00Z' "$N/${FIXED%.md}.$first_fmt" 2>/dev/null || true
fi
rc=$(run_gate "$N")
if [ "$rc" -eq 1 ]; then ok "M6 MUTATION: a backdated export ⇒ exit 1 (stale export, §11.4.60 parity)"
else bad "M6 backdated export returned ${rc}, expected 1"; fi

N="$WORK/absent"; mkdir -p "$N"
rc=$(run_gate "$N")
if [ "$rc" -eq 3 ]; then ok "M7 absent subject: no closed tracker ⇒ exit 3 (SKIP, never PASS)"
else bad "M7 absent tracker returned ${rc}, expected 3"; fi

N="$(make_tree blind)"
printf '# Fixed\n\nno item headings\n' > "$N/$FIXED"
rc=$(run_gate "$N")
if [ "$rc" -eq 2 ]; then ok "M8 BLIND: zero item headings ⇒ exit 2 (never PASS)"
else bad "M8 zero headings returned ${rc}, expected 2"; fi

echo "── cm_fixed_column_alignment_mutation_test: ${FAILS} misbehaving case(s)"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ §1.1 mutation verdict: CM-FIXED-COLUMN-ALIGNMENT is unvalidated instrumentation"
    exit 1
fi
echo "✅ §1.1 mutation verdict: CM-FIXED-COLUMN-ALIGNMENT fails on every planted violation and passes a clean tree"
exit 0
