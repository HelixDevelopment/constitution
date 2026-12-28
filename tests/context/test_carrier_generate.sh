#!/usr/bin/env bash
# tests/context/test_carrier_generate.sh — WP5b: scripts/context/carrier_generate.py and context_mode.sh.
#
# Purpose : prove the carrier generator flips all four carriers atomically, rolls back byte-exactly, keeps the
#           full text intact (anchor-body line multiset), is deterministic, refuses a lockstep or size breach,
#           and that context_mode.sh records modes honestly. Runs in a scratch tree copied from the checkout.
# Usage   : bash tests/context/test_carrier_generate.sh        (env CG=<path to a carrier_generate.py> overrides
#           the tool under test; the mutation test uses it)
# Exit    : 0 all checks pass | 1 a check failed | 2 setup failed
# Side-effects: a scratch tree under ${TMPDIR:-/tmp}, removed on exit. Never touches the checkout or $HOME.
# Deps    : bash, python3, cp, cmp, sha256sum, sort.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5b), docs/scripts/carrier_generate.md.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$HERE/../.." && pwd)"
CG="${CG:-$REAL/scripts/context/carrier_generate.py}"
CM="$REAL/scripts/context/context_mode.sh"
S="$(mktemp -d "${TMPDIR:-/tmp}/cgtest.XXXXXX")" || { echo "mktemp failed"; exit 2; }
trap 'rm -rf "${S:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; if [ -n "${CG_FAILFAST:-}" ]; then echo "RESULT: $pass passed, $fail failed (stopped at the first failure: CG_FAILFAST)"; exit 1; fi; }
check() { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }

# FULLREF: the FULL text of the four carriers, whatever form this checkout is in (a flipped checkout keeps it in
# carriers/full/<NAME>.full.md). Every fixture below is built from it, so the test passes on a thin checkout too.
FULLREF="$S/fullref"; mkdir -p "$FULLREF" || exit 2
for n in CLAUDE AGENTS GEMINI QWEN; do
  if grep -q '^> Generated thin carrier' "$REAL/$n.md"; then cp -L "$REAL/carriers/full/$n.full.md" "$FULLREF/$n.md" || exit 2
  else cp -L "$REAL/$n.md" "$FULLREF/$n.md" || exit 2; fi
  grep -q '^> Generated thin carrier' "$FULLREF/$n.md" && { echo "setup failed: the full text of $n is a thin file"; exit 2; }
done
mk() { # mk DIR: a scratch tree, in form full, with everything the generator reads
  local d="$1"; mkdir -p "$d"
  ( cd "$REAL" && cp -a Constitution.md progressive carriers config "$d"/ ) || return 1
  for n in CLAUDE AGENTS GEMINI QWEN; do
    cp "$FULLREF/$n.md" "$d/$n.md" && rm -f "$d/carriers/full/$n.full.md" && ln -s "../../$n.md" "$d/carriers/full/$n.full.md" || return 1
  done
  sed -i -E 's/^(CLAUDE|AGENTS|GEMINI|QWEN)\.md\t(core|cards)\t/\1.md\tfull\t/' "$d/config/carrier_forms.tsv"
  mkdir -p "$d/scripts/context" "$d/scripts/gates/lib"
  cp -a "$REAL/scripts/context/build_layers.py" "$REAL/scripts/context/context_mode.sh" "$d/scripts/context/"
  cp -a "$REAL/scripts/gates/lib/carrier_body.sh" "$d/scripts/gates/lib/"
  cp -a "$REAL/scripts/anchors" "$d/scripts/anchors"
  ( cd "$d" && git init -q . )
}
snap() { local d="$1"; ( cd "$d" && sha256sum CLAUDE.md AGENTS.md GEMINI.md QWEN.md config/carrier_forms.tsv; for n in CLAUDE AGENTS GEMINI QWEN; do printf '%s %s\n' "$n" "$(readlink carriers/full/$n.full.md || echo FILE)"; done ); }
run() { python3 -I "$CG" --root "$1" "${@:2}"; }

T="$S/t"; mk "$T" || { echo "setup failed"; exit 2; }
snap "$T" > "$S/orig.snap"
sort "$T/CLAUDE.md" > "$S/orig.sorted"

# C1 emit is a pure function: two runs give identical bytes; core < cards; no date / host path / pointer heading
run "$T" --form cards --carrier all --emit "$S/e1" >/dev/null; run "$T" --form cards --carrier all --emit "$S/e2" >/dev/null
check "C1 emit twice gives identical bytes" cmp -s "$S/e1/CLAUDE.md" "$S/e2/CLAUDE.md"
run "$T" --form core --carrier all --emit "$S/c1" >/dev/null
check "C1b core form is smaller than cards form" test "$(wc -c < "$S/c1/CLAUDE.md")" -lt "$(wc -c < "$S/e1/CLAUDE.md")"
check "C1c thin text has no pointer heading" bash -c '! grep -q "^## INHERITED FROM" "$1"' _ "$S/e1/CLAUDE.md"
check "C1d thin text has no absolute path or ISO date" bash -c '! grep -Eq "(/home/|/mnt/|[0-9]{4}-[0-9]{2}-[0-9]{2}T)" "$1"' _ "$S/c1/CLAUDE.md"
hd="$(head -n 8 "$S/c1/CLAUDE.md")"
check "C1e head -n 8 of the thin CLAUDE.md still names the Helix constitution (setup.sh hs_is_helix_const)" bash -c 'grep -qiE "helix[[:space:]A-Za-z]*constitution" <<<"$1"' _ "$hd"
check "C1f the four thin carriers differ only by their own name" bash -c 'diff <(sed "s/CLAUDE/X/g" "$1/CLAUDE.md") <(sed "s/AGENTS/X/g" "$1/AGENTS.md") >/dev/null' _ "$S/c1"
check "C1g emit left the tree unchanged" bash -c 'diff <(cat "$1") <(cd "$2" && sha256sum CLAUDE.md AGENTS.md GEMINI.md QWEN.md config/carrier_forms.tsv; for n in CLAUDE AGENTS GEMINI QWEN; do printf "%s %s\n" "$n" "$(readlink carriers/full/$n.full.md || echo FILE)"; done) >/dev/null' _ "$S/orig.snap" "$T"

# C2 --check on the unflipped tree: `full` is in form, `cards` is drift
check "C2 --check --form full passes on the unflipped tree" run "$T" --form full --carrier all --check >/dev/null
run "$T" --form cards --carrier all --check >/dev/null; check "C2b --check --form cards reports drift (exit 1)" test $? -eq 1

# C3 lockstep: a per-carrier move away from full is refused and changes nothing
run "$T" --form core --carrier CLAUDE.md --write >/dev/null 2>&1; rc=$?
check "C3 one carrier away from full is refused (exit 1)" test $rc -eq 1
snap "$T" > "$S/now.snap"; check "C3b the refusal changed nothing" cmp -s "$S/orig.snap" "$S/now.snap"

# C4 flip all four to cards, then the declaration, the post-check and the full text hold
run "$T" --form cards --carrier all --write >/dev/null; rc=$?
check "C4 flip all four to cards (exit 0)" test $rc -eq 0
check "C4b carrier_forms.tsv says cards for all four" test "$(awk -F'\t' '$0!~/^#/ && $2=="cards"' "$T/config/carrier_forms.tsv" | wc -l)" -eq 4
check "C4c carrier_body --check passes after the flip" bash "$T/scripts/gates/lib/carrier_body.sh" --check "$T"
check "C4d carriers/full/CLAUDE.full.md is now a real file with the original bytes" bash -c '[ ! -L "$1/carriers/full/CLAUDE.full.md" ] && cmp -s "$1/carriers/full/CLAUDE.full.md" "$2"' _ "$T" "$FULLREF/CLAUDE.md"
check "C4e the anchor-body line multiset of the full text equals the original" bash -c 'sort "$1/carriers/full/CLAUDE.full.md" | cmp -s - "$2"' _ "$T" "$S/orig.sorted"
check "C4f the root CLAUDE.md is the generated cards form" cmp -s "$T/CLAUDE.md" "$S/e1/CLAUDE.md"
check "C4g --check --form cards passes after the flip" run "$T" --form cards --carrier all --check >/dev/null
sz=$(wc -c < "$T/CLAUDE.md"); lim="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["cards_form_limit_bytes"])' "$T/config/context/layer_limits.json")"
check "C4h cards form ($sz B) fits its limit ($lim B)" test "$sz" -le "$lim"

# C5 cards -> core is allowed per carrier
run "$T" --form core --carrier QWEN.md --write >/dev/null; check "C5 one carrier cards -> core is allowed" test $? -eq 0
check "C5b QWEN is core, the others stay cards" bash -c 'grep -P "^QWEN.md\tcore\t" "$1/config/carrier_forms.tsv" >/dev/null && grep -P "^CLAUDE.md\tcards\t" "$1/config/carrier_forms.tsv" >/dev/null' _ "$T"
run "$T" --form cards --carrier QWEN.md --write >/dev/null

# C6 roll back: original bytes, original links, original declaration
run "$T" --form full --carrier all --write >/dev/null; rc=$?
check "C6 roll back to full (exit 0)" test $rc -eq 0
snap "$T" > "$S/back.snap"; check "C6b every byte, link and the declaration equal the original" cmp -s "$S/orig.snap" "$S/back.snap"
check "C6c the root files are byte-identical to the checkout" bash -c 'for n in CLAUDE AGENTS GEMINI QWEN; do cmp -s "$1/$n.md" "$2/$n.md" || exit 1; done' _ "$T" "$FULLREF"

# C7 flip, change an anchor in canon and in the full texts, regenerate, roll back: the changed text wins
run "$T" --form core --carrier all --write >/dev/null
for n in CLAUDE AGENTS GEMINI QWEN; do printf '\nCHANGED-IN-FULL-TEXT-%s\n' "$n" >> "$T/carriers/full/$n.full.md"; done
sed -i 's/^### §11\.4\.9 — Batch/CHANGED-IN-CANON\n\n&/' "$T/Constitution.md"
python3 -I "$T/scripts/context/build_layers.py" --write --source "$T/Constitution.md" --out "$T/progressive" --config "$T/config/context" >/dev/null 2>&1
run "$T" --form core --carrier all --write --accept-full-change >/dev/null; check "C7 regenerate the thin form after a canon change (exit 0)" test $? -eq 0
run "$T" --form full --carrier all --write >/dev/null
check "C7b the rolled-back carriers hold the changed text, not the old one" bash -c 'for n in CLAUDE AGENTS GEMINI QWEN; do grep -q "CHANGED-IN-FULL-TEXT-$n" "$1/$n.md" || exit 1; done' _ "$T"
check "C7c the stale layers are refused (canon changed, layers not regenerated)" bash -c '
  printf "\nCHANGED-AGAIN\n" >> "$1/Constitution.md"; python3 -I "$2" --root "$1" --form core --carrier all --write >/dev/null 2>&1; [ $? -eq 2 ]' _ "$T" "$CG"

