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
LIB="${SR_LIB_DIR:-$HERE/../../scripts/lib}/storage_budget.sh"  # SR_LIB_DIR: the mutation runner points it at a mutant copy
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

# R3-6: the arithmetic cases below must not depend on the real free space of a busy volume (it moves between two reads). A fixed df/du
# shim answers from the environment: FAKE_DF_AVAIL / FAKE_DF_SIZE for `df -B1 --output=...` (FAKE_DF_GNU_FAIL=1 makes that form fail so
# the POSIX `df -Pk` fallback is used, answering FAKE_DF_KAVAIL / FAKE_DF_KSIZE), FAKE_DU_GNU / FAKE_DU_K for the two du forms.
FDF="$SB/fakedfdu"; mkdir -p "$FDF"
cat > "$FDF/df" <<'SHIM'
#!/bin/sh
case "$1" in
  -B1) [ "${FAKE_DF_GNU_FAIL:-0}" = 1 ] && exit 1
       case "$2" in --output=avail) printf 'Avail\n%s\n' "$FAKE_DF_AVAIL";; --output=size) printf 'Size\n%s\n' "$FAKE_DF_SIZE";; *) exit 1;; esac;;
  -Pk) printf 'Filesystem 1024-blocks Used Available Capacity Mounted\nfs %s 0 %s 0%% /\n' "${FAKE_DF_KSIZE:-0}" "${FAKE_DF_KAVAIL:-0}";;
  *) exit 1;;
esac
SHIM
cat > "$FDF/du" <<'SHIM'
#!/bin/sh
case "$1" in
  -s) [ "${FAKE_DU_GNU_FAIL:-0}" = 1 ] && exit 1; printf '%s\t%s\n' "$FAKE_DU_GNU" "$4";;
  -sk) printf '%s\t%s\n' "$FAKE_DU_K" "$3";;
  *) exit 1;;
esac
SHIM
chmod 755 "$FDF/df" "$FDF/du"
# fx VAR=value ... -- code : run CODE (a library call) under the shim with the given FAKE_* variables, no floor declared unless passed
fx() { local e=(); while [ "$1" != "--" ]; do e+=("$1"); shift; done; shift; env -u STORAGE_FLOOR_MIN_BYTES -u STORAGE_FLOOR_PCT -u STORAGE_SCRATCH_SCAN_DEPTH "${e[@]}" PATH="$FDF:$PATH" LIB="$LIB" bash -c '. "$LIB"; '"$1"; }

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
# deterministic oracle: a fixed df answer, compared exactly (the real-volume reading above is only shape-checked, R3-6)
got="$( fx FAKE_DF_AVAIL=7340032 FAKE_DF_SIZE=1 -- 'storage_free_bytes /' )"
eq "T1 library free equals the fixed df answer exactly" "$got" "7340032"

# ------------------------------------------------------- T2 floor VIOLATED -> 1
# The floor is derived from the measurement taken above and then raised past what
# the volume can ever free, so the requirement is genuinely unsatisfiable.
fx FAKE_DF_AVAIL=7340032 STORAGE_FLOOR_MIN_BYTES=7340033 -- 'storage_check_floor /' >/dev/null 2>&1; rc=$?
rc_is "T2 floor = free+1 byte (violated, fixed df) -> exit 1" "$rc" 1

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
fx FAKE_DF_AVAIL=7340032 STORAGE_FLOOR_MIN_BYTES=7340032 -- 'storage_check_floor /' >/dev/null 2>&1; rc=$?
rc_is "T3 floor == free (equality satisfies, fixed df) -> exit 0" "$rc" 0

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

fx FAKE_DF_AVAIL=7340032 STORAGE_FLOOR_MIN_BYTES=7340033 -- 'storage_preflight /' >/dev/null 2>&1; rc=$?
rc_is "T10 preflight with a violated floor (fixed df) -> exit 1" "$rc" 1

floor_bytes 1
storage_preflight "$STORE" "$CLONED" >/dev/null 2>&1; rc=$?
rc_is "T10 preflight whose scratch holds a full clone -> exit 1" "$rc" 1

floor_none
storage_preflight "$STORE" >/dev/null 2>&1; rc=$?
rc_is "T10 preflight with no floor declared -> exit 2 (never a silent pass)" "$rc" 2

