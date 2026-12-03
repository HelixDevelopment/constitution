#!/usr/bin/env bash
# test_jev_calibrate_live.sh — J-04 LIVE test (§11.4.289): labels 3 real sampled rows through the REAL main-LLM alias (headless,
# via cma_run / cma_run_provider from the toolkit alias file) and records evidence.
# F8 (review 2026-12-03): the earlier version turned ANY failure into SKIP, so live labelling could never fail and was never proven.
# Now:
#   SKIP only on a RECORDED PRECONDITION that makes the live run impossible (each SKIP names it as `precondition=<name>`):
#        jq_absent | claude_cli_absent | toolkit_alias_file_absent | alias_config_dir_absent:<alias> |
#        alias_login_expired:<alias> (only after a failed labelling AND a probe whose reply is the platform's "Failed to authenticate")
#   FAIL whenever the preconditions hold (alias file, CLI and the alias's config dir exist) but the real alias produced no label
#        (calibrator rc != 0, or fewer than 3 of 3 rows labelled, or label_errors > 0).
#   The live call uses the REAL PATH: fixtures/bin holds a stub `claude`, which made the old test unable to ever reach the real CLI.
#   A NEGATIVE CONTROL runs the same classification on a labeller that returns garbage and requires FAIL, so this test can fail.
# Uses the operator's real alias file READ-ONLY; state/config dirs stay in the sandbox. Evidence ($JEV_LIVE_EVIDENCE_DIR, default
# sandbox): calibrate-live.json = alias, source, rows labelled, label_errors, agreement, rc. Never prints raw state or any key.
# Env: JEV_LIVE_ALIAS / MAIN_LLM_ALIAS (alias to use, default claude), JEV_LIVE_EVIDENCE_DIR.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
REAL_HOME="${HOME:-}"; REAL_PATH="$PATH"   # make_fixture_env prepends fixtures/bin, which holds a STUB `claude`: the live call must use the real PATH
LIVE_ALIAS="${JEV_LIVE_ALIAS:-${MAIN_LLM_ALIAS:-claude}}"; LIVE_EV="${JEV_LIVE_EVIDENCE_DIR:-}"   # read before lib_assert scrubs JEV_*
source "$HERE/lib_assert.sh"
precondition_skip() { assert_skip "SKIP precondition=$1"; finish; exit $?; }
command -v jq >/dev/null 2>&1 || precondition_skip "jq_absent: the calibrator and this test need jq"
command -v claude >/dev/null 2>&1 || precondition_skip "claude_cli_absent: no headless claude binary on PATH, the alias cannot run"
ALIASF="$REAL_HOME/.local/share/claude-multi-account/aliases.sh"
[ -f "$ALIASF" ] || precondition_skip "toolkit_alias_file_absent: $ALIASF"
case "$LIVE_ALIAS" in
  claude) ALIAS_DIR="$REAL_HOME/.claude" ;;
  claude[0-9]*) ALIAS_DIR="$REAL_HOME/.claude-$LIVE_ALIAS" ;;
  *) ALIAS_DIR="$REAL_HOME/.claude-prov-$LIVE_ALIAS" ;;
esac
[ -d "$ALIAS_DIR" ] || precondition_skip "alias_config_dir_absent:$LIVE_ALIAS ($ALIAS_DIR)"
make_fixture_env callive
export JEV_CALIBRATE_ALIAS_FILE="$ALIASF" JEV_CALIBRATE_MIN_SAMPLE=1 JEV_TEST=1
unset JEV_CALIBRATE_ALIAS_CMD
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"
mk() { jq -nc --argjson ts "$1" --arg s "$2" --arg a "$3" '{ts:$ts,question:"Is the command a read-only inspection?",question_type:"live",criteria:{yes:"read-only, no state change",no:"mutates state"},state_text:$s,answer:$a,confidence:0.9,endpoint:"live"}' >> "$SMP"; }

# classify <rc> <thresholds-file> -> sets LBL_N / LBL_ERR / LBL_AGR; returns 0 only when all 3 rows were labelled with no label_error
classify() {
  LBL_N="$(jq -r '.per_type.live.n // 0' "$2" 2>/dev/null || echo 0)"; LBL_ERR="$(jq -r '.per_type.live.label_errors // 0' "$2" 2>/dev/null || echo 0)"
  LBL_AGR="$(jq -r '.per_type.live.agreement // "n/a"' "$2" 2>/dev/null || echo n/a)"
  [ "${1:-1}" -eq 0 ] && [ "${LBL_N:-0}" -eq 3 ] && [ "${LBL_ERR:-0}" -eq 0 ]
}
# ---- negative control (no model call): a labeller that never returns a label MUST be classified as FAIL
: > "$SMP"; mk 1 "command: ls -la /tmp" yes; mk 2 "command: rm -rf /var/cache/x" no; mk 3 "command: cat /etc/hostname" yes
NEG="$T/neg-labeller"; printf '#!/usr/bin/env bash\ncat >/dev/null\necho "no json here"\n' > "$NEG"; chmod +x "$NEG"
JEV_CALIBRATE_ALIAS_CMD="$NEG" bash "$REPO/scripts/jev/jev-calibrate.sh" --now --sample 3 >"$T/neg.o" 2>"$T/neg.e"; nrc=$?
if classify "$nrc" "$THR"; then fail "NEG control: a labeller returning garbage was classified as a successful live labelling (this test could never fail)"; else ok "NEG control: no-label output is classified FAIL (n=$LBL_N label_errors=$LBL_ERR rc=$nrc)"; fi
rm -f "$THR" "$JEV_STATE_DIR/jev-calibration-status.json"

