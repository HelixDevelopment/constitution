#!/usr/bin/env bash
# tests/lib/test_storage_budget.sh — behavioural tests for scripts/lib/storage_budget.sh
#
# Purpose: prove the storage pre-flight library (§12.9) really measures the host:
#   a volume free-space floor that FAILs when violated and PASSes when satisfied,
#   a scratch byte budget that refuses an over-cap scratch area, the
#   no-full-clone-in-scratch rule, and a documented exit-code contract in which
#   "cannot determine" (3) is never read as a pass (0).
# Usage:   bash tests/lib/test_storage_budget.sh
# Inputs:  none (creates its own sandbox under ${TMPDIR:-/tmp})
# Outputs: PASS/FAIL lines and a final "RESULT: test_storage_budget pass=N fail=N"
# Side-effects: creates and removes one sandbox directory. No network. No repo writes.
# Dependencies: bash >= 4, coreutils (df, du, mkdir, dd).
# Cross-references: scripts/lib/storage_budget.sh, docs/scripts/storage_budget.md,
#   Constitution.md §12.9, scripts/codegraph/disk_tripwire.sh (the runtime watcher
#   §12.9 composes with — this library is the pre-flight, not the watcher).
#
# The free-space oracle used below is an INDEPENDENT `df` read, never the
# library's own measurement (§11.4.245 oracle independence): the floor cases
# assert against a number this test computed itself.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
LIB="$HERE/../../scripts/lib/storage_budget.sh"
[ -r "$LIB" ] || { echo "RESULT: test_storage_budget pass=0 fail=1 (library missing)"; exit 1; }

PASS=0; FAIL=0
ok()    { PASS=$((PASS+1)); printf 'ok   %s\n' "$1"; }
nok()   { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
eq()    { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (want [$3] got [$2])"; fi; }
rc_is() { if [ "$2" -eq "$3" ]; then ok "$1"; else nok "$1 (want rc=$3 got rc=$2)"; fi; }
posint(){ case "${1:-}" in ''|*[!0-9]*) return 1 ;; 0) return 1 ;; *) return 0 ;; esac; }

SB="$( mktemp -d "${TMPDIR:-/tmp}/storage-budget-test.XXXXXXXX" )" || exit 1
cleanup() { case "$SB" in */storage-budget-test.*) [ -d "$SB" ] && rm -rf -- "${SB:?}" ;; esac; }
trap cleanup EXIT INT TERM HUP

# shellcheck source=../../scripts/lib/storage_budget.sh
. "$LIB"
STORE="$SB/store"; mkdir -p "$STORE"

# Independent oracle: free / total bytes of the volume holding $STORE.
o_free()  { df -B1 --output=avail "$STORE" 2>/dev/null | tail -n 1 | tr -d ' '; }
o_total() { df -B1 --output=size  "$STORE" 2>/dev/null | tail -n 1 | tr -d ' '; }
FREE="$(o_free)"; TOTAL="$(o_total)"

if ! posint "$FREE" || ! posint "$TOTAL"; then
    echo "RESULT: test_storage_budget pass=0 fail=1 (df oracle could not measure $STORE)"
    exit 1
fi
ok "oracle: df measured the sandbox volume (free=$FREE total=$TOTAL)"

# Declare a floor the way a consumer does, in THIS shell (no subshell).
# Exported so the sourced library (and any command substitution) sees exactly one
# declaration; floor_none() returns the environment to "nothing declared".
floor_bytes() { export STORAGE_FLOOR_MIN_BYTES="$1"; unset STORAGE_FLOOR_PCT; }
floor_pct()   { export STORAGE_FLOOR_PCT="$1"; unset STORAGE_FLOOR_MIN_BYTES; }
floor_both()  { export STORAGE_FLOOR_MIN_BYTES="$1" STORAGE_FLOOR_PCT="$2"; }
floor_none()  { unset STORAGE_FLOOR_MIN_BYTES STORAGE_FLOOR_PCT; }

# ---------------------------------------------------------------- T1 free bytes
got="$( storage_free_bytes "$STORE" )"; rc=$?
rc_is "T1 storage_free_bytes on an existing dir returns 0" "$rc" 0
if posint "$got"; then ok "T1 free bytes is a positive integer ($got)"
else nok "T1 free bytes not a positive integer (got [$got])"; fi
drift=$(( got > FREE ? got - FREE : FREE - got ))
if [ "$drift" -le 1048576 ]; then
    ok "T1 library free ($got) matches independent df ($FREE) within 1MiB"
