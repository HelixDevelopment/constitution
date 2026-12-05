#!/usr/bin/env bash
# shellcheck disable=SC2034
# tests/extensions/test_pi_context_pruner_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation proof for plugins/pi-context-pruner — the
#   deterministic context pruner added under CON-649.
#
#   plugins/pi-context-pruner/prune.test.mjs asserts fourteen properties of the
#   pruning logic. This suite proves those assertions are LOAD-BEARING: it breaks
#   each safety property in a copy of the shipped TypeScript and asserts that the
#   specific case guarding it fails.
#
#   Mutants (each removes exactly one safety guard):
#     P1  the isError guard is removed        → "isError is never hidden" must fail
#     P2  the recent-window guard is removed  → "keepTurns turns are pristine" must fail
#     P3  the token threshold is ignored      → "shouldPrune: below threshold" must fail
#     P4  the minChars guard is removed       → "a small result is not worth hiding" must fail
#
#   Each of these guards protects the agent's information: without them the pruner
#   would hide errors, hide the turns the agent is actively working in, act far
#   below any real pressure, or replace content with a stub of the same size.
#
# ── Method ──────────────────────────────────────────────────────────────────
#   Mutants are copies of the shipped .ts in a sandbox, driven through the
#   documented PI_CONTEXT_PRUNER_SRC override. No build step and no stub of the
#   logic: the extracted region is the mutated SHIPPED code.
#
# ── Safety ──────────────────────────────────────────────────────────────────
#   Sandbox-only writes ($HOME untouched); removed with safe_rm_rf.
#
# ── Output ──────────────────────────────────────────────────────────────────
#   "killed"/"SURVIVED" per mutant, then PASS/FAIL. Exit 0 all killed.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.115(F), §11.4.201, §11.4.141, §11.4.228
#   plugins/pi-context-pruner/prune.test.mjs, docs/extensions/EXTENSIONS_CATALOG.md
# Classification: universal (§11.4.17).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SRC="$REPO/plugins/pi-context-pruner/pi-context-pruner.ts"
TEST="$REPO/plugins/pi-context-pruner/prune.test.mjs"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"

SB="$(mktemp -d "${TMPDIR:-/tmp}/pruner-mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 2; }
SB="$(realpath -e "$SB")" || exit 2
cleanup() { [ -d "$SB" ] && SAFE_RM_ALLOWED_ROOTS="${SB%/*}" SAFE_RM_MIN_DEPTH=2 safe_rm_rf "$SB" >/dev/null 2>&1; }
trap cleanup EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
nok() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

printf '== control: the unmutated pruner must pass its own suite\n'
if PI_CONTEXT_PRUNER_SRC="$SRC" node "$TEST" >"$SB/control.log" 2>&1; then
  ok "control: prune.test.mjs passes against the shipped source"
else
  nok "control: prune.test.mjs FAILS against the shipped source — mutation results would be meaningless"
  tail -6 "$SB/control.log"
  printf 'test_pi_context_pruner_mutation.sh: PASS %d FAIL %d\n' "$PASS" "$FAIL"
  exit 1
fi

# mutate NAME EXPECTED_CASE SED_EXPR
mutate() {
  local name="$1" expected="$2" sedexpr="$3"
  local m="$SB/pruner.$name.ts"
  cp "$SRC" "$m"
  if ! sed -i "$sedexpr" "$m"; then nok "$name: sed failed — mutant not built"; return; fi
  if cmp -s "$SRC" "$m"; then
    nok "$name: sed changed nothing — the mutation target text moved, fix this suite"
    return
  fi
  local log="$SB/$name.log"
  PI_CONTEXT_PRUNER_SRC="$m" node "$TEST" >"$log" 2>&1
  if [ $? -eq 0 ]; then
    nok "$name: SURVIVED — the suite still passed against the mutant"
    return
  fi
  if grep -q "FAIL $expected" "$log"; then
    ok "$name: killed by $expected"
  else
    # The crash may be the CONTROL needle (region extraction broke), which is a
    # valid kill but must be reported honestly rather than silently accepted.
    if grep -q 'CONTROL:' "$log"; then
      ok "$name: killed by the extraction control needle (mutation broke the region)"
    else
      nok "$name: killed, but NOT by $expected"
      printf '       failing assertions:\n'
      grep '^  FAIL' "$log" | sed 's/^/         /' | head -20
    fi
  fi
}

printf '== mutants\n'

# P1 — stop honouring isError. Errors would be hidden from the agent.
mutate P1 "prune: a tool result with isError is never hidden" \
  's|if (m.isError === true) { out.push(m); continue }|if (false) { out.push(m); continue }|'

# P2 — stop protecting the recent window. The agent loses the turns it is in.
mutate P2 "prune: the most recent keepTurns turns are pristine" \
  's|if (i >= protectedFrom) { out.push(m); continue }|if (false) { out.push(m); continue }|'

# P3 — ignore the measured threshold. Pruning runs with no context pressure.
mutate P3 "shouldPrune: below threshold" \
  's|    if (typeof t !== "number" \|\| !isFinite(t)) return false|    return true|'

# P4 — stop honouring minChars. Tiny results are replaced by same-size stubs.
mutate P4 "prune: a small result is not worth hiding" \
  's|if (text.length < minChars) { out.push(m); continue }|if (false) { out.push(m); continue }|'

printf 'test_pi_context_pruner_mutation.sh: PASS %d FAIL %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
