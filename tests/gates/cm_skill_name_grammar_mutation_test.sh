#!/usr/bin/env bash
# cm_skill_name_grammar_mutation_test.sh — §1.1 paired mutation for CM-SKILL-NAME-GRAMMAR
#
# Purpose
#     Prove that scripts/gates/cm_skill_name_grammar.sh is load-bearing: every
#     invariant it claims must be observably destroyed by a mutation. A gate whose
#     mutation still passes is decoration (§1.1), not a gate.
#
# Invariants mutated
#     M1  a capitalised name      "Multitrack"          -> must FAIL  (the four real
#                                                                    defects that were
#                                                                    live in this repo)
#     M2  a name with spaces      "Action Prefix System" -> must FAIL
#     M3  an underscore name      "workable_item"        -> must FAIL
#     M4  an empty name field                            -> must BLIND (exit 2)
#     M5  no skill tree at all                           -> must BLIND (exit 2)
#     M6  golden-FALSE: a valid hyphenated name          -> must PASS  (a gate that
#                                                                    refuses everything
#                                                                    is a deadlock, not a
#                                                                    fix — §11.4.201(1))
#
# Usage
#     bash tests/gates/cm_skill_name_grammar_mutation_test.sh
#
# Exit codes
#     0  all mutations detected (the gate is load-bearing)
#     1  at least one mutation survived (the gate is decoration)
#
# Side effects
#     creates and removes its own mktemp -d fixture; never touches the real tree
#
# Cross-references
#     scripts/gates/cm_skill_name_grammar.sh §1.1 §11.4.201(1) §11.4.201(6)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GATE="$REPO/scripts/gates/cm_skill_name_grammar.sh"
[ -x "$GATE" ] || { echo "FATAL: gate not executable: $GATE" >&2; exit 1; }

pass=0
fail=0
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT

# make_tree <dir> <skill-name-value>  — one skill with the given name:
make_tree() {
    local d="$1" n="$2"
    mkdir -p "$d/.pi/skills/demo-skill"
    {
        echo '---'
        echo "name: $n"
        echo 'description: fixture'
        echo '---'
        echo
        echo '# demo'
    } >"$d/.pi/skills/demo-skill/SKILL.md"
}

check() { # <label> <expected-exit> <actual-exit>
    local label="$1" want="$2" got="$3"
    if [ "$want" = "$got" ]; then
        echo "  PASS  $label (exit $got)"
        pass=$((pass + 1))
    else
        echo "  FAIL  $label — expected exit $want, got $got"
        fail=$((fail + 1))
    fi
}

run_gate() { # <root> ; echoes exit code
    bash "$GATE" --root "$1" >/dev/null 2>&1
    echo $?
}

echo "== M1 capitalised name (the real defect) =="
make_tree "$tmp/m1" "Multitrack"
check "M1 'Multitrack' rejected" 1 "$(run_gate "$tmp/m1")"

echo "== M2 spaces in name (the real defect) =="
make_tree "$tmp/m2" "Action Prefix System"
check "M2 'Action Prefix System' rejected" 1 "$(run_gate "$tmp/m2")"

echo "== M3 underscore in name =="
make_tree "$tmp/m3" "workable_item_lifecycle"
check "M3 underscore rejected" 1 "$(run_gate "$tmp/m3")"

echo "== M4 empty name -> BLIND not PASS =="
mkdir -p "$tmp/m4/.pi/skills/demo-skill"
printf -- '---\ndescription: no name here\n---\n\n# demo\n' >"$tmp/m4/.pi/skills/demo-skill/SKILL.md"
check "M4 empty name is BLIND (2), never a pass" 2 "$(run_gate "$tmp/m4")"

echo "== M5 no skill tree -> BLIND not PASS =="
mkdir -p "$tmp/m5"
check "M5 absent tree is BLIND (2), never a pass" 2 "$(run_gate "$tmp/m5")"

echo "== M6 golden-FALSE: valid name must PASS =="
make_tree "$tmp/m6" "workable-item-lifecycle"
check "M6 valid hyphenated name accepted" 0 "$(run_gate "$tmp/m6")"

echo
echo "RESULT: pass=$pass fail=$fail"
if [ "$fail" -gt 0 ]; then
    echo "MUTATION TEST FAILED — the gate is decoration (§1.1)" >&2
    exit 1
fi
echo "ALL MUTATIONS DETECTED — the gate is load-bearing"
exit 0