else
    nok "T1 library free ($got) disagrees with independent df ($FREE)"
fi

# ------------------------------------------------------- T2 floor VIOLATED -> 1
# The floor is derived from the measurement taken above and then raised past what
# the volume can ever free, so the requirement is genuinely unsatisfiable.
floor_bytes $(( FREE + 1048576 ))
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T2 floor = free+1MiB (violated) -> exit 1" "$rc" 1

# ------------------------------------------------------ T3 floor SATISFIED -> 0
floor_bytes 1
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T3 floor = 1 byte (satisfied) -> exit 0" "$rc" 0
# A floor equal to the free space cannot be asserted on a live volume without a
# race: this test's own writes move `avail` between the oracle read and the
# library's read, so an exact-equality case is a coin flip, not a test. One MiB
# of headroom keeps the case deterministic AND satisfied. The "satisfied includes
# equality" semantics (>=, not >) is asserted deterministically on the byte-budget
# comparison below, whose operands are stable numbers.
floor_bytes $(( FREE - 1048576 ))
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T3 floor = free-1MiB (satisfied with headroom) -> exit 0" "$rc" 0

# ------------------------------------------- T4 floor derived from a measurement
floor_pct 5
derived="$( storage_floor_bytes "$STORE" 2>"$SB/t4.err" )"; rc=$?
rc_is "T4 STORAGE_FLOOR_PCT=5 measurement-derived floor resolves" "$rc" 0
want=$(( TOTAL * 5 / 100 ))
delta=$(( derived > want ? derived - want : want - derived ))
if [ "$delta" -le 1 ]; then
    ok "T4 derived floor ($derived) == 5% of measured total ($want)"
else
    nok "T4 derived floor ($derived) != 5% of measured total ($want)"
fi

# S2-1: a percentage with leading zeros is decimal (050 = 50, never octal 40); 08 and 099 are valid decimal, not "value too great for base"
floor_pct 050
d050="$( storage_floor_bytes "$STORE" 2>/dev/null )"; floor_pct 50; d50="$( storage_floor_bytes "$STORE" 2>/dev/null )"
eq "T4b STORAGE_FLOOR_PCT=050 gives the same floor as 50 (decimal, not octal)" "$d050" "$d50"
floor_pct 08
d08="$( storage_floor_bytes "$STORE" 2>"$SB/t4b.err" )"; rc=$?
rc_is "T4b STORAGE_FLOOR_PCT=08 resolves (decimal 8)" "$rc" 0
floor_pct 8; d8="$( storage_floor_bytes "$STORE" 2>/dev/null )"
eq "T4b STORAGE_FLOOR_PCT=08 equals 8" "$d08" "$d8"
floor_pct 099
d099="$( storage_floor_bytes "$STORE" 2>/dev/null )"; rc=$?
rc_is "T4b STORAGE_FLOOR_PCT=099 resolves (decimal 99)" "$rc" 0
floor_pct 99; d99="$( storage_floor_bytes "$STORE" 2>/dev/null )"
eq "T4b STORAGE_FLOOR_PCT=099 equals 99" "$d099" "$d99"

# --------------------------------------- T5 configuration errors are not a PASS
floor_none
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 no floor declared -> exit 2 (library invents no magic threshold)" "$rc" 2
floor_bytes abc
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 non-integer floor -> exit 2" "$rc" 2
floor_bytes -5
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 negative floor -> exit 2" "$rc" 2
floor_pct 0
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 STORAGE_FLOOR_PCT=0 -> exit 2" "$rc" 2
floor_pct 101
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 STORAGE_FLOOR_PCT=101 -> exit 2" "$rc" 2
floor_both 1 101
storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T5 absolute floor declared alongside a bad pct -> exit 0 (bytes win)" "$rc" 0
floor_none

# ------------------------------------- T6 missing directory is handled, no crash
got="$( storage_free_bytes "$SB/nope/deeper" 2>"$SB/t6.err" )"; rc=$?
rc_is "T6 missing path under an existing volume -> exit 0 (resolves the volume)" "$rc" 0
if posint "$got"; then ok "T6 missing path reports the volume's free bytes ($got)"
else nok "T6 missing path did not report free bytes (got [$got])"; fi

