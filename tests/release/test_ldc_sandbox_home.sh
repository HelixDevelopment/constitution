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
# LDC_TEST_SKIP_REAL=1 skips every case that runs the real bubblewrap chain (L, A, R); used to run the gate-logic cases alone (mutant runs).
real() { [ "${LDC_TEST_SKIP_REAL:-0}" != 1 ]; }
real && { [ "${LDC_TEST_NO_LOAD_WAIT:-0}" = 1 ] || wait_load || echo "NOTE load stayed high for 40 min; running anyway"; }
HB="${HOME:-}"
WTP="$(mktemp -d /tmp/ldc_home_test.XXXXXX)"; : "${WTP:?}"; WT="$WTP/r"; mkdir "$WT"
if real; then
  case "$HB" in
    /home/*) WH="$(mktemp -d "$HB/.cache/ldc_home_test.XXXXXX" 2>/dev/null || mktemp -d "$HB/ldc_home_test.XXXXXX")"; : "${WH:?}"
             mkfix "$WH"; r=$(run_probe "$WH"); chk "L1 probe passes with C, S and object dirs under /home" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)" ;;
    *) echo "SKIP L1 (HOME is not under /home: $HB)" ;;
  esac
  mkfix "$WT"; r=$(run_probe "$WT"); chk "L2 probe passes with C, S and object dirs under /tmp" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"
else mkfix "$WT"; echo "SKIP L1 L2 (LDC_TEST_SKIP_REAL=1)"; fi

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
: > "$WT/o/good/objects/info/alternates"; : > "$WT/o/good/objects/tmp_obj_aB3dE9"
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

# ---- P: the classes of files git itself writes in an object dir, and what is still refused (PR 206 round 2: R2-1, R2-2, R2-3, R2-4)
# Derivation of the accepted set (NOT all of it from the strace: pack/loose-<hash>.* and pack/.tmp-<pid>-pack-<hash>.promisor were found by a REAL maintenance run, round 3 R3-1/R3-2, see the library comment): strace -f (openat, mkdir, rename, unlink) of git 2.53.0 running commit, add with core.fsyncMethod=batch, gc, maintenance
# run --task=gc/commit-graph/loose-objects/incremental-repack, commit-graph write (split and not), repack -adb, --cruft, --geometric --write-midx,
# multi-pack-index write (--bitmap, --incremental), update-server-info, push to a bare repo (quarantine dir), index-pack --rev-index, plus the name templates
# in the git binary (strings): tmp_obj_XXXXXX, pack/tmp_{pack,idx,rev,bitmap,mtimes}_XXXXXX, .tmp-%d-pack, info/commit-graphs/tmp_graph_XXXXXX,
# pack/multi-pack-index.d/tmp_midx_XXXXXX, tmp_objdir-%s-XXXXXX, bulk_fsync_XXXXXX, bitmap-ref-tips, info/packs_XXXXXX, objects/loose-object-idx.
H40=$(printf 'c%.0s' $(seq 40)); H64=$(printf 'd%.0s' $(seq 64)); L38=$(printf 'e%.0s' $(seq 38)); L62=$(printf 'f%.0s' $(seq 62)); TX=aB3dE9
mkdir -p "$WT/p"
pod() { # pod <name> <rel>...: a fresh object dir $WT/p/<name>/objects holding the entries (trailing / = a directory); prints its path
  local n=$1 d="$WT/p/$1/objects" x; shift; mkdir -p "$d"
  for x in "$@"; do case "$x" in */) mkdir -p "$d/$x" ;; *) mkdir -p "$d/$(dirname "$x")"; : > "$d/$x" ;; esac; done
  printf '%s' "$d"
}
pacc() { chk "P $1 (git-written files are accepted)" "$(oc "$(pod "$@")")" 0; }
pacc lock-maintenance maintenance.lock
pacc lock-commit-graph info/commit-graph.lock
pacc info-family info/alternates info/packs info/commit-graph info/commit-graph.lock info/packs_$TX info/commit-graphs/ info/commit-graphs/commit-graph-chain info/commit-graphs/commit-graph-chain.lock "info/commit-graphs/graph-$H40.graph" "info/commit-graphs/graph-$H64.graph" info/commit-graphs/tmp_graph_$TX
pacc pack-family "pack/pack-$H40.pack" "pack/pack-$H40.idx" "pack/pack-$H40.rev" "pack/pack-$H40.bitmap" "pack/pack-$H40.keep" "pack/pack-$H40.promisor" "pack/pack-$H40.mtimes" "pack/pack-$H64.idx" pack/tmp_pack_$TX pack/tmp_idx_$TX pack/tmp_rev_$TX pack/tmp_bitmap_$TX pack/tmp_mtimes_$TX "pack/.tmp-4242-pack-$H40.pack" "pack/.tmp-4242-pack-$H40.idx" "pack/.tmp-4242-pack-$H40.rev" "pack/.tmp-4242-pack-$H40.bitmap" pack/multi-pack-index pack/multi-pack-index.lock "pack/multi-pack-index-$H40.bitmap" "pack/multi-pack-index-$H40.rev" pack/multi-pack-index.d/multi-pack-index-chain pack/multi-pack-index.d/multi-pack-index-chain.lock "pack/multi-pack-index.d/multi-pack-index-$H40.midx" "pack/multi-pack-index.d/multi-pack-index-$H40.bitmap" pack/multi-pack-index.d/tmp_midx_$TX
pacc loose-objects "ab/$L38" "cd/$L62" ab/tmp_obj_$TX tmp_obj_$TX
pacc quarantine "tmp_objdir-incoming-$TX/ab/$L38" "tmp_objdir-incoming-$TX/pack/pack-$H40.pack" "tmp_objdir-incoming-$TX/info/alternates" "tmp_objdir-incoming-$TX/info/commit-graphs/commit-graph-chain" "incoming-$TX/ab/$L38"
pacc bulk-fsync "tmp_objdir-bulk-fsync-$TX/bulk_fsync_$TX" "tmp_objdir-bulk-fsync-$TX/pack/"
pacc misc-temp bitmap-ref-tips_$TX loose-object-idx loose-object-idx.lock
# a real git repository after the whole battery: every object dir git produced must be accepted
RG="$WT/p/realgit"; mkdir -p "$RG"; "${G[@]}" init -q "$RG/r" && (
  cd "$RG/r" && for i in 1 2 3 4 5; do echo $i > f$i; "${G[@]}" add -A; "${G[@]}" commit -q -m c$i; done
  "${G[@]}" init -q --bare "$RG/bare"
  "${G[@]}" gc -q; "${G[@]}" maintenance run --task=commit-graph; "${G[@]}" commit-graph write --reachable --split
  "${G[@]}" repack -adbq; "${G[@]}" repack -adq --cruft; "${G[@]}" repack -q --geometric=2 -d --write-midx; "${G[@]}" multi-pack-index write --bitmap
  "${G[@]}" update-server-info; "${G[@]}" push -q "$RG/bare" HEAD:refs/heads/x ) >/dev/null 2>&1
