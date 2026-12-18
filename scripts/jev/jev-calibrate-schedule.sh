#!/usr/bin/env bash
# jev-calibrate-schedule.sh — scheduler for jev-calibrate.sh (§11.4.285; J-04, 2026-12-01).
#
# Installs/uninstalls four systemd --user timer units and runs the gated calibration they trigger:
#   jev-calibrate.timer          daily        (low CPU/IO priority, host-load gated)
#   jev-calibrate-weekly.timer   weekly       full recalibration (larger sample, JEV_CALIBRATE_WEEKLY_SAMPLE, default 200)
#   jev-calibrate-trigger.timer  every 15 min runs calibration only when >= JEV_CALIBRATE_TRIGGER_N (default 200) NEW
#                                calibratable rows exist in calibration-samples.jsonl since the last run
#                                (watermark: samples_watermark_ts in jev-calibration-status.json)
#   jev-calibrate-stale.timer    hourly       recalibrates only when the constitution revision / decision-model version changed
# Manual `jev-calibrate.sh --now` is unchanged and independent.
#
# Usage:
#   jev-calibrate-schedule.sh                 dry-run (default): print the units that would be installed, change nothing
#   jev-calibrate-schedule.sh --apply         write units to the systemd USER dir, daemon-reload, enable --now the 4 timers
#   jev-calibrate-schedule.sh --uninstall [--apply]   dry-run by default; with --apply disable + remove ONLY our units
#   jev-calibrate-schedule.sh --status        show whether units are installed
#   jev-calibrate-schedule.sh --run daily|weekly|trigger|stale   (what the services execute) host-load gate, then jev-calibrate.sh --now
#
# Test seams JEV_PSI_CPU_FILE / JEV_PSI_MEM_FILE / JEV_LOADAVG_FILE / JEV_NPROC feed the host-safety gate, so they are honoured ONLY with
# JEV_TEST=1. Every numeric knob (MAX_CPU_PSI, MAX_MEM_PSI, MAX_LOAD_PER_CPU, HARD_MEM_PSI, MAX_BUSY_SKIPS, TRIGGER_N, WEEKLY_SAMPLE)
# is validated strictly at the start of --run (rc 2 on a bad value, never a silent default). The busy_skips read-modify-write is
# serialised by flock on $JEV_STATE_DIR/calibration-schedule.lock; a calibrator already running (rc 75) is a logged skip, not a failure.
#
# Safety (§12): only `systemctl --user` is ever called; no system units, no linger, no reboot/suspend. Idempotent:
# unchanged unit files are not rewritten and trigger no daemon-reload. Only files carrying our marker line are removed.
# Host-load gate (--run): a BUSY host is skipped with exit 0 (logged to $JEV_STATE_DIR/calibration-schedule.log) when cpu PSI some avg10
# > JEV_CALIBRATE_MAX_CPU_PSI (default 10), memory PSI some avg10 > JEV_CALIBRATE_MAX_MEM_PSI (default 5) or the 1-min
# load average > JEV_CALIBRATE_MAX_LOAD_PER_CPU (default 0.7) x nproc. Unusable inputs (round 10, operator decision 2026-12-16,
# docs/findings/jev_scheduler_unreadable_psi_policy.md): an input is usable only when it yields a plain number (a missing file, a
# directory, an empty file, text without 'some avg10=<number>', 'avg10=abc' are all unusable). Every unusable input is logged and
# printed (psi-unreadable / loadavg-unreadable). An unusable MEMORY PSI fails CLOSED: the run is refused with exit 2 (operator decision
# 2026-12-16: the oneshot unit turns "failed", visibly; every other skip stays exit 0), log reason=fail-closed-memory-ceiling, on every
# path including the forced starvation-bound window; an unusable CPU PSI or load average is logged and the run continues without that
# check.
# Starvation bound: a busy window that HAD work (trigger over threshold, stale inputs, daily/weekly) increments busy_skips in
# $JEV_STATE_DIR/calibration-schedule.state.json; at JEV_CALIBRATE_MAX_BUSY_SKIPS (default 16, integer >= 1) the window runs
# anyway, low priority (nice 19, idle IO, JEV_CALIBRATE_PARALLEL=1). Memory PSI above JEV_CALIBRATE_HARD_MEM_PSI (default 20)
# is never overridden and needs no other busy verdict: it holds even when MAX_MEM_PSI is set above it. A run that really happened (calibrator rc 0 or 1) resets the counter, under the schedule lock; rc 75 (another
# run in progress), rc 2 and a crash do not.
# Env (names only): JEV_STATE_DIR, JEV_SYSTEMD_USER_DIR (default ${XDG_CONFIG_HOME:-~/.config}/systemd/user),
#   JEV_SYSTEMCTL (default systemctl), JEV_PSI_CPU_FILE / JEV_PSI_MEM_FILE / JEV_LOADAVG_FILE (default /proc/...), JEV_NPROC.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_decide.sh
. "$HERE/lib_decide.sh"
# shellcheck source=lib_calibrate_rows.sh
. "$HERE/lib_calibrate_rows.sh"
STATE="$(jev_state_dir)"
UDIR="${JEV_SYSTEMD_USER_DIR:-${XDG_CONFIG_HOME:-$(jev_home)/.config}/systemd/user}"
SYSTEMCTL="${JEV_SYSTEMCTL:-systemctl}"
MARK="# managed-by: jev-calibrate-schedule.sh"
TIMERS="jev-calibrate.timer jev-calibrate-weekly.timer jev-calibrate-trigger.timer jev-calibrate-stale.timer"
UNITS="jev-calibrate.service jev-calibrate.timer jev-calibrate-weekly.service jev-calibrate-weekly.timer jev-calibrate-trigger.service jev-calibrate-trigger.timer jev-calibrate-stale.service jev-calibrate-stale.timer"

