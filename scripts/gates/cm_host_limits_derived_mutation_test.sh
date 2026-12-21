#!/usr/bin/env bash
# cm_host_limits_derived_mutation_test.sh — paired §1.1 test for CM-HOST-LIMITS-DERIVED.
# Builds fixture git repositories in a mktemp sandbox and runs the gate (a COPY of gate + scanner) against them.
# Every fixture carries the corpus control needle line (scripts/control.sh) unless the case removes it.
#   G1  golden-FALSE  derived / override / annotated / comment-carrier lines, empty baseline        -> PASS (0)
#   G2  golden-TRUE   a new `timeout 30 ...` literal                                                -> FAIL (1), named
#   G3  baselined     the same literal listed once in the multiset baseline                         -> PASS (0)
#   G4  no reason     `sleep 5 # host-limit: constant` (annotation without a reason)                 -> FAIL (1)
#   G5  BLIND         empty corpus -> 2; missing baseline -> 2 (each named by the scanner, scanner exit 2)
#   G6  F6 bypass     trailing `# nproc` token                                                       -> FAIL (1)
#   G7  F6 bypass     unrelated `${_z:-}` on the line                                                -> FAIL (1)
#   G8  F6 bypass     annotation inside a string                                                     -> FAIL (1)
#   G9  F6 bypass     one-word annotation reason                                                     -> FAIL (1)
#   G10 F9 bypass     `*) timeout 30 x ;;` case arm                                                  -> FAIL (1)
#   G11 F7 copies     3 identical copies, baseline allows 1                   -> FAIL (1), the NEW-LITERAL line names it
#   G12 F7 stale      baseline row whose literal is gone                    -> FAIL (1), the STALE-BASELINE line names it
#   G13 F7 growth     baseline grew vs --base-ref (new literal + new row)                            -> FAIL (1)
#   G14 RM7           same path, a DIFFERENT literal than the baselined one                          -> FAIL (1)
#   G15 F8 control    corpus control needle absent                                  -> BLIND (2), named, scanner exit 2
#   G16 F8 unreadable a walked file cannot be read                -> BLIND (2), UNREADABLE line names it, scanner exit 2
#   G17 F10           baseline not UTF-8                                            -> BLIND (2), named, scanner exit 2
#   G18 F10 usage     unknown option                                                                 -> 64
#   G19 r2 F-C        a literal followed by `; nproc >/dev/null` (token in ANOTHER statement)       -> FAIL (1)
#   G20 r2 F-C        `n=$(nproc); JOBS=$((n / 2))` (derived variable used by the literal's statement) -> PASS (0)
#   G21 r3 R3-C       a literal followed by `& nproc >/dev/null` (token after a background `&`)        -> FAIL (1)
#   G22 r3 R3-C       `x=$(nproc); <literal> -x` (derived name only inside an option word)            -> FAIL (1)
#   G23 r3 R3-C       `<literal> "nproc is the tool"` (token only in plain string text)               -> FAIL (1)
#   G24 r3 R3-C       `<literal> | grep nproc` (token after a pipe)                                    -> FAIL (1)
#   G25 r3 R3-C       `JOBS=$( { echo 4; nproc; } )` (the match starts in the enclosing statement)    -> PASS (0)
#                     (review r9 C: the earlier `nproc || echo 4` text is a literal fallback now, so FAIL)
#   G26 r4 RV-S1      `<literal> 'nproc is not called here'` (token only in single-quoted text)        -> FAIL (1)
#   G27 r4 RV-S2      `JOBS=$((n / 2)); n=$(nproc)` (variable assigned in a LATER statement)           -> FAIL (1)
#   G28 r4 F-B        `( n=$(nproc); <literal> )` (statement list inside a ( ) group)                  -> FAIL (1)
#   G29 r4 F-B        a derived mem-fraction hit and a literal on ONE line (every match is reported)   -> FAIL (1)
#   G30 r4 F-B        the closing line of a multi-line "string" followed by a literal                  -> FAIL (1)
#   G31 r4 F-B        a heredoc body with an apostrophe, then `<literal> $(nproc)` (no quote carried)  -> PASS (0)
#   G32 r4 F-B        `n=$(nproc); ( JOBS=$((n / 2)) )` (a variable of the enclosing list derives)     -> PASS (0)
#   G33 r6 G-2        DEFAULT mode (no flag): `main` + a checked-out branch that grew the baseline     -> FAIL (1)
#   G34 r6 G-2        the same tree with --no-base-ref (so the FAIL above is the growth check)          -> PASS (0)
#   G35 r6 closed     default mode in a repository without a `main` ref                              -> BLIND (2), named
#   G36 r6 F5         --root / --baseline / --base-ref without a value, and `--root ''`               -> 64 each, never a hang
#   G37 r6 G-3        G33 with the caller's GIT_DIR pointing at the main-less repository             -> FAIL (1)
#   G38 r6 G-3        the scanner itself, run with GIT_DIR / GIT_INDEX_FILE of another repository     -> PASS (0)
#   G39 r6 SM1        `<literal> | nproc >/dev/null` (a pipe partner at its own command word)          -> FAIL (1)
#   G40 r6 R3-C       `<literal> "a; nproc"` (a command shape only inside double-quoted text)       -> FAIL (1)
#   Every BLIND (2) answered by the scanner (G5, G15-G17, G44-G49, G55, G56) also needs the scanner's own exit 2
#                     (review r7 sweep: the gate maps any other scanner exit to BLIND too).
#   META r6           eleven injected scanner copies, each with ONE wrong needle in one self-test table (positive,
#                     python, multi, multi-line, negative, comment, file, a derived needle that is literal, a needle
#                     another alternative also derives, an alternative without needles, a needle naming an unknown
#                     alternative) -> BLIND (2) AND the gate output names that needle's own failure (`2+`); a copy
#                     that is BLIND for another reason does not count (review r6: the r5-shaped redundant needle was
#                     BLIND only because it matched no parallelism hit, so it proved nothing about the proof it named)
#   META r7 N5        six more copies, one wrong needle each in the grammar table (a needle the alternative does not
#                     need, a hit needle it does not match, a near miss it matches, a needle naming an unknown
#                     alternative, an alternative without needles, a hit at the wrong column) -> BLIND (2) AND named
#                     (`2+`); 17 copies in all
#   G41 r7 RS-1      base baseline allows 1 copy, the source had 2 already, HEAD baseline allows 2  -> FAIL (1), BASELINE-GREW
#   G42 r7 RS-3       base baseline in the exact legacy 3-column format lists the key                  -> PASS (0), named legacy
#   G43 r7 N3         legacy base baseline without the key (the line pre-existed in the source)       -> FAIL (1), BASELINE-GREW
#   G44 r7 RS-2       --base-ref that does not resolve                                                -> BLIND (2), named
#   G45 r7 N3         legacy 3-column base baseline with a repeated row                               -> BLIND (2), named
#   G46 r7 N3         multiset base baseline with a duplicated key                                    -> BLIND (2), named
#   G47 r7 N3         base baseline not UTF-8                                                         -> BLIND (2), named
#   G48 r7 N3         base baseline row with a non-numeric count                                      -> BLIND (2), named
#   G49 r7 N3         legacy base baseline row with an empty field                                    -> BLIND (2), named
#   G50 r7 N7         first introduction (no base baseline), the baselined line pre-existed           -> PASS (0), scope named
#   G51 r7 N7         first introduction, HEAD adds the literal to a file AND a baseline row          -> FAIL (1), NOT-PRE-EXISTING
#   G52 r7 N7         first introduction, HEAD adds a NEW file with the literal AND a row             -> FAIL (1), NOT-PRE-EXISTING
#   G53 r7 N7         first introduction, HEAD edits another line of the file (scanned at base)      -> PASS (0)
#   G54 r7 N7         base baseline already allowed 2, the source had 1, HEAD adds the second copy    -> FAIL (1), NOT-PRE-EXISTING
#   G55 r7 N7         the baselined path was a directory at the base                                  -> BLIND (2), named
#   G56 r7 N7         the baselined file was over the size cap at the base and changed since          -> BLIND (2), named
#   G57 r7 N7         --no-base-ref names what it did not check                                       -> PASS (0), named
#   G58 r7 RS-4/N5    `timeout -s KILL 30 x` + `timeout --kill-after=5 300 x`, exact baseline (1 + 2) -> PASS (0)
#   G59 r7 sweep      --root that is not a directory                                -> BLIND (2), named by the gate
#   G60 r7 sweep      no python3 on PATH                                            -> BLIND (2), named by the gate
#   G61 r7 sweep      the gate's own checkout has no readable scanner               -> BLIND (2), named by the gate
#   G62 r8 F3         a new literal COMMITTED on main, origin/main = the base       -> FAIL (1): the base is the remote trunk
#   G63 r8 F3         committed on main, NO remote trunk ref at all                 -> BLIND (2): HEAD cannot be told from main
#   G64 r8 F3         HEAD already published (origin/main = HEAD), clean tree       -> PASS (0) with the BASE-IS-HEAD note
#   G65 r8 F3         a mirror remote at HEAD, origin lagging                       -> FAIL (1): the octopus base is the oldest
#   G66 r8 F3         HEAD published + an UNCOMMITTED second literal                -> FAIL (1): only the uncommitted one
#   G67 r8 F3         the remote trunk is called master                             -> FAIL (1)
#   G72 r1 F4         a literal annotated `# host-limit: reviewed looks fine` (no such class)       -> FAIL (1), NEW-LITERAL
#   G73 r1 F8         a literal after column 700 of a line                                          -> FAIL (1), NEW-LITERAL
#   G74 r1 F8         a line of 20100 chars (over the scan cap)                                     -> FAIL (1), TRUNCATED-LINE
#   G75 r1 F8         a 19000-char clean line (under the cap)                                       -> PASS (0)
#   G76 r1 F11        a change adds an annotated literal                                            -> PASS (0), EXEMPT-NEW line names it
#   G77 r1 F11        the annotated literal pre-existed at the base                                 -> PASS (0), EXEMPT-NEW: 0
#   STUBS r6 G-1/G-6  stub scanners: only exit 0 + ONE `VERDICT: PASS` and exit 1 + ONE `VERDICT: FAIL` are believed;
#                     exit 64, a contradicting or a doubled verdict, a crash are BLIND (2); a probe scanner sees no
#                     caller GIT_* variable (G-3)
# Then each mutation of the SCANNER copy (sed and exact-text mutants) MUST turn at least one case or META result wrong,
# and each mutation of the GATE copy MUST turn at least one case or STUBS result wrong (killed).
# Usage: bash scripts/gates/cm_host_limits_derived_mutation_test.sh     Exit: 0 all pass and all killed, 1 otherwise.
set -u
# hermetic: no caller GIT_* variable reaches the fixtures' git calls or the gate runs (review r6 G-3); the cases that
# test the gate's own cleanup export theirs explicitly
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
while IFS= read -r _v; do case "$_v" in GIT_*) unset "$_v" ;; esac; done < <(compgen -e); unset _v
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'chmod -R u+rwX "${sb:?}" 2>/dev/null; rm -rf "${sb:?}"' EXIT
ctl='# host-limit-control-needle: timeout 7 (corpus walk control)'   # host-limit: test-fixture control needle text of the fixture corpora
gc() { local d="$1"; shift; git -C "$d" -c user.email=t@t -c user.name=t "$@"; }
mkfix() { # mkfix <dir> <file-content> [no-control]
  mkdir -p "$1/scripts"; printf '%s\n' "$2" > "$1/scripts/a.sh"
  [ "${3:-}" = no-control ] || printf '%s\n' "$ctl" > "$1/scripts/control.sh"
  git -C "$1" init -q -b fixture && gc "$1" add -A && gc "$1" commit -qm f   # no `main`: --no-base-ref is load-bearing
}
clean='#!/bin/sh
J=$(( $(nproc) / 2 ))
T="${X_TIMEOUT:-30}"
# a comment that mentions time''out 30 is a carrier, not a literal
sleep 5  # host-limit: constant poll interval of the external protocol'  # host-limit: test-fixture gate fixture text (string content, r5 carry)
tl="time""out 30 curl -s http://example.invalid"   # assembled so this SOURCE line is not itself a literal
t2="time""out 45 curl -s http://example.invalid"
mkfix "$sb/f1" "$clean"
mkfix "$sb/f2" "$clean
$tl"
mkfix "$sb/f4" "$clean
sleep 5  # host-limit: constant"   # host-limit: test-fixture gate fixture text (annotation without a reason)
mkdir -p "$sb/f5"; git -C "$sb/f5" init -q
mkfix "$sb/f6" "$clean
$tl  # nproc"
mkfix "$sb/f7" "$clean
$tl \"\${_z:-}\""
mkfix "$sb/f8" "$clean
echo \"# host-limit: constant two words\"; $tl"
mkfix "$sb/f9" "$clean
$tl  # host-limit: constant x"
mkfix "$sb/f10" "$clean
case x in
  *) $tl ;;
