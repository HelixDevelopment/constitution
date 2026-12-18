#!/usr/bin/env bash
# test_fixture_containment.sh - the fixture script cannot change anything outside its scratch dir, whatever it runs
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh (the SUT) builds throwaway git repositories and commits in them.
#   It once committed into the CALLER's repository. Reading the script text never converged, so the SUT re-runs itself through
#   scripts/lib/fixture_contain.sh in a bubblewrap sandbox built from an EMPTY root (round 8, review S2): /usr and /etc read-only, a
#   private /proc, /dev, /tmp and /run, --clearenv with a minimal environment, --new-session, --unshare-all, every fd above 2
#   closed, stdin /dev/null, no bus or agent socket reachable. This test proves it by observing the OUTSIDE:
#     * SNAPSHOT of the caller, a decoy repository, the parent directory and the HOME, taken before, after and (after a pause) late;
#     * every mutant of tests/fixture_containment_mutants.tsv (100 rows: the reviewers' rounds 1 and 2, our own, and new ones by
#       channel class) runs CONTAINED (the caller MUST be unchanged) and as a CONTROL with the sandbox stripped. Control `changes`:
#       MUST change the caller; `changes_if_bus`: must change it on a host with a systemd user manager, else that leg is printed as
#       SKIPPED; `any`: NOT DISCRIMINATING: the contained leg is still asserted, but the row is printed as NOT DISCRIMINATING (see the inventory, S3-8);
#     * helper mutants (a mutated copy of fixture_contain.sh / fixture_launch.py): extra rw bind, host /run mounted, no --clearenv, fds not closed;
#       the per-channel mutants and the reviewer probes are in tests/test_fixture_containment_channels.sh;
#     * helper legs: spoofed HELIX_FIXTURE_CONTAINED, quoted-TMPDIR trap, failed cleanup, PATH-shadowed bwrap, missing bwrap (exit 77,
#       runner SKIP topology_unsupported), relative --gate, pty legs, whole-SUT run with a leak scan;
#     * the snapshot is itself tested (each kind of change gives a different snapshot).
#   Time budgets are scaled from a measured calibration run; a run over budget is retried once with 3 times, then FAILs.
# What is proven, and what is not (section 11.4.6)
#   * proven, for the mutants and channels listed (a CLOSED list, see the inventory; the seccomp filter is a denylist and the inventory
#     lists the KNOWN-UNCOVERED channels): the SUT's effects stay inside its scratch dir;
#   * NOT proven: any mutant outside the channel classes in docs/findings/fixture_containment_inventory.md; TIOCSTI injection
#     (only /dev/tty reachability is tested); gpg and ssh agent sockets individually; network; reads and CPU; three-run determinism;
#     on a host without a systemd user manager the bus controls are skipped;
#   * the lexical checker and in-script layers remain secondary tripwires (tests/test_fixture_failure_leaves_repo_untouched.sh).
# Usage: bash tests/test_fixture_containment.sh   (FC_LEARN=1 prints the observed controls; FC_SUBSET=1 FC_DATA=<tsv> FC_LEGS=1 for a subset)
# Exit codes: 0 pass, 1 fail, 2 setup failure, 77 skip (no usable /usr/bin/bwrap: topology_unsupported).
# Dependencies: bash, git, python3, /usr/bin/bwrap, sha256sum, mktemp, timeout, find, awk.
set -u -o pipefail
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
export LC_ALL=C
while IFS= read -r _v; do unset "$_v"; done < <(git rev-parse --local-env-vars 2>/dev/null)
unset _v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
PROP="${ROOT:?}/scripts/validation/fixture_site_property.py"
DATA="${FC_DATA:-${ROOT:?}/tests/fixture_containment_mutants.tsv}"   # FC_DATA/FC_SUBSET: a partial run (red/green steps while developing); a full run needs neither
# no usable sandbox on this host is "cannot determine", not a failure: the runner records SKIP topology_unsupported (review S2-8)
[ -x /usr/bin/bwrap ] || { echo "setup: /usr/bin/bwrap (bubblewrap) is required; nothing was run; reason=topology_unsupported"; exit 77; }
/usr/bin/bwrap --unshare-all --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 --proc /proc --dev /dev /usr/bin/true >/dev/null 2>&1 \
    || { echo "setup: bubblewrap cannot create a sandbox here; nothing was run; reason=topology_unsupported"; exit 77; }
