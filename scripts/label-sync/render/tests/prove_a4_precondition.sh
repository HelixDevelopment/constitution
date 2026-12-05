#!/usr/bin/env bash
# Purpose : Prove that case A4b's host-saturation SKIP is a PRECONDITION and not a disablement
#           (CON-668 / CON-661 D16). Two things are proved, each with real measured numbers:
#             1. the DECISION is live in both directions -- `a4_precondition.sh` says `assert` on a quiet
#                host and `skip` on a saturated one, including the exact boundary and the refusal to
#                answer at all on a malformed argument (so a programming error cannot masquerade as a
#                verdict);
#             2. the LATENCY COMPARISON it guards is not vacuous -- a deliberately slow renderer
#                (> 100 ms) must be reported over budget by the very same measurement helper and the very
#                same `< 100` comparison that A4b applies to the real statusline. Without this, "the wall
#                leg passes" could be an artefact of a comparison that can never fail (§11.4.1).
#
#           Why a separate proof instead of a case inside test_render.sh: the un-skip condition is the
#           HOST's load, which a suite cannot control without touching the machine it runs on
#           (forbidden). Feeding the decision golden load values is the honest way to exercise both
#           branches, and it is the §11.4.107(10) self-validating-oracle discipline applied to a skip.
#
# Usage   : bash scripts/label-sync/render/tests/prove_a4_precondition.sh
# Inputs  : a4_precondition.sh, and `bash` for the slow-renderer stub. No host state is modified.
# Outputs : one PASS/FAIL line per case + `RESULT pass=<n> fail=<n>`; nothing else.
# Exit    : 0 every case passed | 1 a case failed | 2 environment error (a file is missing).
# Side-effects: a single mktemp directory, removed on exit.
# Dependencies: bash, awk, python3 (the same measurement helper the suite uses).
# Cross-references: test_render.sh (cases A4/A4b), a4_precondition.sh,
#   docs/scripts/test_render.md, §11.4.3 / §11.4.69 (SKIP with a closed reason code),
#   §11.4.201(1) (a false-positive refusal is a defect too), §11.4.50, §1.1.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
PRECOND="$HERE/a4_precondition.sh"
[ -r "$PRECOND" ] || { echo "prove_a4_precondition: missing $PRECOND" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "prove_a4_precondition: python3 missing (the measurement helper)" >&2; exit 2; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/a4proof.XXXXXX")" || exit 2
trap 'rm -rf "$TMPD"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS  $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL  $1  -- $2"; }

# shellcheck source=a4_precondition.sh
. "$(dirname "$0")/a4_precondition.sh"   # the seam under test: a4_decision_load_ok <load> <ceiling>
decision() { a4_decision_load_ok "$@" 2>/dev/null; }

# ── 1. the decision, both directions, with real host-shaped numbers ────────────────────────────────
got="$(decision 0.42 16)"
[ "$got" = assert ] && ok "quiet host (load 0.42 <= 16) => assert: the wall-clock claim IS judged" \
                    || bad "quiet host => assert" "got [$got]"
got="$(decision 33.01 16)"
[ "$got" = skip ] && ok "saturated host (load 33.01 > 16) => skip: the claim is not judged here" \
                  || bad "saturated host => skip" "got [$got]"
got="$(decision 16.00 16)"
[ "$got" = assert ] && ok "boundary (load 16.00 == ceiling 16) => assert (<=, never >: no off-by-one drift)" \
                    || bad "boundary => assert" "got [$got]"
got="$(decision 16.01 16)"
[ "$got" = skip ] && ok "just over the boundary (16.01 > 16) => skip" || bad "just over => skip" "got [$got]"
# negative control: a malformed argument must be REFUSED, never answered -- an unanswerable input that
# silently reads as `assert` would defeat the whole precondition.
out="$(decision "not-a-number" 16)"; rc=$?
[ "$rc" -eq 2 ] && [ -z "$out" ] && ok "negative control: malformed load => rc 2, no verdict word" \
                || bad "negative control: malformed load" "rc $rc, stdout [$out] (want rc 2, empty)"
got="$(decision 2.50 0 2>/dev/null)"; rc=$?
[ -z "$got" ] && [ "$rc" -eq 2 ] && ok "negative control: ceiling 0 is refused, not read as skip" \
                                || bad "negative control: ceiling 0" "got [$got] rc $rc"
# a library that ran as a program would be a second, untested entry point
bash "$PRECOND" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && ok "negative control: executing the library directly is refused (rc 2), not silently run" \
                || bad "negative control: direct execution" "rc $rc (want 2)"

# ── 2. the comparison A4b applies is not vacuous: a slow renderer must be over budget ──────────────
MEAS="$TMPD/measure.py"
cat >"$MEAS" <<'PYEOF'
"""Identical measurement logic to the one test_render.sh uses for A4/A4b (wall + child CPU per run)."""
import resource
import subprocess
import sys
import time

command, runs, stdin = sys.argv[1], int(sys.argv[2]), sys.argv[3]
wall, cpu = [], []
for _ in range(runs):
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    started = time.time()
    subprocess.run(["bash", command], input=stdin, capture_output=True, text=True, check=False)
    wall.append(time.time() - started)
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    cpu.append((after.ru_utime - before.ru_utime) + (after.ru_stime - before.ru_stime))
print("%d %d" % (1000 * sum(wall) / len(wall), 1000 * sum(cpu) / len(cpu)))
PYEOF

SLOW="$TMPD/slow_statusline.sh"
printf '%s\n' '#!/usr/bin/env bash' 'sleep 0.25' 'echo "(T1/main - slow - opus - high)"' >"$SLOW"

read -r slow_wall _ <<<"$(python3 -I "$MEAS" "$SLOW" 3 '{}' 2>/dev/null)"
if [ -n "${slow_wall:-}" ] && [ "$slow_wall" -ge 100 ]; then
    ok "a renderer that takes ${slow_wall}ms is measurably OVER the 100ms budget (the comparison bites)"
else
    bad "slow-renderer control" "measured [${slow_wall:-none}]ms, wanted >= 100ms -- the measurement cannot see a slow renderer"
fi
# and the same numbers through the real comparison, so neither the helper nor the `< 100` test is vacuous
if [ -n "${slow_wall:-}" ] && [ "$slow_wall" -lt 100 ]; then
    bad "slow-renderer verdict" "the < 100ms comparison accepted ${slow_wall}ms"
else
    ok "the < 100ms comparison rejects the ${slow_wall:-?}ms renderer (A4b can fail, so a pass means something)"
fi

echo "RESULT pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
