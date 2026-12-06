#!/usr/bin/env bash
# test_jev_status_light.sh — F3 (review 2026-12-03): the UserPromptSubmit hook (jev-banner.sh --periodic) must be CHEAP.
# Measured 2026-12-03 on the real 55 MB decisions.jsonl under load: the hook cost 64 s real / 12.8 s user, because it ran the full
# jev-status (two whole-log jq slurps, the llmctl probes with 10 s + 30 s timeouts) on EVERY operator prompt.
# Cheap path = `jev-status.sh --json --light`: never opens decisions.jsonl (health / tokens-saved are reported null, never guessed),
# and caches the local-model probe for JEV_STATUS_LOCAL_TTL seconds (default 120) with short probe timeouts.
# GATE-LOGIC test (§11.4.289(C)(2)); the structural oracles (a jq shim that logs every argv, an unreadable log) are not timing guesses.
#   L1 the periodic hook path opens decisions.jsonl ZERO times; the full path does (control needle: the shim sees it)
#   L2 BOUNDED: jq call count of the periodic path is identical for a 10-row and a 60k-row log, and it still runs with the log unreadable
#   L2b the light view does not scan the per-alias MCP/settings configs (jq calls do not grow with the number of config dirs)
#   L3 --light is an honest view: light=true, health/tokens_saved_estimate/mcp_mode_mismatch/wiring=null; every field it does report equals the full path's
#   L4 local-model probe cached for the TTL (2nd call: 0 llmctl calls), refreshed after the TTL; a hung llmctl is cut by the probe timeouts
#   M  paired mutations (scripts COPIES, this suite re-run against each MUST fail): banner drops --light; light branch parses the log;
#      the TTL cache is never read; the probe timeouts are ignored
# Env: JEV_LIGHT_SCRIPTS (default <repo>/scripts/jev) selects the script set under test (mutation runs).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
SUT="${JEV_LIGHT_SCRIPTS:-$REPO/scripts/jev}"; CHILD="${JEV_LIGHT_MUTATION_CHILD:-}"; SELF="$HERE/$(basename "${BASH_SOURCE[0]}")"
REAL_JQ="$(command -v jq 2>/dev/null || true)"
source "$HERE/lib_assert.sh"
[ -n "$REAL_JQ" ] || { assert_skip "jq absent"; finish; exit $?; }
make_fixture_env light
export JEV_TEST=1 JEV_HOSTED_PROBE=0 JEV_STATUS_INTERVAL_MIN=600
NOW=$JEV_NOW_EPOCH
BN="$SUT/jev-banner.sh"; ST="$SUT/jev-status.sh"; D="$JEV_STATE_DIR/decisions.jsonl"
printf '{"generated_at":%s,"endpoints":[{"id":"jev-typesafe","source":"toolkit-cache","model":"m","reachable":true}]}\n' "$NOW" > "$JEV_EVIDENCE_DIR/jev-detection.json"
printf '{"endpoints":[{"provider_id":"jev-typesafe","priority":5}]}\n' > "$CMA_PROVIDERS_DIR/jev-endpoints.json"
printf 'JEV_MODE=shadow\n' > "$JEV_CONFIG_DIR/env"
row() { jq -nc --argjson t "${NOW}000" --argjson i "$1" '{ts:($t-$i),class:"gate",endpoint:"jev-typesafe",fallback:null,http_status:200,usage:{prompt_tokens:10,completion_tokens:2,total_tokens:12}}'; }
for i in $(seq 1 10); do row "$i"; done > "$D"
# shims: jq (logs argv, then execs the real jq) and llmctl (logs the call, answers like the real CLI shapes)
mkdir -p "$T/bin"; : > "$STUB_LOG/jq.log"; : > "$STUB_LOG/llmctl.log"
cat > "$T/bin/jq" <<EOS
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$STUB_LOG/jq.log"
exec "$REAL_JQ" "\$@"
EOS
cat > "$T/bin/llmctl" <<'EOS'
#!/usr/bin/env bash
echo "$* | timeout-env=${JEV_STATUS_LLMCTL_STATUS_T:-}" >> "$STUB_LOG/llmctl.log"
case "$1" in
  status) printf 'profile port mode RAM VRAM enabled state\ndecide-nli 8096 cpu 3006 0 yes running\n' ;;
  capacity) echo '{"schema":"llmctl.capacity/1","profiles":{"decide-nli":{"class":"decide","verdict":"running","running":true},"decide-tiny":{"class":"decide","verdict":"fits","running":false}}}' ;;
  *) exit 1 ;;