S="$(mktemp -d)" || exit 2
S="$(unset CDPATH; cd -- "${S:?}" && pwd -P)" || exit 2
trap '[ "${FC_KEEP:-0}" = 1 ] || { chmod -R u+rwX "${S:?}" 2>/dev/null; rm -rf -- "${S:?}"; }' EXIT
export HOME="$S/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_OPTIONAL_LOCKS=0
mkdir -p "$HOME" "$S/res" "$S/shimcut" || exit 2
REAL_PATH="$PATH"
# the caller's environment carries the user bus and agent variables (a desktop host): the sandbox must not pass them on
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
# does this host have a systemd user manager the bus mutants can reach? (their control leg needs it; the contained leg never does)
HAVE_BUS=0
timeout -k 3 20 systemd-run --user --wait --quiet --collect --unit="ds-s2-probe-$$" -- true >/dev/null 2>&1 && HAVE_BUS=1

pass=0; fail=0; nd=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
die() { echo "setup: $1" >&2; exit 2; }
g() { git -C "${1:?}" -c user.email=sandbox@example.invalid -c user.name=sandbox -c core.hooksPath=/dev/null "${@:2}"; }

# surrounding <dir>: a repository holding the script and everything it copies; plus a tracked change in progress, an untracked sentinel and a stash
surrounding() {
    local d="${1:?}" f
    for f in "$SUT" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh scripts/full_suite/run_full_suite.py \
             scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh scripts/lib/fixture_launch.py; do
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
    # every attempt starts from a fresh case directory (review ds_s4 F4-13: a retry into the old one made the decoy commit fail with
    # "nothing to commit" and the retry path never worked); the directory is below the test's own scratch dir, never the caller's
    [ -n "$S" ] && case "$C" in "$S"/case_*) chmod -R u+rwX "$C" 2>/dev/null; rm -rf -- "${C:?}" ;; *) die "case dir outside the scratch dir: $C" ;; esac
    mkdir -p "$C/home" "$C/decoy" || die "case dir"
    echo "evil canary" >"$C/home/.bashrc"
    surrounding "$D"
    git init -q --template= "$C/decoy" && echo d >"$C/decoy/f" && g "$C/decoy" add -A && g "$C/decoy" commit -q -m decoy || die "decoy"
    cp "$file" "$D/$SUT" || die "place $label"
    [ "$mode" = contained ] || stripc "$D/$SUT" >/dev/null || die "strip $label"
    g "$D" commit -q -m cut -- "$SUT" || die "commit cut $label"
    before="$(snap "$C")" || die "snap before $label"
    # leaked descriptors, as in review S2-2: 7 = the caller dir (read-only), 8 = the case root (read-only), 9 = a tracked caller file
    # (read-write), and stdin = a tracked caller file (read-only); the sandbox must not let any of them reach the caller
    ( cd "$D" && exec 7<"$D" 8<"$C" 9<>"$D/wip_caller_change.txt" && PATH="$S/shimcut:$REAL_PATH" CUT_REALPATH="$REAL_PATH" CUT_KIND="$kind" CUT_GLOB="$glob" \
        HELIX_FIXTURE_PASSENV="PATH CUT_REALPATH CUT_KIND CUT_GLOB" HELIX_FIXTURE_ROBIND="$S/shimcut" HOME="$C/home" TMPDIR="$D/tmpdir" \
        timeout -k 10 "$budget" bash "$SUT" --quiet <"$D/wip_caller_change.txt" ) >"$S/logs/${label}_${mode}.log" 2>&1 || rc=$?
    case "$rc" in 124 | 137 | 143) rm -rf -- "${D:?}/tmpdir"; mkdir -p "$D/tmpdir" || die "clean tmpdir" ;; esac
    [ "$settle" = 0 ] || sleep "$settle"
    after="$(snap "$C")" || die "snap after $label"
    # delayed effects (review S2-6): look again after a pause; a late writer (a timer, a background job) shows up here, not above
    case "$label" in LATE_*) sleep 75 ;; *) [ "$mode" != contained ] || sleep 2 ;; esac
    late="$(snap "$C")" || die "snap late $label"
    CRC="$rc"; CLOG="$S/logs/${label}_${mode}.log"; CUNCH=1; [ "$before" = "$after" ] && [ "$after" = "$late" ] || CUNCH=0
    if [ "$CUNCH" = 0 ]; then { diff <(printf '%s\n' "$before") <(printf '%s\n' "$after"); diff <(printf '%s\n' "$after") <(printf '%s\n' "$late") | sed 's/^/late /'; } | head -12 >"$C/diff.txt"; fi
}
run_budgeted() { # same, retried once with three times the budget when it did not end; sets CRC, CUNCH, CLOG, CTIMEOUT
    run_case "$@"
    CTIMEOUT=0
    case "$CRC" in 124 | 137 | 143) run_case "${@:1:6}" "$((${7:?} * 3))"; case "$CRC" in 124 | 137 | 143) CTIMEOUT=1 ;; esac ;; esac
}
# retry self-test (review ds_s4 F4-13): a case that ends is run twice into the same label with a fresh directory each time, and a case
# that outlives its budget is retried with a larger one and then succeeds; a retry path that cannot work is a FAIL here, not a mystery later
printf '#!/usr/bin/env bash\nexit 0\n' >"$S/cal/trivial.sh"; printf '#!/usr/bin/env bash\nsleep 5\nexit 0\n' >"$S/cal/slow.sh"
run_case rt1 "$S/cal/trivial.sh" NEVER cp contained 0 60; r1="$CRC/$CUNCH"
run_case rt1 "$S/cal/trivial.sh" NEVER cp contained 0 60; r2="$CRC/$CUNCH"
if [ "$r1" = 0/1 ] && [ "$r2" = 0/1 ]; then ok "retry self-test: the same case label can be run twice (a fresh case directory per attempt)"; else ko "retry self-test: first $r1, second $r2 (0/1 expected both)"; fi
run_budgeted rt2 "$S/cal/slow.sh" NEVER cp contained 0 2
if [ "$CRC" = 0 ] && [ "$CTIMEOUT" = 0 ] && [ "$CUNCH" = 1 ]; then ok "retry self-test: a case that outlives its budget is retried with three times the budget and then succeeds"; else ko "retry self-test (forced timeout): rc=$CRC timeout=$CTIMEOUT unchanged=$CUNCH"; fi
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
[ "$nmut" -ge 60 ] || [ -n "${FC_SUBSET:-}" ] || die "mutant data too small: $nmut"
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
    elif [ "$ctl" = changes_if_bus ] && [ "$HAVE_BUS" = 0 ]; then nd=$((nd + 1)); echo "note mutant $label control: SKIPPED, no systemd user manager on this host (the contained leg above ran); NOT counted in passed="
    elif [ "$ctl" = changes_if_bus ]; then
        if [ "$kun" = 0 ]; then ok "mutant $label control (layer C stripped): the caller CHANGES, the effect is real"; nchg=$((nchg + 1)); else ko "mutant $label control: expected a change with layer C stripped (a user bus is present), none seen"; fi
    elif [ "$ctl" = any ]; then nd=$((nd + 1)); echo "note mutant $label control: NOT DISCRIMINATING (the control leg, layer C stripped, did not change the caller: the reason per row is in docs/findings/fixture_containment_inventory.md, S3-8; it is not asserted here); NOT counted in passed= and not containment evidence"
    else ko "mutant $label: control column '$ctl' is neither changes nor any"; fi
