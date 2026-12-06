#!/usr/bin/env bash
# cm_item_reopened_details_mutation_test.sh — paired §1.1 meta-test for
# cm_item_reopened_details.sh (CM-ITEM-REOPENED-DETAILS, §11.4.34).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.34 makes a `Reopened` item's attribution mandatory ("A `Reopened` entry
# without `**Reopened-Details:**` is a §11.4.34 violation"). This harness builds
# REAL trackers in a scratch tree (§11.4.289 — no doubles), asserts the gate's
# verdict on each, and re-runs every case against one-place mutant copies so a
# decorative check is caught — in BOTH directions: a mutant that stops failing a
# real violation, and a mutant that fails a legitimate shape (the §11.4.201(1)
# false-positive guard).
#
# Cases (golden):
#   GG1 compliant reopen (By/On/Reason/Evidence)             -> exit 0
#   GG2 reopen with no **Reopened-Details:**                 -> exit 1
#   GG3 details missing the By: sub-fact                     -> exit 1
#   GG4 details with By: Robot (not AI|User)                 -> exit 1
#   GG5 details with On: 4 Dec 2026 (not ISO YYYY-MM-DD)     -> exit 1
#   GG6 details missing Evidence:                            -> exit 1
#   GG7 no Reopened item at all                              -> exit 0 (golden-FALSE)
#   GG8 no tracker in the project                            -> exit 3 (SKIP)
#   GG9 tracker with zero item headings                      -> exit 2 (BLIND)
#  GG10 --warn-only on a bare reopen                         -> exit 0 with WARN
#  GG11 Reason: free text outside the closed vocabulary      -> exit 0 (golden-FALSE)
#
# Paired mutations (one-place mutant copies):
#   GM0 identity control            -> every case unchanged
#   GM1 details presence disabled   -> GG2 must be caught
#   GM2 sub-fact validation disabled-> GG3/GG4/GG5/GG6 must be caught
#   GM3 absent tracker passes       -> GG8 must be caught (absent ≠ PASS)
#   GM4 zero items treated as clean -> GG9 must be caught
#   GM5 --warn-only ignored         -> GG10 must be caught (hardened verdict must differ)
#   GM6 free-text reason rejected   -> GG11 must be caught (over-strict = false refusal)
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_reopened_details_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   CM_REOPENED_GATE_UNDER_TEST  optional gate-path override (mutants only).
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
#   §1.1, §11.4.34, §11.4.21, §11.4.7, §11.4.15, §11.4.201(1)/(6)/, §11.4.289,
#   §11.4.18 (guide: docs/scripts/cm_item_reopened_details.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_REOPENED_GATE_UNDER_TEST:-$HERE/cm_item_reopened_details.sh}"
for dep in python3 mktemp; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_reopened_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

EXTRACTOR="$HERE/lib/issues_item_blocks.py"
GOOD_DETAILS='**Reopened-Details:** By: AI On: 2026-12-04 Reason: test-failed Evidence: docs/qa/needle.log'