# ------------------------------------------------ T11 numeric-input class (review R3-3 / R3-4 / R3-7)
# Every number the library takes from outside goes through ONE parser (_storage_norm): leading zeros are decimal, more than 18 digits,
# signs, whitespace, hex and empty are refused, and a refusal is 2 (configuration) or 3 (cannot determine), never 0. Each case asserts
# an exit code, so a comparison that reads a padded value as octal, or wraps a long one, flips a verdict here.
mk() { fx "${@:2}" -- "$1" >/dev/null 2>&1; echo $?; }
# floor, leading zeros (050 is 50, not octal 40): avail 45 is BELOW 50 and above octal 40
eq "T11 floor 050 with free 45 is violated (decimal 50)"  "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=45 STORAGE_FLOOR_MIN_BYTES=050)" 1
eq "T11 floor 050 with free 49 is violated"              "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=49 STORAGE_FLOOR_MIN_BYTES=050)" 1
eq "T11 floor 050 with free 50 is satisfied"             "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=50 STORAGE_FLOOR_MIN_BYTES=050)" 0
eq "T11 floor 08 (invalid in octal) with free 7 is violated" "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=7 STORAGE_FLOOR_MIN_BYTES=08)" 1
eq "T11 floor 0 with free 0 is satisfied"                "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=0 STORAGE_FLOOR_MIN_BYTES=0)" 0
eq "T11 floor 000 is zero"                               "$(fx FAKE_DF_AVAIL=1 STORAGE_FLOOR_MIN_BYTES=000 -- 'storage_floor_bytes /' 2>/dev/null)" 0
eq "T11 floor 050 prints the normalised 50"              "$(fx FAKE_DF_AVAIL=1 STORAGE_FLOOR_MIN_BYTES=050 -- 'storage_floor_bytes /' 2>/dev/null)" 50
# floor, bad values: refused as configuration, not folded into a verdict
for bad in 99999999999999999999 1000000000000000000 -5 ' 5' '5 ' 0x10 1e3 ''; do
    [ -n "$bad" ] || continue
    eq "T11 floor [$bad] is a configuration error (2)" "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=45 "STORAGE_FLOOR_MIN_BYTES=$bad")" 2
done
eq "T11 floor of exactly 18 digits is accepted and violated" "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=45 STORAGE_FLOOR_MIN_BYTES=999999999999999999)" 1
eq "T11 floor of 18 digits behind leading zeros (0 x 12 + 6 digits) is accepted" "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=45 STORAGE_FLOOR_MIN_BYTES=0000000000000000000000050)" 1
# percentage floor
eq "T11 pct 050 of total 1000 is 500"                    "$(fx FAKE_DF_SIZE=1000 STORAGE_FLOOR_PCT=050 -- 'storage_floor_bytes /' 2>/dev/null)" 500
eq "T11 pct 08 of total 1000 is 80"                      "$(fx FAKE_DF_SIZE=1000 STORAGE_FLOOR_PCT=08 -- 'storage_floor_bytes /' 2>/dev/null)" 80
for bad in 18446744073709551666 100 0 000 -1 ' 5' 0x5; do
    eq "T11 pct [$bad] is a configuration error (2)" "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=1000 "STORAGE_FLOOR_PCT=$bad")" 2
