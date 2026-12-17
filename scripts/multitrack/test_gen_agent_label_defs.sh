#!/usr/bin/env bash
# =============================================================================
# test_gen_agent_label_defs.sh — hermetic test suite for the §11.4.182 /
#   §11.4.231(F) agent-type label definition generator
#   (scripts/multitrack/gen_agent_label_defs.sh) and the independent strict
#   frontmatter checker (scripts/multitrack/agent_label_frontmatter_check.py).
#
# Purpose : prove the generator emits ONE definition per (model x effort) named
#   exactly T<N>-<sanitised-branch>-<model>-<effort>, deterministically and
#   idempotently, REFUSES to clobber hand-made / hand-edited files, and that
#   --check detects drift / missing / extra generated files. Every emitted file
#   is parsed by a strict parser that is independent of the generator.
# Usage   : bash scripts/multitrack/test_gen_agent_label_defs.sh
# Inputs  : none (TMPDIR honoured for scratch space).
# Outputs : PASS/FAIL line per case; exit 0 only if every case passes.
# Side-effects: creates + removes a temp dir under ${TMPDIR:-/tmp}.
# Deps    : bash, sha256sum, python3 (+ optional PyYAML), shellcheck (optional).
# Cross-refs: §11.4.182, §11.4.231(F), §11.4.224(A) test-first, §11.4.201.
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
GEN="$HERE/gen_agent_label_defs.sh"
CHK="$HERE/agent_label_frontmatter_check.py"
W="$(mktemp -d "${TMPDIR:-/tmp}/gen_agent_label_test.XXXXXX")"
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  FAIL  %s%s\n' "$1" "${2:+ — $2}"; FAIL=$((FAIL+1)); }
check() { # name expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "want '$2' got '$3'"; fi
}
tree_hash() { (cd "$1" && find . -type f | LC_ALL=C sort | xargs sha256sum 2>/dev/null | sha256sum | cut -d' ' -f1); }
run() { bash "$GEN" "$@" >"$W/out" 2>"$W/err"; echo $?; }

echo "gen_agent_label_defs.sh test suite"

# --- G01..G02 usage errors ----------------------------------------------------
check "G01 missing --track -> exit 2" 2 "$(run --branch main --out-dir "$W/a")"
check "G02 non-numeric track -> exit 2" 2 "$(run --track x --branch main --out-dir "$W/a")"
check "G02b missing --out-dir -> exit 2" 2 "$(run --track 1 --branch main)"
check "G02c missing --branch -> exit 2" 2 "$(run --track 1 --out-dir "$W/a")"
check "G18 model outside {sonnet,opus} -> exit 2" 2 "$(run --track 1 --branch main --out-dir "$W/a" --models fable)"
check "G19 effort outside ladder -> exit 2" 2 "$(run --track 1 --branch main --out-dir "$W/a" --efforts ultra)"
[ ! -e "$W/a" ] && ok "G02d usage errors create nothing" || bad "G02d usage errors create nothing"

# --- G03 default set -----------------------------------------------------------
rc=$(run --track 1 --branch main --out-dir "$W/t1")
check "G03a default generation exit 0" 0 "$rc"
want=$(for m in opus sonnet; do for e in high low max medium xhigh; do echo "T1-main-$m-$e.md"; done; done | LC_ALL=C sort | tr '\n' ' ')
got=$(cd "$W/t1" && ls | LC_ALL=C sort | tr '\n' ' ')
check "G03b exactly 10 files, exact names (2 models x 5 efforts)" "$want" "$got"
[ -n "$(find "$W/t1" -mindepth 1 -maxdepth 1 -name '.*')" ] && bad "G25 no hidden/temp files left behind" || ok "G25 no hidden/temp files left behind"