esac
EOS
chmod +x "$T/bin/jq" "$T/bin/llmctl"; export PATH="$T/bin:$PATH"
jqlog_decisions() { grep -c 'decisions\.jsonl' "$STUB_LOG/jq.log" || true; }
jqlog_total() { grep -c . "$STUB_LOG/jq.log" || true; }

# ---------------- L1 the hook path never opens the log; the full path does (control needle)
: > "$STUB_LOG/jq.log"; rm -f "$JEV_STATE_DIR/status-line-state.json" "$JEV_STATE_DIR/local-models-cache.json"
bash "$BN" --periodic >"$T/p.out" 2>"$T/p.err"; assert_rc 0 "$?" "L1 periodic hook path rc 0"
assert_eq 1 "$(grep -c . "$T/p.out")" "L1 periodic hook path still emits its one line"
assert_eq 0 "$(jqlog_decisions)" "L1 the periodic hook path opens decisions.jsonl ZERO times (jq argv log)"
: > "$STUB_LOG/jq.log"; bash "$ST" --json --no-validate >"$T/full.json" 2>/dev/null
n_full="$(jqlog_decisions)"; if [ "${n_full:-0}" -ge 2 ]; then ok "L1 control needle: the FULL path opens decisions.jsonl ($n_full times), so the shim can see log reads" || fail "L1 control needle: the full path should open the log (saw $n_full)"; fi

# ---------------- L2 bounded: independent of the log size, and does not need to read the log at all
: > "$STUB_LOG/jq.log"; rm -f "$JEV_STATE_DIR/status-line-state.json" "$JEV_STATE_DIR/local-models-cache.json"
bash "$BN" --periodic >/dev/null 2>&1; calls_small="$(jqlog_total)"
for i in $(seq 1 60000); do printf '{"ts":%s000,"class":"gate","endpoint":"jev-typesafe","fallback":null,"http_status":200}\n' "$NOW"; done >> "$D"
: > "$STUB_LOG/jq.log"; rm -f "$JEV_STATE_DIR/status-line-state.json" "$JEV_STATE_DIR/local-models-cache.json"
bash "$BN" --periodic >/dev/null 2>&1; calls_big="$(jqlog_total)"
assert_eq "$calls_small" "$calls_big" "L2 jq call count of the periodic path is the same for a 10-row and a 60010-row log (does not scale with the log)"
# measured 2026-12-03: 54 jq calls per periodic run (state/health/placement reads); the bound is a regression guard with headroom, not a target
if [ "${calls_big:-999}" -le 80 ]; then ok "L2 periodic path uses a bounded number of jq calls ($calls_big <= 80; measured 54 at authoring)" || fail "L2 periodic path jq calls unbounded ($calls_big)"; fi
assert_eq 0 "$(jqlog_decisions)" "L2 big log: still ZERO log opens"
if [ "$(id -u)" -ne 0 ]; then
  chmod 000 "$D"; rm -f "$JEV_STATE_DIR/status-line-state.json"
  bash "$BN" --periodic >"$T/unread.out" 2>/dev/null; assert_rc 0 "$?" "L2 periodic path rc 0 with the log unreadable (it does not read it)"
  assert_eq 1 "$(grep -c . "$T/unread.out")" "L2 periodic path emits its line with the log unreadable"
  chmod 600 "$D"
