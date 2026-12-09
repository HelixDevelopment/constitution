#!/bin/sh
# CON-078 evidence: with a caller-supplied live count the worker pgrep pattern is
# never consulted; without one it is. Carrier proof: the pattern is set to
# something that MATCHES this very shell (`sleep`), so the pgrep path cannot
# return 0 while the supplier path is unaffected.
set -u
C=/home/USER/Projects/constitution
HSS=$(mktemp -d /tmp/c78.XXXXXX)/hss.sh
printf 'host_safe_parallel_jobs() { echo 4; }\nHOST_SAFETY_BUDGET_GB=99\n' > "$HSS"
export HOST_SAFETY_LIB="$HSS"
export MT_HOST_BUDGET_BUILD_PGREP_PATTERN="QXZZ_NOMATCH_BUILD_TOKEN"
export MT_HOST_BUDGET_WORKER_PGREP_PATTERN="sleep"   # matches live processes on purpose
sleep 60 & SP=$!
sleep 1
echo "control needle: live processes matching the worker pattern = $(pgrep -fc 'sleep' 2>/dev/null || echo 0) (must be >= 1)"
sh -c '. "$1"; mt_host_budget_can_spawn 0 >/dev/null 2>&1; echo "caller-supplied count 0 -> rc=$?"' _ "$C/scripts/multitrack/multitrack_host_budget.sh"
sh -c '. "$1"; mt_host_budget_can_spawn >/dev/null 2>&1; echo "no count (pgrep path)  -> rc=$?"' _ "$C/scripts/multitrack/multitrack_host_budget.sh"
kill "$SP" 2>/dev/null || true
