#!/usr/bin/env bash
# cm_blocked_unblock_choices_mutation_test.sh — §1.1 paired mutation test for
# cm_blocked_unblock_choices.sh (§11.4.21).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# the blocked item's declared unblock offer — in a disposable scratch tracker
# (§11.4.84). D43: the mutations remove a sub-fact or a CHOICE; they never touch
# decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (one blocked item with WHAT/WHY/UNBLOCK [A][B]/WHO) PASSES.
#   T2 mutate CONDITION: the Operator-Block-Details line is removed -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: the WHY sub-fact is dropped -> FAILs.
#   T5 mutate CONDITION: the UNBLOCK field is gone -> FAILs.
#   T6 mutate CONDITION: only ONE choice ([A]) -> FAILs (no decision to make).
#   T7 mutate CONDITION: WHO is empty -> FAILs.
#   T8 mutate CONDITION: the details line sits 10 non-blank lines below the
#      status (outside the 8-line window) -> FAILs.
#   T9 false-positive guard: an item blocked with THREE choices PASSes, and a
#      non-blocked item needs no details line at all.
#   T10 SKIP path: no Operator-blocked item -> exit 3, never PASS.
#   T11 SKIP path: no docs/Issues.md -> exit 3, never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_blocked_unblock_choices_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.21, §11.4.34, cm_blocked_unblock_choices.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_blocked_unblock_choices.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-220)"
    fi
}

DETAIL='**Operator-Block-Details:** WHAT: deleting the two orphan copies WHY: needs an operator decision UNBLOCK: [A] retire both · [B] keep both and document WHO: Operator'

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/docs"
    cat > "${scratch}/proj/docs/Issues.md" << EOF
# Issues

## §1.1 — an open item

**Status:** In progress
**Type:** Task

Body.

## §1.2 — a blocked item

**Status:** Operator-blocked
**Type:** Task

${DETAIL}

Body.

## §1.3 — another item

**Status:** Queued
**Type:** Task
EOF
}

# ---- T1 golden-good ----
mk_fixture
expect_rc 0 "T1 golden-GOOD: complete unblock offer PASSES" --root "${scratch}/proj"

# ---- T2 mutate the CONDITION: the details line is removed ----
mk_fixture
grep -v 'Operator-Block-Details' "${scratch}/proj/docs/Issues.md" > "${scratch}/t" && mv "${scratch}/t" "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T2 mutate CONDITION: no Operator-Block-Details FAILs" --root "${scratch}/proj"

# ---- T3 restore ----
mk_fixture
expect_rc 0 "T3 restore -> PASSES again" --root "${scratch}/proj"

# ---- T4 mutate the CONDITION: WHY dropped ----
mk_fixture
sed -i 's/ WHY: needs an operator decision//' "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T4 mutate CONDITION: missing WHY FAILs" --root "${scratch}/proj"

# ---- T5 mutate the CONDITION: UNBLOCK dropped ----
mk_fixture
sed -i 's/ UNBLOCK: \[A\] retire both · \[B\] keep both and document//' "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T5 mutate CONDITION: missing UNBLOCK FAILs" --root "${scratch}/proj"

# ---- T6 mutate the CONDITION: a single choice ----
mk_fixture
sed -i 's/ UNBLOCK: \[A\] retire both · \[B\] keep both and document/ UNBLOCK: [A] retire both/' "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T6 mutate CONDITION: only one enumerated choice FAILs" --root "${scratch}/proj"

# ---- T7 mutate the CONDITION: WHO empty ----
mk_fixture
sed -i 's/ WHO: Operator$//' "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T7 mutate CONDITION: empty WHO FAILs" --root "${scratch}/proj"

# ---- T8 mutate the CONDITION: details outside the 8-line window ----
mk_fixture
awk 'BEGIN{done=0} /Operator-Block-Details/ && !done {for(i=0;i<10;i++) print "filler line"; done=1} {print}' \
    "${scratch}/proj/docs/Issues.md" > "${scratch}/t8" && mv "${scratch}/t8" "${scratch}/proj/docs/Issues.md"
expect_rc 1 "T8 mutate CONDITION: details 10 non-blank lines below the status FAILs" --root "${scratch}/proj"

# ---- T9 false-positive guard: three choices PASS; unblocked items need none ----
mk_fixture
sed -i 's/· \[B\] keep both and document/· [B] keep both and document · [C] defer to the next cycle/' "${scratch}/proj/docs/Issues.md"
expect_rc 0 "T9 false-positive guard: three choices PASS and unblocked items need no details line" --root "${scratch}/proj"

# ---- T10 SKIP path: no blocked item ----
rm -rf "${scratch}/noblock"; mkdir -p "${scratch}/noblock/docs"
printf '# Issues\n\n## §1.1 — x\n\n**Status:** Queued\n**Type:** Task\n' > "${scratch}/noblock/docs/Issues.md"
expect_rc 3 "T10 SKIP path: no Operator-blocked item -> exit 3, never PASS" --root "${scratch}/noblock"

# ---- T11 SKIP path: no tracker ----
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T11 SKIP path: no docs/Issues.md -> exit 3, never PASS" --root "${scratch}/empty"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