else assert_skip "L2 unreadable-log check needs a non-root user (root ignores chmod 000)"; fi

# ---------------- L2b the light view does not scan the per-alias config dirs (the real host has ~75 of them, one jq each)
head -10 "$D" > "$T/d10" && cp "$T/d10" "$D"
jqcalls() { : > "$STUB_LOG/jq.log"; bash "$ST" --json --no-validate "$@" >/dev/null 2>&1; jqlog_total; }
light0="$(jqcalls --light)"; full0="$(jqcalls)"
for i in $(seq 1 40); do d="$HOME/.claude-prov-x$i"; mkdir -p "$d"; printf '{"mcpServers":{"jev":{"env":{"JEV_MODE":"shadow"}}}}\n' > "$d/.claude.json"; printf '{"hooks":{}}\n' > "$d/settings.json"; done
light40="$(jqcalls --light)"; full40="$(jqcalls)"
assert_eq "$light0" "$light40" "L2b light view: jq call count does not grow with 40 extra per-alias config dirs ($light0 -> $light40)"
if [ "${full40:-0}" -gt "${full0:-0}" ]; then ok "L2b control needle: the FULL view does scan them (jq calls $full0 -> $full40)" || fail "L2b control needle: full view should grow with config dirs ($full0 -> $full40)"; fi
rm -rf "${HOME:?}"/.claude-prov-x*

# ---------------- L3 the light view is honest and equals the full view where it reports
bash "$ST" --json --no-validate --light >"$T/light.json" 2>/dev/null; assert_rc 0 "$?" "L3 --light rc 0"
assert_eq true "$(jq -r '.light' "$T/light.json")" "L3 light=true is stated"
assert_eq null "$(jq -c '.health' "$T/light.json")" "L3 health is null (not read), never an invented {}"
assert_eq null "$(jq -c '.tokens_saved_estimate' "$T/light.json")" "L3 tokens_saved_estimate is null (not read)"
assert_eq false "$(jq -r '.light // false' "$T/full.json")" "L3 the full view says light=false"
bash "$ST" --json --no-validate >"$T/full2.json" 2>/dev/null
assert_eq null "$(jq -c '.mcp_mode_mismatch' "$T/light.json")" "L3 mcp_mode_mismatch is null (no config scan in the light view), not an invented false"
assert_eq null "$(jq -c '.wiring' "$T/light.json")" "L3 wiring is null (no settings scan in the light view)"
for k in active_endpoint mode endpoint_state local_models calibration_summary credits; do
  assert_eq "$(jq -cS --arg k "$k" '.[$k]' "$T/full2.json")" "$(jq -cS --arg k "$k" '.[$k]' "$T/light.json")" "L3 '$k' is identical in the light and the full view"
done

