#!/usr/bin/env bash
# scripts/gates/cm_carrier_script_classes_mutation_test.sh
#
# Purpose : the §1.1 paired mutation test for scripts/gates/cm_carrier_script_classes.sh. It builds a small
#           git work tree whose scripts name a carrier, runs the gate on a correct classification
#           (golden-good, must PASS), on a correct one that holds a carrier-naming decoy
#           (golden-FALSE, must PASS), and on forty-three mutations (each must FAIL or go BLIND as stated), including the pinned reviewed adapt set and the survivors of review round 2.
#           The census covers scripts tests skills plugins .pi templates and files that reach a carrier
#           only through a carrier list (carrier_forms, anchor_block_carriers, ...); docs/ is outside it.
# Usage   : bash scripts/gates/cm_carrier_script_classes_mutation_test.sh
# Inputs  : none (builds its own tree under mktemp; HOME is not touched).
# Outputs : one line per case, then a summary.
# Exit    : 0 all cases as expected | 1 a case was not | 2 setup failed.
# Side-effects: a mktemp dir, removed on exit.
# Deps    : bash, git, mktemp.
# Cross-refs: scripts/gates/cm_carrier_script_classes.sh, §1.1, §11.4.201, §11.4.273.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
G="$HERE/cm_carrier_script_classes.sh"
[ -f "$G" ] || { echo "setup: gate missing"; exit 2; }
W="$(mktemp -d)" || exit 2
trap 'rm -rf "${W:?}"' EXIT
export HOME="$W/home"; mkdir -p "$HOME"
PASS=0; FAILN=0
ok() { PASS=$((PASS+1)); echo "ok   $*"; }
bad() { FAILN=$((FAILN+1)); echo "FAIL $*"; }
HDR='# header
# path	class	target	wp5b	line	reason'
# build <dir>: a tree with nine files in three census directories and a correct classification.
build() {
  local d="$1"
  mkdir -p "$d/scripts/gates/lib" "$d/config/context"
  git -C "$d" init -q . || exit 2
  printf '#!/bin/sh\n# the carrier_body helper names CLAUDE.md\ncarrier_body() { echo x; }\ncarrier_body "$1" CLAUDE.md\n' > "$d/scripts/gates/lib/carrier_body.sh"
  printf '#!/bin/sh\n# reads\ncat CLAUDE.md\n' > "$d/scripts/reader.sh"
  printf '#!/bin/sh\n# writes\nsed -i s/a/b/ AGENTS.md\n' > "$d/scripts/writer.sh"
  printf '#!/bin/sh\n# generates\nprintf x > QWEN.md\n' > "$d/scripts/gen.sh"
  printf '#!/bin/sh\n# only a comment about AGENTS.md\necho hi\n' > "$d/scripts/namer.sh"
  printf '#!/bin/sh\n. lib/carrier_body.sh\ncarrier_body . GEMINI.md\n' > "$d/scripts/viabody.sh"
  mkdir -p "$d/tests" "$d/skills/s" "$d/docs"
  printf '#!/bin/sh\n# fixture\nprintf x > "$P/CLAUDE.md"\n' > "$d/tests/fixt.sh"
  printf '#!/bin/sh\n# reads the registry only\nawk 1 config/anchor_block_carriers.tsv\n' > "$d/scripts/cfgonly.sh"
  printf 'the skill mentions AGENTS.md in prose\n' > "$d/skills/s/SKILL.md"
  printf 'docs outside the census name CLAUDE.md\n' > "$d/docs/note.md"
  printf '%s\n' "$HDR" > "$d/config/context/carrier_script_classes.tsv"
  {
    printf 'scripts/gates/lib/carrier_body.sh\treads-carrier-text\tcanonical-root\tadapted-wp5a\t2\thelper\n'
    printf 'scripts/reader.sh\treads-carrier-text\tcanonical-root\tadapt\t3\tcats it\n'
    printf 'scripts/writer.sh\twrites-carrier\tcanonical-root\tadapt\t3\tseds AGENTS.md\n'
    printf 'scripts/gen.sh\tgenerator\tcanonical-root\tadapt\t3\tcreates QWEN.md\n'
    printf 'scripts/namer.sh\tonly-names-path\tnone\tnone\t2\tcomment\n'
    printf 'scripts/viabody.sh\treads-carrier-text\tcanonical-root\tadapted-wp5a\t3\tvia helper\n'
    printf 'tests/fixt.sh\ttest-fixture\tfixture\tnone\t3\town fixture\n'
    printf 'scripts/cfgonly.sh\treads-carrier-text\tcanonical-root\tadapt\t3\treads through the registry\n'
    printf 'skills/s/SKILL.md\tonly-names-path\tnone\tnone\t1\tprose\n'
  } >> "$d/config/context/carrier_script_classes.tsv"
  printf '# reviewed adapt set\nscripts/reader.sh\nscripts/writer.sh\nscripts/gen.sh\nscripts/cfgonly.sh\n' > "$d/config/context/carrier_adapt_pinned.txt"
  git -C "$d" add -A >/dev/null 2>&1; git -C "$d" -c user.email=t@t -c user.name=t commit -qm x >/dev/null 2>&1
}
run() { bash "$G" --root "$1" 2>&1; }
# case <name> <expected rc> <dir> [needle in output]
chk() {
  local name="$1" want="$2" d="$3" needle="${4:-}" out rc
  out="$(run "$d")"; rc=$?
  if [ "$rc" = "$want" ] && { [ -z "$needle" ] || printf '%s' "$out" | grep -qF -- "$needle"; }; then ok "$name (rc=$rc)"; else bad "$name: rc=$rc want $want needle='$needle' out=$(printf '%s' "$out" | head -n2)"; fi
}
T() { printf '%s' "$1/config/context/carrier_script_classes.tsv"; }
commit() { git -C "$1" add -A >/dev/null 2>&1; git -C "$1" -c user.email=t@t -c user.name=t commit -qm m >/dev/null 2>&1; }