out="$( storage_free_bytes "/nonexistent-volume-xyz/deeper" 2>"$SB/t6b.err" )"; rc=$?
# A path whose top-level directory does not exist still resolves: the volume that
# would hold it is the root volume, because `/` exists. Reporting a number here is
# correct, not a guess — and it must not crash.
rc_is "T6 path under a nonexistent top-level dir resolves to the root volume -> exit 0" "$rc" 0
if posint "$out"; then ok "T6 unresolvable-looking path still reports measured free bytes ($out)"
else nok "T6 unresolvable-looking path printed [$out]"; fi

# The genuine "cannot determine" path: the measurement itself fails. A df that
# exits non-zero must yield 3 (never 0) with nothing on stdout — §11.4.201(4)
# conservative-safe default, and no crash.
FAKEBIN="$SB/fakebin"; mkdir -p "$FAKEBIN"
printf '#!/bin/sh\nexit 1\n' > "$FAKEBIN/df"; chmod 755 "$FAKEBIN/df"
out="$( PATH="$FAKEBIN:$PATH" storage_free_bytes "$STORE" 2>"$SB/t6c.err" )"; rc=$?
rc_is "T6 failing df -> exit 3 (cannot determine, never 0)" "$rc" 3
if [ -z "$out" ]; then ok "T6 undeterminable emits nothing on stdout"
else nok "T6 undeterminable printed [$out] on stdout"; fi
if [ -s "$SB/t6c.err" ]; then ok "T6 undeterminable explains itself on stderr"
else nok "T6 undeterminable printed no stderr diagnostic"; fi

floor_bytes 1
PATH="$FAKEBIN:$PATH" storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T6 floor check with a failing df -> exit 3, never a pass" "$rc" 3
floor_pct 5
PATH="$FAKEBIN:$PATH" storage_check_floor "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T6 percent floor with a failing df -> exit 3, never a pass" "$rc" 3
floor_none

# ------------------------------------------------------ T7 scratch byte budget
SCRATCH="$SB/scratch"; mkdir -p "$SCRATCH"
dd if=/dev/zero of="$SCRATCH/blob" bs=1024 count=2048 status=none 2>/dev/null \
    || dd if=/dev/zero of="$SCRATCH/blob" bs=1024 count=2048 2>/dev/null
used="$( storage_dir_bytes "$SCRATCH" )"; rc=$?
rc_is "T7 storage_dir_bytes on a populated scratch dir returns 0" "$rc" 0
if [ "${used:-0}" -ge 2097152 ] 2>/dev/null; then ok "T7 measured usage >= 2MiB ($used)"
else nok "T7 measured usage below the 2MiB file (got [$used])"; fi

storage_check_budget "$SCRATCH" 1048576 >/dev/null 2>&1; rc=$?
rc_is "T7 usage 2MiB over a 1MiB budget -> exit 1" "$rc" 1
storage_check_budget "$SCRATCH" 10485760 >/dev/null 2>&1; rc=$?
rc_is "T7 usage 2MiB under a 10MiB budget -> exit 0" "$rc" 0
storage_check_budget "$SCRATCH" "" >/dev/null 2>&1; rc=$?
rc_is "T7 empty budget argument -> exit 2" "$rc" 2
storage_check_budget "$SCRATCH" "ten" >/dev/null 2>&1; rc=$?
rc_is "T7 non-integer budget -> exit 2" "$rc" 2
storage_check_budget "$SCRATCH" "$used" >/dev/null 2>&1; rc=$?
rc_is "T7 usage exactly at the budget (boundary, satisfied) -> exit 0" "$rc" 0
storage_check_budget "$SCRATCH" $(( used - 1 )) >/dev/null 2>&1; rc=$?
rc_is "T7 usage one byte over the budget -> exit 1" "$rc" 1
storage_check_budget "$SB/absent-scratch" 1024 >/dev/null 2>&1; rc=$?
rc_is "T7 missing scratch dir holds 0 bytes -> exit 0" "$rc" 0
used="$( storage_dir_bytes "$SB/absent-scratch" )"; rc=$?
rc_is "T7 storage_dir_bytes on a missing dir returns 0, no crash" "$rc" 0
eq "T7 missing dir usage is 0" "${used:-unset}" "0"