chk "P real-git-battery an object dir after gc, commit-graph, repack -adb, cruft, geometric midx, update-server-info is accepted" "$(oc "$RG/r/.git/objects")" 0
chk "P real-git-bare a bare repository that received a push is accepted" "$(oc "$RG/bare/objects")" 0
# R3-1 (PR 206 round 3): what `git maintenance start` sets up (maintenance.strategy=incremental) writes pack/loose-<hash>.{pack,idx,rev} and keeps them
MT="$WT/p/maint"; mkdir -p "$MT"; "${G[@]}" init -q "$MT/src" && (
  cd "$MT/src" && for i in 1 2 3; do echo $i > f$i; "${G[@]}" add -A; "${G[@]}" commit -q -m c$i; done; "${G[@]}" gc -q
  echo n > n; "${G[@]}" add -A; "${G[@]}" commit -q -m n; "${G[@]}" config maintenance.strategy incremental
  "${G[@]}" clone -q --shared "$MT/src" "$MT/c"; "${G[@]}" maintenance run --schedule=daily --quiet; "${G[@]}" maintenance run --schedule=daily --quiet ) >/dev/null 2>&1
ls "$MT/src/.git/objects/pack" | grep -q '^loose-' && ok "P R3-1 precondition: the real incremental maintenance wrote pack/loose-<hash> files" || bad "P R3-1 precondition: the real incremental maintenance wrote pack/loose-<hash> files"
chk "P R3-1 an object dir after two real 'git maintenance run --schedule=daily' (incremental strategy) is accepted" "$(oc "$MT/src/.git/objects")" 0
chk "P R3-1 a --shared clone of that repository (alternates to the maintained dir) is accepted by ldc_sb_build_gitdir" "$( ( . "$LIB"; SB_UID=$(id -u); SB_CUR_S=; SB_C=$MT/c; mkdir -p "$MT/G"; ldc_sb_build_gitdir "$MT/c" "$MT/G" >/dev/null 2>&1; echo $? ) )" 0
pacc loose-pack-family "pack/loose-$H40.pack" "pack/loose-$H40.idx" "pack/loose-$H40.rev" "pack/loose-$H64.idx"
pacc tmp-promisor "pack/.tmp-4242-pack-$H40.promisor"
# refusals: dotfiles, foreign names, wrong depth, symlinks, special files, newline names
PN=0
pref() { local desc=$1; shift; PN=$((PN+1)); chk "P refuse: $desc" "$(oc "$(pod "pr$PN" "$@")")" 1; }
pref "a .ssh directory holding a key at the top level" .ssh/id_rsa
pref "an empty .ssh directory at the top level" .ssh/
pref "a dotfile at the top level" .hidden
pref "a dotfile in a loose-object dir" ab/.hidden
pref "a dotfile in pack" pack/.hidden
pref "objects/schedule.lock (not observed from git, R3-4)" schedule.lock
pref "a loose- pack file with a non-hash name (R3-1)" pack/loose-x.pack
pref "a loose- pack file with a short hash" pack/loose-abc.idx
pref "a loose- pack file with a foreign extension" "pack/loose-$H40.sh"
pref "a directory named loose-<hash>.pack" "pack/loose-$H40.pack/"
pref "a .tmp-<pid>-pack- file with the loose- prefix" "pack/.tmp-4242-loose-$H40.pack"
pref "a .tmp-<pid>-pack- file with a foreign extension" "pack/.tmp-4242-pack-$H40.sh"
pref "a foreign file in a loose-object dir (R2-4)" ab/id_rsa
pref "a 37-hex name in a loose-object dir" "ab/${L38%?}"
pref "a 3-hex directory" abc/
pref "a directory inside a loose-object dir" "ab/$L38/x"
pref "a foreign file in pack (R2-4)" pack/id_rsa
pref "a pack file with a short hash" pack/pack-abc.pack
pref "a foreign file in info/commit-graphs (R2-4)" info/commit-graphs/id_rsa
pref "a foreign directory in info" info/secret/
pref "a foreign file in a quarantine dir (R2-4)" "tmp_objdir-incoming-$TX/id_rsa"
pref "a .ssh directory in a quarantine dir" "tmp_objdir-incoming-$TX/.ssh/id_rsa"
pref "a foreign file in a bulk-fsync dir" "tmp_objdir-bulk-fsync-$TX/id_rsa"
pref "a tmp_ file with a foreign name" tmp_id_rsa
pref "a lock file that git does not write" id_rsa.lock
pref "a name with a trailing newline" $'maintenance.lock\n'
pref "a name with an embedded newline" $'ab\nmaintenance.lock'
pref "a name whose second line looks like an allowed record" $'x\nfmaintenance.lock'
psym() { # psym <name> <rel of the symlink> [rel parents...]: a shaped dir plus one symlink at <rel> pointing at a real directory
  local d; d=$(pod "$1" "${@:3}"); mkdir -p "$(dirname "$d/$2")"; ln -s "$WT/o/good/objects" "$d/$2"; printf '%s' "$d"
}
chk "P refuse: a symlink named tmp_obj_* at the top level (m6)" "$(oc "$(psym sym1 tmp_obj_$TX)")" 1
chk "P refuse: a symlink named tmp_obj_* in a loose-object dir (m6)" "$(oc "$(psym sym2 ab/tmp_obj_$TX ab/)")" 1
chk "P refuse: a symlink named incoming-* (m6)" "$(oc "$(psym sym3 incoming-$TX)")" 1
chk "P refuse: a symlink named tmp_objdir-* (m6)" "$(oc "$(psym sym4 tmp_objdir-incoming-$TX)")" 1
chk "P refuse: a symlink named maintenance.lock" "$(oc "$(psym sym5 maintenance.lock)")" 1
chk "P refuse: a symlink named loose-<hash>.pack (R3-1)" "$(oc "$(psym sym6b pack/loose-$H40.pack pack/)")" 1
chk "P refuse: a symlink named pack-<hash>.pack" "$(oc "$(psym sym6 pack/pack-$H40.pack pack/)")" 1
chk "P refuse: a symlink named info/alternates" "$(oc "$(psym sym7 info/alternates info/)")" 1
chk "P refuse: a symlink inside a quarantine dir" "$(oc "$(psym sym8 tmp_objdir-incoming-$TX/ab/$L38 tmp_objdir-incoming-$TX/ab/)")" 1
d=$(pod fifo1 ab/); mkfifo "$d/tmp_obj_$TX" 2>/dev/null; chk "P refuse: a fifo named tmp_obj_*" "$(oc "$d")" 1
# R2-3: a directory that cannot be listed must refuse (fail closed), as must a missing find
for x in "" ab pack info; do
  d=$(pod "unl${x:-root}" ab/ pack/ info/); : > "$d/${x:+$x/}id_rsa"; chmod 0311 "$d/$x"
  chk "P refuse: an unlistable dir ('${x:-objects}', mode 0311) holding a secret (R2-3)" "$(oc "$d")" 1
  chmod 0755 "$d/$x"
