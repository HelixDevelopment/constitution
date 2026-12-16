#!/usr/bin/env bash
# ============================================================================
# test_gate_sweep_seam.sh — the CM-HOST-LIMITS-DERIVED gate is WIRED to the §11.4.32 sweep
# ============================================================================
# Purpose      Review r8 F4: the new-hardcoded-host-limit gate was bound to no seam (a gate that never runs is decoration).
#              This test proves the BINDING, not the gate's own logic (cm_host_limits_derived_mutation_test.sh does that):
#              (1) the declared sweep registry lists CM-HOST-LIMITS-DERIVED with the real gate and its paired test, both existing;
#              (2) the gate is no longer parked in the unregistered list;
#              (3) the sweep EXECUTES the registered runner and carries its verdict: a runner that exits 1 makes the sweep
#                  FAIL (exit 1, verdict FAIL), one that exits 0 makes it PASS, one that exits 2 is BLIND (never PASS).
#              The sweep is pointed at a scratch root whose scripts/gates/cm_host_limits_derived.sh is a stub with a chosen
#              exit status; the registry row is the REAL one, read from config/constitution_rules_sweep.tsv.
# Usage        bash scripts/host_limits/test_gate_sweep_seam.sh      exit 0 all GREEN, 1 any failed
# Inputs       none
# Outputs      one RESULT line per case + SUMMARY
# Side effects scratch root under ${TMPDIR:-/tmp}, removed at exit via a guarded path (§11.4.287)
# Dependencies bash, mktemp, awk; the repository's verify-all-constitution-rules.sh
# Cross-refs   scripts/verify-all-constitution-rules.sh, config/constitution_rules_sweep.tsv, cm_host_limits_derived.sh
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
REG="$ROOT/config/constitution_rules_sweep.tsv"
UNREG="$ROOT/config/constitution_rules_sweep_unregistered.tsv"
ID=CM-HOST-LIMITS-DERIVED
fail=0; pass=0
res() { # res <name> <rc> <detail>
    if [ "$2" -eq 0 ]; then pass=$((pass + 1)); echo "RESULT $1 PASS $3"; else fail=$((fail + 1)); echo "RESULT $1 FAIL $3"; fi
}
scratch="$(mktemp -d "${TMPDIR:-/tmp}/hlseam.XXXXXX")" || { echo "BLIND cannot create a scratch dir"; exit 2; }
case "$scratch" in /?*/?*) ;; *) echo "BLIND unexpected scratch path"; exit 2 ;; esac
trap 'rm -rf "${scratch:?scratch unset}"' EXIT

row="$(awk -F'\t' -v id="$ID" '$1==id {print; n++} END {if (n != 1) exit 3}' "$REG")"; rrc=$?
runner="$(printf '%s' "$row" | cut -f4)"; paired="$(printf '%s' "$row" | cut -f5)"
[ "$rrc" -eq 0 ] && [ "$runner" = scripts/gates/cm_host_limits_derived.sh ] && [ "$paired" = scripts/gates/cm_host_limits_derived_mutation_test.sh ] \
    && [ -f "$ROOT/$runner" ] && [ -f "$ROOT/$paired" ]
res S1 $? "registry row present exactly once ($rrc) runner=$runner paired=$paired"

! awk -F'\t' '$1=="scripts/gates/cm_host_limits_derived.sh"' "$UNREG" | grep -q .
res S2 $? "the gate is not in the unregistered (never-run) list"

# (3) the sweep runs the registered runner and carries its verdict
mkdir -p "$scratch/root/config" "$scratch/root/scripts/gates"
{ grep -v '^#' "$REG" | awk -F'\t' -v id="$ID" '$1==id'; } > "$scratch/reg.tsv"
: > "$scratch/root/config/constitution_rules_sweep_exceptions.tsv"
cp "$ROOT/$paired" "$scratch/root/$paired"
for st in 1 0 2; do
    printf '#!/usr/bin/env bash\necho "stub gate exit %s"\nexit %s\n' "$st" "$st" > "$scratch/root/$runner"; chmod +x "$scratch/root/$runner"
    out="$(bash "$ROOT/scripts/verify-all-constitution-rules.sh" --root "$scratch/root" --registry "$scratch/reg.tsv" --only "$ID" --timeout 60 2>&1)"; rc=$?   # host-limit: test-fixture timeout bound for the scratch sweep run
    line="$(printf '%s\n' "$out" | grep "^SWEEP|$ID|" | head -1)"
    case "$st" in
        1) [ "$rc" -eq 1 ] && printf '%s' "$line" | grep -q "^SWEEP|$ID|FAIL|" ;;
        0) [ "$rc" -eq 0 ] && printf '%s' "$line" | grep -q "^SWEEP|$ID|PASS|" ;;
        2) [ "$rc" -ne 0 ] && ! printf '%s' "$line" | grep -q "|PASS|" && printf '%s' "$line" | grep -q "^SWEEP|$ID|BLIND|" ;;
    esac
    res "S3-exit$st" $? "sweep rc=$rc line=[$line]"
done
echo "SUMMARY cases=$((pass + fail)) failed=$fail"
[ "$fail" -eq 0 ]
