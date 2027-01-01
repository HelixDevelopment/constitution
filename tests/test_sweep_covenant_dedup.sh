#!/usr/bin/env bash
# tests/test_sweep_covenant_dedup.sh -- the 116 CM-COVENANT-114-<N>-PROPAGATION gates run ONCE in the default
# section 11.4.32 sweep (inside S11-4-32-1-governance-cascade), not twice (CON-PENDING-CYCLE-TIME).
# Oracle: INVARIANT over the registries and the suite's data pack. Reads files only; runs no gate.
set -u
ROOT=${SCD_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
DEF="$ROOT/config/constitution_rules_sweep.tsv"; OND="$ROOT/config/constitution_rules_sweep_ondemand.tsv"
PACK="$ROOT/scripts/gates/covenant_propagation_anchors.tsv"
fail=0
chk(){ if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (want '$3' got '$2')"; fail=1; fi; }
ids(){ awk -F'\t' '/^#/{next} $1 ~ /^CM-COVENANT-114-[0-9]+-PROPAGATION$/ {print $1}' "$1" | LC_ALL=C sort; }
packids(){ awk -F'\t' '/^#/{next} NF>=2&&$1!=""{print $1}' "$PACK" | LC_ALL=C sort; }
# control needle: the instrument sees the pack (116 rows) and the suite row is present
n_pack=$(packids | wc -l | tr -d ' '); chk "needle: the pack has rows" "$([ "$n_pack" -ge 100 ] && echo yes || echo no)" "yes"
chk "the default sweep still declares the suite row" "$(grep -c '^S11-4-32-1-governance-cascade'$'\t' "$DEF")" "1"
chk "no separate propagation row in the DEFAULT sweep" "$(ids "$DEF" | wc -l | tr -d ' ')" "0"
chk "every pack id is registered on demand (ids preserved)" "$(comm -23 <(packids) <(ids "$OND") | wc -l | tr -d ' ')" "0"
chk "no on-demand propagation id is outside the pack" "$(comm -13 <(packids) <(ids "$OND") | wc -l | tr -d ' ')" "0"
miss=0; while IFS= read -r id; do n=${id#CM-COVENANT-114-}; n=${n%-PROPAGATION}
  [ -x "$ROOT/scripts/gates/cm_covenant_114_${n}_propagation.sh" ] && [ -f "$ROOT/scripts/gates/cm_covenant_114_${n}_propagation_mutation_test.sh" ] || miss=$((miss+1)); done < <(packids)
chk "every wrapper and its paired mutation test still exist" "$miss" "0"
exit "$fail"
