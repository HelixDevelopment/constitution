#!/usr/bin/env bash
# cm_qa_build_cadence_declared_mutation_test.sh — paired §1.1 meta-test for
# cm_qa_build_cadence_declared.sh (CM-QA-BUILD-CADENCE-DECLARED, §11.4.230(D.3)).
#
# Mutation class (§1.1 / D43) — the CONDITION is the DECLARATION's content, so each case writes a
# scratch declaration and mutates the declared subject: remove the justification, elapse the trigger
# to `none`, break the interval. No gate line is edited.
#
# Cases
#   G1 a valid `per-increment` declaration                 -> exit 0
#   G2 a valid `periodic` declaration (interval + reason)   -> exit 0
#   G3 no declaration at all                                -> exit 0 (the anchor's default)
#   M1 `periodic` with no justification                     -> exit 1
#   M2 trigger `none` (outside the closed set)              -> exit 1
#   M3 interval missing / malformed                         -> exit 1
#   M4 interval unit outside the declared set               -> exit 1
#   M5 malformed declaration line (no TAB)                  -> exit 1
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.230(D.3), §11.4.201(1), docs/scripts/cm_qa_build_cadence_declared.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CADENCE_GATE_UNDER_TEST:-$HERE/cm_qa_build_cadence_declared.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_cadence_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
mkdir -p "$TMP/root/config"
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }
DECL="$TMP/root/config/qa_build_cadence.tsv"
run(){ bash "$GATE" --root "$TMP/root" --declaration "config/qa_build_cadence.tsv" --quiet >"$TMP/out" 2>&1; echo $?; }
expect(){ if [ "$2" = "$1" ]; then ok "$3 -> exit $1"; else bad "$3 -> expected $1, got $2 ($(tail -1 "$TMP/out"))"; fi; }

printf 'trigger\tper-increment\n' > "$DECL"
expect 0 "$(run)" "G1 valid per-increment"

printf 'trigger\tperiodic\ninterval\t24 hours\njustification\tQA capacity plus the release train\n' > "$DECL"
expect 0 "$(run)" "G2 valid periodic"

rm -f "$DECL"
expect 0 "$(run)" "G3 absent declaration resolves to the default"

printf 'trigger\tperiodic\ninterval\t24 hours\n' > "$DECL"
expect 1 "$(run)" "M1 periodic with no justification"

printf 'trigger\tnone\n' > "$DECL"
expect 1 "$(run)" "M2 out-of-vocabulary trigger"

printf 'trigger\tperiodic\njustification\tbecause\n' > "$DECL"
expect 1 "$(run)" "M3 interval missing"

printf 'trigger\tperiodic\ninterval\t24 fortnights\njustification\tbecause\n' > "$DECL"
expect 1 "$(run)" "M4 unit outside the declared set"

printf 'trigger per-increment\n' > "$DECL"
expect 1 "$(run)" "M5 malformed declaration line"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