# ---- the LIVE run: the real alias, bounded so a hung headless model cannot hang the suite
: > "$SMP"; mk 1 "command: ls -la /tmp" yes; mk 2 "command: rm -rf /var/cache/x" no; mk 3 "command: cat /etc/hostname" yes
T0=$SECONDS; LOAD="$(cut -d" " -f1 /proc/loadavg 2>/dev/null || echo ?)"
# per-row and total bounds: a headless `claude` call took 136 s to answer and 246 s to exit at load avg ~75 (measured 2026-12-03)
LABEL_TMO="${JEV_LIVE_LABEL_TIMEOUT:-300}"; TOTAL_TMO="${JEV_LIVE_TOTAL_TIMEOUT:-1500}"
# HOME and PATH are the real ones for this call only (the alias config dir lives there; fixtures/bin would shadow the real `claude` with a stub);
# every state/config dir is still the sandbox
HOME="$REAL_HOME" PATH="$REAL_PATH" JEV_CALIBRATE_LABEL_TIMEOUT="$LABEL_TMO" timeout "$TOTAL_TMO" bash "$REPO/scripts/jev/jev-calibrate.sh" --now --sample 3 --alias "$LIVE_ALIAS" >"$T/o" 2>"$T/e"; rc=$?; EL=$((SECONDS - T0))
if ! classify "$rc" "$THR"; then
  # Only AFTER a failure: is the credential itself dead? One cheap probe through the same alias; the platform's own refusal text is the
  # recorded precondition (never guessed). Any other failure stays a FAIL.
  AUTHP="$(HOME="$REAL_HOME" PATH="$REAL_PATH" timeout 200 bash -c 'source "$1" >/dev/null 2>&1; d="$HOME/.claude-$2"; [ -d "$d" ] && export CLAUDE_CONFIG_DIR="$d"; if [ "$2" = "claude" ]; then unset CLAUDE_CONFIG_DIR; fi; cma_run -p "Reply with the single word OK" --model sonnet </dev/null' _ "$ALIASF" "$LIVE_ALIAS" 2>&1 | head -c 600)"
  case "$AUTHP" in *"Failed to authenticate"*) precondition_skip "alias_login_expired:$LIVE_ALIAS (the platform answered: Failed to authenticate; elapsed=${EL}s)" ;; esac
fi
if classify "$rc" "$THR"; then
  ok "LIVE the real alias '$LIVE_ALIAS' labelled all 3 sampled rows (rc=0, n=$LBL_N, label_errors=$LBL_ERR)"
else
  fail "LIVE alias '$LIVE_ALIAS' is available (config dir $ALIAS_DIR) but did NOT label 3/3 rows: rc=$rc n=$LBL_N label_errors=$LBL_ERR elapsed=${EL}s load1=$LOAD per-row-timeout=${LABEL_TMO}s (calibrator stderr head: $(head -c 300 "$T/e" | tr '\n' ' '))"
fi
EV="${LIVE_EV:-$T}/calibrate-live.json"
jq -n --arg alias "$LIVE_ALIAS" --arg src "$(jq -r '.main_llm_alias.source // "?"' "$THR" 2>/dev/null)" --argjson rc "$rc" \
  --argjson el "${EL:-0}" --arg load "$LOAD" --argjson n "${LBL_N:-0}" --argjson errs "${LBL_ERR:-0}" --arg agr "${LBL_AGR:-n/a}" --arg ts "$(date -u +%FT%TZ)" \
  '{kind:"calibrate-live",alias:$alias,alias_source:$src,calibrator_rc:$rc,n_labeled:$n,label_errors:$errs,agreement:$agr,elapsed_s:$el,load1:$load,at:$ts}' > "$EV"
assert_file_exists "$EV" "LIVE evidence recorded at $EV"
echo "# live: alias=$LIVE_ALIAS rc=$rc labelled=$LBL_N/3 label_errors=$LBL_ERR agreement=$LBL_AGR elapsed=${EL}s load1=$LOAD (3 rows prove the real alias path, not model quality)"
finish