done
NOFIND="$WT/nofind"; ALLT="$WT/allt"; mkdir -p "$NOFIND" "$ALLT"
for t in id cut tr grep sed awk stat ps sha256sum timeout getent bwrap python3 find; do tp=$(command -v "$t") && { ln -s "$tp" "$ALLT/$t"; [ "$t" = find ] || ln -s "$tp" "$NOFIND/$t"; }; done
chk "P control: object dir check with every tool present accepts a shaped dir" "$( ( . "$LIB"; LDC_SB_PATH=$ALLT; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/o/good/objects" >/dev/null 2>&1; echo $? ) )" 0
chk "P refuse: a missing find makes the object dir check fail closed (R2-3)" "$( ( . "$LIB"; LDC_SB_PATH=$NOFIND; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/o/good/objects" >/dev/null 2>&1; echo $? ) )" 1
FAKEG="$WT/fakegrep"; mkdir -p "$FAKEG"; for t in id cut tr sed awk stat ps sha256sum timeout getent bwrap python3 find; do tp=$(command -v "$t") && ln -s "$tp" "$FAKEG/$t"; done
printf '#!/bin/sh\nwhile IFS= read -r _; do :; done; exit 2\n' > "$FAKEG/grep"; chmod +x "$FAKEG/grep"
chk "P refuse: a grep that fails (status 2) makes the object dir check fail closed" "$( ( . "$LIB"; LDC_SB_PATH=$FAKEG; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/o/good/objects" >/dev/null 2>&1; echo $? ) )" 1
# R3-3: a find that fails once (a directory vanished during a concurrent gc) is retried; one that fails every time still refuses
FLK="$WT/flaky"; mkdir -p "$FLK"; for t in id cut tr grep sed awk stat ps sha256sum timeout getent bwrap python3; do tp=$(command -v "$t") && ln -s "$tp" "$FLK/$t"; done
REALFIND=$(command -v find)
printf '#!/bin/sh\nn=0; [ -r "%s/n" ] && read -r n < "%s/n"; n=$((n+1)); echo $n > "%s/n"\nif [ "$n" -le "$FAILN" ]; then echo "find: vanished" >&2; exit 1; fi\nexec "%s" "$@"\n' "$FLK" "$FLK" "$FLK" "$REALFIND" > "$FLK/find"; chmod +x "$FLK/find"
flk() { rm -f "$FLK/n"; ( . "$LIB"; LDC_SB_PATH=$FLK; FAILN=$1; export FAILN; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$2" >/dev/null 2>&1; echo $? ); }
chk "P R3-3 a find that fails once is retried and the shaped dir is accepted" "$(flk 1 "$WT/o/good/objects")" 0
chk "P R3-3 a find that fails twice is still retried (third attempt)" "$(flk 2 "$WT/o/good/objects")" 0
chk "P R3-3 a find that fails three times refuses (bounded, fail closed)" "$(flk 3 "$WT/o/good/objects")" 1
chk "P R3-3 a find that always fails refuses" "$(flk 99 "$WT/o/good/objects")" 1
chk "P R3-3 a transient find failure does not hide a bad entry (retry then refuse)" "$(flk 1 "$WT/o/bad1/objects")" 1
chk "P control: ldc_sb_tools with every tool present succeeds" "$( ( . "$LIB"; LDC_SB_PATH=$ALLT; ldc_sb_tools >/dev/null 2>&1; echo $? ) )" 0
chk "P refuse: ldc_sb_tools names a missing find (R2-3)" "$( ( . "$LIB"; LDC_SB_PATH=$NOFIND; ldc_sb_tools >/dev/null 2>&1; echo $? ) )" 1
case "$( . "$LIB"; LDC_SB_PATH=$NOFIND; ldc_sb_tools >/dev/null 2>&1; echo "$SB_WHY" )" in *find*) ok "P the missing-find refusal names find" ;; *) bad "P the missing-find refusal names find" ;; esac

