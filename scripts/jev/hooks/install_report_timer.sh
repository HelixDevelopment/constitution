#!/usr/bin/env bash
# install_report_timer.sh — install the daily jev-report systemd --user timer (J-05). DRY-RUN BY DEFAULT.
#   install_report_timer.sh            print what would be written/run, change nothing
#   install_report_timer.sh --apply    write ~/.config/systemd/user/jev-report.{service,timer}, daemon-reload, enable --now the timer
# JEV_INSTALL_NO_SYSTEMCTL=1 writes the units but skips every systemctl call. Never touches system-level units. Hook wiring
# (settings-hooks.json.tmpl) is a template only and is never auto-installed.
# Exit codes: 0 ok; 1 a step failed; 2 usage.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; JEV_DIR="$(cd "$HERE/.." && pwd)"
APPLY=0
while [ $# -gt 0 ]; do
  case "$1" in --apply) APPLY=1 ;; --help|-h) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;; *) echo "install_report_timer: unknown argument: $1" >&2; exit 2 ;; esac
  shift
done
UDIR="${HOME:?}/.config/systemd/user"
render() { sed "s|@JEV_REPORT_SCRIPT@|$JEV_DIR/jev-report.sh|g" "$HERE/$1"; }
if [ "$APPLY" = 0 ]; then
  echo "install_report_timer: dry-run (nothing changed). Would write:"
  echo "  $UDIR/jev-report.service (ExecStart: $JEV_DIR/jev-report.sh)"
  echo "  $UDIR/jev-report.timer (OnCalendar=daily)"
  echo "  then: systemctl --user daemon-reload && systemctl --user enable --now jev-report.timer"
  echo "Re-run with --apply to install."
  exit 0
fi
mkdir -p "$UDIR" || exit 1
render jev-report.service.tmpl > "$UDIR/jev-report.service" || exit 1
render jev-report.timer.tmpl > "$UDIR/jev-report.timer" || exit 1
echo "install_report_timer: wrote $UDIR/jev-report.service and jev-report.timer"
if [ "${JEV_INSTALL_NO_SYSTEMCTL:-0}" = 1 ]; then echo "install_report_timer: systemctl skipped (JEV_INSTALL_NO_SYSTEMCTL=1)"; exit 0; fi
command -v systemctl >/dev/null 2>&1 || { echo "install_report_timer: systemctl absent; units written, enable manually" >&2; exit 1; }
systemctl --user daemon-reload && systemctl --user enable --now jev-report.timer || { echo "install_report_timer: systemctl --user step failed" >&2; exit 1; }
echo "install_report_timer: timer enabled"