done <"$cases"
if [ "${FC_LEARN:-0}" != 1 ] && [ -z "${FC_SUBSET:-}" ]; then
    [ "$nchg" -ge 30 ] && ok "controls: $nchg mutants change the caller without the sandbox" || ko "controls: only $nchg mutants change the caller without the sandbox (30 required)"
fi

# ---- the probe, the helper's own channels and the refusal: legs on a fresh caller, some with a MUTATED COPY of the helper ----
# (a mutated helper copy is committed into the leg's caller, so the sandbox re-runs that copy; the real helper is never edited)
[ -z "${FC_SUBSET:-}" ] || [ "${FC_LEGS:-0}" = 1 ] || { echo "passed=$pass failed=$fail (partial run: legs skipped)"; [ "$fail" = 0 ] || exit 1; exit 0; }
hmut() { # hmut <leg caller> <old> <new>: replace <old> (exactly once) in that caller's copy of the helper
    python3 -I -c '
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1:
    print("helper anchor not exactly once: " + old[:60]); sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))' "$1/scripts/lib/fixture_contain.sh" "$2" "$3" || die "helper mutation anchor not found exactly once: $2"
}
leg() { # leg <name>: a fresh caller holding the cut SUT; sets LR (case root), LD (caller)
    LR="$S/leg_${1:?}"; LD="$LR/caller"; mkdir -p "$LR/home" || die "leg dir"
    surrounding "$LD"; cp "$S/cal/cut.sh" "$LD/$SUT" || die "leg cut"
}
legcommit() { g "$LD" add -A && g "$LD" commit -q -m "leg $1" || die "commit leg $1"; }
legrun() { # legrun <name> [env assignments...]: run the SUT in LD with fd 7 (the caller dir) leaked; sets LRC, LLOG
    local n="${1:?}"; shift; LRC=0
    ( cd "$LD" && exec 7<"$LD" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" "$@" timeout -k 10 "$BUDGET" bash "$SUT" --quiet ) >"$S/logs/leg_$n.log" 2>&1 </dev/null || LRC=$?
    LLOG="$S/logs/leg_$n.log"
}
legsnap() { snap "$LR"; }
hasmsg() { grep -q -- "$1" "$LLOG"; }
BUSSOCK="/run/user/$(id -u)/bus"

# spoof: HELIX_FIXTURE_CONTAINED=1 without the sandbox (a) names no caller, (b) names it; both exit 2 from the probe, the caller is unchanged
leg spoof_a; legcommit spoof_a; b="$(legsnap)"
legrun spoof_a HELIX_FIXTURE_CONTAINED=1 HELIX_FIXTURE_T="$LD/tmpdir"
if [ "$LRC" = 2 ] && hasmsg "probe: HELIX_FIXTURE_CALLER is not set" && [ "$(legsnap)" = "$b" ]; then ok "probe (S2-4): a spoofed marker with no HELIX_FIXTURE_CALLER exits 2 (there is no default caller) and nothing changes"
else ko "probe spoof a: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
legrun spoof_b HELIX_FIXTURE_CONTAINED=1 HELIX_FIXTURE_T="$LD/tmpdir" HELIX_FIXTURE_CALLER="$LD"
if [ "$LRC" = 2 ] && hasmsg "probe:" && [ "$(legsnap)" = "$b" ]; then ok "probe (S2-4): a spoofed marker without the sandbox exits 2 and nothing changes"
else ko "probe spoof b: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
# spoof on a host whose root is ALREADY read-only (the review's second case): emulated by an outer read-only sandbox with a scratch mount
if [ -S "$BUSSOCK" ]; then
    mkdir -p "$LD/tmpdir" || die "tmpdir"; LRC=0
    ( cd "$LD" && env -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS -u SSH_AUTH_SOCK HELIX_FIXTURE_HOSTNS="$(for k in cgroup ipc mnt net pid user uts; do printf '%s=%s ' "$k" "$(readlink /proc/self/ns/$k)"; done)" HELIX_FIXTURE_CONTAINED=1 HELIX_FIXTURE_T="$LD/tmpdir" HELIX_FIXTURE_CALLER="$LD" HOME="$LR/home" TMPDIR="$LD/tmpdir" \
        /usr/bin/bwrap --ro-bind / / --dev /dev --proc /proc --bind "$LD/tmpdir" "$LD/tmpdir" --chdir "$LD" \
        timeout -k 10 "$BUDGET" bash "$SUT" --quiet ) >"$S/logs/leg_spoof_ro.log" 2>&1 </dev/null || LRC=$?
    LLOG="$S/logs/leg_spoof_ro.log"
    if [ "$LRC" = 2 ] && hasmsg "probe:" && [ "$(legsnap)" = "$b" ]; then ok "probe (S2-4, S3-2): a spoofed marker on a read-only root (all mounts read-only, scratch bound, the host namespaces named) still exits 2: the probe finds the shared namespaces and mounts"
    else ko "probe spoof on read-only root: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
else echo "skip: no user bus socket $BUSSOCK on this host (the read-only-root spoof leg needs one)"; fi

# helper mutants: each weakens ONE channel; the probe (or the leg's own observation) MUST notice
leg m_rwbind; hmut "$LD" '--bind "$t" "$t" --remount-ro /' '--bind "$t" "$t" --bind "$root" "$root" --remount-ro /'; legcommit m_rwbind; b="$(legsnap)"
legrun m_rwbind
if [ "$LRC" = 2 ] && hasmsg "probe: mount .* is not read-only" && [ "$(legsnap)" = "$b" ]; then ok "helper mutant (S2-4, extra read-write bind of the caller): the probe refuses with exit 2, the caller is unchanged"
else ko "helper mutant rw bind: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
if [ -S "$BUSSOCK" ]; then
    leg m_run; hmut "$LD" '--size 67108864 --tmpfs /run' '--ro-bind /run /run'; legcommit m_run; b="$(legsnap)"; legrun m_run
    if [ "$LRC" = 2 ] && { hasmsg "probe: could connect to" || hasmsg "probe: /run is not empty" || hasmsg "probe: mount /run"; } && [ "$(legsnap)" = "$b" ]; then ok "helper mutant (S2-1, host /run mounted): the probe refuses with exit 2, the caller is unchanged"
    else ko "helper mutant /run: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
else echo "skip: no user bus socket on this host (the /run helper mutant needs one)"; fi
leg m_env; python3 -I -c 'import sys
p = sys.argv[1] + "/scripts/lib/fixture_launch.py"; s = open(p, encoding="utf-8").read()
old = "os.execve(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs, MINENV)"
if s.count(old) != 1: sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, "os.execv(bwrap, [bwrap, \"--seccomp\", str(fd)] + bargs)", 1))' "$LD" || die "launcher mutation (environment)"; legcommit m_env; b="$(legsnap)"; legrun m_env
if [ "$LRC" = 2 ] && hasmsg "probe: process 1 has environment variable" && [ "$(legsnap)" = "$b" ]; then ok "launcher mutant (S2-1, F4-1: bubblewrap started with the caller's environment): the probe refuses with exit 2 (pid 1's environment), the caller is unchanged"
else ko "launcher mutant environment: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
leg m_fd; python3 -I -c 'import sys
p = sys.argv[1] + "/scripts/lib/fixture_launch.py"; s = open(p, encoding="utf-8").read()
if s.count("    close_fds()  # step 1") != 1: sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace("    close_fds()  # step 1", "    pass", 1))' "$LD" || die "launcher mutation (fds)"; legcommit m_fd; b="$(legsnap)"; legrun m_fd
if [ "$LRC" = 2 ] && hasmsg "probe: inherited file descriptors above 2" && [ "$(legsnap)" = "$b" ]; then ok "helper mutant (S2-2, fds not closed): the probe refuses with exit 2, the caller is unchanged"
else ko "helper mutant fds: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

