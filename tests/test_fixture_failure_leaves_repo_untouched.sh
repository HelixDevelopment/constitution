#!/usr/bin/env bash
# test_fixture_failure_leaves_repo_untouched.sh — a failing fixture must never reach the surrounding repository
#
# Purpose
#   scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh builds throwaway git repositories.
#   A fixture that failed inside $(...) left an empty path, and `git -C ""` stays in the current
#   directory, so `git add -A && git commit` committed into the caller's repository. This test drives
#   the REAL script, from the root of a surrounding repository, with a fixture made to fail, and
#   asserts that repository (HEAD, refs, index, work tree, an untracked sentinel) is unchanged.
#     * F1  the runner refuses --accept-excluded-change (the rm_fixture failure of the incident);
#     * F2  `cp -a` of the g1 fixture copy fails (the clone failure, ahead of a commit);
#   each with TMPDIR outside and INSIDE the surrounding repository, and F2 with a relative TMPDIR.
#   Protection layers of the script, each proven ALONE (all others stripped from a COPY, TMPDIR inside
#   the surrounding repository), so removing a layer from the script turns this test RED:
#     * A   the git helpers refuse an empty directory;
#     * B   every $(fixture) substitution is checked;
#     * DE  the script leaves the caller's directory (D) with a git ceiling above its scratch dir (E).
#   Controls, which MUST change the surrounding repository: no layer at all; D without E; E without D.
#   In every copy, `"$F/..."` paths fall back to /dev/null/..., so an empty fixture path never names /.
#   Everything runs inside a mktemp sandbox repository.
#   The script text is checked by PROPERTY, not by spelling (scripts/validation/fixture_site_property.py
#   derives the fixture-creating functions and the guarded helpers from the text), and the property is then
#   executed: for every creator substitution site a truncated copy is run with that creator made to fail, and for
#   every function that takes a path argument one call with an empty argument is run; each MUST abort and leave
#   the surrounding repository unchanged. Mutants the check does not name (reviewer round 3 and own) must be caught.
# Usage: bash tests/test_fixture_failure_leaves_repo_untouched.sh
# Exit codes: 0 pass, 1 fail, 2 setup failure.
# Dependencies: bash, git, python3, sha256sum, mktemp, timeout.
set -u -o pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
export LC_ALL=C
while IFS= read -r _v; do unset "$_v"; done < <(git rev-parse --local-env-vars 2>/dev/null)
unset _v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
PROP="${ROOT:?}/scripts/validation/fixture_site_property.py"
T="$(mktemp -d)" || exit 2
T="$(unset CDPATH; cd -- "${T:?}" && pwd -P)" || exit 2   # absolute even for a relative TMPDIR
trap 'rm -rf -- "${T:?}"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_CEILING_DIRECTORIES="${T:?}"
REAL_CP="$(command -v cp)" || exit 2

pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
die() { echo "setup: $1" >&2; exit 2; }
g() { git -C "${1:?}" -c user.email=sandbox@example.invalid -c user.name=sandbox -c core.hooksPath=/dev/null "${@:2}"; }

# surrounding <dir>: a repository holding the script and everything it copies, plus an untracked sentinel
surrounding() {
    local d="${1:?}" f
    for f in "$SUT" scripts/gates/cm_full_suite_manifest_complete.sh scripts/run_full_suite.sh \
             scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list; do
        mkdir -p "$d/$(dirname "$f")" && cp "${ROOT:?}/$f" "$d/$f" || die "copy $f"
    done
    git init -q --template= "$d" && g "$d" add -A && g "$d" commit -q -m surrounding || die "init $d"
    echo sentinel >"$d/UNTRACKED_SENTINEL.txt" || die "sentinel"
}
# state: HEAD, refs, index, config, status, worktrees, every directory (empty ones too) and file content.
#   `git status` never recurses into embedded repositories (a stray commit of the scratch tree records them as gitlinks,
#   one with a deliberately corrupt index): a tree-level change shows in HEAD, refs and ls-files -s.
state() {
    g "${1:?}" rev-parse HEAD && g "$1" for-each-ref && g "$1" ls-files -s && g "$1" config --local --list &&
        g "$1" -c submodule.recurse=false status --porcelain --untracked-files=all --ignore-submodules=all && g "$1" worktree list --porcelain &&
        (cd "$1" && find . -path ./.git -prune -o -printf '%y %p\n' | sort &&
            find . -path ./.git -prune -o -type f -exec sha256sum {} + | sort)
}
break_accept() { # the runner refuses the acceptance, committed so the surrounding tree stays clean
    local d="${1:?}"
    python3 -I - "$d/scripts/run_full_suite.sh" <<'PY' || die "break the runner"
import sys
p = sys.argv[1]
lines = open(p, encoding="utf-8").read().split("\n")
lines.insert(1, 'for _a in "$@"; do [ "$_a" != --accept-excluded-change ] || { echo "refused (injected)" >&2; exit 1; }; done')
open(p, "w", encoding="utf-8").write("\n".join(lines))
PY
    g "$d" commit -q -m "broken runner" -- scripts/run_full_suite.sh || die "commit broken runner"
}
mkdir -p "$T/shim" || die shim
printf '#!/usr/bin/env bash\n[[ "${1:-}" != -a || "${*: -1}" != */g1 ]] || { echo "cp refused (injected)" >&2; exit 1; }\nexec "%s" "$@"\n' "$REAL_CP" >"$T/shim/cp"
chmod +x "$T/shim/cp" || die chmod

