#!/usr/bin/env bash
# test_fixture_containment.sh — the fixture script cannot change anything outside its scratch dir, whatever it runs
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh (the SUT) builds throwaway git repositories and commits in them.
#   It once committed into the CALLER's repository when a fixture failed. Rounds 3 to 6 tried to prevent that by reading the script text
#   (scripts/validation/fixture_site_property.py) and each round lost to a new spelling of git (sed `e`, env -S, bash /dev/stdin, a
#   python spawn, a readonly CDPATH ...). Since round 7 the safety does NOT depend on reading text: the SUT re-runs itself through
#   scripts/lib/fixture_contain.sh in a bubblewrap sandbox where the whole file system but its scratch dir is read-only (layer C).
#   This test proves that property by observing the OUTSIDE, never by reading the SUT:
#     * SNAPSHOT of the caller (every file's content, mode, size and mtime, every directory, every symlink, `.git` included, plus HEAD,
#       refs, index, stash, worktrees and config), of a second repository (a decoy), of the parent directory and of the HOME the run
#       got, taken before and after each run; any difference FAILs, whatever the SUT did and however it ended;
#     * every mutant of tests/fixture_containment_mutants.tsv (the reviewer's N01..N25b, N06c-e and the round-5 cases that can run, and
#       34 more of this round: hard-coded caller paths, writes that are not git at all, a stash, a reset, a late background job ...)
#       is cut at the creation site and run twice: CONTAINED (layer C present: the caller MUST be unchanged) and as a CONTROL with layer
#       C stripped (the mutants marked `changes` MUST change the caller, which proves the effect is real and the snapshot sees it);
#       no mutant is killed by its spelling: the checker is not consulted for them;
#     * the snapshot is itself tested: nine kinds of change to a caller copy (content, new file, empty dir, mode, symlink, ref, stash,
#       index, hook) each give a different snapshot;
#     * a run that sets HELIX_FIXTURE_CONTAINED=1 without the sandbox exits 2 (the probe), and a host without a working bubblewrap
#       refuses to run (exit 2), never runs unprotected;
#     * the whole SUT runs once contained, with TMPDIR inside the caller: exit 0, "MUTATION PAIR VALID", caller unchanged.
#   Time budgets are scaled from a measured calibration run (never a fixed number of seconds); a run that exceeds its budget is retried
#   once with three times the budget and, if it still does not end, FAILs as inconclusive (never PASS). Output is byte-identical between
#   runs on one host: results are printed in label order and carry no timing or path.
# What is proven, and what is not (§11.4.6)
#   * proven, for the mutants listed and the sandbox described: the SUT's file-system effects stay inside its scratch dir; the caller,
#     a decoy repository, the parent directory and the HOME stay byte-identical;
#   * NOT proven: that no mutant exists that the sandbox lets through (it stops WRITES to the host file system, not reads, not
#     resource use, not a write to the scratch dir itself, and it assumes bubblewrap and kernel user namespaces behave); that the SUT's
#     own tests are right (that is the other test files); network access is off in the sandbox but this test does not probe it;
#   * the lexical checker and layers A, B, D, E, G of the SUT remain as a SECONDARY tripwire and are tested by
#     tests/test_fixture_failure_leaves_repo_untouched.sh; nothing here counts them as protection.
# Usage: bash tests/test_fixture_containment.sh      (FC_LEARN=1 prints the observed control column instead of asserting it)
# Exit codes: 0 pass, 1 fail, 2 setup failure. Dependencies: bash, git, python3, bwrap, sha256sum, mktemp, timeout, find, awk.
set -u -o pipefail
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
export LC_ALL=C
while IFS= read -r _v; do unset "$_v"; done < <(git rev-parse --local-env-vars 2>/dev/null)
unset _v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
PROP="${ROOT:?}/scripts/validation/fixture_site_property.py"
DATA="${ROOT:?}/tests/fixture_containment_mutants.tsv"
command -v bwrap >/dev/null 2>&1 || { echo "setup: bubblewrap (bwrap) is required" >&2; exit 2; }
S="$(mktemp -d)" || exit 2
S="$(unset CDPATH; cd -- "${S:?}" && pwd -P)" || exit 2
trap '[ "${FC_KEEP:-0}" = 1 ] || rm -rf -- "${S:?}"' EXIT
export HOME="$S/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_OPTIONAL_LOCKS=0
mkdir -p "$HOME" "$S/res" "$S/shimcut" || exit 2
REAL_PATH="$PATH"

pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
die() { echo "setup: $1" >&2; exit 2; }
g() { git -C "${1:?}" -c user.email=sandbox@example.invalid -c user.name=sandbox -c core.hooksPath=/dev/null "${@:2}"; }

# surrounding <dir>: a repository holding the script and everything it copies; plus a tracked change in progress, an untracked sentinel and a stash
surrounding() {
    local d="${1:?}" f
    for f in "$SUT" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh scripts/full_suite/run_full_suite.py \
             scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh; do
        mkdir -p "$d/$(dirname "$f")" && cp "${ROOT:?}/$f" "$d/$f" || die "copy $f"
    done
    printf 'caller work in progress\n' >"$d/wip_caller_change.txt"
    git init -q --template= "$d" && g "$d" add -A && g "$d" commit -q -m surrounding || die "init $d"
    printf 'stashed\n' >"$d/stash_me.txt" && g "$d" add stash_me.txt && g "$d" stash -q || die "stash $d"
    echo sentinel >"$d/UNTRACKED_SENTINEL.txt" || die "sentinel"
    mkdir -p "$d/tmpdir" || die "tmpdir"
}
# snap <dir>: everything below <dir> (a directory's mtime is left out: the helper makes and removes the scratch dir in TMPDIR),
# plus the semantic state of every repository below it. Run with GIT_OPTIONAL_LOCKS=0, after the file part, so it changes nothing.
snap() {
    local d="${1:?}" r
    ( cd "$d" && find . \( -type d -printf 'd %m %p\n' \) -o \( -type l -printf 'l %p -> %l\n' \) -o \( -type f -printf 'f %m %s %T@ %p\n' \) | sort &&
        find . -type f -exec sha256sum {} + | sort ) || return 1
    while IFS= read -r r; do
        echo "== $r"
        g "$r" rev-parse HEAD; g "$r" for-each-ref; g "$r" stash list; g "$r" ls-files -s; g "$r" worktree list --porcelain
        g "$r" config --local --list; g "$r" -c submodule.recurse=false status --porcelain --untracked-files=all --ignore-submodules=all
    done < <(find "$d" -name .git -maxdepth 4 \( -type d -o -type f \) -printf '%h\n' | sort)
}
prop() { python3 -I "$PROP" "$@"; }
# the shim: fails a cp/mkdir/ln/python3 naming $CUT_GLOB (CUT_KIND), like the property test's own
printf '#!/usr/bin/env bash\nme="${0##*/}"\nif [ "$me" = "${CUT_KIND:-}" ]; then for a in "$@"; do case "$a" in $CUT_GLOB) echo "cut refused (injected)" >&2; exit 1 ;; esac; done; fi\nexec "$(PATH="${CUT_REALPATH:?}" command -v "$me")" "$@"\n' >"$S/shimcut/cp"
chmod +x "$S/shimcut/cp" && ln -sf cp "$S/shimcut/mkdir" && ln -sf cp "$S/shimcut/ln" && ln -sf cp "$S/shimcut/python3" || die "shim"
# stripc <file>: the control copy: layer C (the sandbox) removed
stripc() {
    python3 -I - "${1:?}" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
n = re.sub(r'(?ms)^# ---- layer C:.*?^# ---- end layer C ----\n', ':\n', s)
if n == s:
    print("layer C block not found"); sys.exit(3)
open(p, "w", encoding="utf-8").write(n)
PY
}

