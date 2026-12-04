#!/usr/bin/env bash
# Purpose:  §1.1 PAIRED MUTATION TEST for scripts/gates/cm_covenant_12_9_propagation.sh
#           (§12.9 / CM-COVENANT-12-9-PROPAGATION).
#
#           Watches the gate fail once per violation class and pass on the golden-good tree, so the gate is
#           proven able to fail (§11.4.227(A): an unpaired gate is a bluff gate).
#
# Usage:    bash scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh [--quiet]
# Inputs:   scripts/gates/cm_covenant_12_9_propagation.sh (the gate under test)
# Outputs:  one PASS/FAIL line per case; exit 0 iff every case behaved as required
# Side-effects: fixtures live in a mktemp -d removed by a trap; the repository is never touched
# Dependencies: bash, mktemp
# Cross-references: docs/scripts/cm_covenant_12_9_propagation.md, §12.9, §1.1, §11.4.201(1)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_covenant_12_9_propagation.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE" ] || { printf 'FATAL: gate not found at %s\n' "$GATE"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/cov129-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

CANON_OK='# Constitution

### §12.9 Free-space floor

Body.
'

fixture() { # <name> [carrier-body]
    local d="$W/$1"
    mkdir -p "$d"
    printf '%s' "$CANON_OK" >"$d/Constitution.md"
    [ -n "${2:-}" ] && printf '%s' "$2" >"$d/AGENTS.md"
    printf '%s' "$d"
}

expect() { # <want-rc> <label> <root>
    local want="$1" label="$2" root="$3" rc
    bash "$GATE" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

# 1. golden-GOOD: the real repository passes
bash "$GATE" --quiet >/dev/null 2>&1 && ok "golden-GOOD: the real repository passes" \
    || bad "golden-GOOD: the real repository FAILED"

# 2. mutation: a carrier enumerates all three axes but omits §12.9
D="$(fixture carrier-no-129 'See §12.6 memory, §12.11 builds, §12.12 threads.
')"
expect 1 "mutation killed: carrier enumerates §12.6/§12.11/§12.12 but not §12.9" "$D"

# 3. mutation: that same carrier, now carrying §12.9, passes (the guard is not a blanket refusal)
D="$(fixture carrier-with-129 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
')"
expect 0 "golden-GOOD: the same carrier passes once it mentions §12.9" "$D"

# 4. mutation: the canon §12.9 block is removed
D="$(fixture no-canon)"; printf '# Constitution\n\nNo anchor.\n' >"$D/Constitution.md"
expect 1 "mutation killed: canon §12.9 block removed" "$D"

# 5. mutation: the canon §12.9 block is duplicated
D="$(fixture dup-canon)"; printf '\n### §12.9 Again\n' >>"$D/Constitution.md"
expect 1 "mutation killed: canon §12.9 block duplicated" "$D"

# 6. a carrier that does NOT enumerate the axes is not reached (no false-positive refusal, §11.4.201(1))
D="$(fixture unrelated-carrier 'This carrier says nothing about the §12 axes.
')"
expect 0 "no false positive: a carrier outside the rule is not refused" "$D"

printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