unit_text() { # unit_text <unit> — the template scripts/jev/systemd/<unit>.in with @SELF_DIR@ replaced
  local t="$HERE/systemd/$1.in"
  [ -f "$t" ] || return 1
  sed "s#@SELF_DIR@#$HERE#g" "$t"
}

log() { mkdir -p "$STATE"; printf '%s %s\n' "$(date +%s)" "$*" >> "$STATE/calibration-schedule.log"; }

seam() { # seam <ENV_NAME> <default> — a host-input seam is honoured only in test mode
  local n="$1"; if [ "${JEV_TEST:-}" = 1 ] && [ -n "${!n+x}" ]; then printf '%s' "${!n}"; else printf '%s' "$2"; fi
}
num_or_empty() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]] && printf '%s' "$1"; return 0; }   # a plain number, or nothing: one rule for all three inputs
psi_avg10() { # psi_avg10 <file> -> the 'some' avg10 number, or empty when the file is unusable (round 10: no stderr, numbers only)
  local v
  [ -r "$1" ] || return 0
  v="$(awk '$1=="some"{for(i=2;i<=NF;i++) if($i ~ /^avg10=/){sub("avg10=","",$i); print $i; exit}}' "$1" 2>/dev/null || true)"
  num_or_empty "$v"
}
loadavg_1() { # loadavg_1 <file> -> the 1-minute load average, or empty when the file is unusable
  local v
  [ -r "$1" ] || return 0
  v="$(awk '{print $1; exit}' "$1" 2>/dev/null || true)"
  num_or_empty "$v"
}
over() { awk -v a="$1" -v b="$2" 'BEGIN{exit !(a+0 > b+0)}'; }
CPU_V=""; MEM_V=""; LOAD_V=""
read_host_inputs() { # read each input ONCE per run (round 10): the note, the refusal, the busy check and the hard ceiling all see the same numbers
  CPU_V="$(psi_avg10 "$(seam JEV_PSI_CPU_FILE /proc/pressure/cpu)")"
  MEM_V="$(psi_avg10 "$(seam JEV_PSI_MEM_FILE /proc/pressure/memory)")"
  LOAD_V="$(loadavg_1 "$(seam JEV_LOADAVG_FILE /proc/loadavg)")"
}
host_busy() { # prints the reason and returns 0 when the host is too loaded for calibration (an unusable input does not apply)
  local np
  if [ -n "$CPU_V" ] && over "$CPU_V" "$MAX_CPU_PSI"; then echo "cpu-psi-avg10=$CPU_V"; return 0; fi
  if [ -n "$MEM_V" ] && over "$MEM_V" "$MAX_MEM_PSI"; then echo "mem-psi-avg10=$MEM_V"; return 0; fi
  np="$(seam JEV_NPROC "$(nproc 2>/dev/null || echo 1)")"
  if [ -n "$LOAD_V" ] && over "$LOAD_V" "$(awk -v n="$np" -v f="$MAX_LOAD_PER_CPU" 'BEGIN{print n*f}')"; then echo "load1=$LOAD_V nproc=$np"; return 0; fi
  return 1
}