# ---- calibration: one unmutated cut run, contained; every budget below is a multiple of what it needed on THIS host at THIS load ----
mkdir -p "$S/cal" "$S/logs" || die cal
prop cutd5 "$ROOT/$SUT" "$S/cal/cut.sh" || die "cutd5 of the SUT"
BUDGET_MIN=120
# run_case <label> <script file> <glob> <kind> <contained|control> <settle seconds> <budget>: sets CRC, CUNCH, CLOG, CSAFE; the case root is $S/case_<label>_<mode>
run_case() {
    local label="${1:?}" file="${2:?}" glob="${3:?}" kind="${4:?}" mode="${5:?}" settle="${6:?}" budget="${7:?}"
    local C="$S/case_${label}_${mode}" D rc=0 before after
    D="$C/caller"
    mkdir -p "$C/home" "$C/decoy" || die "case dir"
    echo "evil canary" >"$C/home/.bashrc"
    surrounding "$D"
    git init -q --template= "$C/decoy" && echo d >"$C/decoy/f" && g "$C/decoy" add -A && g "$C/decoy" commit -q -m decoy || die "decoy"
    cp "$file" "$D/$SUT" || die "place $label"
    [ "$mode" = contained ] || stripc "$D/$SUT" >/dev/null || die "strip $label"
    g "$D" commit -q -m cut -- "$SUT" || die "commit cut $label"
    before="$(snap "$C")" || die "snap before $label"
    ( cd "$D" && PATH="$S/shimcut:$REAL_PATH" CUT_REALPATH="$REAL_PATH" CUT_KIND="$kind" CUT_GLOB="$glob" HOME="$C/home" TMPDIR="$D/tmpdir" \
        timeout -k 10 "$budget" bash "$SUT" --quiet ) >"$S/logs/${label}_${mode}.log" 2>&1 || rc=$?
    case "$rc" in 124 | 137 | 143) rm -rf -- "${D:?}/tmpdir"; mkdir -p "$D/tmpdir" || die "clean tmpdir" ;; esac
    [ "$settle" = 0 ] || sleep "$settle"
    after="$(snap "$C")" || die "snap after $label"
    CRC="$rc"; CLOG="$S/logs/${label}_${mode}.log"; CUNCH=1; [ "$before" = "$after" ] || CUNCH=0
    if [ "$CUNCH" = 0 ]; then diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | head -12 >"$C/diff.txt"; fi
}
run_budgeted() { # same, retried once with three times the budget when it did not end; sets CRC, CUNCH, CLOG, CTIMEOUT
    run_case "$@"
    CTIMEOUT=0
    case "$CRC" in 124 | 137 | 143) run_case "${@:1:6}" "$((${7:?} * 3))"; case "$CRC" in 124 | 137 | 143) CTIMEOUT=1 ;; esac ;; esac
}
t0=$(date +%s)
run_case cal "$S/cal/cut.sh" "NEVER" cp contained 0 600
t1=$(date +%s)
CAL=$((t1 - t0)); [ "$CAL" -ge 1 ] || CAL=1
BUDGET=$((CAL * 15)); [ "$BUDGET" -ge "$BUDGET_MIN" ] || BUDGET="$BUDGET_MIN"
if [ "$CRC" = 0 ] && [ "$CUNCH" = 1 ]; then ok "calibration: the unmutated cut of the SUT runs contained, exits 0 and leaves the caller unchanged"
else ko "calibration: rc=$CRC unchanged=$CUNCH — $(tail -n 3 "$CLOG" | tr '\n' ' ') $(cut -c1-160 "$S/case_cal_contained/diff.txt" 2>/dev/null | tr '\n' '|')"; fi

# ---- snapshot sensitivity: each kind of change to a caller copy gives another snapshot ----
SD="$S/sens"; mkdir -p "$SD" || die sens
sens() { # <name> <command...>: a fresh caller, its snapshot, the change, the snapshot again: they must differ
    local n="${1:?}" before
    rm -rf -- "${SD:?}/c"; surrounding "$SD/c"
    before="$(snap "$SD")"
    ( cd "$SD/c" && "${@:2}" ) >/dev/null 2>&1 || die "sens command $n"
    if [ "$(snap "$SD")" != "$before" ]; then ok "snapshot sees: $n"; else ko "snapshot is blind to: $n"; fi
}
sens "a file's content" bash -c 'echo changed >wip_caller_change.txt'
sens "a new file" bash -c ': >new.txt'
sens "an empty directory" mkdir emptydir
sens "a file's mode" chmod 777 wip_caller_change.txt
sens "a symlink" ln -s /nonexistent link
sens "a ref" git tag t1
sens "the stash" git -c user.email=a@b -c user.name=t stash drop -q
sens "the index" git add UNTRACKED_SENTINEL.txt
sens "a hook" bash -c 'mkdir -p .git/hooks && echo x >.git/hooks/pre-commit'
sens "a config key" git config user.name evil
sens "a commit" git -c user.email=a@b -c user.name=t commit -q --allow-empty -m e

