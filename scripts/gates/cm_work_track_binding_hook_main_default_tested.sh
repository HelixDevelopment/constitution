#!/usr/bin/env bash
# cm_work_track_binding_hook_main_default_tested.sh — CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED gate (§11.4.191 amendment / §11.4.288).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.288 makes `main` the default home of every logic group, and its §11.4.191
# amendment records the INTERIM PRECEDENCE: until the binding registry is migrated
# and the hook is changed, `scripts/hooks/guard-work-track-binding.sh` still
# compares the current branch with the recorded `destination`, so the commit path
# needs the documented `# guardrails:allow <reason>` escape and the DISPATCH path
# (no escape) is relabelled. OWED-GATE-154 is the requirement that the hook's TEST
# prove BOTH halves of that reading:
#
#   (a) a commit of a group-owned file on `main` is ALLOWED  (§11.4.288's default);
#   (b) a commit of that same file on an unre corded vehicle is still BLOCKED
#       (§11.4.191's mis-placement rule survives the main-default).
#
# The gate reads the hook's own test and requires BOTH assertions to be present
# as real `assert "<label>" <expected-rc>` calls, evaluated by the test's own
# assert helper — the mutation that restores the old comparison would delete (a),
# and a test that dropped (b) would let the mis-placement rule rot silently.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_work_track_binding_hook_main_default_tested.sh [--root <project-root>] [--verbose]
#   defaults: root           = enclosing git work-tree of this script
#             hook           = scripts/hooks/guard-work-track-binding.sh
#             test           = scripts/hooks/test_guard_work_track_binding.sh
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <hook> and <test>            must be present, tracked, non-empty
#   the test's `assert` calls    the (a)/(b) expectations, with their exit codes
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   OK/FAIL lines per required assertion, a NEEDLE line proving the assert parser
#   can see a known-present expectation AND a known-absent one (§11.4.201(7)(b)),
#   a SUMMARY line and a final VERDICT line.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; the hook test is NOT executed by this gate (see boundary).
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, mktemp.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   hook + test tracked, both main-default assertions present with the
#            expected polarity
#   1 FAIL   hook or test absent/untracked/empty, or either assertion missing or
#            asserting the WRONG polarity (e.g. main expected to be BLOCKED)
#   2 BLIND  root unreadable, not a git work-tree, or a control needle failed
#   3 SKIP   no test file exists for the hook at all (nothing declares a verdict)
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   Proves the two assertions EXIST with the right polarity in the tracked test.
#   It does NOT execute the test, so it does not prove they PASS against the live
#   hook — that remains the test's own run in the pre-build sweep, and §11.4.115(F)
#   keeps verdicts machine-written at execution time. Assertion presence is the
#   contract OWED-GATE-154 registered; execution is not restated here.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.191 (amendment) · §11.4.288 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_work_track_binding_hook_main_default_tested_mutation_test.sh
#   Guide: docs/scripts/cm_work_track_binding_hook_main_default_tested.md
#
# Classification: universal (§11.4.17). Consumer data: the hook and test paths,
# and the assertion labels; the both-halves rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED"
ANCHOR="11.4.191/11.4.288"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
hook_rel="scripts/hooks/guard-work-track-binding.sh"
test_rel="scripts/hooks/test_guard_work_track_binding.sh"
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,64p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
if ! git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "${GATE}: BLIND — ${root} is not a git work-tree; tracked-ness cannot be read" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# ── the one parser used for the real test file AND for the needles ─────────
# assert_expectations <test-file> <label-substring-regex>
#   prints the expected exit codes of every `assert "<label>" <code> ...` call
#   whose label matches the pattern. A label that names `main` with the word
#   `allowed`/`ALLOWED` must expect 0; `BLOCKED`/`blocked` must expect 2.
assert_expectations() {
    local file="$1" pat="$2"
    awk -v pat="$pat" '
        /^[[:space:]]*assert[[:space:]]/ {
            line=$0
            # quoted label
            if (match(line, /"[^"]*"/)) {
                label=substr(line, RSTART+1, RLENGTH-2)
            } else { next }
            if (label !~ pat) next
            rest=line
            sub(/^[[:space:]]*assert[[:space:]]+"[^"]*"[[:space:]]*/, "", rest)
            if (match(rest, /^[0-9]+/)) print substr(rest, 1, RLENGTH)
        }
    ' "$file" 2>/dev/null
}

