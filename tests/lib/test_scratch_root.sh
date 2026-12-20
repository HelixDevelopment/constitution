#!/usr/bin/env bash
# Behavioural test of scripts/lib/scratch_root.sh (reviews R2-1, R3-1..R3-9). UNIT-CLASS: every fixture lives in one mktemp sandbox;
# the account's REAL passwd home is never read or written -- a getent shim on PATH declares a fake passwd home inside the sandbox,
# and a df shim fixes the free/total bytes for the boundary cases. SR_LIB_DIR points at the library directory under test (the
# mutation runner tests/lib/test_scratch_root_mutations.py uses it); default: scripts/lib of this checkout.
# Each case names the mutant class it exists to kill.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
LIBSRC="$(cd "${SR_LIB_DIR:-$HERE/../../scripts/lib}" && pwd -P)"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
ko()  { fail=$((fail+1)); echo "FAIL $1"; }
# the sandbox must itself be acceptable to the library (not under /tmp)
BOX=""
for b in "${TMPDIR:-}" "${HELIX_WORK_DIR:-}" /var/tmp; do
  [ -n "$b" ] && [ -d "$b" ] || continue
  case "$(realpath -m "$b")/" in /tmp/*) continue;; esac
  BOX="$(mktemp -d "$b/sr_test.XXXXXX" 2>/dev/null)" && break
done
[ -n "$BOX" ] || { echo "SKIP no sandbox base outside /tmp"; exit 0; }
BOX="$(realpath "$BOX")"
TT=""
cleanup() { rm -rf -- "${BOX:?}"; case "$TT" in /tmp/sr_t.*) rm -rf -- "${TT:?}";; esac; }  # TT: test 19's directory in /tmp, also removed when this test is killed (S2-5)
trap cleanup EXIT
PW="$BOX/pw"; WORK="$BOX/work"; OKD="$BOX/okdir"; SHIM="$BOX/shim"; DFS="$BOX/dfshim"
mkdir -p "$PW" "$WORK" "$OKD" "$SHIM" "$DFS"
# the shim answers ONLY for the numeric uid of the caller (the library must ask for `id -u`, not for a name)
printf '#!/bin/sh\n[ "$1" = passwd ] && [ "$2" = "$(id -u)" ] || exit 2\necho "x:x:$(id -u):$(id -g)::%s:/bin/sh"\n' "$PW" >"$SHIM/getent"; chmod +x "$SHIM/getent"
# df shim: AVAIL / SIZE env decide the answer (header line + value, like GNU df --output=FIELD)
cat >"$DFS/df" <<'SH'
#!/bin/sh
for a in "$@"; do case "$a" in --output=avail) echo Avail; echo "${DF_AVAIL:?}"; exit 0;; --output=size) echo 1B-blocks; echo "${DF_SIZE:?}"; exit 0;; esac; done
exec /usr/bin/df "$@"
SH
chmod +x "$DFS/df"
mkrepo() {  # mkrepo DIR -> a fixture repository holding a copy of the library under test (the repo is derived from the library location)
  mkdir -p "$1/scripts/lib" "$1/config"; cp "$LIBSRC/scratch_root.sh" "$LIBSRC/storage_budget.sh" "$1/scripts/lib/"; }
REPO="$BOX/repo"; mkrepo "$REPO"
LIB="$REPO/scripts/lib/scratch_root.sh"
[ -f "$LIBSRC/scratch_root.sh" ] || { ko "library missing"; echo "pass=$pass fail=$fail"; exit 1; }
# run [ENV=VAL...] -- extra args are passed to the library; stdout is the directory, stderr goes to $BOX/err
run() { local lib="$LIB" e=(); while [ $# -gt 0 ] && [ "$1" != -- ]; do e+=("$1"); shift; done; shift
        env -i PATH="${SRPATH:-$SHIM:$PATH}" HOME="$BOX/fakehome" "${e[@]}" bash "$lib" "$@" 2>"$BOX/err"; }
under() { case "$(realpath -m "$1")/" in "$(realpath -m "$2")"/*) return 0;; esac; return 1; }
F="STORAGE_FLOOR_MIN_BYTES=1024"

# 1 control needle: the predicate separates a path under the fake passwd home from one outside it
under "$PW/x" "$PW" && ! under "$OKD" "$PW" && ok "control needle: under()" || ko "needle"
# 2 kept: an acceptable TMPDIR is kept as is
d="$(run TMPDIR="$OKD" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && under "$d" "$OKD" && [ -d "$d" ] && ok "kept: acceptable TMPDIR stays" || ko "kept ($rc,$d)"
# 3 [kills M6] TMPDIR under the passwd home is redirected to the declared work location
mkdir -p "$PW/t"; d="$(run TMPDIR="$PW/t" HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && ! under "$d" "$PW" && under "$d" "$WORK/tmp" && ok "redirect: TMPDIR under passwd home" || ko "home redirect ($rc,$d)"
# 4 [kills M7] a symlinked TMPDIR is judged by its target: a link in an acceptable place pointing under the passwd home
ln -s "$PW/t" "$BOX/lnk"; d="$(run TMPDIR="$BOX/lnk" HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && ! under "$d" "$PW" && under "$d" "$WORK/tmp" && ok "symlinked TMPDIR resolved before the check" || ko "symlink ($rc,$d)"
# 5 TMPDIR=/tmp and unset TMPDIR are redirected
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && ! under "$d" /tmp && under "$d" "$WORK" && ok "redirect: /tmp" || ko "/tmp ($rc,$d)"
d="$(run HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK" && ok "redirect: TMPDIR unset" || ko "unset ($rc,$d)"
# 6 [kills M5] TMPDIR inside the repository checkout (absolute, and relative with cwd inside it) is redirected
mkdir -p "$REPO/inner"; d="$(run TMPDIR="$REPO/inner" HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && ! under "$d" "$REPO" && under "$d" "$WORK" && ok "redirect: TMPDIR inside the checkout" || ko "repo abs ($rc,$d)"
d="$(cd "$REPO" && run TMPDIR=inner HELIX_WORK_DIR="$WORK" $F -- tst_ 1048576)"; rc=$?
[ $rc = 0 ] && ! under "$d" "$REPO" && under "$d" "$WORK" && ok "redirect: relative TMPDIR inside the checkout" || ko "repo rel ($rc,$d)"
# 7 [kills the R3-1 bug] no work location declared and TMPDIR unusable: BLIND (exit 2), nothing created, nothing in the checkout.
#   Fixture shape of the live host: the repository itself lies under the passwd home.
RP="$PW/proj"; mkrepo "$RP"
d="$(env -i PATH="$SHIM:$PATH" HOME="$BOX/fakehome" TMPDIR="$PW/t" $F bash "$RP/scripts/lib/scratch_root.sh" tst_ 1024 2>"$BOX/err")"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ ! -e "$RP/.helix" ] && [ -z "$(find "$RP" -newer "$SHIM/getent" -type d -name 'tst_*')" ] \
  && ok "undeclared + unusable TMPDIR: exit 2, no fallback, no .helix/work created" || ko "undeclared ($rc,$d)"
# 8 a work location that lies under the passwd home or in the checkout is accepted ONLY when declared; /tmp never
d="$(env -i PATH="$SHIM:$PATH" HOME="$BOX/fakehome" TMPDIR=/tmp HELIX_WORK_DIR="$PW/declared" $F bash "$RP/scripts/lib/scratch_root.sh" tst_ 1024 2>"$BOX/err")"; rc=$?
[ $rc = 0 ] && under "$d" "$PW/declared/tmp" && ok "declared work dir under the passwd home is accepted" || ko "declared under home ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR=/tmp/sr_no $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "declared work dir under /tmp is refused" || ko "declared /tmp ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR=relative/dir $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "relative declared work dir is refused" || ko "declared relative ($rc,$d)"
# 9 HELIX_WORK_DIR_FILE and HELIX_WORK_VOLUMES are declarations too
echo "$WORK" >"$BOX/wf"; d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/wf" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "work dir from HELIX_WORK_DIR_FILE" || ko "file ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_VOLUMES="$BOX/nonrel:$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$BOX/nonrel/tmp" && ok "work dir from HELIX_WORK_VOLUMES (first entry)" || ko "volumes ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_VOLUMES="/tmp/sr_no:$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "a later HELIX_WORK_VOLUMES entry is used when the earlier one is refused" || ko "volumes second ($rc,$d)"
# 10 free-space floor violated -> refused (exit 1), nothing created
n0="$(find "$WORK" | wc -l)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$WORK" STORAGE_FLOOR_MIN_BYTES=999999999999999 -- tst_ 1024)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && [ "$(find "$WORK" | wc -l)" = "$n0" ] && ok "floor violated: exit 1, nothing made" || ko "floor ($rc,$d)"
# 11 byte budget larger than free-above-floor -> refused
d="$(run TMPDIR="$OKD" $F -- tst_ 999999999999999)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "budget above free space: refused" || ko "budget ($rc,$d)"
# 12 [kills M3] budget boundary with a fixed volume: free 1000000, floor 400000: need 600000 fits, 600001 does not
SRPATH="$DFS:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" DF_AVAIL=1000000 DF_SIZE=2000000 STORAGE_FLOOR_MIN_BYTES=400000 -- tst_ 600000)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "budget == free - floor is accepted" || ko "boundary equal ($rc,$d)"
d="$(run TMPDIR="$OKD" DF_AVAIL=1000000 DF_SIZE=2000000 STORAGE_FLOOR_MIN_BYTES=400000 -- tst_ 600001)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "budget == free - floor + 1 is refused" || ko "boundary over ($rc,$d)"
# 13 [kills R3-6] a declared percentage floor is honoured: 50% of 2000000 = 1000000 > free 100000 -> refused
d="$(run TMPDIR="$OKD" DF_AVAIL=100000 DF_SIZE=2000000 STORAGE_FLOOR_PCT=50 -- tst_ 1)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "declared STORAGE_FLOOR_PCT is honoured" || ko "pct ($rc,$d)"
d="$(run TMPDIR="$OKD" DF_AVAIL=1500000 DF_SIZE=2000000 STORAGE_FLOOR_PCT=50 -- tst_ 1)"; rc=$?
[ $rc = 0 ] && ok "percentage floor met: accepted" || ko "pct ok ($rc,$d)"
SRPATH=""
# 14 the floor is declared data: none anywhere -> exit 2 (no invented default); config file used; the environment wins over it
d="$(run TMPDIR="$OKD" -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "no declared floor: exit 2" || ko "no floor ($rc,$d)"
printf 'STORAGE_FLOOR_MIN_BYTES=999999999999999\n' >"$REPO/config/scratch_work.conf"
d="$(run TMPDIR="$OKD" -- tst_ 1024)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "floor from config/scratch_work.conf is applied" || ko "conf floor ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && ok "an exported floor wins over the config file" || ko "env over conf ($rc,$d)"
printf 'STORAGE_FLOOR_PCT=50\n' >"$REPO/config/scratch_work.conf"; SRPATH="$DFS:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" DF_AVAIL=100000 DF_SIZE=2000000 -- tst_ 1)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "a percentage floor from config/scratch_work.conf is applied" || ko "conf pct ($rc,$d)"
SRPATH=""
rm -f "$REPO/config/scratch_work.conf"
# 15 --copy mode: never TMPDIR; goes to the declared work location copies/; BLIND when none is declared
d="$(run TMPDIR="$OKD" HELIX_WORK_DIR="$WORK" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/copies" && ! under "$d" "$OKD" && ok "--copy goes to <work>/copies, never TMPDIR" || ko "copy ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ! grep -q TMPDIR "$BOX/err" && grep -q HELIX_WORK_DIR "$BOX/err" && ok "--copy with no declared work location: exit 2, message does not blame TMPDIR (it is not a fallback)" || ko "copy undeclared ($rc,$d)"
# 16 usage errors are exit 2
d="$(run TMPDIR="$OKD" $F -- "" 1024)"; [ $? = 2 ] && ok "empty prefix: exit 2" || ko "prefix"
d="$(run TMPDIR="$OKD" $F -- p/x 1024)"; [ $? = 2 ] && ok "prefix with slash: exit 2" || ko "slash"
d="$(run TMPDIR="$OKD" $F -- tst_ 12x)"; rc=$?
[ $rc = 2 ] && grep -q "NEED_BYTES must be an integer" "$BOX/err" && ok "non-numeric budget: exit 2 with the integer message (not the too-large message)" || ko "need ($rc)"
# 18 [kills RM1] the passwd home is itself a symlink: the check uses its RESOLVED form (R4-1)
mkdir -p "$BOX/shl" "$BOX/she" "$BOX/dff"; ln -sfn "$PW" "$BOX/pwlink"
printf '#!/bin/sh\necho "x:x:$(id -u):$(id -g)::%s:/bin/sh"\n' "$BOX/pwlink" >"$BOX/shl/getent"; chmod +x "$BOX/shl/getent"
printf '#!/bin/sh\nexit 2\n' >"$BOX/she/getent"; chmod +x "$BOX/she/getent"
printf '#!/bin/sh\nexit 1\n' >"$BOX/dff/df"; chmod +x "$BOX/dff/df"
SRPATH="$BOX/shl:$PATH"; mkdir -p "$PW/t"
d="$(run TMPDIR="$PW/t" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ -z "$(ls -A "$PW/t")" ] && ok "symlinked passwd home: TMPDIR under its target is refused (exit 2, nothing made)" || ko "RM1 ($rc,$d)"
d="$(run TMPDIR="$BOX/pwlink/t" HELIX_WORK_DIR="$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "symlinked passwd home: TMPDIR spelled through the link is redirected" || ko "RM1b ($rc,$d)"
# 19 [kills RM2] a symlink that leads into /tmp is judged by its target (R4-1): never a directory in /tmp
# S2-5: the directory is named after this run's SR_TAG (or this pid), so the mutation runner, which owns the tag, removes it by that exact literal name
# after every test file, also when this test was SIGKILLed and its EXIT trap never ran; a stale one of the same name is removed first
TT="/tmp/sr_t.${SR_TAG:-nt$$}"; case "$TT" in /tmp/sr_t.*[!A-Za-z0-9._-]*|/tmp/sr_t.) echo "unsafe tag"; exit 1;; esac
rm -rf -- "${TT:?}"; mkdir -m 700 -- "$TT" || { ko "cannot create $TT"; exit 1; }; ln -sfn "$TT" "$BOX/lnk_tmp"
SRPATH=""
d="$(run TMPDIR="$BOX/lnk_tmp" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ -z "$(ls -A "$TT")" ] && ok "symlink into /tmp: refused, nothing made in /tmp" || ko "RM2 ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/lnk_tmp" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ -z "$(ls -A "$TT")" ] && ok "declared work dir that is a symlink into /tmp: refused" || ko "RM2b ($rc,$d)"
case "$TT" in /tmp/sr_t.*) rm -rf -- "${TT:?}";; esac
# 20 [kills RM3] no passwd entry: conservative default, exit 2 with no directory made, even with an acceptable TMPDIR
SRPATH="$BOX/she:$PATH"
d="$(run TMPDIR="$OKD" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "passwd home" "$BOX/err" && ok "no passwd entry: exit 2 (fail closed), reason names the passwd home" || ko "RM3 ($rc,$d)"
SRPATH=""
# 21 [kills RM4] the prefix test is by path component: siblings that share a NAME prefix are accepted (no false refusal, §11.4.201(1))
mkdir -p "${PW}2" "${REPO}x"
d="$(run TMPDIR="${PW}2" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "${PW}2" && ok "sibling sharing the passwd-home name prefix is accepted" || ko "RM4 pw ($rc,$d)"
d="$(run TMPDIR="${REPO}x" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "${REPO}x" && ok "sibling sharing the checkout name prefix is accepted" || ko "RM4 repo ($rc,$d)"
# 22 the root itself is refused as well as its children (exact-match branch of under())
d="$(run TMPDIR="$PW" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "TMPDIR == the passwd home itself is refused" || ko "pw exact ($rc,$d)"
d="$(run TMPDIR="$REPO" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "TMPDIR == the checkout itself is refused" || ko "repo exact ($rc,$d)"
d="$(run TMPDIR=/tmp $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "TMPDIR == /tmp itself is refused (undeclared: exit 2)" || ko "tmp exact ($rc,$d)"
# 23 [kills RM5] a failing space measurement is BLIND (2), never "refused" (1): free-space df and floor-percentage df
SRPATH="$BOX/dff:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "df fails (free space): exit 2 BLIND" || ko "RM5 ($rc,$d)"
d="$(run TMPDIR="$OKD" STORAGE_FLOOR_PCT=50 -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "df fails (percentage floor): exit 2 BLIND" || ko "RM5b ($rc,$d)"
SRPATH=""
# 24 declaration order: HELIX_WORK_DIR > HELIX_WORK_DIR_FILE > HELIX_WORK_VOLUMES; a leading blank line of the file declares nothing
mkdir -p "$BOX/wA" "$BOX/wB" "$BOX/wC"; echo "$BOX/wB" >"$BOX/wfB"; printf '\n%s\n' "$BOX/wB" >"$BOX/wfblank"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/wA" HELIX_WORK_DIR_FILE="$BOX/wfB" HELIX_WORK_VOLUMES="$BOX/wC" $F -- tst_ 1024)"
under "$d" "$BOX/wA/tmp" && ok "order: HELIX_WORK_DIR wins" || ko "order dir ($d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/wfB" HELIX_WORK_VOLUMES="$BOX/wC" $F -- tst_ 1024)"
under "$d" "$BOX/wB/tmp" && ok "order: HELIX_WORK_DIR_FILE before HELIX_WORK_VOLUMES" || ko "order file ($d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/wfblank" HELIX_WORK_VOLUMES="$BOX/wC" $F -- tst_ 1024)"
under "$d" "$BOX/wC/tmp" && ok "a file whose first line is blank declares nothing (falls to VOLUMES)" || ko "blank file ($d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/does_not_exist" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ! grep -q does_not_exist "$BOX/err" && ok "an unreadable HELIX_WORK_DIR_FILE declares nothing: exit 2, no tool error leaks" || ko "missing file ($rc,$d)"
# 25 an empty NEED_BYTES and a zero budget
d="$(run TMPDIR="$OKD" $F -- tst_ "")"; [ $? = 2 ] && ok "empty budget: exit 2" || ko "empty need"
d="$(run TMPDIR="$OKD" $F -- tst_ 0)"; rc=$?; [ $rc = 0 ] && [ -d "$d" ] && ok "zero budget is accepted" || ko "zero need ($rc,$d)"
# 26 floor exactly met: free == floor is not "below" the floor (boundary of the floor check), free == floor - 1 is
SRPATH="$DFS:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" DF_AVAIL=400000 DF_SIZE=2000000 STORAGE_FLOOR_MIN_BYTES=400000 -- tst_ 0)"; rc=$?
[ $rc = 0 ] && ok "free == floor: accepted (budget 0)" || ko "floor equal ($rc,$d)"
d="$(run TMPDIR="$OKD" DF_AVAIL=399999 DF_SIZE=2000000 STORAGE_FLOOR_MIN_BYTES=400000 -- tst_ 0)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && grep -q "floor not met" "$BOX/err" && ok "free == floor - 1: refused (exit 1, floor message)" || ko "floor under ($rc,$d)"
SRPATH=""
# 27 a declared root that cannot be created is BLIND (2), not "refused" (1) (R4-5): /proc accepts no mkdir
d="$(run TMPDIR=/tmp HELIX_WORK_DIR=/proc/1/sr_x $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "unwritable declared root: exit 2 (BLIND)" || ko "unwritable ($rc,$d)"
# 28 R4-3 a declared root inside the checkout is refused unless it is the gitignored .helix/work area
mkdir -p "$REPO/.helix/work"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$REPO/wd" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ ! -e "$REPO/wd" ] && ok "declared root inside the checkout: refused, nothing made" || ko "root in checkout ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$REPO/.helix/work" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$REPO/.helix/work/copies" && ok "declared root .helix/work inside the checkout is accepted (gitignored)" || ko ".helix/work ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$REPO/.helix/workx" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok ".helix/workx (name prefix of the allowed area) is refused" || ko ".helix/workx ($rc,$d)"
# 29 the floor library must be sourceable: a checkout copy without storage_budget.sh gives exit 2 (BLIND), never 1 or a directory
mkdir -p "$BOX/nosb/scripts/lib"; cp "$LIBSRC/scratch_root.sh" "$BOX/nosb/scripts/lib/"
d="$(env -i PATH="$SHIM:$PATH" HOME="$BOX/fakehome" TMPDIR="$OKD" $F bash "$BOX/nosb/scripts/lib/scratch_root.sh" tst_ 1024 2>"$BOX/err")"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "cannot load storage_budget.sh" "$BOX/err" && ok "storage_budget.sh missing: exit 2, reason named" || ko "no storage_budget ($rc,$d)"
# 30 --skip-undeclared (R4-2): nothing declared and TMPDIR unusable = exit 77 SKIP with its reason; every other refusal keeps its code
d="$(run TMPDIR=/tmp $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 77 ] && [ -z "$d" ] && grep -q "SKIP reason=work_dir_undeclared" "$BOX/err" && ok "--skip-undeclared, nothing declared: exit 77 with the SKIP reason" || ko "skip undeclared ($rc,$d)"
d="$(run TMPDIR=/tmp $F -- --copy --skip-undeclared cp_ 1024)"; rc=$?
[ $rc = 77 ] && [ -z "$d" ] && ok "--copy --skip-undeclared, nothing declared: exit 77" || ko "copy skip ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR=/tmp/sr_no $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "--skip-undeclared, a declared location that is refused: still exit 2 (BLIND, not SKIP)" || ko "declared refused ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$WORK" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "--skip-undeclared with a declared location: a directory" || ko "skip declared ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$OKD" && ok "--skip-undeclared with a usable TMPDIR: a directory" || ko "skip tmpdir ($rc,$d)"
d="$(run TMPDIR=/tmp $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && ok "without the flag: exit 2, not 77" || ko "no flag ($rc,$d)"
# 31 [R5-1 kills V1] a symlink OUTSIDE the checkout that leads INTO it is judged by its target (undeclared TMPDIR and declared root)
mkdir -p "$REPO/inner2" "$REPO/.helix/work"; ln -sfn "$REPO/inner2" "$BOX/lnk_repo"; ln -sfn "$REPO/.helix/work" "$BOX/lnk_hw"
d="$(run TMPDIR="$BOX/lnk_repo" HELIX_WORK_DIR="$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && [ -z "$(ls -A "$REPO/inner2")" ] && ok "symlink into the checkout as TMPDIR: redirected, nothing made inside" || ko "V1 tmpdir ($rc,$d)"
d="$(run TMPDIR="$BOX/lnk_repo" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ -z "$(ls -A "$REPO/inner2")" ] && ok "symlink into the checkout as TMPDIR, nothing declared: exit 2, nothing made inside" || ko "V1 undeclared ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/lnk_repo" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ -z "$(ls -A "$REPO/inner2")" ] && ok "declared root that is a symlink into the checkout: refused, nothing made inside" || ko "V1 declared ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/lnk_hw" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && under "$d" "$REPO/.helix/work/copies" && ok "declared root that is a symlink to .helix/work: accepted, made under its resolved target" || ko "V1 hw ($rc,$d)"
# 32 [R5-5/R5-6 kills V6, V7] every call gives a FRESH, EMPTY, PRIVATE (0700, owned by the caller) directory, even under a permissive umask
d1="$(umask 000; run TMPDIR="$OKD" $F -- tst_ 1024)"; touch "$d1/leftover"; d2="$(umask 000; run TMPDIR="$OKD" $F -- tst_ 1024)"
[ -n "$d1" ] && [ -n "$d2" ] && [ "$d1" != "$d2" ] && [ -d "$d2" ] && [ -z "$(ls -A "$d2")" ] && ok "two calls with one prefix: distinct directories, the second is empty" || ko "V7 ($d1,$d2)"
[ "$(stat -c %a "$d1")" = 700 ] && [ "$(stat -c %a "$d2")" = 700 ] && [ "$(stat -c %u "$d1")" = "$(id -u)" ] && ok "the directory is private: mode 0700 and owned by the caller" || ko "V6 mode ($(stat -c %a "$d1"))"
case "$(basename "$d1")" in tst_[A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9]) ok "the directory name is the prefix plus 8 random characters";; *) ko "name ($d1)";; esac
# 32b the printed path is the RESOLVED path (a symlinked TMPDIR / declared root is not printed through its link)
ln -sfn "$OKD" "$BOX/lnk_ok"; ln -sfn "$WORK" "$BOX/lnk_work"
d="$(run TMPDIR="$BOX/lnk_ok" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$OKD" && case "$d" in "$BOX/lnk_ok"/*) false;; *) true;; esac && ok "an acceptable symlinked TMPDIR: the printed path is the resolved one" || ko "resolved print tmpdir ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/lnk_work" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && case "$d" in "$BOX/lnk_work"/*) false;; *) true;; esac && ok "a symlinked declared root: the printed path is the resolved one" || ko "resolved print declared ($rc,$d)"
# 32c the nearest existing ancestor must be a WRITABLE, SEARCHABLE DIRECTORY (BLIND 2 with that reason), each condition on its own
if [ "$(id -u)" != 0 ]; then
  : >"$BOX/afile"; chmod 700 "$BOX/afile"; mkdir -p "$BOX/aro" "$BOX/anx"; chmod 500 "$BOX/aro"; chmod 200 "$BOX/anx"
  for pth in "$BOX/afile/x" "$BOX/aro/x" "$BOX/anx/x"; do
    d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$pth" $F -- tst_ 1024)"; rc=$?
    [ $rc = 2 ] && [ -z "$d" ] && grep -q "not a writable directory" "$BOX/err" && ok "ancestor check: ${pth#$BOX/} is refused as an unusable ancestor (exit 2, reason named)" || ko "ancestor $pth ($rc,$d)"
  done
  chmod 700 "$BOX/aro" "$BOX/anx"
fi
# 33 [R5-7 kills the b7e038 mutants] a base that cannot be created although its nearest ancestor is writable (name too long) is BLIND (2), never 0 or 1, no output
LONG="$(printf 'a%.0s' $(seq 1 300))"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$WORK/$LONG" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "scratch_root: cannot create $WORK/" "$BOX/err" && ok "mkdir of the base fails (name too long): exit 2, empty output, reason named" || ko "mkdir fails ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- "$LONG" 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "cannot create a directory in" "$BOX/err" && ok "mktemp fails (prefix too long): exit 2, empty output, reason named" || ko "mktemp fails ($rc,$d)"
# 33b [kills D14] a PREFIX with a slash could place the directory OUTSIDE the base ("../esc_"): refused with the usage reason, nothing made
d="$(run TMPDIR="$OKD" $F -- ../esc_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "PREFIX required" "$BOX/err" && [ -z "$(ls -d "$BOX"/esc_* 2>/dev/null)" ] && ok "PREFIX ../esc_: refused (usage), nothing made outside the base" || ko "prefix escape ($rc,$d)"
# 34 [R5-9 kills D9] a first line of HELIX_WORK_DIR_FILE that is only blanks declares nothing (the SKIP applies), like an empty line
printf '   \t \n%s\n' "$WORK" >"$BOX/wfsp"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/wfsp" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 77 ] && [ -z "$d" ] && ok "whitespace-only first line of HELIX_WORK_DIR_FILE declares nothing: exit 77" || ko "blank-only first line ($rc,$d)"
printf '  %s\n' "$WORK" >"$BOX/wfsp2"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/wfsp2" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "a first line with leading blanks before the path is a (malformed, relative) declaration: exit 2, not SKIP" || ko "leading blanks ($rc,$d)"
# 35 [R5-13 kills the root-home mutants] a passwd home of / contains every path: nothing outside a declared root is accepted
mkdir -p "$BOX/shr"; printf '#!/bin/sh\necho "x:x:$(id -u):$(id -g)::/:/bin/sh"\n' >"$BOX/shr/getent"; chmod +x "$BOX/shr/getent"
SRPATH="$BOX/shr:$PATH"
d="$(run TMPDIR="$OKD" $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "passwd home /: an undeclared TMPDIR is refused (exit 2), the check does not match nothing" || ko "home / ($rc,$d)"
d="$(run TMPDIR="$OKD" HELIX_WORK_DIR="$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "passwd home /: a declared work location still works" || ko "home / declared ($rc,$d)"
SRPATH=""
# 36 [R5-7] callers: tests/agents/pi/test_pi_live_matrix_logic.sh refuses an empty or missing directory and passes every library code through
CAL="$BOX/cal"; mkdir -p "$CAL/scripts/lib" "$CAL/tests/agents/pi"
printf '#!/usr/bin/env bash\n[ -n "${STUB_OUT:-}" ] && echo "$STUB_OUT"; exit "${STUB_RC:-0}"\n' >"$CAL/scripts/lib/scratch_root.sh"
printf 'import os,sys\nopen(os.environ["RAN"],"w").write(os.environ.get("TMPDIR",""))\nsys.exit(int(os.environ.get("PYRC","0")))\n' >"$CAL/tests/agents/pi/test_pi_live_matrix_logic.py"
cp "${SR_PI_WRAPPER:-$HERE/../agents/pi/test_pi_live_matrix_logic.sh}" "$CAL/tests/agents/pi/test_pi_live_matrix_logic.sh"
CW="$CAL/tests/agents/pi/test_pi_live_matrix_logic.sh"; rm -f "$CAL/ran"
callw() { env -i PATH="$PATH" HOME="$BOX/fakehome" RAN="$CAL/ran" "$@" bash "$CW" >"$BOX/cout" 2>"$BOX/cerr"; }
callw STUB_RC=0; rc=$?
[ $rc = 2 ] && [ ! -e "$CAL/ran" ] && ok "caller: library rc 0 with EMPTY output: refused (exit 2), the suite did not run" || ko "caller empty ($rc)"
callw STUB_RC=0 STUB_OUT="$CAL/nope"; rc=$?
[ $rc = 2 ] && [ ! -e "$CAL/ran" ] && ok "caller: library rc 0 naming a directory that does not exist: refused (exit 2)" || ko "caller missing dir ($rc)"
for c in 1 2; do callw STUB_RC=$c; [ $? = $c ] && [ ! -e "$CAL/ran" ] && ok "caller: library exit $c passes through unchanged" || ko "caller rc $c"; done
callw STUB_RC=77; rc=$?
[ $rc = 77 ] && [ ! -e "$CAL/ran" ] && grep -q "SKIP reason=work_dir_undeclared" "$BOX/cout" && ok "caller: library exit 77 gives the SKIP line and exit 77" || ko "caller 77 ($rc)"
mkdir -p "$CAL/pi_logic_tmp.abc"; callw STUB_RC=0 STUB_OUT="$CAL/pi_logic_tmp.abc" PYRC=3; rc=$?
[ $rc = 3 ] && [ "$(cat "$CAL/ran" 2>/dev/null)" = "$CAL/pi_logic_tmp.abc" ] && [ ! -e "$CAL/pi_logic_tmp.abc" ] && ok "caller: runs the suite with TMPDIR = the library's directory, returns its exit code, removes the directory" || ko "caller run ($rc)"
mkdir -p "$CAL/keepme"; rm -f "$CAL/ran"; callw STUB_RC=0 STUB_OUT="$CAL/keepme"; rc=$?
[ -d "$CAL/keepme" ] && ok "caller: a directory whose name does not carry its prefix is never removed" || ko "caller removed a foreign directory"
# 37 [S1-1 kills the numeric-range mutants] a number that does not fit a shell integer must be BLIND (2) and make nothing, never read as "fits"
nmade() { find "$OKD" "$WORK" -mindepth 1 | wc -l; }
n0="$(nmade)"
for big in 9223372036854775808 1000000000000000000 18446744073709551617 99999999999999999999999999999999999999999; do
  d="$(run TMPDIR="$OKD" $F -- tst_ "$big")"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && grep -q "too large" "$BOX/err" && ok "NEED_BYTES $big (more than 18 digits): exit 2, nothing made" || ko "need overflow $big ($rc,$d)"
done
d="$(run TMPDIR="$OKD" $F -- tst_ 999999999999999999)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && grep -q "budget" "$BOX/err" && ok "NEED_BYTES with 18 digits is a number: refused as over budget (exit 1), not BLIND" || ko "need 18 digits ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- tst_ 0000000000000000000000001024)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "leading zeros do not count as digits (and are never read as octal)" || ko "need zeros ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- tst_ 0000000000000000000000000000)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "NEED_BYTES of only zeros is 0" || ko "need all zeros ($rc,$d)"
d="$(run TMPDIR="$OKD" $F -- tst_ -5)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "negative NEED_BYTES: exit 2" || ko "need negative ($rc,$d)"
# 38 [S1-1] the floor and the measured free space are validated the same way, from the environment AND from config/scratch_work.conf
n0="$(nmade)"
for bigf in 18446744073709551617 1000000000000000000 99999999999999999999999; do
  d="$(run TMPDIR="$OKD" STORAGE_FLOOR_MIN_BYTES=$bigf -- tst_ 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "STORAGE_FLOOR_MIN_BYTES=$bigf (environment): exit 2, nothing made" || ko "floor env overflow $bigf ($rc,$d)"
  printf 'STORAGE_FLOOR_MIN_BYTES=%s\n' "$bigf" >"$REPO/config/scratch_work.conf"
  d="$(run TMPDIR="$OKD" -- tst_ 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "STORAGE_FLOOR_MIN_BYTES=$bigf (config file): exit 2, nothing made" || ko "floor conf overflow $bigf ($rc,$d)"
  rm -f "$REPO/config/scratch_work.conf"
done
d="$(run TMPDIR="$OKD" STORAGE_FLOOR_PCT=99999999999999999999 -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "STORAGE_FLOOR_PCT with 20 digits: exit 2, nothing made" || ko "pct overflow ($rc,$d)"
d="$(run TMPDIR="$OKD" STORAGE_FLOOR_MIN_BYTES=999999999999999999 -- tst_ 0)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && grep -q "floor not met" "$BOX/err" && ok "an 18-digit floor is a number: refused as floor not met (exit 1)" || ko "floor 18 digits ($rc,$d)"
SRPATH="$DFS:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" DF_AVAIL=99999999999999999999 DF_SIZE=2000000 STORAGE_FLOOR_MIN_BYTES=1024 -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "free space of 20 digits: exit 2 (not a usable measurement), nothing made" || ko "free overflow ($rc,$d)"
d="$(run TMPDIR="$OKD" DF_AVAIL=1500000 DF_SIZE=99999999999999999999 STORAGE_FLOOR_PCT=50 -- tst_ 1)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "volume size of 20 digits with a percentage floor: exit 2, nothing made" || ko "size overflow ($rc,$d)"
# review hdr_s4 F6: the overflow bound is exact for the DECLARED percentage, 2^63/pct, not the worst case of 99 (2^63/99 = 93165374109644200,
# 2^63/50 = 184467440737095516 as integer divisions)
for spec in "99 93165374109644200 0" "99 93165374109644201 2" "50 93165374109644201 0" "50 184467440737095516 0" "50 184467440737095517 2"; do
  set -- $spec; pct=$1; sz=$2; want=$3
  d="$(run TMPDIR="$OKD" DF_AVAIL=999999999999999999 DF_SIZE=$sz STORAGE_FLOOR_PCT=$pct -- tst_ 1)"; rc=$?
  if [ "$want" = 0 ]; then [ $rc = 0 ] && [ -d "$d" ] && ok "percentage $pct, volume size $sz (within 2^63/$pct): accepted" || ko "size edge $spec ($rc,$d)"
  else [ $rc = 2 ] && [ -z "$d" ] && ok "percentage $pct, volume size $sz (above 2^63/$pct): exit 2 (the product would wrap)" || ko "size wrap $spec ($rc,$d)"; fi
done
SRPATH=""
# 39 [S1-5 kills the trailing-argument mutants] only [--copy] [--skip-undeclared] PREFIX NEED_BYTES: anything else is exit 2 and nothing is made
n0="$(nmade)"
for args in "tst_ 1024 --copy" "tst_ 1024 extra" "--copy tst_ 1024 extra" "tst_ 1024 --skip-undeclared" "tst_ --copy 1024" "--bogus 1024" "-x 1024" "--copy"; do
  d="$(run TMPDIR="$OKD" HELIX_WORK_DIR="$WORK" $F -- $args)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && [ "$(nmade)" = "$n0" ] && ok "arguments '$args': exit 2, nothing made" || ko "args '$args' ($rc,$d)"
done
d="$(run TMPDIR="$OKD" HELIX_WORK_DIR="$WORK" $F -- tst_ 1024 --copy)"; grep -q "unexpected argument" "$BOX/err" && ok "a misplaced --copy is named in the message (it is not silently a scratch directory)" || ko "args message"
# 40 [S1-4 kills the mode mutants] a base or declared root that is CREATED is private (0700) even under umask 000; existing directories are not touched
FRESH="$BOX/umk"; d="$(umask 000; run TMPDIR=/tmp HELIX_WORK_DIR="$FRESH/w1/w2" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && [ "$(stat -c %a "$FRESH/w1")" = 700 ] && [ "$(stat -c %a "$FRESH/w1/w2")" = 700 ] && [ "$(stat -c %a "$FRESH/w1/w2/tmp")" = 700 ] && [ "$(stat -c %a "$d")" = 700 ] \
  && ok "declared root, its parents, tmp/ and the leaf are created 0700 under umask 000" || ko "umask declared ($rc,$d,$(stat -c %a "$FRESH/w1" "$FRESH/w1/w2" "$FRESH/w1/w2/tmp" 2>&1 | tr '\n' ' '))"
d="$(umask 000; run TMPDIR=/tmp HELIX_WORK_DIR="$FRESH/w1/w2" $F -- --copy cp_ 1024)"; rc=$?
[ $rc = 0 ] && [ "$(stat -c %a "$FRESH/w1/w2/copies")" = 700 ] && [ "$(stat -c %a "$d")" = 700 ] && ok "the copies/ base is created 0700 under umask 000" || ko "umask copies ($rc,$d)"
d="$(umask 000; run TMPDIR="$FRESH/t1/t2" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && [ "$(stat -c %a "$FRESH/t1")" = 700 ] && [ "$(stat -c %a "$FRESH/t1/t2")" = 700 ] && ok "a TMPDIR that has to be created is made 0700 under umask 000" || ko "umask tmpdir ($rc,$d)"
mkdir -p "$BOX/preexist"; chmod 755 "$BOX/preexist"; d="$(umask 000; run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/preexist" $F -- tst_ 1024)"
[ "$(stat -c %a "$BOX/preexist")" = 755 ] && ok "an existing declared root keeps its mode (only created directories are made private)" || ko "preexisting mode changed"
# 41 [S1-8] HELIX_WORK_DIR_FILE that is set but cannot be read is a configuration error: exit 2 even with --skip-undeclared (never a SKIP)
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/no_such_file" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && grep -q "HELIX_WORK_DIR_FILE is set but cannot be read" "$BOX/err" && ! grep -q no_such_file "$BOX/err" && ! grep -q "SKIP" "$BOX/err" \
  && ok "unreadable HELIX_WORK_DIR_FILE with --skip-undeclared: exit 2 with the reason, not SKIP 77" || ko "file bad skip ($rc,$d)"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 2 ] && ok "HELIX_WORK_DIR_FILE that is a directory is unreadable as a file: exit 2" || ko "file is dir ($rc,$d)"
printf '%s\n' "$OKD" > "$BOX/cfg000"; chmod 000 "$BOX/cfg000"
if [ -r "$BOX/cfg000" ]; then ok "SKIP (uid can read a mode-000 file: the unreadable-file case is not exercisable)"
else
  d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE="$BOX/cfg000" $F -- --skip-undeclared tst_ 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && grep -q "HELIX_WORK_DIR_FILE is set but cannot be read" "$BOX/err" && ok "a mode-000 HELIX_WORK_DIR_FILE: exit 2 with the reason (not 0, not 77)" || ko "file mode 000 ($rc,$d)"
fi
chmod 600 "$BOX/cfg000"
d="$(run TMPDIR=/tmp HELIX_WORK_DIR_FILE= $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 77 ] && ok "an EMPTY HELIX_WORK_DIR_FILE variable declares nothing: SKIP 77 (control)" || ko "file empty var ($rc,$d)"
d="$(run TMPDIR="$OKD" HELIX_WORK_DIR_FILE="$BOX/no_such_file" $F -- --skip-undeclared tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$OKD" && ok "an unreadable HELIX_WORK_DIR_FILE does not stop scratch mode when TMPDIR is usable" || ko "file bad tmpdir ok ($rc,$d)"
# 42 [S1-12] the refusal message tells a declared-but-refused location apart from an undeclared one
d="$(run TMPDIR=/tmp HELIX_WORK_DIR=/tmp/sr_no $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && ! grep -q "no work-data location is declared" "$BOX/err" && grep -q "every declared work-data location was refused" "$BOX/err" && ok "declared but refused root: the message does not claim nothing is declared" || ko "message declared ($rc)"
d="$(run TMPDIR=/tmp $F -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && grep -q "no work-data location is declared" "$BOX/err" && ok "nothing declared: the message says so" || ko "message undeclared ($rc)"
# 43 [RS03] a duplicated key in config/scratch_work.conf: the FIRST line wins
printf 'STORAGE_FLOOR_MIN_BYTES=1024\nSTORAGE_FLOOR_MIN_BYTES=999999999999999\n' >"$REPO/config/scratch_work.conf"
d="$(run TMPDIR="$OKD" -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && ok "duplicated config key: the first line wins (small floor)" || ko "dup first ($rc,$d)"
printf 'STORAGE_FLOOR_MIN_BYTES=999999999999999\nSTORAGE_FLOOR_MIN_BYTES=1024\n' >"$REPO/config/scratch_work.conf"
d="$(run TMPDIR="$OKD" -- tst_ 1024)"; rc=$?
[ $rc = 1 ] && ok "duplicated config key: the first line wins (large floor)" || ko "dup second ($rc,$d)"
rm -f "$REPO/config/scratch_work.conf"
# 44 [RS12] HELIX_WORK_VOLUMES is split on colons only: an entry with blanks is one path
mkdir -p "$BOX/with space"
d="$(run TMPDIR=/tmp HELIX_WORK_VOLUMES="$BOX/with space:$WORK" $F -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$BOX/with space/tmp" && ok "a HELIX_WORK_VOLUMES entry with a blank is one path" || ko "volumes blank ($rc,$d)"
# 45 [S1-6 kills A_sh_ret1->0_5c02b1] a declared root that realpath cannot resolve (a symlink loop) is skipped like a refused one; the next root is used
ln -sfn "$BOX/loopB" "$BOX/loopA"; ln -sfn "$BOX/loopA" "$BOX/loopB"
if ! realpath -m -- "$BOX/loopA/tmp" >/dev/null 2>&1; then
  d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/loopA" HELIX_WORK_VOLUMES="$WORK" $F -- tst_ 1024)"; rc=$?
  [ $rc = 0 ] && under "$d" "$WORK/tmp" && ok "a declared root that is a symlink loop is skipped; the next declared root is used" || ko "loop root ($rc,$d)"
  d="$(run TMPDIR=/tmp HELIX_WORK_DIR="$BOX/loopA" $F -- tst_ 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && ok "a declared root that is a symlink loop and nothing else declared: exit 2" || ko "loop only ($rc,$d)"
else
  echo "note: realpath -m resolves a symlink loop on this host; the loop-root cases are not applicable (UNCONFIRMED behaviour of this realpath)"
fi
# 46 [S1-1 class: every number is validated AND read as decimal] a fixture library with a stub storage_budget.sh answering exact floor and free values
SB="$BOX/stub"; mkrepo "$SB"
printf 'storage_floor_bytes() { echo "${STUB_FLOOR-}"; }\nstorage_free_bytes() { echo "${STUB_FREE-}"; }\nstorage_volume_total_bytes() { echo "${STUB_TOTAL-1000}"; }\n' >"$SB/scripts/lib/storage_budget.sh"
runstub() { local e=(); while [ $# -gt 0 ] && [ "$1" != -- ]; do e+=("$1"); shift; done; shift
            env -i PATH="$SHIM:$PATH" HOME="$BOX/fakehome" TMPDIR="$OKD" "${e[@]}" bash "$SB/scripts/lib/scratch_root.sh" "$@" 2>"$BOX/err"; }
d="$(runstub STUB_FLOOR=0010 STUB_FREE=0020 -- tst_ 9)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "floor 0010 and free 0020 are decimal 10 and 20 (never octal): a budget of 9 fits" || ko "decimal fit ($rc,$d)"
d="$(runstub STUB_FLOOR=0010 STUB_FREE=0020 -- tst_ 11)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "floor 0010 and free 0020: a budget of 11 does not fit (exit 1)" || ko "decimal no fit ($rc,$d)"
d="$(runstub STUB_FLOOR=0008 STUB_FREE=0018 -- tst_ 10)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "a floor of 0008 is decimal 8, not an invalid octal number" || ko "zeros 08 ($rc,$d)"
# the NEED_BYTES shape check and the 18-digit limit are two decisions with two messages: each is pinned on its own
for bad in "" "-1" "-5" "1.5" "0x10" " 5"; do
  d="$(run TMPDIR="$OKD" $F -- tst_ "$bad")"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && grep -q "NEED_BYTES must be an integer" "$BOX/err" && ! grep -q "too large" "$BOX/err" && ok "budget '$bad': exit 2 with the integer message" || ko "need shape '$bad' ($rc,$d)"
done
d="$(run TMPDIR="$OKD" $F -- tst_ 9999999999999999999)"; rc=$?
[ $rc = 2 ] && grep -q "too large" "$BOX/err" && ! grep -q "must be an integer" "$BOX/err" && ok "a 19-digit budget: exit 2 with the too-large message" || ko "need too large ($rc,$d)"
for bad in "99999999999999999999" "abc" "-1" ""; do
  d="$(runstub STUB_FLOOR="$bad" STUB_FREE=1000 -- tst_ 1)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && ok "a floor of '$bad' from the floor library: exit 2" || ko "stub floor '$bad' ($rc,$d)"
  d="$(runstub STUB_FLOOR=1 STUB_FREE="$bad" -- tst_ 1)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && ok "free space of '$bad' from the floor library: exit 2" || ko "stub free '$bad' ($rc,$d)"
done
d="$(runstub STUB_FLOOR=1 STUB_FREE=1000 STORAGE_FLOOR_PCT=50 STUB_TOTAL=99999999999999999999 -- tst_ 1)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "a 20-digit volume total with a percentage floor: exit 2" || ko "stub total ($rc,$d)"
for spec in "99 93165374109644201 2" "99 93165374109644200 0" "50 184467440737095517 2" "50 93165374109644201 0"; do
  set -- $spec; pct=$1; tt=$2; want=$3
  d="$(runstub STUB_FLOOR=1 STUB_FREE=1000 STORAGE_FLOOR_PCT=$pct STUB_TOTAL=$tt -- tst_ 1)"; rc=$?
  if [ "$want" = 2 ]; then
    [ $rc = 2 ] && [ -z "$d" ] && grep -q "not usable for a percentage floor" "$BOX/err" && ok "a volume total $tt above 2^63/$pct is refused by scratch_root itself, whatever the floor library says (review hdr_s4 F6: the bound is exact for the percentage)" || ko "stub total wrap bound $spec ($rc,$d)"
  else
    [ $rc = 0 ] && [ -d "$d" ] && ok "a volume total $tt within 2^63/$pct is not refused by the scratch_root pre-check" || ko "stub total within bound $spec ($rc,$d)"
  fi
done
d="$(runstub STUB_FLOOR=1 STUB_FREE=1000 STORAGE_FLOOR_PCT=50 STUB_TOTAL=93165374109644200 -- tst_ 1)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "a volume total exactly 2^63/99 is accepted" || ko "stub total at the bound ($rc,$d)"
d="$(runstub STUB_FLOOR=1 STUB_FREE=1000 STORAGE_FLOOR_PCT=50 STUB_TOTAL=abc -- tst_ 1)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ok "a non-numeric volume total with a percentage floor: exit 2" || ko "stub total abc ($rc,$d)"
SRPATH="$DFS:$SHIM:$PATH"
d="$(run TMPDIR="$OKD" DF_AVAIL=1500000 DF_SIZE=99999999999999999999 STORAGE_FLOOR_MIN_BYTES=1024 STORAGE_FLOOR_PCT=50 -- tst_ 1)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "an absolute floor wins over a percentage floor: the volume size is not even used" || ko "min over pct ($rc,$d)"
SRPATH=""
# S2-1 (review round 2): a percentage floor with leading zeros is DECIMAL, never octal (050 once read as 40 percent: fail open)
SRPATH="$DFS:$SHIM:$PATH"
for pv in 50 050 0000000000000000050 099; do
  d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=1000000 STORAGE_FLOOR_PCT="$pv" -- tst_ 1024)"; rc=$?
  [ $rc = 1 ] && [ -z "$d" ] && grep -q "floor" "$BOX/err" && ok "STORAGE_FLOOR_PCT=$pv is a $((10#$pv)) percent floor: free 45 percent is refused (exit 1)" || ko "pct $pv ($rc,$d)"
done
d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=1000000 STORAGE_FLOOR_PCT=08 -- tst_ 1024)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "STORAGE_FLOOR_PCT=08 is 8 percent, not an invalid octal number: a base is made" || ko "pct 08 ($rc,$d)"
# N8 (review hdr_r5): the pre-check must not even TRY an invalid arithmetic expression: 08/09 read as octal and a 0 divisor write an error to stderr
# (the exit code is the same, because storage_floor_bytes applies its own exact bound, so the noise is the only observable)
for pv in 09 0000000000000000008; do
  d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=1000000 STORAGE_FLOOR_PCT="$pv" -- tst_ 1024)"; rc=$?
  [ $rc = 0 ] && [ -d "$d" ] && ! grep -qE "too great|division by 0|syntax error|arithmetic" "$BOX/err" && ok "STORAGE_FLOOR_PCT=$pv: decimal, nothing on stderr" || ko "pct $pv stderr ($rc,$d,$(head -c 120 "$BOX/err"))"
done
d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=1000000 STORAGE_FLOOR_PCT=0 -- tst_ 1024)"; rc=$?
[ $rc = 2 ] && [ -z "$d" ] && ! grep -qE "too great|division by 0|syntax error|arithmetic" "$BOX/err" && ok "STORAGE_FLOOR_PCT=0 is refused (exit 2) without an arithmetic error on stderr" || ko "pct 0 stderr ($rc,$d,$(head -c 120 "$BOX/err"))"
# a zero-padded volume size is decimal too (S2-13)
d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=0001000000 STORAGE_FLOOR_PCT=50 -- tst_ 1024)"; rc=$?
[ $rc = 1 ] && [ -z "$d" ] && ok "DF_SIZE=0001000000 is decimal one million: the 50 percent floor refuses (exit 1)" || ko "padded size ($rc,$d)"
d="$(run TMPDIR="$OKD" DF_AVAIL=450000 DF_SIZE=1000000 STORAGE_FLOOR_PCT=50 -- tst_ 1024)"; rc=$?
[ $rc = 1 ] && ok "control: STORAGE_FLOOR_PCT=50 refuses the same volume" || ko "pct control ($rc)"
SRPATH=""
# D14 (kept alive after the S2-9 `..*` pattern was added: "../esc_" is now refused by that pattern too): a slash NOT at the start is the usage refusal as well
for bad in sub/esc_ a/../esc_ esc_/; do
  d="$(run TMPDIR="$OKD" $F -- "$bad" 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && grep -q "PREFIX required" "$BOX/err" && ok "PREFIX '$bad': refused with the usage reason (D14)" || ko "slash prefix '$bad' ($rc,$d)"
done
# S2-9: a PREFIX starting with two dots is refused (a mktemp may drop it, so the name contract would not hold); S2-10: leaf mode 0700 even under umask 0777
for bad in .. ..x; do
  d="$(run TMPDIR="$OKD" $F -- "$bad" 1024)"; rc=$?
  [ $rc = 2 ] && [ -z "$d" ] && ok "PREFIX '$bad' is refused (exit 2)" || ko "dotdot prefix '$bad' ($rc,$d)"
done
d="$(run TMPDIR="$OKD" $F -- .tst_ 1024)"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && ok "a single leading dot in PREFIX is still allowed" || ko "dot prefix ($rc,$d)"
mkdir -p "$BOX/chshim"; printf '#!/bin/sh\nexit 1\n' >"$BOX/chshim/chmod"; chmod +x "$BOX/chshim/chmod"
SRPATH="$BOX/chshim:$SHIM:$PATH"; d="$(run TMPDIR="$OKD" $F -- tst_ 1024)"; rc=$?; SRPATH=""
[ $rc = 2 ] && [ -z "$d" ] && grep -q "cannot set mode 0700" "$BOX/err" && ok "a failing chmod of the leaf: exit 2, nothing printed (S2-10)" || ko "chmod failure ($rc,$d)"
d="$( umask 0777; run TMPDIR="$OKD" $F -- tst_ 1024 )"; rc=$?
[ $rc = 0 ] && [ -d "$d" ] && [ "$(stat -c %a "$d")" = 700 ] && ok "leaf mode is 0700 under umask 0777 (S2-10)" || ko "umask 0777 leaf ($rc,$d)"
# 47 [R3-3/R3-4/R3-7 one parser] scratch_root.sh keeps its own number check (sr_u63) because it must validate what a floor library ANSWERS (the stub
# tests above); it is a twin of storage_budget.sh _storage_norm, so the two are pinned to agree: for each value the stub floor is refused (exit 2)
# exactly when _storage_is_uint refuses it, and a value both accept is read as decimal.
( . "$LIBSRC/storage_budget.sh" || exit 9
  for v in 0 00 7 007 050 08 123456789012345678 0000000000000000000000000012 999999999999999999 1000000000000000000 99999999999999999999 "" -1 +1 0x10 1e3 " 5" "5 " abc; do
    if _storage_is_uint "$v"; then want_ok=1; else want_ok=0; fi
    d="$(runstub STUB_FLOOR="$v" STUB_FREE=999999999999999999 -- tst_ 1)"; rc=$?
    if [ "$want_ok" = 1 ]; then [ "$rc" != 2 ] && echo "ok   twin: [$v] accepted by both (rc $rc)" || echo "FAIL twin: [$v] accepted by _storage_norm, refused by sr_u63"
    else [ "$rc" = 2 ] && echo "ok   twin: [$v] refused by both" || echo "FAIL twin: [$v] refused by _storage_norm, accepted by sr_u63 (rc $rc)"; fi
  done ) >"$BOX/twin.out"
cat "$BOX/twin.out"; pass=$((pass+$(grep -c '^ok' "$BOX/twin.out"))); fail=$((fail+$(grep -c '^FAIL' "$BOX/twin.out")))
[ -s "$BOX/twin.out" ] || ko "twin table produced nothing"
# 17 the real passwd home is not what is tested: the fixture passwd home is a shim, a real home path is never created here
[ ! -e "$BOX/fakehome" ] && ok "fixture isolation: HOME dir never created" || ko "fakehome created"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
