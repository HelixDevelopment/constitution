#!/usr/bin/env bash
# covenant_pack_pairing_check.sh -- DEFAULT-sweep row that keeps the 116 on-demand CM-COVENANT-114-<N>-PROPAGATION
# rows honest after they left the default sweep (CON-PENDING-CYCLE-TIME, review F6). The built-in
# CONST-035-anti-bluff-smoke reads only the default registry, so without this row deleting a pack row, or a wrapper,
# or its paired mutation test would pass the default sweep.
# Oracle: INVARIANT over the registries, the data pack and the file tree (reads files only, runs no gate):
#   1. the default sweep still has the suite row S11-4-32-1-governance-cascade (it runs every pack gate);
#   2. the default sweep has no CM-COVENANT-114-<N>-PROPAGATION row (undoing the dedup);
#   3. every pack id has an on-demand row whose runner and paired test are exactly its wrapper and its mutation test;
#   4. no on-demand 114-N id is outside the pack;
#   5. that wrapper and that mutation test exist.
# Exit 0 PASS / 1 FAIL / 2 BLIND (pack unreadable or empty, registry unreadable) -- BLIND is never a pass.
# Root: CPP_ROOT (tests) else the repository root.
set -u
ROOT=${CPP_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
DEF="$ROOT/config/constitution_rules_sweep.tsv"; OND="$ROOT/config/constitution_rules_sweep_ondemand.tsv"
PACK="$ROOT/scripts/gates/covenant_propagation_anchors.tsv"
for f in "$DEF" "$OND" "$PACK"; do [ -r "$f" ] || { echo "BLIND: cannot read $f"; exit 2; }; done
mapfile -t ids < <(awk -F'\t' '/^#/{next} NF>=2&&$1!=""{print $1}' "$PACK" | LC_ALL=C sort)
[ "${#ids[@]}" -ge 1 ] || { echo "BLIND: the anchors pack has no rows"; exit 2; }
bad=0; say(){ echo "FAIL: $*"; bad=1; }
grep -q -P '^S11-4-32-1-governance-cascade\t' "$DEF" || say "default sweep lacks the suite row S11-4-32-1-governance-cascade"
n=$(awk -F'\t' '/^#/{next} $1 ~ /^CM-COVENANT-114-[0-9]+-PROPAGATION$/' "$DEF" | wc -l)
[ "$n" -eq 0 ] || say "$n CM-COVENANT-114-N row(s) are back in the default sweep (the dedup was undone)"
for id in "${ids[@]}"; do
  s=${id#CM-COVENANT-114-}; s=${s%-PROPAGATION}
  w="scripts/gates/cm_covenant_114_${s}_propagation.sh"; m="scripts/gates/cm_covenant_114_${s}_propagation_mutation_test.sh"
  row=$(awk -F'\t' -v i="$id" '$1==i{print $4 "\t" $5; exit}' "$OND")
  if [ -z "$row" ]; then say "$id has no on-demand sweep row"; continue; fi
  [ "$row" = "$w"$'\t'"$m" ] || say "$id on-demand row names '${row//$'\t'/ | }', expected '$w | $m'"
  [ -e "$ROOT/$w" ] || say "$id wrapper $w is missing"
  [ -e "$ROOT/$m" ] || say "$id paired mutation test $m is missing"
done
extra=$(comm -13 <(printf '%s\n' "${ids[@]}") <(awk -F'\t' '/^#/{next} $1 ~ /^CM-COVENANT-114-[0-9]+-PROPAGATION$/{print $1}' "$OND" | LC_ALL=C sort))
[ -z "$extra" ] || say "on-demand 114-N id(s) outside the pack: $(echo $extra)"
if [ "$bad" -eq 0 ]; then echo "PASS: ${#ids[@]} pack ids paired with their on-demand rows, wrappers and mutation tests; suite row present; dedup intact"; exit 0; fi
exit 1
