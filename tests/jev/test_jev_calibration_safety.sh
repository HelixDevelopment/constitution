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

# =================================================================================================
# (g) THE MEMORY INPUT OF THE LABELLING HOST BOUND: every way /proc/meminfo can be unusable starts NO call
# =================================================================================================
# Round-1 review of vehicle/jev-calib-structural (mutants C1 "MemAvailable falls back to MemTotal" and C2 "a missing file is allowed"
# survived): only an EMPTY file was tested. Generated here: every malformation form x requested parallelism x per-call size, plus a
# dry run, plus an input that turns unusable BETWEEN waves. A roomy file is the golden-false in every combination.
MD="$T/mi"; mkdir -p "$MD/dir"
roomy() { printf 'MemTotal:       100000000 kB\nMemAvailable:    90000000 kB\n' > "$1"; }
roomy "$MD/ok"
: > "$MD/empty"
echo 'garbage' > "$MD/garbage"
printf 'MemTotal:       100000000 kB\n' > "$MD/no_available"
printf 'MemAvailable:    90000000 kB\n' > "$MD/no_total"
printf 'MemTotal:       100000000 kB\nMemFree:         90000000 kB\n' > "$MD/memfree_only"
printf 'MemTotal:       100000000 kB\nMemAvailable:    abc kB\n' > "$MD/available_nonnum"
printf 'MemTotal:       abc kB\nMemAvailable:    90000000 kB\n' > "$MD/total_nonnum"
printf 'MemTotal:       100000000 kB\nMemAvailable:    -5 kB\n' > "$MD/available_negative"
printf 'MemTotal:       100000000 kB\nMemAvailable:    90000000 kB\nMemAvailable:    90000000 kB\n' > "$MD/available_twice"
roomy "$MD/noperm"; chmod 000 "$MD/noperm"
MI_FORMS="missing dir empty garbage no_available no_total memfree_only available_nonnum total_nonnum available_negative available_twice readerr"
if [ "$(id -u)" = 0 ]; then assert_skip "(g) noperm meminfo needs a non-root user"; else MI_FORMS="$MI_FORMS noperm"; fi
mi_path() { case "$1" in missing) printf '%s' "$MD/no_such_file" ;; readerr) printf '%s' /proc/self/mem ;; *) printf '%s' "$MD/$1" ;; esac; }
cat > "$T/mi_label" <<'EOS'
#!/usr/bin/env bash
cat >/dev/null
echo call >> "$MI_CALLS"
[ -z "${MI_SWAP_FROM:-}" ] || { if [ "$MI_SWAP_FROM" = missing ]; then rm -f -- "${MI_LIVE:?}"; else cat "$MI_SWAP_FROM" > "${MI_LIVE:?}"; fi; }
echo '{"label":"yes"}'
EOS
chmod +x "$T/mi_label"
# mi_run <calibrator dir> <meminfo path> <mode> <NAME=VALUE...> — sets MI_RC, MI_N (calls); fresh rows and status
mi_run() {
  local d="$1" mi="$2" mode="$3"; shift 3
  : > "$DEC"; emit mem 3 0.95 agree 7000; rm -f "$ST" "$THR" "$JEV_STATE_DIR/calibration-samples.jsonl"; : > "$T/mi_calls"
  local -a a=(--now --sample 3); [ "$mode" = now ] || a+=(--dry-run)
  MI_RC=0
  env "$@" MI_CALLS="$T/mi_calls" JEV_CALIBRATE_ALIAS_CMD="$T/mi_label" JEV_MEMINFO_FILE="$mi" JEV_NPROC_LIMIT=unlimited JEV_NPROC_USED=100 \
    bash "$d/jev-calibrate.sh" "${a[@]}" >"$T/mi.o" 2>"$T/mi.e" || MI_RC=$?
  MI_N="$(grep -c . "$T/mi_calls" || true)"
}
# mi_matrix <calibrator dir> <stop|all> — prints one line per cell that does not behave; MI_CELLS counts the cells run
MI_COMBOS=("now JEV_CALIBRATE_PARALLEL_MAX=4" "now JEV_CALIBRATE_PARALLEL=4" "now JEV_CALIBRATE_LABEL_MEM_MB=1" "now JEV_CALIBRATE_PARALLEL=4 JEV_CALIBRATE_LABEL_MEM_MB=1" "now JEV_CALIBRATE_RAM_RESERVE_PCT=95 JEV_CALIBRATE_LABEL_MEM_MB=1" "dry JEV_CALIBRATE_PARALLEL=4")
mi_matrix() {
  local d="$1" stop="$2" f combo mode kv ok_calls
  : > "$T/mi.bad"; MI_CELLS=0
  for combo in "${MI_COMBOS[@]}"; do
    read -r mode kv <<<"$combo"
    for f in ok $MI_FORMS; do
      # shellcheck disable=SC2086
      if [ "$f" = ok ]; then mi_run "$d" "$MD/ok" "$mode" $kv; else mi_run "$d" "$(mi_path "$f")" "$mode" $kv; fi
      MI_CELLS=$((MI_CELLS + 1))
      if [ "$f" = ok ]; then
        case "$combo" in *RESERVE_PCT=95*) ok_calls=0 ;; *) ok_calls=3 ;; esac   # 90% available is below a 95% reserve: a real refusal
        [ "$MI_N" = "$ok_calls" ] || echo "$f [$combo]: calls=$MI_N want $ok_calls rc=$MI_RC" >> "$T/mi.bad"
      else
        if [ "$MI_N" != 0 ] || ! grep -qF 'MemTotal/MemAvailable unreadable' "$T/mi.e"; then
          echo "$f [$combo]: calls=$MI_N rc=$MI_RC, or no 'unreadable' refusal on stderr" >> "$T/mi.bad"
        fi
      fi
      [ "$stop" != stop ] || [ ! -s "$T/mi.bad" ] || return 0
    done
  done
}
mi_matrix "$REPO/scripts/jev" all
assert_eq $(( ${#MI_COMBOS[@]} * ($(wc -w <<<"$MI_FORMS") + 1) )) "$MI_CELLS" "(g) every meminfo form ran under every knob combination ($MI_CELLS)"
assert_eq "" "$(head -n 8 "$T/mi.bad")" "(g) an unusable meminfo starts no labelling call; a roomy one does (golden-false) ($(wc -l < "$T/mi.bad") bad cells)"
# (g2) the input turns unusable AFTER the first call: the next wave must not start
for f in missing empty no_available no_total; do
  roomy "$MD/live"
  from="$MD/$f"; [ "$f" != missing ] || from=missing
  mi_run "$REPO/scripts/jev" "$MD/live" now JEV_CALIBRATE_PARALLEL=1 MI_SWAP_FROM="$from" MI_LIVE="$MD/live"
  assert_eq "1 2" "$MI_N $(jq -r '.per_type.mem.not_attempted' "$THR")" "(g2) meminfo becomes unusable ($f) mid-run: one call, then none"
done
# (g3) the thread input: a failing ps (no seam for the used count) starts no call either
mkdir -p "$T/psbin"; printf '#!/usr/bin/env bash\nexit 1\n' > "$T/psbin/ps"; chmod +x "$T/psbin/ps"
: > "$DEC"; emit mem 3 0.95 agree 7000; : > "$T/mi_calls"
env -u JEV_NPROC_USED MI_CALLS="$T/mi_calls" PATH="$T/psbin:$PATH" JEV_CALIBRATE_ALIAS_CMD="$T/mi_label" JEV_MEMINFO_FILE="$MD/ok" JEV_NPROC_LIMIT=100000 \
  bash "$REPO/scripts/jev/jev-calibrate.sh" --now --sample 3 >"$T/mi.o" 2>"$T/mi.e"; g3=$?
assert_eq 0 "$(grep -c . "$T/mi_calls" || true)" "(g3) ps fails, thread use cannot be read: no labelling call (rc $g3)"
assert_ne 0 "$g3" "(g3) and the run says it failed"
# ---- mutants: (g4) paired mutants of the memory read; a target not there exactly once is a setup error, never a kill
mi_mutant() { # mi_mutant <name> <old> <new>
  local d="$T/mi_mut_$1"; mkdir -p "$d"; cp -a "$REPO/scripts/jev/." "$d/"
  python3 -I - "$d/jev-calibrate.sh" "$2" "$3" <<'PYM' || { fail "MUTANT-SETUP-ERROR $1: the target text is not there exactly once"; return 0; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PYM
  bash -n "$d/jev-calibrate.sh" || { fail "MUTANT-SETUP-ERROR $1: does not parse"; return 0; }
  mi_matrix "$d" stop
  if [ -s "$T/mi.bad" ]; then ok "(g4) mutant $1 is KILLED ($(head -n 1 "$T/mi.bad"))"; else fail "(g4) mutant $1 SURVIVED all $MI_CELLS cells"; fi
}
READ_END='ma="$(awk '"'"'/^MemAvailable:/{print $2}'"'"' "$SEAM_MEMINFO" 2>/dev/null || true)"'
mi_mutant C1_memavail_falls_back_to_total "$READ_END" "$READ_END"'; [ -n "$ma" ] || ma="$mt"'
mi_mutant C2_missing_meminfo_allowed '  else why="memory: MemTotal/MemAvailable unreadable' '  elif [ ! -e "$SEAM_MEMINFO" ]; then p_mem=$p
  else why="memory: MemTotal/MemAvailable unreadable'
mi_mutant own-unreadable-file-allowed '  else why="memory: MemTotal/MemAvailable unreadable' '  elif [ ! -r "$SEAM_MEMINFO" ] || [ -d "$SEAM_MEMINFO" ]; then p_mem=$p
  else why="memory: MemTotal/MemAvailable unreadable'
mi_mutant own-total-defaults-zero "$READ_END" "$READ_END"'; [ -n "$mt" ] || mt=0'
mi_mutant own-nonnumeric-reads-total "$READ_END" "$READ_END"'; [[ "$ma" =~ ^[0-9]+$ ]] || ma="$mt"'
mi_mutant own-memfree-fallback "$READ_END" "$READ_END"'; [ -n "$ma" ] || ma="$(awk '"'"'/^MemFree:/{print $2}'"'"' "$SEAM_MEMINFO" 2>/dev/null || true)"'
mi_mutant own-first-of-duplicates "$READ_END" "$READ_END"'; ma="${ma%%$'"'"'\n'"'"'*}"'
chmod 600 "$MD/noperm"

finish
