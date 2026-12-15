#!/usr/bin/env bash
# test_jev_calibration_contract.sh — F1 (review 2026-12-03): the calibration STATUS FILE contract between its producer
# (jev-calibrate.sh) and its consumers (jev-status.sh calibration_summary -> jev-banner.sh, jev-report.sh).
# The earlier suites fed the consumers a hand-written file in the schema the CONSUMERS assumed (last_run / promoted[] /
# agreement), while the producer writes last_run_ts / per_type.<t>.{promoted,agreement}: every test passed, the alert could
# never fire. Here the file is written by the REAL producer (its documented test seam: JEV_CALIBRATE_ALIAS_CMD supplies the
# labeler, no live model) and NOTHING on the consumer side is hand-written JSON.
# GATE-LOGIC for the labeler only (§11.4.289(C)(2)); producer, status, banner and report are the real scripts.
#   P1 producer file has the documented schema: docs/jev/calibration-state-schema.md names, as a `backticked` name, every key
#      the producer wrote at the top level, in rows, in per_type.<t> and in labeller (round 5: before, only 8 keys were
#      checked although this line said "every key"; nested sub-objects such as parallelism_inputs are not checked)
#   S1 jev-status --json calibration_summary: promoted/demoted/agreement/last_run derived from what the producer wrote
#   B1 banner "Calibration:" line shows the REAL promoted types, agreement and last-run date (not "?" / "n/a")
#   R1 report "Calibration and agreement" section likewise
#   A1 the periodic alert FIRES when the producer demotes a type (calibration demoted ca) and stays silent when nothing changed
#   D1 schema drift is LOUD: a status file whose schema the consumers do not know is reported as such, never as "n/a"
#   M  paired mutations: drift the producer key names / the consumer reads / the summary derivation in COPIES of the scripts;
#      this suite re-run against each copy MUST fail (control: the unmutated copy passes).
# Env: JEV_CONTRACT_SCRIPTS (default <repo>/scripts/jev) selects the script set under test (used by the mutation runs).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
SUT="${JEV_CONTRACT_SCRIPTS:-$REPO/scripts/jev}"; CHILD="${JEV_CONTRACT_MUTATION_CHILD:-}"; SELF="$HERE/$(basename "${BASH_SOURCE[0]}")"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
make_fixture_env cc
export JEV_TEST=1 JEV_CALIBRATE_MIN_SAMPLE=3 JEV_STATUS_NO_LOCAL=1 JEV_HOSTED_PROBE=0
NOW=$JEV_NOW_EPOCH; ISO="$(date -u -d "@$NOW" +%Y-%m-%dT%H:%M:%SZ)"
CAL="$SUT/jev-calibrate.sh"; ST="$SUT/jev-status.sh"; BN="$SUT/jev-banner.sh"; RP="$SUT/jev-report.sh"
SMP="$JEV_STATE_DIR/calibration-samples.jsonl"; STF="$JEV_STATE_DIR/jev-calibration-status.json"
# the labeler (the producer's test seam): reads the GT:<label> marker from the state text, never the recorded answer
FAKE="$T/gt-labeler"; cat > "$FAKE" <<'EOS'
#!/usr/bin/env bash
printf '%s' "$(cat)" | jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$FAKE"; export JEV_CALIBRATE_ALIAS_CMD="$FAKE"
row() { # row <ts> <type> <answer>   (conf 0.95 -> bin 9; the labeler always says "yes")
  jq -nc --argjson ts "$1" --arg t "$2" --arg a "$3" \
    '{ts:$ts,question:"is it ok",question_type:$t,criteria:{yes:"fine",no:"not fine"},state_text:"tool=Bash GT:yes",answer:$a,confidence:0.95,endpoint:"fx"}'; }
# ca: 4 rows, producer answer == labeler => agreement 1.0, promoted; cb: 4 rows, answer != labeler => agreement 0, shadow
: > "$SMP"; for i in 1 2 3 4; do row $((1000+i)) ca yes >> "$SMP"; row $((1100+i)) cb no >> "$SMP"; done
bash "$CAL" --now --sample 100 >"$T/cal.o" 2>"$T/cal.e"; rc=$?
assert_rc 0 "$rc" "P1 the REAL producer ran (labeler seam, no live model) rc 0"
assert_file_exists "$STF" "P1 producer wrote $STF"
# ---- P1 producer schema (version 1) + the documented schema names every key
assert_eq "number" "$(jq -r '.last_run_ts|type' "$STF")" "P1 producer writes last_run_ts (number)"
assert_eq "true" "$(jq -r '.per_type.ca.promoted' "$STF")" "P1 producer writes per_type.ca.promoted=true"
assert_eq "false" "$(jq -r '.per_type.cb.promoted' "$STF")" "P1 producer writes per_type.cb.promoted=false"
DOC="$REPO/docs/jev/calibration-state-schema.md"
assert_file_exists "$DOC" "P1 schema document exists"
for k in last_run_ts per_type promoted agreement demoted samples_watermark_ts calibration_summary schema_ok; do
  assert_contains "$DOC" "$k" "P1 schema document names '$k'"
