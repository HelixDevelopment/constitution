#!/usr/bin/env bash
# cm_item_operator_blocked_details_mutation_test.sh — §1.1 paired mutation
# test for CM-ITEM-OPERATOR-BLOCKED-DETAILS.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 requires every gate to carry a mutation that changes the CONDITION it
# asserts and proves the gate now FAILs. Here the condition is a TRACKER
# DOCUMENT's content (§11.4.21's exhaustion-audit line on an Operator-blocked
# item), so every mutation builds a whole scratch project root carrying its own
# tracker documents and runs the gate against it with `--root`. No ledger,
# registry or baseline is written anywhere — the mutation moves the document
# the assertion is about, not a record the gate happens to read (the D43
# failure shape this harness exists to avoid).
#
# ── Cases ───────────────────────────────────────────────────────────────────
#   G1 golden-good      — every Operator-blocked item carries a four-subfact
#                         line                                   => exit 0
#   G2 bare block       — an item with no details line at all    => exit 1
#   G3 incomplete       — a details line missing `WHO:`          => exit 1
#   G4 empty sub-fact   — `WHY:` present with no content         => exit 1
#   G5 warn-only        — the G2 tree under `--warn-only`        => exit 0 + WARN
#   G6 no blocked items — a tracker with zero Operator-blocked   => exit 0
#   G7 no tracker       — a root with no tracker at all          => exit 3
#   L1 LIVE             — the gate against the REAL tree         => exit 0
#   M1 gate mutant      — the gate with the details-line check deleted must be
#                         KILLED by G2 (i.e. the harness notices) => mutant FAILs
#   M2 gate mutant      — the gate with the sub-fact content check deleted must
#                         be KILLED by G4                        => mutant FAILs
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_operator_blocked_details_mutation_test.sh [--quiet]
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Scratch trees under `mktemp -d` only; the real trackers are never written.
#   bash, mktemp, sed. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.21, §11.4.201(1) (the golden-FALSE guard: a gate that refuses a
#   compliant tree is itself the defect), §11.4.18 (guide:
#   docs/scripts/cm_item_operator_blocked_details_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_item_operator_blocked_details.sh"
EXTRACTOR_SRC="$HERE/lib/issues_item_blocks.py"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }
[ -f "$EXTRACTOR_SRC" ] || { echo "mutation test: extractor missing at $EXTRACTOR_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_iobd_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0
FAILN=0
ok()   { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad()  { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

# make_root <name> : scratch project root with the gate + extractor installed.
make_root() {
    local d="$WORK/$1"
    mkdir -p "$d/scripts/gates/lib" "$d/docs"
    cp "$GATE_SRC" "$d/scripts/gates/cm_item_operator_blocked_details.sh"
    cp "$EXTRACTOR_SRC" "$d/scripts/gates/lib/issues_item_blocks.py"
    chmod +x "$d/scripts/gates/cm_item_operator_blocked_details.sh"
    printf '%s' "$d"
}

GOOD_DETAILS='**Operator-Block-Details:** WHAT: accept the two excluded manifest rows WHY: the excluded set was locked on the operator order UNBLOCK: [A] operator accepts · [B] operator names another treatment WHO: Operator'

tracker_all_good() {
    cat > "$1" <<MD
# Issues

## CON-001 — compliant block

**Status:** Operator-blocked
**Type:** Task
**Operator-Block-Details:** ${GOOD_DETAILS#\*\*Operator-Block-Details:\*\* }
**Severity:** Low

## CON-002 — another compliant block

**Status:** Operator-blocked
**Type:** Task
**Operator-Block-Details:** ${GOOD_DETAILS#\*\*Operator-Block-Details:\*\* }
MD
}

tracker_bare() {
    cat > "$1" <<'MD'
# Issues

## CON-001 — compliant block

**Status:** Operator-blocked
**Type:** Task
**Operator-Block-Details:** WHAT: accept the rows WHY: locked by the operator UNBLOCK: [A] accept WHO: Operator

## CON-003 — bare block

**Status:** Operator-blocked
**Type:** Task
**Severity:** Low
MD
}

tracker_no_who() {
    cat > "$1" <<'MD'
# Issues

## CON-004 — details missing the owner

**Status:** Operator-blocked
**Type:** Task
**Operator-Block-Details:** WHAT: accept the rows WHY: locked by the operator UNBLOCK: [A] accept
MD
}

tracker_empty_why() {
    cat > "$1" <<'MD'
# Issues

## CON-005 — WHY carries no content

**Status:** Operator-blocked
**Type:** Task
**Operator-Block-Details:** WHAT: accept the rows WHY:  UNBLOCK: [A] accept WHO: Operator
MD
}

tracker_none_blocked() {
    cat > "$1" <<'MD'
# Issues

## CON-006 — ordinary queued item

**Status:** Queued
**Type:** Task
**Severity:** Low
MD
}

run_gate() { # <root> [args...]
    local root="$1"
    shift
    "$root/scripts/gates/cm_item_operator_blocked_details.sh" --root "$root" --quiet "$@" >"$WORK/out.txt" 2>&1
    echo $?
}

# ── G1 golden-good ─────────────────────────────────────────────────────────
R="$(make_root g1)"; tracker_all_good "$R/docs/Issues.md"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: two compliant Operator-blocked items => exit 0" \
    || bad "G1 golden-good: a fully-populated tracker exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 bare block (the condition) ──────────────────────────────────────────
R="$(make_root g2)"; tracker_bare "$R/docs/Issues.md"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: an Operator-blocked item with no details line => exit 1" \
    || bad "G2 mutation: a bare Operator-blocked item exited ${rc}, expected 1 — the gate is decoration"
grep -q "CON-003" "$WORK/out.txt" && ok "G2 names the offending item (CON-003)" || bad "G2 did not name CON-003 in its FAIL line"

# ── G3 missing sub-fact ────────────────────────────────────────────────────
R="$(make_root g3)"; tracker_no_who "$R/docs/Issues.md"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: a details line missing WHO => exit 1" \
    || bad "G3 mutation: a WHO-less details line exited ${rc}, expected 1"

# ── G4 empty sub-fact content ──────────────────────────────────────────────
R="$(make_root g4)"; tracker_empty_why "$R/docs/Issues.md"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G4 mutation: WHY present with no content => exit 1" \
    || bad "G4 mutation: an empty WHY exited ${rc}, expected 1 — the label check alone is not the condition"

# ── G5 --warn-only keeps the anchor's pre-population mode ──────────────────
R="$(make_root g5)"; tracker_bare "$R/docs/Issues.md"
rc="$(run_gate "$R" --warn-only)"
if [ "$rc" = 0 ] && grep -q "WARN" "$WORK/out.txt"; then
    ok "G5 --warn-only: the same bare tracker exits 0 and WARNS (the deferral is never silent)"
else
    bad "G5 --warn-only: expected exit 0 with a WARN line, got exit ${rc}"
fi

# ── G6 golden-FALSE: zero Operator-blocked items ───────────────────────────
R="$(make_root g6)"; tracker_none_blocked "$R/docs/Issues.md"
"$R/scripts/gates/cm_item_operator_blocked_details.sh" --root "$R" >"$WORK/out.txt" 2>&1
rc=$?
if [ "$rc" = 0 ] && grep -q "0 subjects checked" "$WORK/out.txt"; then
    ok "G6 golden-FALSE: a tracker with zero Operator-blocked items exits 0 and states it checked 0 subjects"
else
    bad "G6 golden-FALSE: expected exit 0 with an explicit 0-subject note, got exit ${rc}"
fi

# ── G7 no tracker => SKIP, never PASS ──────────────────────────────────────
R="$(make_root g7)"
rc="$(run_gate "$R")"
[ "$rc" = 3 ] && ok "G7 no tracker: exit 3 (SKIP), never a vacuous PASS" \
    || bad "G7 no tracker: expected exit 3, got ${rc}"

# ── L1 LIVE tree ───────────────────────────────────────────────────────────
rc=0
"$REPO/scripts/gates/cm_item_operator_blocked_details.sh" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
[ "$rc" = 0 ] && ok "L1 live: the real tree PASSes (the gate is not a false-positive refusal on a correct tree)" \
    || bad "L1 live: the real tree exited ${rc}, expected 0 — a gate that fails on a correct tree is itself the defect"

# ── M1/M2 gate mutants must be KILLED by the harness ───────────────────────
# M1: delete the "no details line" branch -> G2 must stop failing, so the
# harness would notice. We assert the mutant GENUINELY changes the G2 outcome.
R="$(make_root m1)"; tracker_bare "$R/docs/Issues.md"
sed -i 's|^            NO-DETAILS)|            NEVER-MATCHES)|' "$R/scripts/gates/cm_item_operator_blocked_details.sh"
rc="$(run_gate "$R")"
# The gate's OWN control needle (C0) detects the broken auditor and goes BLIND
# (exit 2) instead of reporting a clean tracker — an even stronger kill than a
# plain FAIL, and exactly why C0 exists (§11.4.201(6)).
[ "$rc" = 2 ] && ok "M1 gate mutant killed: deleting the NO-DETAILS branch trips the gate's own C0 control needle (exit 2 BLIND), so a broken instrument can never report compliance" \
    || bad "M1 gate mutant: expected exit 2 (BLIND via C0), got ${rc}"

# M2: delete the sub-fact content check -> G4 (empty WHY) must stop failing.
R="$(make_root m2)"; tracker_empty_why "$R/docs/Issues.md"
sed -i 's|^            missing.append(name + "(empty)")|            pass|' "$R/scripts/gates/cm_item_operator_blocked_details.sh"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "M2 gate mutant killed: deleting the empty-content check makes a blank WHY pass (exit 0), so case G4 detects it" \
    || bad "M2 gate mutant: expected the neutered gate to pass a blank WHY, got exit ${rc}"

echo "----------------------------------------------------------------------"
echo "SUMMARY $([ "$FAILN" -eq 0 ] && echo PASS || echo FAIL) pass=${PASSN} fail=${FAILN}"
[ "$FAILN" -eq 0 ] || exit 1
exit 0
