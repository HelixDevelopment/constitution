#!/usr/bin/env bash
# Purpose:  §1.1 PAIRED MUTATION TEST for scripts/gates/cm_storage_floor_and_scratch_budget.sh
#           (§12.9 / CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET).
#
#           A gate nobody has watched fail is indistinguishable from a gate that cannot fail. This test
#           watches it fail, once per violation class, and watches it pass on the golden-good tree.
#
#           The third case is the important one: it replaces the mechanism with a STUB THAT ALWAYS RETURNS 0.
#           A presence-only gate would still pass on that stub — the tree has the file, it parses, the §12.9
#           text is there — while enforcing nothing at all. The gate passes a presence check but the stub
#           proves the behavioural assertion is the load-bearing half (§11.4.108 layer 3, §11.4.201).
#
# Usage:    bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh [--quiet]
# Inputs:   scripts/gates/cm_storage_floor_and_scratch_budget.sh (the gate under test)
# Outputs:  one PASS/FAIL line per case; exit 0 iff every case behaved as required
# Side-effects: fixtures live in a mktemp -d removed by a trap; the repository is never touched
# Dependencies: bash, mktemp, coreutils
# Cross-references: docs/scripts/storage_budget.md, §12.9, §1.1, §11.4.201, §11.4.108, §11.4.227(A)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_storage_floor_and_scratch_budget.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE" ] || { printf 'FATAL: gate not found at %s\n' "$GATE"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/storage-budget-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

# fixture <name> — a minimal root carrying the three things the gate looks for
fixture() {
    local d="$W/$1"
    mkdir -p "$d/scripts/lib" "$d/docs/scripts"
    printf '# Constitution\n\n### §12.9 Free-space floor\n\nBody.\n' >"$d/Constitution.md"
    printf '#!/usr/bin/env bash\nstorage_check_floor() { return 0; }\n' >"$d/scripts/lib/storage_budget.sh"
    printf '# guide\n' >"$d/docs/scripts/storage_budget.md"
    printf '%s' "$d"
}

expect() { # <want-rc> <label> <root>
    local want="$1" label="$2" root="$3" rc
    bash "$GATE" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

# 1. golden-GOOD: the real tree passes
bash "$GATE" --quiet >/dev/null 2>&1 && ok "golden-GOOD: the real repository passes" || bad "golden-GOOD: the real repository FAILED the gate"

# 2. mutation: the §12.9 block is removed from the canon
D="$(fixture no-block)"; printf '# Constitution\n\nNo anchor here.\n' >"$D/Constitution.md"
expect 1 "mutation killed: §12.9 normative block removed" "$D"

# 3. mutation: the block is DUPLICATED (two block-starts)
D="$(fixture dup-block)"; printf '\n### §12.9 Again\n' >>"$D/Constitution.md"
expect 1 "mutation killed: §12.9 block duplicated" "$D"

# 4. mutation: the mechanism is a STUB that always returns 0 — presence passes, enforcement does not
D="$(fixture stub-lib)"
cat >"$D/scripts/lib/storage_budget.sh" <<'STUB'
#!/usr/bin/env bash
# a library that exists, parses, and enforces NOTHING
storage_check_floor() { return 0; }
storage_check_budget() { return 0; }
storage_check_no_clone() { return 0; }
STUB
expect 1 "mutation killed: mechanism replaced by an always-return-0 stub" "$D"

# 5. mutation: the §11.4.18 companion guide is removed
D="$(fixture no-guide)"; rm -f "$D/docs/scripts/storage_budget.md"
expect 1 "mutation killed: companion guide removed" "$D"

# 6. mutation: the mechanism is removed entirely
D="$(fixture no-lib)"; rm -f "$D/scripts/lib/storage_budget.sh"
expect 1 "mutation killed: mechanism file removed" "$D"

printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
