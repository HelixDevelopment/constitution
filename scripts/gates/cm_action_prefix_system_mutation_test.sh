#!/usr/bin/env bash
# cm_action_prefix_system_mutation_test.sh — §1.1 paired mutation test for
# cm_action_prefix_system.sh (§11.4.140 / CM-ACTION-PREFIX-SYSTEM).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# registry row completeness, name uniqueness, engine presence, seam reference —
# in a disposable scratch tree (§11.4.84). D43: every mutation changes the
# condition, never decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (2 complete actions + engine + seam reference) PASSES.
#   T2 mutate CONDITION: an action loses `expansion:` -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: two actions share a name -> FAILs.
#   T5 mutate CONDITION: the expansion engine is removed -> FAILs.
#   T6 mutate CONDITION: the seam reference is removed -> FAILs.
#   T7 false-positive guard (§11.4.201(1)): a registry that ALSO carries a
#      `subsystems:` list of name-only blocks (the measured real shape that
#      produced a false FAIL in the gate's first version) still PASSES.
#   T8 BLIND path: the registry exists but carries no `actions:` key -> exit 2.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_action_prefix_system_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.140, §11.4.196(F), §11.4.201(1), cm_action_prefix_system.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_action_prefix_system.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_fixture() {
    mkdir -p "$scratch/actions" "$scratch/scripts/hooks" "$scratch/.claude"
    cat > "$scratch/actions/registry.yaml" << 'EOF'
schema_version: 1
actions:
  - name: BACKGROUND
    version: 2
    namespaces: [DEFAULT]
    summary: >-
      Run the rest in the background.
    expansion: >-
      BACKGROUND WORK PREFERENCES.
  - name: CRITICAL
    version: 1
    namespaces: [DEFAULT]
    summary: >-
      Highest priority marker.
    expansion: >-
      CRITICAL WORK.
EOF
    printf '%s\n' '#!/usr/bin/env bash' 'echo expand' > "$scratch/scripts/hooks/action_prefix_expand.sh"
    chmod +x "$scratch/scripts/hooks/action_prefix_expand.sh"
    printf '%s\n' '{"hooks": {"UserPromptSubmit": [{"hooks": [{"type": "command", "command": "bash scripts/hooks/action_prefix_expand.sh"}]}]}}' > "$scratch/.claude/settings.json"
}
mk_fixture

out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T1 golden-GOOD (2 complete actions, engine, seam) PASSED as required" || { check 1 "T1 golden-GOOD did not PASS"; echo "$out"; }

# ---- T2 mutate the CONDITION: an action loses `expansion:` ----
sed -i '/^    expansion: >-/d' "$scratch/actions/registry.yaml" 2>/dev/null
python3 - "$scratch/actions/registry.yaml" << 'PY' 2>/dev/null || sed -i '0,/BACKGROUND WORK PREFERENCES\./s//BACKGROUND WORK PREFERENCES./' "$scratch/actions/registry.yaml"
import re, sys
p = sys.argv[1]
s = open(p).read()
# drop only the FIRST action's expansion field (the BACKGROUND block)
s = s.replace("    expansion: >-\n      BACKGROUND WORK PREFERENCES.\n", "", 1)
open(p, "w").write(s)
PY
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T2 mutation (an action missing expansion:) correctly FAILED" || { check 1 "T2 mutation (incomplete row) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T3 restore ----
mk_fixture
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T3 restore PASSED as required" || { check 1 "T3 restore did not PASS"; echo "$out"; }

# ---- T4 mutate the CONDITION: duplicate action name ----
sed -i 's/^  - name: CRITICAL$/  - name: BACKGROUND/' "$scratch/actions/registry.yaml"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T4 mutation (duplicate action name) correctly FAILED" || { check 1 "T4 mutation (duplicate name) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T5 mutate the CONDITION: expansion engine removed ----
mk_fixture
rm -f "$scratch/scripts/hooks/action_prefix_expand.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T5 mutation (no expansion engine) correctly FAILED" || { check 1 "T5 mutation (engine removed) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T6 mutate the CONDITION: seam reference removed ----
mk_fixture
printf '%s\n' '{"hooks": {}}' > "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T6 mutation (engine never referenced by a seam) correctly FAILED" || { check 1 "T6 mutation (no seam) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T7 false-positive guard: a sibling name-only list must not be counted ----
mk_fixture
cat >> "$scratch/actions/registry.yaml" << 'EOF'
subsystems:
  - name: HelixMemory
  - name: HelixAgent
EOF
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q '2 well-formed'; then
    check 0 "T7 false-positive guard (a name-only subsystems: list is not counted as action rows) PASSED as required"
else
    check 1 "T7 false-positive guard incorrectly FAILED or miscounted"; echo "$out"
fi

# ---- T8 BLIND path: no actions: key -> exit 2 ----
printf '%s\n' 'schema_version: 1' 'subsystems:' '  - name: X' > "$scratch/actions/registry.yaml"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && check 0 "T8 BLIND path (no actions: key) exited 2 as required" || { check 1 "T8 BLIND path did not exit 2 (rc=$rc)"; echo "$out"; }

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-ACTION-PREFIX-SYSTEM is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=0"
exit 0