# ---------------- L4 local-model probe cache + bounded probe timeouts
rm -f "$JEV_STATE_DIR/local-models-cache.json"; : > "$STUB_LOG/llmctl.log"
bash "$ST" --json --no-validate --light >/dev/null 2>&1; first="$(grep -c . "$STUB_LOG/llmctl.log")"
assert_eq 2 "$first" "L4 first light call probes llmctl (status + capacity)"
bash "$ST" --json --no-validate --light >/dev/null 2>&1; assert_eq "$first" "$(grep -c . "$STUB_LOG/llmctl.log")" "L4 second call inside the TTL: ZERO llmctl calls (cache)"
assert_eq 600 "$(stat -c %a "$JEV_STATE_DIR/local-models-cache.json")" "L4 cache file is mode 0600"
JEV_NOW_EPOCH=$((NOW+121)) bash "$ST" --json --no-validate --light >/dev/null 2>&1
assert_eq $((first*2)) "$(grep -c . "$STUB_LOG/llmctl.log")" "L4 after the 120 s TTL the probe runs again"
JEV_STATUS_LOCAL_TTL=5 JEV_NOW_EPOCH=$((NOW+121+6)) bash "$ST" --json --no-validate --light >/dev/null 2>&1
assert_eq $((first*3)) "$(grep -c . "$STUB_LOG/llmctl.log")" "L4 JEV_STATUS_LOCAL_TTL is honoured"
printf 'garbage{' > "$JEV_STATE_DIR/local-models-cache.json"; : > "$STUB_LOG/llmctl.log"
bash "$ST" --json --no-validate --light >"$T/lc.json" 2>/dev/null; assert_rc 0 "$?" "L4 corrupt cache tolerated"
assert_eq "$first" "$(grep -c . "$STUB_LOG/llmctl.log")" "L4 corrupt cache => probe again"
# a HUNG llmctl must not hold the hook: with 1 s probe timeouts the light view returns promptly and says UNKNOWN (never a guess)
mkdir -p "$T/binhang"; printf '#!/usr/bin/env bash\nsleep 25\n' > "$T/binhang/llmctl"; chmod +x "$T/binhang/llmctl"
rm -f "$JEV_STATE_DIR/local-models-cache.json"; t0=$SECONDS
PATH="$T/binhang:$PATH" JEV_STATUS_LLMCTL_STATUS_T=1 JEV_STATUS_LLMCTL_CAP_T=1 bash "$ST" --json --no-validate --light >"$T/hang.json" 2>/dev/null; rc=$?; el=$((SECONDS - t0))
assert_rc 0 "$rc" "L4 hung llmctl: light status rc 0"
if [ "$el" -le 15 ]; then ok "L4 hung llmctl: light status returned in ${el}s (probe timeouts bound it; the sleeping stub would have held 25 s x2)" || fail "L4 hung llmctl: took ${el}s (> 15)"; fi
assert_eq UNKNOWN "$(jq -r '.local_models.status' "$T/hang.json")" "L4 hung llmctl: local models reported UNKNOWN, not guessed"
assert_eq "" "$(jq -r '.local_models.fitting | join(",")' "$T/hang.json")" "L4 hung llmctl: fitting list empty (never guessed)"

# ---------------- L5 an UNKNOWN probe (timeout / llmctl absent) is not a change: no false "local model stopped" alert
rm -f "$JEV_STATE_DIR/status-line-state.json" "$JEV_STATE_DIR/local-models-cache.json"
bash "$BN" --periodic >"$T/q1.out" 2>/dev/null; assert_contains "$T/q1.out" "local=[decide-nli]" "L5 baseline line shows the running local model"
PATH="$T/binhang:$PATH" JEV_STATUS_LLMCTL_STATUS_T=1 JEV_STATUS_LLMCTL_CAP_T=1 JEV_NOW_EPOCH=$((NOW+200)) bash "$BN" --periodic >"$T/q2.out" 2>/dev/null
assert_eq 0 "$(grep -c . "$T/q2.out")" "L5 llmctl hangs (probe UNKNOWN) inside the interval: silent, NOT 'local model stopped'"
assert_eq '["decide-nli"]' "$(jq -c '.facts.local_running' "$JEV_STATE_DIR/status-line-state.json")" "L5 the stored fact keeps the last KNOWN running set"
bash "$BN" --periodic >/dev/null 2>&1; rm -f "$JEV_STATE_DIR/local-models-cache.json"
# a genuinely stopped model (probe ok, no running profile) IS reported
printf '#!/usr/bin/env bash\ncase "$1" in status) printf "profile port mode RAM VRAM enabled state\\ndecide-nli 8096 cpu 3006 0 yes stopped\\n" ;; capacity) echo %s ;; *) exit 1 ;; esac\n' "'{\"schema\":\"llmctl.capacity/1\",\"profiles\":{\"decide-nli\":{\"class\":\"decide\",\"verdict\":\"fits\",\"running\":false}}}'" > "$T/binstop_llmctl"
mkdir -p "$T/binstop"; cp "$T/binstop_llmctl" "$T/binstop/llmctl"; chmod +x "$T/binstop/llmctl"
PATH="$T/binstop:$PATH" JEV_NOW_EPOCH=$((NOW+400)) bash "$BN" --periodic >"$T/q3.out" 2>/dev/null
assert_contains "$T/q3.out" "local model stopped: decide-nli" "L5 a genuinely stopped model (probe ok, not running) IS reported"

