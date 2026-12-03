#!/usr/bin/env bash
# test_jev_status_credits_live.sh — LIVE (§11.4.289): the REAL OpenRouter /api/v1/credits endpoint. SKIP with reason when no key.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REPO="$(cd "$HERE/../.." && pwd)"
_RK="${OPENROUTER_API_KEY:-}"; _RKF="${JEV_API_KEYS_FILE:-${CMA_KEYS_FILE:-${HOME:-}/api_keys.sh}}"   # captured BEFORE the hermetic scrub
export FIXTURES="$HERE/fixtures"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 || { assert_skip "jq/curl absent"; finish; exit $?; }
if [ -z "$_RK" ] && [ -f "$_RKF" ]; then _RK="$(bash -c 'set +e +u; . "$1" >/dev/null 2>&1 </dev/null; printf "%s" "${OPENROUTER_API_KEY:-}"' _ "$_RKF" 2>/dev/null)"; fi
[ -n "$_RK" ] || { assert_skip "SKIP credentials_absent: OPENROUTER_API_KEY not in env or keys file"; finish; exit $?; }
make_fixture_env live
export OPENROUTER_API_KEY="$_RK"; export JEV_NOW_EPOCH="$(date +%s)"   # real clock, real network, real endpoint (no JEV_OPENROUTER_BASE)
bash "$REPO/scripts/jev/jev-status.sh" --json --no-validate --live-credits > "$T/live.json" 2> "$T/live.err"; rc=$?
assert_rc 0 "$rc" "LIVE status --live-credits rc 0"
st="$(jq -r '.credits.openrouter.status' "$T/live.json")"
if [ "$st" = "UNKNOWN" ]; then assert_skip "SKIP network_unreachable: $(jq -r '.credits.openrouter.reason' "$T/live.json")"; finish; exit $?; fi
assert_eq ok "$st" "LIVE OpenRouter status ok"
assert_eq number "$(jq -r '.credits.openrouter.total_credits|type' "$T/live.json")" "LIVE total_credits parses as a number"
assert_eq number "$(jq -r '.credits.openrouter.total_usage|type' "$T/live.json")" "LIVE total_usage parses as a number"
assert_eq number "$(jq -r '.credits.openrouter.remaining|type' "$T/live.json")" "LIVE remaining computed"
printf '# live: total=%s usage=%s remaining=%s\n' "$(jq -r '.credits.openrouter.total_credits' "$T/live.json")" "$(jq -r '.credits.openrouter.total_usage' "$T/live.json")" "$(jq -r '.credits.openrouter.remaining' "$T/live.json")"
if grep -qF -- "$_RK" "$T/live.json" "$T/live.err" "$JEV_STATE_DIR"/* 2>/dev/null; then fail "LIVE key leaked"; else ok "LIVE key never printed or stored"; fi
finish