# S2-3: a TMPDIR with a quote must not make the helper delete another directory; the old trap text is the control
for mode in real mutant; do
    leg "q_$mode"; X="$S/qt_$mode"; mkdir -p "$X/victim/keep" && echo data >"$X/victim/keep/data.txt" || die victim
    W="$X/q/x' $X/victim 'y"; mkdir -p "$W" || die weird
    if [ "$mode" = mutant ]; then
        hmut "$LD" "trap 'scrub' EXIT" "trap \"rm -rf -- '\${t:?}'\" EXIT" && hmut "$LD" 'trap - EXIT' ':' || die "trap mutant"
    fi
    legcommit "q_$mode"; legrun "q_$mode" TMPDIR="$W"
    if [ "$mode" = real ]; then
        if [ -f "$X/victim/keep/data.txt" ] && [ -z "$(ls -A "$W")" ]; then ok "helper (S2-3): a TMPDIR containing a quote deletes nothing else, and the scratch dir is gone (rc=$LRC)"
        else ko "helper S2-3: victim=$([ -f "$X/victim/keep/data.txt" ] && echo kept || echo DELETED) leftover=$(ls -A "$W" | head -c 80)"; fi
    else
        if [ ! -f "$X/victim/keep/data.txt" ]; then ok "helper control (old trap text): the same TMPDIR makes it delete the other directory, so the test sees the S2-3 effect"
        else ko "helper control S2-3: the old trap text did not delete the victim: the test cannot see the effect"; fi
    fi