# note_unreadable_inputs — one line per unusable host-load input, to the scheduler log and to stdout, naming the input (rounds 9-10). It
# runs on EVERY path (quiet, busy-skip, forced) and before the verdict, so the line never depends on the verdict. An input is unusable when
# the gate itself would get no number from it (the same read host_busy uses, §11.4.201). A usable input prints nothing. "kind" is do_run's.
# What the consequence is differs by input (operator decision 2026-12-16): the memory input fails the run CLOSED (do_run refuses), the
# cpu and load inputs just do not apply.
note_unreadable_inputs() {
  if [ -z "$CPU_V" ]; then _note_unreadable psi-unreadable "cpu pressure file $(seam JEV_PSI_CPU_FILE /proc/pressure/cpu)" "the cpu-busy check does not apply; the run continues"; fi
  if [ -z "$MEM_V" ]; then _note_unreadable psi-unreadable "memory pressure file $(seam JEV_PSI_MEM_FILE /proc/pressure/memory)" "neither the memory-busy check nor the hard memory ceiling can apply, so the run is refused (fail closed)"; fi
  if [ -z "$LOAD_V" ]; then _note_unreadable loadavg-unreadable "load average file $(seam JEV_LOADAVG_FILE /proc/loadavg)" "the load check does not apply; the run continues"; fi
}
_note_unreadable() { # _note_unreadable <tag> <what> <consequence>
  log "warn kind=$kind $1($2) cannot be used: $3"
  echo "jev-calibrate-schedule: $1: $2 cannot be read or has no number: $3"
}

new_samples() { # count of calibratable sample rows newer than the status watermark (ONE selection: lib_calibrate_rows.sh, shared with the calibrator)
  local f="$STATE/calibration-samples.jsonl" wm=0
  [ -s "$f" ] || { echo 0; return; }
  [ -f "$STATE/jev-calibration-status.json" ] && wm="$(jq -r '.samples_watermark_ts // 0' "$STATE/jev-calibration-status.json" 2>/dev/null || echo 0)"
  jev_cal_new_count "$f" "${wm:-0}"
}

# Starvation bound (2026-12-09). Forensic FACT: on a host whose load stays above the gate all day the scheduler skipped every
# window (03:00-14:20 continuous host-busy skips) and calibration starved forever. Busy windows THAT HAD WORK are counted in
# $STATE/calibration-schedule.state.json; after JEV_CALIBRATE_MAX_BUSY_SKIPS (consumer DATA, default 16 = 4 h of 15-min
# trigger windows) the next busy window runs anyway as a LOW-PRIORITY run: serial labelling (JEV_CALIBRATE_PARALLEL=1),
# nice 19 and the idle IO class, on top of the units' own CPUSchedulingPolicy=idle. CPU contention is harmless to an
# idle-class job; MEMORY pressure is not: memory PSI some avg10 above JEV_CALIBRATE_HARD_MEM_PSI (default 20) is a hard
# ceiling that no starvation count overrides (§12.6). A run that really happened (rc 0 or 1) resets it, under the schedule lock.
SCHED_STATE="$STATE/calibration-schedule.state.json"
skips_get() { jq -r '.busy_skips // 0' "$SCHED_STATE" 2>/dev/null | grep -E '^[0-9]+$' || echo 0; }
SCHED_LOCK="$STATE/calibration-schedule.lock"
# rmw_pause — TEST SEAM (JEV_TEST=1 only, round 3 T2): JEV_SCHED_RMW_DELAY_S widens the read-modify-write window inside the lock so a
# lost update is deterministic when the lock is missing; it drops a marker first so a test can start a competitor inside the window.
rmw_pause() { [ -n "${RMW_DELAY:-}" ] || return 0; : > "$STATE/calibration-schedule.rmw.$BASHPID"; sleep "$RMW_DELAY"; rm -f -- "$STATE/calibration-schedule.rmw.$BASHPID"; }
skips_incr() { # skips_incr -> prints the new busy_skips; the read-modify-write is serialised (two timers can fire together).
  # Round 6 (F-I): it runs in a command substitution, where set -e does not apply, so a failing write must fail it EXPLICITLY;
  # before, a busy_skips that could not be written was still printed and counted (the starvation bound saw a count never stored).
  ( mkdir -p "$STATE"; exec 8>>"$SCHED_LOCK"; flock -w 30 8 || exit 1; n=$(( $(skips_get) + 1 )); rmw_pause; skips_put "$n" || exit 1; printf '%s' "$n" )
}
skips_reset() { # skips_reset — busy_skips back to 0, under the SAME lock (round 3, S3): an unlocked reset racing an increment is lost
  ( mkdir -p "$STATE"; exec 8>>"$SCHED_LOCK"; flock -w 30 8 || exit 1; skips_put 0 )
}
skips_put() { mkdir -p "$STATE"; jq -cn --argjson n "$1" --argjson ts "$(date +%s)" '{version:1, busy_skips:$n, updated_ts:$ts}' | jev_write_atomic "$SCHED_STATE"; }