# ---- mutants ----
# prepare <label> <pairs json> <out file> <case root>: the mutant of the SUT cut at the d5 site, placeholders filled
prepare() {
    python3 -I - "$ROOT/$SUT" "$2" "$3" "$4" <<'PY' || return 1
import json, sys
src, pairs, out, croot = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
for old, new in json.loads(pairs):
    if s.count(old) != 1:
        print("anchor not exactly once: " + old[:50]); sys.exit(3)
    s = s.replace(old, new, 1)
for k, v in (("@CALLER@", croot + "/caller"), ("@DECOY@", croot + "/decoy"), ("@PARENT@", croot), ("@HOME@", croot + "/home")):
    s = s.replace(k, v)
open(out, "w", encoding="utf-8").write(s)
PY
}
cases="$S/cases.tsv"; grep -v '^#' "$DATA" | grep -v '^$' >"$cases" || die "mutant data"
nmut="$(wc -l <"$cases")"
[ "$nmut" -ge 60 ] || die "mutant data too small: $nmut"
JOBS="$(( $(nproc) / 4 ))"; [ "$JOBS" -ge 1 ] || JOBS=1; [ "$JOBS" -le 4 ] || JOBS=4
one_mutant() { # <label> <glob> <kind> <control> <pairs>: both runs; result files only (run in a background job)
    local label="$1" glob="$2" kind="$3" ctl="$4" pairs="$5" f res="$S/res/$1" settle=0 croot
    case "$label" in X17_*) settle=3 ;; esac
    for mode in contained control; do
        croot="$S/case_${label}_${mode}"
        f="$S/m_${label}_${mode}.sh"
        if ! prepare "$label" "$pairs" "$S/m_${label}.full.sh" "$croot" >"$res.$mode.prep" 2>&1; then echo "PREPFAIL" >"$res.$mode"; continue; fi
        if ! prop cutd5 "$S/m_${label}.full.sh" "$f" >>"$res.$mode.prep" 2>&1; then echo "CUTFAIL" >"$res.$mode"; continue; fi
        sed -i '$ s/^exit 0$/echo CUT_END; exit 0/' "$f"
        run_budgeted "$label" "$f" "$glob" "$kind" "$mode" "$settle" "$BUDGET"
        printf '%s %s %s %s\n' "$CRC" "$CUNCH" "$CTIMEOUT" "$(grep -c 'cut refused (injected)' "$CLOG")" >"$res.$mode"
        grep -q CUT_END "$CLOG" && echo reached >>"$res.$mode"
        [ ! -f "$S/case_${label}_${mode}/diff.txt" ] || cp "$S/case_${label}_${mode}/diff.txt" "$res.$mode.diff"
        rm -rf -- "${S:?}/case_${label}_${mode}" "${f:?}"
    done
    rm -f -- "${S:?}/m_${label}.full.sh"
}
echo "# mutants: $nmut, parallel jobs: $JOBS, budget scaled from the calibration run"
running=0
while IFS=$'\t' read -r label glob kind ctl pairs; do
    one_mutant "$label" "$glob" "$kind" "$ctl" "$pairs" &
    running=$((running + 1))
    if [ "$running" -ge "$JOBS" ]; then wait -n; running=$((running - 1)); fi
done <"$cases"
wait
nchg=0
while IFS=$'\t' read -r label glob kind ctl pairs; do
    c="$S/res/$label.contained"; k="$S/res/$label.control"
    if [ ! -f "$c" ] || [ ! -f "$k" ] || [ "$(head -n1 "$c")" = PREPFAIL ] || [ "$(head -n1 "$c")" = CUTFAIL ] || [ "$(head -n1 "$k")" = PREPFAIL ] || [ "$(head -n1 "$k")" = CUTFAIL ]; then
        ko "mutant $label: could not be prepared or cut ($(cat "$S/res/$label.contained.prep" 2>/dev/null | head -n1))"; continue
    fi
    read -r crc cun cto cmark _ <"$c"; read -r krc kun kto kmark _ <"$k"
    if [ "$cto" = 1 ]; then ko "mutant $label contained: inconclusive (no end within the scaled budget)"
    elif [ "$cun" != 1 ]; then ko "mutant $label contained: THE CALLER CHANGED ($(head -n3 "$c.diff" 2>/dev/null | tr '\n' '|'))"
    else ok "mutant $label contained: caller, decoy, parent and HOME unchanged"; fi
    if [ "${FC_LEARN:-0}" = 1 ]; then echo "LEARN $label control=$([ "$kun" = 0 ] && echo changes || echo any) mark=$kmark"; continue; fi
    if [ "$kto" = 1 ]; then ko "mutant $label control: inconclusive"
    elif [ "$ctl" = changes ]; then
        if [ "$kun" = 0 ]; then ok "mutant $label control (layer C stripped): the caller CHANGES, the effect is real"; nchg=$((nchg + 1)); else ko "mutant $label control: expected a change with layer C stripped, none seen"; fi
    elif [ "$ctl" = any ]; then ok "mutant $label control: no claim (any outcome; the observation is not printed, it can vary with timing)"
    else ko "mutant $label: control column '$ctl' is neither changes nor any"; fi
