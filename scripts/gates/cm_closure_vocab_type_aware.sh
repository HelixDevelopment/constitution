#!/usr/bin/env bash
# cm_closure_vocab_type_aware.sh — CM-CLOSURE-VOCAB-TYPE-AWARE gate (§11.4.33).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.33 binds the §11.4.15 lifecycle Status to the §11.4.16 Type: a closed
# item's terminal word MUST agree with its Type, from a closed three-row map:
#
#     Bug      -> Fixed (→ Fixed.md)
#     Feature  -> Implemented (→ Fixed.md)
#     Task     -> Completed (→ Fixed.md)
#
# The anchor names this gate and its mutation verbatim:
#
#   "Pre-build gate (recommended, per consuming project) `CM-CLOSURE-VOCAB-
#    TYPE-AWARE` walks every Fixed.md heading + every Issues.md heading whose
#    `**Status:**` is one of the three terminal values, and asserts the Status
#    value matches the item's `**Type:**` per the table. Paired mutation flips a
#    Bug entry's status from `Fixed (→ Fixed.md)` to `Implemented (→ Fixed.md)`
#    → gate FAILs."
#
# Checks:
#   C0 control needle — a synthetic two-item tracker (Bug→Fixed correct,
#      Bug→Implemented wrong) is run through the SAME checker first; if the
#      checker cannot see the planted mismatch, the gate is BLIND (exit 2).
#   C1 at least one tracker exists (none ⇒ SKIP 3, never PASS).
#   C2 the extractor yields at least one item; zero is BLIND (§11.4.201(6)).
#   C3 every type-bound terminal Status agrees with its Type.
#   C4 a type-bound terminal Status with NO Type is FAIL: the map cannot be
#      evaluated, and §11.4.16 requires a Type on every item.
#
# `Obsolete (→ Fixed.md)` is deliberately OUT of scope: §11.4.33's map has three
# rows only, so Obsolete is Type-agnostic and is counted, not judged.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves WORDING consistency between two closed vocabularies. It does
# not prove the closure was CORRECT (§11.4.115(F) verdicts + §11.4.146 custody
# own that), and it does not police items whose Status is non-terminal.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_closure_vocab_type_aware.sh [--root DIR] [--fixed RELPATH]
#                                  [--issues RELPATH] [--window N] [--quiet]
#     --fixed RELPATH   closed tracker (default docs/Fixed.md)
#     --issues RELPATH  open tracker (default docs/Issues.md)
#     --window N        non-blank lines scanned after each heading (default 8)
#     --quiet           suppress PASS lines
#     -h|--help         print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The two tracker Markdown files; the extractor
#   scripts/gates/lib/issues_item_blocks.py. No environment variable affects
#   the verdict.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, the terminal-status counts, then a summary.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle tracker lives in a `mktemp -d`,
#   removed on exit. bash, python3, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.33 (the anchor), §11.4.15 (status closed set), §11.4.16 (type closed
#   set — CM-ITEM-TYPE-TRACKING), §11.4.19 (Fixed.md column alignment),
#   §11.4.53/§11.4.12 (summary parity), §11.4.54 (ticket ids),
#   §11.4.201(1)/(6), §1.1 (paired mutation:
#   cm_closure_vocab_type_aware_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_closure_vocab_type_aware.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no tracker at all) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CLOSURE-VOCAB-TYPE-AWARE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
FIXED="docs/Fixed.md"
ISSUES="docs/Issues.md"
WINDOW=8
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --fixed) [ $# -ge 2 ] || { echo "${GATE}: --fixed needs a value" >&2; exit 64; }; FIXED="$2"; shift 2 ;;
        --issues) [ $# -ge 2 ] || { echo "${GATE}: --issues needs a value" >&2; exit 64; }; ISSUES="$2"; shift 2 ;;
        --window) [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
case "$WINDOW" in ''|*[!0-9]*) echo "${GATE}: --window must be a positive integer" >&2; exit 64 ;; esac
[ "$WINDOW" -ge 1 ] || { echo "${GATE}: --window must be >= 1" >&2; exit 64; }

EXTRACTOR="$ROOT/scripts/gates/lib/issues_item_blocks.py"
[ -f "$EXTRACTOR" ] || EXTRACTOR="$HERE/lib/issues_item_blocks.py"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"
[ -f "$EXTRACTOR" ] || blind "item-block extractor missing at scripts/gates/lib/issues_item_blocks.py"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_closure_vocab.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# checker <json-file> : one line per item that breaks the §11.4.33 map,
#                       plus one line per terminal item that is compliant.
#   verdict lines:  VIOLATION<TAB>id<TAB>type<TAB>status<TAB>expected
#                   NO-TYPE<TAB>id<TAB>status
#                   OK<TAB>id<TAB>type<TAB>status
#                   OBSOLETE<TAB>id<TAB>type<TAB>status
checker() {
    python3 - "$1" <<'PY'
import json, re, sys

MAP = {
    "Bug": "Fixed",
    "Feature": "Implemented",
    "Task": "Completed",
}
TERMINAL_RE = re.compile(r"^(Fixed|Implemented|Completed)\b")

with open(sys.argv[1], encoding="utf-8") as fh:
    items = json.load(fh)

for item in items:
    status = (item["fields"].get("Status") or "").strip()
    m = TERMINAL_RE.match(status)
    if not m:
        if status.startswith("Obsolete"):
            yield_ = ("OBSOLETE", item["id"], item["fields"].get("Type", ""), status)
            print("\t".join(yield_))
        continue
    word = m.group(1)
    item_type = (item["fields"].get("Type") or "").strip()
    if not item_type:
        print("\t".join(("NO-TYPE", item["id"], status)))
        continue
    expected = MAP.get(item_type)
    if expected is None:
        # A Type outside the §11.4.16 closed set cannot satisfy this map either;
        # CM-ITEM-TYPE-TRACKING names that defect, so report it here as well
        # rather than silently skipping the item.
        print("\t".join(("VIOLATION", item["id"], item_type, status, "one of Bug|Feature|Task")))
        continue
    if word == expected:
        print("\t".join(("OK", item["id"], item_type, status)))
    else:
        print("\t".join(("VIOLATION", item["id"], item_type, status, expected)))
PY
}

