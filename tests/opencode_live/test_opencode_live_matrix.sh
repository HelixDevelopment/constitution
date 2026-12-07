#!/usr/bin/env bash
# Paired-mutation + control-needle test for scripts/testing/opencode_live_matrix.py (§1.1/§11.4.201/§11.4.273).
# Drives the REAL driver against the REAL opencode binary; no mocks. Zero model calls.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DRV="$ROOT/scripts/testing/opencode_live_matrix.py"
T="$(mktemp -d "${TMPDIR:-/tmp}/ocmt.XXXXXX")"; : "${T:?}"
trap 'case "$T" in */ocmt.*) rm -rf -- "${T:?}";; esac' EXIT
pass=0; fail=0
ok(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1 (got '$3' want '$2')"; fi; }
verd(){ python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['verdict'])" "$1" 2>/dev/null || echo NOFILE; }

[ -f "$DRV" ] || { echo "FAIL driver missing: $DRV"; exit 1; }
# --- self-test of oracles with golden good/bad (control needles)
rc=$(python3 -I "$DRV" --selftest >"$T/self" 2>&1; echo $?); ok selftest_rc 0 "$rc"
# --- baseline: real run, OC-01 + OC-07
OC_EVID_DIR="$T/base" OC_ONLY="OC-01,OC-07" python3 -I "$DRV" >"$T/base.out" 2>&1
ok base_oc01 PASS "$(verd "$T/base/OC-01.json")"
ok base_oc07 PASS "$(verd "$T/base/OC-07.json")"
ok skip_oc03 NOFILE "$(verd "$T/base/OC-03.json")"
# --- mutation 1: wrong expected version must FAIL (oracle is load-bearing)
OC_EVID_DIR="$T/m1" OC_ONLY="OC-01" OC_EXPECT_VERSION="0.0.0" python3 -I "$DRV" >/dev/null 2>&1
ok mut_wrong_version FAIL "$(verd "$T/m1/OC-01.json")"
# --- mutation 2: unusable binary must be BLIND, never PASS
OC_EVID_DIR="$T/m2" OC_ONLY="OC-01" OC_BIN="/nonexistent/opencode" python3 -I "$DRV" >/dev/null 2>&1
ok mut_missing_bin BLIND "$(verd "$T/m2/OC-01.json")"
# --- mutation 3: binary that prints the right text once but varies => determinism FAIL
cat >"$T/flaky" <<'F'
#!/usr/bin/env bash
f="$(dirname "$0")/cnt"; n=$(cat "$f" 2>/dev/null || echo 0); echo $((n+1))>"$f"
if [ "$n" -eq 0 ]; then echo "opencode v2.3.2"; else echo "opencode v2.3.2 build-$n"; fi
F
chmod +x "$T/flaky"
OC_EVID_DIR="$T/m3" OC_ONLY="OC-01" OC_BIN="$T/flaky" python3 -I "$DRV" >/dev/null 2>&1
ok mut_nondeterministic FAIL "$(verd "$T/m3/OC-01.json")"
# --- model-bearing tests are SKIP, never run
OC_EVID_DIR="$T/m4" OC_ONLY="OC-03,OC-04,OC-05,OC-06,OC-09" python3 -I "$DRV" >/dev/null 2>&1
for id in OC-03 OC-04 OC-05 OC-06 OC-09; do ok "skip_$id" SKIP "$(verd "$T/m4/$id.json")"; done
# --- evidence integrity: SHA256SUMS verifies, and tamper is detected
( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); ok sums_ok 0 $?
printf x >>"$T/base/OC-01.json"
( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); r=$?; [ $r -ne 0 ] && r=1; ok sums_tamper_detected 1 "$r"
echo "passed=$pass failed=$fail"; [ "$fail" -eq 0 ]
