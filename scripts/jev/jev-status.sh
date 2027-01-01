#!/usr/bin/env bash
# jev-status.sh — decision-layer status reporter (§11.4.281(D)).
#
# Human-readable sections by default; --json emits exactly this schema:
#   {"version": <int>,
#    "detection": <jev-detection.json inline | null>,
#    "thresholds": <jev-thresholds.json inline | null>,
#    "bootstrap": {"stamp": <bootstrap.stamp inline | null>, "pending": <bool>},
#    "mode": "<shadow|enforce|unknown>",          # the EFFECTIVE mode (shared jev_effective_mode), never just the stored text
#    "mode_stored": "<value of JEV_MODE in the env file | unknown>",
#    "mode_reason": "<why the effective mode is what it is>",
#    "mcp_mode_mismatch": <bool>,   # true when any MCP jev entry's JEV_MODE differs from the env file's stored JEV_MODE
#    "health": {<endpoint>: {total, ok, last_success, last_seen, by_result}},  # from the gate's decisions.jsonl rows;
#        one event per attempt when a row has attempts[] (ok = result "ok"), else one per row (ok = no fallback and no
#        non-2xx http_status); times in epoch SECONDS (the gate writes ms); a row with no endpoint counts as "unknown"
#    "calibration_age_s": <int|null>,  # now - thresholds.calibrated_at; null when no thresholds exist (never 0)
#    "consent": <consent.json .consent | null>,
#    "wiring": {"claude": <bool>, "claude_settings": [{file, wired}]},  # wired = a PreToolUse hook referencing jev-gate.sh in a
#        settings file the toolkit installer writes ($CLAUDE_CONFIG_DIR, ~/.claude-shared, ~/.claude, ~/.claude-*)
#    "placement": <placement.json .placement | null>, "leases": <leases.json | null>}   # local placement (jev-place.sh, §11.4.291)
# A state file that exists but is not valid JSON is reported as null on stdout
# and named on stderr; it is never silently treated as healthy.
#
# Read-only: this script writes nothing. It makes no network probe of any endpoint; without --no-validate a stored `enforce`
# IS re-checked by running the local `llmctl require-validated` CLI (STRICT, exactly as bootstrap and register do, and that
# CLI may itself start/contact a local model server), and a failing check reports shadow. Reachability shown is what the
# LAST bootstrap recorded, not a live probe. `mcp_mode_mismatch` (--json) / an "MCP" line (human view) says a toolkit
# MCP `jev` entry carries a JEV_MODE that differs from the env file's (review r5 m5-5).
#
# Exit codes: 0 report produced; 2 usage error or no JSON engine for --json.
# JSON assembly uses jq; python3 is the documented fallback ONLY when jq is
# absent (re-implementing a JSON parser in bash would fork a wire format).
#
# A stored `enforce` is re-derived by running the REAL `llmctl require-validated` (STRICT) for every decision profile, up
# to 60 s EACH, so a status call can be slow and has that side effect (it runs a local CLI; it writes nothing). Pass
# --no-validate (or set JEV_STATUS_NO_VALIDATE=1) to skip it: the mode is then reported `unknown` with reason
# `validation-skipped` when the other conditions would allow enforce, never `enforce`. Off by default.
# "test_override" (--json) / a line in the human view says a JEV_TEST=1 override (JEV_DECISION_PROFILES /
# JEV_REQUIRE_VALIDATED_CMD) is in force, i.e. the mode was NOT derived from the real validator.
#
# ADDED fields (J-05, additive only; every key above is unchanged), tolerant of absent inputs ("unknown"/null, never an error):
#   "endpoint_state": {<endpoint>: {state: ok|cooldown, until, reason}}  from $JEV_STATE_DIR/cooldown/*.json, cooldown*.json,
#        endpoint-health*.json, endpoint-state.json (per endpoint {endpoint, until(epoch s), reason}; UNCONFIRMED: the gate's exact format)
#   "active_endpoint": {id, rank, why} | null   cascade: lowest rank (ranked toolkit cache priority) endpoint not cooling down
#   "credits": {openrouter:{status,total_credits,total_usage,remaining,exhausted,cached}, typesafe:{balance:"balance UNKNOWN (no API)",
#        tokens_logged}} | null   from the 10-minute cache ($JEV_STATE_DIR/credits-cache.json, JEV_CREDITS_TTL s); the network is
#        queried ONLY with --live-credits (OpenRouter GET /api/v1/credits). Key read by variable NAME in a subshell, sent on curl's
#        stdin config, never printed. Failure => status "UNKNOWN", never a guess.
#   "calibration_status": <jev-calibration-status.json written by the calibrator, passed through UNCHANGED (producer schema)> | null
#   "calibration_summary": {schema_ok, result, last_run_ts, last_run (UTC ISO), promoted:[types], demoted:[types], agreement (n-weighted
#        mean over per_type, null when none), types} | null   F1: the ONE derived view banner/report read; schema_ok=false when the
#        file lacks last_run_ts/per_type (producer drift) so consumers say so loudly. Schema: docs/jev/calibration-state-schema.md
#   "local_models": {status, running:[decide-*], fitting:[decide-*]}  via `llmctl status` + `llmctl capacity --json` (schema llmctl.capacity/1;
#        fitting = fits + fits_with_reduced_threads; status UNKNOWN + empty fitting when capacity is unreadable or another schema; JEV_STATUS_NO_LOCAL=1 skips)
#   "tokens_saved_estimate": {estimate:true, value, measured_decisions, potential_estimate, basis}   an ESTIMATE: value = ENFORCED answered
#        decisions x JEV_TOKENS_PER_DECISION (default 300); shadow-mode decisions replace no model call and only count toward potential_estimate
#   "light": <bool>   true under --light (F3): the cheap path the UserPromptSubmit hook uses. It NEVER opens decisions.jsonl, so
#        "health", "tokens_saved_estimate", "mcp_mode_mismatch" and "wiring" are null (not read/computed, never an invented
#        {} / 0 / false); every other field is computed exactly as in the full view. The local-model probe (llmctl status + capacity) is cached in $JEV_STATE_DIR/local-models-cache.json for
#        JEV_STATUS_LOCAL_TTL seconds (default 120; the one file --light writes) and its timeouts are short (3 s / 5 s, env
#        JEV_STATUS_LLMCTL_STATUS_T / JEV_STATUS_LLMCTL_CAP_T; the full view keeps 10 s / 30 s). Measured on the real 55 MB log: see
#        docs/jev/DECISIONS.md D19.
# Usage: jev-status.sh [--json] [--no-validate] [--live-credits] [--light]
# Env (names only): JEV_HOME (default $HOME), JEV_STATE_DIR (default <home>/.local/state/jev),
#      JEV_EVIDENCE_DIR (default <state>/evidence), JEV_CONFIG_DIR (default <home>/.config/jev),
#      JEV_DETECTION_FILE (selects the detection record). All defaults come from lib_decide.sh's one resolver.