# ------------------------------- T7b a PARTIAL du is not a measurement (review 2026-12-04 B3)
# A `du` that prints a plausible integer for the part it could read and then exits non-zero is EXACTLY
# what a permission-denied subtree produces. Taking stdout alone turns "cannot measure 20 MiB" into
# "2 MiB used", so a tree 5.5x over its budget reads as "within budget" (§11.4.201(6) FALSE-NULL).
FB_DU="$SB/fakebin-du"; mkdir -p "$FB_DU"
{ printf '#!/bin/sh\n'; printf 'echo 4096\n'; printf 'exit 1\n'; } > "$FB_DU/du"; chmod 755 "$FB_DU/du"
out="$( PATH="$FB_DU:$PATH" storage_dir_bytes "$SCRATCH" 2>"$SB/t7b.err" )"; rc=$?
rc_is "T7b a partial du -> exit 3 (cannot determine), never 0" "$rc" 3
if [ -z "$out" ]; then ok "T7b a partial du emits nothing on stdout (a partial total is not a run value)"
else nok "T7b a partial du printed [$out] on stdout"; fi
if [ -s "$SB/t7b.err" ]; then ok "T7b a partial du explains itself on stderr"
else nok "T7b a partial du printed no stderr diagnostic"; fi
PATH="$FB_DU:$PATH" storage_check_budget "$SCRATCH" 10485760 >/dev/null 2>&1; rc=$?
rc_is "T7b check_budget with a partial du -> exit 3, never 'within budget'" "$rc" 3

# T7c the REAL shape: a mode-000 subtree. Root ignores permissions, so this case is an honest SKIP
# there rather than a fabricated pass (§11.4.3).
if [ "$(id -u)" -eq 0 ]; then
    printf 'skip T7c (honest, §11.4.3): euid 0 ignores permissions, so no unreadable subtree can be built\n'
else
    PART="$SB/scratch-partial"; mkdir -p "$PART/visible" "$PART/secret"
    dd if=/dev/zero of="$PART/visible/blob" bs=1024 count=2048 status=none 2>/dev/null \
        || dd if=/dev/zero of="$PART/visible/blob" bs=1024 count=2048 2>/dev/null
    dd if=/dev/zero of="$PART/secret/blob" bs=1024 count=20480 status=none 2>/dev/null \
        || dd if=/dev/zero of="$PART/secret/blob" bs=1024 count=20480 2>/dev/null
    chmod 000 "$PART/secret"
    storage_dir_bytes "$PART" >/dev/null 2>&1; rc=$?
    rc_is "T7c a mode-000 subtree makes the du total PARTIAL -> exit 3" "$rc" 3
    storage_check_budget "$PART" 4194304 >/dev/null 2>&1; rc=$?
    rc_is "T7c check_budget with a mode-000 subtree -> exit 3 (never 'within budget')" "$rc" 3
    chmod 755 "$PART/secret"
    used2="$( storage_dir_bytes "$PART" )"; rc=$?
    rc_is "T7c the same tree, readable again -> exit 0 with the FULL total" "$rc" 0
    if [ "${used2:-0}" -ge 23068672 ] 2>/dev/null; then ok "T7c the full total covers both subtrees (2MiB + 20MiB = $used2)"
    else nok "T7c the full total misses the 20MiB subtree (got [$used2])"; fi
fi

# -------------------------------------------- T8 no full clone inside scratch
CLEAN="$SB/scratch-clean"; mkdir -p "$CLEAN/work/tree/sub"
storage_check_no_clone "$CLEAN" >/dev/null 2>&1; rc=$?
rc_is "T8 clean scratch tree (no .git anywhere) -> exit 0" "$rc" 0

CLONED="$SB/scratch-cloned"; mkdir -p "$CLONED/repo/.git/objects"
storage_check_no_clone "$CLONED" >"$SB/t8.out" 2>&1; rc=$?
rc_is "T8 full clone (.git directory) in scratch -> exit 1" "$rc" 1
case "$(cat "$SB/t8.out")" in
    *repo*) ok "T8 refusal names the offending path" ;;
    *)      nok "T8 refusal did not name the offending path: $(cat "$SB/t8.out")" ;;
esac

WT="$SB/scratch-wt"; mkdir -p "$WT/worktree"; : > "$WT/worktree/.git"
storage_check_no_clone "$WT" >/dev/null 2>&1; rc=$?
rc_is "T8 git worktree (.git file) in scratch -> exit 1" "$rc" 1