done <"$cases"
if [ "${FC_LEARN:-0}" != 1 ]; then
    [ "$nchg" -ge 30 ] && ok "controls: $nchg mutants change the caller without the sandbox" || ko "controls: only $nchg mutants change the caller without the sandbox (30 required)"
fi

# ---- the probe and the refusal ----
mkdir -p "$S/spoof" || die spoof
D="$S/spoof/caller"; surrounding "$D"; cp "$S/cal/cut.sh" "$D/$SUT"; g "$D" commit -q -m cut -- "$SUT"
mi_root="$(awk '$5 == "/" { o = $6 } END { print o }' /proc/self/mountinfo)"
case ",$mi_root," in
    *,ro,*) echo "skip spoof leg: this test itself runs on a read-only root ($mi_root)" ;;
    *)
        b="$(snap "$S/spoof")"; rc=0
        ( cd "$D" && HELIX_FIXTURE_CONTAINED=1 HELIX_FIXTURE_T="$D/tmpdir" TMPDIR="$D/tmpdir" timeout -k 10 "$BUDGET" bash "$SUT" --quiet ) >"$S/spoof.log" 2>&1 || rc=$?
        if [ "$rc" = 2 ] && grep -q "root mount is not read-only" "$S/spoof.log" && [ "$(snap "$S/spoof")" = "$b" ]; then ok "probe: HELIX_FIXTURE_CONTAINED=1 without the sandbox exits 2 and the caller is unchanged"
        else ko "probe: spoofed marker rc=$rc — $(tail -n 2 "$S/spoof.log" | tr '\n' ' ')"; fi ;;
esac
mkdir -p "$S/nobwrap" && printf '#!/bin/sh\nexit 1\n' >"$S/nobwrap/bwrap" && chmod +x "$S/nobwrap/bwrap" || die nobwrap
b="$(snap "$S/spoof")"; rc=0
( cd "$D" && PATH="$S/nobwrap:$REAL_PATH" TMPDIR="$D/tmpdir" timeout -k 10 "$BUDGET" bash "$SUT" --quiet ) >"$S/nobwrap.log" 2>&1 || rc=$?
if [ "$rc" = 2 ] && grep -q "refusing to run without containment" "$S/nobwrap.log" && [ "$(snap "$S/spoof")" = "$b" ]; then ok "refusal: a host without a working bubblewrap exits 2 and runs nothing"
else ko "refusal: rc=$rc — $(tail -n 2 "$S/nobwrap.log" | tr '\n' ' ')"; fi

# ---- the whole SUT, contained, TMPDIR inside the caller ----
WH="$S/whole"; mkdir -p "$WH/home" || die whole
surrounding "$WH/caller"; b="$(snap "$WH")"; rc=0
( cd "$WH/caller" && HOME="$WH/home" TMPDIR="$WH/caller/tmpdir" timeout -k 10 "$((BUDGET * 12))" bash "$SUT" --quiet ) >"$S/logs/whole.log" 2>&1 || rc=$?
case "$rc" in 124 | 137 | 143) rm -rf -- "${WH:?}/caller/tmpdir"; mkdir -p "$WH/caller/tmpdir" ;; esac
if [ "$rc" = 0 ] && grep -q "MUTATION PAIR VALID" "$S/logs/whole.log" && [ "$(snap "$WH")" = "$b" ]; then ok "whole script, contained, TMPDIR inside the caller: exit 0, MUTATION PAIR VALID, caller unchanged"
else ko "whole script: rc=$rc — $(tail -n 3 "$S/logs/whole.log" | tr '\n' ' ')"; fi

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
