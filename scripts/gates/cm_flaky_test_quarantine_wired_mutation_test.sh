#!/usr/bin/env bash
# cm_flaky_test_quarantine_wired_mutation_test.sh — §1.1 paired mutation test
# for CM-FLAKY-TEST-QUARANTINE-WIRED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Every mutation changes the CONDITION —
# whether a quarantined test carries a LIVE tracked deadline, and whether the
# blocking runner actually refuses the quarantine directory (D43: the property,
# never an artefact the gate merely reads) — and the control-needle cases (an
# UNTAGGED neighbour test file, an empty quarantine directory, a runner that
# does exclude) make it impossible for a gate that rejects everything to score
# here (§11.4.201(1)).
# "Today" is pinned via CM_TODAY so the deadline cases are deterministic.
# Disposable `mktemp -d` scratch tree; the real tree is never touched.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_flaky_test_quarantine_wired_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_flaky_test_quarantine_wired.sh · §1.1 · §11.4.248(A) · §11.4.201(1)
# Classification: universal (§11.4.17).
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_flaky_test_quarantine_wired.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT

TODAY="2026-06-15"
run() { # run <want_rc> <label> <root> [env assignments…]
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    # HELIX_TEST_MODE=1 is the documented test seam of the gate's verdict-affecting overrides
    # (scripts/lib/gate_env_override.sh): without it the gate ignores CM_TODAY and every other override.
    out=$(env HELIX_TEST_MODE=1 CM_TODAY="$TODAY" "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

mk_test() { # mk_test <file> <deadline> <item> [extension]
    mkdir -p "$(dirname "$1")"
    { printf '#!/usr/bin/env bash\n'
      printf '# stabilisation-deadline: %s\n' "$2"
      printf '# quarantine-item: %s\n' "$3"
      [ -n "${4:-}" ] && printf '# stabilisation-extension: %s\n' "$4"
      printf 'echo flaky-test-body\n'; } > "$1"
}

# 0. SKIP, never a PASS: no quarantine dir and no declared runner.
t0="$scratch/t0"; mkdir -p "$t0/tests"
run 3 "SKIP — no quarantine directory and no declared runner" "$t0"

# 1. golden-good: one quarantined test with a future deadline and a tracked item.
t1="$scratch/t1"; mk_test "$t1/tests/quarantine/test_flaky.sh" 2026-12-31 ATM-101
run 0 "golden-good — quarantined test with a live, tracked deadline" "$t1"

# 2. CONTROL NEEDLE: a neighbour test file OUTSIDE the quarantine must not fire,
#    and an untracked extra file in tests/ is irrelevant to the discipline.
printf '#!/usr/bin/env bash\necho stable\n' > "$t1/tests/test_stable.sh"
run 0 "control needle — a stable neighbour test does not trigger rejection" "$t1"

# 3. MUTATION — condition: the deadline is absent (a permanent exemption).
t3="$scratch/t3"; mk_test "$t3/tests/quarantine/test_flaky.sh" 2026-12-31 ATM-101
sed -i '/stabilisation-deadline/d' "$t3/tests/quarantine/test_flaky.sh"
run 1 "mutation deadline — quarantined test carries no deadline" "$t3"

# 4. MUTATION — condition: the tracked item is absent (untraceable debt).
t4="$scratch/t4"; mk_test "$t4/tests/quarantine/test_flaky.sh" 2026-12-31 ATM-101
sed -i '/quarantine-item/d' "$t4/tests/quarantine/test_flaky.sh"
run 1 "mutation item — quarantined test names no tracked item" "$t4"

# 5. MUTATION — condition: the deadline has ELAPSED with no extension record.
t5="$scratch/t5"; mk_test "$t5/tests/quarantine/test_flaky.sh" 2026-01-01 ATM-101
run 1 "mutation elapsed — deadline past with no extension record" "$t5"

# 6. MUTATION — condition: the extension itself has elapsed.
mk_test "$t5/tests/quarantine/test_flaky.sh" 2026-01-01 ATM-101 2026-02-01
run 1 "mutation extension-elapsed — the recorded extension is itself past" "$t5"

# 7. golden-good: an elapsed deadline WITH a live extension is lawful.
mk_test "$t5/tests/quarantine/test_flaky.sh" 2026-01-01 ATM-101 2026-12-31
run 0 "golden-good — elapsed deadline with a live extension record" "$t5"

# 8. MUTATION — condition: the blocking runner does NOT refuse the quarantine, so
#    a quarantined flake still blocks and "green means green" is false.
t8="$scratch/t8"; mkdir -p "$t8/tests/quarantine" "$t8/scripts"
printf '#!/usr/bin/env bash\nfor f in tests/*.sh; do bash "$f"; done\n' > "$t8/scripts/run_suite.sh"
run 1 "mutation runner — suite runner never mentions the quarantine directory" "$t8" CM_BLOCKING_SUITE_RUNNERS=scripts/run_suite.sh

# 9. golden-good: the runner names the quarantine dir beside an exclusion idiom.
printf '#!/usr/bin/env bash\nfind tests -type f ! -path "tests/quarantine/*" -name "*.sh"\n' > "$t8/scripts/run_suite.sh"
run 0 "golden-good — runner declares the exclusion while no test is quarantined yet (§11.4.50 ideal empty quarantine)" "$t8" CM_BLOCKING_SUITE_RUNNERS=scripts/run_suite.sh
run 0 "golden-good — runner excludes it and the quarantine is populated" "$t8" \
    CM_BLOCKING_SUITE_RUNNERS=scripts/run_suite.sh CM_QUARANTINE_DIR=tests/quarantine
mk_test "$t8/tests/quarantine/test_flaky.sh" 2026-12-31 ATM-101
run 0 "golden-good — populated quarantine + excluding runner" "$t8" CM_BLOCKING_SUITE_RUNNERS=scripts/run_suite.sh

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
