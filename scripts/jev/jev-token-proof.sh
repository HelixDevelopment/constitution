#!/usr/bin/env bash
# jev-token-proof.sh — the MEASURED BEFORE/AFTER decision-layer token proof (§11.4.283).
#
# Purpose
#   Execute ONE frozen workload of judgement-shaped items twice — BEFORE, where a traditional chat LLM answers each
#   item (the arm that spends the tokens the decision layer is supposed to save), and AFTER, where the Jev decision
#   model answers the SAME item — and account both arms on the PROVIDER's own reported `usage` fields. The result is a
#   measured reduction, an arm-vs-arm agreement rate, the items where the arms disagree, and machine-readable evidence
#   in the exact form gate CM-JEV-TOKEN-REDUCTION reads (before.jsonl + after.jsonl + their .config files +
#   decisions.jsonl).
#
#   The harness reports what it MEASURED, including a zero, a negative or an unmeasured result. It never computes a
#   number it did not receive from a provider, and never fabricates a PASS.
#
# Usage
#   jev-token-proof.sh [flags]
#     --workload <file>       frozen workload jsonl (default scripts/jev/workloads/jev-token-proof-v1.jsonl)
#     --out <dir>             evidence dir (default <evidence>/token-proof/<UTC timestamp>)
#     --max-items <n>         measure only the first n items (0 = all; default 0)
#     --repeats <n>           run the whole measurement n times and assert determinism (§11.4.50; default 1)
#     --budget-calls <n>      hard cap on provider calls for the WHOLE run (default 200); exceeding it refuses (rc 3)
#     --timeout <s>           per-call curl timeout (default 25)
#     --chat-context <file>   prepend a policy/context file to the chat arm prompt (sensitivity arm; default none)
#     --floor <x>             declared reduction floor, AFTER <= floor*BEFORE (default 1.0; §11.4.35 DATA)
#     --classes <list>        gated tool-call classes the workload must cover (default gate,routing,score)
#     --recompute <dir>       re-derive every number from a stored run's artifacts, with NO provider call (the unit-test
#                             path; inherits the measured run's arm identities, refuses a dir holding key material)
#     --dry-run               resolve endpoints, print the plan and the call bound, make NO network call
#     -h | --help             this text
#
# Inputs
#   The frozen workload file (committed; identical items every run). Its per-item fields:
#     id (stable), class (gate|routing|score), shape (choice|noul), state, instructions, criteria, expect.
#   Environment (names only — a credential VALUE is read by NAME inside a subshell and never printed, logged or
#   written): JEV_API_KEYS_FILE / CMA_KEYS_FILE / $HOME/api_keys.sh for the keys file; TYPESAFE_API_KEY /
#   OPENROUTER_API_KEY for the decision arm; JEV_PROOF_CHAT_CHAIN to override the chat arm chain (rows
#   `<KEY_VAR>|<https base url>|<model>`, one per candidate, tried in order).
#   JEV_DETECTION_FILE selects the detection record (default <evidence>/jev-detection.json); JEV_EVIDENCE_DIR
#   relocates the evidence root. Nothing else steers the measurement.
#
# Outputs
#   <out>/before.jsonl   one row per comparable item answered by the BEFORE arm: {item_id, arm, class, answer, model,
#                        endpoint, http_status, usage:{input_tokens,output_tokens,...}, provider_usage:<as received>}
#   <out>/after.jsonl    the same shape for the AFTER (decision-model) arm
#   <out>/before.config  <out>/after.config   KEY=VALUE run configs differing ONLY in JEV_GATE / JEV_MODE
#   <out>/decisions.jsonl  one row per AFTER decision: ts, question, class, answer, confidence, state_hash, mode,
#                        endpoint, model, item_id, usage — the shape gate CM-JEV-TOKEN-REDUCTION clause 4 reads
#   <out>/summary.json   schema jev.token-proof/1: rows, totals, reduction, agreement, per-class counts, determinism,
#                        the provider fields actually received, the verdict and the criterion evaluation
#   <out>/excluded.jsonl items one arm did not answer (never silently dropped)
#   stdout: the per-item table and the summary block
#
# Side-effects
#   Makes real, bounded provider calls (one call per item per arm per repeat; the bound is printed by --dry-run).
#   Writes only inside <out>. Reads the keys file and the detection record. No git, no repo mutation.
#
# Dependencies
#   bash 4+, jq, curl, awk, sha256sum. Sources scripts/jev/lib_decide.sh (evidence-dir + detection resolvers) and
#   scripts/jev/lib_keys.sh (key-by-name reader, provider-pin allowlist, URL parser).
#
# Exit codes
#   0 MEASURED — both arms produced provider-accounted rows and the summary was written (the reduction may be
#     negative; the criterion is REPORTED, the gate CM-JEV-TOKEN-REDUCTION is what judges it).
#   2 UNMEASURED — no honest number exists (endpoint down, no key, both arms did not answer enough items, a
#     determinism violation). Never a pass, and no fabricated total.
#   3 usage error or refused budget/config.
#
# Cross-references
#   Anchor §11.4.283 (decision-layer token-reduction proof), §11.4.141 (token accounting), §11.4.50 (determinism),
#   §11.4.279/.282/.285 (detection, utilisation, calibration), §11.4.6 (no guessing), §11.4.201 (guards),
#   §11.4.10 (credentials), §11.4.35 (consumer DATA). Guide: docs/scripts/jev-token-proof.md.
#   Gate: scripts/gates/cm_jev_token_reduction.sh. Tests: tests/jev/test_token_proof_*.sh.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

_here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_decide.sh
. "$_here/lib_decide.sh"
# shellcheck source=lib_keys.sh
. "$_here/lib_keys.sh"

usage() { sed -n '2,/^set -uo/p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; }

WORKLOAD="$_here/workloads/jev-token-proof-v1.jsonl"
OUT=""
MAX_ITEMS=0
REPEATS=1
BUDGET_CALLS=200
TIMEOUT="${JEV_PROOF_TIMEOUT:-25}"
CHAT_CONTEXT=""
RECOMPUTE=""
FLOOR="1.0"
CLASSES="gate,routing,score"
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --workload)      WORKLOAD="${2:?--workload needs a value}"; shift 2 ;;
    --out)           OUT="${2:?--out needs a value}"; shift 2 ;;
    --max-items)     MAX_ITEMS="${2:?--max-items needs a value}"; shift 2 ;;
    --repeats)       REPEATS="${2:?--repeats needs a value}"; shift 2 ;;
    --budget-calls)  BUDGET_CALLS="${2:?--budget-calls needs a value}"; shift 2 ;;
    --timeout)       TIMEOUT="${2:?--timeout needs a value}"; shift 2 ;;
    --chat-context)  CHAT_CONTEXT="${2:?--chat-context needs a value}"; shift 2 ;;
    --recompute)     RECOMPUTE="${2:?--recompute needs an evidence dir}"; shift 2 ;;
    --floor)         FLOOR="${2:?--floor needs a value}"; shift 2 ;;
    --classes)       CLASSES="${2:?--classes needs a value}"; shift 2 ;;
    --dry-run)       DRY_RUN=1; shift ;;
    -h|--help)       usage; exit 0 ;;
    *) echo "jev-token-proof: unknown argument: $1 (try --help)" >&2; exit 3 ;;
  esac
