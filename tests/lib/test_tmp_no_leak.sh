#!/usr/bin/env bash
# tests/lib/test_tmp_no_leak.sh — CM-TEST-TMP-NO-LEAK style regression test (TMP-LEAK-01/-02/-07).
# Runs representative short tests through their real invocation path with TMPDIR pointed at a
# sandbox and applies a FOUR-PART oracle to each (F5, independent review 2026-12-03; part (d) NL1/T-f, round 4):
#   (a) the inspected test exited 0              (a crashed run proves nothing)
#   (b) it DID allocate inside the sandbox TMPDIR (positive control: a run that never calls
#       mktemp leaves 0 leftovers trivially and must NOT pass silently)
#   (c) ZERO entries remain in the sandbox afterwards
#   (d) ZERO logged allocations happened OUTSIDE the sandbox (an absolute template, `-p /tmp`, `--tmpdir=/tmp`
#       ignore TMPDIR and leak where (c) cannot see: the shim log already holds the data)
# (b) is measured, not inferred: a logging `mktemp` shim is put first on PATH (outside the
# sandbox, so it is never itself a leftover); every allocation it forwards to the real mktemp is
# appended to a log, and (b) counts the logged paths that live inside the sandbox.
# The oracle is itself validated against golden fixtures (good: allocates + cleans; bad: leaks,
# allocates nothing, exits non-zero, allocates outside the sandbox) and against paired mutations of the oracle.
# Honest blind spots (stated, not claimed away): a call to /usr/bin/mktemp by ABSOLUTE path, and allocators other than
# `mktemp` (Python tempfile, `mkdir` under a hard-coded /tmp, `$(mktemp)` inside a child that resets PATH) bypass the shim.
#   usage: test_tmp_no_leak.sh [TREE]     TREE = repository root to test (default: this repo).
# RED reproduction: pass a scratch tree built from `git archive HEAD` of the pre-fix commit.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_HERE="$(cd "$HERE/../.." && pwd)"
TREE="${1:-$REPO_HERE}"
. "$REPO_HERE/scripts/lib/safe_rm.sh"
# this script's own scratch space: ONE run dir, removed on EXIT/INT/TERM/HUP (signal re-raised)
. "$REPO_HERE/scripts/lib/tmp_run_dir.sh"
tmp_run_dir_init tmp-no-leak || { echo "FATAL: cannot create run dir" >&2; exit 2; }
SB="${TMP_RUN_DIR:?}"
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); echo "PASS $1"; }
no() { FAIL=$((FAIL+1)); echo "FAIL $1"; }

# ---- logging mktemp shim (lives in $SB/shim, never inside a case dir) -----------------------
REAL_MKTEMP="$(command -v mktemp)"; : "${REAL_MKTEMP:?no mktemp on PATH}"
mkdir -p "$SB/shim" "$SB/logs"
cat > "$SB/shim/mktemp" <<'SHIM'
#!/bin/sh
# forwards to the real mktemp and logs the path it printed
out="$("$REAL_MKTEMP_BIN" "$@")" || exit $?
printf '%s\n' "$out" >> "$MKTEMP_ALLOC_LOG"
printf '%s\n' "$out"
SHIM
chmod +x "$SB/shim/mktemp"

# oracle <rc> <alloc> <left>: exit 0 iff the run is a valid no-leak observation.
# ORACLE_REQUIRE_ALLOC / ORACLE_REQUIRE_RC0 exist only so the paired mutation can switch a part off.
ORACLE_REQUIRE_ALLOC=1; ORACLE_REQUIRE_RC0=1; ORACLE_REQUIRE_NO_OUTSIDE=1
oracle() { # <rc> <allocs-in-sandbox> <leftovers> [<allocs-outside-sandbox>]
  local rc="$1" alloc="$2" left="$3" outside="${4:-0}"
  [ "$ORACLE_REQUIRE_RC0" = 0 ] || [ "$rc" -eq 0 ] || return 1
  [ "$ORACLE_REQUIRE_ALLOC" = 0 ] || [ "$alloc" -ge 1 ] || return 1
  [ "$ORACLE_REQUIRE_NO_OUTSIDE" = 0 ] || [ "$outside" -eq 0 ] || return 1
  [ "$left" -eq 0 ]
}

# observe <label> <timeout> <cmd...> : run under a fresh sandbox TMPDIR, set LAST_RC/LAST_ALLOC/LAST_N/LAST_OUT
observe() {
  local label="$1" to="$2" d log n rc a o; shift 2
  d="$(mktemp -d "$SB/case.XXXXXX")"; log="$d.alloc.log"; : > "$log"
  ( cd "$TREE" && TMPDIR="$d" PATH="$SB/shim:$PATH" REAL_MKTEMP_BIN="$REAL_MKTEMP" MKTEMP_ALLOC_LOG="$log" \
      timeout "$to" "$@" >/dev/null 2>&1 ); rc=$?
  n="$(find "$d" -mindepth 1 -maxdepth 1 | wc -l)"
  a="$(grep -c -F -e "$d/" "$log" 2>/dev/null || true)"; a="${a:-0}"
  o="$(grep -c -v -F -e "$d/" "$log" 2>/dev/null || true)"; o="${o:-0}"      # (d): every logged allocation NOT under the sandbox
  echo "  [$label rc=$rc allocs-in-sandbox=$a allocs-OUTSIDE-sandbox=$o leftovers=$n]" >&2
  LAST_RC=$rc; LAST_ALLOC=$a; LAST_N=$n; LAST_OUT=$o
}