# m3 / m4: the home directories the check compares with are the passwd entry and the RESOLVED $HOME, not only the raw $HOME (R2-2)
FB="$WT/fakegetent"; mkdir -p "$FB"; for t in id cut tr grep sed awk stat ps sha256sum timeout bwrap python3 find; do tp=$(command -v "$t") && ln -s "$tp" "$FB/$t"; done
mkdir -p "$WT/hh2/objects/ab"; printf '#!/bin/sh\necho "u:x:%s:%s::%s:/bin/sh"\n' "$(id -u)" "$(id -g)" "$WT/hh2/objects/ab" > "$FB/getent"; chmod +x "$FB/getent"
ln -s "$WT/hh2/objects/ab" "$WT/hlnk"
chk "P m3 control: a shaped dir not covering any home is accepted" "$( ( HOME=$WT/o/good; LDC_SB_PATH=/usr/bin:/bin; . "$LIB"; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/hh2/objects" >/dev/null 2>&1; echo $? ) )" 0
chk "P m3 an object dir that is an ancestor of the PASSWD home is refused" "$( ( HOME=$WT/o/good; . "$LIB"; LDC_SB_PATH=$FB:/usr/bin:/bin; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/hh2/objects" >/dev/null 2>&1; echo $? ) )" 1
chk "P m4 an object dir that is an ancestor of the RESOLVED \$HOME (HOME is a symlink) is refused" "$( ( HOME=$WT/hlnk; . "$LIB"; SB_C=$WT/c; SB_UID=$(id -u); ldc_sb_objdir_check "$WT/hh2/objects" >/dev/null 2>&1; echo $? ) )" 1
# m5: the PRODUCTION path records the staging dir (ldc_sb_bwrap_args), so an object dir that contains it is refused at launch (R2-2)
mkdir -p "$WT/s5/objects/incoming-$TX"
m5=$( ( . "$LIB"; SB_C=$WT/c; SB_UID=$(id -u); SB_TMP_BYTES=4096 SB_HOME_BYTES=4096 SB_G=$WT/g5; SB_OBJDIRS=("$WT/c/.git/objects" "$WT/s5/objects")
        ldc_sb_bwrap_args "$WT/s5/objects/incoming-$TX"; ldc_sb_objdirs_recheck; echo "$?|$SB_WHY" ) 2>&1 | tail -1 )
