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
WH=""; WT=""; WTP=""; WXS=()
# safe_rm_rf refuses paths shallower than 3 components (review F4): every scratch tree is a child of a mktemp parent, removed with rmdir afterwards.
cleanup(){
  local x
  [ -n "${WH:-}" ] && [ -d "$WH" ] && safe_rm_rf "$WH" || true
  [ -n "${WT:-}" ] && [ -d "$WT" ] && safe_rm_rf "$WT" || true
  [ -n "${WTP:-}" ] && [ -d "$WTP" ] && rmdir -- "$WTP" 2>/dev/null
  for x in "${WXS[@]}"; do [ -d "$x" ] && safe_rm_rf "$x"; done
  return 0
}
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
WTP="$(mktemp -d /tmp/ldc_home_test.XXXXXX)"; : "${WTP:?}"; WT="$WTP/r"; mkdir "$WT"
mkfix "$WT"; r=$(run_probe "$WT"); chk "L2 probe passes with C, S and object dirs under /tmp" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"

# ---- N: checker on hand-written probe output. SB_C=/home/u/p/c, S=/home/u/p/s/_probe, objdir /home/u/p/c/.git/objects
chkout() { # chkout <name> <want rc> <output file content>
  local f="$WT/out.$RANDOM"; printf '%s\n' "$3" > "$f"
  ( . "$LIB"; SB_C=/home/u/p/c; SB_OBJDIRS=(/home/u/p/c/.git/objects); ldc_sb_home_check "$f" /home/u/p/s/_probe ) >/dev/null 2>&1; chk "$1" "$?" "$2"
}
GOOD='home=tmpfs [sandbox u ]
sbx=tmpfs []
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
chk "N9 a layout with no bound path under /home still demands exactly sandbox" "$( ( . "$LIB"; SB_C=/tmp/c; SB_OBJDIRS=(/tmp/c/.git/objects); printf 'home=tmpfs [sandbox ]\nsbx=tmpfs []\nhwe=/home|sandbox\n' > "$WT/o9"; ldc_sb_home_check "$WT/o9" /tmp/s >/dev/null 2>&1; echo $? ) )" 0
chk "N10 with no bound path under /home a host entry fails" "$( ( . "$LIB"; SB_C=/tmp/c; SB_OBJDIRS=(/tmp/c/.git/objects); printf 'home=tmpfs [sandbox u ]\nsbx=tmpfs []\nhwe=/home|sandbox\nhwe=/home|u\n' > "$WT/o10"; ldc_sb_home_check "$WT/o10" /tmp/s >/dev/null 2>&1; echo $? ) )" 1
chk "N11 a path with .. is refused (fail closed)" "$( ( . "$LIB"; SB_C=/home/u/../v/c; SB_OBJDIRS=(); ldc_sb_home_expect /tmp/s >/dev/null 2>&1; echo $? ) )" 1

# F7: /home/sandbox must be an empty tmpfs dir
chkout "N12 content in /home/sandbox fails" 1 "${GOOD/sbx=tmpfs []/sbx=tmpfs [loot ]}"
chkout "N13 /home/sandbox not a tmpfs fails" 1 "${GOOD/sbx=tmpfs []/sbx=ext4 []}"
chkout "N14 no sbx line fails" 1 "${GOOD/sbx=tmpfs []/}"
# F5: every unnormalised-path refusal of ldc_sb_home_expect has its own case (the .. case is N11)
nx() { ( . "$LIB"; SB_C=$1; SB_OBJDIRS=(); ldc_sb_home_expect /tmp/s >/dev/null 2>&1; echo $? ); }
chk "N15 a path with // is refused" "$(nx /home/u//c)" 1
chk "N16 a path with /./ is refused" "$(nx /home/u/./c)" 1
chk "N17 a path with a newline is refused" "$(nx $'/home/u/c\nx')" 1
chk "N18 a path ending in /. is refused" "$(nx /home/u/c/.)" 1
chk "N19 a path ending in /.. is refused" "$(nx /home/u/c/..)" 1
chk "N20 a clean path is accepted" "$(nx /home/u/c)" 0
chk "N21 a bound path under /home/sandbox is refused" "$(nx /home/sandbox/c)" 1