build "$W/g"; chk "G1 golden-good" 0 "$W/g" "PASS"
# golden-FALSE: an only-names-path file that greps its own output mentioning the carrier name must not fire the floor
build "$W/gf"; printf '%s\n' '#!/bin/sh' '# note' "find . -name CLAUDE.md | sort; grep -c 'x/CLAUDE.md' out" > "$W/gf/scripts/namer.sh"; sed -i 's#^scripts/namer.sh.*#scripts/namer.sh\tonly-names-path\tnone\tnone\t3\tgrep on output#' "$(T "$W/gf")"; commit "$W/gf"
chk "G2 golden-FALSE find and a quoted grep pattern stay PASS" 0 "$W/gf" "PASS"

build "$W/m1"; sed -i '/^scripts\/reader.sh/d' "$(T "$W/m1")"; commit "$W/m1"; chk "M1 missing row" 1 "$W/m1" "no row for scripts/reader.sh"
build "$W/m2"; printf 'scripts/ghost.sh\tonly-names-path\tnone\tnone\t1\tghost\n' >> "$(T "$W/m2")"; commit "$W/m2"; chk "M2 stale row" 1 "$W/m2" "stale row for scripts/ghost.sh"
build "$W/m3"; sed -i 's#^scripts/namer.sh\tonly-names-path#scripts/namer.sh\tUNCLASSIFIED#' "$(T "$W/m3")"; commit "$W/m3"; chk "M3 UNCLASSIFIED" 1 "$W/m3" "UNCLASSIFIED"
build "$W/m4"; sed -i 's#^scripts/namer.sh\tonly-names-path#scripts/namer.sh\tinvented-class#' "$(T "$W/m4")"; commit "$W/m4"; chk "M4 class outside the closed set" 1 "$W/m4" "closed set"
build "$W/m5"; sed -i 's#^scripts/reader.sh\(.*\)adapt\t#scripts/reader.sh\1none\t#' "$(T "$W/m5")"; commit "$W/m5"; chk "M5 wrong wp5b (reader marked none)" 1 "$W/m5" "give 'adapt'"
build "$W/m6"; sed -i 's#^\(scripts/reader.sh\t[^\t]*\t[^\t]*\t[^\t]*\t\)3#\11#' "$(T "$W/m6")"; commit "$W/m6"; chk "M6 evidence line names no carrier" 1 "$W/m6" "does not name a carrier"
build "$W/m7"; printf '#!/bin/sh\n# x\ncp CLAUDE.md /tmp/y\n' > "$W/m7/scripts/namer.sh"; sed -i 's#^scripts/namer.sh.*#scripts/namer.sh\tonly-names-path\tnone\tnone\t3\tlooks harmless#' "$(T "$W/m7")"; commit "$W/m7"; chk "M7 only-names-path file that copies a carrier" 1 "$W/m7" "reads a carrier"
build "$W/m8"; printf 'scripts/namer.sh\tonly-names-path\tnone\tnone\t2\tdup\n' >> "$(T "$W/m8")"; commit "$W/m8"; chk "M8 duplicate row" 1 "$W/m8" "duplicate row"
build "$W/m9"; rm "$(T "$W/m9")"; chk "M9 data file absent is BLIND" 2 "$W/m9" "BLIND"
mkdir -p "$W/m10/scripts" "$W/m10/config/context"; printf '%s\n' "$HDR" > "$W/m10/config/context/carrier_script_classes.tsv"; chk "M10 not a git work tree is BLIND" 2 "$W/m10" "BLIND"
build "$W/m11"; git -C "$W/m11" rm -qf scripts/namer.sh scripts/reader.sh scripts/viabody.sh >/dev/null 2>&1; printf '%s\n' "$HDR" > "$(T "$W/m11")"; printf '#!/bin/sh\necho nothing\n' > "$W/m11/scripts/gates/lib/carrier_body.sh"; commit "$W/m11"; chk "M11 census blind (needle file no longer names a carrier)" 2 "$W/m11" "BLIND"
build "$W/m12"; sed -i 's#^scripts/namer.sh\(.*\)$#scripts/namer.sh\1\textra#' "$(T "$W/m12")"; commit "$W/m12"; chk "M12 seven fields" 1 "$W/m12" "six non-empty fields"
build "$W/m13"; sed -i '/^tests\/fixt.sh/d' "$(T "$W/m13")"; commit "$W/m13"; chk "M13 a tests/ file naming a carrier has no row" 1 "$W/m13" "no row for tests/fixt.sh"
build "$W/m14"; sed -i '/^scripts\/cfgonly.sh/d' "$(T "$W/m14")"; commit "$W/m14"; chk "M14 a reader that names no carrier but its list has no row" 1 "$W/m14" "no row for scripts/cfgonly.sh"
build "$W/m15"; sed -i 's#^\(scripts/cfgonly.sh\t[^\t]*\t[^\t]*\t[^\t]*\t\)3#\11#' "$(T "$W/m15")"; commit "$W/m15"; chk "M15 evidence line of a list reader names neither" 1 "$W/m15" "does not name a carrier or a carrier list"
build "$W/m16"; printf '#!/bin/sh\n# x\ncp CLAUDE.md /tmp/y\n' > "$W/m16/tests/fixt.sh"; sed -i 's#^tests/fixt.sh.*#tests/fixt.sh\tonly-names-path\tnone\tnone\t3\tlooks harmless#' "$(T "$W/m16")"; commit "$W/m16"; chk "M16 tests/ file called only-names-path that copies a carrier" 1 "$W/m16" "reads a carrier"