# C8 a failure after two carriers undoes everything (the third carrier fails)
rm -rf "${T:?}"; mk "$T"; snap "$T" > "$S/orig2.snap"
HELIX_CARRIER_GENERATE_FAIL_AFTER=2 run "$T" --form cards --carrier all --write >/dev/null 2>&1; rc=$?
check "C8 a failing write exits 2" test $rc -eq 2
snap "$T" > "$S/fail.snap"; check "C8b all four carriers and the declaration are unchanged after the failure" cmp -s "$S/orig2.snap" "$S/fail.snap"
check "C8c no staging file is left behind" bash -c '[ -z "$(find "$1" -name "*.tmp-cg" 2>/dev/null)" ]' _ "$T"

# C9 a size limit breach is refused and changes nothing
python3 - "$T/config/context/layer_limits.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["core_form_limit_bytes"]=100; json.dump(d,open(p,"w"))
PY
run "$T" --form core --carrier all --write --skip-layer-check >/dev/null 2>&1; check "C9 a core form over its limit is refused (exit 1)" test $? -eq 1
snap "$T" > "$S/lim.snap"; check "C9b the refusal changed nothing" cmp -s "$S/orig2.snap" "$S/lim.snap"

# C10 a tree with partly full carriers is refused and nothing is written
rm -rf "${T:?}"; mk "$T"
sed -i 's/^\(QWEN\.md\t\)full/\1core/' "$T/config/carrier_forms.tsv"
snap "$T" > "$S/p0.snap"
run "$T" --form cards --carrier all --write --skip-layer-check >/dev/null 2>&1; check "C10 partly full carriers are refused (exit 1)" test $? -eq 1
snap "$T" > "$S/p1.snap"; check "C10b the refusal changed nothing" cmp -s "$S/p0.snap" "$S/p1.snap"

# C10c a CONSISTENT partly-full tree (QWEN really thin, the other three full) is refused by the lockstep rule itself
rm -rf "${T:?}"; mk "$T"
run "$T" --form core --carrier all --emit "$S/pf" --skip-layer-check >/dev/null 2>&1
rm -f "$T/carriers/full/QWEN.full.md"; cp "$T/QWEN.md" "$T/carriers/full/QWEN.full.md"; cp "$S/pf/QWEN.md" "$T/QWEN.md"
sed -i 's/^\(QWEN\.md\t\)full\t[^\t]*/\1core\tcarriers\/full\/QWEN.full.md/' "$T/config/carrier_forms.tsv"
snap "$T" > "$S/pf0.snap"
run "$T" --form cards --carrier all --write --skip-layer-check >"$S/pf.out" 2>&1; rc=$?
check "C10c a consistent partly-full tree is refused (exit 1)" test $rc -eq 1
check "C10d ... by the lockstep rule" grep -q 'partly full' "$S/pf.out"
snap "$T" > "$S/pf1.snap"; check "C10e ... and nothing changed" cmp -s "$S/pf0.snap" "$S/pf1.snap"

# C12 a failing post-check undoes the whole write
rm -rf "${T:?}"; mk "$T"; snap "$T" > "$S/q0.snap"
printf '#!/usr/bin/env bash\nexit 1\n' > "$T/scripts/gates/lib/carrier_body.sh"
run "$T" --form cards --carrier all --write >/dev/null 2>&1; check "C12 a failing carrier_body --check after the write exits 2" test $? -eq 2
snap "$T" > "$S/q1.snap"; check "C12b the failed post-check restored every carrier" cmp -s "$S/q0.snap" "$S/q1.snap"

# C11 context_mode.sh
rm -rf "${T:?}"; mk "$T"
o="$("$T/scripts/context/context_mode.sh" status --root "$T")"; check "C11 status reports no mode, 4 full, router absent" bash -c 'grep -q "^mode=none" <<<"$1" && grep -q "carriers_full=4" <<<"$1" && grep -q "router=absent" <<<"$1"' _ "$o"
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null 2>&1; check "C11b progressive without a router is refused (exit 3)" test $? -eq 3
"$T/scripts/context/context_mode.sh" dual --root "$T" >/dev/null 2>&1; check "C11c dual without a router is refused (exit 3)" test $? -eq 3
HELIX_CONSTITUTION_MODE=bogus "$T/scripts/context/context_mode.sh" status --root "$T" >/dev/null 2>&1; check "C11d an unknown HELIX_CONSTITUTION_MODE is an error (exit 2)" test $? -eq 2
"$T/scripts/context/context_mode.sh" monolith --root "$T" >/dev/null; check "C11e monolith with full carriers writes the status line only" bash -c 'printf "HELIX-CTX MONOLITH\n" | cmp -s - "$1/.claude/rules/helix-monolith.md"' _ "$T"
: > "$T/scripts/context/router.py"
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null 2>&1; check "C11e2 an EMPTY router.py does not satisfy the router precondition (exit 3)" test $? -eq 3
printf 'def main(:\n' > "$T/scripts/context/router.py"
"$T/scripts/context/context_mode.sh" dual --root "$T" >/dev/null 2>&1; check "C11e3 a router.py that does not parse does not satisfy it (exit 3)" test $? -eq 3
printf 'print(1)\n' > "$T/scripts/context/router.py"
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null 2>&1; check "C11f progressive with full carriers is refused (exit 1)" test $? -eq 1
run "$T" --form cards --carrier all --write >/dev/null
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null; check "C11g progressive with thin carriers and a router is recorded" test $? -eq 0
check "C11h the progressive record removed the monolith rules file" test ! -e "$T/.claude/rules/helix-monolith.md"
"$T/scripts/context/context_mode.sh" monolith --root "$T" >/dev/null
check "C11i monolith with thin carriers imports the full text" grep -q '^@../../carriers/full/CLAUDE.full.md$' "$T/.claude/rules/helix-monolith.md"
check "C11j status after progressive/monolith reports the recorded mode" bash -c '"$1/scripts/context/context_mode.sh" status --root "$1" | grep -q "^mode=monolith"' _ "$T"

# ---- review round 2 (F1..F11): data safety, content, interrupts, refusals ----
# the layers were proven current above (C4, C7c); the checks below are about the carriers, so skip the 1 s layer check
run() { python3 -I "$CG" --root "$1" "${@:2}" --skip-layer-check; }
fresh() { rm -rf "${T:?}"; mk "$T"; snap "$T" > "$S/o.snap"; }
fsha() { ( cd "$1" && sha256sum CLAUDE.md AGENTS.md GEMINI.md QWEN.md | awk '{print $1}' | tr '\n' ' ' ); }
ORIGSHA="$(fsha "$FULLREF")"
fullsha() { ( cd "$1" && for n in CLAUDE AGENTS GEMINI QWEN; do sha256sum "carriers/full/$n.full.md" | awk '{print $1}'; done | tr '\n' ' ' ); }

# C13 the thin text really carries the layers: core.md, index.md and cards.json verbatim, in order; all four equal but for their name
fresh; run "$T" --form cards --carrier all --emit "$S/x13" >/dev/null
check "C13 the cards form holds core.md, then index.md, then cards.json verbatim" python3 -I - "$S/x13/CLAUDE.md" "$T/progressive" <<'PY'
import sys
t=open(sys.argv[1],encoding="utf-8").read(); d=sys.argv[2]
core=open(d+"/core.md",encoding="utf-8").read().rstrip("\n"); idx=open(d+"/index.md",encoding="utf-8").read().rstrip("\n"); cards=open(d+"/cards.json",encoding="utf-8").read().rstrip("\n")
a=t.find(core); b=t.find(idx); c=t.find(cards)
sys.exit(0 if 0<=a<b<c and "<!--" not in t[b-5:b] and len(cards)>1000 else 1)
PY
check "C13b the core form holds core.md and index.md verbatim and no cards" python3 -I - "$S/c1/CLAUDE.md" "$T/progressive" <<'PY'
import sys
t=open(sys.argv[1],encoding="utf-8").read(); d=sys.argv[2]
core=open(d+"/core.md",encoding="utf-8").read().rstrip("\n"); idx=open(d+"/index.md",encoding="utf-8").read().rstrip("\n"); cards=open(d+"/cards.json",encoding="utf-8").read().rstrip("\n")
sys.exit(0 if core in t and idx in t and cards[:200] not in t else 1)
PY
for n in AGENTS GEMINI QWEN; do check "C14 the thin $n.md (cards form) equals the thin CLAUDE.md but for the carrier names" bash -c 'diff <(sed -E "s/CLAUDE|AGENTS|GEMINI|QWEN/X/g" "$1/CLAUDE.md") <(sed -E "s/CLAUDE|AGENTS|GEMINI|QWEN/X/g" "$1/$2.md") >/dev/null' _ "$S/x13" "$n"; done
for n in CLAUDE AGENTS GEMINI QWEN; do check "C14c the thin $n.md points at its own full text carriers/full/$n.full.md" grep -qF "carriers/full/$n.full.md" "$S/x13/$n.md"; done
check "C14d ... and at no other carrier's full text" bash -c '! grep -F "carriers/full/" "$1/AGENTS.md" | grep -v AGENTS | grep -q .' _ "$S/x13"
check "C14b the index is not inside a comment: no line of the thin text opens an HTML comment" bash -c '! grep -q "<!--" "$1"' _ "$S/x13/CLAUDE.md"

# C15 file modes survive a flip and a roll back
fresh; chmod 640 "$T/CLAUDE.md"; chmod 600 "$T/QWEN.md"
run "$T" --form core --carrier all --write >/dev/null
check "C15 root modes are kept by the flip (640, 600)" test "$(stat -c %a "$T/CLAUDE.md")$(stat -c %a "$T/QWEN.md")" = "640600"
check "C15b the full-text files keep the modes of the old root files" test "$(stat -c %a "$T/carriers/full/CLAUDE.full.md")$(stat -c %a "$T/carriers/full/QWEN.full.md")" = "640600"
run "$T" --form full --carrier all --write >/dev/null
check "C15c modes survive the roll back" test "$(stat -c %a "$T/CLAUDE.md")$(stat -c %a "$T/QWEN.md")" = "640600"

