#!/usr/bin/env bash
# scripts/gates/cm_thin_carrier_delivery_mutation_test.sh
#
# Purpose : paired §1.1 mutation test for CM-THIN-CARRIER-DELIVERY and for the carrier_body
#           wiring of the carrier-reading gates (context-efficiency WP5a). One condition is
#           mutated per case; the verdict must flip. A surviving mutant is a failure.
#   G0  real tree                                    -> gate PASS (0)
#   M1  a row's form changed without its file        -> FAIL (1)
#   M2  one carrier core, three full (lockstep)      -> FAIL (1)
#   M3  a row missing                                -> FAIL (1)
#   M4  a declared full text missing                 -> FAIL (1)
#   M5  a duplicate row                              -> FAIL (1)
#   M6  a row for an unknown carrier                 -> FAIL (1)
#   M7  a cards carrier over 210000 B                -> FAIL (1)
#   M8  carrier_forms.tsv absent                     -> BLIND (2)
#   M9  carrier_body mutated to return the thin file -> the gate is BLIND (2), and a wired gate
#                                                       on a thin tree does not PASS
#   M10 one anchor deleted from a full text (thin tree) -> wired gate FAIL (1)
#   M11 one anchor duplicated in a full text (thin tree) -> wired gate FAIL (1)
#   M12 a thin tree, unmutated, wired gate and lockstep gate -> PASS (0)  (the control)
#   Fail-closed set (review round 1, F2/F3/F4), on a thin tree whose thin carriers are an INDEX
#   (one block-start line per anchor, form cards), so the thin file alone can still satisfy a
#   block-start count; every case below must end in FAIL or BLIND (rc 1 or 2), never PASS:
#   X0  the index tree, unmutated                    -> propagation 286, anchor_block, gemini: PASS
#   X1  lib removed, section 286 deleted from all full texts (RM1b)
#   X2  all four full texts missing (RM2)
#   X3  CLAUDE row points at AGENTS full text (RM3)
#   X4  declaration deleted, carriers/full left in place (RM5)
#   X5  form word typo `cards` -> `card` (RM9)
#   X6  thin hub nested at constitution/ under a consumer root, 286 deleted (RM7); control passes
#   X7  carrier_body errors for a present declaration (duplicate row): the root path is not kept
# Usage   : bash scripts/gates/cm_thin_carrier_delivery_mutation_test.sh
# Inputs  : the tree this file lives in (read-only); scratch copies under mktemp.
# Outputs : one KILLED/SURVIVED line per mutant and a summary.
# Exit    : 0 all killed and controls green | 1 a survivor or a control failed | 2 environment.
# Side-effects: a mktemp dir (several hundred MB at most), removed on exit.
# Deps    : bash, python3, cp, the gates.
# Cross-refs: §1.1, §11.4.201, docs/scripts/cm_thin_carrier_delivery_mutation_test.md.
# Classification: universal (§11.4.17).
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$SELF/../.." && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/ctdm.XXXXXX")" || exit 2
trap 'rm -rf "${W:?}"' EXIT
pass=0; fail=0
res() { # res <name> <want-rc> <got-rc>
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "KILLED   $1 (rc $3)"; else fail=$((fail+1)); echo "SURVIVED $1 (want rc $2, got rc $3)"; fi
}
G() { bash "$1/scripts/gates/cm_thin_carrier_delivery.sh" --root "$1" >"$W/out" 2>&1 </dev/null; echo $?; }

# small tree for the delivery gate alone
small() {
  local d="$1" n
  mkdir -p "$d/scripts/gates/lib" "$d/config" "$d/carriers/full"
  cp "$REAL/scripts/gates/cm_thin_carrier_delivery.sh" "$d/scripts/gates/"
  cp "$REAL/scripts/gates/lib/carrier_body.sh" "$d/scripts/gates/lib/"
  : > "$d/config/carrier_forms.tsv"
  for n in CLAUDE AGENTS GEMINI QWEN; do
    printf 'text of %s\n' "$n" > "$d/$n.md"
    ln -s "../../$n.md" "$d/carriers/full/$n.full.md"
    printf '%s.md\tfull\tcarriers/full/%s.full.md\n' "$n" "$n" >> "$d/config/carrier_forms.tsv"
  done
}
thin1() { # make carrier $2 of tree $1 properly thin (form $3)
  local d="$1" n="$2" f="${3:-core}"
  rm "$d/carriers/full/$n.full.md"; cp "$d/$n.md" "$d/carriers/full/$n.full.md"; printf 'thin\n' > "$d/$n.md"
  sed -i "s/^$n.md\tfull/$n.md\t$f/" "$d/config/carrier_forms.tsv"
}

