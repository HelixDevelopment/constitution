#!/usr/bin/env bash
# Purpose:  Behavioural test for the CANONICAL badge computer, scripts/badges/compute_badges.sh
#           (§11.4.259, §11.4.107(10), §11.4.201).
#
#           Scope is deliberate. The computer already has three suites that cover most of it:
#             scripts/badges/compute_badges.sh --selftest          golden-good / golden-bad / PROVISIONAL / BLIND(2)
#             scripts/badges/test_static_badges.sh                 version regex, static-badge grammar, injection,
#                                                                  determinism x3, --check 0/1, mutations M1..M6
#             scripts/badges/test_twins_badge_formats_switch.sh    Twins badge + formats-export switch, M1..M7
#             scripts/gates/cm_badge_self_validated_mutation_test.sh   the gate's own paired mutation suite
#           This file covers what NONE of them touches — the METRIC ARITHMETIC and the BLIND matrix, i.e. exactly the
#           numbers that rotted when the hand-typed row claimed "gates-201/201_paired":
#             * GATES / GATES_PAIRED / GATES_UNPAIRED / MUTATION_TESTS exact values on multi-gate trees
#             * *_mutation_test.sh and *_selftest.sh are EXCLUDED from the gate count, and a *_selftest.sh sibling
#               pairs a gate just as a *_mutation_test.sh sibling does
#             * the amber/red colour thresholds (unpaired*10 <= gates => amber, else red; mutations < paired => red)
#             * SUBMODULES_DECLARED vs SUBMODULES_LINKED, and the red they produce on a mismatch
#             * INDEX_GROUPS = 0 => Groups red; catalog drift => Progressive red AND Readiness red
#             * the BLIND matrix for all six required sources, each a hard rc 2 with no row printed
#             * --check's row-LOCATION rule (the row must be the first non-blank line under the H1) and that
#               --check writes nothing
#             * THE LIVE TREE (section 8, CON-707 wiring): the shipped gate
#               scripts/gates/cm_readme_badges_match_computed.sh runs against THIS checkout, so a badge row that
#               drifts inside a wave is caught by ORDINARY WORK and not only by the release PREPARE step, the
#               docs-sync stage 0 or the pull-time section 11.4.32 sweep
#           Every case drives the REAL script on a throw-away git fixture; the script resolves its own root, so it is
#           copied into a tool tree beside the shared formats-export reader (no mocks).
#
# Usage:    bash tests/testing/test_compute_badges.sh
# Inputs:   scripts/badges/compute_badges.sh (override: $COMPUTE_BADGES_SRC, used by mutation harnesses),
#           scripts/formats_export_lib.sh, config/formats_export.conf
# Outputs:  one PASS/FAIL line per check + a total line; exit 0 iff every check passed
# Side-effects: writes only inside a mktemp -d fixture removed by the trap
# Dependencies: bash, awk, sed, git, sha256sum, mktemp (python3 only for the paired mutation)
# Cross-references: docs/scripts/compute_badges.md, scripts/gates/cm_readme_badges_match_computed.sh,
#           scripts/gates/cm_readme_badges_match_computed_mutation_test.sh, §11.4.259, §11.4.107(10), §11.4.201,
#           §11.4.227(A) (a gate no ordinary-work seam reaches is a file, not enforcement), §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# SRC is overridable so a mutation harness can point the WHOLE suite at a mutant copy and require it to FAIL.
SRC="${COMPUTE_BADGES_SRC:-$TOP/scripts/badges/compute_badges.sh}"
FE_LIB="$TOP/scripts/formats_export_lib.sh"
FE_CONF="$TOP/config/formats_export.conf"
for f in "$SRC" "$FE_LIB" "$FE_CONF"; do
    [ -r "$f" ] || { printf 'FATAL: missing required input %s\n' "$f"; exit 2; }
