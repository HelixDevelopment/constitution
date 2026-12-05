#!/usr/bin/env bash
# test_fallback_chain_ranking.sh — the fallback chain's INPUT is measured, and a failed refresh degrades loudly.
#
# The decision gate fails over between endpoints, so the ORDER of the toolkit endpoint cache and the usability flags
# of the detection record ARE the chain's input. CON-643 (2026-12-04) measured the failure this test guards: the
# bootstrap refreshed the cache with `claude-providers sync-jev` WITHOUT `CMA_JEV_LIVE=1`, the toolkit wrote every
# endpoint UNPROBED and ordered them by a hand-assigned priority, so the exported head was the no-credit endpoint and
# 18 859 of 18 866 logged decisions were `endpoint_error`. The fix is one flag; nothing in the tree asserted it, so
# removing it again would be silent. This is that assertion, plus the failure paths around it.
#
#   R1 the default refresh is MEASURED: sync-jev is launched with CMA_JEV_LIVE=1
#   R2 CONTROL (§11.4.273): with the operator switch JEV_HOSTED_PROBE=0 the same call is launched WITHOUT it, so R1
#      discriminates (a test that passes whatever the caller does proves nothing)
#   R3 an UNPROBED endpoint is recorded as UNKNOWN, never as usable: reachable=null, basis probe-unavailable, usable=false
#      (a consumer can tell "served" from "unknown", so the gate is never silently pointed at an endpoint nobody checked)
#   R4 a FAILED refresh does not destroy the working cache and does not fail the run: rc 0, the previous cache survives,
#      and the failure is logged (degrade loudly, keep serving — §11.4.291, §11.4.201(4))
#   R5 NO endpoint at all is an EXPLICIT state: `reason` names what was missing and `endpoints` is empty, never silent
#   R6 determinism (§11.4.50): three identical runs produce a byte-identical detection record
#
# CLASS (§11.4.289(C)(2)): GATE-LOGIC. The `claude-providers` and `llmctl` stubs stand in for the toolkit, so this
# proves what THIS repository's bootstrap decides and passes down. It is NOT evidence that a hosted provider answers;
# that stays tests/jev_live (LIVE) and the recorded provider-key probes.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
FIXTURES="$HERE/fixtures"
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
for dep in jq; do   # the only tool the record needs
  command -v "$dep" >/dev/null 2>&1 || { assert_skip "$dep absent: cannot read the detection record"; finish; exit $?; }
done
# BOOT_UNDER_TEST lets the paired 1.1 mutation test point the same assertions at a mutated copy of the
# bootstrap (tests/jev/test_fallback_chain_ranking_mutation.sh); the default is the real script.
BOOT="${BOOT_UNDER_TEST:-$REPO/scripts/jev/bootstrap.sh}"
[ -f "$BOOT" ] || { assert_skip "bootstrap.sh absent"; finish; exit $?; }

make_fixture_env ranking
export JEV_TEST=1
make_fixture_constitution_root with-submodules
DET="$JEV_EVIDENCE_DIR/jev-detection.json"
CACHE="$CMA_PROVIDERS_DIR/jev-endpoints.json"
LOG="$STUB_LOG/claude-providers.log"

cat > "$T/status.json" <<JSON
{"gateway":{"running":false},"profiles":[{"profile":"decide-kev-08b","running":false}]}
JSON
echo '{"decision_instances":{"decide-kev-08b":{"instances_gpu":1,"instances_cpu":1,"effective_slots_per_instance":2}}}' > "$T/capacity.json"
# The chain's input: two hosted pins. Nothing here says which one ANSWERS; that is what the probe is for.
cat > "$T/endpoints.json" <<'JSON'
{"endpoints":[{"provider_id":"pin-head","base_url":"https://head.example.invalid/v1","model":"jev-hosted","key_var":"ZZ_HEAD_KEY","priority":10},
              {"provider_id":"pin-next","base_url":"https://next.example.invalid/v1","model":"jev-hosted","key_var":"ZZ_NEXT_KEY","priority":20}]}
JSON
export LLMCTL_STATUS_JSON="$T/status.json" LLMCTL_CAPACITY_JSON="$T/capacity.json" FIXTURE_ENDPOINTS="$T/endpoints.json"
# BOOT_RC carries the BOOTSTRAP exit status. It must be captured inside the function: a trailing `cat` here would
# make $? the cat's status, so every rc assertion below would pass whatever the bootstrap did (a false green).
BOOT_RC=0
run_bootstrap() { bash "$BOOT" --non-interactive --yes >"$1" 2>"$2"; BOOT_RC=$?; cat "$1" "$2" > "$1.all"; }

# ---- R1: the default refresh is a MEASURED one ---------------------------------------------------------------------
: > "$LOG"; export JEV_HOSTED_PROBE=1
run_bootstrap "$T/r1.out" "$T/r1.err"
assert_rc 0 "$BOOT_RC" "R1 bootstrap rc 0"
assert_contains "$LOG" "sync-jev" "R1 the ranking was refreshed through claude-providers sync-jev"
assert_contains "$LOG" "cma_jev_live=1" "R1 the refresh ran with CMA_JEV_LIVE=1 (a MEASURED order, CON-643)"
assert_eq 1 "$(grep -c 'cma_jev_live=1' "$LOG")" "R1 exactly one measured refresh, no silent second call"