# C16 --check looks at content: a hand-edited thin root is drift; the cards limit is enforced
fresh; run "$T" --form cards --carrier all --write >/dev/null
printf 'x\n' >> "$T/GEMINI.md"; run "$T" --form cards --carrier all --check >/dev/null 2>&1; check "C16 a hand-edited thin root is drift (exit 1)" test $? -eq 1
fresh; python3 - "$T/config/context/layer_limits.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["cards_form_limit_bytes"]=100; json.dump(d,open(p,"w"))
PY
run "$T" --form cards --carrier all --write --skip-layer-check >/dev/null 2>&1; check "C16b a cards form over its limit is refused (exit 1)" test $? -eq 1
snap "$T" > "$S/n.snap"; check "C16c the refusal changed nothing" cmp -s "$S/o.snap" "$S/n.snap"

# C17 an extra row in the declaration is an error and changes nothing
fresh; printf 'FOO.md\tfull\tcarriers/full/FOO.full.md\n' >> "$T/config/carrier_forms.tsv"; snap "$T" > "$S/o.snap"
run "$T" --form core --carrier all --write >/dev/null 2>&1; check "C17 a row for a non-carrier is an error (exit 2)" test $? -eq 2
snap "$T" > "$S/n.snap"; check "C17b nothing changed" cmp -s "$S/o.snap" "$S/n.snap"

# C18 a failure at every step restores every byte, link and the declaration; no temp file, no journal is left
fresh; HELIX_CARRIER_GENERATE_FAIL_AFTER_FULL=1 run "$T" --form cards --carrier all --write >/dev/null 2>&1; rc=$?
check "C18 failure after the four full texts, before any root (exit 2)" test $rc -eq 2
snap "$T" > "$S/n.snap"; check "C18b every byte, link and the declaration are as before" cmp -s "$S/o.snap" "$S/n.snap"
check "C18c no temp file and no journal remain" bash -c '[ -z "$(find "$1" \( -name ".*.cg-*" -o -name helix-carrier-journal \) 2>/dev/null)" ]' _ "$T"
for k in 1 2 3; do fresh; HELIX_CARRIER_GENERATE_FAIL_AFTER=$k run "$T" --form core --carrier all --write >/dev/null 2>&1; rc=$?
  snap "$T" > "$S/n.snap"; check "C18d failure after $k root carrier(s): exit 2 and state restored" bash -c '[ "$1" -eq 2 ] && cmp -s "$2" "$3"' _ $rc "$S/o.snap" "$S/n.snap"; done
fresh; run "$T" --form cards --carrier all --write >/dev/null; snap "$T" > "$S/o.snap"
HELIX_CARRIER_GENERATE_FAIL_AFTER=2 run "$T" --form full --carrier all --write >/dev/null 2>&1; rc=$?
snap "$T" > "$S/n.snap"; check "C18e a failing roll back to full is itself undone (exit 2, state as before)" bash -c '[ "$1" -eq 2 ] && cmp -s "$2" "$3"' _ $rc "$S/o.snap" "$S/n.snap"

# C19 SIGKILL after 2 of 4 root carriers: the journal exists, nothing reads a thin root as full text, the next run recovers
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1; rc=$?
check "C19 the killed run died by SIGKILL (137)" test $rc -eq 137
check "C19b the journal is on disk and the declaration still says full" bash -c '[ -f "$1/.git/helix-carrier-journal/journal.json" ] && awk -F"\t" "\$0!~/^#/ && \$2==\"full\"" "$1/config/carrier_forms.tsv" | wc -l | grep -qx 4' _ "$T"
check "C19c two roots are thin and two are still full text" test "$(grep -l '^> Generated thin carrier' "$T"/CLAUDE.md "$T"/AGENTS.md "$T"/GEMINI.md "$T"/QWEN.md | wc -l)" -eq 2
check "C19k at the moment of the kill the full text of every carrier is on disk outside the journal (root or a real full-text file)" python3 -I - "$T" "$FULLREF" <<'PY'
import hashlib,os,sys
t,r=sys.argv[1:3]
def h(p): return hashlib.sha256(open(p,"rb").read()).hexdigest()
bad=[]
for n in ("CLAUDE","AGENTS","GEMINI","QWEN"):
    want=h(r+"/%s.md"%n); rp=t+"/%s.md"%n; fp=t+"/carriers/full/%s.full.md"%n
    ok=(h(rp)==want) or (os.path.isfile(fp) and not os.path.islink(fp) and h(fp)==want)
    if not ok: bad.append(n)
sys.exit(1 if bad else 0)
PY
run "$T" --form full --carrier all --check >/dev/null 2>&1; check "C19d --check refuses to report the half-done tree as in form (exit 2)" test $? -eq 2
run "$T" --form full --carrier all --write >/dev/null 2>&1; check "C19e --form full --write recovers (exit 0)" test $? -eq 0
check "C19f the four root carriers are the original full text again" test "$(fsha "$T")" = "$ORIGSHA"
check "C19g every state is as before the killed run, and no journal remains" bash -c 'cmp -s "$1" <(cd "$2" && sha256sum CLAUDE.md AGENTS.md GEMINI.md QWEN.md config/carrier_forms.tsv; for n in CLAUDE AGENTS GEMINI QWEN; do printf "%s %s\n" "$n" "$(readlink carriers/full/$n.full.md || echo FILE)"; done) && [ ! -e "$2/.git/helix-carrier-journal" ]' _ "$S/o.snap" "$T"
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
run "$T" --form cards --carrier all --write >/dev/null 2>&1; check "C19h a later --write of ANOTHER form recovers first and then completes (exit 0)" test $? -eq 0
check "C19i the full texts are intact after recovery + flip" test "$(fullsha "$T")" = "$ORIGSHA"
check "C19j the form is cards for all four" test "$(awk -F'\t' '$0!~/^#/ && $2=="cards"' "$T/config/carrier_forms.tsv" | wc -l)" -eq 4

# C20 SIGTERM, SIGINT and SIGHUP while writing: undone, exit 2, nothing left
waitfor() { local f="$1" i; for i in $(seq 1 600); do [ -e "$f" ] && return 0; sleep 0.1; done; return 1; }
for sg in TERM INT HUP; do fresh; rm -f "$S/pause" "$S/pause.go"
  HELIX_CARRIER_GENERATE_PAUSE_FILE="$S/pause" python3 -I "$CG" --root "$T" --form core --carrier all --write >/dev/null 2>&1 &
  pid=$!
  waitfor "$S/pause" || { bad "C20 $sg: the run never reached the pause point (waited 60 s)"; kill -9 "$pid" 2>/dev/null; continue; }
  kill -"$sg" "$pid"; wait "$pid"; rc=$?
  snap "$T" > "$S/n.snap"; check "C20 SIG$sg during the write: exit 2 and every byte, link, declaration restored" bash -c '[ "$1" -eq 2 ] && cmp -s "$2" "$3" && [ ! -e "$4/.git/helix-carrier-journal" ]' _ $rc "$S/o.snap" "$S/n.snap" "$T"
done