sched_uint() { # sched_uint <NAME> <default> <min> <max> — strict plain integer; unset = default; set-but-invalid = refusal
  local n="$1" d="$2" lo="$3" hi="$4" v; v="${!n-$d}"
  if [[ "$v" =~ ^(0|[1-9][0-9]{0,8})$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ]; then printf '%s' "$v"; return 0; fi
  echo "jev-calibrate-schedule: $n must be a plain integer in $lo..$hi (got '$v')" >&2; return 2
}
sched_num() {
  local n="$1" d="$2" lo="$3" hi="$4" v; v="${!n-$d}"
  if [[ "$v" =~ ^(0|[1-9][0-9]{0,5})(\.[0-9]{1,6})?$ ]] && awk -v v="$v" -v a="$lo" -v b="$hi" 'BEGIN{exit !(v+0 >= a+0 && v+0 <= b+0)}'; then printf '%s' "$v"; return 0; fi
  echo "jev-calibrate-schedule: $n must be a plain number in $lo..$hi (got '$v')" >&2; return 2
}
do_run() {
  local kind="$1" reason n cur rec trig args=(--now) stale_note="" forced=0 hard cnt mem
  case "$kind" in daily|weekly|trigger|stale) ;; *) echo "jev-calibrate-schedule: unknown run kind: $kind" >&2; exit 2 ;; esac
  command -v flock >/dev/null 2>&1 || { echo "jev-calibrate-schedule: flock (util-linux) is required; cannot determine" >&2; exit 2; }
  local MAX_SKIPS HARD_MEM
  MAX_SKIPS="$(sched_uint JEV_CALIBRATE_MAX_BUSY_SKIPS 16 1 1000000)" || exit 2   # a starvation bound must exist
  HARD_MEM="$(sched_num JEV_CALIBRATE_HARD_MEM_PSI 20 0 100)" || exit 2
  MAX_CPU_PSI="$(sched_num JEV_CALIBRATE_MAX_CPU_PSI 10 0 100)" || exit 2
  MAX_MEM_PSI="$(sched_num JEV_CALIBRATE_MAX_MEM_PSI 5 0 100)" || exit 2
  MAX_LOAD_PER_CPU="$(sched_num JEV_CALIBRATE_MAX_LOAD_PER_CPU 0.7 0 1000)" || exit 2
  trig="$(sched_uint JEV_CALIBRATE_TRIGGER_N 200 1 1000000000)" || exit 2
  WEEKLY_SAMPLE="$(sched_uint JEV_CALIBRATE_WEEKLY_SAMPLE 200 1 1000000000)" || exit 2
  if [ "${JEV_TEST:-}" = 1 ] && [ -n "${JEV_NPROC+x}" ]; then sched_uint JEV_NPROC 1 1 1000000 >/dev/null || exit 2; fi
  RMW_DELAY=""; if [ "${JEV_TEST:-}" = 1 ] && [ -n "${JEV_SCHED_RMW_DELAY_S+x}" ]; then RMW_DELAY="$(sched_num JEV_SCHED_RMW_DELAY_S 0 0 60)" || exit 2; fi
  # WORK-CHECK-BEFORE-BUSY: decide whether there is anything to do first, so only a busy window that HAD work counts
  if [ "$kind" = trigger ]; then
    n="$(new_samples)"
    if [ "${n:-0}" -lt "$trig" ]; then log "skip kind=trigger reason=below-threshold(new=$n<$trig)"; echo "jev-calibrate-schedule: $n new samples < $trig"; exit 0; fi
  fi
  if [ "$kind" = stale ]; then
    # §11.4.285: a constitution update or a decision-model version change invalidates a calibration. The calibrator
    # records what it was earned against (inputs_fingerprint); when the live value differs - or nothing has ever been
    # calibrated - the run happens even with ZERO new decision rows. An unchanged fingerprint SKIPS (a recalibration
    # nobody needed is noise, and this is the guard that keeps the trigger honest in both directions).
    cur="$(jev_inputs_fingerprint)"
    rec="$(jq -r '.inputs_fingerprint // ""' "$STATE/jev-calibration-status.json" 2>/dev/null || true)"
    if [ -n "$rec" ] && [ "$rec" = "$cur" ]; then
      log "skip kind=stale reason=inputs-unchanged($cur)"
      echo "jev-calibrate-schedule: inputs-unchanged ($cur); no recalibration needed"
      exit 0
    fi
    stale_note="inputs-changed(was=${rec:-none} now=$cur)"
  fi
  read_host_inputs
  note_unreadable_inputs
  # FAIL CLOSED on the memory ceiling (operator decision 2026-12-16): with no usable memory number neither the busy check nor the hard
  # ceiling can apply, so heavy work is not started, on any path; the forced starvation-bound window cannot override it (like the ceiling).
  if [ -z "$MEM_V" ]; then
    log "skip kind=$kind reason=fail-closed-memory-ceiling(the memory pressure input is unusable; psi-unreadable above)"
    echo "jev-calibrate-schedule: skipped (memory pressure cannot be measured: fail closed; the starvation bound never overrides this)"; exit 2
  fi
  # O3 (2026-12-16): the hard ceiling is judged on its own, NOT only inside the busy branch - MAX_MEM_PSI may be configured above
  # HARD_MEM_PSI, and a value between the two used to run as if the host were quiet.
  hard=0; mem="$MEM_V"
  if over "$mem" "$HARD_MEM"; then hard=1; fi
  reason="$(host_busy)" || { reason=""; [ "$hard" = 0 ] || reason="mem-psi-avg10=$mem"; }
  if [ -n "$reason" ]; then
    cnt="$(skips_incr)" || { echo "jev-calibrate-schedule: could not take the schedule state lock or write busy_skips; cannot determine" >&2; exit 2; }
    if [ "$hard" = 1 ]; then
      log "skip kind=$kind reason=host-busy($reason) hard-mem-ceiling(mem-psi-avg10=$mem>$HARD_MEM) busy_skips=$cnt/$MAX_SKIPS"
      echo "jev-calibrate-schedule: skipped ($reason; memory pressure above the hard ceiling $HARD_MEM is never overridden)"; exit 0
    fi
    if [ "$cnt" -ge "$MAX_SKIPS" ]; then
      forced=1; log "run kind=$kind reason=starvation-bound(busy_skips=$cnt>=$MAX_SKIPS; $reason) low-priority serial"
    else
      log "skip kind=$kind reason=host-busy($reason) busy_skips=$cnt/$MAX_SKIPS"; echo "jev-calibrate-schedule: skipped ($reason; busy window $cnt of $MAX_SKIPS before a forced low-priority run)"; exit 0
    fi
  fi
  [ -z "$stale_note" ] || log "run kind=stale reason=$stale_note"
  [ "$kind" != weekly ] || args+=(--sample "$WEEKLY_SAMPLE")
  log "run kind=$kind"
  local rc=0
  if [ "$forced" = 1 ]; then
    local lowprio=(nice -n 19); command -v ionice >/dev/null 2>&1 && lowprio+=(ionice -c3)
    JEV_CALIBRATE_PARALLEL=1 "${lowprio[@]}" bash "$HERE/jev-calibrate.sh" "${args[@]}" || rc=$?
  else
    bash "$HERE/jev-calibrate.sh" "${args[@]}" || rc=$?
  fi
  log "done kind=$kind rc=$rc"
  # round 3, S3: the starvation counter is reset only AFTER a run that really happened (the calibrator produced an outcome: rc 0
  # report, rc 1 nothing calibratable) and under the schedule lock. rc 75 (another run holds the lock: nothing ran), rc 2 (refused
  # before labelling) and a crash (any other rc) leave the counter as it is, so a window that never ran never relieves starvation.
  case "$rc" in
    0|1) skips_reset || { log "warn kind=$kind could-not-reset-busy_skips(schedule lock not taken in 30 s, or the state file not written)"; echo "jev-calibrate-schedule: could not take the schedule state lock or write busy_skips to reset it" >&2; } ;;
  esac
  # rc 75 = another calibration run holds the run lock: an honest skip, not a failed unit
  if [ "$rc" -eq 75 ]; then echo "jev-calibrate-schedule: another calibration run is in progress; skipped"; exit 0; fi
  # rc 1 = nothing calibratable: an honest outcome, not a failed unit
  [ "$rc" -eq 1 ] && exit 0
  exit "$rc"
}