# reopen_item <id> <details-line-or-empty>
reopen_item() {
    echo "## $1 — fixture reopen"
    echo
    echo '**Status:** Reopened'
    echo '**Type:** Bug'
    if [ -n "$2" ]; then echo "$2"; fi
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
            printf '# Issues\n\nNo items.\n\n## Counts by Type\n\n| Type | Count |\n|---|---|\n| Bug | 0 |\n' > "$d/docs/Issues.md"
            return 0 ;;
        no-reopen)
            { echo '# Issues'; echo
              echo '## CON-001 — open item'; echo
              echo '**Status:** Queued'; echo '**Type:** Task'; echo
            } > "$d/docs/Issues.md"
            return 0 ;;
        complete)
            { echo '# Issues'; echo; reopen_item CON-001 "$GOOD_DETAILS"; } > "$d/docs/Issues.md" ;;
        bare)
            { echo '# Issues'; echo; reopen_item CON-001 ''; } > "$d/docs/Issues.md" ;;
        missing-by)
            { echo '# Issues'; echo; reopen_item CON-001 '**Reopened-Details:** On: 2026-12-04 Reason: test-failed Evidence: docs/qa/x.log'; } > "$d/docs/Issues.md" ;;
        bad-by)
            { echo '# Issues'; echo; reopen_item CON-001 '**Reopened-Details:** By: Robot On: 2026-12-04 Reason: test-failed Evidence: docs/qa/x.log'; } > "$d/docs/Issues.md" ;;
        bad-date)
            { echo '# Issues'; echo; reopen_item CON-001 '**Reopened-Details:** By: AI On: 4 Dec 2026 Reason: test-failed Evidence: docs/qa/x.log'; } > "$d/docs/Issues.md" ;;
        missing-evidence)
            { echo '# Issues'; echo; reopen_item CON-001 '**Reopened-Details:** By: AI On: 2026-12-04 Reason: test-failed'; } > "$d/docs/Issues.md" ;;
        free-text-reason)
            { echo '# Issues'; echo; reopen_item CON-001 '**Reopened-Details:** By: User On: 2026-12-04 Reason: operator saw the widget freeze Evidence: ops report 2026-12-04'; } > "$d/docs/Issues.md" ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
    return 0
}

expect() { # expect <case-id> <expected-rc> <mode> <gate> [extra-args...]
    local id="$1" want="$2" mode="$3" gate="$4"; shift 4
    local d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "${id}: fixture setup failed"; return; }
    out="$(bash "$gate" --root "$d" --quiet "$@" 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} (${mode}) -> exit ${rc} as expected"
    else
        bad "${id} (${mode}) -> exit ${rc}, expected ${want} | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
    if [ "$mode" = 'bare' ] && [ "$want" -eq 0 ]; then
        case "$out" in
            *WARN*) ok "${id} --warn-only emitted a WARN line (a skip would have been silent)" ;;
            *) bad "${id} --warn-only reported exit 0 with no WARN line — the deferral must stay visible" ;;
        esac
    fi
}

run_cases() {
    local g="$1"
    expect GG1  0 complete            "$g"
    expect GG2  1 bare                "$g"
    expect GG3  1 missing-by          "$g"
    expect GG4  1 bad-by              "$g"
    expect GG5  1 bad-date            "$g"
    expect GG6  1 missing-evidence    "$g"
    expect GG7  0 no-reopen           "$g"
    expect GG8  3 no-tracker          "$g"
    expect GG9  2 zero-items          "$g"
    expect GG10 0 bare                "$g" --warn-only
    expect GG11 0 free-text-reason    "$g"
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
mutate GM1_details_presence_disabled \
    '    details = item["fields"].get("Reopened-Details")' \
    '    details = "By: AI On: 2026-01-01 Reason: test-failed Evidence: bypass"'
mutate GM2_subfact_validation_disabled \
    '    if missing:' \
    '    if False:'
mutate GM3_absent_tracker_passes \
    '[ "${#TRACKERS[@]}" -gt 0 ] || skip "' \
    '[ "${#TRACKERS[@]}" -ge 0 ] || skip "'
mutate GM4_zero_items_clean \
    '        || blind "the extractor returned nothing for ${rel} — zero extracted items is BLIND, never a clean tracker"' \
    '        || echo "[]" > "$json"'
mutate GM5_warn_only_ignored \
    '    if [ "$WARN_ONLY" -eq 1 ]; then' \
    '    if [ "$WARN_ONLY" -eq 2 ]; then'
mutate GM6_free_text_reason_rejected \
    '                note "${rel}:${id} Reason='"'"'${extra}'"'"' is outside the §11.4.34 closed vocabulary — permitted as free text by the anchor, reported for the review to judge" ;;' \
    '                OFFENDERS="${OFFENDERS}${rel}:${id} free-text Reason rejected; " ;;'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
