#!/usr/bin/env bash
# cm_item_type_tracking_mutation_test.sh — paired §1.1 meta-test for
# cm_item_type_tracking.sh (CM-ITEM-TYPE-TRACKING, §11.4.16).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.16 states this gate's paired mutation requirement verbatim ("Paired
# mutations in the project's meta-test prove neither gate is a bluff gate") and
# the §11.4.227(A) ledger requires every named gate to prove it CAN fail. This
# harness builds REAL trackers in a scratch tree (§11.4.289 — no doubles) and
# asserts the gate's verdict on each, then re-runs every case against one-place
# mutant copies of the gate so a decorative check is caught.
#
# Cases (golden):
#   GG1 conforming tracker + Type-column summary            -> exit 0
#   GG2 one item carries no **Type:** in the window         -> exit 1
#   GG3 **Type:** value outside the closed set              -> exit 1
#   GG4 **Type:** INFORMATIONAL (the anchor's own escape)   -> exit 0  (golden-FALSE)
#   GG5 no tracker in the project                           -> exit 3 (SKIP)
#   GG6 tracker with zero item headings                     -> exit 2 (BLIND)
#   GG7 summary lacking a Type COLUMN, carrying a data cell
#       whose value is literally "Type"                     -> exit 1  (carrier)
#   GG8 **Type:** nine non-blank lines below the heading    -> exit 1  (window)
#
# Paired mutations (one-place mutant copies):
#   GM0 identity control                 -> every case unchanged
#   GM1 C3 disabled                      -> GG2 must be caught
#   GM2 closed-set check disabled        -> GG3 must be caught
#   GM3 absent-tracker branch returns 0  -> GG5 must be caught (absent ≠ PASS)
#   GM4 zero items treated as clean      -> GG6 must be caught
#   GM5 C5 weakened to a whole-file grep -> GG7 must be caught (the carrier)
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_type_tracking_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   CM_ITEM_TYPE_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M` and, on success,
#   `MUTATION PAIR VALID`.
#
# ── Side-effects ───────────────────────────────────────────────────────────
#   A private `mktemp -d` holding the fixture projects (removed on exit). The
#   real repository is never modified (§11.4.84).
#
# ── Dependencies ───────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.16, §11.4.15, §11.4.33, §11.4.201(1)/(6)/(7)(a), §11.4.289,
#   §11.4.18 (guide: docs/scripts/cm_item_type_tracking.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_ITEM_TYPE_GATE_UNDER_TEST:-$HERE/cm_item_type_tracking.sh}"
for dep in python3 mktemp; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_type_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# The extractor the gate loads lives in the gate's own tree; every fixture gets
# a copy so an isolated --root still resolves it exactly as a consumer would.
EXTRACTOR="$HERE/lib/issues_item_blocks.py"

# item <id> <type-line-or-empty> [pad]
emit_item() { # emit_item <id> <type-line> [pad-lines]
    echo "## $1 — fixture item"
    echo
    echo "**Status:** Queued"
    if [ -n "$2" ]; then echo "$2"; fi
    echo "**Severity:** Low"
    local i=0
    while [ "$i" -lt "${3:-0}" ]; do echo "pad-$i"; i=$((i + 1)); done
    echo
}

# fixture <dir> <mode>
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d/scripts/gates/lib" "$d/docs"
    cp "$EXTRACTOR" "$d/scripts/gates/lib/issues_item_blocks.py" 2>/dev/null || true
    case "$mode" in
        no-tracker)
            printf '# nothing here\n' > "$d/README.md"
            return 0
            ;;
        zero-items)
            printf '# Issues\n\nNo items yet, only prose.\n\n## Counts by Type\n\n| Type | Count |\n|---|---|\n| Task | 0 |\n' > "$d/docs/Issues.md"
            return 0
            ;;
        *) : ;;
    esac

    local type2='**Type:** Task'
    case "$mode" in
        clean)            : ;;
        missing-type)     type2='' ;;
        bad-type)         type2='**Type:** Improvement' ;;
        informational)    type2='**Type:** INFORMATIONAL' ;;
        window|carrier-summary) : ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac

    if [ "$mode" = 'window' ]; then
        # The Type line sits 9 non-blank lines below the heading: one past the
        # §11.4.16 eight-line audit window.
        {
            echo '# Issues'
            echo
            echo '## CON-002 — window fixture'
            echo
            echo '**Status:** Queued'
            local i=0
            while [ "$i" -lt 9 ]; do echo "pad-$i"; i=$((i + 1)); done
            echo '**Type:** Task'
        } > "$d/docs/Issues.md"
    else
        {
            echo '# Issues'
            echo
            emit_item CON-001 '**Type:** Task'
            emit_item CON-002 "$type2"
            emit_item CON-003 '**Type:** Bug'
            echo 'Mid-prose mention of a heading: see ## CON-999 — not an item.'
        } > "$d/docs/Issues.md"
    fi

    if [ "$mode" = 'carrier-summary' ]; then
        # Header row has NO Type column; a DATA cell's value is literally "Type".
        printf '# Issues_Summary\n\n| ATM ID | Status | Description |\n|---|---|---|\n| CON-001 | Task | Type |\n' > "$d/docs/Issues_Summary.md"
    else
        printf '# Issues_Summary\n\n| ATM ID | Type | Status | Description |\n|---|---|---|---|\n| CON-001 | Task | Queued | x |\n' > "$d/docs/Issues_Summary.md"
    fi
    return 0
}

expect() { # expect <case-id> <expected-rc> <mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "${id}: fixture setup failed"; return; }
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} (${mode}) -> exit ${rc} as expected"
    else
        bad "${id} (${mode}) -> exit ${rc}, expected ${want} | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() {
    local g="$1"
    expect GG1 0 clean            "$g"
    expect GG2 1 missing-type     "$g"
    expect GG3 1 bad-type         "$g"
    expect GG4 0 informational    "$g"
    expect GG5 3 no-tracker       "$g"
    expect GG6 2 zero-items       "$g"
    expect GG7 1 carrier-summary  "$g"
    expect GG8 1 window           "$g"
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
        if [ "${mf:-0}" -eq 0 ]; then ok "GM0 identity control: an unmodified copy passes every case"
        else bad "GM0 identity control failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160))"; fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_type_presence_disabled \
    'MISSING="$(report_field "$ITEMS_JSON" Type)"' \
    'MISSING=""'
mutate GM2_closed_set_disabled \
    '        *) BAD_TYPE="${BAD_TYPE}${ln}:${id}=${val}; " ;;' \
    '        *) : ;;'
mutate GM3_absent_tracker_passes \
    '    skip "no $ISSUES in this project' \
    '    echo "absent tracker treated as clean"; exit 0; skip "no $ISSUES in this project'
mutate GM4_zero_items_clean \
    '[ "$ITEM_N" -ge 1 ] || blind "the extractor found zero items in ${ISSUES}"' \
    '[ "$ITEM_N" -ge 0 ] || blind "unreachable"'
mutate GM5_summary_grep_weakened \
    "    if python3 - \"\$SUMMARY_PATH\" <<'PY'" \
    "    if grep -q 'Type' \"\$SUMMARY_PATH\"; then :; elif python3 - \"\$SUMMARY_PATH\" <<'PY'"

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