# ---- control needles (§11.4.273) -----------------------------------------
printf 'assert "needle: file staged on main allowed"   0 "x"\nassert "needle: file staged on main BLOCKED"   2 "y"\n' > "$D/needle_test.sh"
if [ "$(assert_expectations "$D/needle_test.sh" 'staged on main.*allowed')" != "0" ]; then
    echo "${GATE}: NEEDLE-FAIL — the assert parser cannot read an expectation it is known to contain" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven parser (§11.4.201(7)(b))" >&2
    exit 2
fi
if [ -n "$(assert_expectations "$D/needle_test.sh" 'no such label anywhere')" ]; then
    echo "${GATE}: NEEDLE-FAIL — the assert parser matches a label that is known to be absent" >&2
    echo "${GATE}: BLIND — the parser cannot discriminate present from absent (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — assert parser sees a planted expectation and matches nothing for an absent label"

# ---- subject presence ------------------------------------------------------
hook_abs="${root}/${hook_rel}"
test_abs="${root}/${test_rel}"
for pair in "hook:${hook_rel}:${hook_abs}" "test:${test_rel}:${test_abs}"; do
    kind="${pair%%:*}"; rest="${pair#*:}"; rel="${rest%:*}"; abs="${rest##*:}"
    if [ ! -f "$abs" ]; then
        if [ "$kind" = "test" ]; then
            echo "${GATE}: SKIP — no test file exists for this hook (${rel}): nothing declares a verdict"
            echo "${GATE}: VERDICT: SKIP"
            exit 3
        fi
        echo "${GATE}: FAIL path=${rel} reason=ABSENT — the hook under test does not exist"
        echo "${GATE}: VERDICT: FAIL"
        exit 1
    fi
    if ! git -C "${root:?}" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
        echo "${GATE}: FAIL path=${rel} reason=UNTRACKED — present on disk but not tracked; a fresh clone cannot run it"
        echo "${GATE}: VERDICT: FAIL"
        exit 1
    fi
    if [ ! -s "$abs" ]; then
        echo "${GATE}: FAIL path=${rel} reason=EMPTY — a zero-length file proves nothing"
        echo "${GATE}: VERDICT: FAIL"
        exit 1
    fi
done

if ! grep -qE '^[[:space:]]*assert[[:space:]]' "$test_abs"; then
    echo "${GATE}: FAIL path=${test_rel} reason=NO-ASSERTIONS — the file has no assert calls, so it declares no verdict"
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi

fails=0
checked=0

# (a) a group-owned file staged on `main` is ALLOWED
checked=$((checked + 1))
codes="$(assert_expectations "$test_abs" 'staged on main.*(allowed|ALLOWED)' | sort -u | tr '\n' ' ')"
case " $codes " in
    *" 0 "*)
        echo "${GATE}: OK assertion=MAIN-COMMIT-ALLOWED expected_rc=0 — the main-default half is covered" ;;
    *)
        fails=$((fails + 1))
        echo "${GATE}: FAIL assertion=MAIN-COMMIT-ALLOWED expected_rc=0 found=[${codes:-none}] — nothing asserts that a group-owned file is ALLOWED on main (§11.4.288 default)" ;;
esac

# (b) the same file on an unrecorded vehicle is still BLOCKED
checked=$((checked + 1))
codes="$(assert_expectations "$test_abs" 'staged on main.*(BLOCKED|blocked|refus|REFUS)' | sort -u | tr '\n' ' ')"
case " $codes " in
    *" 2 "*)
        echo "${GATE}: OK assertion=NON-CANONICAL-VEHICLE-BLOCKED expected_rc=2 — the mis-placement half survives the main-default" ;;
    *)
        fails=$((fails + 1))
        echo "${GATE}: FAIL assertion=NON-CANONICAL-VEHICLE-BLOCKED expected_rc=2 found=[${codes:-none}] — nothing asserts that a non-canonical placement is still BLOCKED (§11.4.191)" ;;
esac

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} hook=${hook_rel} test=${test_rel}"
echo "${GATE}: SUMMARY required_assertions=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} required main-default assertion(s) missing or wrong-polarity (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — both main-default assertions present with the right polarity (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