set -euo pipefail

SCHEMA_VERSION=1
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_decide.sh
. "$SCRIPT_DIR/lib_decide.sh"
JEV_STATE_DIR="$(jev_state_dir)"; JEV_EVIDENCE_DIR="$(jev_evidence_dir)"; JEV_CONFIG_DIR="$(jev_config_dir)"   # the ONE shared resolver (r6 I6-2)

JSON_OUT=0; NO_VALIDATE="${JEV_STATUS_NO_VALIDATE:-0}"; LIVE_CREDITS=0; LIGHT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON_OUT=1 ;;
    --no-validate) NO_VALIDATE=1 ;;
    --live-credits) LIVE_CREDITS=1 ;;
    --light) LIGHT=1 ;;
    --help|-h) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;;
    *) echo "jev-status: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

DETECTION_FILE="$(jev_detection_file)"
THRESHOLDS_FILE="$JEV_CONFIG_DIR/jev-thresholds.json"
[ -f "$THRESHOLDS_FILE" ] || THRESHOLDS_FILE="$JEV_EVIDENCE_DIR/jev-thresholds.json"
STAMP_FILE="$JEV_STATE_DIR/bootstrap.stamp"
PENDING_FILE="$JEV_STATE_DIR/bootstrap.pending"
ENV_FILE="$JEV_CONFIG_DIR/env"

HAVE_JQ=0; command -v jq >/dev/null 2>&1 && HAVE_JQ=1
HAVE_PY=0; command -v python3 >/dev/null 2>&1 && HAVE_PY=1

MODE="unknown"
if [ -f "$ENV_FILE" ]; then
  MODE="$(jev_env_get "$ENV_FILE" JEV_MODE || true)"   # last assignment wins, `export ` accepted (like a shell sourcing the file)
  MODE="${MODE:-unknown}"
fi

# The mode shown is the EFFECTIVE one: a stored `enforce` is re-derived through the SAME shared function bootstrap stage 5
# and register.sh use, so status can never claim enforce for a host that would not enforce (review r3 I3-2).
MODE_STORED="$MODE"; MODE_REASON="as-stored"
if [ "$MODE_STORED" = "enforce" ]; then
  MODE="shadow"; MODE_REASON="unknown"
  # no base URL is passed: the shared function resolves it (env, MCP entry, cache) like bootstrap and register do
  IFS=$'\x1f' read -r MODE MODE_REASON < <(JEV_SKIP_VALIDATION="$([ "$NO_VALIDATE" = 1 ] && echo 1 || echo 0)" jev_effective_mode enforce "" "$DETECTION_FILE" | tr '\t' '\037') || true
  case "$MODE_REASON" in validation-skipped*) MODE="unknown" ;; *) [ "$MODE" = "enforce" ] || MODE="shadow" ;; esac
fi
MCP_MISMATCH=false
[ "$LIGHT" != 1 ] || MCP_MISMATCH=null   # F3: the light view scans no MCP/settings files (dozens of per-alias configs, one jq each): not computed => null
# r6 m6-1: compare every MCP entry with the EFFECTIVE mode (what is really in force), also when the env file is absent
# (stored `unknown`): an MCP entry saying enforce while the effective mode is not enforce is a mismatch.
if [ "$LIGHT" != 1 ]; then
while IFS=$'\x1f' read -r _f _m; do
  [ -z "${_m:-}" ] || [ "$_m" = "$MODE" ] || MCP_MISMATCH=true
done < <(jev_mcp_modes | tr '\t' '\037')
fi
TEST_OVERRIDE=false
{ [ "${JEV_TEST:-}" = "1" ] && { [ -n "${JEV_DECISION_PROFILES:-}" ] || [ -n "${JEV_REQUIRE_VALIDATED_CMD:-}" ]; }; } && TEST_OVERRIDE=true

PENDING=false
[ -f "$PENDING_FILE" ] && PENDING=true
NOW="$(date +%s)"; [ "${JEV_TEST:-}" != "1" ] || NOW="${JEV_NOW_EPOCH:-$NOW}"

valid_json() { # valid_json <file>
  if [ "$HAVE_JQ" = "1" ]; then jq -e . "$1" >/dev/null 2>&1
  elif [ "$HAVE_PY" = "1" ]; then python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$1" >/dev/null 2>&1
  else return 1; fi
}

