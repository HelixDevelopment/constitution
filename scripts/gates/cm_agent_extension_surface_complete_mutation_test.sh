#!/usr/bin/env bash
# cm_agent_extension_surface_complete_mutation_test.sh — paired §1.1 mutation test
# for the CM-AGENT-EXTENSION-SURFACE-COMPLETE gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves the gate is LOAD-BEARING rather than decorative (§11.4.115(F): a guard
#   never observed FAILING on the genuinely-broken artifact is unvalidated
#   instrumentation). Each mutant below disables exactly ONE invariant of
#   scripts/gates/cm_agent_extension_surface_complete.sh in a temp COPY; the
#   functional suite (tests/extensions/test_agent_extension_surface.sh) must then
#   FAIL. A mutant the suite still passes is reported SURVIVED and fails this
#   test — the mutant is the evidence, not the assertion.
#
#   The seven invariants mutated are the seven the operator's requirement rests on:
#     M1 A1 every extension-directory entry is classified
#     M2 A2 a managed entry is a SYMLINK to its canonical source (no copy drift)
#     M3 A3 an external entry is NOT a symlink (no mis-classification)
#     M4 A4 every registered package is declared
#     M5 A5 one capability has one live implementation (duplicate detection)
#     M6 A6 a REACHABLE capability cell's mechanism resolves (no over-claim)
#     M7    a host with no Pi surface is BLIND, never a silent PASS
#
# ── Method (§11.4.289) ──────────────────────────────────────────────────────
#   The REAL gate file is copied, mutated with an explicit exact-string edit, and
#   driven through the REAL functional suite. Two anti-tautology checks are made
#   per mutant (§11.4.201(7): a mutation that only deletes the literal a check
#   greps for is refused):
#     1. the mutant file MUST differ from the original (`cmp`), so a no-op edit
#        cannot masquerade as a kill;
#     2. the mutant MUST still parse (`bash -n`), so a syntax break cannot
#        masquerade as a kill.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh [--quiet]
#   Exit 0 = every mutant was killed · 1 = at least one survived.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes only inside one `mktemp -d` sandbox, removed by the EXIT trap. The real
#   tree is never mutated (§11.4.84).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (every gate paired with a mutation that proves the gate catches the
#   regression) · §11.4.115(F) · §11.4.201 · §11.4.224 · §11.4.84 ·
#   gate: scripts/gates/cm_agent_extension_surface_complete.sh ·
#   suite: tests/extensions/test_agent_extension_surface.sh
# Classification: universal (§11.4.17).
# Last verified: 2026-12-05
set -uo pipefail
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
GATE="$SELF_DIR/cm_agent_extension_surface_complete.sh"
SUITE="$REPO/tests/extensions/test_agent_extension_surface.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

# shellcheck source=../lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
[ -f "$GATE" ]  || { printf 'gate not found: %s\n' "$GATE" >&2; exit 2; }
[ -f "$SUITE" ] || { printf 'suite not found: %s\n' "$SUITE" >&2; exit 2; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/surface-mut.XXXXXX")" || exit 2
SB="$(realpath -e "$SB")" || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() { [ -d "$SB" ] && { chmod -R u+w "$SB" 2>/dev/null || true; safe_rm_rf "$SB"; }; }
trap cleanup EXIT

KILLED=0; SURVIVED=0; BROKEN=0
say() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }

# mutate <id> <from> <to> — writes $SB/gate_<id>.sh; 0 = mutant is valid & different.
mutate() {
    local id=$1 from=$2 to=$3 out="$SB/gate_$1.sh"
    python3 - "$GATE" "$out" "$from" "$to" <<'PY'
import sys
src, dst, frm, to = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(frm) != 1:
    print("MUTATION-ANCHOR-NOT-UNIQUE:%d" % s.count(frm), file=sys.stderr)
    raise SystemExit(3)
open(dst, "w", encoding="utf-8").write(s.replace(frm, to))
PY
    local rc=$?
    if [ "$rc" -ne 0 ]; then
        printf 'BROKEN %s: the mutation anchor is not unique in the gate (it must be)\n' "$id"
        BROKEN=$((BROKEN + 1)); return 1
    fi
    if cmp -s "$GATE" "$out"; then
        printf 'BROKEN %s: the mutant is byte-identical to the gate (a no-op mutation proves nothing)\n' "$id"
        BROKEN=$((BROKEN + 1)); return 1
    fi
    if ! bash -n "$out" 2>/dev/null; then
        printf 'BROKEN %s: the mutant does not parse — a syntax break is not a kill\n' "$id"
        BROKEN=$((BROKEN + 1)); return 1
    fi
    return 0
}

# kill <id> <label> <from> <to>
kill() {
    local id=$1 label=$2 from=$3 to=$4 mut out rc
    say "=== mutant $id — $label"
    mutate "$id" "$from" "$to" || return 0
    mut="$SB/gate_$id.sh"
    out=$(GATE_UNDER_TEST="$mut" bash "$SUITE" 2>&1); rc=$?
    if [ "$rc" -ne 0 ]; then
        KILLED=$((KILLED + 1))
        say "  killed  ($label): the suite failed under the mutant, as it must"
        [ "$QUIET" -eq 1 ] || printf '%s\n' "$out" | grep -E '^  FAIL' | head -3 | sed 's/^/      /'
    else
        SURVIVED=$((SURVIVED + 1))
        printf 'SURVIVED %s (%s): the suite still PASSED with this invariant disabled — the gate is not load-bearing here\n' "$id" "$label"
    fi
}

say "cm_agent_extension_surface_complete_mutation_test: gate=$GATE"

# M1 — stop failing on an unexplained extension-directory entry (A1).
kill M1 "A1 unexplained entry" \
    'fail "A1${TAB}unexplained entry' \
    'pass "A1${TAB}unexplained entry'

# M2 — accept a regular FILE where a managed symlink is required (A2 copy drift).
kill M2 "A2 managed entry must be a symlink" \
    'if [ ! -L "$target" ]; then' \
    'if false; then'

# M3 — accept a SYMLINK on an entry declared external (A3 mis-classification).
kill M3 "A3 external entry must not be a symlink" \
    'fail "A3${TAB}$entry is declared $cls but is a SYMLINK' \
    'pass "A3${TAB}$entry is declared $cls but is a SYMLINK'

# M4 — accept an undeclared registered package (A4).
kill M4 "A4 every registered package is declared" \
    'fail "A4${TAB}undeclared package' \
    'pass "A4${TAB}undeclared package'

# M5 — stop detecting two live implementations of one capability (A5).
kill M5 "A5 one capability, one live implementation" \
    'if [ "${#LIVE_FOR[@]}" -le 1 ]; then' \
    'if true; then'

# M6 — accept a REACHABLE capability cell whose mechanism does not resolve (A6).
kill M6 "A6 no capability over-claim" \
    'if [ -n "$bad" ]; then' \
    'if false; then'

# M7 — report a host with no Pi surface as clean instead of BLIND.
kill M7 "no Pi surface is BLIND, not PASS" \
    'if [ "$INSPECTED" -eq 0 ]; then' \
    'if false; then'

printf 'cm_agent_extension_surface_complete_mutation_test: killed=%d survived=%d broken=%d\n' \
    "$KILLED" "$SURVIVED" "$BROKEN"
if [ "$SURVIVED" -ne 0 ] || [ "$BROKEN" -ne 0 ] || [ "$KILLED" -eq 0 ]; then
    printf 'RESULT: FAIL\n'; exit 1
fi
printf 'RESULT: PASS (every mutant killed)\n'
exit 0