done
# round 5, F7: the header promised "names every key" but only the eight above were checked, and the labeller key
# latency_censoring went undocumented for a week. Every key the REAL producer wrote (top level, rows, per_type.<t>, labeller)
# must appear in the document as a `backticked` name. Control needle: a key the producer certainly writes (last_run_ts) is
# found through the same instrument, and a fabricated name is not, so a zero count of missing keys is evidence, not blindness.
doc_names() { grep -c -F -- "\`$1\`" "$DOC" 2>/dev/null || true; }
[ "$(doc_names last_run_ts)" -ge 1 ] && ok "P1 control needle: \`last_run_ts\` is found in the document" || fail "P1 control needle: \`last_run_ts\` not found (instrument blind)"
[ "$(doc_names zz_fabricated_key_r5)" -eq 0 ] && ok "P1 negative needle: a fabricated key is not found" || fail "P1 negative needle matched a fabricated key"
_pkeys="$(jq -r '[keys[], (.rows // {} | keys[]), (.per_type // {} | .[] | keys[]), (.labeller // {} | keys[])] | unique | .[]' "$STF" 2>/dev/null)"
[ "$(printf '%s\n' "$_pkeys" | grep -c .)" -ge 20 ] && ok "P1 the producer's key set was read ($(printf '%s\n' "$_pkeys" | grep -c .) keys)" || fail "P1 could not read the producer's key set (got [$_pkeys])"
_missing=""; for k in $_pkeys; do [ "$(doc_names "$k")" -ge 1 ] || _missing="$_missing $k"; done
assert_eq "" "$_missing" "P1 every key the producer wrote is named in calibration-state-schema.md"
# ---- S1 status summary derived from the producer's file
bash "$ST" --json --no-validate >"$T/s.json" 2>"$T/s.err"; assert_rc 0 "$?" "S1 jev-status --json rc 0"
assert_eq '["ca"]' "$(jq -c '.calibration_summary.promoted' "$T/s.json")" "S1 summary promoted = [ca] (what the producer wrote)"
assert_eq '[]' "$(jq -c '.calibration_summary.demoted' "$T/s.json")" "S1 summary demoted = []"
assert_eq "0.5" "$(jqn "$T/s.json" '.calibration_summary.agreement')" "S1 summary agreement = n-weighted mean over types (1.0*4 + 0*4)/8"
assert_eq "$ISO" "$(jq -r '.calibration_summary.last_run' "$T/s.json")" "S1 summary last_run = the producer's last_run_ts rendered as UTC"
assert_eq "true" "$(jq -r '.calibration_summary.schema_ok' "$T/s.json")" "S1 summary schema_ok"
assert_eq "number" "$(jq -r '.calibration_status.last_run_ts|type' "$T/s.json")" "S1 raw calibration_status is passed through unchanged (producer schema)"
# ---- B1 banner
bash "$BN" >"$T/b.out" 2>"$T/b.err"; assert_rc 0 "$?" "B1 banner rc 0"
cal="$(grep '^Calibration:' "$T/b.out" || true)"
case "$cal" in *"promoted ca"*) ok "B1 banner names the promoted type: $cal" ;; *) fail "B1 banner names the promoted type (got [$cal])" ;; esac
case "$cal" in *"agreement 0.5"*) ok "B1 banner shows the real agreement" ;; *) fail "B1 banner shows the real agreement (got [$cal])" ;; esac
case "$cal" in *"last run $ISO"*) ok "B1 banner shows the real last-run date" ;; *) fail "B1 banner shows the real last-run date (got [$cal])" ;; esac
case "$cal" in *"last run ?"*|*"agreement n/a"*) fail "B1 banner must not show the unknown placeholders ($cal)" ;; *) ok "B1 no unknown placeholder in the banner line" ;; esac
# ---- R1 report
export JEV_REPORT_DIR="$T/reports"; DAY="$(date -d "@$NOW" +%F)"
bash "$RP" --no-live-credits --no-project >"$T/r.out" 2>"$T/r.err"; assert_rc 0 "$?" "R1 report rc 0"
RF="$JEV_REPORT_DIR/jev-report-$DAY.md"
assert_contains "$RF" "promoted: ca" "R1 report shows the promoted type"
assert_contains "$RF" "agreement 0.5" "R1 report shows the real agreement"
assert_contains "$RF" "last run $ISO" "R1 report shows the real last-run date"
# ---- A1 the periodic alert fires on a demotion the producer recorded
export JEV_STATUS_INTERVAL_MIN=600
bash "$BN" --periodic >"$T/p1.out" 2>/dev/null; assert_eq 1 "$(grep -c . "$T/p1.out")" "A1 first periodic line emitted (baseline facts stored)"
JEV_NOW_EPOCH=$((NOW+60)) bash "$BN" --periodic >"$T/p2.out" 2>/dev/null; assert_eq 0 "$(grep -c . "$T/p2.out")" "A1 silent when nothing changed"
: > "$SMP"; for i in 1 2 3 4; do row $((2000+i)) ca no >> "$SMP"; done      # ca now disagrees with the labeler => demoted
JEV_NOW_EPOCH=$((NOW+120)) bash "$CAL" --now --sample 100 >"$T/cal2.o" 2>"$T/cal2.e"; assert_rc 0 "$?" "A1 producer second run rc 0"
assert_eq '["ca"]' "$(jq -c '.demoted' "$STF")" "A1 producer recorded the demotion (demoted=[ca])"
JEV_NOW_EPOCH=$((NOW+180)) bash "$BN" --periodic >"$T/p3.out" 2>/dev/null
assert_eq 1 "$(grep -c . "$T/p3.out")" "A1 periodic alert FIRES on the producer's demotion"
assert_contains "$T/p3.out" "calibration demoted ca" "A1 the alert names the demoted type"
assert_contains "$T/p3.out" "calibration un-promoted ca" "A1 the alert names the un-promotion"
# ---- D1 schema drift is loud (derived from the REAL file by renaming its key; not an invented consumer schema)
jq -c 'with_entries(if .key == "last_run_ts" then .key = "last_run_at" else . end)' "$STF" > "$T/drift.json" && cp "$T/drift.json" "$STF"
bash "$ST" --json --no-validate >"$T/sd.json" 2>/dev/null
assert_eq "false" "$(jq -r '.calibration_summary.schema_ok' "$T/sd.json")" "D1 a renamed producer key => schema_ok=false"
bash "$BN" >"$T/bd.out" 2>/dev/null
assert_contains "$T/bd.out" "UNREADABLE SCHEMA" "D1 banner says the status schema is unreadable (never a silent n/a)"
# ---- M paired mutations (only in the top-level run)
if [ -z "$CHILD" ]; then
  mutate() { # mutate <name> <file> <old> <new> [all]  -> sets MUTDIR; the old text MUST exist (a no-op mutant proves nothing)
    MUTDIR="$T/mut_$1"; mkdir -p "$MUTDIR"; cp "$REPO/scripts/jev/"*.sh "$MUTDIR/"
    python3 - "$MUTDIR/$2" "$3" "$4" <<'PY' || { fail "M $1: mutation target text not found in $2 (no-op mutant)"; MUTDIR=""; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new))
