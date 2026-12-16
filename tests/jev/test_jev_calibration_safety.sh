#!/usr/bin/env bash
# test_jev_calibration_safety.sh — the safety properties of the §11.4.285 calibration loop that the
# math tests do not cover. Every assertion here answers the operator question "does the auto-tuning
# work and can it damage our work?", and each one has a paired §1.1 mutation that must break it.
#
#   (a) below-floor            a type whose agreement is under the floor stays in shadow, never enforces
#   (b) uncalibrated           no thresholds file / an unpromoted entry => jev_effective_mode is shadow
#   (d) determinism            the SAME input stream yields byte-identical thresholds across N=3 runs (§11.4.50)
#   (e) recalibration trigger  a constitution update OR a decision-model version change forces a recalibration,
#                              and UNCHANGED inputs skip it (the §11.4.201(1) false-run guard)
#   (f) no secret leak         no key material in the status or thresholds artefacts (control-needled)
#
# The live external-labeler leg is deliberately NOT here: it needs a real chat model, and tests/jev/
# test_jev_calibrate_live.sh owns it with recorded preconditions (jq/claude/alias login). This file
# uses the deterministic labeler fixture so its verdicts reproduce (§11.4.289(C)(2): gate-logic class).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXTURES="$HERE/fixtures"
REPO="$(cd "$HERE/../.." && pwd)"
# shellcheck source=lib_assert.sh
source "$HERE/lib_assert.sh"

if ! command -v jq >/dev/null 2>&1; then
  assert_skip "jq absent: calibration-safety comparisons skipped entirely"
  finish
  exit $?
fi

CAL="$REPO/scripts/jev/jev-calibrate.sh"
SCHED="$REPO/scripts/jev/jev-calibrate-schedule.sh"

make_fixture_env calsafety
export JEV_TEST=1 JEV_CALIBRATE_ALIAS_CMD="jev-label-stub"
# host-load gate: a QUIET host is modelled with readable, numeric inputs. Unreadable memory PSI now
# fails CLOSED (docs/findings/jev_scheduler_unreadable_psi_policy.md), so /dev/null would skip the run under test.
printf 'some avg10=0.00 avg60=0 avg300=0 total=0\n' > "$T/psi_quiet"
export JEV_PSI_CPU_FILE="$T/psi_quiet" JEV_PSI_MEM_FILE="$T/psi_quiet" JEV_NPROC=8
printf '0.10 0.10 0.10 1/100 1\n' > "$T/loadavg"; export JEV_LOADAVG_FILE="$T/loadavg"
DEC="$JEV_STATE_DIR/decisions.jsonl"; THR="$JEV_CONFIG_DIR/jev-thresholds.json"; ST="$JEV_STATE_DIR/jev-calibration-status.json"
mkdir -p "$JEV_STATE_DIR"

# --- the input stream: two types, one that clears the floor and one that must not -----------------
# emit <type> <count> <conf> <agree|disagree> <ts-start>
emit() {
  local type="$1" count="$2" conf="$3" kind="$4" ts="$5" i answer hint
  for ((i = 0; i < count; i++)); do
    answer="yes"; hint="yes"
    [ "$kind" = "disagree" ] && hint="no"
    printf '{"ts":%d,"question_type":"%s","question":"q-%s-%d","criteria":{"yes":"safe","no":"unsafe"},"answer":"%s","confidence":%s,"state_hash":"h%d","label_hint":"%s","mode":"shadow"}\n' \
      $((ts + i)) "$type" "$type" "$i" "$answer" "$conf" "$i" "$hint" >> "$DEC"
  done
}
seed_stream() {
  : > "$DEC"
  emit solid 40 0.95 agree 1000     # 40/40 agree -> promotes at the default floor
  emit thin 40 0.95 disagree 2000   # 0/40 agree   -> must NEVER leave shadow
}

# =================================================================================================
# (e) RECALIBRATION TRIGGERS — a constitution update or a decision-model change must force a run
# =================================================================================================
seed_stream
fp_now="$("$SCHED" --print-fingerprint 2>/dev/null)"
assert_ne "" "${fp_now:-}" "(e) the schedule can report the CURRENT inputs fingerprint"

# e1: no status yet (never calibrated) => the stale run MUST calibrate
rm -f "$ST" "$THR"
"$SCHED" --run stale >"$T/e1.out" 2>"$T/e1.err"
assert_rc 0 "$?" "(e1) stale run with no prior calibration exits 0"
assert_file_exists "$THR" "(e1) a constitution/model change on an uncalibrated host produces thresholds"
assert_eq "true" "$(jq -r '.per_type.solid.promoted' "$THR")" \
  "(e1) a never-calibrated host produces a promoted type once the trigger runs"

