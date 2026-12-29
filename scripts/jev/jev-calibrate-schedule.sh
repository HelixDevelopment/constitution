#!/usr/bin/env bash
# jev-calibrate-schedule.sh — scheduler for jev-calibrate.sh (§11.4.285; J-04, 2026-12-01).
#
# Installs/uninstalls three systemd --user timer units and runs the gated calibration they trigger:
#   jev-calibrate.timer          daily        (low CPU/IO priority, host-load gated)
#   jev-calibrate-weekly.timer   weekly       full recalibration (larger sample, JEV_CALIBRATE_WEEKLY_SAMPLE, default 200)
#   jev-calibrate-trigger.timer  every 15 min runs calibration only when >= JEV_CALIBRATE_TRIGGER_N (default 200) NEW
#                                calibratable rows exist in calibration-samples.jsonl since the last run
#                                (watermark: samples_watermark_ts in jev-calibration-status.json)
# Manual `jev-calibrate.sh --now` is unchanged and independent.
#
# Usage:
#   jev-calibrate-schedule.sh                 dry-run (default): print the units that would be installed, change nothing
#   jev-calibrate-schedule.sh --apply         write units to the systemd USER dir, daemon-reload, enable --now the 3 timers
#   jev-calibrate-schedule.sh --uninstall [--apply]   dry-run by default; with --apply disable + remove ONLY our units
#   jev-calibrate-schedule.sh --status        show whether units are installed
#   jev-calibrate-schedule.sh --run daily|weekly|trigger   (what the services execute) host-load gate, then jev-calibrate.sh --now
#
# Safety (§12): only `systemctl --user` is ever called; no system units, no linger, no reboot/suspend. Idempotent:
# unchanged unit files are not rewritten and trigger no daemon-reload. Only files carrying our marker line are removed.
# Host-load gate (--run): skipped with exit 0 (logged to $JEV_STATE_DIR/calibration-schedule.log) when cpu PSI some avg10
# > JEV_CALIBRATE_MAX_CPU_PSI (default 10), memory PSI some avg10 > JEV_CALIBRATE_MAX_MEM_PSI (default 5) or the 1-min
# load average > JEV_CALIBRATE_MAX_LOAD_PER_CPU (default 0.7) x nproc. An unreadable signal does not block (a missing PSI
# file means no PSI on this kernel); the gate reports what it read.
# Env (names only): JEV_STATE_DIR, JEV_SYSTEMD_USER_DIR (default ${XDG_CONFIG_HOME:-~/.config}/systemd/user),
#   JEV_CALIBRATE_FAILED_BACKOFF_S (default 21600: trigger and stale runs wait this long after a labeler-failed run),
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

psi_avg10() { # psi_avg10 <file> -> the 'some' avg10 number, or empty when unreadable
  [ -r "$1" ] || return 0
  awk '$1=="some"{for(i=2;i<=NF;i++) if($i ~ /^avg10=/){sub("avg10=","",$i); print $i; exit}}' "$1"
}
over() { awk -v a="$1" -v b="$2" 'BEGIN{exit !(a+0 > b+0)}'; }
host_busy() { # prints the reason and returns 0 when the host is too loaded for calibration
  local cpu mem load np maxl
  cpu="$(psi_avg10 "${JEV_PSI_CPU_FILE:-/proc/pressure/cpu}")"
  mem="$(psi_avg10 "${JEV_PSI_MEM_FILE:-/proc/pressure/memory}")"
  if [ -n "$cpu" ] && over "$cpu" "${JEV_CALIBRATE_MAX_CPU_PSI:-10}"; then echo "cpu-psi-avg10=$cpu"; return 0; fi
  if [ -n "$mem" ] && over "$mem" "${JEV_CALIBRATE_MAX_MEM_PSI:-5}"; then echo "mem-psi-avg10=$mem"; return 0; fi
  load="$(awk '{print $1}' "${JEV_LOADAVG_FILE:-/proc/loadavg}" 2>/dev/null || true)"
  np="${JEV_NPROC:-$(nproc 2>/dev/null || echo 1)}"
  if [ -n "$load" ] && over "$load" "$(awk -v n="$np" -v f="${JEV_CALIBRATE_MAX_LOAD_PER_CPU:-0.7}" 'BEGIN{print n*f}')"; then echo "load1=$load nproc=$np"; return 0; fi
  return 1
}

new_samples() { # count of calibratable sample rows newer than the status watermark (ONE selection: lib_calibrate_rows.sh, shared with the calibrator)
  local f="$STATE/calibration-samples.jsonl" wm=0
  [ -s "$f" ] || { echo 0; return; }
  [ -f "$STATE/jev-calibration-status.json" ] && wm="$(jq -r '.samples_watermark_ts // 0' "$STATE/jev-calibration-status.json" 2>/dev/null || echo 0)"
  jev_cal_new_count "$f" "${wm:-0}"
}

do_run() {
  local kind="$1" reason n cur rec trig="${JEV_CALIBRATE_TRIGGER_N:-200}" args=(--now)
  case "$kind" in daily|weekly|trigger|stale) ;; *) echo "jev-calibrate-schedule: unknown run kind: $kind" >&2; exit 2 ;; esac
  if reason="$(host_busy)"; then log "skip kind=$kind reason=host-busy($reason)"; echo "jev-calibrate-schedule: skipped ($reason)"; exit 0; fi
  # Back-off after labeler-failed (PR 168 review F1): the failed run keeps the sample watermark and the inputs fingerprint, so the
  # sample-size and stale triggers would otherwise fire on EVERY tick while the labeler is down. Trigger and stale runs wait
  # JEV_CALIBRATE_FAILED_BACKOFF_S (default 21600 = 6 h) after the failed run; the daily and weekly runs still retry.
  if [ "$kind" = trigger ] || [ "$kind" = stale ]; then
    local bo="${JEV_CALIBRATE_FAILED_BACKOFF_S:-21600}" lr lts now_s="${JEV_NOW_EPOCH:-$(date +%s)}"
    case "$bo" in ''|*[!0-9]*) bo=21600 ;; esac
    lr="$(jq -r '.result // ""' "$STATE/jev-calibration-status.json" 2>/dev/null || true)"
    lts="$(jq -r '.last_run_ts // 0' "$STATE/jev-calibration-status.json" 2>/dev/null || echo 0)"
    case "$lts" in ''|*[!0-9]*) lts=0 ;; esac
    if [ "$lr" = labeler-failed ] && [ $((now_s - lts)) -lt "$bo" ]; then
      log "skip kind=$kind reason=labeler-failed-backoff(last_run_ts=$lts<${bo}s)"
      echo "jev-calibrate-schedule: last run was labeler-failed; $kind runs wait ${bo}s (daily and weekly runs still retry)"
      exit 0
    fi
  fi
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
    log "run kind=stale reason=inputs-changed(was=${rec:-none} now=$cur)"
  fi
  [ "$kind" != weekly ] || args+=(--sample "${JEV_CALIBRATE_WEEKLY_SAMPLE:-200}")
  log "run kind=$kind"
  local rc=0
  bash "$HERE/jev-calibrate.sh" "${args[@]}" || rc=$?
  log "done kind=$kind rc=$rc"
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
      case "$u" in *.timer) sctl disable --now "$u" || true ;; esac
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