# ---------------- M paired mutations (top-level run only)
if [ -z "$CHILD" ]; then
  mkmut() { MUTDIR="$T/mut_$1"; mkdir -p "$MUTDIR"; cp "$REPO/scripts/jev/"*.sh "$MUTDIR/"; }
  edit() { # edit <file> <old> <new>   the old text MUST exist
    python3 - "$MUTDIR/$1" "$2" "$3" <<'PY' || { fail "M: mutation target not found in $1 (no-op mutant)"; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PY
  }
  runchild() { JEV_LIGHT_MUTATION_CHILD=1 JEV_LIGHT_SCRIPTS="$1" bash "$SELF" >"$T/child.out" 2>&1; }
  mkmut control; runchild "$MUTDIR"; assert_rc 0 "$?" "M control: the UNMUTATED copy passes this suite"
  mkmut banner-drops-light
  edit jev-banner.sh 'ARGS+=(--light)' 'ARGS+=(--no-validate)'   # semantic mutant: the periodic path no longer passes --light
  runchild "$MUTDIR"; assert_nonzero "$?" "M banner-drops-light: mutant KILLED (periodic path reads the log again; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut light-parses-log
  edit jev-status.sh 'if [ "$LIGHT" != 1 ] && [ -s "$JEV_STATE_DIR/decisions.jsonl" ]; then
    # The rows' 'if [ -s "$JEV_STATE_DIR/decisions.jsonl" ]; then
    # The rows'
  runchild "$MUTDIR"; assert_nonzero "$?" "M light-parses-log: mutant KILLED (light branch slurps the log; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut light-scans-configs
  edit jev-status.sh 'if [ "$LIGHT" != 1 ]; then
while IFS=$'"'"'\x1f'"'"' read -r _f _m; do' 'if true; then
while IFS=$'"'"'\x1f'"'"' read -r _f _m; do'
  runchild "$MUTDIR"; assert_nonzero "$?" "M light-scans-configs: mutant KILLED (light view scans every alias config; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut unknown-probe-is-stopped
  edit jev-banner.sh 'local_running:(if (.local_models.status // "") == "ok" then ((.local_models.running // []) | sort) else null end)' 'local_running:((.local_models.running // []) | sort)'
  runchild "$MUTDIR"; assert_nonzero "$?" "M unknown-probe-is-stopped: mutant KILLED (an UNKNOWN probe reads as 'stopped'; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut unknown-probe-not-carried-forward
  edit jev-banner.sh 'if $n.local_running == null then $n + {local_running: $o.local_running} else $n end' '$n'
  runchild "$MUTDIR"; assert_nonzero "$?" "M unknown-probe-not-carried-forward: mutant KILLED (child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut ttl-cache-never-read
  edit jev-status.sh '[ "$age" -lt "$lttl" ]' 'false'
  runchild "$MUTDIR"; assert_nonzero "$?" "M ttl-cache-never-read: mutant KILLED (every call probes llmctl; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  mkmut probe-timeout-ignored
  edit jev-status.sh 'st="$(timeout "$tst" llmctl status' 'st="$(llmctl status'
  runchild "$MUTDIR"; assert_nonzero "$?" "M probe-timeout-ignored: mutant KILLED (a hung llmctl holds the hook; child failing lines: $(grep -c '^FAIL' "$T/child.out"))"
fi
finish