# variant <file> <keep>: strip from the script copy every protection layer not named in <keep>
# (A B D E); exit 3 when a layer to be KEPT is not there to begin with.
variant() {
    python3 -I - "${1:?}" "${2-}" <<'PY'
import re, sys
p, keep = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf-8").read()
layers = {
    "A": (r'\[ -n "\$\{1:-\}" \] \|\| setup_bug "[^"\n]*"; ', ""),
    "B": (r'(="\$\((?:clone|rm_fixture|xdg)\b[^()\n]*\)") \|\| exit 2', r"\1"),
    "D": (r'(?m)^cd "\$\{T:\?\}" \|\| .*$', ":"),
    "E": (r'(?m)^export GIT_CEILING_DIRECTORIES=.*$', ":"),
}
for name, (pattern, repl) in layers.items():
    if name in keep:
        if not re.search(pattern, s):
            print("missing layer " + name)
            sys.exit(3)
    else:
        s = re.sub(pattern, repl, s)
# safety of the copy: an empty fixture path must name nothing under /
s = re.sub(r'"(?:\$\{(F|f):\?\}|\$(F|f))/', lambda m: '"${%s:-/dev/null}/' % (m.group(1) or m.group(2)), s)
open(p, "w", encoding="utf-8").write(s)
PY
}

# trim <file>: cut the cases between the read-only checks and the RM4 section (they hold only clone and
# commit calls, no definitions), so a case that fails inside rm_fixture is reached after seconds, not
# minutes; the fixture helpers and layers are untouched. Exit 3 when a marker is missing.
trim() {
    python3 -I - "${1:?}" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
a = re.search(r'(?m)^# RO2: ', s)
b = re.search(r'(?m)^# ---- RM4: ', s)
if not a or not b or a.start() >= b.start():
    print("missing trim marker")
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s[:a.start()] + s[b.start():])
PY
}