done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/compute-badges-test.XXXXXX")" || exit 2
trap 'case "${TMP:?}" in /*/compute-badges-test.*) rm -rf "$TMP" ;; esac' EXIT

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
# has <needle> <haystack> <name> -- the assertion helpers must be able to say NO (control needle below).
has()  { case "$2" in *"$1"*) ok "$3" ;; *) bad "$3 (missing [$1] in [$2])" ;; esac; }
hasnt() { case "$2" in *"$1"*) bad "$3 (unexpectedly present [$1])" ;; *) ok "$3" ;; esac; }
NEEDLE='ZZ_FABRICATED_NEEDLE_ZZ'

# --- the tool tree: the real computer + the shared reader + the shipped switch default -------------------------------
mk_tool() { # dir
    mkdir -p "$1/scripts/badges" "$1/config"
    cp "$SRC" "$1/scripts/badges/compute_badges.sh"
    cp "$FE_LIB" "$1/scripts/formats_export_lib.sh"
    cp "$FE_CONF" "$1/config/formats_export.conf"
}
T="$TMP/tool"; mk_tool "$T"
COMPUTE() { bash "$T/scripts/badges/compute_badges.sh" "$@"; }

# --- a consistent fixture repository --------------------------------------------------------------------------------
# mk_base <dir> [groups] [declared-submodules] [linked-gitlinks]
mk_base() {
    local d="$1" groups="${2:-1}" decl="${3:-1}" links="${4:-1}" i sha
    mkdir -p "$d/scripts/gates" "$d/progressive" "$d/config"
    printf '# C\n' >"$d/Constitution.md"
    sha="$(sha256sum "$d/Constitution.md" | cut -d' ' -f1)"
    printf '## helixconstitution-v1 — 2026-01-01 — fixture\n' >"$d/CHANGELOG.md"
    {
        printf "generated_from:\n  source_sha256: '%s'\ngroups:\n" "$sha"
        i=1; while [ "$i" -le "$groups" ]; do printf -- '- name: g%s\n' "$i"; i=$((i + 1)); done
        printf "anchors:\n- id: '1.1'\n"
    } >"$d/constitution_index.yaml"
    printf '{"source_sha256": "%s", "anchor_count": 1}\n' "$sha" >"$d/progressive/catalog.json"
    : >"$d/.gitmodules"
    i=1; while [ "$i" -le "$decl" ]; do printf '[submodule "s%s"]\n\tpath = s%s\n' "$i" "$i" >>"$d/.gitmodules"; i=$((i + 1)); done
    cp "$FE_CONF" "$d/config/formats_export.conf"
    git -C "$d" init -q 2>/dev/null
    i=1; while [ "$i" -le "$links" ]; do
        git -C "$d" update-index --add --cacheinfo 160000,"$(printf '%040d' "$i")","s$i" 2>/dev/null
        i=$((i + 1))
    done
}
roadmap_ok() { # dir : three gates, each with its own mutation test -> all green
    local d="$1" i
    for i in 1 2 3; do : >"$d/scripts/gates/cm_g$i.sh"; : >"$d/scripts/gates/cm_g${i}_mutation_test.sh"; done
}
fact() { COMPUTE --root "$1" --facts 2>/dev/null | sed -n "s/^$2=//p"; }

# ====================================================================================================================
# 1. Gate arithmetic: the exact numbers, and the exclusion of *_mutation_test.sh / *_selftest.sh from the gate count.
# ====================================================================================================================
R="$TMP/arith"; mk_base "$R"
: >"$R/scripts/gates/cm_a.sh"; : >"$R/scripts/gates/cm_a_mutation_test.sh"    # paired via mutation
: >"$R/scripts/gates/cm_b.sh"; : >"$R/scripts/gates/cm_b_selftest.sh"         # paired via OUTSIDE selftest
: >"$R/scripts/gates/cm_c.sh"                                                 # unpaired
: >"$R/scripts/gates/cm_d.sh"                                                 # unpaired
check "GATES counts only implementable gates (not the mutation/selftest siblings)" "$(fact "$R" GATES)" "4"
check "GATES_PAIRED counts a mutation sibling"                    "$(fact "$R" GATES_PAIRED)" "2"
check "GATES_UNPAIRED counts the unpaired gates"                  "$(fact "$R" GATES_UNPAIRED)" "2"
check "GATES_UNPAIRED_NAMES names them"                           "$(fact "$R" GATES_UNPAIRED_NAMES)" "cm_c cm_d"
check "MUTATION_TESTS counts *_mutation_test.sh only"            "$(fact "$R" MUTATION_TESTS)" "1"
out="$(COMPUTE --root "$R" --print 2>/dev/null)"
has "gates-2%2F4_paired-red" "$out" "unpaired 2 of 4 exceeds the 10% band -> Gates red"
has "mutation__tests-1-red"  "$out" "fewer mutation tests (1) than paired gates (2) -> Mutation red"
has "readiness-blocked-red"  "$out" "a red badge makes the Readiness gauge red"
hasnt "$NEEDLE" "$out" "control needle: the fabricated token is absent from the row"