# --- round 2 (review of PR 144) -------------------------------------------------------------------------
# F4: the floor catches every reading tool, not only cp
build "$W/m17"; printf '#!/bin/sh\n# x\ngrep -q foo CLAUDE.md\n' > "$W/m17/scripts/namer.sh"; sed -i 's#^scripts/namer.sh.*#scripts/namer.sh\tonly-names-path\tnone\tnone\t3\tlooks harmless#' "$(T "$W/m17")"; commit "$W/m17"; chk "M17 only-names-path file that greps a carrier file" 1 "$W/m17" "reads a carrier"
build "$W/m18"; printf '#!/bin/sh\n# x\nhead -n 8 "$d/AGENTS.md"\n' > "$W/m18/scripts/namer.sh"; sed -i 's#^scripts/namer.sh.*#scripts/namer.sh\tonly-names-path\tnone\tnone\t3\tlooks harmless#' "$(T "$W/m18")"; commit "$W/m18"; chk "M18 only-names-path file that heads a carrier file" 1 "$W/m18" "reads a carrier"
# F4: a writer and a generator of the root carriers are adapt rows
build "$W/m19"; sed -i 's#^\(scripts/writer.sh\t[^\t]*\t[^\t]*\t\)adapt#\1none#' "$(T "$W/m19")"; commit "$W/m19"; chk "M19 writes-carrier marked none" 1 "$W/m19" "give 'adapt'"
build "$W/m20"; sed -i 's#^\(scripts/gen.sh\t[^\t]*\t[^\t]*\t\)adapt#\1none#' "$(T "$W/m20")"; commit "$W/m20"; chk "M20 generator marked none" 1 "$W/m20" "give 'adapt'"
# F4: each control needle is load-bearing
build "$W/m21"; printf '#!/bin/sh\ncat CLAUDE.md\n' > "$W/m21/scripts/no_such_file_for_the_needle.sh"; printf 'scripts/no_such_file_for_the_needle.sh\treads-carrier-text\tcanonical-root\tadapt\t2\tneedle\n' >> "$(T "$W/m21")"; commit "$W/m21"; chk "M21 the fabricated-path needle fires" 2 "$W/m21" "fabricated path"
build "$W/m22"; printf '#!/bin/sh\necho hi\n' > "$W/m22/scripts/gates/cm_anchor_block_integrity.sh"; commit "$W/m22"; chk "M22 the anchor-integrity needle fires" 2 "$W/m22" "cm_anchor_block_integrity.sh"
build "$W/m23"; mkdir -p "$W/m23/progressive"; printf 'print(1)\n' > "$W/m23/progressive/validate_structure.py"; commit "$W/m23"; chk "M23 the progressive/validate_structure.py needle fires" 2 "$W/m23" "validate_structure.py"
build "$W/m24"; mkdir -p "$W/m24/scripts/render"; printf '#!/bin/sh\necho hi\n' > "$W/m24/scripts/render/render-governance-twins.sh"; commit "$W/m24"; chk "M24 the bare-name-list needle fires" 2 "$W/m24" "render-governance-twins.sh"
# F1: a bare word carrier_body (comment, string) is not use of the helper
build "$W/m25"; printf '#!/bin/sh\n# carrier_body would be nice\necho "carrier_body"\ncat CLAUDE.md\n' > "$W/m25/scripts/reader.sh"; sed -i '/^scripts\/reader.sh/d' "$(T "$W/m25")"; printf 'scripts/reader.sh\treads-carrier-text\tcanonical-root\tadapted-wp5a\t4\tclaims the helper\n' >> "$(T "$W/m25")"; commit "$W/m25"; chk "M25 carrier_body only in a comment and a string is not adapted" 1 "$W/m25" "give 'adapt'"
# F3a (the variable names are assembled so that this file itself holds no real-root carrier read): a real reader relabelled test-fixture, or consumer, is refused
RV1=RE""AL; RV2=REPO_""ROOT
build "$W/m26"; printf '#!/bin/sh\n# x\ncp "$%s/CLAUDE.md" "$T/"\n' "$RV1" > "$W/m26/tests/fixt.sh"; commit "$W/m26"; chk "M26 real reader relabelled test-fixture" 1 "$W/m26" "reads a real root carrier"
build "$W/m27"; printf '#!/bin/sh\n# x\nfor n in CLAUDE AGENTS; do cp -L "$%s/$n.md" "$T/"; done\n' "$RV2" > "$W/m27/scripts/viabody.sh"; sed -i 's#^scripts/viabody.sh.*#scripts/viabody.sh\treads-carrier-text\tconsumer\tnone\t3\trelabelled#' "$(T "$W/m27")"; commit "$W/m27"; chk "M27 real reader relabelled consumer" 1 "$W/m27" "reads a real root carrier"
# F2: no directory allowlist for code
build "$W/m28"; mkdir -p "$W/m28/tools"; printf 'print(open("CLAUDE.md").read())\n' > "$W/m28/tools/x.py"; commit "$W/m28"; chk "M28 a code file outside the six directories that names a carrier has no row" 1 "$W/m28" "no row for tools/x.py"
build "$W/m29"; mkdir -p "$W/m29/tools"; printf '#!/bin/sh\nfor n in CLAUDE AGENTS GEMINI QWEN; do echo "$n"; done\n' > "$W/m29/tools/y.sh"; commit "$W/m29"; chk "M29 a bare-name carrier list outside the six directories has no row" 1 "$W/m29" "no row for tools/y.sh"
# F5: --list-adapt exits non-zero on a defective table and prints FAIL on stderr only
build "$W/m30"; sed -i '/^scripts\/reader.sh/d' "$(T "$W/m30")"; commit "$W/m30"
o30="$(bash "$G" --root "$W/m30" --list-adapt 2>/dev/null)"; r30=$?; e30="$(bash "$G" --root "$W/m30" --list-adapt 2>&1 >/dev/null)"
if [ "$r30" = 1 ] && [ -z "$o30" ] && printf '%s' "$e30" | grep -q '^FAIL'; then ok "M30 --list-adapt on a defective table: rc 1, nothing on stdout, FAIL on stderr"; else bad "M30: rc=$r30 stdout='$o30' stderr='$e30'"; fi
# golden-FALSE for F5: a good table lists the adapt rows and exits 0
o31="$(bash "$G" --root "$W/g" --list-adapt 2>&1)"; r31=$?
if [ "$r31" = 0 ] && printf '%s' "$o31" | grep -q '^scripts/reader.sh' && ! printf '%s' "$o31" | grep -q 'scripts/namer.sh'; then ok "G3 --list-adapt on a good table lists adapt rows only (rc 0)"; else bad "G3: rc=$r31 out=$o31"; fi