done

command -v jq   >/dev/null 2>&1 || { echo "jev-token-proof: jq is required (cannot determine)"     >&2; exit 3; }
command -v curl >/dev/null 2>&1 || { echo "jev-token-proof: curl is required (cannot determine)"   >&2; exit 3; }
command -v awk  >/dev/null 2>&1 || { echo "jev-token-proof: awk is required (cannot determine)"    >&2; exit 3; }
[ -f "$WORKLOAD" ] || { echo "jev-token-proof: workload not found: $WORKLOAD" >&2; exit 3; }
case "$MAX_ITEMS$REPEATS$BUDGET_CALLS$TIMEOUT" in *[!0-9]*) echo "jev-token-proof: numeric flag is not numeric" >&2; exit 3 ;; esac
case "$FLOOR" in *[!0-9.]*) echo "jev-token-proof: --floor must be numeric" >&2; exit 3 ;; esac

ts_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }
say()  { printf 'jev-token-proof: %s\n' "$*" >&2; }
# unmeasured UNMEASURED <reason> — the ONLY way out when no honest number exists.
unmeasured() {
  printf 'jev-token-proof: UNMEASURED — %s\n' "$1" >&2
  # An unmeasured run is EVIDENCE too: when an evidence dir is known (--out / --recompute / the resolved default), the
  # refusal is written down there with its reason, so an operator reading the evidence later cannot mistake silence for
  # a pass. No comparison block is ever written on this path.
  local d="${SUMMARY_DIR:-${OUT:-}}"
  if [ -n "$d" ]; then
    mkdir -p "$d" 2>/dev/null || true
    jq -n --arg r "$1" --arg ts "$(ts_utc)" --arg wl "$WORKLOAD" \
          --arg w "$(sha256sum "$WORKLOAD" 2>/dev/null | cut -d' ' -f1)" \
      '{schema:"jev.token-proof/1",generated_at:$ts,verdict:"UNMEASURED",unmeasured_reason:$r,
        workload:{path:$wl,sha256:$w}}' \
      > "$d/summary.json.tmp" 2>/dev/null \
      && mv -f "$d/summary.json.tmp" "$d/summary.json" 2>/dev/null
  fi
  exit 2
}

# ---------------------------------------------------------------- workload
# Normalised, validated workload (one compact json object per line) in $WNORM.
WNORM="$(mktemp)" || exit 3
trap 'rm -f "$WNORM"; [ -n "${BODY_TMP:-}" ] && rm -f "$BODY_TMP"; [ -n "${RESP_TMP:-}" ] && rm -f "$RESP_TMP"' EXIT

_wl_bad=0
while IFS= read -r line; do
  [ -n "${line//[[:space:]]/}" ] || continue
  ok_row="$(printf '%s' "$line" | jq -c '. as $r | select((.id|type)=="string" and (.class|type)=="string"
        and (.shape=="choice" or .shape=="noul") and (.state|type)=="string"
        and (.instructions|type)=="string" and (.criteria|type)=="object" and ((.criteria|length)>=2)
        and (.expect|type)=="string" and ([.criteria[]]|index($r.expect)) != null)' 2>/dev/null)"
  if [ -z "$ok_row" ]; then
    _wl_bad=$((_wl_bad+1))
    printf 'jev-token-proof: workload row rejected (missing/invalid field): %s\n' "$(printf '%s' "$line" | cut -c1-160)" >&2
  else printf '%s\n' "$ok_row" >> "$WNORM"; fi
done < "$WORKLOAD"
[ "$_wl_bad" -eq 0 ] || { echo "jev-token-proof: $_wl_bad malformed workload row(s); fix the frozen workload (rc 3)" >&2; exit 3; }
_total_items="$(wc -l < "$WNORM" | tr -d ' ')"
[ "$_total_items" -gt 0 ] || { echo "jev-token-proof: workload has no valid rows" >&2; exit 3; }
# stable-id uniqueness
dup="$(jq -r '.id' "$WNORM" | sort | uniq -d)"
[ -z "$dup" ] || { echo "jev-token-proof: duplicate workload id(s): $(printf '%s' "$dup" | tr '\n' ' ')" >&2; exit 3; }
# class coverage of the declared gated classes
IFS=',' read -ra _cls <<< "$CLASSES"
for c in "${_cls[@]}"; do
  n="$(jq -r --arg c "$c" 'select(.class==$c) | .id' "$WNORM" | wc -l | tr -d ' ')"
  [ "$n" -ge 1 ] || { echo "jev-token-proof: workload covers no item of gated class '$c' — clause 4 of the gate could not be satisfied" >&2; exit 3; }
done

if [ "$MAX_ITEMS" -gt 0 ] 2>/dev/null; then
  head -n "$MAX_ITEMS" "$WNORM" > "$WNORM.cut" && mv -f "$WNORM.cut" "$WNORM"
fi
n_items="$(wc -l < "$WNORM" | tr -d ' ')"
wl_sha="$(sha256sum "$WORKLOAD" | cut -d' ' -f1)"

# ---------------------------------------------------------------- chain DATA
# Chat arm chain: `<KEY_VAR>|<https base url>|<model>` per candidate, tried in order. Each row binds ONE key variable to
# ONE https origin, so a key can only ever be sent to the host it was declared for (§11.4.10).
CHAT_CHAIN_DEFAULT='DEEPSEEK_API_KEY|https://api.deepseek.com/v1/chat/completions|deepseek-chat
OPENROUTER_API_KEY|https://openrouter.ai/api/v1/chat/completions|deepseek/deepseek-chat-v3.1
GEMINI_API_KEY|https://generativelanguage.googleapis.com/v1beta/openai/chat/completions|gemini-2.0-flash'
CHAT_CHAIN="${JEV_PROOF_CHAT_CHAIN:-$CHAT_CHAIN_DEFAULT}"

# _proof_pin_ok <VAR> <url> — the chat arm's own pin check (same rules as jev_pin_ok, own declared allowlist).
_proof_pin_ok() {
  local v="$1" u="$2" cv cu cm
  is_var_name "$v" || return 1
  # TEST SEAM (documented): a hermetic stub on loopback is the only non-https target ever permitted, and only when the
  # operator sets JEV_PROOF_ALLOW_INSECURE_LOOPBACK=1. The host class is decided by the anchored parse, never a prefix.
  if [ "${JEV_PROOF_ALLOW_INSECURE_LOOPBACK:-}" = "1" ] && [ "$(jev_url_host_class "$u")" = "loopback" ]; then return 0; fi
  _jev_split_url "$u" || return 1
  local uo="$_U_ORIGIN"
  while IFS='|' read -r cv cu cm; do
    [ -n "$cv" ] || continue
    _jev_split_url "$cu" || continue
    [ "$_U_ORIGIN" = "$uo" ] || continue
    [ "$cv" = "$v" ] || continue
    return 0
  done <<< "$CHAT_CHAIN"
  return 1
}