res "G0 real tree passes" 0 "$(G "$REAL")"
small "$W/m1"; sed -i 's/^CLAUDE.md\tfull/CLAUDE.md\tcore/' "$W/m1/config/carrier_forms.tsv"; res "M1 form changed without its file" 1 "$(G "$W/m1")"
small "$W/m2"; thin1 "$W/m2" CLAUDE core;                                        res "M2 one core, three full" 1 "$(G "$W/m2")"
small "$W/m3"; sed -i '/^QWEN.md/d' "$W/m3/config/carrier_forms.tsv";            res "M3 row missing" 1 "$(G "$W/m3")"
small "$W/m4"; rm "$W/m4/carriers/full/GEMINI.full.md";                          res "M4 full text missing" 1 "$(G "$W/m4")"
small "$W/m5"; printf 'AGENTS.md\tfull\tcarriers/full/AGENTS.full.md\n' >> "$W/m5/config/carrier_forms.tsv"; res "M5 duplicate row" 1 "$(G "$W/m5")"
small "$W/m6"; printf 'OTHER.md\tfull\tcarriers/full/OTHER.full.md\n' >> "$W/m6/config/carrier_forms.tsv"; res "M6 unknown carrier row" 1 "$(G "$W/m6")"
small "$W/m7"; for n in CLAUDE AGENTS GEMINI QWEN; do thin1 "$W/m7" $n cards; done
  head -c 210001 /dev/zero | tr '\0' 'x' > "$W/m7/CLAUDE.md"; res "M7 cards over 210000 B" 1 "$(G "$W/m7")"
small "$W/m8"; rm "$W/m8/config/carrier_forms.tsv";                              res "M8 declaration absent is BLIND" 2 "$(G "$W/m8")"
small "$W/m9"; python3 - "$W/m9/scripts/gates/lib/carrier_body.sh" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("printf '%s\\n' \"$tgt\"","printf '%s\\n' \"$root/$name\"")
open(p,'w').write(s)
PY
thin1 "$W/m9" CLAUDE core
# the mutant lib returns the thin file for a core row: the control needle must notice
res "M9a carrier_body returning the thin file is BLIND" 2 "$(G "$W/m9")"

# thin full-tree cases for the wired gate
T="$W/thin"; mkdir -p "$T"
for n in "$REAL"/* "$REAL"/.[!.]*; do
  case "${n##*/}" in docs|submodules|specs|assets|tests|.git|*.pdf|*.html|carriers) continue ;; esac
  [ -e "$n" ] && cp -aL "$n" "$T/" 2>/dev/null
done
mkdir -p "$T/carriers/full"; : > "$T/config/carrier_forms.tsv"
for n in CLAUDE AGENTS GEMINI QWEN; do
  cp -L "$REAL/$n.md" "$T/carriers/full/$n.full.md"
  { head -n 30 "$REAL/$n.md"; echo "<!-- thin -->"; } > "$T/$n.md"
  printf '%s.md\tcore\tcarriers/full/%s.full.md\n' "$n" "$n" >> "$T/config/carrier_forms.tsv"
done
WG() { (cd "$T" && bash scripts/gates/cm_repro_first_anchor_wired.sh --root "$T" >"$W/out" 2>&1 </dev/null; echo $?); }
LS() { (cd "$T" && bash scripts/gates/cm_canonical_mirror_body_lockstep.sh --repo "$T" >"$W/out" 2>&1 </dev/null; echo $?); }
res "M12a thin tree: wired gate PASS (control)" 0 "$(WG)"
res "M12b thin tree: lockstep gate PASS (control)" 0 "$(LS)"
res "M12c thin tree: delivery gate PASS (control)" 0 "$(G "$T")"
cp "$T/scripts/gates/lib/carrier_body.sh" "$W/cb.bak"
python3 - "$T/scripts/gates/lib/carrier_body.sh" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("printf '%s\\n' \"$tgt\"","printf '%s\\n' \"$root/$name\"")
open(p,'w').write(s)
PY
res "M9b wired gate on a thin tree with carrier_body returning the thin file is BLIND, not PASS" 2 "$(WG)"
cp "$W/cb.bak" "$T/scripts/gates/lib/carrier_body.sh"
F="$T/carriers/full/CLAUDE.full.md"; cp "$F" "$W/full.bak"
python3 - "$F" <<'PY'
import sys,re
p=sys.argv[1]; L=open(p).read().split('\n')
i=next(k for k,l in enumerate(L) if l.startswith('**§11.4.292'))
j=next(k for k in range(i+1,len(L)) if L[k].startswith('**§11.4.'))
open(p,'w').write('\n'.join(L[:i]+L[j:]))
PY
res "M10 anchor deleted from a full text" 1 "$(WG)"
cp "$W/full.bak" "$F"
python3 - "$F" <<'PY'
import sys
p=sys.argv[1]; L=open(p).read().split('\n')
i=next(k for k,l in enumerate(L) if l.startswith('**§11.4.292'))
j=next(k for k in range(i+1,len(L)) if L[k].startswith('**§11.4.'))
open(p,'w').write('\n'.join(L[:j]+L[i:j]+L[j:]))
PY
res "M11 anchor duplicated in a full text" 1 "$(WG)"