# --- round 3 (review of PR 144, R2-2, R2-3, R2-4) ---------------------------------------------------------
# R2-2: the reviewed adapt set is pinned; relabelling a pinned row, adding an unpinned adapt row, or losing the file is caught
build "$W/m31"; sed -i 's#^scripts/reader.sh.*#scripts/reader.sh\ttest-fixture\tfixture\tnone\t3\trelabelled#' "$(T "$W/m31")"; commit "$W/m31"; chk "M31 a pinned adapt row relabelled fixture/none" 1 "$W/m31" "pinned as a reviewed adapt row"
build "$W/m32"; sed -i '/^scripts\/writer.sh/d' "$W/m32/config/context/carrier_adapt_pinned.txt"; commit "$W/m32"; chk "M32 an adapt row that is not pinned" 1 "$W/m32" "not in the pinned reviewed set"
build "$W/m33"; rm "$W/m33/config/context/carrier_adapt_pinned.txt"; commit "$W/m33"; chk "M33 pinned list absent is BLIND" 2 "$W/m33" "BLIND"
build "$W/m34"; sed -i '/^scripts\/gen.sh/d' "$(T "$W/m34")"; printf 'scripts/gen.sh\tgenerator\tcanonical-root\tadapt\t3\tcreates QWEN.md\n' >> "$(T "$W/m34")"; sed -i '/^scripts\/gen.sh/d' "$W/m34/config/context/carrier_adapt_pinned.txt"; printf 'scripts/gen.sh\n' >> "$W/m34/config/context/carrier_adapt_pinned.txt"; commit "$W/m34"; chk "G4 a pinned row kept adapt passes" 0 "$W/m34" "PASS"
# R2-4: a trailing comment is not use of carrier_body
build "$W/m35"; printf '#!/bin/sh\ntrue # carrier_body "$x"\ncat CLAUDE.md\n' > "$W/m35/scripts/reader.sh"; sed -i 's#^scripts/reader.sh.*#scripts/reader.sh\treads-carrier-text\tcanonical-root\tadapted-wp5a\t3\tclaims the helper#' "$(T "$W/m35")"; commit "$W/m35"; chk "M35 carrier_body in a trailing comment is not adapted" 1 "$W/m35" "give 'adapt'"
# R2-3 survivors R1..R7 adopted as cases (the strings are assembled so this file holds no real-root carrier read)
build "$W/m36"; printf '#!/bin/sh\n# carrier_body "$x"\ncat CLAUDE.md\n' > "$W/m36/scripts/reader.sh"; sed -i 's#^scripts/reader.sh.*#scripts/reader.sh\treads-carrier-text\tcanonical-root\tadapted-wp5a\t3\tclaims the helper#' "$(T "$W/m36")"; commit "$W/m36"; chk "M36 (R1) carrier_body call only in a whole-line comment is not adapted" 1 "$W/m36" "give 'adapt'"
RV3=SR""C_ROOT; RV4=CON""ST_DIR
build "$W/m37"; printf '#!/bin/sh\n# x\ncp "$%s/CLAUDE.md" "$T/"\n' "$RV3" > "$W/m37/tests/fixt.sh"; commit "$W/m37"; chk "M37 (R2) a SRC-named real root read relabelled test-fixture" 1 "$W/m37" "reads a real root carrier"
build "$W/m38"; printf '#!/bin/sh\n# x\ncp "$%s/AGENTS.md" "$T/"\n' "$RV4" > "$W/m38/tests/fixt.sh"; commit "$W/m38"; chk "M38 (R2) a CONST-named real root read relabelled test-fixture" 1 "$W/m38" "reads a real root carrier"
build "$W/m39"; printf 'import pathlib\n# x\nprint(pathlib.Path("CLAUDE.md").read_text())\n' > "$W/m39/scripts/namer.py"; printf 'scripts/namer.py\tonly-names-path\tnone\tnone\t3\tlooks harmless\n' >> "$(T "$W/m39")"; commit "$W/m39"; chk "M39 (R4) only-names-path .py that read_text()s a carrier" 1 "$W/m39" "reads a carrier"
build "$W/m40"; printf 'x = open("AGENTS.md")\n' > "$W/m40/scripts/namer.py"; printf 'scripts/namer.py\tonly-names-path\tnone\tnone\t1\tlooks harmless\n' >> "$(T "$W/m40")"; commit "$W/m40"; chk "M40 (R4) only-names-path .py that open()s a carrier" 1 "$W/m40" "reads a carrier"
build "$W/m41"; printf '#!/bin/sh\n# x\nwhile read l; do :; done < CLAUDE.md\n' > "$W/m41/scripts/namer.sh"; sed -i 's#^scripts/namer.sh.*#scripts/namer.sh\tonly-names-path\tnone\tnone\t3\tlooks harmless#' "$(T "$W/m41")"; commit "$W/m41"; chk "M41 (R5) only-names-path file that redirects a carrier into a loop" 1 "$W/m41" "reads a carrier"
build "$W/m42"; printf '#!/bin/sh\n# x\nwhile read l; do :; done < "$%s/CLAUDE.md"\n' "$RV2" > "$W/m42/tests/fixt.sh"; commit "$W/m42"; chk "M42 (R6) real root carrier read by redirect, relabelled test-fixture" 1 "$W/m42" "reads a real root carrier"
build "$W/m43"; mkdir -p "$W/m43/tests"; printf 'import os\nos.system("cp $%s/CLAUDE.md /tmp/y")\n' "$RV2" > "$W/m43/tests/x.py"; printf 'tests/x.py\ttest-fixture\tfixture\tnone\t2\trelabelled\n' >> "$(T "$W/m43")"; commit "$W/m43"; chk "M43 (R7) a .py real reader relabelled test-fixture" 1 "$W/m43" "reads a real root carrier"
# a docs/ file is outside the census: build() already holds docs/note.md without a row and G1 passes (golden-FALSE).
echo "cases passed: $PASS, failed: $FAILN"
[ "$FAILN" -eq 0 ]