# ---------------------------------------------------------------- endpoints
# Resolved arm identities. Declared here so --recompute (which skips the whole resolution block) still has them bound
# under `set -u`; empty means "not resolved in this mode", never a stale value.
AFTER_ID=""; AFTER_URL=""; AFTER_PATH=""; AFTER_MODEL=""; AFTER_KEYVAR=""
CHAT_VAR=""; CHAT_URL=""; CHAT_MODEL=""
# (skipped entirely in --recompute mode: no key is read, no endpoint is resolved, no call is made)
if [ -z "$RECOMPUTE" ]; then
# AFTER arm candidates from the detection record (hosted, reachable, keyed), else the builtin TypeSafe pin.
det_file="$(jev_detection_file)"
AFTER_ROWS=""
if [ -f "$det_file" ]; then
  AFTER_ROWS="$(jq -r '.endpoints[]? | select(.reachable == true)
      | select((.key_var // "") != "")
      | [.id, .url, (.probe_path // "/v1/systemone"), (.model // "jev-latest"), .key_var] | @tsv' "$det_file" 2>/dev/null)"
fi
if [ -z "$AFTER_ROWS" ]; then
  say "no keyed reachable endpoint in ${det_file:-<no detection record>}; using the builtin TypeSafe pin"
  AFTER_ROWS="$(printf 'jev-typesafe\thttps://api.typesafe.ai\t/v1/systemone\tjev-latest\tTYPESAFE_API_KEY\n')"
fi

# First AFTER candidate whose key variable resolves to a real key AND passes the pin check.
while IFS=$'\t' read -r eid eurl epath emodel ekv; do
  [ -n "${eid:-}" ] || continue
  st="$(key_state "$ekv" 2>/dev/null || echo absent)"
  case "$st" in real*) ;; *) continue ;; esac
  if [ "${JEV_PROOF_ALLOW_INSECURE_LOOPBACK:-}" = "1" ] && [ "$(jev_url_host_class "${eurl%/}${epath}")" = "loopback" ]; then :
  else jev_pin_ok "$ekv" "${eurl%/}${epath}" >/dev/null 2>&1 || continue; fi
  AFTER_ID="$eid"; AFTER_URL="$eurl"; AFTER_PATH="$epath"; AFTER_MODEL="$emodel"; AFTER_KEYVAR="$ekv"; break
done <<< "$AFTER_ROWS"

# First CHAT candidate whose key resolves and passes its own pin check. The key PRESENCE decides the candidate; whether
# it actually answers is discovered by the call (a candidate that errors falls through to the next one).
while IFS='|' read -r cv cu cm; do
  [ -n "${cv:-}" ] || continue
  st="$(key_state "$cv" 2>/dev/null || echo absent)"
  case "$st" in real*) ;; *) continue ;; esac
  _proof_pin_ok "$cv" "$cu" || continue
  CHAT_VAR="$cv"; CHAT_URL="$cu"; CHAT_MODEL="$cm"; break
done <<< "$CHAT_CHAIN"

# ---------------------------------------------------------------- plan / budget
calls_needed=$(( n_items * 2 * REPEATS ))
say "workload=$WORKLOAD (items=$n_items sha256=${wl_sha:0:16}…) repeats=$REPEATS"
say "BEFORE arm: chat model ${CHAT_MODEL:-<none>} via ${CHAT_URL:-<none>} key-by-name ${CHAT_VAR:-<none>}${CHAT_CONTEXT:+ (+context $CHAT_CONTEXT)}"
say "AFTER  arm: decision model ${AFTER_MODEL:-<none>} via ${AFTER_ID:-<none>} ${AFTER_URL:-<none>}${AFTER_PATH:-} key-by-name ${AFTER_KEYVAR:-<none>}"
say "provider calls this run: $calls_needed (bound: --budget-calls $BUDGET_CALLS, per-call timeout ${TIMEOUT}s)"

if [ "$DRY_RUN" = "1" ]; then
  say "DRY RUN — no network call made"
  [ "$calls_needed" -le "$BUDGET_CALLS" ] || { say "REFUSED: $calls_needed calls exceed the budget $BUDGET_CALLS"; exit 3; }
  exit 0
fi
[ -n "$CHAT_VAR" ] || unmeasured "no chat-arm key resolved (BEFORE arm impossible: nothing to compare against)"
[ -n "$AFTER_KEYVAR" ] || unmeasured "no decision-model endpoint with a resolvable key (AFTER arm impossible)"
if [ -n "$CHAT_CONTEXT" ] && [ ! -f "$CHAT_CONTEXT" ]; then
  echo "jev-token-proof: --chat-context file not found: $CHAT_CONTEXT" >&2; exit 3
fi
[ "$calls_needed" -le "$BUDGET_CALLS" ] || { echo "jev-token-proof: REFUSED — $calls_needed provider calls exceed --budget-calls $BUDGET_CALLS (raise it deliberately or reduce --max-items)" >&2; exit 3; }
fi

# ---------------------------------------------------------------- evidence dir
[ -n "$RECOMPUTE" ] && OUT="$RECOMPUTE"
if [ -z "$OUT" ]; then
  OUT="$(jev_evidence_dir)/token-proof/$(date -u +%Y%m%dT%H%M%SZ)"
fi
mkdir -p "$OUT" || { echo "jev-token-proof: cannot create $OUT" >&2; exit 3; }
OUT="$(cd "$OUT" && pwd)"
SUMMARY_DIR="$OUT"   # unmeasured() and the summary writer both land here

BODY_TMP="$(mktemp)"; RESP_TMP="$(mktemp)" || exit 3