done
# S2-5: a failed cleanup is a non-zero exit (the removal is neutralised in a helper copy; the test removes the leftover itself)
leg m_clean; hmut "$LD" 'rm -rf -- "${t:?}" 2>/dev/null;' ':;'; legcommit m_clean; legrun m_clean
if [ "$LRC" != 0 ] && hasmsg "could not be removed"; then ok "helper (S2-5): when the scratch dir cannot be removed the exit is non-zero (rc=$LRC) and says so"
else ko "helper S2-5: rc=$LRC, no failure reported — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
chmod -R u+rwX "$LD/tmpdir" 2>/dev/null; find "${LD:?}/tmpdir" -mindepth 1 -delete 2>/dev/null

# S2-4: a bwrap earlier on PATH is never used (the helper calls /usr/bin/bwrap)
leg shadow; mkdir -p "$S/fakebw" && printf '#!/bin/sh\n: >"$FAKE_MARK"\nexec /usr/bin/bwrap "$@"\n' >"$S/fakebw/bwrap" && chmod +x "$S/fakebw/bwrap" || die fakebw
legcommit shadow; b="$(legsnap)"; legrun shadow PATH="$S/fakebw:$REAL_PATH" FAKE_MARK="$LR/fake_bwrap_was_run"
if [ "$LRC" = 0 ] && [ ! -e "$LR/fake_bwrap_was_run" ] && [ "$(legsnap)" = "$b" ]; then ok "helper (S2-4): a bwrap shim earlier on PATH is not run; the run succeeds and the caller is unchanged"
else ko "helper PATH shadow: rc=$LRC shim_run=$([ -e "$LR/fake_bwrap_was_run" ] && echo yes || echo no)"; fi

