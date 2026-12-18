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
cleanup() { rm -rf -- "${BOX:?}"; }
trap cleanup EXIT
PW="$BOX/pw"; WORK="$BOX/work"; OKD="$BOX/okdir"; SHIM="$BOX/shim"; DFS="$BOX/dfshim"
mkdir -p "$PW" "$WORK" "$OKD" "$SHIM" "$DFS"
printf '#!/bin/sh\necho "x:x:$(id -u):$(id -g)::%s:/bin/sh"\n' "$PW" >"$SHIM/getent"; chmod +x "$SHIM/getent"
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
d="$(run TMPDIR="$OKD" $F -- tst_ 12x)"; [ $? = 2 ] && ok "non-numeric budget: exit 2" || ko "need"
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
TT="$(mktemp -d /tmp/sr_t.XXXXXX)"; ln -sfn "$TT" "$BOX/lnk_tmp"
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
[ $rc = 2 ] && [ -z "$d" ] && ok "an unreadable HELIX_WORK_DIR_FILE declares nothing: exit 2" || ko "missing file ($rc,$d)"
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
[ $rc = 2 ] && [ -z "$d" ] && ok "storage_budget.sh missing: exit 2" || ko "no storage_budget ($rc,$d)"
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
# 17 the real passwd home is not what is tested: the fixture passwd home is a shim, a real home path is never created here
[ ! -e "$BOX/fakehome" ] && ok "fixture isolation: HOME dir never created" || ko "fakehome created"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
