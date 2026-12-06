#!/usr/bin/env bash
# cm_status_summary_exists_for_every_status_mutation_test.sh — paired §1.1
# meta-test for cm_status_summary_exists_for_every_status.sh
# (CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS, §11.4.56).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §11.4.56 states this gate's paired mutation verbatim: "Delete a
# Status_Summary.md → `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` FAILs." This
# harness proves that, plus every other way the companion set can be incomplete
# or stale, against REAL files in a scratch tree (§11.4.289 — no doubles), then
# re-runs every case against one-place mutant copies so a decorative check is
# caught.
#
# Cases (golden):
#   GG1 complete trio, summary ≥ source                        -> exit 0
#   GG2 Status.md without Status_Summary.md                    -> exit 1
#   GG3 companion markdown present, .html missing              -> exit 1
#   GG4 companion markdown present, .pdf missing               -> exit 1
#   GG5 summary older than Status.md beyond the tolerance      -> exit 1
#   GG6 summary older but WITHIN the --tolerance window         -> exit 0 (golden-FALSE)
#   GG7 no Status.md in scope at all                            -> exit 3 (SKIP)
#   GG8 one complete integration + one bare integration         -> exit 1
#
# Paired mutations (one-place mutant copies):
#   GM0 identity control           -> every case unchanged
#   GM1 html check disabled        -> GG3 must be caught
#   GM2 pdf check disabled         -> GG4 must be caught
#   GM3 mtime check disabled       -> GG5 must be caught
#   GM4 absent-scope branch exits 0 -> GG7 must be caught (absent ≠ PASS)
#   GM5 complaints never collected -> GG2 must be caught
#   GM6 \$base prefix dropped       -> GG1 must be caught (the REAL regression this
#                                     gate shipped and the control needle caught
#                                     during construction: a relative -f test
#                                     resolved against $PWD, not the root)
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_status_summary_exists_for_every_status_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   CM_STATUS_SUMMARY_GATE_UNDER_TEST  optional gate-path override (mutants only).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M` and, on success,
#   `MUTATION PAIR VALID`.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   A private `mktemp -d` holding the fixtures (removed on exit); the real
#   repository is never modified (§11.4.84). bash, touch, stat, python3, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.56, §11.4.45, §11.4.12, §11.4.53, §11.4.201(1)/(7)(b),
#   §11.4.289, §11.4.18 (guide:
#   docs/scripts/cm_status_summary_exists_for_every_status.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_STATUS_SUMMARY_GATE_UNDER_TEST:-$HERE/cm_status_summary_exists_for_every_status.sh}"
for dep in python3 mktemp touch stat; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_status_summary_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# complete_trio <dir> [summary-age-seconds]  : Status.md now, companions later
complete_trio() {
    local d="$1" age="${2:-0}"
    mkdir -p "$d"
    printf '# Integration — Status\n\nbody\n' > "$d/Status.md"
    printf '# Integration — Status Summary\n\nPage 1\n' > "$d/Status_Summary.md"
    printf '<html>summary</html>\n' > "$d/Status_Summary.html"
    printf '%%PDF-1.4 summary\n' > "$d/Status_Summary.pdf"
    if [ "$age" -gt 0 ]; then
        # Age ONLY the summary markdown: Status.md stays at now.
        touch -d "@$(( $(date +%s) - age ))" "$d/Status_Summary.md"
    fi
}

# fixture <dir> <mode>
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d/docs"
    case "$mode" in
        complete)         complete_trio "$d/docs/alpha" 0 ;;
        missing-md)
            complete_trio "$d/docs/alpha" 0
            rm -f "$d/docs/alpha/Status_Summary.md" ;;
        missing-html)
            complete_trio "$d/docs/alpha" 0
            rm -f "$d/docs/alpha/Status_Summary.html" ;;
        missing-pdf)
            complete_trio "$d/docs/alpha" 0
            rm -f "$d/docs/alpha/Status_Summary.pdf" ;;
        stale)
            complete_trio "$d/docs/alpha" 3600 ;;
        stale-within-tolerance)
            complete_trio "$d/docs/alpha" 60 ;;
        no-status)
            printf '# nothing\n' > "$d/docs/README.md" ;;
        one-bare)
            complete_trio "$d/docs/alpha" 0
            mkdir -p "$d/docs/beta"
            printf '# Beta — Status\n\nbody\n' > "$d/docs/beta/Status.md" ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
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
}

run_cases() {
    local g="$1"
    expect GG1 0 complete                "$g"
    expect GG2 1 missing-md              "$g"
    expect GG3 1 missing-html            "$g"
    expect GG4 1 missing-pdf             "$g"
    expect GG5 1 stale                   "$g"
    expect GG6 0 stale-within-tolerance  "$g" --tolerance 120
    expect GG7 3 no-status               "$g"
    expect GG8 1 one-bare                "$g"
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
mutate GM1_html_check_disabled \
    '[ -f "$base/$dir/Status_Summary.html" ] || complain "$rel: no sibling Status_Summary.html"' \
    ': # html check disabled by the mutation harness'
mutate GM2_pdf_check_disabled \
    '[ -f "$base/$dir/Status_Summary.pdf" ] || complain "$rel: no sibling Status_Summary.pdf"' \
    ': # pdf check disabled by the mutation harness'
mutate GM3_mtime_check_disabled \
    'if [ "$((mtime_summary + TOLERANCE))" -lt "$mtime_status" ]; then' \
    'if [ 0 -eq 1 ]; then'
mutate GM4_absent_scope_passes \
    '    skip "no Status.md under ${SCOPE}/' \
    '    echo "absent scope treated as clean"; exit 0; skip "no Status.md under ${SCOPE}/'
mutate GM5_complaints_dropped \
    '|| { complain "$rel: no sibling Status_Summary.md"; return 0; }' \
    '|| { :; return 0; }'
mutate GM6_base_prefix_dropped \
    '    [ -f "$base/$dir/Status_Summary.html" ] || complain' \
    '    [ -f "$dir/Status_Summary.html" ] || complain'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
