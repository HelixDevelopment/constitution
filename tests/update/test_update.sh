#!/usr/bin/env bash
# tests/update/test_update.sh — scenario suite for scripts/update.sh. Usage: test_update.sh [scenario…]
# (no argument = every scenario). Exit 0 all passed · 1 a check failed.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; T_NAME=update-scenarios
. "$HERE/common.inc"; . "$HERE/scenarios.inc"
set +e
if [ $# -gt 0 ]; then list="$*"; else list="$SCENARIOS_CORE"; fi
for s in $list; do run_scenario "$s"; done
finish
