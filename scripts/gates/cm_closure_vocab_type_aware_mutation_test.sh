#!/usr/bin/env bash
# cm_closure_vocab_type_aware_mutation_test.sh — paired §1.1 meta-test for
# cm_closure_vocab_type_aware.sh (CM-CLOSURE-VOCAB-TYPE-AWARE, §11.4.33).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.33 states this gate's paired mutation verbatim: "flips a Bug entry's
# status from `Fixed (→ Fixed.md)` to `Implemented (→ Fixed.md)` → gate FAILs".
# This harness proves that, plus the other ways the Status↔Type agreement can
# break, against REAL tracker files in a scratch tree (§11.4.289 — no doubles),
# and then re-runs every case against one-place mutant copies of the gate so a
# decorative check is caught.
#
# Cases (golden):
#   GG1 three compliant closures (Bug/Feature/Task)          -> exit 0
#   GG2 Bug closed as Implemented  (§11.4.33's own mutation) -> exit 1
#   GG3 Task closed as Fixed                                 -> exit 1
#   GG4 terminal Status with no **Type:**                    -> exit 1
#   GG5 Obsolete item, Type-agnostic by the three-row map    -> exit 0 (golden-FALSE)
#   GG6 neither tracker exists                               -> exit 3 (SKIP)
#   GG7 tracker with zero item headings                      -> exit 2 (BLIND)
#   GG8 mismatch planted in Issues.md, not Fixed.md          -> exit 1 (both walked)
#
# Paired mutations (one-place mutant copies):
#   GM0 identity control              -> every case unchanged
#   GM1 Bug→Implemented in the map    -> GG1 must be caught
#   GM2 violations not collected      -> GG2 must be caught
#   GM3 NO-TYPE ignored               -> GG4 must be caught
#   GM4 absent trackers exit 0        -> GG6 must be caught (absent ≠ PASS)
#   GM5 Issues.md never walked        -> GG8 must be caught
#   GM6 zero items treated as clean   -> GG7 must be caught
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_closure_vocab_type_aware_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   CM_CLOSURE_VOCAB_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M` and, on success,
#   `MUTATION PAIR VALID`.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   A private `mktemp -d` holding the fixture projects (removed on exit); the
#   real repository is never modified (§11.4.84). bash, python3, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.33, §11.4.15, §11.4.16, §11.4.201(1)/(6), §11.4.289,
#   §11.4.18 (guide: docs/scripts/cm_closure_vocab_type_aware.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CLOSURE_VOCAB_GATE_UNDER_TEST:-$HERE/cm_closure_vocab_type_aware.sh}"
for dep in python3 mktemp; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_closure_vocab_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

EXTRACTOR="$HERE/lib/issues_item_blocks.py"

emit_item() { # emit_item <id> <status> <type>
    echo "## $1 — fixture item"
    echo
    echo "**Status:** $2"
    if [ -n "$3" ]; then echo "**Type:** $3"; fi
    echo
}

# fixture <dir> <mode>
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d/scripts/gates/lib" "$d/docs"
    cp "$EXTRACTOR" "$d/scripts/gates/lib/issues_item_blocks.py" 2>/dev/null || true
    case "$mode" in
        no-tracker)
            printf '# nothing\n' > "$d/README.md"; return 0 ;;
        zero-items)
            printf '# Fixed\n\nNo closed items yet.\n\n## Counts by Type\n\n| Type | Count |\n|---|---|\n| Bug | 0 |\n' > "$d/docs/Fixed.md"
            return 0 ;;
        *) : ;;
    esac

    case "$mode" in
        clean)
            { echo '# Fixed'; echo
              emit_item CON-001 'Fixed (→ Fixed.md)'       Bug
              emit_item CON-002 'Implemented (→ Fixed.md)' Feature
              emit_item CON-003 'Completed (→ Fixed.md)'   Task
            } > "$d/docs/Fixed.md" ;;
        bug-implemented)
            { echo '# Fixed'; echo
              emit_item CON-001 'Implemented (→ Fixed.md)' Bug
            } > "$d/docs/Fixed.md" ;;
        task-fixed)
            { echo '# Fixed'; echo
              emit_item CON-001 'Fixed (→ Fixed.md)' Task
            } > "$d/docs/Fixed.md" ;;
        no-type)
            { echo '# Fixed'; echo
              emit_item CON-001 'Fixed (→ Fixed.md)' ''
            } > "$d/docs/Fixed.md" ;;
        obsolete)
            { echo '# Fixed'; echo
              emit_item CON-001 'Obsolete (→ Fixed.md)' Task
              emit_item CON-002 'Obsolete (→ Fixed.md)' Bug
            } > "$d/docs/Fixed.md" ;;
        mismatch-in-issues)
            { echo '# Fixed'; echo
              emit_item CON-001 'Completed (→ Fixed.md)' Task
            } > "$d/docs/Fixed.md"
            { echo '# Issues'; echo
              emit_item CON-002 'Implemented (→ Fixed.md)' Bug
            } > "$d/docs/Issues.md" ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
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
    expect GG1 0 clean                "$g"
    expect GG2 1 bug-implemented      "$g"
    expect GG3 1 task-fixed           "$g"
    expect GG4 1 no-type              "$g"
    expect GG5 0 obsolete             "$g"
    expect GG6 3 no-tracker           "$g"
    expect GG7 2 zero-items           "$g"
    expect GG8 1 mismatch-in-issues   "$g"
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
mutate GM1_map_bug_wrong '"Bug": "Fixed",' '"Bug": "Implemented",'
mutate GM2_violations_dropped \
    '            VIOLATION) VIOLATIONS="${VIOLATIONS}${rel}:${id} Type=${a} Status=${b% (→ Fixed.md)} (expected ${c}); " ;;' \
    '            VIOLATION) : ;;'
mutate GM3_no_type_ignored \
    '            NO-TYPE)   NOTYPES="${NOTYPES}${rel}:${id} Status=${b}; " ;;' \
    '            NO-TYPE)   : ;;'
mutate GM4_absent_tracker_passes \
    '[ "${#TRACKERS[@]}" -gt 0 ] || skip "' \
    '[ "${#TRACKERS[@]}" -ge 0 ] || skip "'
mutate GM5_issues_not_walked \
    '[ -f "$ROOT/$ISSUES" ] && TRACKERS+=("$ISSUES")' \
    '[ -f "$ROOT/$ISSUES" ] && [ "${WALK_ISSUES:-1}" = 0 ] && TRACKERS+=("$ISSUES")'
mutate GM6_zero_items_clean \
    '        || blind "the extractor returned nothing for ${rel} — zero extracted items is BLIND, never a clean tracker"' \
    '        || echo "[]" > "$json"'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
