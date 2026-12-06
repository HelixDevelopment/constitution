#!/usr/bin/env bash
# test_cache_endpoint_probe_honesty.sh — CON-507: an endpoint nobody probed in THIS run must never carry a probe
# timestamp, and a cache-sourced endpoint is labelled CACHED (not reachable) unless a probe answered.
#
# The live inventory of 2026-11-16 found the record claiming `reachable_basis=probe` with `probed_at` equal to
# `generated_at` for endpoints taken from the toolkit cache while the toolkit and llmctl were both unavailable: the
# record asserted a probe that never happened (§11.4.289(D) machine fields, §11.4.226(2) "class proven by machine
# fields, never by a label"). The reachable/basis half was fixed; the TIMESTAMP half still lied, because the builder
# stamped `probed_at` on every row. This test is that assertion.
#
#   P1 a toolkit-cache endpoint with no real key behind it is NOT probed: reachable=null, usable=false,
#      reachable_basis=resolution-only AND probed_at=null (no fabricated probe time)
#   P2 CONTROL (§11.4.273): the SAME endpoint WITH a real key, answered 2xx by the stub, keeps a real probed_at
#      (= the deterministic clock), basis=probe, reachable=true — so P1 discriminates a probe from its absence and
#      the fix is not "probed_at is always null"
#   P3 a hosted endpoint with the probe switch OFF (JEV_HOSTED_PROBE=0) records probed_at=null: no probe was attempted,
#      and "not attempted" must not read as "probed at generation time"
#   P4 NEGATIVE CONTROL: a reachable=true claim with no probe timestamp is STILL refused by the real gate, and the
#      unmodified honest record is accepted — the null is legal only where reachable is null
#
# CLASS (§11.4.289(C)(2)): GATE-LOGIC. The `claude-providers` and `curl` stubs stand in for the toolkit and the hosted
# providers, so this proves what THIS repository's bootstrap records. It is NOT evidence that a real provider answers;
# keys are DUMMY values assembled from fragments and never printed.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
export HELIX_TEST_MODE=1
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXTURES="$HERE/fixtures"
REPO="$(cd "$HERE/../.." && pwd)"
# shellcheck source=lib_assert.sh disable=SC1091
. "$HERE/lib_assert.sh"
for dep in jq curl; do
  command -v "$dep" >/dev/null 2>&1 || { assert_skip "$dep absent: cannot exercise the probe paths"; finish; exit $?; }
done
# BOOT_UNDER_TEST lets the paired 1.1 mutation test point the same assertions at a mutated copy of the bootstrap.
BOOT="${BOOT_UNDER_TEST:-$REPO/scripts/jev/bootstrap.sh}"
GATE="$REPO/scripts/gates/cm_jev_detection.sh"
[ -f "$BOOT" ] || { assert_skip "bootstrap.sh absent"; finish; exit $?; }
[ -f "$GATE" ] || { assert_skip "cm_jev_detection.sh absent"; finish; exit $?; }

mkkey() { printf '%s-%s-%s' "dummyk$1" "Q1w2E3r4" "T5y6U7i8O9p0"; }
KEY_A="$(mkkey a)"

export JEV_TEST=1   # deterministic clock seam (JEV_NOW_EPOCH), so a recorded timestamp is comparable; re-armed in setup()
EXPECTED_NOW=""   # set by setup(): make_fixture_env defines the deterministic clock

setup() { # setup <name>
  make_fixture_env "$1"
  export JEV_TEST=1   # AFTER make_fixture_env: the harness scrubs JEV_TEST/JEV_NOW_EPOCH, so it must be re-armed here
  make_fixture_constitution_root with-submodules
  export PATH="$FIXTURES/bin-hosted:$PATH"   # curl that answers only the simulated pin hosts, never the network
  jq -n '{hosted:{typesafe:{key_var:"TYPESAFE_API_KEY",base_url:"https://api.typesafe.test",systemone_path:"/v1/systemone",models:["jev-latest"],enabled:true}}}' > "$T/pins.json"
  export CMA_JEV_PINS_FILE="$T/pins.json"
  printf '{"gateway":{"running":false},"profiles":[]}\n' > "$T/status.json"
  echo '{"decision_instances":{}}' > "$T/capacity.json"
  export LLMCTL_STATUS_JSON="$T/status.json" LLMCTL_CAPACITY_JSON="$T/capacity.json"
  KEYS="$HOME/api_keys.sh"
  DET="$JEV_EVIDENCE_DIR/jev-detection.json"
  EXPECTED_NOW="$JEV_NOW_EPOCH"
}
write_keys() { local f="$1"; shift; : > "$f"; local kv; for kv in "$@"; do printf 'export %s=%s\n' "${kv%%=*}" "'${kv#*=}'" >> "$f"; done; chmod 600 "$f"; }
cache_with() { # cache_with <base_url>  — the toolkit endpoint cache the stub writes
  jq -n --arg u "$1" '{endpoints:[{provider_id:"pin-typesafe",base_url:$u,model:"jev-latest",key_var:"TYPESAFE_API_KEY",priority:10}]}' > "$T/endpoints.json"
  export FIXTURE_ENDPOINTS="$T/endpoints.json"
}
run_boot() { # run_boot <name>  -> BOOT_RC, record in $DET
  bash "$BOOT" --non-interactive >"$T/$1.out" 2>"$T/$1.err"; BOOT_RC=$?
  cat "$T/$1.out" "$T/$1.err" > "$T/$1.all"
}
field() { jq -r --arg id "$2" '.endpoints[] | select(.id == $id) | '"$1" "$DET"; }
# rc_ok <msg> — the bootstrap's documented outcomes here are 0 (nothing to serve / wired) and 5 (detected but not
# serving). Anything else is a crash, and the probe honesty being asserted is meaningless if the run died.
rc_ok() { case "$BOOT_RC" in 0|5) ok "$1 (rc $BOOT_RC)" ;; *) fail "$1 (rc $BOOT_RC is a crash, expected 0 or 5)" ;; esac; }
gate_rc() { JEV_DETECTION_FILE="$DET" JEV_PROBE_CMD="$REPO/scripts/jev/jev-probe.sh" timeout 60 bash "$GATE" >"$T/gate.out" 2>&1; echo $?; }