esac"
mkfix "$sb/f11" "$clean
$tl
$tl
$tl"
mkfix "$sb/f14" "$clean
$t2"
mkfix "$sb/f17" "$clean
$tl; nproc >/dev/null"
fx18='n=$(nproc); JOBS=$((n / 2))'   # host-limit: test-fixture G20 fixture text
fx23='JOBS=$( { echo 4; nproc; } )'   # host-limit: test-fixture G25 fixture text
fx26="$tl 'nproc is not called here'"
fx27='JOBS=$((n / 2)); n=$(nproc)'   # host-limit: test-fixture G27 fixture text
fx28="( n=\$(nproc); $tl )"
fx29="MEM_PCT=\$(( total_kb * 6""0 / 100 )); $tl"
fx30="x=\"first part
nproc\"; $tl"
fx31="cat <<EOF
it's text
EOF
$tl \$(nproc)"
fx32='n=$(nproc); ( JOBS=$((n / 2)) )'   # host-limit: test-fixture G32 fixture text
mkfix "$sb/f18" "$clean
$fx18"
mkfix "$sb/f19" "$clean
$tl & nproc >/dev/null"
mkfix "$sb/f20" "$clean
x=\$(nproc); $tl -x"
mkfix "$sb/f21" "$clean
$tl \"nproc is the tool\""
mkfix "$sb/f22" "$clean
$tl | grep nproc"
mkfix "$sb/f23" "$clean
$fx23"
mkfix "$sb/f26" "$clean
$fx26"
mkfix "$sb/f27" "$clean
$fx27"
mkfix "$sb/f28" "$clean
$fx28"
mkfix "$sb/f29" "$clean
$fx29"
mkfix "$sb/f30" "$clean
$fx30"
mkfix "$sb/f31" "$clean
$fx31"
mkfix "$sb/f32" "$clean
$fx32"
# G39 / G40 (review r6): since r6 a derivation counts only at a command word, so G24 (`| grep nproc`) and G23
# (`"nproc is the tool"`) no longer tell a split statement or blanked string text apart; these two do
mkfix "$sb/f39" "$clean
$tl | nproc >/dev/null"
mkfix "$sb/f40" "$clean
$tl \"a; nproc\""
# G72-G75 (review r1 F4 / F8): the annotation class set is closed (`reviewed` is no class); a literal after column 600 is
# still a literal; a line over the scan cap is a GAP that FAILs the gate; a long clean line under the cap passes
pad700="$(printf 'x%.0s' $(seq 1 700))"; pad19k="$(printf 'x%.0s' $(seq 1 19000))"; pad20k="$(printf 'x%.0s' $(seq 1 20100))"
mkfix "$sb/f72" "$clean
$tl  # host-limit: reviewed looks fine"
mkfix "$sb/f73" "$clean
echo $pad700; $tl"
mkfix "$sb/f74" "$clean
echo $pad20k"
mkfix "$sb/f75" "$clean
echo $pad19k"
mkfix "$sb/f15" "$clean" no-control
mkfix "$sb/f16" "$clean"; printf 'x\n' > "$sb/f16/scripts/z.sh"; gc "$sb/f16" add -A; gc "$sb/f16" commit -qm z; chmod 000 "$sb/f16/scripts/z.sh"
# G13: the base commit has an empty baseline; HEAD adds a literal AND a matching baseline row
mkfix "$sb/f13" "$clean"; mkdir -p "$sb/f13/config/host_limits"; : > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm base; base13="$(git -C "$sb/f13" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" > "$sb/f13/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm grow
# G33/G34/G37: `main` holds an empty baseline; the checked-out branch `feat` adds a literal AND a matching baseline row
mkdir -p "$sb/f33/scripts" "$sb/f33/config/host_limits"; printf '%s\n' "$clean" > "$sb/f33/scripts/a.sh"
printf '%s\n' "$ctl" > "$sb/f33/scripts/control.sh"; : > "$sb/f33/config/host_limits/baseline.tsv"
git -C "$sb/f33" init -q -b main && gc "$sb/f33" add -A && gc "$sb/f33" commit -qm base && git -C "$sb/f33" checkout -q -b feat
printf '%s\n' "$clean" "$tl" > "$sb/f33/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f33/config/host_limits/baseline.tsv"
gc "$sb/f33" add -A; gc "$sb/f33" commit -qm grow
# G35: a repository without any `main` ref (its branch is `trunk`)
mkdir -p "$sb/f35/scripts"; printf '%s\n' "$clean" > "$sb/f35/scripts/a.sh"; printf '%s\n' "$ctl" > "$sb/f35/scripts/control.sh"
git -C "$sb/f35" init -q -b trunk && gc "$sb/f35" add -A && gc "$sb/f35" commit -qm t
# review r8 F3 (G62-G67): work COMMITTED ON main (the §11.4.288 default). `merge-base HEAD main` is HEAD itself there, which made
# the growth check compare the tree with itself. The base is now the remote trunk tip (the last published state).
mkdir -p "$sb/f62/scripts" "$sb/f62/config/host_limits"; printf '%s\n' "$clean" > "$sb/f62/scripts/a.sh"
printf '%s\n' "$ctl" > "$sb/f62/scripts/control.sh"; : > "$sb/f62/config/host_limits/baseline.tsv"
git -C "$sb/f62" init -q -b main && gc "$sb/f62" add -A && gc "$sb/f62" commit -qm base; base62="$(git -C "$sb/f62" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" > "$sb/f62/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f62/config/host_limits/baseline.tsv"
gc "$sb/f62" add -A; gc "$sb/f62" commit -qm "grow on main"
mkremote() { git -C "$1" remote add "$2" /nonexistent/remote.git 2>/dev/null; git -C "$1" update-ref "refs/remotes/$2/$3" "$4"; }
cp -a "$sb/f62" "$sb/f63"; cp -a "$sb/f62" "$sb/f64"; cp -a "$sb/f62" "$sb/f65"; cp -a "$sb/f62" "$sb/f66"; cp -a "$sb/f62" "$sb/f67"
mkremote "$sb/f62" origin main "$base62"                                               # G62: published state = the base
                                                                                       # G63: no remote ref at all
