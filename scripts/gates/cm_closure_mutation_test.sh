#!/usr/bin/env bash
# cm_closure_mutation_test.sh — §1.1 paired mutation test for CM-CLOSURE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves that scripts/gates/cm_closure.sh CAN fail, and that its non-PASS
# outcomes are the RIGHT ones. Per §1.1 a gate without a mutation that makes it
# FAIL is a bluff gate; per D43 the mutation plants a REAL violation in a
# scratch TREE (a private copy of the consumer's trackers), never by rewriting a
# document the gate reads. Per §11.4.201(1) the test also plants a golden-FALSE
# case (a clean tree must NOT fire) so the gate is proven neither blind nor
# permanently refusing.
#
# Cases:
#   M0 control needle reachability: the gate's own C0 needle must pass in the
#      unmutated tree (if it cannot, every later FAIL is meaningless).
#   M1 GOLDEN-FALSE: a scratch tree with two clean trackers ⇒ exit 0.
#   M2 MUTATION A: one item's Status changed to an out-of-set word ⇒ exit 1.
#   M3 MUTATION B: a terminal Status planted on the OPEN tracker ⇒ exit 1.
#   M4 MUTATION C: every **Status:** line stripped from one item ⇒ exit 1.
#   M5 ABSENT SUBJECT: a tree with neither tracker ⇒ exit 3 (SKIP, never PASS).
#   M6 BLIND: trackers that parse to zero item headings ⇒ exit 2 (never PASS).
#   M7 USAGE: an unknown argument ⇒ exit 64.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_closure_mutation_test.sh [--root DIR] [--quiet]
#     --root DIR  consumer project root (default: the tree above this script)
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate under test and the consumer's trackers (read-only; copied into a
#   mktemp tree). Environment variables CM_CLOSURE_ISSUES / CM_CLOSURE_FIXED /
#   CM_CLOSURE_OPEN_SET / CM_CLOSURE_CLOSED_SET are honoured by the gate.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   One line per case (`✅` / `❌`), then a summary and the §1.1 verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Writes only under a mktemp dir, removed on exit. bash, cp, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.201(1)/(6), §11.4.115(F), CM-CLOSURE gate,
#   docs/scripts/cm_closure.md, §11.4.18 (script documentation mandate).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one case misbehaved · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_closure.sh"
ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "cm_closure_mutation_test: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "cm_closure_mutation_test: root not found: $ROOT" >&2; exit 2; }
[ -f "$GATE" ] || { echo "cm_closure_mutation_test: gate missing: $GATE" >&2; exit 2; }

ISSUES_REL="${CM_CLOSURE_ISSUES:-docs/Issues.md}"
FIXED_REL="${CM_CLOSURE_FIXED:-docs/Fixed.md}"