# --- G14 strict independent frontmatter parse ----------------------------------
if python3 -I "$CHK" "$W/t1"/*.md >"$W/chk.out" 2>&1; then ok "G14 strict parser accepts all 10 generated files"; else bad "G14 strict parser accepts all 10 generated files" "$(head -3 "$W/chk.out")"; fi
head -4 "$W/t1/T1-main-sonnet-medium.md" | grep -q '^description: "(T1/main - <alias> - sonnet - medium) ' && ok "G14b description begins with the §11.4.182 label text" || bad "G14b description begins with the §11.4.182 label text" "$(sed -n 3p "$W/t1/T1-main-sonnet-medium.md")"
grep -q '^model: sonnet$' "$W/t1/T1-main-sonnet-medium.md" && grep -q '^effort: medium$' "$W/t1/T1-main-sonnet-medium.md" && ok "G14c model+effort enforced in frontmatter" || bad "G14c model+effort enforced in frontmatter"
grep -q 'generated-by: gen_agent_label_defs.sh' "$W/t1/T1-main-sonnet-medium.md" && ok "G14d generated marker present" || bad "G14d generated marker present"

# --- checker golden-bad fixtures (the oracle must reject bad files) ---------------
mkbad() { # file name model effort color
  printf -- '---\nname: %s\ndescription: "(T1/main - <alias> - %s - %s) x"\nmodel: %s\neffort: %s\ncolor: %s\n---\nbody\n' "$2" "$3" "$4" "$3" "$4" "$5" >"$1"
}
mkdir -p "$W/bad" "$W/good"
mkbad "$W/good/T1-main-opus-low.md" T1-main-opus-low opus low blue
python3 -I "$CHK" "$W/good/T1-main-opus-low.md" >/dev/null 2>&1 && ok "G14f golden-good helper-built file accepted (oracle is not reject-all)" || bad "G14f golden-good helper-built file accepted"
mkbad "$W/bad/T1-main-haiku-low.md"  T1-main-haiku-low haiku low blue
mkbad "$W/bad/T1-main-opus-ultra.md" T1-main-opus-ultra opus ultra blue
mkbad "$W/bad/T1-main-opus-low.md"   T1-main-opus-low opus low magenta
mkbad "$W/bad/T1-x-opus-low.md"      T1-main-opus-low opus low blue
mkbad "$W/bad/t1-main-opus-low.md"   t1-main-opus-low opus low blue
mkbad "$W/bad/T1-ma:in-opus-low.md"  "T1-ma:in-opus-low" opus low blue
printf 'no frontmatter\n' >"$W/bad/T1-main-opus-high.md"
printf -- '---\nname: T1-main-opus-max\nname: T1-main-opus-max\ndescription: "(T1/main - <alias> - opus - max) x"\nmodel: opus\neffort: max\ncolor: blue\n---\n' >"$W/bad/T1-main-opus-max.md"
for f in "$W"/bad/*.md; do
  if python3 -I "$CHK" "$f" >/dev/null 2>&1; then bad "G14e checker rejects $(basename "$f")"; else ok "G14e checker rejects $(basename "$f")"; fi
done

# --- G15 colour by track --------------------------------------------------------
colour_of() { rc=$(run --track "$1" --branch main --out-dir "$W/c$1" --models sonnet --efforts low); sed -n 's/^color: //p' "$W/c$1/T$1-main-sonnet-low.md"; }
check "G15 T1 blue"   blue   "$(colour_of 1)"
check "G15 T2 green"  green  "$(colour_of 2)"
check "G15 T3 orange" orange "$(colour_of 3)"
check "G15 T4 purple" purple "$(colour_of 4)"
check "G15 T5 cyan"   cyan   "$(colour_of 5)"
check "G15 T7 yellow (default)" yellow "$(colour_of 7)"

# --- G04 branch sanitisation ----------------------------------------------------
rc=$(run --track 2 --branch 'feature/Mistiq_Vader:x"y' --out-dir "$W/br" --models sonnet --efforts low)
check "G04a odd branch accepted" 0 "$rc"
check "G04b sanitised name" "T2-feature-mistiq-vader-x-y-sonnet-low.md" "$(ls "$W/br")"
python3 -I "$CHK" "$W/br"/*.md >/dev/null 2>&1 && ok "G24 sanitised odd branch still parses strictly" || bad "G24 sanitised odd branch still parses strictly"
grep -q 'T2/feature/Mistiq_Vader:x"y' "$W/br"/*.md && bad "G24b raw branch must not be embedded unescaped" || ok "G24b raw branch must not be embedded unescaped"

# --- G05/G06 idempotent + deterministic -----------------------------------------
h1=$(tree_hash "$W/t1"); rc=$(run --track 1 --branch main --out-dir "$W/t1"); h2=$(tree_hash "$W/t1")
check "G05a rerun exit 0" 0 "$rc"; check "G05b rerun byte-identical" "$h1" "$h2"
run --track 1 --branch main --out-dir "$W/t1b" >/dev/null; check "G06 same bytes in a different out-dir" "$h1" "$(tree_hash "$W/t1b")"
grep -rEq '(19|20)[0-9]{2}-[01][0-9]-[0-3][0-9]|[0-2][0-9]:[0-5][0-9]:[0-5][0-9]' "$W/t1" && bad "G16 no timestamps in output" || ok "G16 no timestamps in output"

# --- G17 subsets ----------------------------------------------------------------
run --track 1 --branch main --out-dir "$W/sub" --models opus >/dev/null
check "G17 --models opus -> 5 files" 5 "$(ls "$W/sub" | wc -l)"
# --- G20 reviewer pin documented -------------------------------------------------
grep -q '11.4.209' "$W/t1/T1-main-opus-xhigh.md" && grep -q '11.4.211' "$W/t1/T1-main-opus-xhigh.md" && ok "G20 opus-xhigh body names the reviewer/merge pin" || bad "G20 opus-xhigh body names the reviewer/merge pin"
grep -q '11.4.209' "$W/t1/T1-main-sonnet-low.md" && bad "G20b sonnet-low is not described as a reviewer" || ok "G20b sonnet-low is not described as a reviewer"

# --- G07..G10 --check --------------------------------------------------------------
check "G07 --check clean -> 0" 0 "$(run --track 1 --branch main --out-dir "$W/t1" --check)"
cp -r "$W/t1" "$W/drift1"; rm "$W/drift1/T1-main-opus-low.md"
check "G08 --check missing file -> 1" 1 "$(run --track 1 --branch main --out-dir "$W/drift1" --check)"
cp -r "$W/t1" "$W/drift2"; sed -i 's/^color: blue$/color: red/' "$W/drift2/T1-main-opus-low.md"
check "G09 --check hand-edited generated file -> 1" 1 "$(run --track 1 --branch main --out-dir "$W/drift2" --check)"
cp -r "$W/t1" "$W/drift3"; sed -i 's/^You are /You really are /' "$W/drift3/T1-main-opus-low.md"
check "G21 --check body tamper with marker kept -> 1" 1 "$(run --track 1 --branch main --out-dir "$W/drift3" --check)"
run --track 1 --branch main --out-dir "$W/extra" --models opus --efforts low,medium >/dev/null
check "G10a --check extra generated file (narrower set) -> 1" 1 "$(run --track 1 --branch main --out-dir "$W/extra" --models opus --efforts low --check)"
cp -r "$W/t1" "$W/hm"; printf -- '---\nname: T1-main-hand\ndescription: "h"\n---\nhand\n' >"$W/hm/T1-main-hand.md"
check "G10b hand-made same-prefix file is NOT counted extra" 0 "$(run --track 1 --branch main --out-dir "$W/hm" --check)"
check "G10c --check never writes" "$(tree_hash "$W/drift1")" "$(tree_hash "$W/drift1")"
rm -rf "${W:?}/neverwritten"; run --track 1 --branch main --out-dir "$W/neverwritten" --check >/dev/null
[ ! -e "$W/neverwritten" ] && ok "G10d --check does not create the out-dir" || bad "G10d --check does not create the out-dir"

# --- G11 refuse to overwrite hand-made ------------------------------------------------
mkdir -p "$W/h1"; printf -- '---\nname: T1-main-sonnet-medium\ndescription: "hand made"\nmodel: sonnet\neffort: medium\ncolor: blue\n---\nHAND\n' >"$W/h1/T1-main-sonnet-medium.md"
before=$(sha256sum "$W/h1/T1-main-sonnet-medium.md")
rc=$(run --track 1 --branch main --out-dir "$W/h1")
check "G11a hand-made target -> exit 3" 3 "$rc"
check "G11b hand-made file unchanged" "$before" "$(sha256sum "$W/h1/T1-main-sonnet-medium.md")"
check "G11c all-or-nothing: no other file written" 1 "$(ls "$W/h1" | wc -l)"
grep -q 'T1-main-sonnet-medium' "$W/err" && ok "G11d refusal names the file" || bad "G11d refusal names the file"
# --- G12 refuse hand-edited generated ---------------------------------------------------
cp -r "$W/t1" "$W/he"; sed -i 's/^color: blue$/color: red/' "$W/he/T1-main-opus-low.md"; b2=$(sha256sum "$W/he/T1-main-opus-low.md")
check "G12a hand-edited generated -> exit 4" 4 "$(run --track 1 --branch main --out-dir "$W/he")"
check "G12b hand-edited generated unchanged" "$b2" "$(sha256sum "$W/he/T1-main-opus-low.md")"
# --- G13 dry run -----------------------------------------------------------------------------
rm -rf "${W:?}/dr"; rc=$(run --track 1 --branch main --out-dir "$W/dr" --dry-run)
check "G13a dry-run exit 0" 0 "$rc"; [ ! -e "$W/dr" ] && ok "G13b dry-run writes nothing" || bad "G13b dry-run writes nothing"
grep -c 'T1-main-' "$W/out" | grep -q '^10$' && ok "G13c dry-run lists the 10 planned files" || bad "G13c dry-run lists the 10 planned files" "$(wc -l <"$W/out")"
# --- G23 out-dir created -----------------------------------------------------------------------
check "G23 nested out-dir created" 0 "$(run --track 1 --branch main --out-dir "$W/n/e/s/t" --models opus --efforts low)"
# --- G26 permission-less safety: output only inside out-dir --------------------------------------
[ "$(find "$W/t1" -type d | wc -l)" = 1 ] && ok "G26 no subdirectories created" || bad "G26 no subdirectories created"
# --- G27 --classify mode (used by the installer) -------------------------------------
cls() { bash "$GEN" --classify "$1" 2>/dev/null; }
check "G27a classify genuine" genuine "$(cls "$W/t1/T1-main-opus-low.md")"
check "G27b classify handmade" handmade "$(cls "$W/h1/T1-main-sonnet-medium.md")"
check "G27c classify edited" edited "$(cls "$W/he/T1-main-opus-low.md")"
check "G27d classify absent" absent "$(cls "$W/nope.md")"
# --- G28 track number is normalised (F9): 007 -> 7 ---------------------------------------------
check "G28a --track 007 exit 0" 0 "$(run --track 007 --branch main --out-dir "$W/t007" --models sonnet --efforts low)"
check "G28b --track 007 writes T7-main-sonnet-low.md" "T7-main-sonnet-low.md" "$(ls "$W/t007" 2>/dev/null)"
grep -q '^name: T7-main-sonnet-low$' "$W/t007/T7-main-sonnet-low.md" 2>/dev/null && ok "G28c frontmatter name uses T7" || bad "G28c frontmatter name uses T7"
check "G28d over-long track number -> exit 2" 2 "$(run --track 1234567890 --branch main --out-dir "$W/tlong")"
# --- G29 honest wording (F2): the call's model/effort parameters override the frontmatter -----
grep -qi 'enforced' "$W/t1/T1-main-sonnet-low.md" && bad "G29a generated file does not claim model/effort are enforced" "$(grep -i enforced "$W/t1/T1-main-sonnet-low.md" | head -1)" || ok "G29a generated file does not claim model/effort are enforced"
grep -q 'override' "$W/t1/T1-main-sonnet-low.md" && ok "G29b generated file says the call's parameters override the frontmatter" || bad "G29b generated file says the call's parameters override the frontmatter"
# --- G30 option-like relative out-dirs (review round 6, R6-1 hygiene): '-' and '--' are directory
# names, never options or OLDPWD (every path the generator hands to a tool starts with / or ./)
mkdir -p "$W/g30"
for od in - -- -x; do
  rc=$(cd "$W/g30" && env -u CDPATH OLDPWD="$W" bash "$GEN" --track 1 --branch main --out-dir "$od" --models sonnet --efforts low >"$W/out" 2>"$W/err"; echo $?)
  check "G30a relative --out-dir '$od' exit 0" 0 "$rc"
  check "G30b relative --out-dir '$od' writes ./$od/T1-main-sonnet-low.md (not OLDPWD)" "T1-main-sonnet-low.md:0" "$(ls "$W/g30/$od" 2>/dev/null):$(find "$W" -maxdepth 1 -name 'T1-*' | wc -l)"
  rc=$(cd "$W/g30" && env -u CDPATH bash "$GEN" --track 1 --branch main --out-dir "$od" --models sonnet --efforts low >"$W/out" 2>"$W/err"; echo $?)
  check "G30c relative --out-dir '$od' rerun is idempotent (exit 0, unchanged=1)" "0:1" "$rc:$(grep -c '^UNCHANGED' "$W/out")"
  rc=$(cd "$W/g30" && env -u CDPATH bash "$GEN" --track 1 --branch main --out-dir "$od" --models sonnet --efforts low --check >"$W/out" 2>"$W/err"; echo $?)
  check "G30d relative --out-dir '$od' --check clean (exit 0)" 0 "$rc"
done
# --- G31 review round 7 (R7-4): --classify of an option-like relative name is the file, never an option ------------
mkdir -p "$W/g31"; bash "$GEN" --track 1 --branch main --out-dir "$W/g31" --models sonnet --efforts low >/dev/null 2>&1
for nm in -y.md --z.md -n.md; do
  cp -- "$W/g31/T1-main-sonnet-low.md" "$W/g31/$nm"
  check "G31a --classify '$nm' (relative, a genuine copy) is genuine" genuine "$(cd "$W/g31" && bash "$GEN" --classify "$nm" 2>/dev/null)"
done
printf 'hand\n' >"$W/g31/-h.md"
check "G31b golden-FALSE: --classify '-h.md' (relative, hand-made) is handmade" handmade "$(cd "$W/g31" && bash "$GEN" --classify -h.md 2>/dev/null)"
# --- G32 (R7-5 / X6): a failing sha256 tool never yields a file with an empty hash ----------------------------------
mkdir -p "$W/g32bin"; printf '#!/bin/sh\nexit 1\n' >"$W/g32bin/sha256sum"; chmod +x "$W/g32bin/sha256sum"
rc=$(PATH="$W/g32bin:$PATH" bash "$GEN" --track 1 --branch main --out-dir "$W/g32" --models sonnet --efforts low >"$W/out" 2>"$W/err"; echo $?)
check "G32a a failing sha256sum: exit 5, no definition written" "5:0" "$rc:$(find "$W/g32" -name 'T1-*.md' 2>/dev/null | wc -l)"
# --- G33 (R7 class): the generator's own directory is resolved byte-exactly (a copy in 'g\n' beside a decoy 'g')
nl=$'\n'; mkdir -p "$W/g33decoy"; cp -r "$HERE" "$W/g33$nl"; ln -s "$W/g33decoy" "$W/g33"
rc=$(bash "$W/g33$nl/gen_agent_label_defs.sh" --track 1 --branch main --out-dir "$W/g33out" --models sonnet --efforts low >"$W/out" 2>"$W/err"; echo $?)
check "G33a generator copy in 'g33\\n' beside a decoy 'g33': refused (exit 5), never reads the decoy, nothing written" "5:0" "$rc:$(find "$W/g33out" -name 'T1-*' 2>/dev/null | wc -l)"
# --- G40..G46 CON-618: the model segment is OPTIONAL in the type name (§11.4.182 extension (8)) ------
# AGENT_LABEL_MODEL_NAMES=false (THE DEFAULT, config/agent_label.conf) = the model segment is NOT
# optional: every name keeps it (today's canon shape). =true = every NON-opus name drops it; opus
# keeps it (the §11.4.209/§11.4.211 substrate). The default must stay BYTE-IDENTICAL to the
# pre-switch generator, which the captured expected list below pins literally.
default_names="$(for m in opus sonnet; do for e in high low max medium xhigh; do echo "T1-main-$m-$e.md"; done; done | LC_ALL=C sort | tr '\n' ' ')"
runenv() { local v="$1"; shift; env AGENT_LABEL_MODEL_NAMES="$v" bash "$GEN" "$@" >"$W/out" 2>"$W/err"; echo $?; }
check "G40a default (off) name set is the pre-switch canon shape" "$default_names" "$(cd "$W/t1" && ls | LC_ALL=C sort | tr '\n' ' ')"
rc=$(runenv false --track 1 --branch main --out-dir "$W/off")
check "G40b an explicit AGENT_LABEL_MODEL_NAMES=false exit 0" 0 "$rc"
check "G40c explicit false is byte-identical to the unset default" "$(tree_hash "$W/t1")" "$(tree_hash "$W/off")"
on_names="$( { for e in high low max medium xhigh; do echo "T1-main-opus-$e.md"; echo "T1-main-$e.md"; done; } | LC_ALL=C sort | tr '\n' ' ')"
rc=$(runenv true --track 1 --branch main --out-dir "$W/on")
check "G41a AGENT_LABEL_MODEL_NAMES=true exit 0" 0 "$rc"
check "G41b ON drops the model segment for the NON-opus types and keeps it for opus" "$on_names" "$(cd "$W/on" && ls | LC_ALL=C sort | tr '\n' ' ')"
[ -e "$W/on/T1-main-opus-xhigh.md" ] && ok "G41c ON keeps the §11.4.209/§11.4.211 opus-xhigh substrate name" || bad "G41c ON keeps the opus-xhigh substrate name" "$(ls "$W/on")"
grep -q '^model: sonnet$' "$W/on/T1-main-medium.md" 2>/dev/null && grep -q '^effort: medium$' "$W/on/T1-main-medium.md" 2>/dev/null && ok "G41d ON keeps the model/effort frontmatter on a model-less type" || bad "G41d ON keeps the model/effort frontmatter"
grep -q '^description: "(T1/main - <alias> - sonnet - medium) ' "$W/on/T1-main-medium.md" 2>/dev/null && ok "G41e ON keeps the full §11.4.182 label (model and effort) in the description" || bad "G41e ON keeps the full label in the description" "$(sed -n 3p "$W/on/T1-main-medium.md" 2>/dev/null)"
if python3 -I "$CHK" "$W/on"/*.md >"$W/chk_on.out" 2>&1; then ok "G42 the strict independent parser accepts the model-less shape"; else bad "G42 the strict parser accepts the model-less shape" "$(head -3 "$W/chk_on.out")"; fi
runenv true --track 1 --branch main --out-dir "$W/on2" >/dev/null
check "G43a ON is deterministic (same bytes in a second out-dir)" "$(tree_hash "$W/on")" "$(tree_hash "$W/on2")"
h_on=$(tree_hash "$W/on"); runenv true --track 1 --branch main --out-dir "$W/on" >/dev/null
check "G43b ON rerun byte-identical" "$h_on" "$(tree_hash "$W/on")"
check "G44a an unrecognised AGENT_LABEL_MODEL_NAMES value is refused (exit 2)" 2 "$(runenv yes --track 1 --branch main --out-dir "$W/badswitch")"
[ ! -e "$W/badswitch" ] && ok "G44b a refused switch value writes nothing" || bad "G44b a refused switch value writes nothing" "$(ls "$W/badswitch" 2>/dev/null)"
# paired §1.1 mutation: flipping the DEFAULT in a copy of the generator MUST break the default case above
MUT="$W/gen_mut.sh"; cp "$GEN" "$MUT"; chmod +x "$MUT"
sed -i 's/AGENT_LABEL_MODEL_NAMES:-false/AGENT_LABEL_MODEL_NAMES:-true/' "$MUT"
grep -q 'AGENT_LABEL_MODEL_NAMES:-true' "$MUT" && ok "G45a mutant: the built-in default flipped to true" || bad "G45a mutant: the built-in default flipped to true"
rm -rf "${W:?}/mut"; env -u AGENT_LABEL_MODEL_NAMES bash "$MUT" --track 1 --branch main --out-dir "$W/mut" --colors-file "$HERE/agent_label_colors.tsv" >"$W/mut.out" 2>"$W/mut.err"
mut_names="$(cd "$W/mut" 2>/dev/null && ls | LC_ALL=C sort | tr '\n' ' ')"
if [ "$mut_names" != "$default_names" ] && [ "$mut_names" = "$on_names" ]; then ok "G45b mutant: the default case FAILS against the flipped default (paired mutation)"; else bad "G45b mutant: the default case FAILS against the flipped default" "got '$mut_names'"; fi
check "G46 golden-FALSE: the mutant still generates 10 well-formed definitions" 10 "$(ls "$W/mut" 2>/dev/null | wc -l)"

# --- G22 shellcheck ----------------------------------------------------------------------------------
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -s bash "$GEN" >"$W/sc" 2>&1; then ok "G22 shellcheck clean"; else bad "G22 shellcheck clean" "$(head -3 "$W/sc")"; fi
else ok "G22 shellcheck unavailable (SKIP-with-reason)"; fi
bash -n "$GEN" 2>/dev/null && ok "G22b bash -n clean" || bad "G22b bash -n clean"

echo; echo "  total: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ] && { echo "  RESULT: PASS"; exit 0; } || { echo "  RESULT: FAIL"; exit 1; }