chk "P m5 an alternate object dir containing the staging dir is refused by the production path (ldc_sb_bwrap_args sets the staging dir)" "${m5%%|*}" 1
case "$m5" in *staging*) ok "P m5b the refusal names the staging dir" ;; *) bad "P m5b the refusal names the staging dir (got '$m5')" ;; esac
# m8: every object dir of a chain is re-checked at launch, not the first two (R2-2)
chain_recheck() { # chain_recheck <name> <mutation index> <mutation>: four shaped dirs, a mutation applied to one of them, then the recheck
  local n=$1 i=$2 m=$3 k; local -a ods=()
  for k in 0 1 2 3; do ods+=("$(pod "$n$k" ab/ pack/ info/)"); done
  ( . "$LIB"; SB_C=$WT/c; SB_UID=$(id -u); SB_CUR_S=""; SB_OBJDIRS=("${ods[@]}")
    case "$m" in
      dot) mkdir -p "${ods[i]}/.ssh"; : > "${ods[i]}/.ssh/id_rsa" ;;
      foreign) : > "${ods[i]}/id_rsa" ;;
      symlink) rmdir "${ods[i]}/ab"; ln -s "$WT/o/good/objects" "${ods[i]}/ab" ;;
      none) : ;;
    esac
    ldc_sb_objdirs_recheck >/dev/null 2>&1; echo $? )
}
chk "P m8 control: an unchanged four-dir chain passes the recheck" "$(chain_recheck ch0 0 none)" 0
for i in 0 1 2 3; do
  chk "P m8 a .ssh entry added to object dir #$i of a four-dir chain is refused by the recheck" "$(chain_recheck chd$i $i dot)" 1
  chk "P m8 a foreign file added to object dir #$i of a four-dir chain is refused by the recheck" "$(chain_recheck chf$i $i foreign)" 1
  chk "P m8 a symlink swapped into object dir #$i of a four-dir chain is refused by the recheck" "$(chain_recheck chs$i $i symlink)" 1