# ---------------------------------------------------------------- one decision-model call
# after_call <state> <instructions> <qtype> <qname> <criteria-json>
# Sets: _P_ANS _P_CONF _P_IN _P_OUT _P_MODEL _P_STATUS _P_RAW _P_ERR  (rc 0 answered, 1 not answered, 2 unreachable)
after_call() {
  local state="$1" inst="$2" qtype="$3" qname="$4" criteria="$5" body code k ek
  _P_ANS=""; _P_CONF=""; _P_IN=""; _P_OUT=""; _P_MODEL=""; _P_STATUS=""; _P_RAW=""; _P_ERR=""
  body="$(jq -cn --arg m "$AFTER_MODEL" --arg s "$state" --arg i "$inst" --arg q "$qname" --arg t "$qtype" \
              --argjson c "$criteria" \
              '{model:$m, state:$s, questions:{($q):{type:$t, instructions:$i, criteria:$c}}}')" || { _P_ERR="request-build"; return 2; }
  k="$(KEYS_FILE="$(jev_keys_file)" _jev_key_value "$AFTER_KEYVAR")" || { _P_ERR="key-unreadable"; return 2; }
  [ -n "$k" ] || { _P_ERR="key-absent"; return 2; }
  case "$k" in *[[:cntrl:]]*) _P_ERR="key-control-chars"; return 2 ;; esac
  ek="${k//\\/\\\\}"; ek="${ek//\"/\\\"}"
  local url="${AFTER_URL%/}${AFTER_PATH}" ca="${JEV_CA_FILE:-}" args
  local protos="=https"
  { [ "${JEV_PROOF_ALLOW_INSECURE_LOOPBACK:-}" = "1" ] && [ "$(jev_url_host_class "$url")" = "loopback" ]; } && protos="=http,https"
  args=(-q -K - -sS --globoff -o "$RESP_TMP" -w '%{http_code}' --proto "$protos" --proto-redir "$protos"
        --max-time "$TIMEOUT" -H 'Content-Type: application/json' -d "$body")
  [ -n "$ca" ] && [ -f "$ca" ] && args+=(--cacert "$ca")
  code="$(printf 'header = "Authorization: Bearer %s"\n' "$ek" | curl "${args[@]}" "$url" 2>/dev/null)" || code="000"
  _P_STATUS="${code:-000}"
  case "$_P_STATUS" in
    2??) ;;
    *) _P_ERR="http-${_P_STATUS}"; return 2 ;;
  esac
  _P_RAW="$(jq -c '.usage // empty' "$RESP_TMP" 2>/dev/null)"
  _P_IN="$(jq -r '(.usage.input_tokens // .usage.prompt_tokens // empty)' "$RESP_TMP" 2>/dev/null)"
  _P_OUT="$(jq -r '(.usage.output_tokens // .usage.completion_tokens // empty)' "$RESP_TMP" 2>/dev/null)"
  _P_MODEL="$(jq -r '.model // empty' "$RESP_TMP" 2>/dev/null)"
  case "$_P_IN$_P_OUT" in *[!0-9]*|"") _P_ERR="no-usage-fields"; return 2 ;; esac
  local ans
  ans="$(jq -r --arg q "$qname" --arg t "$qtype" '
      (.answers[$q] // {}) as $a
      | if $t == "choice" then ($a.choice // empty)
        else (if ($a.noul | type) == "number" then (if $a.noul >= 0.5 then "true" else "false" end) else empty end)
        end' "$RESP_TMP" 2>/dev/null)"
  _P_CONF="$(jq -r --arg q "$qname" '(.answers[$q].confidence // (if (.answers[$q].noul|type)=="number" then ((.answers[$q].noul - 0.5) | if . < 0 then -. else . end) * 2 else empty end)) // empty' "$RESP_TMP" 2>/dev/null)"
  # noul answers are the criteria' "true"/"false" keys: translate to the label the workload declares.
  if [ "$qtype" = "noul" ]; then
    case "$ans" in
      true)  ans="$(jq -r '.true // empty' <<< "$criteria")" ;;
      false) ans="$(jq -r '.false // empty' <<< "$criteria")" ;;
    esac
  fi
  [ -n "$ans" ] || { _P_ERR="answer-unparseable"; return 1; }
  _P_ANS="$ans"; return 0
}

# ---------------------------------------------------------------- one chat call
# chat_call <state> <instructions> <labels-csv>
# Sets the same _P_* globals. Walks the declared chain in order; the first candidate to answer wins and is recorded.
chat_call() {
  local state="$1" inst="$2" labels="$3" sys user cv cu cm k ek body code
  _P_ANS=""; _P_CONF=""; _P_IN=""; _P_OUT=""; _P_MODEL=""; _P_STATUS=""; _P_RAW=""; _P_ERR=""
  sys="You are a precise decision helper. Decide exactly one thing about the situation you are given.
Allowed answers: ${labels}.
Reply with exactly one of those answers and nothing else — no explanation, no punctuation, no alternatives."
  if [ -n "$CHAT_CONTEXT" ] && [ -f "$CHAT_CONTEXT" ]; then
    sys="$(cat "$CHAT_CONTEXT")
Allowed answers: ${labels}.
Reply with exactly one of those answers and nothing else."
  fi
  user="${inst}

Situation:
${state}"
  while IFS='|' read -r cv cu cm; do
    [ -n "${cv:-}" ] || continue
    _proof_pin_ok "$cv" "$cu" || continue
    k="$(KEYS_FILE="$(jev_keys_file)" _jev_key_value "$cv")" || continue
    [ -n "$k" ] || continue
    case "$k" in *[[:cntrl:]]*) continue ;; esac
    ek="${k//\\/\\\\}"; ek="${ek//\"/\\\"}"
    body="$(jq -cn --arg m "$cm" --arg s "$sys" --arg u "$user" \
      '{model:$m, max_tokens:8, temperature:0, messages:[{role:"system",content:$s},{role:"user",content:$u}]}')" || continue
    local cprotos="=https"
    { [ "${JEV_PROOF_ALLOW_INSECURE_LOOPBACK:-}" = "1" ] && [ "$(jev_url_host_class "$cu")" = "loopback" ]; } && cprotos="=http,https"
    code="$(printf 'header = "Authorization: Bearer %s"\n' "$ek" | \
      curl -q -K - -sS --globoff -o "$RESP_TMP" -w '%{http_code}' --proto "$cprotos" --proto-redir "$cprotos" \
      --max-time "$TIMEOUT" -H 'Content-Type: application/json' -d "$body" "$cu" 2>/dev/null)" || code="000"
    case "${code:-000}" in 2??) ;; *) continue ;; esac
    _P_IN="$(jq -r '(.usage.prompt_tokens // .usage.input_tokens // empty)' "$RESP_TMP" 2>/dev/null)"
    _P_OUT="$(jq -r '(.usage.completion_tokens // .usage.output_tokens // empty)' "$RESP_TMP" 2>/dev/null)"
    case "$_P_IN$_P_OUT" in *[!0-9]*|"") continue ;; esac
    _P_RAW="$(jq -c '.usage // empty' "$RESP_TMP" 2>/dev/null)"
    _P_MODEL="$(jq -r '.model // empty' "$RESP_TMP" 2>/dev/null)"; [ -n "$_P_MODEL" ] || _P_MODEL="$cm"
    _P_STATUS="$code"; _P_URL="$cu"; _P_KEYVAR="$cv"
    local reply norm
    reply="$(jq -r '.choices[0].message.content // empty' "$RESP_TMP" 2>/dev/null)"
    norm="$(printf '%s' "$reply" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z \n')"
    _P_ANS=""; local l hits=0 hit=""
    IFS=',' read -ra _lab <<< "$labels"
    for l in "${_lab[@]}"; do
      l="$(printf '%s' "$l" | tr '[:upper:]' '[:lower:]')"
      case " $norm " in *" $l "*) hits=$((hits+1)); hit="$l" ;; esac
    done
    [ "$hits" -eq 1 ] || { _P_ERR="reply-not-single-label"; return 1; }
    _P_ANS="$hit"; return 0
  done <<< "$CHAT_CHAIN"
  _P_ERR="${_P_ERR:-no-chat-candidate-answered}"; return 2
}