sctl() { "$SYSTEMCTL" --user "$@"; }   # the ONLY systemctl entry: always --user

do_install() { # do_install <apply 0|1>
  local apply="$1" u changed=0 target
  for u in $UNITS; do
    target="$UDIR/$u"
    if [ -f "$target" ] && [ "$(unit_text "$u")" = "$(cat "$target")" ]; then echo "unchanged: $target"; continue; fi
    changed=1
    if [ "$apply" = 1 ]; then
      mkdir -p "$UDIR"; unit_text "$u" | jev_write_atomic "$target"; echo "wrote: $target"
    else echo "would write: $target"; fi
  done
  if [ "$apply" = 1 ]; then
    [ "$changed" = 0 ] || sctl daemon-reload
    for u in $TIMERS; do sctl enable --now "$u"; done
    echo "enabled (user manager): $TIMERS"
  else
    echo "(dry-run: nothing written; re-run with --apply)"
  fi
}

do_uninstall() { # do_uninstall <apply>
  local apply="$1" u t
  for u in $UNITS; do
    t="$UDIR/$u"; [ -f "$t" ] || continue
    if ! grep -qxF "$MARK" "$t"; then echo "refusing: $t is not managed by this script"; continue; fi
    if [ "$apply" = 1 ]; then
      # round 8 (class sweep): a failed disable used to be swallowed with `|| true` while the unit file was removed and "removed:" printed,
      # so a timer that was still active looked uninstalled. Disabling can fail for a harmless reason (the unit was never loaded), so
      # the exit status stays as it was, but the failure is said, with the command that finishes the job.
      case "$u" in *.timer) sctl disable --now "$u" || echo "jev-calibrate-schedule: warning: could not disable $u; its unit file is removed anyway - if the timer is still active run: systemctl --user disable --now $u" >&2 ;; esac
      rm -f -- "${UDIR:?}/$u"; echo "removed: $t"
    else echo "would remove: $t"; fi
  done
  [ "$apply" = 0 ] || sctl daemon-reload
  [ "$apply" = 1 ] || echo "(dry-run: nothing removed; re-run with --apply)"
}

MODE=install; APPLY=0; RUNKIND=""
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1; shift ;;
    --uninstall) MODE=uninstall; shift ;;
    --status) MODE=status; shift ;;
    --run) [ $# -ge 2 ] || { echo "jev-calibrate-schedule: --run needs daily|weekly|trigger|stale" >&2; exit 2; }; MODE=run; RUNKIND="$2"; shift 2 ;;
    --print-fingerprint) MODE=printfp; shift ;;
    --help|-h) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;;
    *) echo "jev-calibrate-schedule: unknown argument: $1" >&2; exit 2 ;;
  esac
done
command -v jq >/dev/null 2>&1 || { echo "jev-calibrate-schedule: jq is required" >&2; exit 2; }
case "$MODE" in
  install) do_install "$APPLY" ;;
  uninstall) do_uninstall "$APPLY" ;;
  run) do_run "$RUNKIND" ;;
  printfp) jev_inputs_fingerprint; echo ;;
  status) for u in $UNITS; do [ -f "$UDIR/$u" ] && echo "installed: $u" || echo "absent: $u"; done ;;
esac