# e2: fingerprint UNCHANGED => MUST skip (a false recalibration is a §11.4.201(1) false-run)
seed_stream
"$SCHED" --run stale >/dev/null 2>&1          # calibrate once, recording the fingerprint
assert_file_exists "$ST" "(e2) the calibrator records a status with its inputs fingerprint"
jq -e '.inputs_fingerprint | type == "string" and length > 0' "$ST" >/dev/null 2>&1
assert_rc 0 "$?" "(e2) the status carries the inputs fingerprint it calibrated against"
before="$(jq -S . "$THR")"
"$SCHED" --run stale >"$T/e2.out" 2>"$T/e2.err"
assert_rc 0 "$?" "(e2) an unchanged-inputs stale run exits 0"
cat "$T/e2.err" "$T/e2.out" > "$T/e2.all"
assert_contains "$T/e2.all" "inputs-unchanged" \
  "(e2) unchanged inputs SKIP the recalibration (no false run)"
assert_eq "$before" "$(jq -S . "$THR")" "(e2) an unchanged-inputs run does not rewrite the thresholds"

# e3: the RECORDED fingerprint no longer matches the live one (a constitution update or a
# decision-model version bump) => the run MUST happen even with no new decision rows
jq -c '.inputs_fingerprint = "constitution=deadbeef;decision_model=stale-model"' "$ST" > "$T/st.json" && mv "$T/st.json" "$ST"
: > "$DEC"                                   # zero new rows: only the INPUTS changed
"$SCHED" --run stale >"$T/e3.out" 2>"$T/e3.err"
rc3=$?
assert_eq "$fp_now" "$(jq -r '.inputs_fingerprint // ""' "$ST")" \
  "(e3) a changed fingerprint triggers a recalibration that records the NEW fingerprint"
assert_ne "constitution=deadbeef;decision_model=stale-model" "$(jq -r '.inputs_fingerprint // ""' "$ST")" \
  "(e3) the stale fingerprint is replaced, not kept"
# the seeded rows are gone, so the honest outcome is rc 1 (nothing calibratable) - never a crash
case "$rc3" in 0|1) ;; *) fail "(e3) a trigger run must exit 0 (calibrated) or 1 (nothing calibratable), got $rc3" ;; esac

# =================================================================================================
# (a) BELOW-FLOOR STAYS IN SHADOW
# =================================================================================================
seed_stream
"$CAL" --now >/dev/null 2>&1
assert_eq "true" "$(jq -r '.per_type.solid.promoted' "$THR")" "(a) the floor-clearing type is promoted"
assert_eq "enforce" "$(jq -r '.per_type.solid.mode' "$THR")" "(a) the floor-clearing type is in enforce"
assert_eq "false" "$(jq -r '.per_type.thin.promoted' "$THR")" "(a) the 0%-agreement type is NOT promoted"
assert_eq "shadow" "$(jq -r '.per_type.thin.mode' "$THR")" "(a) the 0%-agreement type stays in SHADOW"
assert_eq "null" "$(jq -r '.per_type.thin.threshold' "$THR")" "(a) the below-floor type earns no threshold"
# just under the floor (0.8667) must also stay shadow: the floor is a real boundary, not a vibe
: > "$DEC"
emit near 26 0.95 agree 3000; emit near 4 0.95 disagree 4000
"$CAL" --now >/dev/null 2>&1
assert_eq "shadow" "$(jq -r '.per_type.near.mode' "$THR")" "(a) 26/30 = 0.8667 (just below 0.90) stays in shadow"

# =================================================================================================
# (b) AN UNCALIBRATED TYPE NEVER ENFORCES  (jev_effective_mode is the ONE gate)
# =================================================================================================
# shellcheck source=../../scripts/jev/lib_decide.sh
. "$REPO/scripts/jev/lib_decide.sh"
mode_without="$(jev_effective_mode enforce '' '' 2>/dev/null | cut -f1)"
assert_eq "shadow" "$mode_without" "(b) enforce is refused when no thresholds file exists at all"
# an unpromoted-only file must not enforce either
unpromoted="$T/unpromoted.json"
jq -cn '{version:1, per_type:{thin:{threshold:null, promoted:false, mode:"shadow", n:40, agreement:0.0}}}' > "$unpromoted"
mode_unpromoted="$(jev_effective_mode enforce '' '' "$unpromoted" 2>/dev/null | cut -f1)"
assert_eq "shadow" "$mode_unpromoted" "(b) an unpromoted entry never yields enforce"