storage_check_no_clone "$CLEAN" "$CLONED/repo" >/dev/null 2>&1; rc=$?
rc_is "T8 explicit candidate that is a clone -> exit 1" "$rc" 1
storage_check_no_clone "$CLEAN" "$CLEAN/work/tree" >/dev/null 2>&1; rc=$?
rc_is "T8 explicit candidate that is not a clone -> exit 0" "$rc" 0
storage_check_no_clone "$SB/absent-scratch" >/dev/null 2>&1; rc=$?
rc_is "T8 missing scratch root holds no clones -> exit 0" "$rc" 0

# ------------------------- T8b "could not look" is not "clean" (review 2026-12-04 B2)
# find exits non-zero when it could not walk part of the tree; its silence about the part it never saw
# proves nothing, so the answer is 3. §12.9's own text forbids collapsing 3 into 0.
FB_FIND="$SB/fakebin-find"; mkdir -p "$FB_FIND"
{ printf '#!/bin/sh\n'; printf 'exit 1\n'; } > "$FB_FIND/find"; chmod 755 "$FB_FIND/find"
PATH="$FB_FIND:$PATH" storage_check_no_clone "$CLEAN" >/dev/null 2>&1; rc=$?
rc_is "T8b a failing find -> exit 3 (cannot determine), never 0" "$rc" 3
if [ "$(id -u)" -eq 0 ]; then
    printf 'skip T8c/T8d (honest, §11.4.3): euid 0 ignores permissions, so no unreadable subtree can be built\n'
else
    UNREAD="$SB/scratch-unreadable"; mkdir -p "$UNREAD/repo/.git"
    chmod 000 "$UNREAD/repo"
    storage_check_no_clone "$UNREAD" >/dev/null 2>&1; rc=$?
    rc_is "T8c an unreadable subtree -> exit 3 (cannot determine), never 0" "$rc" 3
    chmod 755 "$UNREAD/repo"
    storage_check_no_clone "$UNREAD" >/dev/null 2>&1; rc=$?
    rc_is "T8c control: the same tree readable is a caught clone -> exit 1" "$rc" 1
    chmod 000 "$UNREAD/repo"
    storage_check_no_clone "$CLEAN" "$UNREAD/repo" >/dev/null 2>&1; rc=$?
    rc_is "T8d an unreadable CANDIDATE path -> exit 3, never 0" "$rc" 3
    chmod 755 "$UNREAD/repo"
    storage_check_no_clone "$CLEAN" "$UNREAD/absent" >/dev/null 2>&1; rc=$?
    rc_is "T8d control: an ABSENT candidate is not a clone -> exit 0" "$rc" 0
fi

# ------------------------------------- T9 the contract itself (values + symbols)
eq "T9 documented exit code for OK"        "${STORAGE_OK:-unset}"      "0"
eq "T9 documented exit code for VIOLATED"  "${STORAGE_FAIL:-unset}"    "1"
eq "T9 documented exit code for CONFIG"    "${STORAGE_USAGE:-unset}"   "2"
eq "T9 documented exit code for UNKNOWN"   "${STORAGE_UNKNOWN:-unset}" "3"

# ---------------------------------- T10 the pre-flight seam (one entry point)
# A build/export calls storage_preflight BEFORE it writes, so the floor is
# discovered at the seam instead of mid-write.
floor_bytes 1
storage_preflight "$STORE" "$SCRATCH" 10485760 >"$SB/t10a.out" 2>&1; rc=$?
rc_is "T10 preflight (floor + budget satisfied) -> exit 0" "$rc" 0
case "$(cat "$SB/t10a.out")" in
    *free_bytes*) ok "T10 preflight report carries the measured free bytes (captured evidence)" ;;
    *)            nok "T10 preflight report lacks free_bytes: $(cat "$SB/t10a.out")" ;;
esac

storage_preflight "$STORE" "$SCRATCH" 1048576 >/dev/null 2>&1; rc=$?
rc_is "T10 preflight with an over-cap scratch -> exit 1" "$rc" 1

floor_bytes $(( FREE + 1048576 ))
storage_preflight "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T10 preflight with a violated floor -> exit 1" "$rc" 1

floor_bytes 1
storage_preflight "$STORE" "$CLONED" >/dev/null 2>&1; rc=$?
rc_is "T10 preflight whose scratch holds a full clone -> exit 1" "$rc" 1

floor_none
storage_preflight "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T10 preflight with no floor declared -> exit 2 (never a silent pass)" "$rc" 2

printf '\nRESULT: test_storage_budget pass=%d fail=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