# ---- P1: a cache endpoint with no key behind it is NOT probed, and says so -------------------------------------------
setup p1
cache_with "https://api.typesafe.test"
export JEV_HOSTED_PROBE=1          # probing is ON: the endpoint is still skipped because there is no real key
: > "$KEYS"; chmod 600 "$KEYS"
run_boot p1
assert_file_exists "$DET" "P1 detection record written"
rc_ok "P1 the run reached its documented verdict"
assert_eq "toolkit-cache" "$(field '.source' 'pin-typesafe')" "P1 the endpoint came from the toolkit cache"
assert_eq "null" "$(field '.reachable' 'pin-typesafe')" "P1 an unprobed cache endpoint is reachable=null (never true)"
assert_eq "false" "$(field '.usable' 'pin-typesafe')" "P1 an unprobed cache endpoint is usable=false"
assert_eq "resolution-only" "$(field '.reachable_basis' 'pin-typesafe')" "P1 the basis says cached-only"
assert_eq "null" "$(field '.probed_at' 'pin-typesafe')" "P1 CON-507: NO probe timestamp on an endpoint no probe answered (a fabricated probed_at is a §11.4.289(D) bluff)"
assert_eq "0" "$(gate_rc)" "P1 the real gate accepts an honest null probed_at (producer/gate contract intact)"

# ---- P2: CONTROL — with a real key the same endpoint IS probed and keeps a real timestamp ---------------------------
setup p2
cache_with "https://api.typesafe.test"
export JEV_HOSTED_PROBE=1 STUB_CODE=200 STUB_LOG="$T/log"
write_keys "$KEYS" "TYPESAFE_API_KEY=$KEY_A"
run_boot p2
assert_file_exists "$DET" "P2 detection record written"
rc_ok "P2 the run reached its documented verdict"
assert_eq "true" "$(field '.reachable' 'pin-typesafe')" "P2 a 2xx probe makes the endpoint reachable=true"
assert_eq "probe" "$(field '.reachable_basis' 'pin-typesafe')" "P2 the basis records a real probe"
assert_eq "$EXPECTED_NOW" "$(field '.probed_at' 'pin-typesafe')" "P2 CONTROL: a probed endpoint keeps its probe time (P1 discriminates)"
assert_eq "0" "$(gate_rc)" "P2 the real gate accepts the probed record"

# ---- P3: probe switch OFF -> no probe attempted -> no probe timestamp (no gate claim here) ---------------------------
# NOTE: the real gate deliberately REJECTS a record where a REAL key is present but reachability was never proven
# ("re-run detection with hosted probing enabled"), so P3 asserts the RECORD's honesty only; the gate's own policy on
# that state is not this item's to change.
setup p3
unset FIXTURE_ENDPOINTS           # no cache endpoint, so the hosted pin is not skipped as covered_by toolkit-cache
export JEV_HOSTED_PROBE=0
write_keys "$KEYS" "TYPESAFE_API_KEY=$KEY_A"
run_boot p3
assert_file_exists "$DET" "P3 detection record written"
rc_ok "P3 the run reached its documented verdict"
assert_eq "not-probed" "$(field '.auth_status_class' 'hosted-typesafe')" "P3 the class records that no probe was attempted"
assert_eq "null" "$(field '.reachable' 'hosted-typesafe')" "P3 reachable is UNKNOWN, never a claim"
assert_eq "null" "$(field '.probed_at' 'hosted-typesafe')" "P3 CON-507: 'not attempted' must not read as 'probed at generation time'"

# ---- P4: NEGATIVE CONTROL — the null timestamp is legal ONLY where reachable is null ---------------------------------
# A record that claims reachable=true while carrying no probe time is still refused by the real gate, so the fix cannot
# be read as "the gate stopped checking the pairing".
setup p4
cache_with "https://api.typesafe.test"
export JEV_HOSTED_PROBE=1
: > "$KEYS"; chmod 600 "$KEYS"
run_boot p4
jq '.endpoints |= map(if .id == "pin-typesafe" then . + {reachable:true, reachable_basis:"probe"} else . end)' "$DET" > "$T/claim.json"
cp "$DET" "$T/honest.json"
cp "$T/claim.json" "$DET"
assert_nonzero "$(gate_rc)" "P4 a reachable=true claim carrying NO probe timestamp is still refused by the gate"
cp "$T/honest.json" "$DET"
assert_eq "0" "$(gate_rc)" "P4 the unmodified honest record is accepted (the control needle for the assertion above)"

finish
