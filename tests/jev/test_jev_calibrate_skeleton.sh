#!/usr/bin/env bash
# test_jev_calibrate_skeleton.sh — D7/D10: jev-calibrate.sh over the gate's allowlist-skeleton calibration-samples.jsonl.
# GATE-LOGIC test (§11.4.289(C)(2)): fake labeler reads "GT:<x>" from state_text; proves parsing/bookkeeping only.
#   K1 multi-line state_text (tool=..\nkey: <typed placeholder>) with tabs/CR is labeled, the labeler receives the whole skeleton
#   K2 a truncated LAST line (row written late / cut mid-write) is skipped; earlier rows still count; rc 0
#   K3 a malformed line in the MIDDLE does not drop the rows after it
#   K4 rows with empty state_text, non-string answer or no criteria are never labeled and never count as agreement
#   K5 no raw state_text content on stdout/stderr/status/thresholds (never log raw input)
#   K6 decisions without any sample rows -> rc 1 nothing-calibratable
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
_CAL_OVERRIDE="${JEV_CALIBRATE_UNDER_TEST:-}"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
CAL="${_CAL_OVERRIDE:-$REPO/scripts/jev/jev-calibrate.sh}"
make_fixture_env sk
export JEV_TEST=1 JEV_CALIBRATE_MIN_SAMPLE=3
SEEN="$T/seen-by-labeler"; : > "$SEEN"
FAKE="$T/gt-labeler"; cat > "$FAKE" <<EOS
#!/usr/bin/env bash
in=\$(cat); printf '%s\n' "\$in" | jq -c '.state_text' >> "$SEEN"
printf '%s' "\$in" | jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$FAKE"; export JEV_CALIBRATE_ALIAS_CMD="$FAKE"
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; DEC="$JEV_STATE_DIR/decisions.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
row() { # row <ts> <state_text> [answer-json]
  jq -nc --argjson ts "$1" --arg st "$2" --argjson a "${3:-\"allow\"}" \
   '{ts:$ts,agent:"claude1",tool:"Bash",question:"gate q",criteria:{allow:"a",ask:"k",deny:"d"},risky_question:"r",state_text:$st,answer:$a,confidence:0.95,risky_p:0.1,endpoint:"typesafe"}'; }
SKEL=$'tool=Bash\ncommand: git <arg> --force\tSECRETMARK_Qx7\r\nGT:allow'
for i in 1 2 3 4; do row $((1000+i)) "$SKEL" >> "$SMP"; done
# K3 malformed middle + good rows after it
echo '{"ts": 1100, "question": "x", "state_text": "broken' >> "$SMP"
for i in 5 6; do row $((1000+i)) "$SKEL" >> "$SMP"; done
# K4 uncalibratable shapes
row 1200 "" >> "$SMP"
row 1201 "$SKEL" 'null' >> "$SMP"
row 1202 "$SKEL" '{"x":1}' >> "$SMP"
jq -nc '{ts:1203,question:"q",state_text:"tool=Bash GT:allow",answer:"allow",confidence:0.9}' >> "$SMP"
# K2 truncated last line, no trailing newline
printf '{"ts":1300,"question":"q","criteria":{"allow":"a","ask":"k","deny":"d"},"state_text":"tool=Bash\\nGT:al' >> "$SMP"
bash "$CAL" --now --sample 100 >"$T/o" 2>"$T/e"; rc=$?
assert_rc 0 "$rc" "K2/K3 truncated tail + malformed middle: rc 0 (no crash)"
assert_eq 6 "$(jq -r '.per_type.gate.n' "$THR" 2>/dev/null)" "K1/K3 6 good skeleton rows labeled (rows after the malformed line included)"
assert_eq 1.0000 "$(jq -r '.per_type.gate.agreement' "$THR" 2>/dev/null)" "K4 uncalibratable rows never counted as agreement/disagreement"
assert_eq 6 "$(jq -r '.rows.calibratable' "$ST" 2>/dev/null)" "K4 status calibratable=6"
assert_eq 6 "$(jq -r '.rows.skipped_uncalibratable' "$ST" 2>/dev/null)" "K2-K4 status skipped=6 (malformed, empty, null, no-criteria, no-criteria... , truncated)"
assert_eq 6 "$(grep -c 'SECRETMARK_Qx7' "$SEEN")" "K1 labeler received the whole multi-line skeleton (tab/CR/newline intact) for each good row"
for f in "$T/o" "$T/e" "$ST" "$THR"; do
  if grep -q 'SECRETMARK_Qx7\|git <arg>' "$f" 2>/dev/null; then assert_eq clean leak "K5 no raw state text in $(basename "$f")"; else assert_eq clean clean "K5 no raw state text in $(basename "$f")"; fi
done
# K6
rm -f "$SMP" "$ST" "$THR"; for i in 1 2 3; do jq -nc --argjson ts $((2000+i)) '{ts:$ts,question:"gate",answer:"allow",confidence:0.9,state_hash:"abc"}' >> "$DEC"; done
bash "$CAL" --now >"$T/o" 2>"$T/e"; rc=$?
assert_rc 1 "$rc" "K6 decisions with no sample rows: rc 1"
assert_eq nothing-calibratable "$(jq -r .result "$ST" 2>/dev/null)" "K6 status nothing-calibratable"
finish