PY
  }
  runchild() { JEV_CONTRACT_MUTATION_CHILD=1 JEV_CONTRACT_SCRIPTS="$1" bash "$SELF" >"$T/child.out" 2>&1; }
  MUTDIR="$T/mut_control"; mkdir -p "$MUTDIR"; cp "$REPO/scripts/jev/"*.sh "$MUTDIR/"
  runchild "$MUTDIR"; assert_rc 0 "$?" "M control: the UNMUTATED copy passes this suite (so a mutant failing is meaningful)"
  m() { # m <label> <file> <old> <new>
    mutate "$1" "$2" "$3" "$4" || return 0
    runchild "$MUTDIR"; local rcm=$?
    assert_nonzero "$rcm" "M $1: mutant is KILLED by this suite (child rc $rcm; failing lines: $(grep -c '^FAIL' "$T/child.out"))"
  }
  m producer-last_run_ts-renamed    jev-calibrate.sh 'last_run_ts:$now' 'last_run_at:$now'
  m producer-promoted-renamed       jev-calibrate.sh 'map_values({n, agreement, promoted, mode, reason, label_errors, label_error_classes, not_attempted})' 'map_values({n, agreement, is_promoted:promoted, mode, reason, label_errors, label_error_classes, not_attempted})'
  m producer-per_type-flattened     jev-calibrate.sh 'per_type:$pt,' 'types:$pt,'
  m banner-reads-raw-status         jev-banner.sh '.calibration_summary' '.calibration_status'
  m report-reads-raw-status         jev-report.sh '.calibration_summary' '.calibration_status'
  m status-promoted-selector        jev-status.sh '.value.promoted == true' '.value.promoted == false'
fi
finish
