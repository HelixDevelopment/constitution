#!/usr/bin/env bash
# cm_crash_free_release_gate_mutation_test.sh — paired §1.1 meta-test for
# cm_crash_free_release_gate.sh (CM-CRASH-FREE-RELEASE-GATE, §11.4.260(B)(2)).
#
# ── Purpose and mutation class ──────────────────────────────────────────────
# Proves the gate is REAL in BOTH polarities. The condition §11.4.260(B)(2)
# mandates is a property of the CONSUMER's declared crash-free release config,
# so each case builds a scratch PROJECT ROOT holding its own config TSV and asks
# the gate to judge that root — the declared input IS the mandated subject, not a
# proxy for some other state (docs/research/root_cause_mistake_pattern.md §3.2).
#
# The two SKIP cases carry the "never PASS on absence" rule: this repository
# ships no crash-reporting channel, so an undeclared config MUST yield exit 3.
# GM4 and GM5 are the mutants that prove the SKIPs are load-bearing.
#
# Cases:
#   G1 complete, un-softened, cited config              -> exit 0
#   G2 no config declared at all                        -> exit 3 (SKIP, not PASS)
#   G3 new_signature_blocks=no (a SOFTENED gate)        -> exit 1
#   G4 calibration_record absent (an invented number)   -> exit 1
#   G5 non-numeric threshold_pct                        -> exit 1
#   G6 config present with zero declared keys           -> exit 3 (SKIP)
#
# Paired mutations (one-place mutant COPIES; the real file is never edited):
#   GM0 identity control           — an unmodified copy passes every case
#   GM1 softened-gate arm pinned   — G3 must be caught
#   GM2 calibration check off      — G4 must be caught
#   GM3 schema check off           — G5 must be caught
#   GM4 absent-config SKIP -> PASS — G2 must be caught
#   GM5 zero-keys SKIP -> PASS     — G6 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_crash_free_release_gate_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_CRASHFREE_GATE_UNDER_TEST  optional gate-path override (the harness sets
#   it for mutants; it never affects the real gate's verdict logic).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` with throwaway project roots (removed on exit).
#   Read-only w.r.t. the real repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.260(B)(2), §11.4.35, §11.4.3, §11.4.201(1)/(6)/(7)(b)/(8),
#   §11.4.6, §11.4.18 (guide: docs/scripts/cm_crash_free_release_gate.md),
#   OWED-GATE-067 (the deferral this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or mutation failed
#   · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CRASHFREE_GATE_UNDER_TEST:-$HERE/cm_crash_free_release_gate.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_crashfree_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2" cfg
    mkdir -p "$d/config"
    cfg="$d/config/crash_free_release.tsv"
    case "$mode" in
        valid)
            printf '# key\tvalue\n' > "$cfg"
            printf 'metric\tcrash-free-sessions\n' >> "$cfg"
            printf 'threshold_pct\t99.5\n' >> "$cfg"
            printf 'new_signature_blocks\tyes\n' >> "$cfg"
            printf 'calibration_record\tCON-000\n' >> "$cfg"
            ;;
        absent) : ;;
        softened-gate)
            printf 'metric\tcrash-free-sessions\nthreshold_pct\t99.5\nnew_signature_blocks\tno\ncalibration_record\tCON-000\n' > "$cfg"
            ;;
        no-calibration)
            printf 'metric\tcrash-free-sessions\nthreshold_pct\t99.5\nnew_signature_blocks\tyes\n' > "$cfg"
            ;;
        bad-threshold)
            printf 'metric\tcrash-free-sessions\nthreshold_pct\tnot-a-number\nnew_signature_blocks\tyes\ncalibration_record\tCON-000\n' > "$cfg"
            ;;
        zero-keys)
            printf '# only a comment, no key\n' > "$cfg"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <wanted-exit> <mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)_${mode}"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") mode=${mode} -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") mode=${mode} -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() {
    local g="$1"
    expect G1 0 valid          "$g"
    expect G2 3 absent         "$g"
    expect G3 1 softened-gate  "$g"
    expect G4 1 no-calibration "$g"
    expect G5 1 bad-threshold  "$g"
    expect G6 3 zero-keys      "$g"
}

echo "== the real gate, judged on the CONDITION (a scratch project root) =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() {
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
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_softened_gate_arm_pinned 'case "$nsb" in' 'case yes in'
mutate GM2_calibration_check_off 'if [ -n "$cal" ]; then' 'if true; then'
mutate GM3_schema_check_off 'if [ -z "$bad_rows" ]; then' 'if true; then'
mutate GM4_absent_config_pass_not_skip '    echo "⏭️  ${GATE}: SKIP — no declared crash-free release config; the §11.4.260(B)(2) gate is UNCONFIRMED for this tree"
    exit 3' '    pass "C1 (mutant: an absent config is reported as PASS — a PASS on absence)"
    exit 0'
mutate GM5_zero_keys_pass_not_skip '    echo "⏭️  ${GATE}: SKIP — config present with zero declared keys"
    exit 3' '    pass "C2 (mutant: zero declared keys reported as PASS — a PASS on absence)"
    exit 0'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
