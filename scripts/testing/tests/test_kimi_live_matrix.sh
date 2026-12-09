#!/usr/bin/env bash
# Test runner for the structural Kimi matrix harness (scripts/testing/kimi_matrix/).
#
# Tier A (pure + recorded-runner tests) runs INSIDE an outer bubblewrap sandbox: no network, a cleared
# environment, and the account home MASKED by a scratch directory whose kimi path is a TRAP binary that logs
# any invocation. A control needle first proves the trap log is writable from inside; afterwards the trap log
# must hold only that needle line. HOME is never set by this script (the sandbox simply drops it).
# Tier B (KM_TIER_B=1) runs real bwrap with FAKE kimi binaries only. Nested bwrap is impossible on hosts that
# restrict unprivileged user namespaces, so tier B runs outside the outer sandbox; its tests only ever pass
# --bin <fake> (no test targets the account's kimi), and the inner sandbox has no network and a read-only
# host view.
# Usage: test_kimi_live_matrix.sh [TREE]   (TREE defaults to this checkout; the mutation runner passes a copy)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE="${1:-$(cd "$HERE/../../.." && pwd)}"
TT="$TREE/scripts/testing"
[ -f "$TT/kimi_matrix/cli.py" ] || { echo "RED: harness package missing under $TT"; exit 1; }
command -v bwrap >/dev/null || { echo "BLIND: bwrap not installed"; exit 2; }
ACCT="$(getent passwd "$(id -u)" | cut -d: -f6)"; : "${ACCT:?}"
T="$(mktemp -d)"; : "${T:?}"
TB_ROOTS=()  # R2-13: every tier-B scratch root is made here and removed here, even when a test run is killed
cleanup() {
  local d
  for d in "${TB_ROOTS[@]}"; do
    case "${d:?}" in */kmtbroot.*) rm -rf -- "${d:?}" ;; esac
  done
  rm -rf -- "${T:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
mkdir -p "$T/home/.kimi-code/bin"
printf '#!/bin/sh\necho "TRAP $*" >>"%s/trap.log"\nexit 97\n' "$ACCT" >"$T/home/.kimi-code/bin/kimi"
chmod +x "$T/home/.kimi-code/bin/kimi"
: >"$T/home/trap.log"

outer() {  # outer sandbox: account home masked by the trap home, no network, cleared env
  bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --bind "$T/home" "$ACCT" \
    --unshare-net --unshare-pid --die-with-parent --clearenv \
    --setenv PATH /usr/local/bin:/usr/bin:/bin --setenv TMPDIR /tmp --setenv LANG C.UTF-8 \
    --setenv PYTHONDONTWRITEBYTECODE 1 --chdir "$TT" "$@"
}

# control needles: the trap is reachable and its log writable from inside; the outer sandbox has no network
outer "$ACCT/.kimi-code/bin/kimi" needle >/dev/null 2>&1
NEEDLE=$(grep -c '^TRAP needle$' "$T/home/trap.log")
[ "$NEEDLE" = 1 ] || { echo "BLIND: trap control needle not observed (count=$NEEDLE)"; exit 2; }
IFACES=$(outer sh -c 'tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " " | sort | tr "\n" ,')
[ "$IFACES" = "lo," ] || { echo "BLIND: outer sandbox has a network ($IFACES)"; exit 2; }

RC=0
echo "== tier A (outer sandbox: no network, account home = trap)"
outer python3 -m unittest tests.test_kimi_matrix_oracles tests.test_kimi_matrix_collect tests.test_kimi_matrix_cli \
  >"$T/tierA.out" 2>&1 || RC=1
grep -E '^(Ran|OK|FAILED)' "$T/tierA.out"
TRAPS=$(grep -vc '^TRAP needle$' "$T/home/trap.log")
echo "   trap invocations other than the needle: $TRAPS"
[ "$TRAPS" = 0 ] || { echo "FAIL: a test reached the account kimi path"; RC=1; }
[ "$RC" = 0 ] || grep -E '^(FAIL|ERROR):' "$T/tierA.out" | head -20

if [ "$RC" != 0 ]; then
  echo "== tier B skipped: tier A failed (a failed run is never extended into the real sandbox)"
elif [ "${KM_SKIP_TIER_B:-0}" != 1 ]; then
  # F11: tier B runs twice, under the inherited TMPDIR and under TMPDIR=/tmp, so no test depends on where the
  # scratch lives (a fixture under /tmp must still be reachable inside the sandbox, which mounts its own /tmp).
  # The host-socket needle needs a directory outside /tmp (the sandbox mounts its own /tmp); it is a mktemp
  # directory under $T, never the tree under test. Under TMPDIR=/tmp that test skips honestly.
  HOSTDIR="$(mktemp -d "$T/kmtbhost.XXXXXX")"; : "${HOSTDIR:?}"
  for TD in "${TMPDIR:-/tmp}" /tmp; do
    TDROOT="$(mktemp -d "$TD/kmtbroot.XXXXXX")"; : "${TDROOT:?}"
    TB_ROOTS+=("$TDROOT")
    echo "== tier B (real bwrap, FAKE kimi only, TMPDIR=$TD, scratch root $(basename "$TDROOT"))"
    ( cd "$TT" && TMPDIR="$TDROOT" KM_TIER_B=1 KM_TB_HOST_DIR="$HOSTDIR" PYTHONDONTWRITEBYTECODE=1 timeout 600 python3 -m unittest \
        tests.test_kimi_matrix_collect.TierBRealSandbox tests.test_kimi_matrix_cli.TierBEndToEnd ) >"$T/tierB.out" 2>&1 || RC=1
    LEFT=$(find "$TDROOT" -mindepth 1 -maxdepth 1 | wc -l)
    echo "   scratch entries left by tier B: $LEFT"
    [ "$LEFT" = 0 ] || { echo "FAIL: tier B left scratch behind"; RC=1; }
    grep -E '^(Ran|OK|FAILED)' "$T/tierB.out"
    grep -q '^Ran [1-9]' "$T/tierB.out" || { echo "BLIND: tier B ran no tests"; RC=1; }
    grep -q '^OK' "$T/tierB.out" || { RC=1; grep -E '^(FAIL|ERROR):' "$T/tierB.out" | head -20; }
  done
fi
[ "${KM_TRAP_COUNT_FILE:-}" ] && echo "$TRAPS" >"$KM_TRAP_COUNT_FILE"
echo "RESULT rc=$RC"
exit "$RC"