# ====================================================================================================================
# 2. All-green fixture and the amber band (unpaired*10 <= gates): the threshold, not just the extremes.
# ====================================================================================================================
G="$TMP/green"; mk_base "$G"; roadmap_ok "$G"
out="$(COMPUTE --root "$G" --print 2>/dev/null)"
has "gates-3%2F3_paired-green"     "$out" "every gate paired -> Gates green"
has "mutation__tests-3-green"      "$out" "mutation tests >= paired gates -> Mutation green"
has "submodules-1%2F1_linked-green" "$out" "declared == linked -> Submodules green"
has "readiness-ready-green"        "$out" "all badges green -> Readiness ready/green"
has "twins-markdown_only-gray"     "$out" "shipped switch off -> Twins gray, not a fabricated ratio"

A="$TMP/amber"; mk_base "$A"
i=1; while [ "$i" -le 18 ]; do : >"$A/scripts/gates/cm_g$i.sh"; : >"$A/scripts/gates/cm_g${i}_mutation_test.sh"; i=$((i + 1)); done
: >"$A/scripts/gates/cm_u1.sh"; : >"$A/scripts/gates/cm_u2.sh"
check "amber fixture has 20 gates" "$(fact "$A" GATES)" "20"
out="$(COMPUTE --root "$A" --print 2>/dev/null)"
has "gates-18%2F20_paired-amber?color=ffbf00" "$out" "unpaired 2 of 20 is inside the 10% band -> Gates amber"
has "readiness-attention-amber"               "$out" "amber (not red) badge -> Readiness attention/amber"

# ====================================================================================================================
# 3. Submodules: a declared-but-unlinked submodule is RED, never silently green.
# ====================================================================================================================
S="$TMP/sub"; mk_base "$S" 1 2 1; roadmap_ok "$S"
check "SUBMODULES_DECLARED" "$(fact "$S" SUBMODULES_DECLARED)" "2"
check "SUBMODULES_LINKED"   "$(fact "$S" SUBMODULES_LINKED)"   "1"
out="$(COMPUTE --root "$S" --print 2>/dev/null)"
has "submodules-1%2F2_linked-red" "$out" "declared 2 / linked 1 -> Submodules red"
has "readiness-blocked-red"       "$out" "the Submodules red propagates to the gauge"

# ====================================================================================================================
# 4. Groups = 0 is red; a drifted catalog (Progressive) is red and reaches the gauge.
# ====================================================================================================================
Z="$TMP/groups0"; mk_base "$Z" 0 1 1; roadmap_ok "$Z"
check "INDEX_GROUPS is 0" "$(fact "$Z" INDEX_GROUPS)" "0"
has "groups-0-red" "$(COMPUTE --root "$Z" --print 2>/dev/null)" "no group declared -> Groups red"

C="$TMP/catalog"; mk_base "$C"; roadmap_ok "$C"
sed -i "s/\"source_sha256\": \"[0-9a-f]*\"/\"source_sha256\": \"$(printf 'f%.0s' $(seq 64))\"/" "$C/progressive/catalog.json"
out="$(COMPUTE --root "$C" --print 2>/dev/null)"
has "progressive-1_rules-red" "$out" "a catalog digest that disagrees with the canon -> Progressive red"
has "readiness-blocked-red"   "$out" "the Progressive red also reaches the gauge"