# ── C0: certify the checker on a synthetic tracker ─────────────────────────
NEEDLE="$WORK/needle_fixed.md"
{
    echo '# Fixed'
    echo
    echo '## NEED-001 — correct row'
    echo
    echo '**Status:** Fixed (→ Fixed.md)'
    echo '**Type:** Bug'
    echo
    echo '## NEED-002 — wrong row'
    echo
    echo '**Status:** Implemented (→ Fixed.md)'
    echo '**Type:** Bug'
} > "$NEEDLE"
needle_json="$WORK/needle.json"
python3 "$EXTRACTOR" --file "$NEEDLE" --window "$WINDOW" > "$needle_json" 2>/dev/null \
    || blind "the extractor returned nothing for a two-item sample"
needle_violation="$(checker "$needle_json" | awk -F'\t' '$1=="VIOLATION" {print $2}' | tr '\n' ' ')"
case "$(printf '%s' "$needle_violation" | tr -d '[:space:]')" in
    NEED-002) pass "C0 control needle: the checker flags the planted Bug→Implemented mismatch (NEED-002) and only it" ;;
    '') blind "the checker did not flag the planted Bug→Implemented mismatch — a null on the real trackers would be blindness, not compliance" ;;
    *)  blind "the checker reported '$needle_violation' for a sample whose only defect is NEED-002 — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: at least one tracker exists ────────────────────────────────────────
TRACKERS=()
[ -f "$ROOT/$FIXED" ] && TRACKERS+=("$FIXED")
[ -f "$ROOT/$ISSUES" ] && TRACKERS+=("$ISSUES")
[ "${#TRACKERS[@]}" -gt 0 ] || skip "neither ${FIXED} nor ${ISSUES} exists in this project — §11.4.33 binds a project's trackers, and this tree has none"
pass "C1 tracker(s) present: ${TRACKERS[*]}"

# ── C2..C4: judge every tracker ────────────────────────────────────────────
# The extractor's own exit code is the zero-items guard: it returns 1 when a
# tracker yields no item, so the loop below can never run on an empty set. An
# earlier `TOTAL_ITEMS -ge 1 || blind` guard was DEAD CODE — measured
# 2026-12-06: the §1.1 mutant that zeroed it survived, because the extract call
# had already blinded. Total counts are still reported in the summary.
TOTAL_ITEMS=0
VIOLATIONS=""
NOTYPES=""
OK_N=0
OBSOLETE_N=0
for rel in "${TRACKERS[@]}"; do
    json="$WORK/$(printf '%s' "$rel" | tr '/' '_').json"
    python3 "$EXTRACTOR" --file "$ROOT/$rel" --window "$WINDOW" > "$json" 2>/dev/null \
        || blind "the extractor returned nothing for ${rel} — zero extracted items is BLIND, never a clean tracker"
    n="$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))))' "$json" 2>/dev/null)" \
        || blind "cannot count the extracted items in ${rel}"
    TOTAL_ITEMS=$((TOTAL_ITEMS + n))
    while IFS=$'\t' read -r kind id a b c; do
        case "$kind" in
            VIOLATION) VIOLATIONS="${VIOLATIONS}${rel}:${id} Type=${a} Status=${b% (→ Fixed.md)} (expected ${c}); " ;;
            NO-TYPE)   NOTYPES="${NOTYPES}${rel}:${id} Status=${b}; " ;;
            OK)        OK_N=$((OK_N + 1)) ;;
            OBSOLETE)  OBSOLETE_N=$((OBSOLETE_N + 1)) ;;
            '') : ;;
            *) blind "the checker emitted an unparseable verdict '${kind}' — the instrument is broken, not the trackers" ;;
        esac
    done < <(checker "$json") || blind "the closure-vocabulary checker failed on ${rel}"
done

if [ -n "$NOTYPES" ]; then
    fail "C4 a type-bound terminal Status carries no **Type:** — the §11.4.33 map cannot be evaluated (§11.4.16 requires the Type): ${NOTYPES}"
else
    pass "C4 every closed item carries the **Type:** the §11.4.33 map needs"
fi

if [ -z "$VIOLATIONS" ]; then
    pass "C3 every type-bound terminal Status matches its Type (${OK_N} closed item(s) checked; ${OBSOLETE_N} Obsolete item(s) are Type-agnostic by the anchor's own three-row map)"
else
    fail "C3 a closed item's Status word disagrees with its Type (§11.4.33: Bug→Fixed, Feature→Implemented, Task→Completed): ${VIOLATIONS}"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${TOTAL_ITEMS} item(s) across ${TRACKERS[*]}; ${OK_N} terminal-status item(s) use the Type-appropriate closure word, ${OBSOLETE_N} Obsolete item(s) exempt"
exit 0