# ── fail-closed set: an INDEX-style thin tree (the thin file still has one block-start per anchor)
IX="$W/ix"; mkdir -p "$IX"
for n in "$REAL"/* "$REAL"/.[!.]*; do
  case "${n##*/}" in docs|submodules|specs|assets|tests|.git|*.pdf|*.html|carriers) continue ;; esac
  [ -e "$n" ] && cp -aL "$n" "$IX/" 2>/dev/null
done
mkdir -p "$IX/carriers/full"; : > "$IX/config/carrier_forms.tsv"
for n in CLAUDE AGENTS GEMINI QWEN; do
  cp -L "$REAL/$n.md" "$IX/carriers/full/$n.full.md"
  { head -n 30 "$REAL/$n.md"; grep -E '^(\*\*|### |- )§11\.4\.[0-9]' "$REAL/$n.md" | cut -c1-70; echo "<!-- thin index -->"; } > "$IX/$n.md"
  printf '%s.md\tcards\tcarriers/full/%s.full.md\n' "$n" "$n" >> "$IX/config/carrier_forms.tsv"
done
GR() { # GR <tree> <gate> [opt]  -> rc
  local t="$1" g="$2" o="${3:---root}"
  # host-limit: test-fixture per-command wall-clock cap of 600 s on this invocation so a hang fails the test, not the suite
  (cd "$t" && nice -n 15 timeout -k 5 600 bash "scripts/gates/$g.sh" "$o" "$t" >"$W/out" 2>&1 </dev/null; echo $?)
}
nz() { # nz <name> <rc>: the verdict is not PASS (FAIL or BLIND)
  if [ "$2" = 1 ] || [ "$2" = 2 ]; then pass=$((pass+1)); echo "KILLED   $1 (rc $2)"; else fail=$((fail+1)); echo "SURVIVED $1 (rc $2, want 1 or 2)"; fi
}
del286() { python3 -c '
import sys
p=sys.argv[1]; L=open(p).read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith("**§11.4.286"))
j=next(k for k in range(i+1,len(L)) if L[k].startswith("**§11.4."))
open(p,"w").write("\n".join(L[:i]+L[j:]))
' "$1"; }
res "X0a index tree: propagation 286 PASS (control)" 0 "$(GR "$IX" cm_covenant_114_286_propagation)"
res "X0b index tree: anchor_block PASS (control)" 0 "$(GR "$IX" cm_anchor_block_integrity)"
res "X0c index tree: gemini lockstep PASS (control)" 0 "$(GR "$IX" cm_gemini_md_lockstep)"
res "X0d index tree: delivery PASS (control)" 0 "$(G "$IX")"
# X1 lib removed + 286 deleted from every full text
for n in CLAUDE AGENTS GEMINI QWEN; do cp "$IX/carriers/full/$n.full.md" "$W/ix_$n.bak"; del286 "$IX/carriers/full/$n.full.md"; done
cp "$IX/scripts/gates/lib/carrier_body.sh" "$W/ix_lib.bak"
res "X1p control: lib present, 286 deleted -> propagation FAIL" 1 "$(GR "$IX" cm_covenant_114_286_propagation)"
mv "$IX/scripts/gates/lib/carrier_body.sh" "$W/ix_lib.mv"
nz "X1a lib removed + 286 deleted: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
nz "X1b lib removed + 286 deleted: anchor_block" "$(GR "$IX" cm_anchor_block_integrity)"
nz "X1c lib removed: gemini lockstep" "$(GR "$IX" cm_gemini_md_lockstep)"
nz "X1d lib removed: wired gate" "$(GR "$IX" cm_pr_delivery_anchor_wired)"
nz "X1e lib removed: mirror lockstep" "$(GR "$IX" cm_canonical_mirror_body_lockstep --repo)"
nz "X1f lib removed: state_fields wired gate (R2-4)" "$(GR "$IX" cm_state_fields_anchor_wired)"
mv "$IX/config/carrier_forms.tsv" "$W/ix_cfg2.mv"   # lib removed AND tsv removed, carriers/full left: still declared, never the root file
nz "X1g lib+tsv removed, carriers/full left: state_fields wired gate (R2-4)" "$(GR "$IX" cm_state_fields_anchor_wired)"
nz "X1h lib+tsv removed, carriers/full left: mirror lockstep (R2-4)" "$(GR "$IX" cm_canonical_mirror_body_lockstep --repo)"
mv "$W/ix_cfg2.mv" "$IX/config/carrier_forms.tsv"
mv "$W/ix_lib.mv" "$IX/scripts/gates/lib/carrier_body.sh"
# X5 form word typo
sed -i 's/\tcards\t/\tcard\t/' "$IX/config/carrier_forms.tsv"
nz "X5a form typo + 286 deleted: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
nz "X5b form typo: anchor_block" "$(GR "$IX" cm_anchor_block_integrity)"
sed -i 's/\tcard\t/\tcards\t/' "$IX/config/carrier_forms.tsv"
# X3 CLAUDE row names AGENTS full text
cp "$IX/config/carrier_forms.tsv" "$W/ix_cfg.bak"
sed -i 's#^CLAUDE.md\tcards\tcarriers/full/CLAUDE.full.md#CLAUDE.md\tcards\tcarriers/full/AGENTS.full.md#' "$IX/config/carrier_forms.tsv"
nz "X3a row names another carrier's full text: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
nz "X3b row names another carrier's full text: wired gate" "$(GR "$IX" cm_pr_delivery_anchor_wired)"
nz "X3c row names another carrier's full text: delivery gate" "$(G "$IX")"
cp "$W/ix_cfg.bak" "$IX/config/carrier_forms.tsv"
# X4 declaration deleted, carriers/full left
mv "$IX/config/carrier_forms.tsv" "$W/ix_cfg.mv"
nz "X4a declaration deleted: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
nz "X4b declaration deleted: anchor_block" "$(GR "$IX" cm_anchor_block_integrity)"
nz "X4c declaration deleted: gemini lockstep" "$(GR "$IX" cm_gemini_md_lockstep)"
mv "$W/ix_cfg.mv" "$IX/config/carrier_forms.tsv"
# X2 all full texts missing
mkdir "$W/ix_fullsave"; mv "$IX/carriers/full/"*.full.md "$W/ix_fullsave/"
nz "X2a all full texts missing: propagation 230" "$(GR "$IX" cm_covenant_114_230_propagation)"
nz "X2b all full texts missing: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
nz "X2c all full texts missing: anchor_block" "$(GR "$IX" cm_anchor_block_integrity)"
mv "$W/ix_fullsave/"*.full.md "$IX/carriers/full/"
# X7 carrier_body errors for a present declaration (duplicate row): the root path is not kept
printf 'QWEN.md\tcards\tcarriers/full/QWEN.full.md\n' >> "$IX/config/carrier_forms.tsv"
nz "X7a carrier_body error (duplicate row) + 286 deleted: propagation 286" "$(GR "$IX" cm_covenant_114_286_propagation)"
cp "$W/ix_cfg.bak" "$IX/config/carrier_forms.tsv"
for n in CLAUDE AGENTS GEMINI QWEN; do cp "$W/ix_$n.bak" "$IX/carriers/full/$n.full.md"; done
res "X0e index tree restored: propagation 286 PASS" 0 "$(GR "$IX" cm_covenant_114_286_propagation)"
# X6 consumer root with the thin hub nested at constitution/
CR="$W/consumer"; mkdir -p "$CR"
for n in CLAUDE AGENTS GEMINI QWEN; do cp -L "$REAL/$n.md" "$CR/$n.md"; done
cp -a "$IX" "$CR/constitution"
P286C() { (cd "$CR" && nice -n 15 bash "$CR/constitution/scripts/gates/cm_covenant_114_286_propagation.sh" --root "$CR" >"$W/out" 2>&1 </dev/null; echo $?); }
res "X6a consumer root, thin hub nested: propagation 286 PASS (control)" 0 "$(P286C)"
del286 "$CR/constitution/carriers/full/CLAUDE.full.md"
nz "X6b consumer root, thin hub nested, 286 deleted from the hub's full text" "$(P286C)"
echo "SUMMARY: $pass killed/ok, $fail survived/failed"
[ "$fail" -eq 0 ]