# C21 a thin root declared `full` is never taken as full text (the journal is gone, the declaration was left full)
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
rm -f "$T"/.git/helix-carrier-journal/*; rmdir "$T/.git/helix-carrier-journal"; snap "$T" > "$S/d.snap"; before="$(fullsha "$T")"
for f in full core cards; do run "$T" --form $f --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/d2.snap"
  check "C21 --form $f --write on a thin-root-declared-full tree is refused (exit 1) and changes nothing" bash -c '[ "$1" -eq 1 ] && cmp -s "$2" "$3"' _ $rc "$S/d.snap" "$S/d2.snap"; done
check "C21b the full-text files are untouched" test "$(fullsha "$T")" = "$before"

# C22 --emit refuses the repository, its carriers and links; --check/--write/--emit are exclusive
fresh
run "$T" --form core --carrier all --emit "$T" >/dev/null 2>&1; check "C22 --emit into the repository root is refused (exit 1)" test $? -eq 1
ln -s "$T" "$S/lnk"; run "$T" --form core --carrier all --emit "$S/lnk" >/dev/null 2>&1; check "C22b --emit into a symlink that resolves to the root is refused (exit 1)" test $? -eq 1
run "$T" --form core --carrier all --emit "$T/carriers/full" >/dev/null 2>&1; check "C22c --emit into carriers/full is refused (exit 1)" test $? -eq 1
mkdir "$S/ed"; ln -s "$T/CLAUDE.md" "$S/ed/CLAUDE.md"; run "$T" --form core --carrier all --emit "$S/ed" >/dev/null 2>&1; check "C22d --emit through a symlink named like a carrier is refused (exit 1)" test $? -eq 1
snap "$T" > "$S/n.snap"; check "C22e none of this changed the tree" cmp -s "$S/o.snap" "$S/n.snap"
check "C22f the target of the planted symlink is unchanged" test "$(sha256sum < "$T/CLAUDE.md")" = "$(sha256sum < "$FULLREF/CLAUDE.md")"
run "$T" --form core --carrier all --check --write >/dev/null 2>&1; check "C22g --check --write is a usage error (64)" test $? -eq 64
run "$T" --form core --carrier all --emit "$S/q" --write >/dev/null 2>&1; check "C22h --emit D --write is a usage error (64)" test $? -eq 64
check "C22i ... and wrote nothing" bash -c '[ ! -e "$1/q" ]' _ "$S"
run "$T" --form core --form cards --carrier all --write >/dev/null 2>&1; check "C22j a repeated --form is a usage error (64)" test $? -eq 64

mkdir "$S/ed2"; printf 'victim\n' > "$S/v2"; ln -s "$S/v2" "$S/ed2/CLAUDE.md"; run "$T" --form core --carrier all --emit "$S/ed2" >/dev/null 2>&1
check "C22k --emit through a planted symlink to an unrelated file is refused and writes nothing through it" bash -c '[ "$1" -eq 1 ] && [ "$(cat "$2")" = victim ]' _ $? "$S/v2"

# C27 a damaged journal copy is never used (its sha256 is verified first) and is never deleted
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf 'x' >> "$T/.git/helix-carrier-journal/CLAUDE.md.root"; snap "$T" > "$S/d.snap"
run "$T" --form full --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/d2.snap"
check "C27 a journal copy that fails its sha256 is refused (exit 2), the tree is left as it was" bash -c '[ "$1" -eq 2 ] && cmp -s "$2" "$3"' _ $rc "$S/d.snap" "$S/d2.snap"
check "C27b the journal is kept" test -f "$T/.git/helix-carrier-journal/journal.json"

# C28 a thin root with the declaration and the links still saying `full` is not taken as the full text
fresh; run "$T" --form core --carrier all --emit "$S/x28" >/dev/null; cp "$S/x28/CLAUDE.md" "$T/CLAUDE.md"; snap "$T" > "$S/d.snap"
run "$T" --form core --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/d2.snap"
check "C28 a thin CLAUDE.md under a full declaration (links intact) is refused (exit 1), nothing changes" bash -c '[ "$1" -eq 1 ] && cmp -s "$2" "$3"' _ $rc "$S/d.snap" "$S/d2.snap"

# C23 --check compares with the recorded sha256: an emptied, thin or edited full text fails; --accept-full-change accepts a deliberate edit
fresh; run "$T" --form cards --carrier all --write >/dev/null
: > "$T/carriers/full/CLAUDE.full.md"; run "$T" --form cards --carrier all --check >/dev/null 2>&1; check "C23 an emptied full text fails --check (exit 1)" test $? -eq 1
run "$T" --form full --carrier all --write >/dev/null 2>&1; check "C23b ... and a roll back to full refuses to take it (exit 1)" test $? -eq 1
check "C23c the thin root was not replaced by the empty file" bash -c 'grep -q "^> Generated thin carrier" "$1/CLAUDE.md"' _ "$T"
cp "$T/CLAUDE.md" "$T/carriers/full/CLAUDE.full.md"; run "$T" --form full --carrier all --write >/dev/null 2>&1; check "C23d a thin file in place of the full text is refused (exit 1)" test $? -eq 1
fresh; run "$T" --form cards --carrier all --write >/dev/null
printf '\nedited\n' >> "$T/carriers/full/CLAUDE.full.md"
run "$T" --form cards --carrier all --check >/dev/null 2>&1; check "C23e an edited full text differs from the recorded sha256 (--check exit 1)" test $? -eq 1
run "$T" --form cards --carrier all --check --accept-full-change >/dev/null 2>&1; check "C23f --accept-full-change accepts a deliberate edit (exit 0)" test $? -eq 0
fresh; run "$T" --form full --carrier all --check >/dev/null 2>&1; run "$T" --form cards --carrier all --write >/dev/null; run "$T" --form full --carrier all --write >/dev/null
printf '\nedited\n' >> "$T/CLAUDE.md"; run "$T" --form full --carrier all --check >/dev/null 2>&1; check "C23g form full: a root that differs from the recorded sha256 fails --check (exit 1)" test $? -eq 1

# C24 planted symlink at a root carrier: refused, the target is untouched
fresh; printf 'victim\n' > "$S/victim"; rm "$T/QWEN.md"; ln -s "$S/victim" "$T/QWEN.md"
run "$T" --form core --carrier all --write >/dev/null 2>&1; check "C24 a symlinked root carrier is refused (exit 1)" test $? -eq 1
check "C24b the symlink target is unchanged" test "$(cat "$S/victim")" = victim
check "C24c the other carriers are unchanged" test "$(fsha "$T" | cut -d' ' -f1-3)" = "$(echo "$ORIGSHA" | cut -d' ' -f1-3)"

# C25 a second run is refused while the first holds the lock; errors are clean (no traceback)
fresh; python3 -I - "$T/.git/helix-carrier-generate.lock" "$S/held" <<'PY' &
import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600); fcntl.flock(fd, fcntl.LOCK_EX)
open(sys.argv[2], "w").write("1"); time.sleep(8)
PY
lp=$!; for _ in $(seq 1 50); do [ -e "$S/held" ] && break; sleep 0.1; done
run "$T" --form core --carrier all --write >/dev/null 2>&1; check "C25 a concurrent --write is refused with exit 75" test $? -eq 75
kill "$lp" 2>/dev/null; wait "$lp" 2>/dev/null
fresh; printf '{broken' > "$T/config/context/layer_limits.json"
run "$T" --form core --carrier all --write --skip-layer-check >"$S/e.out" 2>"$S/e.err"; rc=$?
check "C25b a damaged layer_limits.json is a clean error (exit 2, no traceback)" bash -c '[ "$1" -eq 2 ] && ! grep -q Traceback "$2"' _ $rc "$S/e.err"
run "$T" --form core --carrier all --emit "$T/CLAUDE.md/sub" --skip-layer-check >/dev/null 2>"$S/e.err"; rc=$?
check "C25c an unwritable --emit directory is a clean error (exit 2, no traceback)" bash -c '[ "$1" -eq 2 ] && ! grep -q Traceback "$2"' _ $rc "$S/e.err"
fresh; run "$T" --form cards --carrier all --write >/dev/null; rm "$T/config/context/layer_limits.json"
run "$T" --form full --carrier all --write >/dev/null 2>&1; check "C25d a roll back to full does not need layer_limits.json (exit 0)" test $? -eq 0
check "C25e ... and restores the original text" test "$(fsha "$T")" = "$ORIGSHA"

# C26 context_mode.sh: stale record, operator-owned rules file, symlinks
fresh; printf 'print(1)\n' > "$T/scripts/context/router.py"; run "$T" --form cards --carrier all --write >/dev/null
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null; rm "$T/scripts/context/router.py"
o="$("$T/scripts/context/context_mode.sh" status --root "$T")"; check "C26 status flags a recorded mode whose router is gone as STALE" bash -c 'grep -q "STALE" <<<"$1"' _ "$o"
fresh; mkdir -p "$T/.claude/rules"; printf 'operator text\n' > "$T/.claude/rules/helix-monolith.md"
"$T/scripts/context/context_mode.sh" monolith --root "$T" >/dev/null 2>&1; check "C26b an operator-owned helix-monolith.md is not overwritten (exit 1)" test $? -eq 1
check "C26c ... and is unchanged" test "$(cat "$T/.claude/rules/helix-monolith.md")" = "operator text"
fresh; mkdir -p "$S/elsewhere/rules"; ln -s "$S/elsewhere" "$T/.claude"
"$T/scripts/context/context_mode.sh" monolith --root "$T" >/dev/null 2>&1; check "C26d a symlinked .claude is refused (exit 1)" test $? -eq 1
check "C26e ... and nothing was written through it" test -z "$(ls -A "$S/elsewhere/rules")"

# ---- review round 3 (D1..D7) ----
journal_left() { [ -f "$1/.git/helix-carrier-journal/journal.json" ]; }
# C29 (D1, E1) a killed flip, then an operator edit of a full carrier: the next --write refuses, overwrites nothing, keeps the journal
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf '\nOPERATOR-EDIT-GEMINI\n' >> "$T/GEMINI.md"; printf '\nOPERATOR-EDIT-FULLFILE\n' >> "$T/carriers/full/CLAUDE.full.md"
cp "$T/GEMINI.md" "$S/g.edit"; cp "$T/carriers/full/CLAUDE.full.md" "$S/c.edit"
run "$T" --form full --carrier all --write >"$S/c29.out" 2>&1; rc=$?
check "C29 --write after a kill and a later edit is refused (exit 2) and says which file" bash -c '[ "$1" -eq 2 ] && grep -q "GEMINI.md" "$2" && grep -q "Nothing was overwritten" "$2"' _ $rc "$S/c29.out"
check "C29b the edited GEMINI.md and the edited full-text file are byte-identical to the edits" bash -c 'cmp -s "$1/GEMINI.md" "$2/g.edit" && cmp -s "$1/carriers/full/CLAUDE.full.md" "$2/c.edit"' _ "$T" "$S"
check "C29c the journal is kept" journal_left "$T"
run "$T" --form full --carrier all --abandon-journal >/dev/null 2>&1; check "C29d --abandon-journal only takes --root (usage error 64)" test $? -eq 64
python3 -I "$CG" --root "$T" --abandon-journal >/dev/null 2>&1; check "C29e --abandon-journal sets the journal aside (exit 0)" test $? -eq 0
check "C29f ... the journal is no longer in the way and its copies are in the backups area" bash -c '[ ! -e "$1/.git/helix-carrier-journal" ] && ls "$1"/.git/helix-carrier-backups/*abandoned*/journal.json >/dev/null' _ "$T"
check "C29g ... and the edits are still there" bash -c 'cmp -s "$1/GEMINI.md" "$2/g.edit"' _ "$T" "$S"
# C30 (D1, q3) a killed flip, git checkout of the carriers, newer canon text committed: --write refuses, the newer text is kept
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
for n in CLAUDE AGENTS GEMINI QWEN; do printf '\nNEWER-CANON-%s\n' "$n" > "$S/new.$n"; cat "$FULLREF/$n.md" "$S/new.$n" > "$T/$n.md"; done
rm -f "$T"/carriers/full/*.full.md; for n in CLAUDE AGENTS GEMINI QWEN; do ln -s "../../$n.md" "$T/carriers/full/$n.full.md"; done
before="$(fsha "$T")"
run "$T" --form cards --carrier all --write >/dev/null 2>&1; rc=$?
check "C30 newer committed text in the carriers: --write is refused (exit 2)" test $rc -eq 2
check "C30b the newer text is on disk in all four carriers, unchanged" test "$(fsha "$T")" = "$before"
check "C30c ... and the journal is kept" journal_left "$T"
# C31 (D1, E13) a root not yet written is edited while the writer runs: the writer stops, the edit survives
fresh; rm -f "$S/pause" "$S/pause.go"
HELIX_CARRIER_GENERATE_PAUSE_BEFORE=1 HELIX_CARRIER_GENERATE_PAUSE_FILE="$S/pause" python3 -I "$CG" --root "$T" --form core --carrier all --write >/dev/null 2>"$S/c31.err" &
pid=$!; waitfor "$S/pause" || { bad "C31 never reached the pause point"; kill -9 "$pid" 2>/dev/null; }
printf '\nEDIT-DURING-WRITE\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.edit"; : > "$S/pause.go"; wait "$pid"; rc=$?
check "C31 an edit of a not-yet-written root during the write fails the write (exit 2)" test $rc -eq 2
check "C31b the edited QWEN.md is byte-identical to the edit" cmp -s "$T/QWEN.md" "$S/q.edit"
check "C31c the other three roots are back to the original full text" bash -c 'cd "$1" && for n in CLAUDE AGENTS GEMINI; do cmp -s "$n.md" "$2/$n.md" || exit 1; done' _ "$T" "$FULLREF"
# C31d the same edit after the first root was written: the edit survives, the journal is kept, nothing is overwritten
fresh; rm -f "$S/pause" "$S/pause.go"
HELIX_CARRIER_GENERATE_PAUSE_FILE="$S/pause" python3 -I "$CG" --root "$T" --form core --carrier all --write >/dev/null 2>"$S/c31.err" &
pid=$!; waitfor "$S/pause" || { bad "C31d never reached the pause point"; kill -9 "$pid" 2>/dev/null; }
printf '\nEDIT-DURING-WRITE\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.edit"; : > "$S/pause.go"; wait "$pid"; rc=$?
check "C31d an edit made after the first root was written: exit 2, the edit is byte-identical, the journal is kept" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/QWEN.md" "$3" && [ -f "$2/.git/helix-carrier-journal/journal.json" ]' _ $rc "$T" "$S/q.edit"
# C40 (D1) the declaration is covered too: an edited carrier_forms.tsv after a kill is refused, not replaced
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf '# operator note\n' >> "$T/config/carrier_forms.tsv"; cp "$T/config/carrier_forms.tsv" "$S/f.edit"; asnap "$T" > "$S/pre.asnap"
run "$T" --form full --carrier all --write >"$S/c40.out" 2>&1; rc=$?; asnap "$T" > "$S/post.asnap"
check "C40b ... and NOTHING else was replaced (the roots stay as the killed run left them)" cmp -s "$S/pre.asnap" "$S/post.asnap"
check "C40 an edited carrier_forms.tsv after a kill is refused (exit 2), named, and left as edited" bash -c '[ "$1" -eq 2 ] && grep -q "carrier_forms.tsv" "$2" && cmp -s "$3/config/carrier_forms.tsv" "$4"' _ $rc "$S/c40.out" "$T" "$S/f.edit"
# C32 (D1) a rollback keeps a timestamped copy of every file it replaces
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
run "$T" --form full --carrier all --write >/dev/null 2>&1
check "C32 the rollback left a timestamped backup with the thin roots it replaced" bash -c 'b=$(ls -d "$1"/.git/helix-carrier-backups/*-rollback 2>/dev/null | head -1); [ -n "$b" ] && grep -q "^> Generated thin carrier" "$b/CLAUDE.md"' _ "$T"
# C33 (D2) --emit refuses every existing target this tool did not generate
fresh
mkdir -p "$S/other"; cp "$FULLREF"/*.md "$S/other/"; cp "$S/other/CLAUDE.md" "$S/other.snap"
run "$T" --form core --carrier all --emit "$S/other" >/dev/null 2>&1; rc=$?
check "C33 --emit into another checkout's root (full carriers there) is refused (exit 1)" test $rc -eq 1
check "C33b ... and its full carriers are untouched" bash -c 'for n in CLAUDE AGENTS GEMINI QWEN; do cmp -s "$1/$n.md" "$2/$n.md" || exit 1; done' _ "$S/other" "$FULLREF"
mkdir -p "$S/sub"; printf 'tracked carrier of a submodule\n' > "$S/sub/AGENTS.md"
run "$T" --form core --carrier all --emit "$S/sub" >/dev/null 2>&1; rc=$?
check "C33c --emit into a directory holding a small foreign AGENTS.md is refused (exit 1)" test $rc -eq 1
check "C33d ... and wrote nothing at all there" bash -c '[ "$(ls "$1" | wc -l)" -eq 1 ] && [ "$(cat "$1/AGENTS.md")" = "tracked carrier of a submodule" ]' _ "$S/sub"
mkdir -p "$S/dd"; mkdir "$S/dd/AGENTS.md"
run "$T" --form core --carrier all --emit "$S/dd" >/dev/null 2>&1; check "C33e --emit onto a directory named like a carrier is refused (exit 1)" test $? -eq 1
run "$T" --form core --carrier all --emit "$S/regen" >/dev/null 2>&1; run "$T" --form cards --carrier all --emit "$S/regen" >/dev/null 2>&1
check "C33f --emit over files this tool generated is allowed (regeneration, exit 0, cards form now)" bash -c 'grep -q "(form: cards)" "$1/CLAUDE.md"' _ "$S/regen"
# C34 (D3) the journal is retired by ONE rename; a directory without journal.json is removed by the next --write
fresh; run "$T" --form cards --carrier all --write >/dev/null 2>&1
check "C34 after a finished write no journal directory remains and the pre-write copies are a backup" bash -c '[ ! -e "$1/.git/helix-carrier-journal" ] && ls "$1"/.git/helix-carrier-backups/*-done/journal.json >/dev/null' _ "$T"
fresh; mkdir "$T/.git/helix-carrier-journal"; printf 'stray' > "$T/.git/helix-carrier-journal/CLAUDE.md.root"
run "$T" --form cards --carrier all --check >/dev/null 2>&1; check "C34b --check names a stale journal directory (exit 2)" test $? -eq 2
run "$T" --form cards --carrier all --write >"$S/c34.out" 2>&1; rc=$?
check "C34c a journal directory without journal.json is removed by --write, which then completes (exit 0)" bash -c '[ "$1" -eq 0 ] && [ ! -e "$2/.git/helix-carrier-journal" ]' _ $rc "$T"
python3 -I - "$CG" "$S" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cg", sys.argv[1]); cg = importlib.util.module_from_spec(spec); spec.loader.exec_module(cg)
d = os.path.join(sys.argv[2], "dropj"); os.mkdir(d)
for f in ("a.copy", "journal.json", "z.copy"):
    open(os.path.join(d, f), "w").write("x")
order = []; real_unlink = os.unlink
os.unlink = lambda p: (order.append(os.path.basename(p)), real_unlink(p))[1]
cg.drop_journal(d)
sys.exit(0 if order[0] == "journal.json" and not os.path.exists(d) else 1)
PY
check "C34d drop_journal removes journal.json FIRST (a kill never leaves a journal whose copies are gone)" test $? -eq 0
# C35 (D5 RA) temp files are created exclusively, never through a symlink, with a name that differs on every call
python3 -I - "$CG" "$S" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cg", sys.argv[1]); cg = importlib.util.module_from_spec(spec); spec.loader.exec_module(cg)
d = os.path.join(sys.argv[2], "tmpd"); os.mkdir(d); tgt = os.path.join(d, "T.md")
seen = []; real_open = os.open
def spy(p, fl, *a, **k):
    if os.path.dirname(p) == d and fl & os.O_CREAT: seen.append((os.path.basename(p), fl))
    return real_open(p, fl, *a, **k)
os.open = spy
cg.atomic_write(tgt, b"one", 0o644); cg.atomic_write(tgt, b"two", 0o644)
os.open = real_open
ok = len(seen) == 2 and seen[0][0] != seen[1][0] and all(f & os.O_EXCL and f & os.O_NOFOLLOW for _, f in seen)
# a planted symlink at the temp name is not written through
victim = os.path.join(sys.argv[2], "victim"); open(victim, "w").write("victim")
cg.secrets.token_hex = lambda n=8: "00" * n
name = os.path.basename(cg.tmp_name(tgt)); os.symlink(victim, os.path.join(d, name))
try:
    cg.atomic_write(tgt, b"three", 0o644)
except OSError:
    pass
ok = ok and open(victim).read() == "victim"
sys.exit(0 if ok else 1)
PY
check "C35 temp files: O_EXCL + O_NOFOLLOW, a new name per call, a planted symlink at the name is not written through" test $? -eq 0
# C36 (D5 RB) a full text edited after the last write is refused by --write too; --accept-full-change allows it
fresh; run "$T" --form cards --carrier all --write >/dev/null 2>&1
printf '\ndeliberate edit\n' >> "$T/carriers/full/AGENTS.full.md"; snap "$T" > "$S/e0.snap"
run "$T" --form core --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/e1.snap"
check "C36 --write refuses a full text that differs from the recorded sha256 (exit 1), nothing changes" bash -c '[ "$1" -eq 1 ] && cmp -s "$2" "$3"' _ $rc "$S/e0.snap" "$S/e1.snap"
run "$T" --form core --carrier all --write --accept-full-change >/dev/null 2>&1; check "C36b ... and --accept-full-change lets the same write through (exit 0)" test $? -eq 0
# C37 (D5 RC) a rollback that cannot finish keeps the journal; the next run completes it
fresh; HELIX_CARRIER_GENERATE_FAIL_AFTER=2 HELIX_CARRIER_GENERATE_FAIL_ROLLBACK=1 run "$T" --form core --carrier all --write >"$S/c37.out" 2>&1; rc=$?
check "C37 a failing write whose rollback also fails exits 2 and says the rollback did not finish" bash -c '[ "$1" -eq 2 ] && grep -q "rollback" "$2"' _ $rc "$S/c37.out"
check "C37b the journal is kept" journal_left "$T"
run "$T" --form full --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/n.snap"
check "C37c the next run completes the rollback: every byte, link and the declaration as before" bash -c '[ "$1" -eq 0 ] && cmp -s "$2" "$3"' _ $rc "$S/o.snap" "$S/n.snap"
# C38 (D5 RG) the result of a rollback is verified: a change after the restore is reported, the journal is kept
fresh; HELIX_CARRIER_GENERATE_FAIL_AFTER=2 HELIX_CARRIER_GENERATE_CORRUPT_ROLLBACK=1 run "$T" --form core --carrier all --write >"$S/c38.out" 2>&1; rc=$?
check "C38 a rollback whose read-back differs from the journal exits 2" test $rc -eq 2
check "C38b ... and keeps the journal" journal_left "$T"
# C39 (D6) a fresh clone has no recorded sha256: the tool says so, and a truncated full text is caught once recorded
fresh; run "$T" --form full --carrier all --check >/dev/null 2>"$S/c39.err"
check "C39 --check on a tree with no recorded sha256 names the gap (NOTE on stderr, exit 0 stays)" grep -q "NOTE: no recorded sha256" "$S/c39.err"
run "$T" --form cards --carrier all --write >/dev/null 2>&1; head -c 300000 "$T/carriers/full/CLAUDE.full.md" > "$S/trunc"; cp "$S/trunc" "$T/carriers/full/CLAUDE.full.md"
run "$T" --form cards --carrier all --check >/dev/null 2>&1; check "C39b once a write recorded the sha256 a truncated full text fails --check (exit 1)" test $? -eq 1

# ---- review round 4 (N1..N7): the write path is a compare-and-swap state machine ----
PD="$S/pd"
pstart() { # pstart POINT ARGS... : start `--root T ARGS` paused at test-hook point POINT (sets pid); waits for the pause
  local pt="$1"; shift; local safe="${pt//[:\/]/_}"; rm -rf "${PD:?}"; mkdir -p "$PD"
  HELIX_CARRIER_GENERATE_PAUSE_AT="$pt" HELIX_CARRIER_GENERATE_PAUSE_DIR="$PD" python3 -I "$CG" --root "$T" "$@" >"$S/p.out" 2>&1 &
  pid=$!
  waitfor "$PD/$safe.paused" || { bad "never reached the pause point $pt"; kill -9 "$pid" 2>/dev/null; return 1; }
}
prelease() { : > "$PD/${1//[:\/]/_}.go"; wait "$pid"; rc=$?; }
fulltext_alive() { # fulltext_alive DIR : the original full text of every carrier is in its root or in its real full-text file
  python3 -I - "$1" "$FULLREF" <<'PY'
import hashlib,os,sys
t,r=sys.argv[1:3]
def h(p): return hashlib.sha256(open(p,"rb").read()).hexdigest()
for n in ("CLAUDE","AGENTS","GEMINI","QWEN"):
    want=h(r+"/%s.md"%n); rp=t+"/%s.md"%n; fp=t+"/carriers/full/%s.full.md"%n
    if not ((h(rp)==want) or (os.path.isfile(fp) and not os.path.islink(fp) and h(fp)==want)): sys.exit(1)
PY
}
no_temps() { [ -z "$(find "$1" -name '.*.cg-*' 2>/dev/null)" ]; }
asnap() { snap "$1"; fullsha "$1"; for n in CLAUDE AGENTS GEMINI QWEN; do [ -L "$1/carriers/full/$n.full.md" ] && echo "link $n" || echo "file $n"; done; }
# C41 (N1) an edit made between the plan and the journal is refused, never recorded as the old state
fresh; pstart journal-start --form core --carrier all --write
printf '\nEDIT-N1\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.n1"; snap "$T" > "$S/e0.snap"; prelease journal-start
check "C41 an edit between the plan and the journal: refused (exit 1) with the reason, nothing else changed" bash -c '[ "$1" -eq 1 ] && grep -q "changed between the plan and the write" "$2"' _ $rc "$S/p.out"
snap "$T" > "$S/e1.snap"
check "C41b the edit is byte-identical, every other file is as before, no journal, no temp file" bash -c 'cmp -s "$1/QWEN.md" "$2" && cmp -s "$3" "$4" && [ ! -e "$1/.git/helix-carrier-journal" ]' _ "$T" "$S/q.n1" "$S/e0.snap" "$S/e1.snap"
check "C41b2 ... and no temp file is left" no_temps "$T"
fresh; pstart journal-mid --form core --carrier all --write
printf '\nEDIT-N1C\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.n1"; prelease journal-mid
check "C41c an edit of a root not yet copied into the journal (journal half made): refused (exit 1), edit intact, journal removed" bash -c '[ "$1" -eq 1 ] && cmp -s "$2/QWEN.md" "$3" && [ ! -e "$2/.git/helix-carrier-journal" ]' _ $rc "$T" "$S/q.n1"
fresh; pstart journal-mid --form core --carrier all --write
printf '\nEDIT-N1D\n' >> "$T/CLAUDE.md"; cp "$T/CLAUDE.md" "$S/c.n1"; prelease journal-mid
check "C41d an edit of a root ALREADY copied into the journal: the write stops (exit 2), the edit is intact, nothing was replaced" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/CLAUDE.md" "$3" && grep -q "Nothing was overwritten by this run" "$4"' _ $rc "$T" "$S/c.n1" "$S/p.out"
fresh; pstart plan-done --form core --carrier all --write
printf '# operator note\n' >> "$T/config/carrier_forms.tsv"; cp "$T/config/carrier_forms.tsv" "$S/f.n1"; prelease plan-done
check "C41e an edit of carrier_forms.tsv between the plan and the journal: refused (exit 1), edit intact" bash -c '[ "$1" -eq 1 ] && cmp -s "$2/config/carrier_forms.tsv" "$3"' _ $rc "$T" "$S/f.n1"
fresh; run "$T" --form cards --carrier all --write >/dev/null 2>&1; pstart journal-mid --form full --carrier all --write
printf '\nEDIT-N1F\n' >> "$T/carriers/full/AGENTS.full.md"; cp "$T/carriers/full/AGENTS.full.md" "$S/a.n1"; prelease journal-mid
check "C41f cards -> full: an edit of a full-text file between the plan and the journal: refused (exit 1), edit intact" bash -c '[ "$1" -eq 1 ] && cmp -s "$2/carriers/full/AGENTS.full.md" "$3"' _ $rc "$T" "$S/a.n1"
fresh; pstart journal-mid --form core --carrier all --write
rm -f "$T/carriers/full/AGENTS.full.md"; ln -s ../../GEMINI.md "$T/carriers/full/AGENTS.full.md"; prelease journal-mid
check "C41g a full-text LINK re-pointed between the plan and the journal: refused (exit 1), the link is as the operator left it" bash -c '[ "$1" -eq 1 ] && [ "$(readlink "$2/carriers/full/AGENTS.full.md")" = "../../GEMINI.md" ]' _ $rc "$T"
# C42 the last check is a compare-and-swap on the file that is actually displaced
fresh; pstart "replace:QWEN.md" --form core --carrier all --write
printf '\nEDIT-N1G\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.n1"; prelease "replace:QWEN.md"
check "C42 an edit made AFTER the last check and BEFORE the replace: not replaced (exit 2), edit byte-identical" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/QWEN.md" "$3" && grep -q "NOT replaced" "$4"' _ $rc "$T" "$S/q.n1" "$S/p.out"
check "C42b ... the full text of every carrier is still on disk, the journal is kept, no temp file is left" bash -c '[ -f "$1/.git/helix-carrier-journal/journal.json" ]' _ "$T"
check "C42c ... no temp file" no_temps "$T"
check "C42d ... the full text of every carrier is on disk outside the journal" fulltext_alive "$T"
fresh; run "$T" --form cards --carrier all --write >/dev/null 2>&1; pstart "link:AGENTS.full.md" --form full --carrier all --write
printf '\nEDIT-N1H\n' >> "$T/carriers/full/AGENTS.full.md"; cp "$T/carriers/full/AGENTS.full.md" "$S/a.n1"; prelease "link:AGENTS.full.md"
check "C42e cards -> full: an edit of a full-text file between the last check and the link: not replaced (exit 2), edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/carriers/full/AGENTS.full.md" "$3" && [ ! -L "$2/carriers/full/AGENTS.full.md" ]' _ $rc "$T" "$S/a.n1"
fresh; run "$T" --form cards --carrier all --write >/dev/null 2>&1; pstart before-links --form full --carrier all --write
printf '\nEDIT-N1I\n' >> "$T/carriers/full/AGENTS.full.md"; cp "$T/carriers/full/AGENTS.full.md" "$S/a.n1"; prelease before-links
check "C42f cards -> full: an edit just before the links: no link was replaced at all (exit 2), edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/carriers/full/AGENTS.full.md" "$3" && [ ! -L "$2/carriers/full/CLAUDE.full.md" ] && [ ! -L "$2/carriers/full/AGENTS.full.md" ]' _ $rc "$T" "$S/a.n1"
fresh; pstart before-declaration --form core --carrier all --write
printf '# operator note\n' >> "$T/config/carrier_forms.tsv"; cp "$T/config/carrier_forms.tsv" "$S/f.n1"; prelease before-declaration
check "C42g an edit of carrier_forms.tsv just before the declaration is written: exit 2, edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/config/carrier_forms.tsv" "$3"' _ $rc "$T" "$S/f.n1"
fresh; pstart "replace:carrier_forms.tsv" --form core --carrier all --write
printf '# operator note\n' >> "$T/config/carrier_forms.tsv"; cp "$T/config/carrier_forms.tsv" "$S/f.n1"; prelease "replace:carrier_forms.tsv"
check "C42i an edit of carrier_forms.tsv after the last check and before the replace: not replaced (exit 2), edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/config/carrier_forms.tsv" "$3"' _ $rc "$T" "$S/f.n1"
fresh; HELIX_CARRIER_GENERATE_NO_EXCHANGE=1 run "$T" --form cards --carrier all --write >/dev/null 2>"$S/c42.err"; rc=$?
HELIX_CARRIER_GENERATE_NO_EXCHANGE=1 run "$T" --form full --carrier all --write >/dev/null 2>&1; rc2=$?
snap "$T" > "$S/n.snap"
check "C42h without renameat2 the tool still flips and rolls back (exit 0, 0), says so once, and the round trip is byte-exact" bash -c '[ "$1" -eq 0 ] && [ "$2" -eq 0 ] && grep -q "renameat2 is not available" "$3" && cmp -s "$4" "$5"' _ $rc $rc2 "$S/c42.err" "$S/o.snap" "$S/n.snap"
# C43 (N2) the copies set aside by --abandon-journal are never pruned by later writes
fresh; printf '\nUNCOMMITTED-TEXT-N2\n' >> "$T/CLAUDE.md"; cp "$T/CLAUDE.md" "$S/n2.text"
HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
cp -a "$T/.git/helix-carrier-journal" "$S/jcopy"
for n in CLAUDE AGENTS GEMINI QWEN; do cp "$FULLREF/$n.md" "$T/$n.md"; rm -f "$T/carriers/full/$n.full.md"; ln -s "../../$n.md" "$T/carriers/full/$n.full.md"; done
run "$T" --form cards --carrier all --write >/dev/null 2>&1; rc=$?
check "C43 after a git checkout the journal holds the only copy of the text: --write refuses (exit 2)" test $rc -eq 2
python3 -I "$CG" --root "$T" --abandon-journal >"$S/c43.out" 2>&1; rc=$?
check "C43b --abandon-journal exits 0 and says the directory is never pruned and where the full text is" bash -c '[ "$1" -eq 0 ] && grep -q "NEVER pruned" "$2" && grep -q "fulltext" "$2"' _ $rc "$S/c43.out"
for f in cards full cards full cards full cards; do run "$T" --form $f --carrier all --write >/dev/null 2>&1 || bad "C43 ordinary write to $f failed"; done
HELIX_CARRIER_GENERATE_KILL_AFTER=1 run "$T" --form core --carrier all --write >/dev/null 2>&1; run "$T" --form cards --carrier all --write >/dev/null 2>&1
ab="$(ls -d "$T"/.git/helix-carrier-backups/*-abandoned | head -1)"
check "C43c after 7 ordinary writes and a killed and recovered one the abandoned copy of the text is still there, byte-identical" bash -c 'cmp -s "$1/CLAUDE.md.fulltext" "$2"' _ "$ab" "$S/n2.text"
check "C43d ... byte for byte every file of the abandoned journal equals the journal as it was" bash -c 'diff -r "$1" "$2" >/dev/null' _ "$S/jcopy" "$ab"
check "C43e ... and the ordinary backups were still pruned (at most 3 kept of EACH kind that is pruned)" bash -c 'for k in done undone rollback; do [ "$(ls -d "$1"/.git/helix-carrier-backups/*-$k 2>/dev/null | wc -l)" -le 3 ] || exit 1; done' _ "$T"
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1; python3 -I "$CG" --root "$T" --abandon-journal >/dev/null 2>&1
run "$T" --form full --carrier all --check >"$S/c43f.out" 2>&1
check "C43f a refusal after an abandon points at the set-aside copies" bash -c 'grep -q "set aside" "$1"' _ "$S/c43f.out"
fresh; bd="$T/.git/helix-carrier-backups"; mkdir -p "$bd"
for k in abandoned leftover replaced; do for j in 1 2 3 4 5; do mkdir "$bd/2020010${j}T000000Z-1-$k"; printf 'keep me' > "$bd/2020010${j}T000000Z-1-$k/x"; done; done
for i in 1 2 3 4 5 6; do mkdir "$bd/2020010${i}T000000Z-9-done"; printf 'old' > "$bd/2020010${i}T000000Z-9-done/x"; done
run "$T" --form cards --carrier all --write >/dev/null 2>&1
check "C43g only the kinds of finished runs are pruned: abandoned, leftover and replaced directories (5 each, more than the retention) all survive, done keeps 3" bash -c 'b="$1"; for k in abandoned leftover replaced; do [ "$(ls -d "$b"/*-$k | wc -l)" -eq 5 ] || exit 1; [ "$(cat "$b/20200101T000000Z-1-$k/x")" = "keep me" ] || exit 1; done; [ "$(ls -d "$b"/*-done | wc -l)" -eq 3 ]' _ "$bd"
# C44 (N3) the state of the full-text file and of a link are each checked on their own
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf '\nOPERATOR-EDIT-FULLFILE-ONLY\n' >> "$T/carriers/full/CLAUDE.full.md"; cp "$T/carriers/full/CLAUDE.full.md" "$S/c.edit"; asnap "$T" > "$S/pre.asnap"
run "$T" --form full --carrier all --write >"$S/c44.out" 2>&1; rc=$?; asnap "$T" > "$S/post.asnap"
check "C44a ... and NOTHING else was replaced (every root, link, full-text file and the declaration as before)" cmp -s "$S/pre.asnap" "$S/post.asnap"
check "C44 an edit of ONLY a full-text file after a kill: refused (exit 2), named, edit intact, journal kept" bash -c '[ "$1" -eq 2 ] && grep -q "CLAUDE.full.md" "$2" && cmp -s "$3/carriers/full/CLAUDE.full.md" "$4" && [ -f "$3/.git/helix-carrier-journal/journal.json" ]' _ $rc "$S/c44.out" "$T" "$S/c.edit"
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf 'other full text\n' > "$S/other.target"; rm -f "$T/carriers/full/GEMINI.full.md"; ln -s "$S/other.target" "$T/carriers/full/GEMINI.full.md"; asnap "$T" > "$S/pre.asnap"
run "$T" --form full --carrier all --write >"$S/c44b.out" 2>&1; rc=$?; asnap "$T" > "$S/post.asnap"
check "C44b0 ... and NOTHING else was replaced" cmp -s "$S/pre.asnap" "$S/post.asnap"
check "C44b a full-text path replaced by a link to an unexpected target: refused (exit 2), the link is untouched" bash -c '[ "$1" -eq 2 ] && [ "$(readlink "$2/carriers/full/GEMINI.full.md")" = "$3" ]' _ $rc "$T" "$S/other.target"
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
printf '\nOPERATOR-EDIT-ROOT-ONLY\n' >> "$T/GEMINI.md"; cp "$T/GEMINI.md" "$S/g.edit"; asnap "$T" > "$S/pre.asnap"
run "$T" --form full --carrier all --write >"$S/c44c.out" 2>&1; rc=$?; asnap "$T" > "$S/post.asnap"
check "C44c0 ... and NOTHING else was replaced" cmp -s "$S/pre.asnap" "$S/post.asnap"
check "C44c an edit of ONLY a root carrier after a kill: refused (exit 2), edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/GEMINI.md" "$3"' _ $rc "$T" "$S/g.edit"
# C45 (N4) temp files of a killed run are removed by the next --write; bytes the journal does not know are kept aside
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
cp "$FULLREF/CLAUDE.md" "$T/.CLAUDE.md.cg-0123456789abcdef"
printf 'partial garbage 1' > "$T/.AGENTS.md.cg-fedcba9876543210"; printf 'partial garbage 2' > "$T/carriers/full/.QWEN.full.md.cg-aaaaaaaaaaaaaaaa"
printf 'partial garbage 3' > "$T/config/.carrier_forms.tsv.cg-bbbbbbbbbbbbbbbb"; printf 'x' > "$T/.git/.helix-carrier-state.json.cg-cccccccccccccccc"
ln -s /nonexistent/where "$T/.GEMINI.md.cg-dddddddddddddddd"
run "$T" --form full --carrier all --write >"$S/c45.out" 2>&1; rc=$?
lo="$(ls -d "$T"/.git/helix-carrier-backups/*-leftover | head -1)"
check "C45 the next --write recovers (exit 0) and no temp file is left anywhere in the tree or the git directory" bash -c '[ "$1" -eq 0 ] && [ -z "$(find "$2" -name ".*.cg-*" 2>/dev/null)" ]' _ $rc "$T"
check "C45b the temps that held bytes the journal does not know were copied to a leftover directory first (4 files, bytes identical)" bash -c 'l="$1"; [ "$(ls "$l" | wc -l)" -eq 4 ] && grep -rlx "partial garbage 1" "$l" >/dev/null && grep -rlx "partial garbage 2" "$l" >/dev/null && grep -rlx "partial garbage 3" "$l" >/dev/null && grep -rl "link -> /nonexistent/where" "$l" >/dev/null' _ "$lo"
fresh; printf 'x' > "$T/.CLAUDE.md.cg-0123456789abcdef"; run "$T" --form full --carrier all --check >"$S/c45c.out" 2>"$S/c45c.err"; rc=$?
check "C45c --check names a leftover temp file on stderr and still exits 0" bash -c '[ "$1" -eq 0 ] && grep -q "temp file" "$2"' _ $rc "$S/c45c.err"
fresh; HELIX_CARRIER_GENERATE_KILL_AFTER=2 run "$T" --form core --carrier all --write >/dev/null 2>&1
mkdir -p "$T/.git/helix-carrier-backups/29991231T000000Z-1-rollback"; printf 'half a copy' > "$T/.git/helix-carrier-backups/29991231T000000Z-1-rollback/.config__carrier_forms.tsv.cg-0011223344556677"
run "$T" --form full --carrier all --write >"$S/c45d.out" 2>&1; rc=$?
check "C45d a temp file inside a backup directory (a kill while a backup copy was written) is removed by the next --write" bash -c '[ "$1" -eq 0 ] && [ -z "$(find "$2" -name ".*.cg-*" 2>/dev/null)" ]' _ $rc "$T"
# C46 (N5) --emit replaces only byte-exact generated text, and never in the root of another checkout
fresh; run "$T" --form core --carrier all --emit "$S/em1" >/dev/null 2>&1; printf 'operator note\n' >> "$S/em1/CLAUDE.md"; cp "$S/em1/CLAUDE.md" "$S/em1.note"
run "$T" --form core --carrier all --emit "$S/em1" >/dev/null 2>&1; rc=$?
check "C46 a generated file with an operator note appended is refused (exit 1) and kept" bash -c '[ "$1" -eq 1 ] && cmp -s "$2/CLAUDE.md" "$3"' _ $rc "$S/em1" "$S/em1.note"
run "$T" --form core --carrier all --emit "$S/em2" >/dev/null 2>&1; sed -i '1s/$/ x/' "$S/em2/GEMINI.md"; cp "$S/em2/GEMINI.md" "$S/em2.note"
run "$T" --form core --carrier all --emit "$S/em2" >/dev/null 2>&1; rc=$?
check "C46b a thin file that is not byte-identical to this checkout's generated text (stale or from elsewhere) is refused (exit 1) and kept" bash -c '[ "$1" -eq 1 ] && cmp -s "$2/GEMINI.md" "$3"' _ $rc "$S/em2" "$S/em2.note"
mkdir -p "$S/em3"; ( cd "$S/em3" && git init -q . ); run "$T" --form core --carrier all --emit "$S/em3" >/dev/null 2>&1; rc=$?
check "C46c a DIR that is the root of a git work tree is refused (exit 1), nothing written" bash -c '[ "$1" -eq 1 ] && [ "$(ls "$2" | wc -l)" -eq 0 ]' _ $rc "$S/em3"
mkdir -p "$S/em4/config"; : > "$S/em4/config/carrier_forms.tsv"; run "$T" --form core --carrier all --emit "$S/em4" >/dev/null 2>&1; rc=$?
check "C46d a DIR with this tool's layout (config/carrier_forms.tsv) is refused (exit 1), nothing written" bash -c '[ "$1" -eq 1 ] && [ ! -e "$2/CLAUDE.md" ]' _ $rc "$S/em4"
run "$T" --form core --carrier all --emit "$S/em5" >/dev/null 2>&1; pstart "replace:CLAUDE.md" --form cards --carrier all --emit "$S/em5"
printf 'late note\n' >> "$S/em5/CLAUDE.md"; cp "$S/em5/CLAUDE.md" "$S/em5.note"; prelease "replace:CLAUDE.md"
check "C46e an edit of an --emit target between the check and the replace: not replaced (exit 2), edit intact, says what was written" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/CLAUDE.md" "$3" && grep -q "Already written by this run" "$4"' _ $rc "$S/em5" "$S/em5.note" "$S/p.out"
# C47 (N6) a refusal says what the run already replaced, and only says "nothing" when that is true
fresh; rm -f "$S/pause" "$S/pause.go"
HELIX_CARRIER_GENERATE_PAUSE_FILE="$S/pause" python3 -I "$CG" --root "$T" --form core --carrier all --write >/dev/null 2>"$S/c47.err" &
pid=$!; waitfor "$S/pause" || { bad "C47 never reached the pause point"; kill -9 "$pid" 2>/dev/null; }
printf '\nEDIT-N6\n' >> "$T/QWEN.md"; : > "$S/pause.go"; wait "$pid"; rc=$?
check "C47 an edit after the first root was written: exit 2, the message does NOT claim that nothing was overwritten and names what was replaced" bash -c '[ "$1" -eq 2 ] && ! grep -q "Nothing was overwritten" "$2" && grep -q "ALREADY replaced" "$2" && grep -q "CLAUDE.md" "$2"' _ $rc "$S/c47.err"
# C48 (N7) a rollback that keeps failing does not add one backup directory per attempt
fresh; HELIX_CARRIER_GENERATE_FAIL_AFTER=2 HELIX_CARRIER_GENERATE_FAIL_ROLLBACK=1 run "$T" --form core --carrier all --write >/dev/null 2>&1
for i in 1 2 3 4; do HELIX_CARRIER_GENERATE_FAIL_ROLLBACK=1 run "$T" --form full --carrier all --write >/dev/null 2>&1; done
check "C48 five failing rollback attempts leave ONE rollback backup directory" test "$(ls -d "$T"/.git/helix-carrier-backups/*-rollback* 2>/dev/null | wc -l)" -eq 1
run "$T" --form full --carrier all --write >/dev/null 2>&1; rc=$?; snap "$T" > "$S/n.snap"
check "C48b the next normal run completes the rollback: state as before" bash -c '[ "$1" -eq 0 ] && cmp -s "$2" "$3"' _ $rc "$S/o.snap" "$S/n.snap"
# C49 the journal is retired by ONE rename; across file systems it is copied, verified, then dropped
python3 -I - "$CG" "$S" "$T" <<'PY'
import errno, importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cg", sys.argv[1]); cg = importlib.util.module_from_spec(spec); spec.loader.exec_module(cg)
root = sys.argv[3]; ctx = cg.Ctx(root)
def mkj():
    os.mkdir(ctx.jdir)
    for f, c in (("CLAUDE.md.root", b"root"), ("journal.json", b"{}")):
        open(os.path.join(ctx.jdir, f), "wb").write(c)
mkj()
ren, unl = [], []; r0, u0 = os.rename, os.unlink
os.rename = lambda a, b: (ren.append(a), r0(a, b))[1]
os.unlink = lambda p: (unl.append(p), u0(p))[1]
cg.retire_journal(ctx, "done")
os.rename, os.unlink = r0, u0
ok = ren.count(ctx.jdir) == 1 and not any(p.startswith(ctx.jdir + "/") for p in unl) and not os.path.exists(ctx.jdir)
mkj()
def exdev(a, b):
    if a == ctx.jdir: raise OSError(errno.EXDEV, "cross-device")
    return r0(a, b)
os.rename = exdev
cg.retire_journal(ctx, "done")
os.rename = r0
dones = sorted(d for d in os.listdir(os.path.join(ctx.gitdir, "helix-carrier-backups")) if d.endswith("-done") or "-done-" in d)
last = os.path.join(ctx.gitdir, "helix-carrier-backups", dones[-1])
ok = ok and not os.path.exists(ctx.jdir) and open(os.path.join(last, "CLAUDE.md.root"), "rb").read() == b"root" and os.path.exists(os.path.join(last, "journal.json"))
sys.exit(0 if ok else 1)
PY
check "C49 retire_journal: ONE rename of the directory and no file is unlinked; on EXDEV the copies are made, verified, then the journal is dropped" test $? -eq 0
# C50 abandon takes the lock: it cannot move a journal that a running write is still making
fresh; pstart journal-mid --form core --carrier all --write
python3 -I "$CG" --root "$T" --abandon-journal >/dev/null 2>"$S/c50.err"; rc50=$?
prelease journal-mid
check "C50 --abandon-journal while a write holds the lock: exit 75, and the write is not disturbed (exit 0)" bash -c '[ "$1" -eq 75 ] && [ "$2" -eq 0 ]' _ $rc50 $rc
# C51 the compare-and-swap itself (unit): a path that appears or changes is refused, a known state is replaced
python3 -I - "$CG" "$S" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cg", sys.argv[1]); cg = importlib.util.module_from_spec(spec); spec.loader.exec_module(cg)
d = os.path.join(sys.argv[2], "casd"); os.mkdir(d); p = os.path.join(d, "T.md"); ok = True
cg.atomic_write(p, b"new", 0o644, expect={"absent"}); ok = ok and open(p, "rb").read() == b"new"
try:
    cg.atomic_write(p, b"x", 0o644, expect={"absent"}); ok = False   # appeared: refused
except cg.Changed:
    pass
ok = ok and open(p, "rb").read() == b"new"
try:
    cg.atomic_write(p, b"x", 0o644, expect={"sha:" + cg.sha(b"other")}); ok = False
except cg.Changed:
    pass
ok = ok and open(p, "rb").read() == b"new" and not [f for f in os.listdir(d) if f != "T.md"]
cg.atomic_write(p, b"third", 0o644, expect={"sha:" + cg.sha(b"new")}); ok = ok and open(p, "rb").read() == b"third"
l = os.path.join(d, "L"); os.symlink("a", l)
try:
    cg.atomic_link(l, "b", expect={"link:z"}); ok = False
except cg.Changed:
    pass
cg.atomic_link(l, "b", expect={"link:a"}); ok = ok and os.readlink(l) == "b" and sorted(os.listdir(d)) == ["L", "T.md"]
sys.exit(0 if ok else 1)
PY
check "C51 compare-and-swap: absent/known states are replaced, anything else is refused and left alone, no temp file remains" test $? -eq 0
# C52 (R3E2) a root edited AFTER it was written and BEFORE the declaration: the declaration is not written at all
fresh; pstart before-declaration --form core --carrier all --write
printf '\nEDIT-R3E2\n' >> "$T/QWEN.md"; cp "$T/QWEN.md" "$S/q.r3"; cp "$T/config/carrier_forms.tsv" "$S/f.r3"; prelease before-declaration
check "C52 a root edited after its replace and before the declaration: exit 2, the declaration was NOT replaced, the edit is intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/QWEN.md" "$3" && cmp -s "$2/config/carrier_forms.tsv" "$4"' _ $rc "$T" "$S/q.r3" "$S/f.r3"
# C53 (N18) the declaration edited after the journal and before the first replace: nothing at all is replaced
fresh; pstart write-start --form core --carrier all --write
printf '# operator note\n' >> "$T/config/carrier_forms.tsv"; cp "$T/config/carrier_forms.tsv" "$S/f.n18"; asnap "$T" > "$S/n18.0"; prelease write-start
asnap "$T" > "$S/n18.1"
check "C53 the declaration edited after the journal, before the first replace: exit 2, no root and no full text replaced or created, edit intact" bash -c '[ "$1" -eq 2 ] && cmp -s "$2/config/carrier_forms.tsv" "$3" && cmp -s "$4" "$5" && [ ! -f "$2/carriers/full/CLAUDE.full.md" -o -L "$2/carriers/full/CLAUDE.full.md" ]' _ $rc "$T" "$S/f.n18" "$S/n18.0" "$S/n18.1"
check "C53b ... and no temp file" no_temps "$T"
# C54 (N02) the pre-check of the replace is the ONLY protection where the exchange is not used
python3 -I - "$CG" "$S" <<'PY'
import importlib.util, os, sys
os.environ["HELIX_CARRIER_GENERATE_NO_EXCHANGE"] = "1"
spec = importlib.util.spec_from_file_location("cg", sys.argv[1]); cg = importlib.util.module_from_spec(spec); spec.loader.exec_module(cg)
d = os.path.join(sys.argv[2], "casn"); os.mkdir(d); p = os.path.join(d, "T.md"); ok = True
open(p, "wb").write(b"operator edit")
try:
    cg.atomic_write(p, b"x", 0o644, expect={"sha:" + cg.sha(b"known")}); ok = False
except cg.Changed:
    pass
ok = ok and open(p, "rb").read() == b"operator edit" and sorted(os.listdir(d)) == ["T.md"]
cg.atomic_write(p, b"y", 0o644, expect={"sha:" + cg.sha(b"operator edit")}); ok = ok and open(p, "rb").read() == b"y"
sys.exit(0 if ok else 1)
PY
check "C54 without the exchange, an unknown state is refused before the replace (edit intact, no temp), a known one is replaced" test $? -eq 0
# C55 round-2 checks (an independent review of round 1): operator note in a thin root, signals and a second edit around
# the exchange, a failing undo, the fallbacks and refusals no other check reaches, retention per kind, truthful messages
mk "$S/r2full" && mk "$S/r2core" && run "$S/r2core" --form core --carrier all --write >/dev/null 2>&1 || { echo "setup failed: round-2 masters"; exit 2; }
mkdir -p "$S/r2w"
python3 -I "$REAL/tests/context/carrier_generate_round2_probe.py" "$CG" "$S/r2full" "$S/r2core" "$S/r2w" > "$S/r2.out" 2>&1; r2rc=$?
while IFS= read -r l; do case "$l" in "ok   "*) pass=$((pass+1)); echo "$l";; "FAIL "*) bad "${l#FAIL }";; esac; done < "$S/r2.out"
check "C55 the round-2 probe ran to its end (exit 0, no crash)" test $r2rc -eq 0
check "C55b docs and docstring state the open-file-handle limit and no longer claim a single window" bash -c 'grep -qi "open file" "$1/docs/scripts/carrier_generate.md" && grep -qi "open file\|held the old file" "$2" && ! grep -q "the one window left" "$2" "$1/docs/scripts/carrier_generate.md"' _ "$REAL" "$CG"
check "C55c no personal host path in the shipped matrix script, its evidence tables or the tool" bash -c '! grep -rn "/home/[a-z]" "$1/scripts/context/thin_tree_matrix.sh" "$1/scripts/context/carrier_generate.py" "$1"/docs/qa/ctx_wp5b/*.tsv >/dev/null' _ "$REAL"
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