inline_or_null() { # inline_or_null <file> -> compact JSON body, or null
  local f="$1"
  [ -f "$f" ] || { printf 'null'; return; }
  if valid_json "$f"; then
    if [ "$HAVE_JQ" = "1" ]; then jq -c . "$f"; else cat "$f"; fi
  else
    echo "jev-status: $f is not valid JSON; reported as null" >&2
    printf 'null'
  fi
}

# ---- control view (2026-11-12): health, calibration age, consent, wiring, placement. Read-only, jq only. ----
HEALTH='{}'; CAL_AGE=null; CONSENT=null; WIRING='{"claude":false}'; PLACEMENT=null; LEASES=null
if [ "$HAVE_JQ" = "1" ]; then
  if [ "$LIGHT" != 1 ] && [ -s "$JEV_STATE_DIR/decisions.jsonl" ]; then
    # The rows are what the toolkit gate (claude_toolkit scripts/jev-gate.sh `_log`) really writes (review 2026-11-12 F3):
    # class "gate", ts in MILLISECONDS, `fallback` = the failure reason (null on success), optional attempts[] with
    # {endpoint, http_status, result ("ok" or a fallback reason)}. Same event model as the toolkit's jev-stats.sh: a row with
    # attempts counts one event per attempt (ok = result "ok"); otherwise one event for .endpoint (ok = no fallback and no
    # non-2xx http_status). ts is normalised to epoch SECONDS (ms when > 1e11).
    HEALTH="$(jq -cs '[.[] | objects
         | ((.ts // 0) | if . > 100000000000 then (. / 1000 | floor) else . end) as $t
         | if ((.attempts | type) == "array" and (.attempts | length) > 0)
           then .attempts[] | {e:(.endpoint // "unknown"), ok:((.result // "") == "ok"), r:(.result // "unrecorded"), t:$t}
           else (((.fallback // null) == null) and (((.http_status // 200) >= 200) and ((.http_status // 200) < 300))) as $ok
             | {e:(.endpoint // .provider_id // "unknown"), ok:$ok, r:(if $ok then "ok" else (.fallback // "http_\(.http_status)") end), t:$t} end]
       | group_by(.e) | map({key:.[0].e,
       value:{total:length,
              ok:([.[] | select(.ok)] | length),
              last_success:([.[] | select(.ok) | .t] | max),
              last_seen:([.[].t] | max),
              by_result:(group_by(.r) | map({key:.[0].r, value:length}) | from_entries)}}) | from_entries' \
       "$JEV_STATE_DIR/decisions.jsonl" 2>/dev/null || echo '{}')"
  fi
  if [ -f "$THRESHOLDS_FILE" ] && valid_json "$THRESHOLDS_FILE"; then
    CAL_AGE="$(jq -r --argjson now "$NOW" 'if (.calibrated_at|type)=="number" then ($now - .calibrated_at) else null end' "$THRESHOLDS_FILE")"
  fi
  [ "$LIGHT" != 1 ] || HEALTH=null   # F3: not read in the light view, reported as null (never an invented {})
  [ -f "$JEV_STATE_DIR/consent.json" ] && valid_json "$JEV_STATE_DIR/consent.json" && CONSENT="$(jq -c '.consent // null' "$JEV_STATE_DIR/consent.json")"
  # wired = a PreToolUse hook referencing jev-gate.sh in a settings file the toolkit installer writes (shared resolver,
  # review 2026-11-12 F4); every inspected file is named so a reader sees WHERE it is (or is not) wired
  _ws='[]'
  [ "$LIGHT" = 1 ] || while IFS= read -r _d; do
    [ -f "$_d/settings.json" ] || continue
    if jev_settings_wired "$_d/settings.json"; then _w=true; else _w=false; fi
    _ws="$(jq -c --arg f "$_d/settings.json" --argjson w "$_w" '. + [{file:$f, wired:$w}]' <<<"$_ws")"
  done < <(jev_claude_settings_dirs)
  WIRING="$(jq -c '{claude:(any(.[]; .wired)), claude_settings:.}' <<<"$_ws")"
  [ "$LIGHT" != 1 ] || WIRING=null   # F3: not computed in the light view
  [ -f "$JEV_STATE_DIR/placement.json" ] && valid_json "$JEV_STATE_DIR/placement.json" && PLACEMENT="$(jq -c '.placement // null' "$JEV_STATE_DIR/placement.json")"
  [ -f "$JEV_STATE_DIR/leases.json" ] && valid_json "$JEV_STATE_DIR/leases.json" && LEASES="$(jq -c . "$JEV_STATE_DIR/leases.json")"
fi

# ---- J-05 additive report fields -----------------------------------------------------------------------------------------
jev_rank_of() { # jev_rank_of <endpoint-id> -> priority from the ranked toolkit cache, else detection order+1000, else 9999
  # F22 (2026-12-03): an EXPLICIT CMA_PROVIDERS_DIR (the test/cache override) wins, and wins ALONE: reading the home default cache
  # first made the live matrix report "jev-openrouter rank 30" (home cache) against its own cache that ranked TypeSafe 5. Without
  # an override the providers dir IS the default location, then the HOME default file.
  local id="$1" cache r caches=()
  if [ -n "${CMA_PROVIDERS_DIR:-}" ] && [ -f "$(jev_providers_dir)/jev-endpoints.json" ]; then
    caches=("$(jev_providers_dir)/jev-endpoints.json")   # explicit override wins alone
  else
    caches=("$(jev_providers_dir)/jev-endpoints.json" "$(jev_default_cache_file)")
  fi
  for cache in "${caches[@]}"; do
    [ -f "$cache" ] || continue
    r="$(jq -r --arg id "$id" '[.endpoints[]? | select((.provider_id // .id // .name) == $id) | .priority] | first // empty' "$cache" 2>/dev/null || true)"
    [ -n "$r" ] && { printf '%s' "$r"; return; }
  done
  r="$(jq -r --arg id "$id" '[.endpoints // [] | to_entries[] | select(.value.id == $id) | .key] | first // empty' "$DETECTION_FILE" 2>/dev/null || true)"
  [ -n "$r" ] && printf '%s' "$((1000 + r))" || printf '9999'
}
read_endpoint_state() { # -> JSON object {endpoint:{state,until,remaining_s,reason,last_reason,fails,since,kfp}}; absent/invalid files contribute nothing
  # REAL format (F4, read from the toolkit gate jev-gate.sh `_health_fail`, 2026-12-01): $JEV_STATE_DIR/endpoint-health.json =
  # {"<endpoint id>": {"reason","fails","since","until","kfp"}} (epoch seconds; kfp = first 8 hex of sha256 of the key the cooldown was
  # earned with, NOT the key). It is read LAST so its entries win over the tolerant fallback shapes (cooldown/*.json, cooldown*.json,
  # endpoint-state.json: {endpoint,until,reason} per file) that older producers wrote.
  local f docs='[]'
  for f in "$JEV_STATE_DIR"/cooldown/*.json "$JEV_STATE_DIR"/cooldown*.json "$JEV_STATE_DIR"/endpoint-state.json "$JEV_STATE_DIR"/endpoint-health*.json; do
    [ -f "$f" ] && valid_json "$f" || continue
    docs="$(jq -c --slurpfile d "$f" '. + $d' <<<"$docs")"
  done
  jq -c --argjson now "$NOW" '
    [.[] | objects | if (.endpoint | type) == "string" then {(.endpoint): .} else . end] | add // {}
    | with_entries(select(.value | type == "object"))
    | map_values((.until // .cooldown_until // null) as $u
        | (($u | type) == "number" and $u > $now) as $cool
        | {state: (if $cool then "cooldown" else (.state // "ok") end),
           until: $u,
           remaining_s: (if ($u | type) == "number" then (if $cool then ($u - $now) else 0 end) else null end),
           reason: (.reason // .last_error // null),
           last_reason: (if $cool then null else (.reason // .last_error // null) end),
           fails: (.fails // null), since: (.since // null), kfp: (.kfp // null)})' <<<"$docs" 2>/dev/null || echo '{}'
}
fetch_openrouter() { # -> JSON object (never prints the key)
  local base="https://openrouter.ai/api/v1" k out code body
  # M4 (2026-12-03): the key only ever goes to the pinned origin. An override is honoured ONLY under JEV_TEST=1 AND only for a
  # loopback origin (127.0.0.1 / localhost / [::1], followed by a port or a path, so 127.0.0.1.attacker.example does not match).
  if [ "${JEV_TEST:-}" = "1" ]; then case "${JEV_OPENROUTER_BASE:-}" in
    http://127.0.0.1[:/]*|http://localhost[:/]*|http://\[::1\][:/]*) base="$JEV_OPENROUTER_BASE" ;;
  esac; fi
  command -v curl >/dev/null 2>&1 || { jq -nc '{status:"UNKNOWN",reason:"curl absent"}'; return; }
  k="$(KEYS_FILE="${KEYS_FILE:-$(jev_keys_file)}" _jev_key_value OPENROUTER_API_KEY 2>/dev/null)" || k=""
  [ -n "$k" ] || { jq -nc '{status:"UNKNOWN",reason:"OPENROUTER_API_KEY absent"}'; return; }
  out="$(printf 'header = "Authorization: Bearer %s"\n' "$k" | curl -sS -m 10 -K - -w '\n%{http_code}' "$base/credits" 2>/dev/null)" || out=""
  k=""
  code="${out##*$'\n'}"; body="${out%$'\n'*}"
  if [ "$code" != "200" ]; then jq -nc --arg c "${code:-none}" '{status:"UNKNOWN",reason:("openrouter /credits http " + $c)}'; return; fi
  jq -c --argjson now "$NOW" '(.data // {}) as $d
    | if (($d.total_credits | type) == "number") and (($d.total_usage | type) == "number")
      then {status:"ok", total_credits:$d.total_credits, total_usage:$d.total_usage,
            remaining:((($d.total_credits - $d.total_usage) * 1000 | round) / 1000), exhausted:(($d.total_credits - $d.total_usage) <= 0),
            fetched_at:$now, cached:false}
      else {status:"UNKNOWN", reason:"unexpected /credits shape"} end' <<<"$body" 2>/dev/null || jq -nc '{status:"UNKNOWN",reason:"unparseable /credits body"}'
}
typesafe_usage() { # token usage summed from the `usage` fields of typesafe gate rows; null when none logged
  [ "$LIGHT" != 1 ] || { echo null; return; }   # F3: the light view never opens the log
  [ -s "$JEV_STATE_DIR/decisions.jsonl" ] || { echo null; return; }
  jq -cs '[.[] | objects | select((.endpoint // "") | test("typesafe")) | select((.usage | type) == "object") | .usage]
    | if length == 0 then null
      else {prompt_tokens:(map(.prompt_tokens // 0) | add), completion_tokens:(map(.completion_tokens // 0) | add),
            total_tokens:(map(.total_tokens // ((.prompt_tokens // 0) + (.completion_tokens // 0))) | add), rows:length} end' "$JEV_STATE_DIR/decisions.jsonl" 2>/dev/null || echo null
}
credits_json() { # credits_json <live 0|1> -> JSON | null   (10-minute cache; only a successful fetch is cached)
  local cache="$JEV_STATE_DIR/credits-cache.json" ttl="${JEV_CREDITS_TTL:-600}" age orj tsj doc
  case "$ttl" in ''|*[!0-9]*) ttl=600 ;; esac
  if [ -f "$cache" ] && valid_json "$cache"; then
    age="$(jq -r --argjson now "$NOW" '(.fetched_at // 0) | ($now - .)' "$cache")"
    if [ "$age" -ge 0 ] 2>/dev/null && [ "$age" -lt "$ttl" ]; then jq -c '.data | .openrouter.cached = true' "$cache"; return; fi
  fi
  [ "$1" = 1 ] || { echo null; return; }
  orj="$(fetch_openrouter)"; tsj="$(typesafe_usage)"
  doc="$(jq -nc --argjson or "$orj" --argjson ts "$tsj" --argjson now "$NOW" \
    '{openrouter:$or, typesafe:{balance:"balance UNKNOWN (no API)", tokens_logged:$ts}, fetched_at:$now}')"
  if [ "$(jq -r '.openrouter.status' <<<"$doc")" = "ok" ]; then
    ( umask 077; jq -nc --argjson d "$doc" --argjson now "$NOW" '{fetched_at:$now, data:$d}' | jev_write_atomic "$cache" ) 2>/dev/null && chmod 600 "$cache" 2>/dev/null || true
  fi
  printf '%s\n' "$doc"
}
local_models_json() {
  # F1 (2026-12-01): the fitting list comes from `llmctl capacity --json` (schema llmctl.capacity/1), NOT from `llmctl plan --json`
  # `.fits` (memory only; it listed decide-kev-9b / decide-max / decide-pro although they do not fit the live CPU/RAM budget).
  # Per-profile verdicts: running | fits | fits_with_reduced_threads | does_not_fit. fitting = fits + fits_with_reduced_threads
  # (running ones are listed separately). Capacity exit 75 / 3 are ANSWERS (a named profile does not fit / a unit is degraded),
  # so the JSON is parsed whatever the rc. Unreadable output, a different schema or a missing profiles object => UNKNOWN with an
  # empty fitting list: 'fits' is never guessed. `running` also comes from `llmctl status` (an operator-started model counts).
  [ "${JEV_STATUS_NO_LOCAL:-0}" != 1 ] || { echo '{"status":"skipped","running":[],"fitting":[]}'; return; }
  command -v llmctl >/dev/null 2>&1 || { echo '{"status":"UNKNOWN","reason":"llmctl absent","running":[],"fitting":[]}'; return; }
  local st cap running tst tcap
  if [ "$LIGHT" = 1 ]; then tst="${JEV_STATUS_LLMCTL_STATUS_T:-3}"; tcap="${JEV_STATUS_LLMCTL_CAP_T:-5}"      # light: a hung llmctl must not hold the hook
  else tst="${JEV_STATUS_LLMCTL_STATUS_T:-10}"; tcap="${JEV_STATUS_LLMCTL_CAP_T:-30}"; fi
  case "$tst" in ''|*[!0-9]*|0) tst=10 ;; esac; case "$tcap" in ''|*[!0-9]*|0) tcap=30 ;; esac
  st="$(timeout "$tst" llmctl status 2>/dev/null)" || st=""
  cap="$(timeout "$tcap" llmctl capacity --json 2>/dev/null)" || true
  running="$(printf '%s\n' "$st" | awk '$1 ~ /^decide/ && $0 ~ /[[:space:]]running([[:space:]]|$)/ {print $1}' | jq -Rsc 'split("\n") | map(select(length > 0))')"
  [ -n "$running" ] || running='[]'
  if ! printf '%s' "$cap" | jq -e '.schema == "llmctl.capacity/1" and (.profiles | type) == "object"' >/dev/null 2>&1; then
    jq -nc --argjson r "$running" '{status:"UNKNOWN", reason:"llmctl capacity --json unreadable or not schema llmctl.capacity/1 (fitting cannot be determined)", running:$r, fitting:[]}'
    return
  fi
  printf '%s' "$cap" | jq -c --argjson r "$running" '
    [.profiles | to_entries[] | select(.key | startswith("decide"))] as $d
    | {status:"ok", source_schema:.schema,
       running:(([$d[] | select(.value.running == true or .value.verdict == "running") | .key] + $r) | unique),
       fitting:([$d[] | select(.value.running != true and (.value.verdict == "fits" or .value.verdict == "fits_with_reduced_threads")) | .key] | sort),
       reduced_threads:([$d[] | select(.value.running != true and .value.verdict == "fits_with_reduced_threads") | .key] | sort)}
    | .fitting -= .running'
}
local_models_cached() { # light view: reuse the llmctl probe for JEV_STATUS_LOCAL_TTL s (default 120); a fresh probe is stored 0600
  local cache="$JEV_STATE_DIR/local-models-cache.json" lttl="${JEV_STATUS_LOCAL_TTL:-120}" age doc
  case "$lttl" in ''|*[!0-9]*) lttl=120 ;; esac
  [ "${JEV_STATUS_NO_LOCAL:-0}" != 1 ] || { local_models_json; return; }
  if [ -f "$cache" ] && valid_json "$cache" && jq -e '.data | type == "object"' "$cache" >/dev/null 2>&1; then
    age="$(jq -r --argjson now "$NOW" '(.fetched_at // 0) | ($now - .)' "$cache" 2>/dev/null || echo -1)"
    if [ "$age" -ge 0 ] 2>/dev/null && [ "$age" -lt "$lttl" ]; then jq -c '.data' "$cache"; return; fi
  fi
  doc="$(local_models_json)"
  ( umask 077; jq -nc --argjson d "$doc" --argjson now "$NOW" '{fetched_at:$now, data:$d}' | jev_write_atomic "$cache" ) 2>/dev/null && chmod 600 "$cache" 2>/dev/null || true
  printf '%s\n' "$doc"
}
EXTRA='{}'
if [ "$HAVE_JQ" = "1" ]; then
  ES="$(read_endpoint_state)"
  ACTIVE='null'
  if [ -f "$DETECTION_FILE" ] && valid_json "$DETECTION_FILE"; then
    _best=""; _bestrank=99999; _skipped=0
    while IFS= read -r _id; do
      [ -n "$_id" ] || continue
      if [ "$(jq -r --arg e "$_id" '.[$e].state // "ok"' <<<"$ES")" = "cooldown" ]; then _skipped=$((_skipped+1)); continue; fi
      _r="$(jev_rank_of "$_id")"
      if [ "$_r" -lt "$_bestrank" ]; then _best="$_id"; _bestrank="$_r"; fi
    done < <(jq -r '.endpoints[]? | .id // empty' "$DETECTION_FILE")
    [ -z "$_best" ] || ACTIVE="$(jq -nc --arg id "$_best" --argjson r "$_bestrank" --argjson s "$_skipped" \
      '{id:$id, rank:$r, why:("rank \($r), lowest-ranked endpoint not cooling down" + (if $s > 0 then " (\($s) skipped: cooldown)" else "" end))}')"
  fi
  CREDITS="$(credits_json "$LIVE_CREDITS")"
  CALSTAT=null
  for _cf in "$JEV_STATE_DIR/jev-calibration-status.json" "$JEV_CONFIG_DIR/jev-calibration-status.json"; do
    [ -f "$_cf" ] && valid_json "$_cf" && { CALSTAT="$(jq -c . "$_cf")"; break; }
  done
  # F1 (2026-12-03): ONE shared view of the producer's schema (docs/jev/calibration-state-schema.md). The consumers (banner, report)
  # read THIS, never the raw file, so a producer/consumer drift cannot silently turn into "n/a": schema_ok=false is reported loudly.
  CALSUM="$(jq -c '
    if . == null then null else
      ((.last_run_ts | type) == "number" and (.per_type | type) == "object") as $ok
      | {schema_ok: $ok, result: (.result // null),
         last_run_ts: (if (.last_run_ts | type) == "number" then .last_run_ts else null end),
         last_run: (if (.last_run_ts | type) == "number" then (.last_run_ts | floor | todate) else null end),
         promoted: (if $ok then ([.per_type | to_entries[] | select(.value.promoted == true) | .key] | sort) else [] end),
         demoted: (((.demoted // []) | if type == "array" then . else [] end) | sort),
         agreement: (if $ok then ([.per_type[] | select((.n | type) == "number" and (.agreement | type) == "number" and .n > 0)]
                                  | if length == 0 then null else (((map(.n * .agreement) | add) / (map(.n) | add)) * 10000 | round) / 10000 end) else null end),
         types: (if $ok then (.per_type | length) else 0 end)}
         + (if .result == "labeler-failed" then {labeler_cause: (.labeler.cause // null)} else {} end)
    end' <<<"$CALSTAT" 2>/dev/null)" || CALSUM=null
  [ -n "$CALSUM" ] || CALSUM=null
  if [ "$LIGHT" = 1 ]; then LOCALM="$(local_models_cached)"; else LOCALM="$(local_models_json)"; fi
  TPD="${JEV_TOKENS_PER_DECISION:-300}"; case "$TPD" in ''|*[!0-9]*) TPD=300 ;; esac
  # F2: a SHADOW decision replaces no model call, so it saves nothing. Measured = answered rows (no fallback, 2xx) that were
  # enforced (enforced:true or mode != shadow in the gate's decisions.jsonl row); every other answered row only adds to the
  # POTENTIAL figure. value = measured x tokens/decision (an ESTIMATE of tokens, not a measurement of them).
  if [ "$LIGHT" != 1 ] && [ -s "$JEV_STATE_DIR/decisions.jsonl" ]; then
    TSAVE="$(jq -cs --argjson tpd "$TPD" '
      [.[] | objects | select(((.fallback // null) == null) and (((.http_status // 200) >= 200) and ((.http_status // 200) < 300)))] as $a
      | ([$a[] | select(.enforced == true or ((.mode // "shadow") != "shadow"))] | length) as $m
      | {estimate:true, value:($m * $tpd), measured_decisions:$m, answered_decisions:($a | length), shadow_answered:(($a | length) - $m),
         potential_estimate:(($a | length) * $tpd),
         basis:"measured = \($m) enforced answered decisions x \($tpd) tokens/decision assumed; shadow-mode decisions replace no model call and are NOT counted; potential (all \($a | length) answered) is an ESTIMATE, not a measurement"}' \
      "$JEV_STATE_DIR/decisions.jsonl" 2>/dev/null)" || TSAVE=""
  fi
  if [ "$LIGHT" = 1 ]; then TSAVE=null; fi   # F3: not read in the light view
  [ -n "${TSAVE:-}" ] || TSAVE="$(jq -nc --argjson tpd "$TPD" '{estimate:true, value:0, measured_decisions:0, answered_decisions:0, shadow_answered:0, potential_estimate:0, basis:"no decisions logged; ESTIMATE, not a measurement"}')"
  EXTRA="$(jq -nc --argjson es "$ES" --argjson active "$ACTIVE" --argjson cr "$CREDITS" --argjson cal "$CALSTAT" --argjson calsum "$CALSUM" --argjson lm "$LOCALM" --argjson ts "$TSAVE" --argjson light "$([ "$LIGHT" = 1 ] && echo true || echo false)" \
    '{light:$light, endpoint_state:$es, active_endpoint:$active, credits:$cr, calibration_status:$cal, calibration_summary:$calsum, local_models:$lm, tokens_saved_estimate:$ts}')"
fi

if [ "$JSON_OUT" = "1" ]; then
  det_json="$(inline_or_null "$DETECTION_FILE")"
  thr_json="$(inline_or_null "$THRESHOLDS_FILE")"
  stamp_json="$(inline_or_null "$STAMP_FILE")"
  if [ "$HAVE_JQ" = "1" ]; then
    jq -n \
      --argjson version "$SCHEMA_VERSION" \
      --argjson detection "$det_json" \
      --argjson thresholds "$thr_json" \
      --argjson stamp "$stamp_json" \
      --argjson pending "$PENDING" \
      --argjson test_override "$TEST_OVERRIDE" \
      --arg mode "$MODE" --arg mode_stored "$MODE_STORED" --arg mode_reason "$MODE_REASON" --argjson mcp_mismatch "$MCP_MISMATCH" \
      --argjson health "$HEALTH" --argjson cal_age "$CAL_AGE" --argjson consent "$CONSENT" --argjson wiring "$WIRING" \
      --argjson placement "$PLACEMENT" --argjson leases "$LEASES" --argjson extra "$EXTRA" \
      '{version:$version, detection:$detection, thresholds:$thresholds,
        bootstrap:{stamp:$stamp, pending:$pending}, mode:$mode, mode_stored:$mode_stored, mode_reason:$mode_reason, test_override:$test_override, mcp_mode_mismatch:$mcp_mismatch,
        health:$health, calibration_age_s:$cal_age, consent:$consent, wiring:$wiring, placement:$placement, leases:$leases} + $extra'
  elif [ "$HAVE_PY" = "1" ]; then
    JEV_DET="$det_json" JEV_THR="$thr_json" JEV_STAMP="$stamp_json" \
    JEV_PENDING="$PENDING" JEV_MODE="$MODE" JEV_VER="$SCHEMA_VERSION" JEV_MODE_STORED="$MODE_STORED" JEV_MODE_REASON="$MODE_REASON" JEV_TEST_OVERRIDE="$TEST_OVERRIDE" JEV_MCP_MISMATCH="$MCP_MISMATCH" \
    python3 - <<'PY'
import json, os
def load(s):
    try: return json.loads(s)
    except Exception: return None
print(json.dumps({
    "version": int(os.environ["JEV_VER"]),
    "detection": load(os.environ["JEV_DET"]),
    "thresholds": load(os.environ["JEV_THR"]),
    "bootstrap": {"stamp": load(os.environ["JEV_STAMP"]),
                  "pending": os.environ["JEV_PENDING"] == "true"},
    "mode": os.environ["JEV_MODE"],
    "mode_stored": os.environ["JEV_MODE_STORED"],
    "mode_reason": os.environ["JEV_MODE_REASON"],
    "test_override": os.environ.get("JEV_TEST_OVERRIDE") == "true",
    "mcp_mode_mismatch": os.environ.get("JEV_MCP_MISMATCH") == "true",
    # the control view needs jq; without it these are reported as unknown (null), never as healthy
    "health": None, "calibration_age_s": None, "consent": None, "wiring": None, "placement": None, "leases": None,
}, indent=2))
PY
  else
    echo "jev-status: --json requires jq or python3; cannot determine (rc 2)" >&2
    exit 2
  fi
  exit 0
fi

# ---------------------------------------------------------- human view ----
echo "Jev decision-layer status"
echo "========================="
echo ""
echo "Mode: $MODE"
[ "$MODE_STORED" = "$MODE" ] || echo "  (stored JEV_MODE=$MODE_STORED is NOT in force: $MODE_REASON)"
[ "$MCP_MISMATCH" != "true" ] || echo "  WARNING: an MCP 'jev' entry carries a JEV_MODE that differs from the mode in force ($MODE); re-run bootstrap to re-derive both"
[ "$TEST_OVERRIDE" != "true" ] || echo "  WARNING: JEV_TEST=1 override in force (JEV_DECISION_PROFILES / JEV_REQUIRE_VALIDATED_CMD): not the real validator"
echo ""

echo "Endpoints:"
echo "  (as recorded by the last bootstrap; not a live probe)"
if [ -f "$DETECTION_FILE" ]; then
  if [ "$HAVE_JQ" = "1" ] && valid_json "$DETECTION_FILE"; then
    n="$(jq -r '(.endpoints | length)' "$DETECTION_FILE" 2>/dev/null || echo 0)"
    if [ "${n:-0}" -gt 0 ]; then
      jq -r '.endpoints[] | "  - \(.id) source=\(.source) model=\(.model) reachable=\(.reachable)"' "$DETECTION_FILE"
    else
      echo "  (none detected)"
      jq -r 'if .reason then "  reason: \(.reason)" else empty end' "$DETECTION_FILE"
    fi
  else
    echo "  (jq needed for per-endpoint detail, or the file is not valid JSON; raw file: $DETECTION_FILE)"
  fi
else
  echo "  (no detection record at $DETECTION_FILE — run scripts/jev/bootstrap.sh)"
fi
echo ""

echo "Tools:"
if [ -f "$DETECTION_FILE" ] && [ "$HAVE_JQ" = "1" ] && valid_json "$DETECTION_FILE"; then
  jq -r '(.tools // {}) | to_entries[] | "  - \(.key): \(.value.path) ref=\(.value.ref) source=\(.value.source)"' "$DETECTION_FILE" 2>/dev/null || echo "  (none recorded)"
else
  echo "  (unknown — no readable detection record)"
fi
echo ""

echo "Thresholds:"
if [ -f "$THRESHOLDS_FILE" ]; then
  if [ "$HAVE_JQ" = "1" ] && valid_json "$THRESHOLDS_FILE"; then
    jq -r '(.per_type // {}) | to_entries[] | "  - \(.key): threshold=\(.value.threshold) n=\(.value.n) agreement=\(.value.agreement) promoted=\(.value.promoted) mode=\(.value.mode)"' "$THRESHOLDS_FILE"
  else
    echo "  present: $THRESHOLDS_FILE (jq needed for detail, or the file is not valid JSON)"
  fi
else
  echo "  (none — shadow mode; enforcement requires calibration via scripts/jev/jev-calibrate.sh)"
fi
echo ""

echo "Evidence log:"
if [ -f "$JEV_STATE_DIR/decisions.jsonl" ]; then
  echo "  decisions logged: $(grep -c . "$JEV_STATE_DIR/decisions.jsonl" || true) ($JEV_STATE_DIR/decisions.jsonl)"
else
  echo "  decisions logged: (no log at $JEV_STATE_DIR/decisions.jsonl)"
fi
if [ -s "$JEV_STATE_DIR/gate-off.log" ]; then
  echo "  gate kill-switch uses (JEV_GATE=off): $(grep -c . "$JEV_STATE_DIR/gate-off.log" || true)"
fi
if [ -f "$JEV_STATE_DIR/enforce-deferred" ]; then
  echo "  $(cat "$JEV_STATE_DIR/enforce-deferred")"
fi
echo ""

echo "Endpoint health (from decisions.jsonl; ok = the gate got an answer with no fallback):"
if [ "$HEALTH" != "{}" ]; then
  jq -r 'to_entries[] | "  - \(.key): total=\(.value.total) ok=\(.value.ok) last_success=\(.value.last_success) results=\(.value.by_result | to_entries | map("\(.key):\(.value)") | join(","))"' <<<"$HEALTH"
else
  echo "  (no decision rows yet)"
fi
echo ""
echo "Calibration: age=$( [ "$CAL_AGE" = null ] && echo "none (no thresholds: shadow only)" || echo "${CAL_AGE}s" )"
echo "Consent: $( [ "$CONSENT" = null ] && echo "no record (bootstrap has not run with --default-on/--yes)" || jq -r '"default_on=\(.default_on) basis=\(.basis // "-") reason=\(.reason // "-")"' <<<"$CONSENT")"
echo "Wiring: claude=$(jq -r .claude <<<"$WIRING") (a PreToolUse hook referencing jev-gate.sh)"
jq -r '.claude_settings[]? | "  - \(.file): \(if .wired then "wired" else "not wired" end)"' <<<"$WIRING"
echo "Placement: $( [ "$PLACEMENT" = null ] && echo "none" || jq -r '"profile=\(.profile) verdict=\(.verdict) event=\(.event // "-") route=\(.route) reason=\(.reason // "-")"' <<<"$PLACEMENT")"
[ "$LEASES" = null ] || jq -r '.sets | to_entries[] | "  lease set \(.key): leases=\(.value.leases|length) constitution_started=\(.value.constitution_started) stopping=\(.value.stopping != null) starting=\(.value.starting != null)"' <<<"$LEASES"
echo ""

echo "Bootstrap:"
if [ -f "$STAMP_FILE" ]; then
  echo "  stamp: $STAMP_FILE"
  if [ "$HAVE_JQ" = "1" ] && valid_json "$STAMP_FILE"; then
    jq -r '"  created_at=\(.created_at) version=\(.version)"' "$STAMP_FILE" 2>/dev/null || true
  fi
else
  echo "  stamp: (absent — bootstrap has not completed)"
fi
if [ "$PENDING" = "true" ]; then
  echo "  PENDING: bootstrap deferred or incomplete — pending stamp at $PENDING_FILE"
  if [ "$HAVE_JQ" = "1" ] && valid_json "$PENDING_FILE"; then
    jq -r '"  reason: \(.reason // "unspecified")"' "$PENDING_FILE" 2>/dev/null || true
  fi
else
  echo "  pending: no"
fi
if [ "$HAVE_JQ" = "1" ]; then
  echo ""
  echo "Active endpoint: $(jq -r '.active_endpoint | if . == null then "unknown" else "\(.id) (\(.why))" end' <<<"$EXTRA")"
  echo "Endpoint state:"
  jq -r '.endpoint_state | to_entries[]? | "  - \(.key): " + (if .value.state == "cooldown" then "cooldown \(.value.reason // "?") (\(.value.remaining_s // "?")s remaining" + (if .value.fails then ", fails=\(.value.fails)" else "" end) + (if .value.kfp then ", key-binding \(.value.kfp)" else "" end) + ")" else "\(.value.state)" + (if .value.last_reason then " (last cooldown: \(.value.last_reason), fails=\(.value.fails // "?"))" else "" end) end)' <<<"$EXTRA" | grep . || echo "  unknown (no cooldown/health state files)"
  echo "Credits: $(jq -r 'if .credits == null then "not fetched (run with --live-credits)" else "openrouter=\(.credits.openrouter.status) remaining=\(.credits.openrouter.remaining // "UNKNOWN")\(if .credits.openrouter.exhausted == true then " EXHAUSTED" else "" end); typesafe=\(.credits.typesafe.balance)" end' <<<"$EXTRA")"
  echo "Local decision models: $(jq -r '.local_models | if .status == "ok" then "ok running=\(.running|join(",")) fitting=\(.fitting|join(","))" else "\(.status) (\(.reason // "n/a")) running=\(.running|join(",")) fitting=UNKNOWN" end' <<<"$EXTRA")"
  echo "$(jq -r '.tokens_saved_estimate | if .value == 0 then "Tokens saved: 0 measured (shadow mode: decisions replace no model calls; potential estimate \(.potential_estimate // 0))" else "Tokens saved (ESTIMATE): ~\(.value) from \(.measured_decisions) enforced decisions (potential incl. shadow: \(.potential_estimate))" end' <<<"$EXTRA")"
fi
