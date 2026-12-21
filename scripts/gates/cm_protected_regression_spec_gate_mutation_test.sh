#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_protected_regression_spec_gate_mutation_test.sh — §1.1 paired mutation test
# for CM-PROTECTED-REGRESSION-SPEC-GATE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Every mutation changes the CONDITION —
# whether a `[PROTECTED-SPEC: …]` id RESOLVES to a tracked item, whether the tag
# is DELIBERATE or blanket, and whether a required-reviewer rule really COVERS
# the protected path (D43: the property, never an artefact the gate merely reads)
# — and the control-needle cases (an untagged neighbour test, a CODEOWNERS rule
# that does not cover the path) make it impossible for a gate that rejects
# everything to score here (§11.4.201(1)).
# Disposable `mktemp -d` scratch tree; the real tree is never touched.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_protected_regression_spec_gate_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_protected_regression_spec_gate.sh · §1.1 · §11.4.248(B) ·
#   §11.4.201(1)
# Classification: universal (§11.4.17).
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_protected_regression_spec_gate.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf -- "${scratch:?}"' EXIT

run() { # run <want_rc> <label> <root> [env assignments…]
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    out=$(env "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

mk_base() { # mk_base <root> — a tracker, a tagging test file and a covering CODEOWNERS
    mkdir -p "$1/tests" "$1/docs" "$1/.github"
    printf '# Issues\n\n### §1 [ATM-101] a defect\n' > "$1/docs/Issues.md"
    printf '#!/usr/bin/env bash\n# [PROTECTED-SPEC: ATM-101]\necho guard\n' > "$1/tests/test_regression.sh"
    printf '#!/usr/bin/env bash\necho unrelated\n' > "$1/tests/test_other.sh"
    printf 'tests/ @qa-team\n' > "$1/.github/CODEOWNERS"
}

# 0. SKIP, never a PASS: no tag and no regression path scope.
t0="$scratch/t0"; mkdir -p "$t0/tests"
printf '#!/usr/bin/env bash\necho plain\n' > "$t0/tests/test_plain.sh"
run 3 "SKIP — no PROTECTED-SPEC tag and no regression/ subject" "$t0"

# 1. golden-good.
t1="$scratch/t1"; mk_base "$t1"
run 0 "golden-good — id resolves, tag deliberate, CODEOWNERS covers the path" "$t1"

# 2. CONTROL NEEDLE: an untagged neighbour test must not fire, and an unrelated
#    CODEOWNERS rule must not be mistaken for coverage (checked in case 6).
printf '#!/usr/bin/env bash\necho third\n' > "$t1/tests/test_third.sh"
run 0 "control needle — untagged neighbour tests do not trigger rejection" "$t1"

# 3. MUTATION — condition: the tagged id resolves to NO tracked item.
t3="$scratch/t3"; mk_base "$t3"
sed -i 's/ATM-101/ATM-999/' "$t3/tests/test_regression.sh"
run 1 "mutation unresolved — tag names a debt nothing tracks" "$t3"

# 3b-3e. MUTATION — the id must resolve as a WHOLE id, never as a substring of a longer one (review r4 of
#    vehicle/gates-main, the id-substring class, §11.4.276(C)). The tracker names only a longer id; the tag names
#    the shorter one. Each must still be "resolves to NO tracked item".
t3b="$scratch/t3b"; mk_base "$t3b"; sed -i 's/ATM-101/ATM-1010/' "$t3b/docs/Issues.md"
run 1 "mutation id-suffix — the tracker names only ATM-1010, the tag ATM-101" "$t3b"
t3c="$scratch/t3c"; mk_base "$t3c"; sed -i 's/ATM-101/XATM-101/' "$t3c/docs/Issues.md"
run 1 "mutation id-prefix — the tracker names only XATM-101, the tag ATM-101" "$t3c"
t3d="$scratch/t3d"; mk_base "$t3d"; sed -i 's/ATM-101/ZATM-1019/' "$t3d/docs/Issues.md"
run 1 "mutation id-both — the tracker names only ZATM-1019, the tag ATM-101" "$t3d"
# negative case (the §11.4.201(1) guard): an id written only between punctuation, never beside a space or a line
# edge, still resolves (a boundary narrowed to spaces and line edges would refuse it).
t3e="$scratch/t3e"; mk_base "$t3e"; printf '# Issues\n\nsee (ATM-101).\n[ATM-101]:' > "$t3e/docs/Issues.md"
run 0 "negative id-boundary — ATM-101 written only as '(ATM-101).' and '[ATM-101]:' still resolves" "$t3e"

# 4. MUTATION — condition: the tagged id is malformed (§11.4.54 shape).
t4="$scratch/t4"; mk_base "$t4"
sed -i 's/ATM-101/ATM101/' "$t4/tests/test_regression.sh"
run 1 "mutation malformed — tag id is not <KEY>-NNN" "$t4"

# 5. MUTATION — condition: no required-reviewer declaration exists at all.
t5="$scratch/t5"; mk_base "$t5"; rm -f "$t5/.github/CODEOWNERS"
run 1 "mutation codeowners-absent — protected tests require no reviewer" "$t5"

# 6. MUTATION — condition: a rule exists but does NOT cover the tagged path.
printf 'src/ @core-team\n' > "$t5/.github/CODEOWNERS"
run 1 "mutation uncovered — no owner-bearing rule covers tests/" "$t5"

# 7. MUTATION — condition: the covering rule carries NO owner (nobody reviews).
printf 'tests/\n' > "$t5/.github/CODEOWNERS"
run 1 "mutation ownerless — the covering rule designates no reviewer" "$t5"

# 8. MUTATION — condition: the tag is BLANKET (every test file carries it).
t8="$scratch/t8"; mk_base "$t8"
printf '#!/usr/bin/env bash\n# [PROTECTED-SPEC: ATM-101]\necho guard2\n' > "$t8/tests/test_other.sh"
run 1 "mutation blanket — every test file tagged voids the discipline" "$t8" HELIX_TEST_MODE=1 CM_PROTECTED_MAX_RATIO=0.4
# and the same ambient threshold WITHOUT the test switch must be ignored (fail closed, the census contract)
run 1 "guard — an ambient CM_PROTECTED_MAX_RATIO without HELIX_TEST_MODE=1 is IGNORED (defaults used)" "$t8" CM_PROTECTED_MAX_RATIO=0.4

# 9. Restore-to-PASS: the gate re-evaluates live, it is not stuck on a verdict.
mk_base "$t3"
run 0 "restore — resolvable id restored, gate PASSes again" "$t3"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