# ====================================================================================================================
# 5. BLIND matrix: every required source, removed one at a time, is a hard rc 2 with NO row printed.
#    (The --selftest covers only constitution_index.yaml and formats_export_lib.sh; the other six are here.)
# ====================================================================================================================
for spec in \
    "Constitution.md|missing source of truth: Constitution.md" \
    "CHANGELOG.md|missing source of truth: CHANGELOG.md" \
    "constitution_index.yaml|missing source of truth: constitution_index.yaml" \
    "progressive/catalog.json|missing source of truth: progressive/catalog.json" \
    ".gitmodules|missing source of truth: .gitmodules" \
    "scripts/gates|missing scripts/gates" ; do
    rel="${spec%%|*}"; want="${spec#*|}"
    B="$TMP/blind_$(printf '%s' "$rel" | tr '/.' '__')"; mk_base "$B"; roadmap_ok "$B"
    rm -rf "${B:?}/$rel"
    err="$(COMPUTE --root "$B" --print 2>&1 >"$TMP/blind.stdout")"; rc=$?
    check "missing $rel exits 2 (BLIND, never a green badge)" "$rc" "2"
    has "$want" "$err" "missing $rel names the absent source in its BLIND message"
    check "missing $rel prints no badge row" "$(wc -c <"$TMP/blind.stdout" | tr -d ' ')" "0"
done

# ====================================================================================================================
# 6. --check: 0 when the row is current, 1 on drift, 1 when the row is not directly under the H1, and it never writes.
# ====================================================================================================================
K="$TMP/check"; mk_base "$K"; roadmap_ok "$K"
row="$(COMPUTE --root "$K" --print 2>/dev/null)"
printf '# Fixture\n\n%s\n\nIntro text that must survive.\n' "$row" >"$K/README.md"
h0="$(sha256sum "$K/README.md" | cut -d' ' -f1)"
COMPUTE --root "$K" --check >/dev/null 2>&1; check "--check exits 0 on a current row" "$?" "0"
check "--check wrote nothing to the README" "$(sha256sum "$K/README.md" | cut -d' ' -f1)" "$h0"

printf '# Fixture\n\nStale hand-typed row: ![Gates](https://img.shields.io/badge/gates-201%%2F201_paired-green)\n' >"$K/README.md"
h1="$(sha256sum "$K/README.md" | cut -d' ' -f1)"
COMPUTE --root "$K" --check >/dev/null 2>&1; check "--check exits 1 on a stale row" "$?" "1"
check "--check wrote nothing on drift" "$(sha256sum "$K/README.md" | cut -d' ' -f1)" "$h1"

printf '# Fixture\n\nSome prose directly under the title.\n\n%s\n' "$row" >"$K/README.md"
COMPUTE --root "$K" --check >/dev/null 2>&1; check "--check exits 1 when the row is not the first non-blank line under the H1" "$?" "1"

printf 'no heading at all\n\n%s\n' "$row" >"$K/README.md"
COMPUTE --root "$K" --check >/dev/null 2>&1; check "--check exits 2 (BLIND) when the README has no H1 as its first non-empty line (CON-446 N5: structure is ambiguous, not drift)" "$?" "2"

# ====================================================================================================================
# 7. Paired §1.1 mutation: count the mutation/selftest siblings AS gates and the arithmetic checks MUST fail.
#    Fail closed if the mutation cannot be applied — an unapplied mutation must never read as a kill.
# ====================================================================================================================
MUT="$TMP/mut_tool"; mk_tool "$MUT"
MUT_RC=0
python3 - "$MUT/scripts/badges/compute_badges.sh" <<'PY' || MUT_RC=$?
import sys
p = sys.argv[1]
src = open(p).read().split("\n")
# Index-based so no backslash matching is involved: blank the line that EXCLUDES the mutation/selftest siblings from
# the gate count, leaving every other gate convention intact.
try:
    i = next(k for k, l in enumerate(src) if "_mutation_test.sh|*_selftest.sh" in l)
except StopIteration:
    sys.exit(9)