# drive <dir> <F1|F2> <out|in|rel> [<seconds> [poll]]: run the script of <dir> from that repository's root with the failure
# injected and TMPDIR outside it, inside it, or given relative to it; sets RC, BEFORE and MARK.
#   With `poll` the run is stopped as soon as the surrounding repository's HEAD moved (a control: the stray commit is
#   made seconds in, nothing is gained by waiting for the timeout).
#   When the run was stopped (timeout or poll), whatever its EXIT trap left of the scratch tree is removed before the
#   state is read: `timeout` signals the child AND then its whole process group, so the trap's `rm -rf` can be killed
#   mid-delete (measured: default mode left the tree in 3 of 40 probe runs, --foreground in 0 of 40; round 3 R3-1),
#   and git must never be asked about a half-deleted tree that holds a deliberately corrupt repository.
drive() {
    local d="${1:?}" tmp path="$PATH" pid h0
    case "${2:?}" in
        F1) break_accept "$d"; MARK="refused (injected)" ;;
        F2) path="$T/shim:$PATH"; MARK="cp refused (injected)" ;;
    esac
    case "${3:?}" in
        out) tmp="$d.tmp"; TMPABS="$tmp"; mkdir -p "$tmp" || die tmp ;;
        in) tmp="$d/tmpdir"; TMPABS="$tmp"; mkdir -p "$tmp" || die tmp ;;
        rel) tmp=reltmp; TMPABS="$d/$tmp"; mkdir -p "$TMPABS" || die tmp ;;
    esac
    BEFORE="$(state "$d")" || die "state $d"
    h0="$(g "$d" rev-parse HEAD)" || die "head $d"
    RC=0
    (cd "$d" && PATH="$path" TMPDIR="$tmp" exec timeout -k 10 "${4:-600}" bash "$SUT" --quiet) >"$d.log" 2>&1 &
    pid=$!
    [ "$pid" -gt 1 ] || die "bad pid"
    if [ "${5:-}" = poll ]; then
        while kill -0 "$pid" 2>/dev/null; do
            [ "$(g "$d" rev-parse HEAD 2>/dev/null)" = "$h0" ] || { kill -TERM "$pid" 2>/dev/null; break; }
            sleep 0.5
        done
    fi
    wait "$pid" || RC=$?
    case "$RC" in 124 | 137 | 143) rm -rf -- "${TMPABS:?}" && mkdir -p "${TMPABS:?}" || die "clean $TMPABS" ;; esac
    AFTER="$(state "$d")" || die "state $d"
}
reached() { if grep -qF -- "$MARK" "$2.log"; then ok "$1: the injected failure was reached"; else ko "$1: the log lacks '$MARK'"; fi; }
unchanged() { # <label> <dir>
    if [ "$AFTER" = "$BEFORE" ]; then ok "$1: the surrounding repository is unchanged"
    else ko "$1: the surrounding repository CHANGED: $(g "$2" log --format='%h %s' -3 | tr '\n' ' ')$(diff <(printf '%s\n' "$BEFORE") <(printf '%s\n' "$AFTER") | grep '^[<>]' | head -n 3 | tr '\n' ' ')"; fi
}

# ---- the text of the script: the property, derived (not spelled), and proven on mutants ------------
prop() { python3 -I "$PROP" "$@"; }
[ -f "$PROP" ] || die "missing $PROP"
out="$(prop check "$ROOT/$SUT")" && ok "property: every creator substitution is checked, every path argument and fixture path is guarded" || ko "property: $out"
# Mutants of the script text. The first five are the author's, R8b R9b R10b are round-3 reviewer mutants that the round-3 spelling
# check missed, the last ones are own and name nothing the check was written around.
m=0
while IFS= read -r mut; do
    [ -n "$mut" ] || continue
    m=$((m + 1)); cp "$ROOT/$SUT" "$T/mut$m.sh" || die "copy mutant"
    sed -i "$mut" "$T/mut$m.sh" || die "mutate $m"
    cmp -s "$ROOT/$SUT" "$T/mut$m.sh" && die "mutant $m changed nothing"
    bash -n "$T/mut$m.sh" || die "mutant $m does not parse"
    if prop check "$T/mut$m.sh" >/dev/null; then ko "property mutant $m survived: $mut"; else ok "property mutant $m is detected"; fi
