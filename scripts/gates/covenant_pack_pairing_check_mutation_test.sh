#!/usr/bin/env bash
# covenant_pack_pairing_check_mutation_test.sh -- paired §1.1 mutation test of covenant_pack_pairing_check.sh
# (CON-PENDING-CYCLE-TIME review F6). Oracle: SPECIFIED -- the gate must PASS the real tree, and FAIL (exit 1) for each
# of the mutants below applied to a COPY of the registries and the pack (the real tree is never written).
# Exit 0 = all pass, 1 = any fail.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REPO="$(cd "$HERE/../.." && pwd)"
G="$HERE/covenant_pack_pairing_check.sh"
P=0; F=0
ok(){ if [ "$2" = "$3" ]; then echo "ok - $1"; P=$((P+1)); else echo "not ok - $1 (got [$2] want [$3])"; F=$((F+1)); fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/cppc.XXXXXX")" || exit 2
: "${W:?}"; . "$REPO/scripts/lib/safe_rm.sh" || exit 2
trap 'TMPDIR="$(dirname "$W")" safe_rm_rf "${W:?}" >/dev/null 2>&1' EXIT
mk(){ # fresh mirror of what the gate reads
  local d="$1"; mkdir -p "$d/config" "$d/scripts/gates"
  cp "$REPO/config/constitution_rules_sweep.tsv" "$REPO/config/constitution_rules_sweep_ondemand.tsv" "$d/config/"
  cp "$REPO/scripts/gates/covenant_propagation_anchors.tsv" "$d/scripts/gates/"
  ( cd "$REPO/scripts/gates" && for f in cm_covenant_114_*_propagation.sh cm_covenant_114_*_propagation_mutation_test.sh; do : > "$d/scripts/gates/$f"; chmod +x "$d/scripts/gates/$f"; done )
}
run(){ CPP_ROOT="$1" bash "$G" >"$W/out" 2>&1; echo $?; }
# real tree
ok "real tree passes" "$(CPP_ROOT="$REPO" bash "$G" >"$W/out" 2>&1; echo $?)" 0
mk "$W/g"; ok "golden-good copy passes" "$(run "$W/g")" 0
# M1: delete the on-demand row of pack id 288 (the reviewer's M2)
mk "$W/m1"; grep -vP '^CM-COVENANT-114-288-PROPAGATION\t' "$W/m1/config/constitution_rules_sweep_ondemand.tsv" > "$W/x" && cp "$W/x" "$W/m1/config/constitution_rules_sweep_ondemand.tsv"
ok "M1 pack id 288 has no on-demand row -> FAIL" "$(run "$W/m1")" 1
# M2: an on-demand 114-N row that is not in the pack
mk "$W/m2"; printf 'CM-COVENANT-114-9999-PROPAGATION\t§11.4.9999\tgate\tscripts/gates/cm_covenant_114_9999_propagation.sh\tscripts/gates/cm_covenant_114_9999_propagation_mutation_test.sh\tx\t-\n' >> "$W/m2/config/constitution_rules_sweep_ondemand.tsv"
ok "M2 on-demand id outside the pack -> FAIL" "$(run "$W/m2")" 1
# M3: wrapper missing
mk "$W/m3"; rm -f "$W/m3/scripts/gates/cm_covenant_114_288_propagation.sh"
ok "M3 wrapper file missing -> FAIL" "$(run "$W/m3")" 1
# M4: paired mutation test missing
mk "$W/m4"; rm -f "$W/m4/scripts/gates/cm_covenant_114_288_propagation_mutation_test.sh"
ok "M4 paired mutation test missing -> FAIL" "$(run "$W/m4")" 1
# M5: on-demand row names the wrong runner
mk "$W/m5"; python3 -I - "$W/m5/config/constitution_rules_sweep_ondemand.tsv" <<'PY'
import sys
p=sys.argv[1]; out=[]
for l in open(p).read().split("\n"):
    c=l.split("\t")
    if c[0]=="CM-COVENANT-114-288-PROPAGATION": c[3]="scripts/gates/cm_covenant_114_27_propagation.sh"
    out.append("\t".join(c))
open(p,"w").write("\n".join(out))
PY
ok "M5 on-demand row runner != its wrapper -> FAIL" "$(run "$W/m5")" 1
# M6: a 114-N row smuggled back into the default sweep (the dedup is undone)
mk "$W/m6"; grep -P '^CM-COVENANT-114-288-PROPAGATION\t' "$W/m6/config/constitution_rules_sweep_ondemand.tsv" >> "$W/m6/config/constitution_rules_sweep.tsv"
ok "M6 114-N row back in the default sweep -> FAIL" "$(run "$W/m6")" 1
# M7: the suite row removed from the default sweep (then nothing runs the 116 gates)
mk "$W/m7"; grep -vP '^S11-4-32-1-governance-cascade\t' "$W/m7/config/constitution_rules_sweep.tsv" > "$W/x" && cp "$W/x" "$W/m7/config/constitution_rules_sweep.tsv"
ok "M7 suite row missing from the default sweep -> FAIL" "$(run "$W/m7")" 1
# BLIND: unreadable pack -> exit 2, never PASS
mk "$W/b1"; : > "$W/b1/scripts/gates/covenant_propagation_anchors.tsv"
ok "empty pack -> BLIND (2)" "$(run "$W/b1")" 2
echo "# pass=$P fail=$F"; [ "$F" -eq 0 ]
