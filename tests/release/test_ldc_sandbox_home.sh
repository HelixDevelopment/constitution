#!/usr/bin/env bash
# tests/release/test_ldc_sandbox_home.sh - tests of the /home check of the landing-check judge sandbox probe (CON-PENDING-V74-LDC-SANDBOX-HOME-BLIND).
# Defect: scripts/release/lib/ldc_sandbox.sh mounts a tmpfs /home and binds C, its object dirs and S at their own paths; when one of them is under
# /home, bwrap creates the ancestor directories as stubs inside the tmpfs /home, so the probe's old assertion (/home holds exactly `sandbox`)
# failed and every judge run on a clone under /home was BLIND (exit 2).
# Class (section 11.4.289(C)): the L* cases run the REAL bubblewrap chain (real git repo, real bwrap, real systemd-run scope, no double);
# the N* cases are GATE-LOGIC tests of the checker function on a hand-written probe output (negative controls: host home content must still fail).
# Usage: bash tests/release/test_ldc_sandbox_home.sh      LDC_SB_LIB=<path> tests another copy of the library (used to capture the RED on the pre-fix library). LDC_TEST_NO_LOAD_WAIT=1 skips the wait for load < 28.
# Exit 0 all pass, 1 a case failed; prints "RESULT: pass=N fail=M".
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
LIB="${LDC_SB_LIB:-$ROOT/scripts/release/lib/ldc_sandbox.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
. "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null
WH=""; WT=""
cleanup(){ [ -n "${WH:-}" ] && [ -d "$WH" ] && safe_rm_rf "$WH" 2>/dev/null; [ -n "${WT:-}" ] && [ -d "$WT" ] && safe_rm_rf "$WT" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main)

wait_load() { # wait (at most 40 min) for the host load to drop under 28; a judge run on a saturated host is not a fair test
  local i l
  for ((i = 0; i < 240; i++)); do l=$(cut -d. -f1 /proc/loadavg); [ "$l" -lt 28 ] && return 0; sleep 10; done; return 1
}

mkfix() { # mkfix <root>: C (a git clone with one commit), L, G dir, S0 staging dir, W work dir under <root>
  local r=$1; mkdir -p "$r/c" "$r/l" "$r/g" "$r/s/_probe" "$r/w"
  "${G[@]}" init -q "$r/c" && ( cd "$r/c" && echo x > f && "${G[@]}" add -A && "${G[@]}" commit -q -m base )
}
run_probe() { # run_probe <root>: init + probe through the real chain; echoes "rc|why"
  local r=$1
  ( . "$LIB"; ldc_sb_init "$r/c" "$r/l" "$r/g" || { echo "1|init: $SB_WHY"; exit 0; }
    ldc_sb_probe "$r/s/_probe" "$r/w"; rc=$?; ldc_sb_release; echo "$rc|${SB_WHY:-}|${SB_SCOPE_MODE:-}" ) 2>&1 | tail -1
}

# ---- L: real chain
[ "${LDC_TEST_NO_LOAD_WAIT:-0}" = 1 ] || wait_load || echo "NOTE load stayed high for 40 min; running anyway"
HB="${HOME:-}"
case "$HB" in
  /home/*) WH="$(mktemp -d "$HB/.cache/ldc_home_test.XXXXXX" 2>/dev/null || mktemp -d "$HB/ldc_home_test.XXXXXX")"; : "${WH:?}"
           mkfix "$WH"; r=$(run_probe "$WH"); chk "L1 probe passes with C, S and object dirs under /home" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)" ;;
  *) echo "SKIP L1 (HOME is not under /home: $HB)" ;;
esac
WT="$(mktemp -d /tmp/ldc_home_test.XXXXXX)"; : "${WT:?}"
mkfix "$WT"; r=$(run_probe "$WT"); chk "L2 probe passes with C, S and object dirs under /tmp" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"

# ---- N: checker on hand-written probe output. SB_C=/home/u/p/c, S=/home/u/p/s/_probe, objdir /home/u/p/c/.git/objects
chkout() { # chkout <name> <want rc> <output file content>
  local f="$WT/out.$RANDOM"; printf '%s\n' "$3" > "$f"
  ( . "$LIB"; SB_C=/home/u/p/c; SB_OBJDIRS=(/home/u/p/c/.git/objects); ldc_sb_home_check "$f" /home/u/p/s/_probe ) >/dev/null 2>&1; chk "$1" "$?" "$2"
}
GOOD='home=tmpfs [sandbox u ]
hwe=/home|sandbox
hwe=/home|u
hwt=/home/u|tmpfs
hwe=/home/u|p
hwt=/home/u/p|tmpfs
hwe=/home/u/p|c
hwe=/home/u/p|s
hwt=/home/u/p/s|tmpfs
hwe=/home/u/p/s|_probe'
chkout "N0 exact expected layout passes" 0 "$GOOD"
chkout "N1 /home not a tmpfs fails" 1 "${GOOD/home=tmpfs/home=ext4}"
chkout "N2 extra host entry in /home fails" 1 "$GOOD
hwe=/home|victim"
chkout "N3 host file in an ancestor stub fails" 1 "$GOOD
hwe=/home/u|.ssh"
chkout "N4 ancestor stub not a tmpfs fails" 1 "${GOOD/hwt=\/home\/u|tmpfs/hwt=/home/u|ext4}"
chkout "N5 missing sandbox dir fails" 1 "${GOOD/hwe=\/home|sandbox/}"
chkout "N6 ancestor stub reported as a non-directory fails" 1 "${GOOD/hwt=\/home\/u\/p|tmpfs/hwt=/home/u/p|notdir}"
chkout "N7 an ancestor that was not reported fails" 1 "${GOOD/hwt=\/home\/u\/p\/s|tmpfs/}"
chkout "N8 no hwe lines at all (old-style output) fails" 1 'home=tmpfs [sandbox u ]'
chk "N9 a layout with no bound path under /home still demands exactly sandbox" "$( ( . "$LIB"; SB_C=/tmp/c; SB_OBJDIRS=(/tmp/c/.git/objects); printf 'home=tmpfs [sandbox ]\nhwe=/home|sandbox\n' > "$WT/o9"; ldc_sb_home_check "$WT/o9" /tmp/s >/dev/null 2>&1; echo $? ) )" 0
chk "N10 with no bound path under /home a host entry fails" "$( ( . "$LIB"; SB_C=/tmp/c; SB_OBJDIRS=(/tmp/c/.git/objects); printf 'home=tmpfs [sandbox u ]\nhwe=/home|sandbox\nhwe=/home|u\n' > "$WT/o10"; ldc_sb_home_check "$WT/o10" /tmp/s >/dev/null 2>&1; echo $? ) )" 1
chk "N11 a path with .. is refused (fail closed)" "$( ( . "$LIB"; SB_C=/home/u/../v/c; SB_OBJDIRS=(); ldc_sb_home_expect /tmp/s >/dev/null 2>&1; echo $? ) )" 1

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