done
# review hdr_s4 F6: the bound is 2^63/pct for the declared percentage (integer division), checked on both sides of the edge
eq "T11 pct 99 at total 2^63/99 is accepted"            "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=93165374109644200 STORAGE_FLOOR_PCT=99)" 0
eq "T11 pct 99 at total 2^63/99 + 1 is cannot-determine" "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=93165374109644201 STORAGE_FLOOR_PCT=99)" 3
eq "T11 pct 5 at a total above 2^63/99 is accepted (the bound is not the worst case)" "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=93165374109644201 STORAGE_FLOOR_PCT=5)" 0
eq "T11 pct 50 at total 2^63/50 is accepted and exact" "$(fx FAKE_DF_SIZE=184467440737095516 STORAGE_FLOOR_PCT=50 -- 'storage_floor_bytes /' 2>/dev/null)" 92233720368547758
eq "T11 pct 50 at total 2^63/50 + 1 is cannot-determine" "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=184467440737095517 STORAGE_FLOOR_PCT=50)" 3
eq "T11 review hdr_s4 F5: pct 5 of a 1e17-byte volume is exactly 5e15 (the gate oracle formula)" "$(fx FAKE_DF_SIZE=100000000000000000 STORAGE_FLOOR_PCT=5 -- 'storage_floor_bytes /' 2>/dev/null)" 5000000000000000
eq "T11 pct 99 of an overflowing total is cannot-determine (3), never a wrapped floor" "$(mk 'storage_floor_bytes /' FAKE_DF_SIZE=999999999999999999 STORAGE_FLOOR_PCT=99)" 3
# df fields: padded and overlong values
eq "T11 df avail with 20 digits is cannot-determine (3)" "$(mk 'storage_free_bytes /' FAKE_DF_AVAIL=99999999999999999999 FAKE_DF_KAVAIL=x)" 3
eq "T11 an all-digit 20-digit df -B1 answer is not rescued by the POSIX form (fail closed, 3)" "$(mk 'storage_free_bytes /' FAKE_DF_AVAIL=99999999999999999999 FAKE_DF_KAVAIL=7)" 3
eq "T11 df avail padded with zeros is decimal"            "$(fx FAKE_DF_AVAIL=0000000000000000000000045 -- 'storage_free_bytes /' 2>/dev/null)" 45
eq "T11 df avail 050 is 50"                              "$(fx FAKE_DF_AVAIL=050 -- 'storage_free_bytes /' 2>/dev/null)" 50
eq "T11 df -Pk avail 050 is 51200 bytes (fallback path)" "$(fx FAKE_DF_GNU_FAIL=1 FAKE_DF_KAVAIL=050 -- 'storage_free_bytes /' 2>/dev/null)" 51200
eq "T11 df -Pk avail 08 is 8192 bytes"                   "$(fx FAKE_DF_GNU_FAIL=1 FAKE_DF_KAVAIL=08 -- 'storage_free_bytes /' 2>/dev/null)" 8192
eq "T11 df -Pk avail whose x1024 overflows is cannot-determine (3)" "$(mk 'storage_free_bytes /' FAKE_DF_GNU_FAIL=1 FAKE_DF_KAVAIL=9007199254740992)" 3
eq "T11 df -Pk avail at the largest safe value is accepted" "$(mk 'storage_free_bytes /' FAKE_DF_GNU_FAIL=1 FAKE_DF_KAVAIL=9007199254740991)" 0
eq "T11 df -Pk size 20 digits is cannot-determine (3)"   "$(mk 'storage_volume_total_bytes /' FAKE_DF_GNU_FAIL=1 FAKE_DF_KSIZE=99999999999999999999)" 3
# a 20-digit df avail never satisfies a floor (the POSIX fallback is made unusable too, so the answer is cannot-determine)
eq "T11 a 20-digit df avail never passes a floor"        "$(mk 'storage_check_floor /' FAKE_DF_AVAIL=99999999999999999999 FAKE_DF_KAVAIL=x STORAGE_FLOOR_MIN_BYTES=5)" 3
# du fields and the budget cap
eq "T11 du total 050 vs cap 049 is over budget"          "$(mk "storage_check_budget '$SCRATCH' 049" FAKE_DU_GNU=050)" 1
eq "T11 du total 050 vs cap 050 is within budget"        "$(mk "storage_check_budget '$SCRATCH' 050" FAKE_DU_GNU=050)" 0
eq "T11 du total 45 vs cap 050 is within budget (decimal 50, not octal 40)" "$(mk "storage_check_budget '$SCRATCH' 050" FAKE_DU_GNU=45)" 0
eq "T11 du total 45 vs cap 08 is over budget"            "$(mk "storage_check_budget '$SCRATCH' 08" FAKE_DU_GNU=45)" 1
eq "T11 du total with 20 digits is cannot-determine (3)" "$(mk "storage_check_budget '$SCRATCH' 5" FAKE_DU_GNU=99999999999999999999)" 3
eq "T11 a 20-digit cap is a configuration error (2)"     "$(mk "storage_check_budget '$SCRATCH' 99999999999999999999" FAKE_DU_GNU=45)" 2
eq "T11 du total 0000100 is printed normalised (100)"       "$(fx FAKE_DU_GNU=0000100 -- "storage_dir_bytes '$SCRATCH'" 2>/dev/null)" 100
case "$(fx FAKE_DU_GNU=60 -- "storage_check_budget '$SCRATCH' 0050" 2>&1)" in *"budget=50 bytes"*) ok "T11 cap 0050 is reported normalised (budget=50)" ;; *) nok "T11 cap 0050 is reported as read" ;; esac
case "$(fx FAKE_DF_AVAIL=45 FAKE_DU_GNU=1 STORAGE_FLOOR_MIN_BYTES=5 -- "storage_preflight / '$SCRATCH' 0050" 2>/dev/null)" in *"budget_bytes  = 50"*) ok "T11 preflight reports the budget normalised (50)" ;; *) nok "T11 preflight reports the budget as read" ;; esac
eq "T11 preflight with free equal to the floor is satisfied"    "$(mk "storage_preflight / '$SCRATCH' 100" FAKE_DF_AVAIL=45 FAKE_DU_GNU=1 STORAGE_FLOOR_MIN_BYTES=45)" 0
eq "T11 preflight with usage equal to the budget is satisfied" "$(mk "storage_preflight / '$SCRATCH' 050" FAKE_DF_AVAIL=45 FAKE_DU_GNU=50 STORAGE_FLOOR_MIN_BYTES=5)" 0
eq "T11 du -sk 050 (fallback) is 51200 bytes"            "$(fx FAKE_DU_GNU_FAIL=1 FAKE_DU_K=050 -- "storage_dir_bytes '$SCRATCH'" 2>/dev/null)" 51200
eq "T11 du -sk 08 (fallback) is 8192 bytes"              "$(fx FAKE_DU_GNU_FAIL=1 FAKE_DU_K=08 -- "storage_dir_bytes '$SCRATCH'" 2>/dev/null)" 8192
eq "T11 du -sk whose x1024 overflows is cannot-determine (3)" "$(mk "storage_dir_bytes '$SCRATCH'" FAKE_DU_GNU_FAIL=1 FAKE_DU_K=9007199254740992)" 3
eq "T11 du -sk with 20 digits is cannot-determine (3)"   "$(mk "storage_dir_bytes '$SCRATCH'" FAKE_DU_GNU_FAIL=1 FAKE_DU_K=99999999999999999999)" 3
eq "T11 du -sk padded value over a budget is over (fallback)" "$(mk "storage_check_budget '$SCRATCH' 1048576" FAKE_DU_GNU_FAIL=1 FAKE_DU_K=0000000000000000000002048)" 1
# preflight: the same parser on every operand
eq "T11 preflight with floor 050, free 45 is violated"   "$(mk "storage_preflight / '$SCRATCH' 100" FAKE_DF_AVAIL=45 FAKE_DU_GNU=1 STORAGE_FLOOR_MIN_BYTES=050)" 1
eq "T11 preflight with a 20-digit budget is a configuration error (2)" "$(mk "storage_preflight / '$SCRATCH' 99999999999999999999" FAKE_DF_AVAIL=45 FAKE_DU_GNU=1 STORAGE_FLOOR_MIN_BYTES=5)" 2
eq "T11 preflight with budget 050 and used 051 is violated" "$(mk "storage_preflight / '$SCRATCH' 050" FAKE_DF_AVAIL=45 FAKE_DU_GNU=051 STORAGE_FLOOR_MIN_BYTES=5)" 1
eq "T11 preflight with budget 050 and used 049 is satisfied" "$(mk "storage_preflight / '$SCRATCH' 050" FAKE_DF_AVAIL=45 FAKE_DU_GNU=049 STORAGE_FLOOR_MIN_BYTES=5)" 0
eq "T11 preflight with a 20-digit du total is cannot-determine (3)" "$(mk "storage_preflight / '$SCRATCH' 5" FAKE_DF_AVAIL=45 FAKE_DU_GNU=99999999999999999999 STORAGE_FLOOR_MIN_BYTES=5)" 3
# scan depth
eq "T11 scan depth 010 is accepted"                      "$(mk "storage_check_no_clone '$CLEAN'" STORAGE_SCRATCH_SCAN_DEPTH=010)" 0
eq "T11 scan depth with 20 digits is a configuration error (2)" "$(mk "storage_check_no_clone '$CLEAN'" STORAGE_SCRATCH_SCAN_DEPTH=99999999999999999999)" 2
# the parser itself
for v in 0 00 7 007 123456789012345678 000000000000000000000012; do
    _storage_norm "$v" >/dev/null || nok "T11 _storage_norm accepts [$v]"
done
eq "T11 _storage_norm 007 -> 7" "$(_storage_norm 007)" 7
eq "T11 _storage_norm 000 -> 0" "$(_storage_norm 000)" 0
for v in '' ' 1' '1 ' -1 +1 0x1 1.5 1234567890123456789 abc; do
    if _storage_norm "$v" >/dev/null 2>&1; then nok "T11 _storage_norm refuses [$v]"; else ok "T11 _storage_norm refuses [$v]"; fi
done

printf '\nRESULT: test_storage_budget pass=%d fail=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