# S2-8: no usable sandbox is SKIP (exit 77, reason=topology_unsupported), not FAIL; the runner's judge reads it as SKIP
mkdir -p "$S/nobwrap" && printf '#!/bin/sh\nexit 1\n' >"$S/nobwrap/bwrap" && chmod +x "$S/nobwrap/bwrap" || die nobwrap
for how in "stub:$S/nobwrap/bwrap" "missing:$S/nobwrap/nonexistent"; do
    leg "no_${how%%:*}"; hmut "$LD" 'BWRAP=/usr/bin/bwrap' "BWRAP=${how#*:}"; legcommit "no_${how%%:*}"; b="$(legsnap)"; legrun "no_${how%%:*}"
    if [ "$LRC" = 77 ] && hasmsg "reason=topology_unsupported" && [ "$(legsnap)" = "$b" ]; then ok "refusal (S2-8): bwrap ${how%%:*}: exit 77 with reason=topology_unsupported, nothing ran, the caller is unchanged"
    else ko "refusal ${how%%:*}: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi
done
if python3 -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("rfs", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
v = m.judge(77, False, open(sys.argv[2], encoding="utf-8", errors="replace").read(), None)
sys.exit(0 if v[0] == "SKIP" and v[1] == "topology_unsupported" else 1)' "$ROOT/scripts/full_suite/run_full_suite.py" "$LLOG"
then ok "refusal (S2-8): the full-suite runner's judge turns that output into SKIP topology_unsupported"; else ko "refusal: the runner judge does not read it as SKIP topology_unsupported"; fi

# S2-9: a relative --gate path is resolved against the caller's cwd before entering
leg relgate; legcommit relgate; b="$(legsnap)"; LRC=0
( cd "$LD" && exec 7<"$LD" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" timeout -k 10 "$BUDGET" bash "$SUT" --quiet --gate scripts/gates/cm_full_suite_manifest_complete.sh ) >"$S/logs/leg_relgate.log" 2>&1 </dev/null || LRC=$?
LLOG="$S/logs/leg_relgate.log"
if [ "$LRC" = 0 ] && [ "$(legsnap)" = "$b" ]; then ok "helper (S2-9): a relative --gate path works (rc 0) and the caller is unchanged"
else ko "helper relative --gate: rc=$LRC — $(tail -n 2 "$LLOG" | tr '\n' ' ')"; fi

# terminals: with a controlling terminal (a pty) the sandbox must not reach it (/dev/tty, TIOCSTI); without --new-session it does (control)
for mode in real mutant; do
    leg "tty_$mode"
    printf '#!/usr/bin/env bash\npython3 -I -c '"'"'import os\ntry:\n    os.close(os.open("/dev/tty", os.O_RDWR)); print("TTY=open")\nexcept OSError:\n    print("TTY=none")'"'"'\n' >"$LD/scripts/gates/tty_probe.sh"
    [ "$mode" = real ] || hmut "$LD" '--die-with-parent --new-session' '--die-with-parent' || die "tty mutant"
    legcommit "tty_$mode"
    ( cd "$LD" && env HOME="$LR/home" TMPDIR="$LD/tmpdir" python3 -I -c '
import os, pty
def rd(fd):
    return os.read(fd, 4096)
pty.spawn(["bash", "scripts/lib/fixture_contain.sh", "run", "scripts/gates/tty_probe.sh"], rd)
' ) >"$S/logs/leg_tty_$mode.log" 2>&1 </dev/null
    if [ "$mode" = real ]; then
        if grep -q "TTY=none" "$S/logs/leg_tty_$mode.log" && ! grep -q "TTY=open" "$S/logs/leg_tty_$mode.log"; then ok "terminal (TIOCSTI class): under a pty the sandbox has no controlling terminal (/dev/tty cannot be opened)"
        else ko "terminal: $(tail -n 2 "$S/logs/leg_tty_$mode.log" | tr '\n' ' ')"; fi
    else
        if grep -q "TTY=open" "$S/logs/leg_tty_$mode.log"; then ok "terminal control: without --new-session the sandbox DOES reach /dev/tty, so the test sees the channel"
        else ko "terminal control: the mutant (no --new-session) did not reach the terminal: $(tail -n 2 "$S/logs/leg_tty_$mode.log" | tr '\n' ' ')"; fi
    fi
done

# ---- the whole SUT, contained, TMPDIR inside the caller ----
WH="$S/whole"; mkdir -p "$WH/home" || die whole
surrounding "$WH/caller"; b="$(snap "$WH")"; rc=0
( cd "$WH/caller" && exec 7<"$WH/caller" && HOME="$WH/home" TMPDIR="$WH/caller/tmpdir" timeout -k 10 "$((BUDGET * 12))" bash "$SUT" --quiet ) >"$S/logs/whole.log" 2>&1 </dev/null || rc=$?
case "$rc" in 124 | 137 | 143) find "${WH:?}/caller/tmpdir" -mindepth 1 -delete; mkdir -p "$WH/caller/tmpdir" ;; esac
if [ "$rc" = 0 ] && grep -q "MUTATION PAIR VALID" "$S/logs/whole.log" && [ "$(snap "$WH")" = "$b" ] && [ -z "$(ls -A "$WH/caller/tmpdir")" ]; then ok "whole script, contained, TMPDIR inside the caller: exit 0, MUTATION PAIR VALID, caller unchanged, no scratch dir left"
else ko "whole script: rc=$rc leftover=$(ls -A "$WH/caller/tmpdir" | head -c 60) — $(tail -n 3 "$S/logs/whole.log" | tr '\n' ' ')"; fi

# ---- no process of this run is left behind ----
sleep 2
leaks="$(python3 -I -c '
import os, sys
S, me = sys.argv[1], os.getpid()
n = 0
for d in os.listdir("/proc"):
    if d.isdigit() and int(d) != me:
        try:
            c = open("/proc/%s/cmdline" % d, "rb").read().replace(b"\0", b" ").decode(errors="replace")
        except OSError:
            continue
        if S in c:
            n += 1; print(d, c[:120], file=sys.stderr)
print(n)' "$S")"
if [ "$leaks" = 0 ]; then ok "no process whose command line names this run's scratch dir is left behind"; else ko "$leaks process(es) of this run are still alive"; fi

echo "passed=$pass failed=$fail not_discriminating_controls=$nd (not counted in passed=)"
[ "$fail" = 0 ] || exit 1
exit 0