# ---- O: ldc_sb_objdir_check (F1), gate-logic on real directories
oc() { ( . "$LIB"; SB_C=${OC_C:-$WT/c}; SB_UID=$(id -u); SB_CUR_S=${OC_S:-}; ldc_sb_objdir_check "$1" >/dev/null 2>&1; echo $? ); }
mkdir -p "$WT/o/good/objects/ab" "$WT/o/good/objects/pack" "$WT/o/good/objects/info" "$WT/o/bad1/objects" "$WT/o/bad2/objects" "$WT/o/notobj" "$WT/o/bad3/objects/info" "$WT/o/bad4/objects"
: > "$WT/o/good/objects/info/alternates"; : > "$WT/o/good/objects/tmp_obj_X"
: > "$WT/o/bad1/objects/id_rsa"; : > "$WT/o/bad3/objects/info/secret"; ln -s "$WT/o/good/objects" "$WT/o/bad4/objects/ab"
chk "O1 a git-shaped object dir is accepted" "$(oc "$WT/o/good/objects")" 0
chk "O2 an object dir holding a foreign file is refused" "$(oc "$WT/o/bad1/objects")" 1
chk "O3 a directory not named objects is refused" "$(oc "$WT/o/notobj")" 1
chk "O4 info holding a foreign file is refused" "$(oc "$WT/o/bad3/objects")" 1
chk "O5 a symlinked entry is refused" "$(oc "$WT/o/bad4/objects")" 1
ln -s "$WT/o/good/objects" "$WT/o/lnk_objects"; mkdir -p "$WT/o/lnkd"; ln -s "$WT/o/good/objects" "$WT/o/lnkd/objects"
chk "O6 an object dir that is a symlink is refused" "$(oc "$WT/o/lnkd/objects")" 1
chk "O7 an object dir that is an ancestor of C is refused" "$(OC_C=$WT/o/good/objects/ab/c oc "$WT/o/good/objects")" 1
chk "O8 an object dir that is an ancestor of S is refused" "$(OC_S=$WT/o/good/objects/pack/s oc "$WT/o/good/objects")" 1
chk "O9 a relative object dir is refused" "$(oc objects)" 1
mkdir -p "$WT/hh/objects/ab"
chk "O10 an object dir that is an ancestor of HOME is refused" "$( ( HOME=$WT/hh/objects/ab; oc "$WT/hh/objects" ) )" 1
chk "O11 an object dir that equals HOME is refused" "$( ( HOME=$WT/hh/objects; oc "$WT/hh/objects" ) )" 1
chk "O12 the same dir is accepted when HOME is elsewhere" "$( ( HOME=$WT/o/good; oc "$WT/hh/objects" ) )" 0

