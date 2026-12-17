#!/usr/bin/env bash
# Purpose:  Prove scripts/lib/heavy_suite_slot.sh bounds concurrent heavy suites.
#
#           ROOT CAUSE this guards (measured 2026-12-06,
#           docs/research/tui_glitch_root_cause.md): the operator's TUI froze
#           because many agents each ran a multi-GB test suite simultaneously,
#           driving the kernel into memory DIRECT RECLAIM. Direct reclaim makes
#           the ALLOCATING thread steal pages; a TUI redraw allocates, so the TUI
#           thread performed kernel reclaim mid-frame. With suites serialised the
#           memory PSI `full` metric returns to 0.00 and the TUI stays smooth.
#
#           Each case below is a BEHAVIOUR assertion with a real concurrent
#           process, not a text check: a limiter that merely EXISTS proves nothing.
#
# Usage:    bash tests/lib/test_heavy_suite_slot.sh
# Outputs:  TAP-ish ok/not-ok lines, a summary, exit 0 iff all pass.
# Cross-references: scripts/lib/heavy_suite_slot.sh, §12.6, §11.4.225, §11.4.201
# Last verified: 2026-12-06
set -uo pipefail

REPO="${REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
LIB="$REPO/scripts/lib/heavy_suite_slot.sh"
fails=0 asserts=0

ok() { asserts=$((asserts + 1)); printf 'ok   - %s\n' "$1"; }
no() { asserts=$((asserts + 1)); fails=$((fails + 1)); printf 'NOT OK - %s\n' "$1"; }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

# Every case gets its OWN lock dir so a stray slot from one cannot mask another.
T=$(mktemp -d "${TMPDIR:-/tmp}/hsslots.XXXXXX")
trap 'rm -rf "${T:?}"' EXIT
sandbox() { local d; d=$(mktemp -d "$T/s.XXXXXX"); printf '%s\n' "$d"; }

echo "# --- structural ---"
chk "library exists"                    "[ -f '$LIB' ]"
chk "library is bash -n clean"          "bash -n '$LIB'"
chk "exports heavy_suite_acquire"       "grep -q 'heavy_suite_acquire()' '$LIB'"
chk "exports heavy_suite_release"       "grep -q 'heavy_suite_release()' '$LIB'"

# Refuse a nonsensical limit rather than silently behaving as unbounded.
echo "# --- configuration is validated, not trusted ---"
for bad in 0 abc -1; do
  d=$(sandbox)
  out=$(HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS="$bad" bash -c "source '$LIB'" 2>&1); rc=$?
  chk "HEAVY_SUITE_SLOTS='$bad' refused with exit 2 (got $rc)" "[ $rc -eq 2 ]"
done

# THE load-bearing assertion: with 1 slot and two contenders, the second must
# NOT get in until the first releases. Timeout means the bound is real.
echo "# --- the bound is real: 1 slot admits exactly 1 ---"
d=$(sandbox)
( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=1
  source "$LIB"
  heavy_suite_acquire "first" 2>/dev/null || exit 9
  sleep 6
  heavy_suite_release ) &
first=$!
sleep 1
# While the first holds the only slot, a second must refuse quickly rather than enter.
out=$( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=1 HEAVY_SUITE_WAIT_S=1
       source "$LIB"; heavy_suite_acquire "second" 2>&1 ); rc=$?
chk "second contender REFUSED with exit 75 while slot held (got $rc)" "[ $rc -eq 75 ]"
chk "refusal message names the guard, not a test failure"              "printf '%s' \"\$out\" | grep -q 'REFUSED'"
wait $first 2>/dev/null

# After release a slot must be free again — proves release actually frees.
echo "# --- release frees the slot ---"
d=$(sandbox)
( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=1
  source "$LIB"; heavy_suite_acquire "x" 2>/dev/null; heavy_suite_release ) &
wait $! 2>/dev/null
out=$( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=1 HEAVY_SUITE_WAIT_S=2
       source "$LIB"; heavy_suite_acquire "after-release" 2>&1; echo "rc=$?" )
chk "slot acquirable after release"                    "printf '%s' \"\$out\" | grep -q 'rc=0'"

# A crashed holder must not leak its slot: the EXIT trap releases it.
# NOTE: `$$` inside a subshell is the PARENT's pid, so `kill -TERM $$` would kill
# this test harness itself (it did, before this was caught). Use a child bash so
# the dying process is genuinely the slot holder and nothing else.
echo "# --- a crashed holder does not leak its slot (EXIT trap) ---"
d=$(sandbox)
bash -c 'export HEAVY_SUITE_LOCK_DIR="$1" HEAVY_SUITE_SLOTS=1; source "$2"; heavy_suite_acquire "crasher" 2>/dev/null; kill -TERM $$' _ "$d" "$LIB" 2>/dev/null
sleep 1
out=$( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=1 HEAVY_SUITE_WAIT_S=2
       source "$LIB"; heavy_suite_acquire "after-crash" 2>&1; echo "rc=$?" )
chk "slot free after holder was TERMed"               "printf '%s' \"\$out\" | grep -q 'rc=0'"

# Two slots must admit two and refuse the third.
echo "# --- N slots admit N, refuse N+1 ---"
d=$(sandbox)
for i in 1 2; do
  ( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=2
    source "$LIB"; heavy_suite_acquire "h$i" 2>/dev/null; sleep 6; heavy_suite_release ) &
done
sleep 1
out=$( export HEAVY_SUITE_LOCK_DIR="$d" HEAVY_SUITE_SLOTS=2 HEAVY_SUITE_WAIT_S=1
       source "$LIB"; heavy_suite_acquire "third" 2>&1 ); rc=$?
# Direct assertions, not chk/eval: the eval indirection hid `out` from shellcheck
# (SC2034 "appears unused") because the usage lived inside a string that only
# eval expands. Removing the indirection makes the assertion visible to the
# linter AND to a reader, which is what the §11.4.224 test-first spirit wants.
if [ "$rc" -eq 75 ]; then
  ok "third contender refused when 2 of 2 slots held (got $rc)"
else
  no "third contender refused when 2 of 2 slots held (got $rc)"
fi
if printf '%s' "$out" | grep -q 'REFUSED'; then
  ok "third contender's refusal NAMES the guard, not a bare status"
else
  no "third contender's refusal NAMES the guard, not a bare status"
fi
wait 2>/dev/null

echo
printf 'TOTALS: assertions=%d failures=%d\n' "$asserts" "$fails"
[ "$fails" -eq 0 ] && { echo "HEAVY_SUITE_SLOT: PASS"; exit 0; }
echo "HEAVY_SUITE_SLOT: FAIL"; exit 1