# =================================================================================================
# (d) DETERMINISM: the same stream, N=3 runs, byte-identical thresholds (§11.4.50)
# =================================================================================================
seed_stream
hashes=""
for i in 1 2 3; do
  rm -f "$THR"
  "$CAL" --now >/dev/null 2>&1
  h="$(jq -S -c '{per_type, floor, min_sample, sample_per_type}' "$THR" | sha256sum | cut -d' ' -f1)"
  hashes="$hashes$h"$'\n'
done
uniq_n="$(printf '%s' "$hashes" | grep -c .)"
one="$(printf '%s' "$hashes" | sort -u | grep -c .)"
assert_eq "3" "$uniq_n" "(d) three calibration runs produced three comparable results"
assert_eq "1" "$one" "(d) N=3 runs of the same stream produce IDENTICAL thresholds (§11.4.50)"

# =================================================================================================
# (f) NO SECRET IN ANY CALIBRATION ARTEFACT  (control-needled: a planted key MUST be found)
# =================================================================================================
leak=0
for f in "$THR" "$ST"; do
  [ -f "$f" ] || continue
  if grep -Eq 'sk-[A-Za-z0-9_-]{16,}|Bearer [A-Za-z0-9._-]{16,}|api[_-]?key"[[:space:]]*:' "$f"; then
    fail "(f) key material found in $f"
    leak=1
  fi
done
assert_eq "0" "$leak" "(f) no key material in the thresholds or status artefacts"
# control needle (§11.4.201(7)(b)): the SAME scan must find a planted key, else the zero above is blind
printf '{"note":"sk-abcdefghijklmnopqrstuvwxyz012345"}\n' > "$T/needle.json"
grep -Eq 'sk-[A-Za-z0-9_-]{16,}' "$T/needle.json"
assert_rc 0 "$?" "(f) control needle: the leak scan DOES detect a planted key (the zero above is evidence)"

# =================================================================================================
# PAIRED §1.1 MUTATIONS — each mutation must break the property it targets
# =================================================================================================
# M1: neutralise the trigger comparison (always "unchanged") => the constitution-update recalibration
#     can no longer fire, so (e3) MUST fail.
MUT="$T/mut1"; mkdir -p "$MUT"
cp -a "$REPO/scripts/jev/." "$MUT/"
# make inputs_fingerprint constant regardless of the live constitution/model
sed -i "s|^  printf 'constitution=%s;decision_model=%s'.*|  printf 'constitution=mutation;decision_model=mutation'|" "$MUT/lib_decide.sh"
if grep -q 'constitution=mutation' "$MUT/lib_decide.sh"; then
  seed_stream
  "$MUT/jev-calibrate.sh" --now >/dev/null 2>&1
  jq -c '.inputs_fingerprint = "constitution=mutation;decision_model=mutation"' "$ST" > "$T/st2.json" && mv "$T/st2.json" "$ST"
  : > "$DEC"
  mutated_out="$("$MUT/jev-calibrate-schedule.sh" --run stale 2>&1)"
  if printf '%s' "$mutated_out" | grep -q 'inputs-unchanged'; then
    ok "M1 (paired mutation): a constant fingerprint makes a changed-input run SKIP -- the (e) property is load-bearing"
  else
    fail "M1 (paired mutation): with a constant fingerprint the run still fired -- the (e) assertion is not testing the comparison"
  fi
else
  assert_skip "M1: could not patch lib_decide.sh (pattern moved); mutation not applied"
fi

# M2: force the floor to 0 => the below-floor type must then be promoted, which is exactly what the
#     (a) assertion forbids. If (a) still passes, the floor was never really consulted.
MUT2="$T/mut2"; mkdir -p "$MUT2"
cp -a "$REPO/scripts/jev/." "$MUT2/"
seed_stream
JEV_CALIBRATE_FLOOR=0.00 "$MUT2/jev-calibrate.sh" --now >/dev/null 2>&1
thin_mode="$(jq -r '.per_type.thin.mode' "$THR" 2>/dev/null || echo missing)"
if [ "$thin_mode" = "enforce" ]; then
  ok "M2 (paired mutation): floor=0 promotes the disagreeing type -- the (a) shadow assertion is load-bearing"
else
  fail "M2 (paired mutation): floor=0 did NOT promote the disagreeing type (got '$thin_mode'); a threshold of 0 is not being honoured, so the floor path is not what (a) tests"
fi

finish