done <<'MUTANTS'
s/="\$(clone w5)" || exit 2/="$(clone w5)"/
s/="\$(rm_fixture rm4ok alice bob)" || exit 2/="$(rm_fixture rm4ok alice bob)"/
s/="\$(xdg a1 attributes \(.*\))" || exit 2/="$(xdg a1 attributes \1)"/
s/^ginit() { \[ -n "\${1:-}" \] || setup_bug "[^"]*"; /ginit() { /
s/"\${F:?}\/scripts\/helper_notes/"$F\/scripts\/helper_notes/
s|"${F:?}/tests/a/test_untracked.sh"|"${F:-}/tests/a/test_untracked.sh"|
s|^F="$(clone w6)" \|\| exit 2;|clone2() { clone "$@"; }; F="$(clone2 w6)";|
s|"${F:?}/tests/a/test_dang.sh"|"$F"/tests/a/test_dang.sh|
s|F="$(clone m1)" \|\| exit 2;|F="$(clone m1)" \|\| true;|
s|F="$(clone m4)" \|\| exit 2;|F="$(clone m4)" \|\| exit 0;|
s|^F="$(clone m3)" \|\| exit 2;|export F="$(clone m3)" \|\| exit 2;|
s|XA="$(xdg a3 ignore 'tests/')" \|\| exit 2|XA="$(xdg a3 ignore 'tests/')"|
/^mkstub() {/,/cat >/ s|local d="${1:?}"|local d="$1"|
s|bash "$GATE" --root "${1:?}"|bash "$GATE" --root "$1"|
s|>"${f:?}.sg.log"|>"$f.sg.log"|
s|(cd "${1:?}" \&\&|(cd "$1" \&\&|
s|^commit() {|newfix() { mkdir -p "$1/x"; }\ncommit() {|
MUTANTS

# ---- the property, executed ----------------------------------------------------------------------
# run_cut <label> <script-text-file> <glob> <cp|mkdir> <1|0>: the file replaces the script in a fresh surrounding
# repository (with 1 the layers other than the checks of the sites are stripped, so only what the property demands
# protects), the creator named by <glob> made to fail, and the run MUST abort (a non-zero exit that is not a timeout)
# and leave the repository unchanged.
mkdir -p "$T/shimcut" || die shimcut
printf '#!/usr/bin/env bash\n# fails a cp or mkdir that names $CUT_GLOB (CUT_KIND=cp|mkdir)\nme="${0##*/}"\nif [ "$me" = "${CUT_KIND:-}" ]; then for a in "$@"; do case "$a" in $CUT_GLOB) echo "%s refused (injected)" >&2; exit 1 ;; esac; done; fi\nexec "$(PATH="${CUT_REALPATH:?}" command -v "$me")" "$@"\n' "cut" >"$T/shimcut/cp"
chmod +x "$T/shimcut/cp" && ln -sf cp "$T/shimcut/mkdir" || die "shimcut"
run_cut_raw() { # sets CUT_RC and CUT_UNCHANGED
    local label="${1:?}" file="${2:?}" glob="${3:?}" kind="${4:?}" strip="${5:?}" D="$T/cut$((++ncut))" rc=0
    surrounding "$D"
    cp "$file" "$D/$SUT" || die "place $label"
    [ "$strip" = 0 ] || variant "$D/$SUT" B >/dev/null || die "variant $label"
    g "$D" commit -q -m cut -- "$SUT" || die "commit $label"
    mkdir -p "$D/tmpdir" || die tmp
    printf 'caller work in progress\n' >"$D/wip_caller_change.txt" || die "wip $D"   # the stray git add -A and commit of the incident would take it
    BEFORE="$(state "$D")" || die "state $D"
    (cd "$D" && realpath_="$PATH" && PATH="$T/shimcut:$PATH" CUT_REALPATH="$realpath_" CUT_KIND="$kind" CUT_GLOB="$glob" TMPDIR="$D/tmpdir" timeout -k 10 60 bash "$SUT" --quiet) >"$D.log" 2>&1 || rc=$?
    case "$rc" in 124 | 137 | 143) rm -rf -- "${D:?}/tmpdir" && mkdir -p "${D:?}/tmpdir" || die "clean $D" ;; esac
    AFTER="$(state "$D")" || die "state $D"
    CUT_RC="$rc"; CUT_UNCHANGED=1; [ "$AFTER" = "$BEFORE" ] || CUT_UNCHANGED=0
}
cut_aborted() { [ "$CUT_RC" != 0 ] && [ "$CUT_RC" != 124 ] && [ "$CUT_RC" != 137 ]; }
run_cut() {
    run_cut_raw "$@"
    if ! cut_aborted; then ko "$1: the injected failure did not abort the run (exit $CUT_RC)"
    elif [ "$CUT_UNCHANGED" = 0 ]; then ko "$1: the surrounding repository CHANGED"
    else ok "$1: aborted (exit $CUT_RC), the surrounding repository is unchanged"; fi
}
ncut=0
sites_of() { prop sites "${1:?}"; }
nsites=0
while IFS=$'\t' read -r idx line glob head; do
    [ -n "$idx" ] || continue
    nsites=$((nsites + 1))
    prop cut "$ROOT/$SUT" "$idx" "$T/site.sh" || die "cut site $idx"
    bash -n "$T/site.sh" || die "cut site $idx does not parse"
    kind=cp; pat="*/$glob"; [ "$head" = xdg ] && { kind=mkdir; pat="*/xdg_$glob/*"; }
    run_cut "site $idx (line $line, $head $glob)" "$T/site.sh" "$pat" "$kind" 1
done < <(sites_of "$ROOT/$SUT")
[ "$nsites" -ge 40 ] || ko "sites: only $nsites creator sites were injected (the instrument is blind?)"
# every function that takes a path argument, called with an empty one
nfn=0
for fn in $(prop funcs "$ROOT/$SUT"); do
    nfn=$((nfn + 1))
    prop cutcall "$ROOT/$SUT" "$fn" "$T/fn.sh" || die "cutcall $fn"
    bash -n "$T/fn.sh" || die "cutcall $fn does not parse"
    run_cut "function $fn called with an empty path argument" "$T/fn.sh" "NEVER" cp 0
done
[ "$nfn" -ge 8 ] || ko "functions: only $nfn path-taking functions were called (the instrument is blind?)"
# the injection finds a creator that lost its handler where the spelling check never looked, and the stray commit that follows
# (the incident): the same run on a mutant whose m5 site has no handler MUST change the repository (it may abort later)
cp "$ROOT/$SUT" "$T/m5mut.sh" && sed -i 's|^F="$(clone m5)" \|\| exit 2$|F="$(clone m5)"|' "$T/m5mut.sh" || die "m5 mutant"
cmp -s "$ROOT/$SUT" "$T/m5mut.sh" && die "m5 mutant changed nothing"
ridx=""
while IFS=$'\t' read -r idx line glob head; do [ "$glob" = m5 ] && ridx="$idx"; done < <(sites_of "$T/m5mut.sh")
[ -n "$ridx" ] || die "m5 mutant: no m5 site"
prop cut "$T/m5mut.sh" "$ridx" "$T/site.sh" 3 || die "cut m5 mutant"
run_cut_raw "m5 mutant (no handler)" "$T/site.sh" "*/m5" cp 1
if [ "$CUT_UNCHANGED" = 0 ]; then ok "m5 mutant: the injection run sees the missing handler (the stray commit CHANGED the surrounding repository, as in the incident)"
else ko "m5 mutant survived the injection run (exit $CUT_RC, unchanged=$CUT_UNCHANGED) — $(tail -n 4 "$T/cut${ncut}.log" | tr '\n' ' ')"; fi

# ---- the real script ----------------------------------------------------------------------------
n=0
for case in "F1 out" "F2 out" "F1 in" "F2 in" "F2 rel"; do
    read -r inj where <<<"$case"; n=$((n + 1)); D="$T/real$n"; label="$inj TMPDIR=$where"
    surrounding "$D"
    if [ "$n" != 1 ] && [ "$inj" = F1 ]; then trim "$D/$SUT" && g "$D" commit -q -m trim -- "$SUT" || die "trim $D"; fi
    drive "$D" "$inj" "$where"
    unchanged "$label" "$D"
    if [ "$RC" = 2 ]; then ok "$label: setup failure (exit 2)"; else ko "$label: exit $RC, want 2 — $(tail -n 3 "$D.log" | tr '\n' ' ')"; fi
    reached "$label" "$D"
done

# ---- one layer at a time, and the controls -------------------------------------------------------
prepare() { # <dir> <keep> <F1|F2>: surrounding repository holding a variant of the script, committed
    surrounding "${1:?}"
    local rc=0 why
    why="$(variant "$1/$SUT" "$2")" || rc=$?
    [ "$rc" = 0 ] || { [ "$rc" = 3 ] && { ko "layers '$2': $why in the script"; return 1; }; die "build variant '$2'"; }
    if [ "${3:?}" = F1 ]; then trim "$1/$SUT" || die "trim '$2'"; fi
    g "$1" diff --quiet || g "$1" commit -q -m variant -- "$SUT" || die "commit variant '$2'"
}
for keep in A B DE; do
    for inj in F1 F2; do
        D="$T/only_${keep}_$inj"; label="layer $keep alone, $inj"
        prepare "$D" "$keep" "$inj" || continue
        drive "$D" "$inj" in; unchanged "$label" "$D"; reached "$label" "$D"
    done
done
for keep in "" D E; do
    D="$T/control_${keep:-none}"; label="control '${keep:-no layer}'"
    prepare "$D" "$keep" F2 || continue
    drive "$D" F2 in 45 poll   # unprotected, the script goes on after the commit: stop it as soon as HEAD moved (45 s at most)
    if [ "$AFTER" != "$BEFORE" ]; then ok "$label: the surrounding repository is changed (the assertion sees it)"
    else ko "$label: the repository is unchanged, so the cases above prove nothing"; fi
done

echo "[fixture-failure-isolation] passed=$pass failed=$fail"
[ "$fail" = 0 ]
