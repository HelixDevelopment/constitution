#!/usr/bin/env bash
# cm_item_obsolete_details_mutation_test.sh — §1.1 paired mutation test for
# CM-ITEM-OBSOLETE-DETAILS.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves scripts/gates/cm_item_obsolete_details.sh CAN fail. Per D43 every
# mutation plants a REAL violation in a private scratch TREE holding a copy of
# the consumer's trackers; the consumer's documents are never edited. Per
# §11.4.201(1) a golden-FALSE scratch tree proves the gate does not refuse a
# clean tracker, and the absent-subject cases prove a vacuous reading is a SKIP,
# never a PASS (§11.4.201(6)).
#
# Cases: M0 the consumer trackers PASS · M1 golden-FALSE clean scratch tracker
#        PASS · M2 the details field removed from an obsolete item ⇒ FAIL ·
#        M3 a present but EMPTY details field ⇒ FAIL · M4 no obsolete item at
#        all ⇒ SKIP 3 · M5 no tracker at all ⇒ SKIP 3.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_item_obsolete_details_mutation_test.sh [--root DIR] [--quiet]
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate under test and the consumer's trackers (read-only, copied).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   One `✅`/`❌` line per case, then the §1.1 verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Writes only under a mktemp dir, removed on exit. bash, cp, python3.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.90, §11.4.201(1)/(6), §11.4.115(F), CM-ITEM-OBSOLETE-DETAILS,
#   docs/scripts/cm_item_obsolete_details.md, §11.4.18.
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 a case misbehaved · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_item_obsolete_details.sh"
ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "root not found: $ROOT" >&2; exit 2; }
[ -f "$GATE" ] || { echo "gate missing: $GATE" >&2; exit 2; }

TRACKERS="${CM_OBSOLETE_TRACKERS:-docs/Fixed.md docs/Issues.md}"
FIELD="${CM_OBSOLETE_FIELD:-**Obsolete-Details:**}"

FAILS=0
say() { [ "$QUIET" -eq 1 ] || echo "$@"; }
ok()  { say "✅ $1"; }
bad() { echo "❌ $1"; FAILS=$((FAILS + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_obsolete_mut.XXXXXX")" || { echo "cannot mkdir" >&2; exit 2; }
trap 'rm -rf -- "${WORK:?}"' EXIT

run_gate() {
    CM_OBSOLETE_ROOT="$1" CM_OBSOLETE_TRACKERS="$TRACKERS" CM_OBSOLETE_FIELD="$FIELD" \
        bash "$GATE" --root "$1" --trackers "$TRACKERS" --quiet >/dev/null 2>&1
    echo $?
}

make_tree() { # make_tree <name> ; copies every existing declared tracker
    local d="$WORK/$1" rel
    mkdir -p "$d"
    for rel in $TRACKERS; do
        if [ -f "$ROOT/$rel" ]; then
            mkdir -p "$d/$(dirname "$rel")"
            cp -- "$ROOT/$rel" "$d/$rel"
        fi
    done
    echo "$d"
}

rc=$(run_gate "$ROOT")
if [ "$rc" -eq 0 ]; then ok "M0 consumer trackers: gate PASSes (needle checker reachable)"
else bad "M0 consumer trackers returned ${rc}, expected 0"; fi

# A purpose-built clean tracker: exactly one obsolete item WITH details.
CLEAN="$WORK/clean"
mkdir -p "$CLEAN/$(dirname "docs/Fixed.md")"
cat > "$CLEAN/docs/Fixed.md" <<'CLEAN'
# Fixed

## §0.1. [T-001] clean obsolete item

**Status:** Obsolete (→ Fixed.md)
**Type:** Task
**Obsolete-Details:** removed with the retired tool; evidence: commit deadbee.
CLEAN
rc=$(CM_OBSOLETE_ROOT="$CLEAN" CM_OBSOLETE_TRACKERS="docs/Fixed.md" \
     bash "$GATE" --root "$CLEAN" --trackers "docs/Fixed.md" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" -eq 0 ]; then ok "M1 golden-FALSE: clean scratch tracker ⇒ exit 0 (no false refusal)"
else bad "M1 clean scratch tracker returned ${rc}, expected 0 (§11.4.201(1))"; fi

N="$WORK/mut_missing"
cp -r -- "$CLEAN" "$N"
python3 - "$N/docs/Fixed.md" <<'PY'
import sys
p = sys.argv[1]
lines = [l for l in open(p, encoding='utf-8').read().splitlines() if not l.startswith('**Obsolete-Details:**')]
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(CM_OBSOLETE_ROOT="$N" bash "$GATE" --root "$N" --trackers "docs/Fixed.md" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" -eq 1 ]; then ok "M2 MUTATION: the details field deleted from an obsolete item ⇒ exit 1"
else bad "M2 missing details returned ${rc}, expected 1 — that invariant is not load-bearing"; fi

N="$WORK/mut_empty"
cp -r -- "$CLEAN" "$N"
python3 - "$N/docs/Fixed.md" <<'PY'
import sys
p = sys.argv[1]
lines = []
for l in open(p, encoding='utf-8').read().splitlines():
    lines.append('**Obsolete-Details:**   ' if l.startswith('**Obsolete-Details:**') else l)
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
rc=$(CM_OBSOLETE_ROOT="$N" bash "$GATE" --root "$N" --trackers "docs/Fixed.md" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" -eq 1 ]; then ok "M3 MUTATION: a present but EMPTY details field ⇒ exit 1"
else bad "M3 empty details returned ${rc}, expected 1"; fi

N="$WORK/mut_no_obsolete"
mkdir -p "$N/docs"
cat > "$N/docs/Fixed.md" <<'NOOBS'
# Fixed

## §0.1. [T-002] a perfectly closed item

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
NOOBS
rc=$(CM_OBSOLETE_ROOT="$N" bash "$GATE" --root "$N" --trackers "docs/Fixed.md" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" -eq 3 ]; then ok "M4 absent subject: zero obsolete items ⇒ exit 3 (SKIP, never PASS)"
else bad "M4 zero obsolete items returned ${rc}, expected 3"; fi

N="$WORK/mut_no_tracker"; mkdir -p "$N"
rc=$(CM_OBSOLETE_ROOT="$N" bash "$GATE" --root "$N" --trackers "docs/Fixed.md" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" -eq 3 ]; then ok "M5 absent subject: no tracker at all ⇒ exit 3 (SKIP, never PASS)"
else bad "M5 no tracker returned ${rc}, expected 3"; fi

echo "── cm_item_obsolete_details_mutation_test: ${FAILS} misbehaving case(s)"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ §1.1 mutation verdict: CM-ITEM-OBSOLETE-DETAILS is unvalidated instrumentation"
    exit 1
fi
echo "✅ §1.1 mutation verdict: CM-ITEM-OBSOLETE-DETAILS fails on every planted violation and passes a clean tracker"
exit 0
