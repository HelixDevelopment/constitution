#!/bin/bash
# run_logged.sh <log> <title> <cmd...> - run one command in the worktree under nice -n 10 with a header and a footer.
# The exit status is captured on its own line straight after the command (no pipe), so the footer is the command's own.
set -u
log="${1:?log}"; title="${2:?title}"; shift 2
wt=/mnt/DATA7TB/claude-tmp/wt-dynamic-limits
{
  echo "# $title start $(date -u +%FT%TZ) head $(git -C "$wt" rev-parse --short HEAD) dirty=$(git -C "$wt" status --porcelain | wc -l) load $(cat /proc/loadavg)"
} > "$log"
( cd "$wt" && nice -n 10 "$@" ) >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -u +%FT%TZ) load $(cut -d' ' -f1-3 /proc/loadavg)" >> "$log"
exit "$rc"