done

if real; then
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

# ---- A12..A16 (PR 206 round 2): the candidate clone is made the way pr_landing_check.sh makes it (git clone --shared --no-checkout), so the source repo's
# object dir is the alternate; git's own files in it (locks, commit-graph, a running maintenance) must not make the judge BLIND, foreign content still must
mkshared() { # mkshared <root> <source repo>
  mkdir -p "$1/l" "$1/g" "$1/s/_probe" "$1/w"; git -c core.hooksPath=/dev/null clone -q --shared --no-checkout -- "$2" "$1/c"
}
SRC="$WT/srcrepo"; mkdir -p "$SRC"; mkfix "$SRC"; SRCC="$SRC/c"
"${G[@]}" -C "$SRCC" gc -q 2>/dev/null; "${G[@]}" -C "$SRCC" commit-graph write --reachable >/dev/null 2>&1
mkdir -p "$WT/a12"; mkshared "$WT/a12" "$SRCC"; r=$(run_probe "$WT/a12"); chk "A12 control: a --shared clone of a repo with a commit-graph and a pack passes the real probe" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"
: > "$SRCC/.git/objects/maintenance.lock"; : > "$SRCC/.git/objects/info/commit-graph.lock"
mkdir -p "$WT/a13"; mkshared "$WT/a13" "$SRCC"; r=$(run_probe "$WT/a13"); chk "A13 a --shared clone whose source holds objects/maintenance.lock and info/commit-graph.lock passes the real probe (R2-1)" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"
rm -f "$SRCC/.git/objects/maintenance.lock" "$SRCC/.git/objects/info/commit-graph.lock"
# A14: while a REAL `git maintenance run --auto --task=gc` holds the lock (a pre-auto-gc hook keeps it running until released)
GL="$WT/gclock"; mkdir -p "$GL"; mkfix "$GL"; GLC="$GL/c"; "${G[@]}" -C "$GLC" repack -q; echo two > "$GLC/f2"; "${G[@]}" -C "$GLC" add -A; "${G[@]}" -C "$GLC" commit -q -m two; "${G[@]}" -C "$GLC" repack -q   # two packs: gc.autoPackLimit=1 makes the auto gc due
mkdir -p "$GLC/.git/hooks"; STOPF="$GL/stop"
printf '#!/bin/sh\ni=0; while [ ! -e "%s" ] && [ $i -lt 1200 ]; do sleep 0.2; i=$((i+1)); done\nexit 0\n' "$STOPF" > "$GLC/.git/hooks/pre-auto-gc"; chmod +x "$GLC/.git/hooks/pre-auto-gc"
( cd "$GLC" && exec "${G[@]}" -c gc.auto=1 -c gc.autoPackLimit=1 maintenance run --auto --task=gc ) >"$GL/gc.out" 2>&1 &
GCP=$!; seen=0; for _ in $(seq 1 100); do [ -e "$GLC/.git/objects/maintenance.lock" ] && { seen=1; break; }; sleep 0.2; done
if [ "$seen" = 1 ]; then
  mkdir -p "$WT/a14"; mkshared "$WT/a14" "$GLC"; r=$(run_probe "$WT/a14"); chk "A14 a --shared clone made while a real git maintenance run holds objects/maintenance.lock passes the real probe (R2-1)" "${r%%|*}" 0; [ "${r%%|*}" = 0 ] || echo "  ($r)"
  [ -e "$GLC/.git/objects/maintenance.lock" ] && ok "A14b the real maintenance.lock was still held during the probe" || bad "A14b the real maintenance.lock was still held during the probe"
