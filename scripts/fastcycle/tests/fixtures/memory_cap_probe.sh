# memory_cap_probe.sh -- shared probe for tests that drive precheck_pack.sh (triage B10, 11.4.3 / 11.4.289(E)).
# precheck_pack.sh lints inside a hard cgroup memory cap (systemd-run --user --scope) and fails closed BLIND when that is
# unavailable, e.g. in a stripped unit environment with no user bus. Such a test cannot judge its all_pass leg there: that is an
# environment case, an honest SKIP (exit 77, reason=topology_unsupported), never a FAIL.
# Source it, then:  mc_probe            sets MC_OK=1 when the capability works, 0 otherwise
#                   mc_skip_leg NAME     records an honest skipped leg (counts into MC_SKIPS)
#                   mc_relax_all_pass NAME RESULT   RESULT is "<all_pass> <v1> <v2>...": when MC_OK=0 and all_pass is False, the
#                                                   all_pass token alone is relaxed (the per-check verdicts stay asserted) and the leg is recorded as skipped; result in MC_RESULT
#                   mc_finish_exit PASS_FAIL_COUNT   exit 77 when FAIL=0 and a leg was skipped, else exit by FAIL
MC_OK=1; MC_SKIPS=0; MC_RESULT=""
mc_probe() {
  if systemd-run --user --scope --quiet --collect -p MemoryMax=64M -p MemorySwapMax=0 -- true >/dev/null 2>&1; then MC_OK=1; else MC_OK=0; fi  # host-limit: test-fixture capability probe with a tiny cap, not a host limit
}
mc_skip_leg() { MC_SKIPS=$((MC_SKIPS + 1)); echo "SKIP: $1 -- no hard memory cap (systemd-run --user --scope) here, precheck_pack.sh is BLIND by design reason=topology_unsupported"; }
mc_relax_all_pass() { # NAME RESULT [OUT_JSON]: with OUT_JSON, relax only when the pack itself wrote its <memory-cap> BLIND row there
  MC_RESULT="$2"
  if [ "$MC_OK" -eq 0 ] && { [ -z "${3:-}" ] || grep -q '<memory-cap>' "$3" 2>/dev/null; }; then
    case "$2" in "False "*) MC_RESULT="True ${2#False }"; mc_skip_leg "$1 (all_pass leg)" ;; esac
  fi
}
mc_finish_exit() { # mc_finish_exit FAIL_COUNT
  if [ "$1" -gt 0 ]; then exit 1; fi
  if [ "$MC_SKIPS" -gt 0 ]; then echo "SKIP reason=topology_unsupported"; exit 77; fi
  exit 0
}