mkremote "$sb/f64" origin main "$(git -C "$sb/f62" rev-parse HEAD)"                    # G64: HEAD already published
mkremote "$sb/f65" origin main "$base62"; mkremote "$sb/f65" mirror main "$(git -C "$sb/f62" rev-parse HEAD)"   # G65: a mirror at HEAD, origin lagging
mkremote "$sb/f66" origin main "$(git -C "$sb/f62" rev-parse HEAD)"                    # G66: published + an UNCOMMITTED second literal and row
printf '%s\n' "$clean" "$tl" "$t2" > "$sb/f66/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\nscripts/a.sh\ttimeout\t%s\t1\n' "$tl" "$t2" > "$sb/f66/config/host_limits/baseline.tsv"
mkremote "$sb/f67" origin master "$base62"                                             # G67: the remote trunk is called master
# G68-G71 (review r3 B): the change is already published (origin/main = HEAD), as right after a pull
for _f in f68 f69 f70; do cp -a "$sb/f64" "$sb/$_f"; done
git -C "$sb/f68" update-ref ORIG_HEAD "$base62"                                          # G68: git's pre-update commit
other="$(git -C "$sb/f70" -c user.email=t@t -c user.name=t commit-tree -m unrelated "$(git -C "$sb/f70" rev-parse 'HEAD^{tree}')")"
git -C "$sb/f70" update-ref ORIG_HEAD "$other"                                           # G70: an unrelated ORIG_HEAD is not used
cp -a "$sb/f64" "$sb/f71"                                                                # G71: origin/main shares no history with HEAD
other71="$(git -C "$sb/f71" -c user.email=t@t -c user.name=t commit-tree -m unrelated "$(git -C "$sb/f71" rev-parse 'HEAD^{tree}')")"
git -C "$sb/f71" update-ref refs/remotes/origin/main "$other71"
# G80-G81 (review r1 F1, round 2): a re-grown ratchet. C adds two identical literals (row count 2), D ratchets to one (the
# published trunk), HEAD re-adds the second. The ambient CONSTITUTION_UPDATE_OLD_REF (an OLD ancestor) used to move the
# base to C and turn this FAIL into a PASS; the env value is now never read (only --pre-update-ref is).
mkdir -p "$sb/f80/scripts" "$sb/f80/config/host_limits"; printf '%s\n' "$clean" > "$sb/f80/scripts/a.sh"
printf '%s\n' "$ctl" > "$sb/f80/scripts/control.sh"; : > "$sb/f80/config/host_limits/baseline.tsv"
git -C "$sb/f80" init -q -b main && gc "$sb/f80" add -A && gc "$sb/f80" commit -qm base
printf '%s\n' "$clean" "$tl" "$tl" > "$sb/f80/scripts/a.sh"; printf 'scripts/a.sh\ttimeout\t%s\t2\n' "$tl" > "$sb/f80/config/host_limits/baseline.tsv"
gc "$sb/f80" add -A; gc "$sb/f80" commit -qm C; c80="$(git -C "$sb/f80" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" > "$sb/f80/scripts/a.sh"; printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f80/config/host_limits/baseline.tsv"
gc "$sb/f80" add -A; gc "$sb/f80" commit -qm D; d80="$(git -C "$sb/f80" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" "$tl" > "$sb/f80/scripts/a.sh"; printf 'scripts/a.sh\ttimeout\t%s\t2\n' "$tl" > "$sb/f80/config/host_limits/baseline.tsv"
gc "$sb/f80" add -A; gc "$sb/f80" commit -qm E
mkremote "$sb/f80" origin main "$d80"
# G38: another repository whose index lists a file the scanned tree does not have
mkdir -p "$sb/f38/scripts"; printf 'y=1\n' > "$sb/f38/scripts/only_in_f38.sh"
git -C "$sb/f38" init -q -b other && gc "$sb/f38" add -A && gc "$sb/f38" commit -qm o
# review r7 N3/N4/N7: two-commit fixtures (base, then HEAD); the gate runs with --base-ref HEAD~1
T=$'\t'
mkhist() { # mkhist <dir> <base a.sh> <base baseline|ABSENT> <head a.sh> <head baseline>
  mkdir -p "$1/scripts" "$1/config/host_limits"; printf '%s\n' "$ctl" > "$1/scripts/control.sh"; printf '%s\n' "$2" > "$1/scripts/a.sh"
  [ "$3" = ABSENT ] || printf '%s' "$3" > "$1/config/host_limits/baseline.tsv"
  git -C "$1" init -q -b fixture && gc "$1" add -A && gc "$1" commit -qm base
  printf '%s\n' "$4" > "$1/scripts/a.sh"; printf '%s' "$5" > "$1/config/host_limits/baseline.tsv"
  gc "$1" add -A; gc "$1" commit -qm head
}
r1="scripts/a.sh${T}timeout${T}$tl"   # the key of the $tl line in scripts/a.sh
# G76/G77 (review r1 F11): an exemption a change ADDS is listed (never a failure); one that pre-existed is not
ann76="$tl  # host-limit: constant external service deadline"   # host-limit: test-fixture G76 fixture text
mkhist "$sb/f76" "$clean" ABSENT "$clean
$ann76" ""
mkhist "$sb/f77" "$clean
$ann76" ABSENT "$clean
$ann76
# an unrelated edit" ""
mkhist "$sb/f41" "$clean
$tl
$tl" "$r1${T}1
" "$clean
$tl
$tl" "$r1${T}2
"
mkhist "$sb/f42" "$clean
$tl" "$r1
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f43" "$clean
$tl" "scripts/a.sh${T}timeout${T}$t2
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f45" "$clean
$tl" "$r1
$r1
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f46" "$clean
$tl" "$r1${T}1
$r1${T}1
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f47" "$clean
$tl" "$(printf '\377\376 not utf8')
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f48" "$clean
$tl" "$r1${T}x
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f49" "$clean
$tl" "scripts/a.sh${T}timeout${T}
" "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f50" "$clean
$tl" ABSENT "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f51" "$clean" ABSENT "$clean
$tl" "$r1${T}1
"
mkhist "$sb/f52" "$clean" ABSENT "$clean" "scripts/b.sh${T}timeout${T}$tl${T}1
"
printf '%s\n' "$tl" > "$sb/f52/scripts/b.sh"; gc "$sb/f52" add -A; gc "$sb/f52" commit -q --amend -m head
mkhist "$sb/f53" "$clean
$tl" ABSENT "$clean
# an edited line elsewhere in the file
$tl" "$r1${T}1
"
mkhist "$sb/f54" "$clean
$tl" "$r1${T}2
" "$clean
$tl
$tl" "$r1${T}2
"
mkdir -p "$sb/f55/scripts/d.sh" "$sb/f55/config/host_limits"; printf '%s\n' "$ctl" > "$sb/f55/scripts/control.sh"
printf 'x\n' > "$sb/f55/scripts/d.sh/x"; printf '%s\n' "$clean" > "$sb/f55/scripts/a.sh"
git -C "$sb/f55" init -q -b fixture && gc "$sb/f55" add -A && gc "$sb/f55" commit -qm base
git -C "$sb/f55" rm -rq scripts/d.sh; printf '%s\n' "$tl" > "$sb/f55/scripts/d.sh"
printf 'scripts/d.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f55/config/host_limits/baseline.tsv"; gc "$sb/f55" add -A; gc "$sb/f55" commit -qm head
mkhist "$sb/f56" "$clean
$tl
#$(printf '%*s' 1000100 '' | tr ' ' '#')" ABSENT "$clean
$tl" "$r1${T}1
"
mkfix "$sb/f58" "$clean
time""out -s KILL 30 x
time""out --kill-after=5 300 x"
# the exact baseline of f58: line 7 holds two literals (the kill-after 5 and the duration 300), line 6 one
printf 'scripts/a.sh\ttimeout\t%s\t1\nscripts/a.sh\ttimeout\t%s\t2\n' "time""out -s KILL 30 x" "time""out --kill-after=5 300 x" > "$sb/base58.tsv"
: > "$sb/empty.tsv"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/base3.tsv"
printf '\377\376 not utf8\n' > "$sb/bad.tsv"
mkgate() { # mkgate <dir>
  mkdir -p "$1/scripts/gates" "$1/scripts/host_limits"
  cp "$src/scripts/gates/cm_host_limits_derived.sh" "$1/scripts/gates/"
  cp "$src/scripts/host_limits/scan_host_literals.py" "$1/scripts/host_limits/"
}
run_cases() { # run_cases <gate-dir> -> exit codes of G1..G40 (G5 and G36 have more than one)
  local g="$1/scripts/gates/cm_host_limits_derived.sh" o=""
  r() { bash "$g" --no-base-ref "$@" >/dev/null 2>&1; o="$o $?"; }
  # review r7 sweep: a BLIND answer counts only when the SCANNER gave it, with its own reason line AND its own exit 2. The
  # gate maps every other scanner exit to BLIND as well, so an exit check alone passed with a scanner `return 2 -> 0` or
  # with the scanner's reason line suppressed.
  sb2() { # sb2 <out file> <ERE of the scanner's own VERDICT reason>
    grep -Eq -- "^VERDICT: BLIND \($2" "$1" \
      && [ "$(tail -n 1 "$1")" = "VERDICT: BLIND (CM-HOST-LIMITS-DERIVED: scanner exit 2, verdict 'BLIND')" ]
  }
  # a FAIL counts only with the violation line that names it (review r7 sweep: STALE-BASELINE suppressed still exited 1)
  rl() { # rl <case> <letter> <ERE> <gate args...>: exit, plus the letter when one output line matches the ERE
    local c="$1" l="$2" pat="$3"; shift 3
    bash "$g" --no-base-ref "$@" > "$sb/g$c.out" 2>&1; o="$o $?"; grep -Eq -- "$pat" "$sb/g$c.out" && o="$o$l"; return 0
  }
  r --root "$sb/f1" --baseline "$sb/empty.tsv"
  bash "$g" --no-base-ref --root "$sb/f2" --baseline "$sb/empty.tsv" > "$sb/g2.out" 2>&1; o="$o $?"
  r --root "$sb/f2" --baseline "$sb/base3.tsv"
  r --root "$sb/f4" --baseline "$sb/empty.tsv"
  # the BLIND cases also name their reason (each guard is checked on its own, not masked by a later one)
  bash "$g" --no-base-ref --root "$sb/f5" --baseline "$sb/empty.tsv" > "$sb/g5.out" 2>&1; o="$o $?"; sb2 "$sb/g5.out" 'empty corpus\)$' && o="${o}e"
  bash "$g" --no-base-ref --root "$sb/f1" --baseline "$sb/nonexistent.tsv" > "$sb/g5b.out" 2>&1; o="$o $?"; sb2 "$sb/g5b.out" 'baseline missing\)$' && o="${o}s"
  r --root "$sb/f6" --baseline "$sb/empty.tsv"
  r --root "$sb/f7" --baseline "$sb/empty.tsv"
  r --root "$sb/f8" --baseline "$sb/empty.tsv"
  r --root "$sb/f9" --baseline "$sb/empty.tsv"
  r --root "$sb/f10" --baseline "$sb/empty.tsv"
  rl 11 f '^NEW-LITERAL.scripts/a.sh:[0-9]+.timeout.*\(found 3, baseline allows 1\)$' --root "$sb/f11" --baseline "$sb/base3.tsv"
  rl 12 j '^STALE-BASELINE.scripts/a.sh.timeout.*\(baseline 1, found 0\) - prune the row in this change$' --root "$sb/f1" --baseline "$sb/base3.tsv"
  bash "$g" --root "$sb/f13" --base-ref "$base13" >/dev/null 2>&1; o="$o $?"
  r --root "$sb/f14" --baseline "$sb/base3.tsv"
  bash "$g" --no-base-ref --root "$sb/f15" --baseline "$sb/empty.tsv" > "$sb/g15.out" 2>&1; o="$o $?"; sb2 "$sb/g15.out" 'corpus control needle `.*` not seen through the file walk\)$' && o="${o}y"
  # G16 must be BLIND through the walk's own read-error branch, naming the file and the error (review r7 sweep: with the
  # handler narrowed the PermissionError escaped to the catch-all and was still BLIND 2, so the exit alone proved nothing)
  bash "$g" --no-base-ref --root "$sb/f16" --baseline "$sb/empty.tsv" > "$sb/g16.out" 2>&1; o="$o $?"
  grep -q $'^UNREADABLE\tscripts/z.sh\tPermissionError$' "$sb/g16.out" && sb2 "$sb/g16.out" '1 walked file\(s\) unreadable\)$' && o="${o}w"
  bash "$g" --no-base-ref --root "$sb/f1" --baseline "$sb/bad.tsv" > "$sb/g17.out" 2>&1; o="$o $?"; sb2 "$sb/g17.out" 'baseline unreadable: ' && o="${o}u"
  r --root "$sb/f1" --bogus-option
  r --root "$sb/f17" --baseline "$sb/empty.tsv"
  r --root "$sb/f18" --baseline "$sb/empty.tsv"
  r --root "$sb/f19" --baseline "$sb/empty.tsv"
  r --root "$sb/f20" --baseline "$sb/empty.tsv"
  r --root "$sb/f21" --baseline "$sb/empty.tsv"
  r --root "$sb/f22" --baseline "$sb/empty.tsv"
  r --root "$sb/f23" --baseline "$sb/empty.tsv"
  for c in 26 27 28 29 30 31 32; do r --root "$sb/f$c" --baseline "$sb/empty.tsv"; done
  bash "$g" --root "$sb/f33" >/dev/null 2>&1; o="$o $?"                         # G33 default mode, no flag
  r --root "$sb/f33"                                                             # G34
  bash "$g" --root "$sb/f35" --baseline "$sb/empty.tsv" > "$sb/g35.out" 2>&1; o="$o $?"; grep -q 'no merge-base' "$sb/g35.out" && o="${o}m"
  for a in --root --baseline --base-ref; do timeout 20 bash "$g" "$a" >/dev/null 2>&1; o="$o $?"; done   # host-limit: test-fixture hang bound of the F5 probe
  timeout 20 bash "$g" --root "" >/dev/null 2>&1; o="$o $?"   # host-limit: test-fixture hang bound of the F5 probe
  GIT_DIR="$sb/f35/.git" bash "$g" --root "$sb/f33" >/dev/null 2>&1; o="$o $?"   # G37
  GIT_DIR="$sb/f38/.git" GIT_INDEX_FILE="$sb/f38/.git/index" GIT_CONFIG_PARAMETERS="'index.threads'='abc'" python3 "$1/scripts/host_limits/scan_host_literals.py" \
    --gate --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"   # G38
  r --root "$sb/f39" --baseline "$sb/empty.tsv"                                  # G39
  r --root "$sb/f40" --baseline "$sb/empty.tsv"                                  # G40
  # review r7: rc, then a letter when the output names the expected reason (a right exit for a wrong reason is wrong)
  h() { # h <case> <letter> <grep -E pattern> <gate args...>; an exit 2 also needs the scanner's own exit 2 (sb2 above)
    local c="$1" l="$2" pat="$3" rc; shift 3
    bash "$g" "$@" > "$sb/g$c.out" 2>&1; rc=$?; o="$o $rc"
    grep -Eq -- "$pat" "$sb/g$c.out" || return 0
    [ "$rc" -ne 2 ] || sb2 "$sb/g$c.out" '' || return 0
    o="$o$l"; return 0
  }
  h 41 g '^BASELINE-GREW.scripts/a.sh.timeout.*base-ref 1, now 2' --root "$sb/f41" --base-ref HEAD~1
  h 42 l '^BASE: baseline at HEAD~1 is in the legacy 3-column format' --root "$sb/f42" --base-ref HEAD~1
  h 43 g '^BASELINE-GREW.scripts/a.sh.timeout.*base-ref 0, now 1' --root "$sb/f43" --base-ref HEAD~1
  h 44 r 'cannot read the baseline at --base-ref no_such_ref_r7' --root "$sb/f42" --base-ref no_such_ref_r7
  h 45 d 'repeats an earlier row' --root "$sb/f45" --base-ref HEAD~1
  h 46 k 'duplicates a key.*has 4 field' --root "$sb/f46" --base-ref HEAD~1
  h 47 n 'is not UTF-8' --root "$sb/f47" --base-ref HEAD~1
  h 48 c 'malformed \(want path.*has 4 field' --root "$sb/f48" --base-ref HEAD~1
  h 49 e 'has 3 field\(s\), not 3 non-empty' --root "$sb/f49" --base-ref HEAD~1
  h 50 i '^VERDICT: PASS .*growth NOT checked \(baseline absent at HEAD~1: first introduction\); pre-existence checked over 1 key' --root "$sb/f50" --base-ref HEAD~1
  h 51 p '^NOT-PRE-EXISTING.scripts/a.sh.timeout.*baseline 1, at base-ref 0' --root "$sb/f51" --base-ref HEAD~1
  h 52 p '^NOT-PRE-EXISTING.scripts/b.sh.timeout.*baseline 1, at base-ref 0' --root "$sb/f52" --base-ref HEAD~1
  h 53 '' 'x^' --root "$sb/f53" --base-ref HEAD~1
  h 54 p '^NOT-PRE-EXISTING.scripts/a.sh.timeout.*baseline 2, at base-ref 1' --root "$sb/f54" --base-ref HEAD~1
  h 55 t 'scripts/d.sh at HEAD~1: unexpected git cat-file answer' --root "$sb/f55" --base-ref HEAD~1
  h 56 o 'scripts/a.sh at HEAD~1: [0-9]+ bytes, over the scanner.s size cap' --root "$sb/f56" --base-ref HEAD~1
  h 57 b '^BASE: no --base-ref: growth and pre-existence NOT checked' --root "$sb/f1" --no-base-ref --baseline "$sb/empty.tsv"
  h 58 a '^VERDICT: PASS' --root "$sb/f58" --no-base-ref --baseline "$sb/base58.tsv"   # G58
  # G59 (review r7 sweep: `|| blind` after the --root cd dropped survived, no case gave a --root that is not a directory)
  bash "$g" --no-base-ref --root "$sb/no_such_dir" --baseline "$sb/empty.tsv" > "$sb/g59.out" 2>&1; o="$o $?"
  [ "$(tail -n 1 "$sb/g59.out")" = "VERDICT: BLIND (CM-HOST-LIMITS-DERIVED: --root is not a directory: $sb/no_such_dir)" ] && o="${o}v"
  # G60, G61 (review r7 sweep: `exit 2 -> 0` on the python3 and the scanner guards survived, no case reached either guard).
  # G60 runs the gate with a PATH that holds only `dirname`, the one program the gate calls before the python3 guard.
  mkdir -p "$sb/nopy"; [ -e "$sb/nopy/dirname" ] || ln -s "$(command -v dirname)" "$sb/nopy/dirname"
  env PATH="$sb/nopy" "$BASH" "$g" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" > "$sb/g60.out" 2>&1; o="$o $?"
  grep -qx 'CM-HOST-LIMITS-DERIVED: BLIND — python3 not found' "$sb/g60.out" \
    && [ "$(tail -n 1 "$sb/g60.out")" = "VERDICT: BLIND (CM-HOST-LIMITS-DERIVED)" ] && o="${o}q"
  # G61 runs a copy of the same gate from a checkout that has no scanner (the instrument always comes from the gate's own
  # checkout, whatever --root says)
  mkdir -p "$sb/noscan/scripts/gates"; cp "$g" "$sb/noscan/scripts/gates/"
  bash "$sb/noscan/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" > "$sb/g61.out" 2>&1; o="$o $?"
  grep -Eqx 'CM-HOST-LIMITS-DERIVED: BLIND — scanner not readable: .*/noscan/scripts/host_limits/scan_host_literals\.py' "$sb/g61.out" \
    && [ "$(tail -n 1 "$sb/g61.out")" = "VERDICT: BLIND (CM-HOST-LIMITS-DERIVED)" ] && o="${o}z"
  # G62-G67 (review r8 F3): default base, work committed on main
  bash "$g" --root "$sb/f62" > "$sb/g62.out" 2>&1; o="$o $?"; grep -q '^BASE-SELECTION: merge-base of HEAD with the remote trunk ref(s) refs/remotes/origin/main = ' "$sb/g62.out" && grep -q '^BASELINE-GREW' "$sb/g62.out" && o="${o}g"
  bash "$g" --root "$sb/f63" > "$sb/g63.out" 2>&1; o="$o $?"; grep -q 'cannot be told apart from HEAD' "$sb/g63.out" && o="${o}h"
  env -u CONSTITUTION_UPDATE_OLD_REF bash "$g" --root "$sb/f64" > "$sb/g64.out" 2>&1; o="$o $?"; grep -q '^BASE-IS-HEAD:' "$sb/g64.out" && grep -q '^VERDICT: BLIND (.*empty comparison' "$sb/g64.out" && ! grep -q '^VERDICT: PASS' "$sb/g64.out" && o="${o}p"
  bash "$g" --root "$sb/f65" > "$sb/g65.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g65.out" && o="${o}o"
  bash "$g" --root "$sb/f66" > "$sb/g66.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW.*(base-ref 1, now 1)\|^BASELINE-GREW.*base-ref 0, now 1' "$sb/g66.out" && o="${o}u"
  bash "$g" --root "$sb/f67" > "$sb/g67.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g67.out" && o="${o}w"
  bash "$g" --root "$sb/f68" > "$sb/g68.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g68.out" && grep -q "and the pre-update commit(s) $base62 = $base62\$" "$sb/g68.out" && o="${o}i"
  bash "$g" --pre-update-ref "$base62" --root "$sb/f69" > "$sb/g69.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g69.out" && o="${o}j"
  env -u CONSTITUTION_UPDATE_OLD_REF bash "$g" --root "$sb/f70" > "$sb/g70.out" 2>&1; o="$o $?"; grep -q '^BASE-IS-HEAD:' "$sb/g70.out" && o="${o}k"
  env -u CONSTITUTION_UPDATE_OLD_REF bash "$g" --root "$sb/f71" > "$sb/g71.out" 2>&1; o="$o $?"; grep -q 'no common ancestor of HEAD' "$sb/g71.out" && o="${o}a"
  h 72 c '^NEW-LITERAL.*scripts/a.sh:6' --no-base-ref --root "$sb/f72" --baseline "$sb/empty.tsv"
  h 73 d '^NEW-LITERAL.*scripts/a.sh:6' --no-base-ref --root "$sb/f73" --baseline "$sb/empty.tsv"
  h 74 e '^TRUNCATED-LINE.scripts/a.sh:6' --no-base-ref --root "$sb/f74" --baseline "$sb/empty.tsv"
  h 75 f '^VERDICT: PASS' --no-base-ref --root "$sb/f75" --baseline "$sb/empty.tsv"
  h 76 g '^EXEMPT-NEW.scripts/a.sh:6.timeout.annotated:constant' --root "$sb/f76" --base-ref HEAD~1
  h 77 j '^EXEMPT-NEW: 0 exemption line' --root "$sb/f77" --base-ref HEAD~1
  env -u CONSTITUTION_UPDATE_OLD_REF bash "$g" --root "$sb/f80" > "$sb/g80.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g80.out" && o="${o}m"
  CONSTITUTION_UPDATE_OLD_REF="$c80" bash "$g" --root "$sb/f80" > "$sb/g81.out" 2>&1; o="$o $?"; grep -q '^BASELINE-GREW' "$sb/g81.out" && ! grep -q '^VERDICT: PASS' "$sb/g81.out" && o="${o}n"
  printf '%s' "${o# }"
}
want="0 1 0 1 2e 2s 1 1 1 1 1 1f 1j 1 1 2y 2w 2u 64 1 0 1 1 1 1 0 1 1 1 1 1 0 0 1 0 2m 64 64 64 64 1 0 1 1 1g 0l 1g 2r 2d 2k 2n 2c 2e 0i 1p 1p 0 1p 2t 2o 0b 0a 2v 2q 2z 1g 2h 2p 1o 1u 1w 1i 1j 2k 2a 1c 1d 1e 0f 0g 0j 1m 1n"
mkgate "$sb/gold"; got="$(run_cases "$sb/gold")"
fail=0
if [ "$got" = "$want" ] && grep -q 'NEW-LITERAL.*scripts/a.sh:6.*timeout' "$sb/g2.out"; then echo "GOLD  cases=$got (want $want), G2 names the line"
else echo "GOLD FAILED: cases=$got"; echo "             want=$want"; cat "$sb/g2.out"; fail=1; fi
# G13 control: the same grown tree passes WITHOUT --base-ref, so the FAIL above is the growth check and nothing else
bash "$sb/gold/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f13" >/dev/null 2>&1; c13=$?
if [ "$c13" -eq 0 ]; then echo "G13 control: grown tree passes without --base-ref"; else echo "G13 control FAILED ($c13)"; fail=1; fi
# Exact-text mutants (review r6): the r6 behaviours (S-*), the self-test's own proofs and the gate's verdict / env /
# usage handling. Each old text must occur exactly once in its file, or the mutant is BROKEN.
cat > "$sb/muts.py" <<'PY'
import os, sys
# (name, [(old, new), ...]) -- each old text occurs exactly once in its file, or the mutant is BROKEN
# review r7 RS-4: the reviewer's mutant drops the option part of the `timeout` command alternative (adapted to the r7
# grammar text, which names the option forms; the reviewer's own text no longer occurs)
RS4_OLD = r'''    ("timeout", re.compile(r"(?<![\w-])timeout\s+(?:(?:-[A-Za-z]\s+(?!-)\S+|--?[A-Za-z][\w-]*(?:=\S+|\s+[A-Z]{3,}\b)?)\s+)*"
'''
RS4_NEW = r'''    ("timeout", re.compile(r"(?<![\w-])timeout\s+"
'''
SCAN = [
    ("r1 F11 a new exemption is not listed",
     [('        for ln in lines:\n            print(ln)\n', '        for ln in lines:\n            pass\n')]),
    ("r1 F11 an exemption that pre-existed is listed as new",
     [('h["text"] not in base_lines[h["path"]]:', 'True:')]),
    # review r1 F4/F8 (RV-S2 adopted verbatim: `reviewed` joins the closed annotation set)
    ("r1 RV-S2 an invented annotation class `reviewed` is accepted",
     [('host-limit:\\s*(derived|override|constant|test-fixture)(?=', 'host-limit:\\s*(derived|override|constant|test-fixture|reviewed)(?=')]),
    ("r1 F4 the annotation class match is case-insensitive",
     [('ANNOT = re.compile(r"host-limit:\\s*(derived|override|constant|test-fixture)(?=\\s|$)\\s*(\\S.*)?")', 'ANNOT = re.compile(r"host-limit:\\s*(derived|override|constant|test-fixture)(?=\\s|$)\\s*(\\S.*)?", re.I)')]),
    ("r1 F8 the scan cap is back at column 600",
     [('LINE_CAP = 20000 ', 'LINE_CAP = 600 ')]),
    ("r1 F8 the scan cap is far over the real limit (a long line is never a gap)",
     [('LINE_CAP = 20000 ', 'LINE_CAP = 10**9 ')]),
    ("r1 F8 the gate ignores a truncated GAP",
     [('        if g.startswith("GAP\\ttruncated\\t"):\n', '        if False and g.startswith("GAP\\ttruncated\\t"):\n')]),
    ("r1 F8 a truncated GAP is printed but not counted",
     [('(text past the cap was not scanned; a literal there would pass)")\n            fails += 1\n', '(text past the cap was not scanned; a literal there would pass)")\n            fails += 0\n')]),
    ("r6 S-2 a blank line keeps the annotation",
     [('        if not s:\n            prev_comment = ""\n', '        if not s:\n')]),
    ("r6 S-2 a code line keeps the annotation",
     [('        prev_comment = comment if pure_comment else ""', '        prev_comment = comment if pure_comment else prev_comment')]),
    ("r6 S-2 a heredoc never ends",
     [('                heredocs.pop(0)', '                pass')]),
    ("r6 <<- delimiter compared with its leading tabs",
     [('            if (full.lstrip("\\t") if tabs else full) == word:', '            if full == word:')]),
    ("r6 S-3 nproc matched as a substring (the r1..r5 shape)",
     [('("nproc-cmd", re.compile(_CMDPOS + r"nproc(?![\\w.-])"))', '("nproc-cmd", re.compile(r"nproc"))')]),
    ("r6 S-3 a capacity variable matched inside a word",
     [('("capacity-var", re.compile(r"(?<![\\w])(?:nproc', '("capacity-var", re.compile(r"(?:nproc')]),
    ("r6 S-3 any word after a blank is a command word",
     [('_CMDPOS = (r"(?:^|(?<=[(`|;&{!]))\\s*', '_CMDPOS = (r"(?:^|(?<=[(`|;&{!])|(?<=\\s))\\s*')]),
    ("r6 S-3 cpu.max matched inside a longer name",
     [('("cgroup-limit-file", re.compile(r"(?<![\\w.-])(?:cpu|memory)\\.max(?![\\w.-])"))', '("cgroup-limit-file", re.compile(r"(?:cpu|memory)\\.max"))')]),
    ("r6 S-3 a host_capacity helper matched inside a longer name",
     [('re.compile(r"(?<![\\w-])(?:hc_(?:derive|measure|cg_walk)\\w*|host_capacity)(?![\\w-])")', 're.compile(r"(?:hc_(?:derive|measure|cg_walk)\\w*|host_capacity)")')]),
    ("r6 S-3 a bare RLIMIT_NPROC derives (no getrlimit call)",
     [('("getrlimit-call", re.compile(r"(?<![\\w])getrlimit\\s*\\("))', '("getrlimit-call", re.compile(r"getrlimit|RLIMIT_NPROC"))')]),
    ("r6 S-3 a word inside a command nested in arithmetic is a use",
     [('if a0 <= p < a1 and not any(k > 0 and a0 <= h0 <= p < h1 for k, (h0, h1, _q) in enumerate(frames or ()))', 'if a0 <= p < a1')]),
    ("r6 S-7 an extension-less shell script is not shell",
     [('            return "sh"\n    return "other"', '            return "other"\n    return "other"')]),
    ("r6 S-7 an extension-less Python script is not Python",
     [('\\S*python[\\d.]*(?:\\s|$)", first):\n            return "py"', '\\S*python[\\d.]*(?:\\s|$)", first):\n            return "other"')]),
    ("r6 S-11 ${X:+N} read as an override",
     [('r"\\$\\{\\w+:?[-=][^}]*\\}|os', 'r"\\$\\{\\w+:?[-=+][^}]*\\}|os')]),
    ("r6 S-12 <<\\EOF is not a heredoc",
     [("<<-?\\s*\\\\?(['\\\"]?)", "<<-?\\s*(['\\\"]?)")]),
    ("r6 S-13 &> splits a statement",
     [('(sep == "&" and line.startswith(">", i + 1))', 'False')]),
    ("r6 S-13 >| splits a statement",
     [('line[i - 1] in "<>"', 'line[i - 1] in "<"')]),
    ("r6 S-18 ulimit -u N reads the limit",
     [('ulimit\\s+-[SH]?u(?![\\w-])(?!\\s*(?:\\d|unlimited(?!\\w)))', 'ulimit\\s+-[SH]?u(?![\\w-])')]),
    ("r6 S-5 a literal in a trailing comment is code",
     [('"comment" if (is_comment or lit >= len(code)) else "code"', '"comment" if is_comment else "code"')]),
    ("r6 annotation class read as a prefix (constants, test-fixture-ish)",
     [('(derived|override|constant|test-fixture)(?=\\s|$)', '(derived|override|constant|test-fixture)')]),
    ("r6 annotation class case-insensitive (Constant)",
     [('\\s*(\\S.*)?")   # closed set', '\\s*(\\S.*)?", re.I)   # closed set')]),
    ("r6 G-3 the scanner keeps the caller's GIT_* variables",
     [('return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}', 'return dict(os.environ)')]),
    ("r6 self-test: the alternative-off proof dropped",
     [('            if not off or off[0]["class"] != "literal":', '            if False:')]),
    ("r6 self-test: the both-directions coverage check dropped",
     [('        if dirs != {"derived", "literal"}:', '        if False:')]),
    ("r6 self-test: positive needles not run",
     [('    for text, kind, cls in NEEDLE_POS:', '    for text, kind, cls in []:')]),
    ("r6 self-test: python needles not run",
     [('    for text, kind, cls in NEEDLE_PY:', '    for text, kind, cls in []:')]),
    ("r6 self-test: multi-hit needles not run",
     [('    for text, kind, cls in NEEDLE_MULTI:', '    for text, kind, cls in []:')]),
    ("r6 self-test: multi-line needles not run",
     [('    for lines, ln, kind, cls in NEEDLE_LINES:', '    for lines, ln, kind, cls in []:')]),
    ("r6 self-test: negative needles not run",
     [('    for text in NEEDLE_NEG:', '    for text in []:')]),
    ("r9 C fallback spans ignored by the scan",   # host-limit: test-fixture mutant text
     [('    fallbacks = fallback_spans(path, lines, gaps)   # review r9 C', '    fallbacks = {}')]),
    ("r9 C self-test: fallback needles not run",   # host-limit: test-fixture mutant text
     [('    for rule, path, lines, ln, want in FALLBACK_NEEDLES:', '    for rule, path, lines, ln, want in []:')]),
    ("r6 self-test: comment needles not run",
     [('    for text, want in NEEDLE_COMMENT:', '    for text, want in []:')]),
    ("r6 self-test: derivation needles not run",
     [('    for alt, path, text, kind, cls in DERIVED_NEEDLES:', '    for alt, path, text, kind, cls in []:')]),
    ("r6 self-test: a needle naming an unknown alternative accepted",
     [('    for a in sorted({a for a, *_r in DERIVED_NEEDLES} - set(names)):', '    for a in []:')]),
    ("r6 self-test: needle failures ignored",
     [('    return 0 if bad == 0 else 2', '    return 0')]),
    ("r6 self-test: file needles not run",
     [('    for path, lines, ln, kind, field, want in NEEDLE_FILES:', '    for path, lines, ln, kind, field, want in []:')]),
    # review r7: the reviewer's mutants verbatim (RS-1..RS-3; RS-4 adapted to the r7 timeout grammar, see above)
    ("RS-1 growth counted only for a key the base baseline lacks",
     [('                if n > old.get(k, 0):\n', '                if old.get(k, 0) == 0:\n')]),
    ("RS-2 every base-ref read error is a first introduction",
     [('            if "exists on disk, but not in" in msg[0] or "does not exist in" in msg[0]:\n', '            if True:\n')]),
    ("RS-3 a legacy base baseline allows nothing",
     [('                old = Counter({k: 10**9 for k in old_keys})\n', '                old = Counter()\n')]),
    ("RS-4 timeout options not matched", [("RS4_OLD", "RS4_NEW")]),
    # review r7 own mutants over the changed scanner code (N3 legacy format, N7 pre-existence, honest scope text)
    ("R7-S1 legacy format accepts any field count",
     [('        if len(parts) != 3 or not all(p.strip() for p in parts):', '        if not all(p.strip() for p in parts):')]),
    ("R7-S2 legacy format accepts a repeated row",
     [('        if ln in keys:\n            return None', '        if False:\n            return None')]),
    ("R7-S3 legacy format accepts an empty field",
     [('        if len(parts) != 3 or not all(p.strip() for p in parts):', '        if len(parts) != 3:')]),
    ("R7-S4 a non-UTF-8 base baseline decoded with replacement",
     [('                text = out.stdout.decode("utf-8")\n', '                text = out.stdout.decode("utf-8", "replace")\n')]),
    ("R7-S5 pre-existence check dropped",
     [('            if n > at_base.get(k, 0):', '            if False:')]),
    ("R7-S6 a path absent at the base pre-exists",
     [('            continue   # not in the base tree: nothing of it pre-exists', '            c.update(cur_by_path.get(p, {})); continue')]),
    ("R7-S7 a changed file reuses the current counts",
     [('                same = fh.read() == data', '                same = True')]),
    ("R7-S8 a non-blob cat-file answer read as a blob",
     [('if len(parts) != 3 or parts[1] != "blob" or not parts[2].isdigit():', 'if len(parts) != 3 or not parts[2].isdigit():')]),
    ("R7-S9 an oversize base blob scanned",
     [('        if size > 1_000_000:\n            return None', '        if False:\n            return None')]),
    ("R7-S10 pre-existence vacuous on first introduction (the r6 shape)",
     [('        cur_by_path = {}\n', '        if out.returncode != 0:\n            base = Counter()\n        cur_by_path = {}\n')]),
    ("R7-S11 the PASS line claims growth checked on first introduction",
     [('                growth = f"NOT checked (baseline absent at {a.base_ref}: first introduction)"', '                growth = f"checked against {a.base_ref}"')]),
    ("R7-S12 --no-base-ref does not say what it skipped",
     [('        print("BASE: no --base-ref: growth and pre-existence NOT checked")', '        pass')]),
    # review r7 N5: own mutants over the grammar alternatives and the grammar self-test
    ("R7-S13 grammar alternatives not scanned",
     [(r'''    kinds = KINDS + [(k, rx) for n, k, rx in GRAMMAR_ALTS if n not in _GDISABLED]''', r'''    kinds = KINDS''')]),
    ("R7-S14 grammar positive not proven load-bearing",
     [(r'''        if off:
            print(f"NEEDLE FAIL grammar[''', r'''        if False:
            print(f"NEEDLE FAIL grammar[''')]),
    ("R7-S15 grammar near miss not checked",
     [(r'''            if m:
                print(f"NEEDLE FAIL grammar[{alt}]: near miss''', r'''            if False:
                print(f"NEEDLE FAIL grammar[{alt}]: near miss''')]),
    ("R7-S16 grammar needle coverage not checked",
     [(r'''        if dirs != {"hit", "none"}:''', r'''        if False:''')]),
    ("R7-S17 grammar needle naming an unknown alternative accepted",
     [(r'''    for a in sorted({a for a, *_r in GRAMMAR_NEEDLES} - set(galts)):''', r'''    for a in []:''')]),
    ("R7-S18 grammar positive the alternative misses not reported",
     [(r'''        if not m:
            print(f"NEEDLE FAIL grammar[{alt}]: {text!r} not matched''', r'''        if False:
            print(f"NEEDLE FAIL grammar[{alt}]: {text!r} not matched''')]),
    ("R7-S19 grammar positive accepted at any column",
     [(r'''        got = [h for h in scan_lines(path, [text]) if h["kind"] == kind and h["col"] == col]
        if not got''', r'''        got = [h for h in scan_lines(path, [text]) if h["kind"] == kind]
        if not got''')]),
    ("R7-S20 a zero matched as a limit",
     [(r'''_NZ = r"(?:[1-9]\d*(?:\.\d+)?|0\.\d*[1-9]\d*)"''', r'''_NZ = r"\d+(?:\.\d+)?"''')]),
    ("R7-S21 timeout duration without a fraction or unit",
     [(r'''r"\d+(?:\.\d+)?[smhd]?(?!\w|\.\d)|TIMEOUT''', r'''r"\d+(?!\w|\.\d)|TIMEOUT''')]),
    ("R7-S22 long timeout options not matched",
     [(r'''|--?[A-Za-z][\w-]*(?:=\S+|\s+[A-Z]{3,}\b)?)\s+)*"''', r''')\s+)*"''')]),
    ("R7-S23 timeout -k N not matched",
     [(r'''r"(?:--kill-after[= ]|-k\s*)\d+''', r'''r"(?:--kill-after[= ])\d+''')]),
    ("R7-S24 an exit-code test read as a loop bound",
     [(r'''\s+-(?:lt|le|gt|ge)\s+''', r'''\s+-(?:lt|le|gt|ge|eq)\s+''')]),
    ("R7-S25 a 1 << 30 unit read as a memory limit",
     [(r'''(?:[2-9]|\d{2,})\s*<<\s*(?:20|30|40)''', r'''\d+\s*<<\s*(?:20|30|40)''')]),
    ("R7-S26 a quoted duration key without a number",
     [(r'''r"(?:\s*:|\]\s*=)\s*" + _NZ, re.I)),''', r'''r"(?:\s*:|\]\s*=)\s*", re.I)),''')]),
    ("R7-S27 a THREADS variable without a number",
     [(r'''THREADS(?:[\"']\]?)?\s*[:=]\s*[\"']?\d+")),''', r'''THREADS(?:[\"']\]?)?\s*[:=]\s*[\"']?")),''')]),
]
GATE = [
    ("r6 G-1 a scanner exit 64 passed through as a usage error",
     [('  1:FAIL) exit 1 ;;\n', '  1:FAIL) exit 1 ;;\n  64:*)   exit 64 ;;\n')]),
    ("r6 G-6 exit 0 believed without a PASS line", [('  0:PASS) exit 0 ;;', '  0:*) exit 0 ;;')]),
    ("exit 1 believed without a FAIL line", [('  1:FAIL) exit 1 ;;', '  1:*) exit 1 ;;')]),
    ("r6 G-6 the last of several VERDICT lines wins",
     [("s/^VERDICT: \\([A-Z]*\\).*/\\1/p')\"", "s/^VERDICT: \\([A-Z]*\\).*/\\1/p' | tail -n 1)\"")]),
    ("r6 G-3 the caller's GIT_* variables kept",
     [('case "$_ge_v" in GIT_*) unset "$_ge_v" ;; esac', ':')]),
    ("r6 G-3 a fixed GIT_* list (the r5 shape)",
     [('while IFS= read -r _ge_v; do case "$_ge_v" in GIT_*) unset "$_ge_v" ;; esac; done < <(compgen -e); unset _ge_v',
       'for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES '
       'GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH '
       'GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v')]),
    ("r6 G-2 default mode skips the growth check",
     [('if [ "$no_base" -eq 0 ] && [ -z "$base_ref" ]; then   # fail closed', 'if false; then   # fail closed')]),
    ("r6 no merge-base continues without the growth check (the r5 shape)",
     [('|| blind "no common ancestor of HEAD with', '|| echo "no common ancestor of HEAD with')]),
    ("r6 F5 an option value not required", [('needval() { [ $# -ge 2 ] && [ -n "$2" ] ||', 'needval() { true ||')]),
    ("r6 F5 an empty option value accepted", [('needval() { [ $# -ge 2 ] && [ -n "$2" ] ||', 'needval() { [ $# -ge 2 ] ||')]),
    ("--no-base-ref ignored", [('--no-base-ref) no_base=1; shift ;;', '--no-base-ref) shift ;;')]),
    ("--baseline value ignored", [('--baseline) needval "$@"; baseline="$2"; shift 2 ;;', '--baseline) needval "$@"; shift 2 ;;')]),
    ("--root value ignored", [('root="$(cd "$2" && pwd)" || blind', 'true "$(cd "$2" && pwd)" || blind')]),
    ("BLIND reported with exit 0", [('echo "VERDICT: BLIND ($GATE: $1)"; exit 2; }', 'echo "VERDICT: BLIND ($GATE: $1)"; exit 0; }')]),
    # review r7: the reviewer's gate mutants verbatim
    ("RG-6 --base-ref never passed to the scanner", [('[ -n "$base_ref" ] && args+=(--base-ref "$base_ref")', ':')]),
    ("RG-7 default base is HEAD itself", [('merge-base --octopus HEAD ${trunks[@]+"${trunks[@]}"} ${pre[@]+"${pre[@]}"} 2>/dev/null', 'merge-base HEAD HEAD 2>/dev/null')]),
    # review r8 F3 / r3 B: the default-base selection
    ("R8-G1 only the first remote trunk ref is used", [('merge-base --octopus HEAD ${trunks[@]+"${trunks[@]}"} ${pre[@]+"${pre[@]}"} 2>/dev/null', 'merge-base --octopus HEAD ${trunks[0]+"${trunks[0]}"} ${pre[@]+"${pre[@]}"} 2>/dev/null')]),
    ("R9-B1 an empty comparison passes", [('if [ "$base_is_head" -eq 1 ] && [ "$rc" -eq 0 ]; then', 'if false; then')]),
    ("R9-B2 the pre-update commits are ignored", [('&& pre+=("$_c")', '&& :')]),
    ("R9-B3 ORIG_HEAD ignored", [('for _b in "$pre_update_ref" ORIG_HEAD; do', 'for _b in "$pre_update_ref"; do')]),
    ("R9-B4 the --pre-update-ref flag ignored", [('for _b in "$pre_update_ref" ORIG_HEAD; do', 'for _b in ORIG_HEAD; do')]),
    ("R2-F1 the ambient update-range env read back", [('for _b in "$pre_update_ref" ORIG_HEAD; do', 'for _b in "${pre_update_ref:-${CONSTITUTION_UPDATE_OLD_REF:-}}" ORIG_HEAD; do')]),
    ("R9-B5 a non-ancestor pre-update commit is used", [('git -C "$root" merge-base --is-ancestor "$_c" "$_head" 2>/dev/null && pre+=', 'true && pre+=')]),
    ("R8-G3 BASE-IS-HEAD never detected", [('[ -n "$_bc" ] && [ "$_bc" = "$_hc" ] && base_is_head=1', ':')]),
    ("R8-G5 remote trunk refs ignored", [('"refs/remotes/$_r/$_b^{commit}" >/dev/null', '"refs/remotes/$_r/zz$_b^{commit}" >/dev/null')]),
    ("R8-G6 a remote master is not a trunk", [('for _b in main master; do\n      git -C "$root" rev-parse -q --verify "refs/remotes', 'for _b in main; do\n      git -C "$root" rev-parse -q --verify "refs/remotes')]),
    ("R8-G7 the BASE-SELECTION line is dropped", [('[ -z "$base_note" ] || printf', ': || printf')]),
]
INJECT = {  # META: key -> (anchor, text inserted after it, reason the self-test must print); one wrong needle per table
    'fallback-wrong': ('FALLBACK_NEEDLES = [  # host-limit: test-fixture fallback needle texts\n',   # review r9 C
        '    ("py-or", "n.py", ["cap = derive() or 4096"], 1, "none"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL fallback[py-or]: near miss ['cap = derive() or 4096'] matched"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'redundant-needle': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("nproc-cmd", "n.sh", "JOBS=$(( 2 * $(nproc) + $(getconf _NPROCESSORS_ONLN) ))", "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        'stays derived with the alternative off'),
    'unneedled-alternative': ('DERIVED_ALTS = [   # (name, regex) -- host-limit: constant classifier regex text, not a limit\n',
        '    ("zz-unneedled", re.compile(r"zz_never_called\\s*\\(")),\n',
        'derivation alternative zz-unneedled has needles []'),
    'unknown-alternative': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("zz-unknown", "n.sh", "JOBS=$(( 8 / 2 ))", "parallelism", "literal"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        'needle names unknown alternative zz-unknown'),
    'derived-wrong': ('DERIVED_NEEDLES = [  # (alternative, path, line, kind, expected) -- host-limit: test-fixture needle table below\n',
        '    ("nproc-cmd", "n.sh", "JOBS=$(( 6 / 3 ))", "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL derived[nproc-cmd]: 'JOBS=$(( 6 / 3 ))' -> literal (want derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'positive-wrong': ('NEEDLE_POS = [  # (text, expected kind, expected class) -- host-limit: test-fixture control needle texts below\n',
        "    ('make -j 8 all', \"parallelism\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL positive: 'make -j 8 all' -> parallelism/literal (want parallelism/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'python-wrong': ('NEEDLE_PY = [  # Python lines keep the lexical statement split (STMT_SEP) and the bare-name variable use\n',
        "    ('time.sleep(30)', \"sleep\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL python: 'time.sleep(30)' -> sleep/literal (want sleep/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'multi-wrong': ('NEEDLE_MULTI = [  # (line, kind, class): SOME hit of the line must have this kind and class (review r4 F-B: every match is reported)\n',
        "    ('make -j 8 all', \"parallelism\", \"derived\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL multi: 'make -j 8 all'"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'lines-wrong': ('NEEDLE_LINES = [  # (lines, line number, kind, class): quote state carries across lines in shell files (review r4 F-B)\n',
        '    (["make -j 8 all"], 1, "parallelism", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL lines: ['make -j 8 all']:1 -> parallelism/literal (want parallelism/derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'negative-wrong': ('NEEDLE_NEG = [',
        "'make -j 8 all', ",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL negative: 'make -j 8 all' matched parallelism"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'comment-wrong': ('NEEDLE_COMMENT = [',
        "('# timeout 30 in prose', \"code\"), ",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL comment: '# timeout 30 in prose' -> comment (want code)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'file-wrong': ('NEEDLE_FILES = [  # (path, lines, line number, kind, field, expected): reset rules, heredocs and languages (review r6)\n',
        '    ("n.sh", ["timeout 9999 make"], 1, "timeout", "class", "derived"),\n',  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL file: n.sh ['timeout 9999 make']:1 timeout -> literal (want class=derived)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    # review r7 N5: one wrong needle per grammar self-test check
    'grammar-redundant': ('GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below\n',
        "    (\"sleep-fraction-suffix\", \"n.sh\", 'sleep 0.5s', \"hit\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL grammar[sleep-fraction-suffix]: 'sleep 0.5s' still reported with the alternative off (not load-bearing)"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'grammar-unmatched': ('GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below\n',
        '    ("make-j-quoted", "n.sh", \'make -j"$N" all\', "hit"),\n',
        'NEEDLE FAIL grammar[make-j-quoted]: \'make -j"$N" all\' not matched by the alternative'),
    'grammar-near-miss': ('GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below\n',
        "    (\"pow-bytes\", \"n.py\", 'CAP = 8 << 30', \"none\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL grammar[pow-bytes]: near miss 'CAP = 8 << 30' matched '8 << 30'"),  # host-limit: test-fixture META needle text injected into a scanner copy
    'grammar-unknown': ('GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below\n',
        "    (\"zz-unknown\", \"n.sh\", 'sleep 2s', \"hit\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        'NEEDLE FAIL coverage: grammar needle names unknown alternative zz-unknown'),
    'grammar-unneedled': ('GRAMMAR_ALTS = [   # (name, kind, regex) -- host-limit: constant classifier regex text, not a limit\n',
        '    ("zz-unneedled", "timeout", re.compile(r"zz_never_called\\s*\\(")),\n',
        'NEEDLE FAIL coverage: grammar alternative zz-unneedled has needles []'),
    'grammar-column': ('GRAMMAR_NEEDLES = [  # (alternative, path, text, want) -- host-limit: test-fixture needle table below\n',
        "    (\"seconds-var\", \"n.sh\", 'POLL_GRACE_S = 30; timeout 9 x', \"hit\"),\n",  # host-limit: test-fixture META needle text injected into a scanner copy
        "NEEDLE FAIL grammar[seconds-var]: 'POLL_GRACE_S = 30; timeout 9 x' -> no timeout hit at column 15 (want literal)"),  # host-limit: test-fixture META needle text injected into a scanner copy
}


def edit(path, edits):
    text = open(path).read()
    for old, new in edits:
        if (old, new) == ("RS4_OLD", "RS4_NEW"):
            old, new = RS4_OLD, RS4_NEW
        if text.count(old) != 1:
            sys.exit(3)
        text = text.replace(old, new)
    open(path, "w").write(text)


cmd = sys.argv[1]
if cmd == "count":
    print(len({"scan": SCAN, "gate": GATE}[sys.argv[2]]))
elif cmd == "name":
    print({"scan": SCAN, "gate": GATE}[sys.argv[2]][int(sys.argv[3])][0])
elif cmd == "apply":
    edit(sys.argv[4], {"scan": SCAN, "gate": GATE}[sys.argv[2]][int(sys.argv[3])][1])
elif cmd == "inject":
    a, ins, _reason = INJECT[sys.argv[2]]
    edit(sys.argv[3], [(a, a + ins)])
elif cmd == "inject-keys":
    print(" ".join(INJECT))
elif cmd == "reason":
    print(INJECT[sys.argv[2]][2])
PY
meta_cases() { # meta_cases <gate-dir> -> per injected copy of that dir's scanner: the gate exit, then `+` when the
  # output carries that copy's OWN self-test reason (a BLIND for any other reason proves nothing about the table)
  local o="" k m r
  for k in $(python3 "$sb/muts.py" inject-keys); do
    m="$1.meta.$k"; mkdir -p "$m/scripts/gates" "$m/scripts/host_limits"
    cp "$1/scripts/gates/cm_host_limits_derived.sh" "$m/scripts/gates/"; cp "$1/scripts/host_limits/scan_host_literals.py" "$m/scripts/host_limits/"
    if python3 "$sb/muts.py" inject "$k" "$m/scripts/host_limits/scan_host_literals.py"; then
      bash "$m/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" > "$m.out" 2>&1; r=$?
      python3 "$sb/muts.py" reason "$k" > "$m.reason"
      # `+` also needs the scanner's own BLIND line and its own exit 2 (review r7 sweep: with that line suppressed the
      # gate still answered BLIND, for "verdict 'none'")
      if [ -s "$m.reason" ] && grep -qF -f "$m.reason" "$m.out" && grep -qx 'VERDICT: BLIND (control needles failed)' "$m.out" \
         && [ "$(tail -n 1 "$m.out")" = "VERDICT: BLIND (CM-HOST-LIMITS-DERIVED: scanner exit 2, verdict 'BLIND')" ]; then
        o="$o $r+"
      else o="$o $r"; fi
    else o="$o noinject"; fi
  done
  printf '%s' "${o# }"
}
meta_want="$(python3 "$sb/muts.py" inject-keys | sed 's/[^ ][^ ]*/2+/g')"
stub_cases() { # stub_cases <gate-dir> -> the gate's exit for each stub scanner, then the env probe's GIT_* names
  local d="$1" o="" st sc="$1/scripts/host_limits/scan_host_literals.py"
  cp "$sc" "$d/scan.keep"
  for st in 'sys.exit(1)' 'sys.exit(0)' 'sys.exit(64)' 'print("VERDICT: PASS"); sys.exit(64)' 'print("VERDICT: FAIL"); sys.exit(0)' \
            'print("VERDICT: PASS"); sys.exit(1)' 'print("VERDICT: FAIL"); print("VERDICT: PASS"); sys.exit(0)' \
            'print("VERDICT: PASS"); print("VERDICT: PASS"); sys.exit(0)' 'print("VERDICT: BLIND"); sys.exit(2)' \
            'print("VERDICT: PASS"); sys.exit(0)' 'print("VERDICT: FAIL"); sys.exit(1)'; do
    printf 'import sys\n%s\n' "$st" > "$sc"
    bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"
  done
  printf '%s\n' 'import os' 'names = sorted(k for k in os.environ if k.startswith("GIT_"))' \
    'open(os.environ["HL_PROBE"], "w").write(" ".join(names) or "none")' 'print("VERDICT: PASS")' > "$sc"
  rm -f "$d/probe"
  HL_PROBE="$d/probe" GIT_CONFIG_PARAMETERS="'core.bare'='true'" GIT_CONFIG_COUNT=0 GIT_LITERAL_PATHSPECS=1 GIT_DIR="$sb/f38/.git" \
    bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1
  o="$o $?:$(cat "$d/probe" 2>/dev/null || echo missing)"
  cp "$d/scan.keep" "$sc"
  printf '%s' "${o# }"
}
stub_want="2 2 2 2 2 2 2 2 2 0 1 0:none"
mg="$(meta_cases "$sb/gold")"
if [ "$mg" = "$meta_want" ]; then echo "META  each self-test table refuses its own wrong needle, naming it: $mg"
else echo "META FAILED: $mg (want $meta_want)"; fail=1; fi
sg="$(stub_cases "$sb/gold")"
if [ "$sg" = "$stub_want" ]; then echo "STUBS cases=$sg"; else echo "STUBS FAILED: cases=$sg"; echo "             want=$stub_want"; fail=1; fi
muts=(
  "gate ignores new literals|s#        if n > base.get(k, 0):#        if False:#"
  "comments counted as code|s#        is_comment = pure_comment or#        is_comment = False and#"
  "annotation reason not required|s#return a if len(reason.split()) >= 2 else None#return a#"
  "override detection dropped|s#            elif literal_in_override(code, m):#            elif False:#"
  "empty corpus reads as clean|s#    if not files:#    if False:#"
  "trailing annotation masks next line|s#        prev_comment = comment if pure_comment else \"\"#        prev_comment = comment#"
  "F6 derived token read from the whole line|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif derived_in(line):#"
  "r2 F-C derived token read from the whole code part|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif derived_in(nostr):#"
  "r2 F-C derived variable not tracked|s#                derived_vars.update(_assigned_here(nostr, x0, x1, frames, g))#                pass#"
  "r2 F-C shell statements not split|s#^SHELL_SEPS = (.*#SHELL_SEPS = ()#"
  "r2 F-C Python statements not split|s#^STMT_SEP = re.compile(.*#STMT_SEP = re.compile(r\"(?!x)x\")#"
  "r3 SM1 a single pipe is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"\\&\")#"
  "r3 SM2 derived variable matched as a substring|s#^def uses_var(seg: str, v: str, base: int, ariths, frames=None) -> bool:#&\\n    return v in seg#"
  "r3 R3-C background & is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"|\")#"
  "r3 R3-C plain double-quoted text kept|s#^                out.append(\" \"); i += 1\$#                out.append(ch); i += 1#"
  "r3 R3-C separators split inside \${ } (a non-statement frame)|s#        if not stack or top in STMT_FRAMES:.*#        if True:#"
  "r3 R3-C redirection & splits a statement|s#            redirect = sep in .*#            redirect = False#"
  "r3 R3-C bare name outside arithmetic is a use|s#            if a0 <= p < a1 and not any(#            if True or not any(#"
  "r4 RV-S1 single-quoted text kept as code|s#^                out.append(\" \")\$#                out.append(ch)#"
  "r4 RV-S2 a derived variable from a LATER statement counts|s#            if x1 <= lim and derived_in(#            if derived_in(#"
  "r4 F-B a ( ) / \$( ) body is not its own statement list|s#        if not stack or top in STMT_FRAMES:.*#        if not stack:#"
  "r4 RV-S7 a subshell assignment escapes|s#        if k != f and k > 0 and b0 <= h0 and h1 <= b1:#        if False:#"
  "r4 F-B one hit per line|s#                dk = (\"n\", .*#                dk = (\"line\",)#"
  "r4 F-B one match per kind|s#            for m in rx.finditer(line):#            for m in list(rx.finditer(line))[:1]:#"
  "r4 F-B quote state not carried|s#            carry = carry_out if carries else None#            carry = None#"
  "r4 F-B heredoc body carries quotes|s#        body = bool(heredocs)#        body = False#"
  "r4 F-B match start in an enclosing list ignored|s#    return f_start != f_pos and _derived_at.*#    return False#"
  "F6 override anywhere on the line|s#    return any(sp.start() <= pos < sp.end() for sp in OVERRIDE_SPAN.finditer(code))#    return bool(OVERRIDE_SPAN.search(code))#"
  "F6 annotation read from the whole line|s#            ann = annotation(comment) or annotation(prev_comment)#            ann = annotation(line) or annotation(prev_comment)#"
  "F9 leading star is a comment|s#        pure_comment = not code.strip()#        pure_comment = not code.strip() or s.startswith(\"*\")#"
  "F7 baseline as a set|s#        if n > base.get(k, 0):#        if k not in base:#"
  "F7 stale rows ignored|s#        if cur.get(k, 0) < n:#        if False:#"
  "F7 base-ref growth ignored|s#                if n > old.get(k, 0):#                if False:#"
  "RM7 baseline matched by path only|s#^    return f\"{h\['path'\]}.*#    return h['path']#"
  "F8 control needle not required|s#    if not any(CONTROL in h\[\"text\"\] for h in hits):#    if False:#"
  "F8 unreadable file skipped|s#    if unreadable:#    if False:#"
  "F10 baseline decode error is a crash|s#    except (OSError, UnicodeDecodeError, ValueError) as e:#    except OSError as e:#"
)
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"; d="$sb/m$RANDOM$RANDOM"
  mkgate "$d"; sed -i "$expr" "$d/scripts/host_limits/scan_host_literals.py"
  if cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(meta_cases "$d")"
  if [ "$g" = "$want | $meta_want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name"; fi
done
n="$(python3 "$sb/muts.py" count scan)"
for ((i = 0; i < n; i++)); do
  name="$(python3 "$sb/muts.py" name scan "$i")"; d="$sb/s$i"
  mkgate "$d"
  if ! python3 "$sb/muts.py" apply scan "$i" "$d/scripts/host_limits/scan_host_literals.py" \
     || cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(meta_cases "$d")"
  if [ "$g" = "$want | $meta_want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name"; fi
done
n="$(python3 "$sb/muts.py" count gate)"
for ((i = 0; i < n; i++)); do
  name="$(python3 "$sb/muts.py" name gate "$i")"; d="$sb/g$i"
  mkgate "$d"
  if ! python3 "$sb/muts.py" apply gate "$i" "$d/scripts/gates/cm_host_limits_derived.sh" \
     || cmp -s "$src/scripts/gates/cm_host_limits_derived.sh" "$d/scripts/gates/cm_host_limits_derived.sh"; then echo "BROKEN   gate: $name"; fail=1; continue; fi
  g="$(run_cases "$d") | $(stub_cases "$d")"
  if [ "$g" = "$want | $stub_want" ]; then echo "SURVIVED gate: $name ($g)"; fail=1; else echo "KILLED   gate: $name"; fi
done
[ "$fail" -eq 0 ] && echo "CM-HOST-LIMITS-DERIVED mutation test: PASS" || echo "CM-HOST-LIMITS-DERIVED mutation test: FAIL"
exit "$fail"