# ---------------------------------------------------------------- measurement
# One run = one pass over the frozen workload: BEFORE arm first (its result captured immediately), then the AFTER
# arm for the same item — exactly one provider call per arm per item, never a re-measure.
run_once_fixed() { # run_once_fixed <run-index> <before-file> <after-file> <decisions-file> <excluded-file>
  local _ridx="$1" bf="$2" af="$3" df="$4" ef="$5" id cls shape state inst expect criteria labels
  local b_rc a_rc b_ans b_in b_out b_model b_raw b_status b_err b_url b_kv
  : > "$bf"; : > "$af"; : > "$df"; : > "$ef"
  while IFS= read -r row; do
    id="$(jq -r '.id' <<< "$row")";       cls="$(jq -r '.class' <<< "$row")"
    shape="$(jq -r '.shape' <<< "$row")"; state="$(jq -r '.state' <<< "$row")"
    inst="$(jq -r '.instructions' <<< "$row")"; expect="$(jq -r '.expect' <<< "$row")"
    criteria="$(jq -c '.criteria' <<< "$row")"
    labels="$(jq -r '[.criteria[]] | join(",")' <<< "$row")"

    # BEFORE arm — the traditional chat LLM decides (capture its globals immediately).
    chat_call "$state" "$inst" "$labels"; b_rc=$?
    b_ans="$_P_ANS"; b_in="$_P_IN"; b_out="$_P_OUT"; b_model="$_P_MODEL"; b_raw="$_P_RAW"
    b_status="$_P_STATUS"; b_err="$_P_ERR"; b_url="${_P_URL:-}"; b_kv="${_P_KEYVAR:-}"

    # AFTER arm — the decision model decides the same item.
    after_call "$state" "$inst" "$shape" "$cls" "$criteria"; a_rc=$?
    local a_ans="$_P_ANS" a_in="$_P_IN" a_out="$_P_OUT" a_model="$_P_MODEL" a_raw="$_P_RAW"
    local a_status="$_P_STATUS" a_err="$_P_ERR" a_conf="$_P_CONF"

    if [ "$b_rc" -eq 0 ] && [ "$a_rc" -eq 0 ]; then
      jq -cn --arg id "$id" --arg cls "$cls" --arg ans "$b_ans" --arg model "$b_model" --arg url "$b_url" \
             --arg kv "$b_kv" --arg st "$b_status" --argjson in "${b_in:-0}" --argjson out "${b_out:-0}" \
             --argjson raw "${b_raw:-null}" --arg expect "$expect" \
        '{item_id:$id, arm:"before", class:$cls, answer:$ans, expect:$expect, model:$model,
          endpoint:$url, key_var:$kv, http_status:($st|tonumber? // null),
          usage:{input_tokens:$in, output_tokens:$out, total_tokens:($in+$out)}, provider_usage:$raw}' >> "$bf"
      jq -cn --arg id "$id" --arg cls "$cls" --arg ans "$a_ans" --arg model "$a_model" --arg ep "$AFTER_ID" \
             --arg st "$a_status" --argjson in "${a_in:-0}" --argjson out "${a_out:-0}" --argjson raw "${a_raw:-null}" \
             --arg expect "$expect" \
        '{item_id:$id, arm:"after", class:$cls, answer:$ans, expect:$expect, model:$model,
          endpoint:$ep, http_status:($st|tonumber? // null),
          usage:{input_tokens:$in, output_tokens:$out, total_tokens:($in+$out)}, provider_usage:$raw}' >> "$af"
      local st_hash; st_hash="$(printf '%s' "$state" | sha256sum | cut -c1-16)"
      jq -cn --arg q "$cls" --arg cls "$cls" --arg ans "$a_ans" --arg m "$a_model" --arg ep "$AFTER_ID" \
             --arg sh "$st_hash" --argjson conf "${a_conf:-null}" --argjson in "${a_in:-0}" --argjson out "${a_out:-0}" \
             --argjson ts "$(date -u +%s)" --arg id "$id" --arg st "${a_status:-}" \
        '{ts:$ts, question:$q, class:$cls, answer:$ans, confidence:$conf, state_hash:$sh, mode:"enforce",
          endpoint:$ep, model:$m, item_id:$id, http_status:($st|tonumber? // null),
          usage:{input_tokens:$in, output_tokens:$out}}' >> "$df"
    else
      jq -cn --arg id "$id" --arg cls "$cls" \
             --arg brc "$b_rc" --arg berr "${b_err:-}" --arg bst "${b_status:-}" \
             --arg arc "$a_rc" --arg aerr "${a_err:-}" --arg ast "${a_status:-}" \
        '{item_id:$id, class:$cls,
          before:{rc:($brc|tonumber), error:(if $berr=="" then null else $berr end), http_status:($bst|tonumber? // null)},
          after:{rc:($arc|tonumber), error:(if $aerr=="" then null else $aerr end), http_status:($ast|tonumber? // null)}}' >> "$ef"
    fi
  done < "$WNORM"
}

# ---------------------------------------------------------------- run
RUN_DIRS=""
if [ -n "$RECOMPUTE" ]; then
  # Recompute: re-derive every number from the stored artifacts, WITHOUT a provider call. This is the path the unit
  # tests exercise (the arithmetic is one implementation, never a second copy).
  d="$OUT/recompute-run"; mkdir -p "$d" || exit 3
  [ -f "$OUT/before.jsonl" ] || unmeasured "recompute: $OUT/before.jsonl missing"
  [ -f "$OUT/after.jsonl" ]  || unmeasured "recompute: $OUT/after.jsonl missing"
  cp -f "$OUT/before.jsonl" "$d/before.raw.jsonl" || unmeasured "recompute: cannot read $OUT/before.jsonl"
  cp -f "$OUT/after.jsonl"  "$d/after.raw.jsonl"  || unmeasured "recompute: cannot read $OUT/after.jsonl"
  : > "$d/excluded.jsonl"
  if [ -f "$OUT/decisions.jsonl" ]; then cp -f "$OUT/decisions.jsonl" "$d/decisions.raw.jsonl"; else : > "$d/decisions.raw.jsonl"; fi
  RUN_DIRS="$d"
  n_items="$(cat "$d/before.raw.jsonl" "$d/after.raw.jsonl" | jq -r '.item_id' | sort -u | wc -l | tr -d ' ')"
  # Provenance is NOT re-derived here: a recompute inherits the arm identities the measured run recorded.
  if [ -f "$OUT/summary.json" ]; then
    AFTER_ID="$(jq -r '.arms.after.endpoint // ""' "$OUT/summary.json" 2>/dev/null)"
    CHAT_VAR="$(jq -r '.arms.before.key_var // ""' "$OUT/summary.json" 2>/dev/null)"
    AFTER_KEYVAR="$(jq -r '.arms.after.key_var // ""' "$OUT/summary.json" 2>/dev/null)"
  fi
  say "recompute: $(wc -l < "$d/before.raw.jsonl") before-row(s) / $(wc -l < "$d/after.raw.jsonl") after-row(s) from $OUT (no provider call)"
else
  _run=1
  while [ "$_run" -le "$REPEATS" ]; do
    d="$OUT/run$_run"; mkdir -p "$d" || exit 3
    run_once_fixed "$_run" "$d/before.raw.jsonl" "$d/after.raw.jsonl" "$d/decisions.raw.jsonl" "$d/excluded.jsonl"
    RUN_DIRS="$RUN_DIRS $d"
    say "run $_run/$REPEATS complete: $(wc -l < "$d/before.raw.jsonl") before-row(s), $(wc -l < "$d/after.raw.jsonl") after-row(s), $(wc -l < "$d/excluded.jsonl") excluded"
    _run=$((_run+1))
  done
fi

FIRST="$(printf '%s\n' $RUN_DIRS | head -1)"   # the first run dir (run1, or recompute-run)

# Both-arms intersection = the comparable set. Anything excluded is listed, never silently dropped.
jq -r '.item_id' "$FIRST/before.raw.jsonl" 2>/dev/null | sort -u > "$OUT/.ids.before"
jq -r '.item_id' "$FIRST/after.raw.jsonl"  2>/dev/null | sort -u > "$OUT/.ids.after"
comm -12 "$OUT/.ids.before" "$OUT/.ids.after" > "$OUT/.ids.common"
n_common="$(wc -l < "$OUT/.ids.common" | tr -d ' ')"
rm -f "$OUT/.ids.before" "$OUT/.ids.after"

[ "$n_common" -ge 1 ] || unmeasured "no item was answered by BOTH arms (before=$(wc -l < "$FIRST/before.raw.jsonl" | tr -d ' ') after=$(wc -l < "$FIRST/after.raw.jsonl" | tr -d ' ') excluded=$(wc -l < "$FIRST/excluded.jsonl" | tr -d ' ')); there is nothing to compare"
# An arm that answered under half of what the other did is a broken arm, not a measurement.
n_b="$(wc -l < "$FIRST/before.raw.jsonl" | tr -d ' ')"
n_a="$(wc -l < "$FIRST/after.raw.jsonl" | tr -d ' ')"
[ "$n_b" -ge "$n_common" ] && [ "$n_a" -ge "$n_common" ] || unmeasured "arm row counts are inconsistent"

# Gate-shaped artifacts: the INTERSECTION only.
jq -c --slurpfile ids <(jq -R -s 'split("\n") | map(select(length>0))' "$OUT/.ids.common") \
  'select(.item_id as $i | $ids[0] | index($i))' "$FIRST/before.raw.jsonl" > "$OUT/before.jsonl"
jq -c --slurpfile ids <(jq -R -s 'split("\n") | map(select(length>0))' "$OUT/.ids.common") \
  'select(.item_id as $i | $ids[0] | index($i))' "$FIRST/after.raw.jsonl" > "$OUT/after.jsonl"
[ -n "$RECOMPUTE" ] || cp -f "$FIRST/decisions.raw.jsonl" "$OUT/decisions.jsonl"
[ -n "$RECOMPUTE" ] || cp -f "$FIRST/excluded.jsonl" "$OUT/excluded.jsonl"
[ -f "$OUT/excluded.jsonl" ] || : > "$OUT/excluded.jsonl"   # recompute never invents exclusions, but the file must exist
rm -f "$OUT/.ids.common"

# Config pair: identical except the decision-layer arm (§11.4.283 clause 2).
write_conf() { # write_conf <file> <gate> <mode>
  # A stored run's config pair is evidence in its own right; recompute only writes the pair when none exists.
  { printf 'JEV_GATE=%s\n' "$2"
    printf 'JEV_MODE=%s\n' "$3"
    printf 'JEV_WORKLOAD_SHA256=%s\n' "$wl_sha"
    printf 'JEV_ITEMS=%s\n' "$n_items"
    printf 'JEV_PROOF_TIMEOUT=%s\n' "$TIMEOUT"; } > "$1"
}
[ -f "$OUT/before.config" ] && [ -f "$OUT/after.config" ] || { write_conf "$OUT/before.config" "off" "shadow"; write_conf "$OUT/after.config" "on" "enforce"; }

# ---------------------------------------------------------------- arithmetic (one place, unit-tested)
# reduction_pct = (B - A) / B * 100, signed: negative means the decision layer COST tokens.
calc() { # calc <before-total> <after-total> <floor>
  local b="$1" a="$2" f="$3"
  [ "${b:-0}" -gt 0 ] 2>/dev/null || { printf '0.000 0 0'; return 0; }
  local red crit
  red="$(awk -v b="$b" -v a="$a" 'BEGIN{printf "%.3f", (b - a) * 100.0 / b}')"
  crit="$(awk -v a="$a" -v b="$b" -v f="$f" 'BEGIN{print (a <= f*b) ? 1 : 0}')"
  printf '%s %s %s' "$red" "$crit" "$b"
}

b_total="$(jq -s '[.[].usage.total_tokens] | add // 0' "$OUT/before.jsonl")"
a_total="$(jq -s '[.[].usage.total_tokens] | add // 0' "$OUT/after.jsonl")"
# A zero BEFORE total is an empty harness: 0 <= 0 would pass vacuously, so it is UNMEASURED, never a measurement.
[ "${b_total:-0}" -gt 0 ] 2>/dev/null || unmeasured "BEFORE total is ${b_total:-unset} (the chat arm reported no usage) — a reduction cannot be measured against nothing"
read -r red_pct crit_ok _btot <<< "$(calc "$b_total" "$a_total" "$FLOOR")"

agree="$(jq -s --slurpfile af <(jq -c . "$OUT/after.jsonl") '
  [ .[] | . as $b | ($af | map(select(.item_id == $b.item_id)) | .[0]) as $a
    | select($a != null) | select($a.answer == $b.answer) ] | length' "$OUT/before.jsonl" 2>/dev/null || echo 0)"
agree_rate="$(awk -v n="$agree" -v d="$n_common" 'BEGIN{ if (d>0) printf "%.3f", n/d; else printf "0.000" }')"
both_correct="$(jq -s --slurpfile af <(jq -c . "$OUT/after.jsonl") '
  [ .[] | . as $b | ($af | map(select(.item_id == $b.item_id)) | .[0]) as $a
    | select($a != null) | select($a.answer == $b.expect and $b.answer == $b.expect) ] | length' "$OUT/before.jsonl" 2>/dev/null || echo 0)"

# Determinism (§11.4.50), on TWO axes that are NOT the same thing and must not be conflated:
#   (a) THE DECISION RESULT — the per-item answers of both arms. This is what the workload measures, and a repeat that
#       changes an answer means the measurement itself moves: a HARD violation (UNMEASURED).
#   (b) THE PROVIDER'S OWN TOKEN ACCOUNTING — identical inputs can still yield a token or two more output, because the
#       provider reports what it generated and sampling is not bit-exact even at temperature 0. Refusing the whole
#       measurement over that would be a false-positive refusal (§11.4.201(1)); silently averaging it away would hide a
#       real variance. So the spread is PUBLISHED (min/max per arm, reduction per repeat) and the pass criterion is
#       evaluated on the WORST repeat (highest AFTER against lowest BEFORE), never on the friendliest one.
det_verdict="NOT-RUN"; det_sha1=""; det_rows=""; det_diverged=""
bcrit_ok="$crit_ok"; bcrit_basis="single run"; red_min="$red_pct"; red_max="$red_pct"
if [ "$REPEATS" -gt 1 ]; then
  : > "$OUT/.det"
  for d in $RUN_DIRS; do
    bh="$(jq -sc 'map({item_id,answer}) | sort_by(.item_id)' "$d/before.raw.jsonl" | sha256sum | cut -d' ' -f1)"
    ah="$(jq -sc 'map({item_id,answer}) | sort_by(.item_id)' "$d/after.raw.jsonl"  | sha256sum | cut -d' ' -f1)"
    bt="$(jq -sc '[.[].usage.total_tokens] | add // 0' "$d/before.raw.jsonl")"
    at="$(jq -sc '[.[].usage.total_tokens] | add // 0' "$d/after.raw.jsonl")"
    printf '%s\t%s\t%s\t%s\t%s\n' "$(basename "$d")" "$bh" "$ah" "$bt" "$at" >> "$OUT/.det"
  done
  det_uniq="$(awk -F'\t' '{print $2"|"$3}' "$OUT/.det" | sort -u | wc -l | tr -d ' ')"
  det_sha1="$(awk -F'\t' '{print $2"|"$3}' "$OUT/.det" | sort -u | head -1 | sha256sum | cut -d' ' -f1)"
  if [ "$det_uniq" -eq 1 ]; then det_verdict="DETERMINISTIC"; else det_verdict="DETERMINISM-VIOLATION"; fi
  # Name the items that moved — a violation nobody can locate is not actionable.
  det_diverged=""
  if [ "$det_verdict" = "DETERMINISM-VIOLATION" ]; then
    det_diverged="$(for d in $RUN_DIRS; do jq -r '[.item_id,.answer]|@tsv' "$d/after.raw.jsonl" 2>/dev/null; done \
      | sort -u | awk -F'\t' '{c[$1]++; a[$1]=a[$1]"/"$2} END{for(k in c) if (c[k]>1) printf "%s%s", (n++)?",":"", k substr(a[k],2)}')"
  fi
  det_rows="$(awk -F'\t' '{printf "{\"run\":\"%s\",\"before_tokens\":%s,\"after_tokens\":%s}\n", $1, $4, $5}' "$OUT/.det" | paste -sd, -)"
  # worst-case criterion: the least favourable repeat decides, never the best one.
  bmin="$(awk -F'\t' 'NR==1||$4<m{m=$4}END{print m}' "$OUT/.det")"
  amax="$(awk -F'\t' 'NR==1||$5>m{m=$5}END{print m}' "$OUT/.det")"
  bcrit_ok="$(awk -v a="$amax" -v b="$bmin" -v f="$FLOOR" 'BEGIN{print (b > 0 && a <= f*b) ? 1 : 0}')"
  bcrit_basis="worst-case repeat (max AFTER $amax vs min BEFORE $bmin)"
  red_min="$(awk -F'\t' 'NR==1||((($4-$5)*100/$4)<m){m=(($4-$5)*100/$4)}END{printf "%.3f", m}' "$OUT/.det")"
  red_max="$(awk -F'\t' 'NR==1||((($4-$5)*100/$4)>m){m=(($4-$5)*100/$4)}END{printf "%.3f", m}' "$OUT/.det")"
fi

# Per-item rows for the summary + the printed table.
jq -s --slurpfile af <(jq -c . "$OUT/after.jsonl") '
  [ .[] | . as $b | ($af | map(select(.item_id == $b.item_id)) | .[0]) as $a
    | {item_id:$b.item_id, class:$b.class, before_answer:$b.answer, after_answer:$a.answer,
       expect:$b.expect, agree:($a.answer == $b.answer),
       before_correct:($b.answer == $b.expect), after_correct:($a.answer == $a.expect),
       before_tokens:$b.usage.total_tokens, after_tokens:$a.usage.total_tokens,
       delta_tokens:($b.usage.total_tokens - $a.usage.total_tokens)} ]' "$OUT/before.jsonl" > "$OUT/.rows.json"

per_class="$(jq -c 'group_by(.class) | map({key:.[0].class, value:{items:length,
  before_tokens:(map(.before_tokens)|add), after_tokens:(map(.after_tokens)|add), agree:(map(select(.agree))|length)}}) | from_entries' "$OUT/.rows.json")"

# Provider fields actually received (byte-for-byte what the provider sent in `usage`).
prov_fields="$(jq -sc '[ (.[].provider_usage // {}) | keys[] ] | unique' "$OUT/before.jsonl" 2>/dev/null || echo '[]')"
prov_fields_after="$(jq -sc '[ (.[].provider_usage // {}) | keys[] ] | unique' "$OUT/after.jsonl" 2>/dev/null || echo '[]')"

per_decision_before="$(awk -v t="$b_total" -v n="$n_common" 'BEGIN{if(n>0) printf "%.1f", t/n; else printf "0"}')"
per_decision_after="$(awk -v t="$a_total" -v n="$n_common" 'BEGIN{if(n>0) printf "%.1f", t/n; else printf "0"}')"
before_models="$(jq -sr '[.[].model] | unique | join(",")' "$OUT/before.jsonl" 2>/dev/null)"
after_models="$(jq -sr '[.[].model] | unique | join(",")' "$OUT/after.jsonl" 2>/dev/null)"

# ---------------------------------------------------------------- summary
jq -n --arg ts "$(ts_utc)" --arg wl "$WORKLOAD" --arg wsha "$wl_sha" --argjson items "$n_items" \
   --argjson reps "$REPEATS" --argjson common "$n_common" \
   --arg bmodel "$(jq -sr '[.[].model] | unique | join(",")' "$OUT/before.jsonl")" \
   --arg amodel "$(jq -sr '[.[].model] | unique | join(",")' "$OUT/after.jsonl")" \
   --arg aendpoint "$AFTER_ID" --arg bkey "$CHAT_VAR" --arg akey "$AFTER_KEYVAR" \
   --argjson provb "$prov_fields" --argjson prova "$prov_fields_after" \
   --argjson rows "$(cat "$OUT/.rows.json")" --argjson perclass "$per_class" \
   --argjson btot "$b_total" --argjson atot "$a_total" --arg red "$red_pct" --argjson crit "$bcrit_ok" \
   --arg critbasis "$bcrit_basis" --arg redmin "$red_min" --arg redmax "$red_max" \
   --arg floor "$FLOOR" --argjson agree "$agree" --arg arate "$agree_rate" --argjson bothcorr "$both_correct" \
   --arg pdb "$per_decision_before" --arg pda "$per_decision_after" \
   --arg det "$det_verdict" --arg detsha "$det_sha1" --arg detdiv "$det_diverged" --arg classes "$CLASSES" --arg detruns "[${det_rows}]" \
   --argjson excluded "$(wc -l < "$OUT/excluded.jsonl" | tr -d ' ')" \
   '{schema:"jev.token-proof/1",
     generated_at:$ts,
     verdict:"MEASURED",
     workload:{path:$wl, sha256:$wsha, items:$items, repeats:$reps, gated_classes:($classes|split(","))},
     arms:{
       before:{description:"traditional chat LLM decides each item", key_var:$bkey, models:($bmodel|split(",")),
               provider_usage_fields:$provb, tokens:$btot, tokens_per_decision:($pdb|tonumber)},
       after:{description:"Jev decision model decides the same item", endpoint:$aendpoint, key_var:$akey,
              models:($amodel|split(",")), provider_usage_fields:$prova, tokens:$atot,
              tokens_per_decision:($pda|tonumber)}},
     comparison:{items_both_answered:$common, before_total_tokens:$btot, after_total_tokens:$atot,
                 reduction_pct:($red|tonumber), reduction_pct_min:($redmin|tonumber),
                 reduction_pct_max:($redmax|tonumber), criterion_basis:$critbasis,
                 floor:($floor|tonumber), criterion_met:($crit==1),
                 agreement_count:$agree, agreement_rate:($arate|tonumber), both_correct_count:$bothcorr,
                 net_saved_tokens:(($btot)-($atot)), excluded_items:$excluded},
     per_class:$perclass,
     rows:$rows,
     determinism:{repeats:$reps, verdict:$det, canonical_sha256:$detsha, diverged_items:($detdiv|split(" ")|map(select(length>0))),
                  answers_are_the_asserted_axis:"identical per-item answers across repeats; provider token counts may vary",
                  runs:($detruns | if . == "" then [] else ($detruns|fromjson) end)},
     honesty:{zero_or_negative_is_reported:true,
              unmeasured_never_becomes_a_number:true,
              estimates_not_used:true}}' > "$OUT/summary.json.tmp" \
  && mv -f "$OUT/summary.json.tmp" "$OUT/summary.json" || unmeasured "summary write failed"