# ---- 1. validate the oracle against golden fixtures (expected verdict: good / bad) ----------
LIB="$REPO_HERE/scripts/lib/tmp_run_dir.sh"
mkdir -p "$SB/outside"   # a directory that is NOT inside any case sandbox: the target of the golden-bad outside allocation
declare -a FX_NAME=() FX_WANT=() FX_RC=() FX_ALLOC=() FX_LEFT=() FX_OUT=()
fixture() { # fixture <name> <want good|bad> <bash-body>
  observe "fixture:$1" 30 env LIB="$LIB" OUTSIDE="$SB/outside" bash -c "$3"
  FX_NAME+=("$1"); FX_WANT+=("$2"); FX_RC+=("$LAST_RC"); FX_ALLOC+=("$LAST_ALLOC"); FX_LEFT+=("$LAST_N"); FX_OUT+=("$LAST_OUT")
}
fixture good-helper          good '. "$LIB"; tmp_run_dir_init g; a="$(mktemp -d)"; : > "$a/f"'
fixture good-alloc-and-clean good 'd="$(mktemp -d)"; : > "$d/f"; rm "$d/f"; rmdir "$d"'
fixture bad-leaker           bad  'mktemp -d >/dev/null; mktemp -d >/dev/null'
fixture bad-no-allocation    bad  'true'
fixture bad-nonzero-exit     bad  'd="$(mktemp -d)"; rmdir "$d"; exit 3'
fixture bad-leaks-outside    bad  'a="$(mktemp -d)"; rmdir "$a"; mktemp -d "$OUTSIDE/leak.XXXXXX" >/dev/null'

# golden_mismatches: how many fixtures the CURRENT oracle settings judge wrongly
golden_mismatches() {
  local i v bad=0
  for i in "${!FX_NAME[@]}"; do
    if oracle "${FX_RC[$i]}" "${FX_ALLOC[$i]}" "${FX_LEFT[$i]}" "${FX_OUT[$i]}"; then v=good; else v=bad; fi
    [ "$v" = "${FX_WANT[$i]}" ] || { bad=$((bad+1)); echo "  [oracle judged ${FX_NAME[$i]} as $v, want ${FX_WANT[$i]}]" >&2; }
  done
  return "$bad"
}
# positive control for the shim itself: the good fixtures must have been SEEN allocating
[ "${FX_ALLOC[0]}" -ge 1 ] && [ "${FX_ALLOC[1]}" -ge 1 ] && ok "shim sees allocations inside the sandbox (helper fixture $((FX_ALLOC[0])), plain fixture $((FX_ALLOC[1])))" \
  || no "shim saw no allocation for the good fixtures (${FX_ALLOC[0]}/${FX_ALLOC[1]})"
# positive control for part (d): the golden-bad outside fixture must have been SEEN allocating outside, the good ones must not
{ [ "${FX_OUT[5]}" -ge 1 ] && [ "${FX_OUT[0]}" -eq 0 ] && [ "${FX_OUT[1]}" -eq 0 ]; } && ok "shim sees the allocation OUTSIDE the sandbox of the bad fixture (${FX_OUT[5]}) and none for the good ones (${FX_OUT[0]}/${FX_OUT[1]})" \
  || no "shim outside-allocation control failed (bad=${FX_OUT[5]:-?} good=${FX_OUT[0]:-?}/${FX_OUT[1]:-?})"
golden_mismatches 2>&1 && ok "oracle judges all ${#FX_NAME[@]} golden fixtures correctly (2 good PASS, 4 bad FAIL)" || no "oracle mis-judges a golden fixture"
# paired mutations of the oracle: dropping the allocation part, or the exit-code part, must be CAUGHT by the goldens
ORACLE_REQUIRE_ALLOC=0; golden_mismatches 2>/dev/null; m=$?; ORACLE_REQUIRE_ALLOC=1
[ "$m" -ge 1 ] && ok "mutation 'oracle ignores allocation' is caught by the goldens ($m mismatch)" || no "mutation 'oracle ignores allocation' SURVIVED"
ORACLE_REQUIRE_RC0=0; golden_mismatches 2>/dev/null; m=$?; ORACLE_REQUIRE_RC0=1
[ "$m" -ge 1 ] && ok "mutation 'oracle ignores exit code' is caught by the goldens ($m mismatch)" || no "mutation 'oracle ignores exit code' SURVIVED"
ORACLE_REQUIRE_NO_OUTSIDE=0; golden_mismatches 2>/dev/null; m=$?; ORACLE_REQUIRE_NO_OUTSIDE=1
[ "$m" -ge 1 ] && ok "mutation 'oracle ignores allocations outside the sandbox' is caught by the goldens ($m mismatch)" || no "mutation 'oracle ignores allocations outside the sandbox' SURVIVED"

# ---- 2. the real inspected tests ------------------------------------------------------------
for t in tests/prompts/test_rotate_unit.sh tests/jev/test_jev_place_nli.sh; do
  if [ ! -f "$TREE/$t" ]; then no "$t missing in tree"; continue; fi
  observe "$t" 110 bash "$t"
  if oracle "$LAST_RC" "$LAST_ALLOC" "$LAST_N" "$LAST_OUT"; then
    ok "$t: rc=0, allocated $LAST_ALLOC inside the sandbox, 0 outside, leaves 0"
  else
    no "$t: rc=$LAST_RC (want 0), allocs-in-sandbox=$LAST_ALLOC (want >=1), allocs-OUTSIDE-sandbox=$LAST_OUT (want 0), leftovers=$LAST_N (want 0)"
  fi
done
echo "RESULT: test_tmp_no_leak pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
