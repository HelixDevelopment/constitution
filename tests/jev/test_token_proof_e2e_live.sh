#!/usr/bin/env bash
# test_token_proof_e2e_live.sh — E2E: the harness against the REAL decision endpoint and the REAL chat provider.
#
# This is the only suite that leaves the host. It is deliberately tiny (a bounded slice of the frozen workload) and it
# is honest about its own reach: when no key resolves or the endpoint does not answer, the case is SKIP-with-reason
# (§11.4.3), never a PASS and never a FAIL that pretends the harness is broken.
#
# It asserts, on a live run:
#   1. the harness reports MEASURED and exits 0, or UNMEASURED with a named reason (then SKIP);
#   2. both arms' rows carry the PROVIDER's own usage fields — the whole basis of the measurement;
#   3. decisions.jsonl records a real endpoint id and the real model id the provider reported (identity, not a label);
#   4. the measured numbers are printed so a human can read them without opening the evidence.
#
# Cost bound: --max-items 3 --budget-calls 8 (at most 6 provider calls; ~1k decision tokens + ~300 chat tokens).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"

# Scratch root. $TMPDIR may be a VOLATILE agent scratch directory (this environment sets it to ~/.cache/claude-tmp),
# where a sibling sweep can delete our fixture directory mid-run — measured 2026-12-04: one chaos run lost its mktemp
# dir between two cases and reported a false failure with "No such file or directory". A stable temp root is part of
# the fixture, not an accident of the environment.
TMPDIR="${TP_TMPDIR:-/tmp}"; export TMPDIR
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
SCRIPT="${TP_SCRIPT_UNDER_TEST:-$REPO/scripts/jev/jev-token-proof.sh}"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
command -v jq   >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }
command -v curl >/dev/null 2>&1 || { assert_skip "curl absent"; finish; exit 0; }

# ---------------------------------------------------------------- preconditions, checked by NAME only
# shellcheck source=/dev/null
. "$REPO/scripts/jev/lib_keys.sh"
chat_var=""
for v in DEEPSEEK_API_KEY OPENROUTER_API_KEY MISTRAL_API_KEY GROQ_API_KEY GEMINI_API_KEY; do
  case "$(key_state "$v" 2>/dev/null || echo absent)" in real*) chat_var="$v"; break ;; esac
done
[ -n "$chat_var" ] || { assert_skip "no chat-provider key resolves by name (BEFORE arm cannot run here)"; finish; exit 0; }
jev_var=""
for v in TYPESAFE_API_KEY OPENROUTER_API_KEY; do
  case "$(key_state "$v" 2>/dev/null || echo absent)" in real*) jev_var="$v"; break ;; esac
done
[ -n "$jev_var" ] || { assert_skip "no decision-endpoint key resolves by name (AFTER arm cannot run here)"; finish; exit 0; }

OUT="$TMP/live"
bash "$SCRIPT" --out "$OUT" --max-items 3 --budget-calls 8 --timeout 30 > "$TMP/live.txt" 2>&1
rc=$?
if [ "$rc" -eq 2 ]; then
  reason="$(jq -r '.unmeasured_reason // "unknown"' "$OUT/summary.json" 2>/dev/null)"
  assert_skip "live measurement UNMEASURED: ${reason:-no reason recorded} (endpoint unreachable or no key usable)"
  finish; exit 0
fi
assert_rc 0 "$rc" "the live measurement completes (rc 0 MEASURED)"

# ---------------------------------------------------------------- 1. measured, not narrated
assert_eq "MEASURED" "$(jq -r '.verdict' "$OUT/summary.json")" "live verdict is MEASURED"
assert_eq "1" "$(jq -r 'if (.comparison.items_both_answered // 0) > 0 then 1 else 0 end' "$OUT/summary.json")" \
  "at least one item was answered by BOTH real arms"

# ---------------------------------------------------------------- 2. provider usage fields, as received
assert_eq "1" "$(jq -sr 'if (.[0].provider_usage | type) == "object" then 1 else 0 end' "$OUT/before.jsonl")" \
  "the BEFORE row keeps the chat provider's raw usage object"
assert_eq "1" "$(jq -sr 'if (.[0].provider_usage.input_tokens | type) == "number" then 1 else 0 end' "$OUT/after.jsonl")" \
  "the AFTER row keeps the decision provider's raw input_tokens"
assert_eq "1" "$(jq -sr 'if ([.[] | .usage.total_tokens] | add) > 0 then 1 else 0 end' "$OUT/after.jsonl")" \
  "the AFTER arm's own token total is non-zero (the provider really accounted it)"
assert_eq "1" "$(jq -sr 'if ([.[] | .usage.total_tokens] | add) > 0 then 1 else 0 end' "$OUT/before.jsonl")" \
  "the BEFORE arm's own token total is non-zero (the provider really accounted it)"

# ---------------------------------------------------------------- 3. identity, not a label
assert_ne "" "$(jq -sr '.[0].endpoint // ""' "$OUT/decisions.jsonl")" "each decision records the endpoint that served it"
assert_ne "" "$(jq -sr '.[0].model // ""' "$OUT/decisions.jsonl")" "each decision records the model id the provider reported"
assert_eq "1" "$(jq -sr 'if (.[0].http_status // 0) >= 200 and (.[0].http_status // 0) < 300 then 1 else 0 end' "$OUT/decisions.jsonl")" \
  "the decision row carries the real HTTP status of the call"

# ---------------------------------------------------------------- 4. the numbers, readable
echo "# live measurement: BEFORE $(jq -r '.comparison.before_total_tokens' "$OUT/summary.json") tokens" \
     "/ AFTER $(jq -r '.comparison.after_total_tokens' "$OUT/summary.json") tokens" \
     "(reduction $(jq -r '.comparison.reduction_pct' "$OUT/summary.json")%," \
     "agreement $(jq -r '.comparison.agreement_rate' "$OUT/summary.json")," \
     "criterion_met $(jq -r '.comparison.criterion_met' "$OUT/summary.json"))"
echo "# arms: $(jq -r '.arms.before.models | join(",")' "$OUT/summary.json") vs $(jq -r '.arms.after.endpoint + ":" + (.arms.after.models | join(","))' "$OUT/summary.json")"

finish
