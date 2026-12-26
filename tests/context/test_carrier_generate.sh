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
bad() { fail=$((fail+1)); echo "FAIL $*"; }
check() { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }

mk() { # mk DIR: a scratch tree with everything the generator reads
  local d="$1"; mkdir -p "$d"
  ( cd "$REAL" && cp -a Constitution.md CLAUDE.md AGENTS.md GEMINI.md QWEN.md progressive carriers config "$d"/ ) || return 1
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
check "C4d carriers/full/CLAUDE.full.md is now a real file with the original bytes" bash -c '[ ! -L "$1/carriers/full/CLAUDE.full.md" ] && cmp -s "$1/carriers/full/CLAUDE.full.md" "$2"' _ "$T" "$REAL/CLAUDE.md"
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
check "C6c the root files are byte-identical to the checkout" bash -c 'for n in CLAUDE AGENTS GEMINI QWEN; do cmp -s "$1/$n.md" "$2/$n.md" || exit 1; done' _ "$T" "$REAL"

# C7 flip, change an anchor in canon and in the full texts, regenerate, roll back: the changed text wins
run "$T" --form core --carrier all --write >/dev/null
for n in CLAUDE AGENTS GEMINI QWEN; do printf '\nCHANGED-IN-FULL-TEXT-%s\n' "$n" >> "$T/carriers/full/$n.full.md"; done
sed -i 's/^### §11\.4\.9 — Batch/CHANGED-IN-CANON\n\n&/' "$T/Constitution.md"
python3 -I "$T/scripts/context/build_layers.py" --write --source "$T/Constitution.md" --out "$T/progressive" --config "$T/config/context" >/dev/null 2>&1
run "$T" --form core --carrier all --write >/dev/null; check "C7 regenerate the thin form after a canon change (exit 0)" test $? -eq 0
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
touch "$T/scripts/context/router.py"
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null 2>&1; check "C11f progressive with full carriers is refused (exit 1)" test $? -eq 1
run "$T" --form cards --carrier all --write >/dev/null
"$T/scripts/context/context_mode.sh" progressive --root "$T" >/dev/null; check "C11g progressive with thin carriers and a router is recorded" test $? -eq 0
check "C11h the progressive record removed the monolith rules file" test ! -e "$T/.claude/rules/helix-monolith.md"
"$T/scripts/context/context_mode.sh" monolith --root "$T" >/dev/null
check "C11i monolith with thin carriers imports the full text" grep -q '^@../../carriers/full/CLAUDE.full.md$' "$T/.claude/rules/helix-monolith.md"
check "C11j status after progressive/monolith reports the recorded mode" bash -c '"$1/scripts/context/context_mode.sh" status --root "$1" | grep -q "^mode=monolith"' _ "$T"

echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
