#!/usr/bin/env bash
# cm_storage_floor_and_scratch_budget.sh — CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET gate (§12.9).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §12.9 makes DISK the fourth host-exhaustion axis (beside §12.6 memory,
# §12.11 build parallelism, §12.12 threads) and demands a free-space floor
# checked BEFORE a write, a byte budget per scratch area, and no full clone or
# worktree inside a scratch area. This gate proves the mechanism that enforces
# those rules is PRESENT and, crucially, that it actually REFUSES — a library
# that exists but returns 0 for everything would satisfy a presence check and
# enforce nothing (§11.4.108 layer 3: source -> artifact -> runtime).
#
# ── What it checks ──────────────────────────────────────────────────────────
#   1. the normative §12.9 block exists in Constitution.md exactly ONCE
#   2. the sanctioned mechanism scripts/lib/storage_budget.sh exists and parses
#   3. the mechanism REFUSES an unsatisfiable floor and ACCEPTS a satisfiable one
#   4. the mechanism REFUSES an over-budget scratch area and ACCEPTS one within budget
#   5. the §11.4.18 companion guide exists
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_storage_floor_and_scratch_budget.sh [--root DIR] [--quiet]
#   exit 0 PASS · 1 FAIL · 2 configuration error (the gate could not run)
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None on the repository. Writes only inside a mktemp scratch dir it removes.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, awk, duck-free coreutils (df, stat, dd, mktemp). Parses under bash -n.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   Constitution.md §12.9; scripts/lib/storage_budget.sh; docs/scripts/storage_budget.md;
#   tests/cm_storage_floor_and_scratch_budget_mutation_test.sh (§1.1);
#   §11.4.201 (a guard must assert the REAL condition), §11.4.108, §11.4.227(A).
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --quiet) QUIET=1 ;;
        -h | --help) sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_storage_floor_and_scratch_budget: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*" >&2; FAILED=1; }
FAILED=0

CANON="$ROOT/Constitution.md"
LIB="$ROOT/scripts/lib/storage_budget.sh"
GUIDE="$ROOT/docs/scripts/storage_budget.md"

[ -f "$CANON" ] || { printf 'cm_storage_floor_and_scratch_budget: no Constitution.md under %s\n' "$ROOT" >&2; exit 2; }

# 1. the normative block, exactly once (§11.4.227(B) block-start, never a bare literal)
n_block="$(grep -c '^### §12\.9 ' "$CANON" 2>/dev/null || true)"
case "$n_block" in
    1) say "§12.9 normative block present exactly once" ;;
    0) fail "§12.9 has NO normative block in Constitution.md — a citation of §12.9 resolves to nothing" ;;
    *) fail "§12.9 block-start occurs ${n_block}x (expected exactly 1) — duplicated anchor text" ;;
esac

# 2. the mechanism exists and parses
if [ ! -f "$LIB" ]; then
    fail "the sanctioned mechanism is missing: scripts/lib/storage_budget.sh (§12.9 names no other)"
else
    bash -n "$LIB" 2>/dev/null || fail "scripts/lib/storage_budget.sh does not parse (bash -n)"
    say "mechanism present and parsing: scripts/lib/storage_budget.sh"
fi

# 3./4. BEHAVIOURAL — the mechanism must actually refuse (§11.4.108 layer 3).
# A presence-only check would pass on a stub that returns 0 for everything, which is exactly the
# bluff §11.4.201 forbids. Each assertion below has a matching ACCEPT case so the gate cannot be
# satisfied by a library that simply refuses everything either.
if [ -f "$LIB" ]; then
    TD="$(mktemp -d)"; trap 'rm -rf "$TD"' EXIT
    # a scratch area with a known, non-trivial size
    dd if=/dev/zero of="$TD/blob" bs=1024 count=64 status=none 2>/dev/null || : >"$TD/blob"

    probe() { # <label> <expected_rc_class: refuse|accept> <script>
        local label="$1" want="$2" script="$3" rc
        bash -c ". '$LIB' >/dev/null 2>&1; $script" >/dev/null 2>&1
        rc=$?
        case "$want" in
            refuse) [ "$rc" -ne 0 ] && say "refuses: $label (rc=$rc)" || fail "did NOT refuse: $label (rc=0) — the rule is not enforced" ;;
            accept) [ "$rc" -eq 0 ] && say "accepts: $label" || fail "wrongly refused: $label (rc=$rc) — a guard that refuses everything is a false positive" ;;
        esac
    }

    probe "an unsatisfiable free-space floor" refuse \
        "STORAGE_FLOOR_MIN_BYTES=100000000000000000 storage_check_floor '$TD'"
    probe "a satisfiable free-space floor" accept \
        "STORAGE_FLOOR_MIN_BYTES=1024 storage_check_floor '$TD'"
    probe "an over-budget scratch area" refuse \
        "storage_check_budget '$TD' 1024"
    probe "a scratch area within budget" accept \
        "storage_check_budget '$TD' 100000000"

    # no-clone-in-scratch: a .git inside the scratch root is refused, a clean one is accepted
    mkdir -p "$TD/clean"
    probe "a clean scratch area" accept "storage_check_no_clone '$TD'"
    mkdir -p "$TD/clone"; : >"$TD/clone/.git"
    probe "a clone inside the scratch area" refuse "storage_check_no_clone '$TD'"
fi

# 5. the companion guide (§11.4.18)
[ -f "$GUIDE" ] && say "companion guide present: docs/scripts/storage_budget.md" \
    || fail "§11.4.18 companion guide missing: docs/scripts/storage_budget.md"

if [ "$FAILED" -ne 0 ]; then
    printf 'CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET: FAIL — see the FAIL lines above.\n'
    exit 1
fi
printf 'CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET: PASS — §12.9 text present, mechanism present and it really refuses.\n'
exit 0