# ---- A: the alternates chain through the REAL bwrap chain (review F1). An alternate in C/.git/objects/info/alternates must never expose real-home-like content.
mkalt() { # mkalt <root> <alternate path>
  mkfix "$1"; printf '%s\n' "$2" > "$1/c/.git/objects/info/alternates"
}
FH="$WT/fh"; mkdir -p "$FH/u/.ssh" "$FH/u/objects" "$FH/objects/ab"; echo canary > "$FH/u/.ssh/id_rsa"; echo canary > "$FH/u/objects/CANARY"
mkdir -p "$WT/a1" "$WT/a2" "$WT/a3" "$WT/a4" "$WT/a5" "$WT/a6" "$WT/a7"; mkdir -p "$WT/alt_ok/objects/ab"
mkalt "$WT/a1" "$WT/alt_ok/objects"; r=$(run_probe "$WT/a1"); chk "A1 a git-shaped alternate in another dir passes" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"
mkalt "$WT/a2" "$FH/u/objects"; r=$(run_probe "$WT/a2"); chk "A2 an alternate named objects holding a foreign file (fake real home) is refused" "${r%%|*}" 1
case "$r" in "1|init:"*) ok "A2b the refusal happens at ldc_sb_init, before any sandbox is launched" ;; *) bad "A2b the refusal happens at ldc_sb_init (got '$r')" ;; esac
mkalt "$WT/a3" "$FH/u"; r=$(run_probe "$WT/a3"); chk "A3 an alternate that is a fake home dir itself is refused" "${r%%|*}" 1
mkalt "$WT/a4" "$FH/u/.ssh"; r=$(run_probe "$WT/a4"); chk "A4 an alternate that is a .ssh-like dir is refused" "${r%%|*}" 1
mkalt "$WT/a5" "$FH/objects"; r=$(HOME="$FH/objects/ab" run_probe "$WT/a5"); chk "A5 a shaped alternate that is an ancestor of HOME is refused" "${r%%|*}" 1
mkalt "$WT/a6" "$FH/objects"; r=$(HOME="$FH/objects" run_probe "$WT/a6"); chk "A6 a shaped alternate that equals HOME is refused" "${r%%|*}" 1
# symlink swap / content swap between init and probe
swap_probe() { # swap_probe <root> <mode>: init, then change the alternate, then probe
  local r=$1 m=$2 alt="$1/altdir/objects"
  ( . "$LIB"; ldc_sb_init "$r/c" "$r/l" "$r/g" || { echo "1|init: $SB_WHY"; exit 0; }
    case "$m" in
      symlink) safe_rm_rf "$alt"; ln -s "$FH/u/objects" "$alt" ;;
      content) : > "$alt/id_rsa_canary" ;;
      parent) safe_rm_rf "$r/altdir"; ln -s "$WT/alt_ok" "$r/altdir" ;;
    esac
    ldc_sb_probe "$r/s/_probe" "$r/w"; rc=$?; ldc_sb_release; echo "$rc|${SB_WHY:-}" ) 2>&1 | tail -1
}
mkdir -p "$WT/a7/altdir/objects/ab"; mkalt "$WT/a7" "$WT/a7/altdir/objects"; r=$(swap_probe "$WT/a7" none); chk "A7 control: no swap passes" "${r%%|*}" 0
mkdir -p "$WT/a8/altdir/objects/ab"; mkalt "$WT/a8" "$WT/a8/altdir/objects"; r=$(swap_probe "$WT/a8" symlink); chk "A8 symlink swapped in after init is refused at launch" "${r%%|*}" 1
mkdir -p "$WT/a9/altdir/objects/ab"; mkalt "$WT/a9" "$WT/a9/altdir/objects"; r=$(swap_probe "$WT/a9" content); chk "A9 foreign content added after init is refused at launch" "${r%%|*}" 1
mkdir -p "$WT/a11/altdir/objects/ab"; mkalt "$WT/a11" "$WT/a11/altdir/objects"; r=$(swap_probe "$WT/a11" parent); chk "A11 a parent directory swapped for a symlink to another shaped dir is refused (resolved-path check)" "${r%%|*}" 1
case "$HB" in /home/*)
  mkdir -p "$WH/a10"; mkalt "$WH/a10" "$WT/fh/u/objects"
  r=$(run_probe "$WH/a10"); chk "A10 under /home: an alternate with a foreign file is refused" "${r%%|*}" 1 ;;
esac

# ---- R: real chain, an extra bind of a host dir under /home (review F2): the /home check must notice it through the whole chain
LEAK="$WT/leakdir"; mkdir -p "$LEAK"; echo canary > "$LEAK/secret"
mkfix "$WT/rl"
r=$( ( . "$LIB"; eval "$(declare -f ldc_sb_bwrap_args | sed '1s/ldc_sb_bwrap_args/ldc_sb_bwrap_args_orig/')"
       ldc_sb_bwrap_args() { ldc_sb_bwrap_args_orig "$@"; SB_BW+=(--ro-bind "$LEAK" /home/leak); }
       ldc_sb_init "$WT/rl/c" "$WT/rl/l" "$WT/rl/g" || { echo "9|init"; exit 0; }
       ldc_sb_probe "$WT/rl/s/_probe" "$WT/rl/w"; echo "$?|${SB_WHY:-}" ) 2>&1 | tail -1 )
chk "R1 an extra host dir bound at /home/leak makes the real-chain probe BLIND" "${r%%|*}" 1
case "$r" in *"/home"*) ok "R1b the refusal names /home" ;; *) bad "R1b the refusal names /home (got '$r')" ;; esac

# ---- H: the probe script itself run on the host (it prints what it sees): a non-tmpfs stub and a symlink stub must be reported as such (review F5/F6)
PROBE_SH="$( . "$LIB"; printf '%s' "$LDC_SB_PROBE_SH" )"
mkdir -p "$WT/hc" "$WT/hs"
hp() { timeout 30 bash -c "$PROBE_SH" _ "$WT/hc" "$WT/hs" 1 1 "$1" 2>/dev/null; }
NT=""
for cand in "$HB/.cache" /var/tmp "$ROOT"; do
  [ -d "$cand" ] && [ "$(stat -f -c %T "$cand")" != tmpfs ] && { NT=$(mktemp -d "$cand/ldc_home_nt.XXXXXX") && WXS+=("$NT") ; break; }
done
if [ -n "$NT" ]; then
  want="hwt=$NT|$(stat -f -c %T "$NT")"
  case "$(hp "$NT")" in *"$want"*) ok "H1 the probe reports the real filesystem type of a stub ($want)" ;; *) bad "H1 the probe reports the real filesystem type of a stub" ;; esac
  case "$(hp "$NT")" in *"hwt=$NT|tmpfs"*) bad "H2 a non-tmpfs stub is not reported as tmpfs" ;; *) ok "H2 a non-tmpfs stub is not reported as tmpfs" ;; esac
else echo "SKIP H1 H2 (no non-tmpfs directory found)"; fi
ln -s "$WT/hs" "$WT/hlink"
case "$(hp "$WT/hlink")" in *"hwt=$WT/hlink|notdir"*) ok "H3 a symlink stub is reported as notdir" ;; *) bad "H3 a symlink stub is reported as notdir" ;; esac

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