src[i] = "        : # MUTANT: mutation/selftest siblings are now counted as gates"
open(p, "w").write("\n".join(src))
PY
check "mutation applied to the badge computer" "$MUT_RC" "0"
if [ "$MUT_RC" -eq 0 ]; then
    mutated_gates="$(bash "$MUT/scripts/badges/compute_badges.sh" --root "$R" --facts 2>/dev/null | sed -n 's/^GATES=//p')"
    if [ "$mutated_gates" = "4" ]; then
        bad "mutant counting mutation/selftest siblings as gates was NOT killed (GATES still 4)"
    else
        ok "mutant counting mutation/selftest siblings as gates is killed (GATES=4 -> $mutated_gates)"
    fi
    # restore and prove the unmutated computer still agrees, so the kill above is about the mutation, not the fixture
    cp "$SRC" "$MUT/scripts/badges/compute_badges.sh"
    check "restored computer counts 4 gates again" \
        "$(bash "$MUT/scripts/badges/compute_badges.sh" --root "$R" --facts 2>/dev/null | sed -n 's/^GATES=//p')" "4"
fi

# ====================================================================================================================
# 8. LIVE TREE (CON-707 wiring): the gate that owns this comparison now also runs on the ORDINARY-WORK path.
#    WHY HERE. The shipped row drifted inside a wave — measured 2026-12-07 at e0b9398f, README advertised
#    gates-342/346 amber and mutation-351 while the computer derived 347/347 green and 356. The only things that
#    touched the row were the release PREPARE step, sync_issues_docs.sh stage 0 and the pull-time section 11.4.32
#    sweep, so nothing on an ordinary change either regenerated it or noticed it. A gate no ordinary-work seam
#    reaches is a file, not enforcement (section 11.4.227(A)); this suite IS such a seam (config/full_suite_manifest.tsv,
#    default tier, run by every ordinary full-suite run), and the gate itself is the one comparator (section 11.4.251)
#    — this file adds no second implementation and repairs nothing, exactly as the gate's own contract requires.
#    IT CAN FAIL: scripts/gates/cm_readme_badges_match_computed_mutation_test.sh M1/M2 (stale row -> FAIL C2) and
#    M5/M6 (blind -> rc 2) are the paired section 1.1 proof; and the LIVE case below was itself measured RED on the
#    real tree before the row was regenerated, which is the strongest available evidence that it discriminates.
# ====================================================================================================================
LIVE_GATE="$TOP/scripts/gates/cm_readme_badges_match_computed.sh"
if [ ! -f "$LIVE_GATE" ]; then
    bad "L1 LIVE: the shipped gate is missing ($LIVE_GATE) — the live badge assertion is unwired"
else
    LIVE_OUT="$(bash "$LIVE_GATE" --root "$TOP" 2>&1)"; LIVE_RC=$?
    case "$LIVE_RC" in
        0) ok "L1 LIVE: the shipped README badge row IS the row the shipped computer derives" ;;
        1) bad "L1 LIVE: THE SHIPPED README BADGE ROW IS STALE — repair: bash scripts/testing/update_readme_badges.sh, then bash scripts/testing/sync_readme_export.sh in the SAME commit. Gate said: $(printf '%s' "$LIVE_OUT" | grep -E '^CM-README-BADGES-MATCH-COMPUTED: FAIL' | head -1)" ;;
        2) bad "L1 LIVE: BLIND — the gate could not read its inputs, which is never a pass. Gate said: $(printf '%s' "$LIVE_OUT" | head -1)" ;;
        *) bad "L1 LIVE: the gate exited $LIVE_RC (not 0/1/2). Gate said: $(printf '%s' "$LIVE_OUT" | head -1)" ;;
    esac
    # Determinism (section 11.4.50): the live verdict must not flap. Three runs, identical status.
    bash "$LIVE_GATE" --root "$TOP" >/dev/null 2>&1; LIVE_D2=$?
    bash "$LIVE_GATE" --root "$TOP" >/dev/null 2>&1; LIVE_D3=$?
    check "L2 LIVE: 3 consecutive runs agree (no flap)" "$LIVE_D2$LIVE_D3" "$LIVE_RC$LIVE_RC"
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; else printf 'RESULT: FAIL\n'; exit 1; fi