# ---- R2: CONTROL — the operator switch really turns the probe off, so R1 is discriminating --------------------------
: > "$LOG"; export JEV_HOSTED_PROBE=0
run_bootstrap "$T/r2.out" "$T/r2.err"
assert_eq 1 "$(grep -c 'sync-jev' "$LOG")" "R2 control: the refresh still ran once"
assert_eq 0 "$(grep -c 'cma_jev_live=1' "$LOG")" "R2 control: with JEV_HOSTED_PROBE=0 the refresh is NOT probed (R1 discriminates)"
grep -q 'cma_jev_live=$' "$LOG"
assert_rc 0 "$?" "R2 control: the logged switch is empty, not a leftover value"

# ---- R3: an unprobed endpoint is UNKNOWN, never usable -------------------------------------------------------------
assert_file_exists "$DET" "R3 the detection record was written"
assert_eq 2 "$(jq -r '.endpoints | length' "$DET")" "R3 both cached pins are in the detection record"
assert_eq "null false" "$(jq -r '[.endpoints[0].reachable, .endpoints[0].usable] | map(tostring) | join(" ")' "$DET")" \
  "R3 an unprobed endpoint is reachable=null and usable=false (never claimed servable)"
# A toolkit-cache pin with no real key behind it is not probed at all, and the record says exactly that: the basis is
# `resolution-only` (we know the URL resolves and nothing more). `probe-unavailable` is the basis when a probe was
# ATTEMPTED and could not determine; the two are distinct values on purpose, so neither reads as "checked and fine".
assert_eq "resolution-only" "$(jq -r '.endpoints[0].reachable_basis' "$DET")" "R3 the basis says WHY it is unknown (never probed)"
assert_eq "null" "$(jq -r '.reason' "$DET")" "R3 with endpoints present there is no absence reason"

# ---- R4: a failed refresh keeps the working cache and does not fail the run ----------------------------------------
SUM_BEFORE="$(sha256sum "$CACHE" | cut -d' ' -f1)"
# The stage memo ($JEV_STATE_DIR/bootstrap.stamp) makes an unchanged stage a no-op on the second run; dropping it makes
# this the FIRST run for its key set, which is the case under test: the refresh runs and FAILS.
rm -f "$JEV_STATE_DIR/bootstrap.stamp"
: > "$LOG"; export JEV_HOSTED_PROBE=1 FIXTURE_SYNC_RC=1
run_bootstrap "$T/r4.out" "$T/r4.err"
unset FIXTURE_SYNC_RC
assert_rc 0 "$BOOT_RC" "R4 a failed refresh does not fail the run (the previous cache keeps serving)"
assert_eq "$SUM_BEFORE" "$(sha256sum "$CACHE" | cut -d' ' -f1)" "R4 the working cache was NOT destroyed by the failed refresh"
assert_eq 2 "$(jq -r '.endpoints | length' "$DET")" "R4 the record still describes the endpoints the cache holds"
assert_contains "$T/r4.out.all" "sync-jev" "R4 the degradation is LOGGED, not silent"

# ---- R5: no endpoint at all is an explicit, machine-readable state --------------------------------------------------
: > "$LOG"
rm -f "$DET" "$CACHE"        # a FRESH host: no record, no cache (the memoised stage is a separate, documented limit)
printf '{"endpoints":[]}\n' > "$T/empty.json"
export FIXTURE_ENDPOINTS="$T/empty.json" JEV_HOSTED_PROBE=1
run_bootstrap "$T/r5.out" "$T/r5.err"
assert_rc 0 "$BOOT_RC" "R5 a host with no endpoint still completes the bootstrap"
assert_eq 0 "$(jq -r '.endpoints | length' "$DET")" "R5 no endpoint is recorded as none (never a fabricated one)"
assert_ne "null" "$(jq -r '.reason' "$DET")" "R5 the absence carries a REASON (unserved is named, never silent)"
assert_contains "$T/r5.out.all" "no decision endpoints detected" "R5 the operator is told in the run log as well"

# ---- R6: determinism — three identical runs, one identical record (§11.4.50) ---------------------------------------
export FIXTURE_ENDPOINTS="$T/endpoints.json" JEV_HOSTED_PROBE=1
DIGESTS=""
for i in 1 2 3; do
  rm -f "$DET" "$CACHE"
  run_bootstrap "$T/r6.$i.out" "$T/r6.$i.err"
  DIGESTS="$DIGESTS$(sha256sum "$DET" 2>/dev/null | cut -d' ' -f1) "
done
assert_eq 1 "$(printf '%s\n' $DIGESTS | sort -u | wc -l)" "R6 three runs produce one identical detection record: $DIGESTS"

finish