rm -f "$OUT/.det"

if [ "$det_verdict" = "DETERMINISM-VIOLATION" ]; then
  say "DETERMINISM VIOLATION across $REPEATS runs${det_diverged:+ on: $det_diverged} — reporting UNMEASURED"
  # The evidence is KEPT (every repeat, every digest); only the verdict is demoted, so the violation stays auditable.
  rm -f "$OUT/.rows.json" "$OUT/.det"   # internal scratch, never evidence
  jq '.verdict = "UNMEASURED"
      | .unmeasured_reason = "repeats produced different canonical results (not deterministic, §11.4.50)"' \
    "$OUT/summary.json" > "$OUT/summary.json.tmp" 2>/dev/null \
    && mv -f "$OUT/summary.json.tmp" "$OUT/summary.json"
  exit 2
fi

# ---------------------------------------------------------------- credential leak check (§11.4.10)
# (1) shape-based (reuses the house detector), (2) the actual VALUE, compared inside a subshell only.
for f in "$OUT"/*.jsonl "$OUT"/*.config "$OUT"/summary.json; do
  [ -f "$f" ] || continue
  if jev_file_has_key_material "$f"; then
    say "credential-shaped material found in $f — refusing to call this evidence clean (§11.4.10)"
    exit 3
  fi
done
_leak=0
for _v in "$CHAT_VAR" "$AFTER_KEYVAR"; do
  [ -n "$_v" ] || continue
  _k="$(KEYS_FILE="$(jev_keys_file)" _jev_key_value "$_v" 2>/dev/null)" || continue
  [ -n "$_k" ] || continue
  for f in "$OUT"/*.jsonl "$OUT"/summary.json; do
    [ -f "$f" ] || continue
    if grep -qF -- "$_k" "$f" 2>/dev/null; then _leak=$((_leak+1)); say "KEY VALUE of $_v found in $f"; fi
  done
  unset _k
done
[ "$_leak" -eq 0 ] || exit 3

# ---------------------------------------------------------------- report
printf '\n%-10s %-8s %-10s %-10s %-6s %6s %6s %8s\n' ITEM CLASS BEFORE AFTER AGREE B-TOK A-TOK DELTA
printf '%.0s-' {1..70}; printf '\n'
jq -r '.[] | [.item_id, .class, .before_answer, .after_answer, (if .agree then "yes" else "NO" end),
        (.before_tokens|tostring), (.after_tokens|tostring), (.delta_tokens|tostring)] | @tsv' "$OUT/.rows.json" 2>/dev/null \
  | while IFS=$'\t' read -r i c b a ag bt at dl; do
      printf '%-10s %-8s %-10s %-10s %-6s %6s %6s %8s\n' "$i" "$c" "$b" "$a" "$ag" "$bt" "$at" "$dl"
    done
printf '%.0s-' {1..70}; printf '\n'
cat <<EOF
items compared            : $n_common of $n_items (excluded: $(wc -l < "$OUT/excluded.jsonl" | tr -d ' '))
BEFORE  (chat LLM)        : $b_total tokens  ($per_decision_before per decision, models: $before_models)
AFTER   (decision model)  : $a_total tokens  ($per_decision_after per decision, endpoint: $AFTER_ID, models: $after_models)
MEASURED REDUCTION        : ${red_pct}%   (net $((b_total - a_total)) tokens; positive = the layer saved tokens)
CRITERION (AFTER <= ${FLOOR}*BEFORE): $( [ "$bcrit_ok" = "1" ] && echo MET || echo NOT-MET )  [basis: $bcrit_basis]
REDUCTION RANGE (across repeats): ${red_min}% .. ${red_max}%
ARM AGREEMENT             : $agree/$n_common ($agree_rate); both correct on $both_correct/$n_common
DETERMINISM               : $det_verdict${det_sha1:+ ($det_sha1)}
EVIDENCE                  : $OUT
EOF
disagree="$(jq -r '.[] | select(.agree|not) | "  - \(.item_id) (\(.class)): before=\(.before_answer) after=\(.after_answer) expect=\(.expect)"' "$OUT/.rows.json")"
if [ -n "$disagree" ]; then printf 'DISAGREEMENTS (a cheap wrong answer is not a win):\n%s\n' "$disagree"; else echo "DISAGREEMENTS: none"; fi
rm -f "$OUT/.rows.json"

say "MEASURED — evidence in $OUT"
exit 0