else echo "SKIP A14 (the real git maintenance run did not take the lock within 20 s: $(head -c 200 "$GL/gc.out" | tr '\n' ' '))"; fi
: > "$STOPF"; wait "$GCP" 2>/dev/null
# A15: a .ssh-like dir inside the alternate object dir is refused at init; A16: a depth-2 alternate swapped after init is refused at launch
mkdir -p "$WT/a15/alt/objects/ab" "$WT/a15/alt/objects/.ssh"; : > "$WT/a15/alt/objects/.ssh/id_rsa"; mkalt "$WT/a15" "$WT/a15/alt/objects"; r=$(run_probe "$WT/a15"); chk "A15 an alternate holding a .ssh directory is refused" "${r%%|*}" 1
mkdir -p "$WT/a16/alt1/objects/ab" "$WT/a16/alt2/objects/ab"; mkalt "$WT/a16" "$WT/a16/alt1/objects"; printf '%s\n' "$WT/a16/alt2/objects" > "$WT/a16/alt1/objects/info/alternates" 2>/dev/null || { mkdir -p "$WT/a16/alt1/objects/info"; printf '%s\n' "$WT/a16/alt2/objects" > "$WT/a16/alt1/objects/info/alternates"; }
r=$( ( . "$LIB"; ldc_sb_init "$WT/a16/c" "$WT/a16/l" "$WT/a16/g" || { echo "9|init: $SB_WHY"; exit 0; }
       [ "${#SB_OBJDIRS[@]}" -eq 3 ] || { echo "9|chain of ${#SB_OBJDIRS[@]}"; exit 0; }
       mkdir -p "$WT/a16/alt2/objects/.ssh"; : > "$WT/a16/alt2/objects/.ssh/id_rsa"
       ldc_sb_probe "$WT/a16/s/_probe" "$WT/a16/w"; rc=$?; ldc_sb_release; echo "$rc|${SB_WHY:-}" ) 2>&1 | tail -1 )
chk "A16 a .ssh dir added to the third object dir (depth 2) of the chain after init is refused at launch (m8, real chain)" "${r%%|*}" 1

fi

if real; then
# ---- R: real chain, an extra bind of a host dir under /home (review F2): the /home check must notice it through the whole chain
LEAK="$WT/leakdir"; mkdir -p "$LEAK"; echo canary > "$LEAK/secret"
mkfix "$WT/rl"
r=$( ( . "$LIB"; eval "$(declare -f ldc_sb_bwrap_args | sed '1s/ldc_sb_bwrap_args/ldc_sb_bwrap_args_orig/')"
       ldc_sb_bwrap_args() { ldc_sb_bwrap_args_orig "$@"; SB_BW+=(--ro-bind "$LEAK" /home/leak); }
       ldc_sb_init "$WT/rl/c" "$WT/rl/l" "$WT/rl/g" || { echo "9|init"; exit 0; }
       ldc_sb_probe "$WT/rl/s/_probe" "$WT/rl/w"; echo "$?|${SB_WHY:-}" ) 2>&1 | tail -1 )
chk "R1 an extra host dir bound at /home/leak makes the real-chain probe BLIND" "${r%%|*}" 1
case "$r" in *"/home"*) ok "R1b the refusal names /home" ;; *) bad "R1b the refusal names /home (got '$r')" ;; esac
fi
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