FAILS=0
say() { [ "$QUIET" -eq 1 ] || echo "$@"; }
ok()   { say "✅ $1"; }
bad()  { echo "❌ $1"; FAILS=$((FAILS + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_closure_mut.XXXXXX")" || { echo "cannot mkdir" >&2; exit 2; }
trap 'rm -rf -- "${WORK:?}"' EXIT

# run_gate <tree> [extra args...]  -> prints exit code
run_gate() {
    local tree="$1"; shift
    CM_CLOSURE_ROOT="$tree" CM_CLOSURE_ISSUES="$ISSUES_REL" CM_CLOSURE_FIXED="$FIXED_REL" \
        bash "$GATE" --root "$tree" --quiet "$@" >/dev/null 2>&1
    echo $?
}

make_tree() { # make_tree <name> -> path ; copies both trackers from the consumer
    local d="$WORK/$1"
    mkdir -p "$d/$(dirname "$ISSUES_REL")" "$d/$(dirname "$FIXED_REL")"
    cp -- "$ROOT/$ISSUES_REL" "$d/$ISSUES_REL"
    cp -- "$ROOT/$FIXED_REL" "$d/$FIXED_REL"
    echo "$d"
}

# ── M0 control needle reachability on the unmutated consumer tree ──────────
rc=$(run_gate "$ROOT")
if [ "$rc" -eq 0 ]; then ok "M0 unmutated consumer tree: gate PASSes (control needle reachable)"
else bad "M0 unmutated tree returned ${rc}, expected 0 — the gate cannot pass, so later mutations prove nothing"; fi

# ── M1 golden-FALSE: a clean scratch tree must NOT fire ────────────────────
T1="$(make_tree clean)"
rc=$(run_gate "$T1")
if [ "$rc" -eq 0 ]; then ok "M1 golden-FALSE: clean scratch tree ⇒ exit 0 (no false refusal)"
else bad "M1 clean scratch tree returned ${rc}, expected 0 (§11.4.201(1) false-positive refusal)"; fi

# ── M2 mutation A: out-of-set Status word in a scratch tree ────────────────
T2="$(make_tree mut_out_of_set)"
python3 - "$T2/$FIXED_REL" <<'PY'
import re, sys
p = sys.argv[1]
lines = open(p, encoding='utf-8').read().splitlines()
for i, l in enumerate(lines):
    if l.startswith('**Status:**'):
        lines[i] = '**Status:** Shipped-and-forgotten'
        break
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(run_gate "$T2")
if [ "$rc" -eq 1 ]; then ok "M2 MUTATION: an out-of-set Status word ⇒ exit 1 (gate CAN fail)"
else bad "M2 out-of-set Status returned ${rc}, expected 1 — the gate is a bluff (§1.1)"; fi

# ── M3 mutation B: terminal Status planted on the OPEN tracker ─────────────
T3="$(make_tree mut_terminal_on_open)"
python3 - "$T3/$ISSUES_REL" <<'PY'
import sys
p = sys.argv[1]
lines = open(p, encoding='utf-8').read().splitlines()
for i, l in enumerate(lines):
    if l.startswith('**Status:**'):
        lines[i] = '**Status:** Completed (→ Fixed.md)'
        break
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(run_gate "$T3")
if [ "$rc" -eq 1 ]; then ok "M3 MUTATION: a terminal Status on the open tracker ⇒ exit 1 (§11.4.19 atomic closure)"
else bad "M3 terminal-on-open returned ${rc}, expected 1"; fi

# ── M4 mutation C: Status stripped from one item ──────────────────────────
T4="$(make_tree mut_missing_status)"
python3 - "$T4/$FIXED_REL" <<'PY'
import sys
p = sys.argv[1]
lines = open(p, encoding='utf-8').read().splitlines()
for i, l in enumerate(lines):
    if l.startswith('**Status:**'):
        lines[i] = ''
        break
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(run_gate "$T4")
if [ "$rc" -eq 1 ]; then ok "M4 MUTATION: a stripped Status ⇒ exit 1 (missing is un-classifiable)"
else bad "M4 stripped Status returned ${rc}, expected 1"; fi

# ── M5 absent subject ⇒ SKIP 3 ─────────────────────────────────────────────
T5="$WORK/absent"
mkdir -p "$T5"
rc=$(run_gate "$T5")
if [ "$rc" -eq 3 ]; then ok "M5 absent subject: neither tracker ⇒ exit 3 (SKIP, never PASS)"
else bad "M5 absent subject returned ${rc}, expected 3"; fi

# ── M6 zero item headings ⇒ BLIND 2 ───────────────────────────────────────
T6="$WORK/blind"
mkdir -p "$T6/$(dirname "$ISSUES_REL")" "$T6/$(dirname "$FIXED_REL")"
printf '# Issues\n\nno item headings here\n' > "$T6/$ISSUES_REL"
printf '# Fixed\n\nno item headings here\n' > "$T6/$FIXED_REL"
rc=$(run_gate "$T6")
if [ "$rc" -eq 2 ]; then ok "M6 BLIND: zero item headings ⇒ exit 2 (empty extraction is never PASS)"
else bad "M6 zero headings returned ${rc}, expected 2"; fi

# ── M7 usage ⇒ 64 ─────────────────────────────────────────────────────────
CM_CLOSURE_ROOT="$ROOT" bash "$GATE" --not-a-flag >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 64 ]; then ok "M7 usage: unknown argument ⇒ exit 64"
else bad "M7 unknown argument returned ${rc}, expected 64"; fi

echo "── cm_closure_mutation_test: ${FAILS} misbehaving case(s)"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ §1.1 mutation verdict: the CM-CLOSURE gate is unvalidated instrumentation"
    exit 1
fi
echo "✅ §1.1 mutation verdict: CM-CLOSURE fails on every planted violation and passes a clean tree"
exit 0
