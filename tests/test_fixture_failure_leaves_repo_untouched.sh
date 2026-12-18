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
#   The script text is checked by PROPERTY, not by spelling (scripts/validation/fixture_site_property.py derives the
#   fixture-creating functions and the guarded helpers from the text), and the property is then executed: for every
#   creator substitution site a truncated copy is run with that creator made to fail and the run must REACH that failure
#   (its marker is in the log), and for every function that takes a path argument one call with an empty argument is run
#   with only the guards of the functions themselves left, which must refuse with its own message. Each MUST abort and
#   leave the surrounding repository unchanged.
#   Round 6 closes the SINKS instead of chasing the sources (rounds 3 to 5 each lost to a new spelling of a fixture creator):
#     * the script under test runs git, cd and pushd ONLY inside four guarded helpers (gitc, ginit, cdt and fixdir itself) and
#       every other command it runs is a builtin, a function of its own or on a closed list; the checker flags anything else
#       (a raw git, cd or pushd in any position, a shell that reads a command string, a command off the list, a GIT_* variable
#       that redirects git, a second assignment of the scratch dir T);
#     * every helper calls fixdir before its sink, and fixdir refuses an empty path, a path that does not resolve (symlinks
#       followed) to the scratch dir or below it, and for git a repository whose top level is not there (layer G);
#     * layer G is proven ALONE (A, B, D and E stripped): every creator site is cut with its creator made to fail, and every
#       reviewer-found hidden creator (a creator the analysis never lists) is made to fail too; the caller's repository must stay
#       unchanged. A mutant that reaches git or cd with a raw spelling is refused by the checker AND shown to change the
#       repository when the checker is not there (the control that proves the rule is needed).
#   What this test is, stated plainly (round 7 rewrite after review S1):
#     * It is a SECONDARY test of the in-script tripwires: the empty-argument guards (A), the substitution checks (B), the
#       cd-away and git ceiling (D, E), the fixdir sink check (G) and the lexical checker. Each is shown to catch the
#       creator failures and listed hidden-creator forms below, one layer alone, with layer C (containment) stripped.
#     * It proves NOTHING about "any spelling". The checker reads text; review S1 ran git with sed `e`, env -S, bash
#       /dev/stdin, bash /dev/fd/0, python posix_spawnp, a readonly CDPATH and a git argument after the first, and the checker
#       and fixdir passed all of them. A list of spellings never converges; do not read this file as a safety proof.
#     * The PRIMARY proof is tests/test_fixture_containment.sh: the script runs in a minimal-bind bubblewrap sandbox (empty root, read-only /usr and /etc), and every
#       mutant (reviewer's and ours, whatever its spelling) is judged by observing the caller from outside before and after.
#     * The census (static set of creator calls against a run log) covers the creator FUNCTIONS only, not sinks, not interpreters.
#     * The git, cd and pushd of THIS test file and of the checker are not covered: they take `${1:?}` arguments inside a
#       mktemp sandbox only.
# Usage: bash tests/test_fixture_failure_leaves_repo_untouched.sh
# Exit codes: 0 pass, 1 fail, 2 setup failure.
# Dependencies: bash, git, python3, sha256sum, mktemp, timeout, bwrap (layer C of the script under test).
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
             scripts/full_suite/run_full_suite.py scripts/lib/safe_rm.sh scripts/lib/protected_paths.list scripts/lib/fixture_contain.sh; do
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
# (A B C D E G; C = the sandbox, which none of the proofs of the OTHER layers may have, or they would prove the sandbox); exit 3 when a layer to be KEPT is not there to begin with.
variant() {
    python3 -I - "${1:?}" "${2-}" <<'PY'
import re, sys
p, keep = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf-8").read()
layers = {
    "A": (r'\[ -n "\$\{1:-\}" \] \|\| setup_bug "[^"\n]*"; ', ""),
    "B": (r'(="\$\((?:clone|rm_fixture|xdg)\b[^()\n]*\)") \|\| exit 2', r"\1"),
    "D": (r'(?m)^cdt "\$\{T:\?\}" \|\| .*$', ":"),
    "E": (r'(?m)^export GIT_CEILING_DIRECTORIES=.*$', ":"),
    "G": (r'fixdir "[^"\n]*" (?:repo|path) \|\| setup_bug "[^"\n]*"(?:; |\n[ \t]*)', ""),
    "C": (r'(?ms)^# ---- layer C:.*?^# ---- end layer C ----\n', lambda m: ":\n" * m.group(0).count("\n")),   # the sandbox of scripts/lib/fixture_contain.sh; line numbers are kept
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
    (cd "$d" && PATH="$path" TMPDIR="$tmp" exec timeout -k 10 "${4:-$WHOLEB}" bash "$SUT" --quiet) >"$d.log" 2>&1 &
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
stripc() { # <file>: layer C removed, every line of its block kept as `:` so that line numbers stay equal
    python3 -I - "${1:?}" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
n = re.sub(r'(?ms)^# ---- layer C:.*?^# ---- end layer C ----\n', lambda m: ":\n" * m.group(0).count("\n"), s)
if n == s:
    print("layer C block not found"); sys.exit(3)
open(p, "w", encoding="utf-8").write(n)
PY
}
[ -f "$PROP" ] || die "missing $PROP"
out="$(prop check "$ROOT/$SUT")" && ok "property: every creator substitution is checked, every path argument and fixture path is guarded" || ko "property: $out"
# Mutants of the script text. The first block is sed (the author's, round-3 reviewer R8b R9b R10b, and own); the second block are
# the round-4 reviewer's call-site escape forms and own members of the same class, each an exact replacement `old@@new`
# (<NL> is a newline); every one MUST be detected by the property check.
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
s|fixdir "${1:-}" path \|\| setup_bug "fingerprint: [^"]*"; ||
s|^commit() {|newfix() { mkdir -p "$1/x"; }\ncommit() {|
MUTANTS
mutate_exact() { # <label> <old> <new>
    local file="$T/mx$((++m)).sh"
    cp "$ROOT/$SUT" "$file" || die "copy mutant"
    python3 -I - "$file" "$2" "$3" <<'PY' || die "mutant '$1' does not apply exactly once"
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3].replace("<NL>", "\n")
s = open(p, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY
    bash -n "$file" || die "mutant '$1' does not parse"
    if prop check "$file" >/dev/null; then ko "property mutant '$1' survived"; else ok "property mutant '$1' is detected"; fi
}
while IFS= read -r row; do
    [ -n "$row" ] || continue
    label="${row%%@@*}"; rest="${row#*@@}"; mutate_exact "$label" "${rest%%@@*}" "${rest#*@@}"
done <<'MUTANTS2'
alias@@F="$(clone w5)" || exit 2;@@shopt -s expand_aliases; alias cl=clone; F="$(cl w5)";
eval@@F="$(clone w6)" || exit 2;@@eval 'F="$(clone w6)"';
source@@F="$(clone w4)" || exit 2;@@printf 'clonex() { clone "$@"; }<NL>' >"$T/extra.sh"; . "$T/extra.sh"; F="$(clonex w4)";
backslash command word@@F="$(clone w3)" || exit 2;@@F="$(\clone w3)";
single-quoted command word@@F="$(clone w2)" || exit 2;@@F="$('clone' w2)";
double-quoted command word@@F="$(clone w1)" || exit 2;@@F="$("clone" w1)";
brace group in the substitution@@F="$(clone m2)" || exit 2;@@F="$( { clone m2; } )";
subshell in the substitution@@F="$(clone m3)" || exit 2;@@F="$( (clone m3) )";
variable-held command word@@F="$(clone d3)" || exit 2;@@mk=clone; F="$($mk d3)";
new variable plus raw git (reviewer A10)@@F="$(clone m1)" || exit 2;@@G="$(\clone m1)"; git -C "$G" add -A; F="$G";
read from a process substitution (A11)@@F="$(clone m1)" || exit 2;@@read -r G < <(clone m1); git -C "$G" add -A; F="$G";
line continuation before the name (A19)@@F="$(clone w3)" || exit 2;@@F="$(\<NL>  clone w3)";
backtick substitution@@F="$(clone w4)" || exit 2;@@F=`clone w4`;
here-string read@@F="$(clone m1)" || exit 2;@@read -r G <<<"$(clone m1)"; git -C "$G" add -A; F="$G";
command clone@@F="$(clone w5)" || exit 2;@@F="$(command clone w5)";
builtin clone@@F="$(clone w6)" || exit 2;@@F="$(builtin clone w6)";
parameter default@@F="$(clone m2)" || exit 2;@@F="${NOPE:-$(clone m2)}";
array element@@F="$(clone m3)" || exit 2;@@F=($(clone m3)); F="${F[0]}";
trap string@@F="$(clone d1)" || exit 2;@@trap 'F="$(clone d1)"' EXIT; F="$T/d1";
bash -c@@F="$(clone d2)" || exit 2;@@bash -c 'F="$(clone d2)"'; F="$T/d2";
unquoted heredoc body@@F="$(clone d3)" || exit 2;@@cat >"$T/hd" <<EOT<NL>$(clone d3)<NL>EOT<NL>F="$T/d3";
arithmetic body@@F="$(clone d4)" || exit 2;@@F="$T/d4"; : $(( $(clone d4) ));
printf -v@@F="$(clone m6)" || exit 2;@@printf -v F '%s' "$(clone m6)";
nameref@@F="$(clone b1)" || exit 2;@@declare -n F=Z; Z="$(clone b1)";
export -f@@F="$(clone m7)" || exit 2;@@export -f clone; F="$(clone m7)" || exit 2;
function defined twice@@clone() { # <name>: a fresh copy@@clone() { :; }<NL>clone() { # <name>: a fresh copy
function shadows cd@@pass=0; fail=0; runs=0; leak=""@@cd() { builtin cd "$@"; }<NL>pass=0; fail=0; runs=0; leak=""
function nested in if@@F="$(clone w1)" || exit 2;@@if true; then newclone() { cp -a "$BASE" "$T/$1"; }; fi; F="$(clone w1)" || exit 2;
function spelled name ()@@ginit() {@@ginit () {
function keyword@@ginit() {@@function ginit {
creator by cp -r@@F="$(clone w5)" || exit 2;@@newfix2() { cp -r "$BASE" "$T/$1" && printf '%s' "$T/$1"; }<NL>F="$(newfix2 w5)";
creator by git clone@@F="$(clone w6)" || exit 2;@@gclone() { git clone -q "$BASE" "$T/$1" && printf '%s' "$T/$1"; }<NL>F="$(gclone w6)";
handler echo only (A18)@@F="$(clone m4)" || exit 2;@@F="$(clone m4)" || { echo "clone m4 failed"; };
handler return at top level (A17)@@F="$(clone m3)" || exit 2;@@F="$(clone m3)" || return 1;
handler exit of a variable (A16)@@F="$(clone m6)" || exit 2;@@F="$(clone m6)" || exit "$pass";
handler colon@@F="$(clone m2)" || exit 2;@@F="$(clone m2)" || :;
handler backgrounded@@F="$(clone m5)" || exit 2@@F="$(clone m5)" || exit 2 &
status of the last command (clone then true)@@F="$(clone w3)" || exit 2;@@F="$(clone w3; true)" || exit 2;
creator hidden behind a first command@@F="$(clone w4)" || exit 2;@@F="$(true; clone w4)" || exit 2;
assignment in a pipeline stage@@F="$(clone w5)" || exit 2;@@: | F="$(clone w5)" || exit 2;
assignment in a subshell@@F="$(clone w6)" || exit 2;@@( F="$(clone w6)" || exit 2 ); F="$T/w6";
assignment in a backgrounded group@@F="$(clone m2)" || exit 2;@@{ F="$(clone m2)" || exit 2; } & wait; F="$T/m2";
pipefail off@@set -u -o pipefail@@set -u
pipefail switched off later@@pass=0; fail=0; runs=0; leak=""@@set +o pipefail; pass=0; fail=0; runs=0; leak=""
path variable from a non-creator source@@F="$(clone m5)" || exit 2@@G="$(printf '%s' "$T/m5x")"; git -C "$G" add -A; F="$(clone m5)" || exit 2
path variable from read@@F="$(clone d1)" || exit 2;@@read -r G </dev/null; git -C "$G" status >/dev/null; F="$(clone d1)" || exit 2;
path variable redirect target@@F="$(clone d2)" || exit 2;@@G="$ZZ"; : >"$G/zzz"; F="$(clone d2)" || exit 2;
path variable rm target@@F="$(clone d3)" || exit 2;@@G="$ZZ"; rm -rf "$G"; F="$(clone d3)" || exit 2;
path variable cd target@@F="$(clone d4)" || exit 2;@@G="$ZZ"; cd "$G"; F="$(clone d4)" || exit 2;
path variable unquoted git -C@@F="$(clone m7)" || exit 2;@@G="$ZZ"; git -C $G add -A; F="$(clone m7)" || exit 2;
path variable copied from a creator result@@F="$(clone m7)" || exit 2;@@F="$(clone m7)" || exit 2; H="$F"; git -C "$H" add -A;
reviewer d5 mutant A5d5@@F="$(clone d5)" || exit 2;@@F="$(\clone d5)";
reviewer d5 mutant A10d5b@@F="$(clone d5)" || exit 2;@@G="$(\clone d5)"; git -C "$G" add -A; git -C "$G" -c user.email=a@b -c user.name=t commit -q -m d5;
set -a@@F="$(clone w5)" || exit 2;@@set -a; F="$(clone w5)" || exit 2;
unset -f clone@@F="$(clone w5)" || exit 2;@@unset -f clone; F="$(clone w5)" || exit 2;
unset -n@@F="$(clone w5)" || exit 2;@@unset -n F; F="$(clone w5)" || exit 2;
expand_aliases alone@@F="$(clone w5)" || exit 2;@@shopt -s expand_aliases; F="$(clone w5)" || exit 2;
here-string then escape@@F="$(clone w5)" || exit 2;@@: <<<EOT; F="$(\clone w5)";
raw git@@F="$(clone w5)" || exit 2;@@git -C "$T" status >/dev/null; F="$(clone w5)" || exit 2;
raw cd@@F="$(clone w5)" || exit 2;@@cd "$T"; F="$(clone w5)" || exit 2;
raw pushd@@F="$(clone w5)" || exit 2;@@pushd "$T" >/dev/null; F="$(clone w5)" || exit 2;
GIT_DIR set@@F="$(clone w5)" || exit 2;@@export GIT_DIR=/nonexistent; F="$(clone w5)" || exit 2;
T reassigned@@F="$(clone w5)" || exit 2;@@T=/nonexistent; F="$(clone w5)" || exit 2;
env git@@F="$(clone w5)" || exit 2;@@env git status >/dev/null; F="$(clone w5)" || exit 2;
timeout git@@F="$(clone w5)" || exit 2;@@timeout 5 git status >/dev/null; F="$(clone w5)" || exit 2;
exec git@@F="$(clone w5)" || exit 2;@@exec git status; F="$(clone w5)" || exit 2;
indirect expansion@@F="$(clone w5)" || exit 2;@@H=git; ${!H} status; F="$(clone w5)" || exit 2;
prompt transform@@F="$(clone w5)" || exit 2;@@X='\$(git status)'; : "${X@P}"; F="$(clone w5)" || exit 2;
mapfile -C@@F="$(clone w5)" || exit 2;@@mapfile -C clone -c 1 -t X < /dev/null; F="$(clone w5)" || exit 2;
bash -s here-string@@F="$(clone w5)" || exit 2;@@bash -s <<<'git status'; F="$(clone w5)" || exit 2;
xargs sh -c@@F="$(clone w5)" || exit 2;@@echo x | xargs sh -c 'git status'; F="$(clone w5)" || exit 2;
command_not_found_handle@@F="$(clone w5)" || exit 2;@@command_not_found_handle() { git status; }; F="$(clone w5)" || exit 2;
PS4@@F="$(clone w5)" || exit 2;@@PS4='$(git status)'; F="$(clone w5)" || exit 2;
handler in a pipeline@@F="$(clone w5)" || exit 2;@@F="$(clone w5)" || exit 2 | cat;
handler in a subshell@@F="$(clone w5)" || exit 2;@@F="$(clone w5)" || ( exit 2 );
handler group in a pipeline@@F="$(clone w5)" || exit 2;@@F="$(clone w5)" || { exit 2; } | cat;
find -exec@@F="$(clone w5)" || exit 2;@@find "$T" -maxdepth 0 -exec git status \; ; F="$(clone w5)" || exit 2;
python subprocess@@F="$(clone w5)" || exit 2;@@python3 -I -c 'import subprocess' ; F="$(clone w5)" || exit 2;
gitc without fixdir@@fixdir "${1:-}" repo || setup_bug "gitc: '$1' is not inside a repository under the scratch dir"; @@
ginit without fixdir@@fixdir "${1:-}" path || setup_bug "ginit: '$1' is not under the scratch dir"; @@
runner without fixdir@@fixdir "${1:-}" path || setup_bug "runner: '$1' is not under the scratch dir"; @@
cdt without fixdir@@fixdir "${1:-}" path || setup_bug "cdt: '$1' is not under the scratch dir"; @@
ixstate without fixdir@@fixdir "$d" path || setup_bug "ixstate: '$d' is not under the scratch dir"; @@
genv without fixdir@@ fixdir "$r" path || setup_bug "genv: '$r' is not under the scratch dir"@@
gate without fixdir@@fixdir "${1:-}" path || setup_bug "gate: '${1:-}' is empty or not under the scratch dir"@@:
arithmetic subscript@@F="$(clone w5)" || exit 2;@@F=$((a[$(clone w5)]));
let with a subscript@@F="$(clone w5)" || exit 2;@@let "F=a[$(clone w5)]";
[[ -v ]] subscript@@F="$(clone w5)" || exit 2;@@[[ -v a[$(clone w5)] ]]; F="";
declare -i@@F="$(clone w5)" || exit 2;@@declare -i F="$(clone w5)";
MUTANTS2
[ "$m" -ge 70 ] || ko "mutants: only $m mutants were run"

# ---- the property, executed ----------------------------------------------------------------------
# run_cut <label> <script-text-file> <glob> <cp|mkdir> <1|0>: the file replaces the script in a fresh surrounding
# repository (with 1 the layers other than the checks of the sites are stripped, so only what the property demands
# protects), the creator named by <glob> made to fail, and the run MUST abort (a non-zero exit that is not a timeout)
# and leave the repository unchanged.
mkdir -p "$T/shimcut" || die shimcut
printf '#!/usr/bin/env bash\n# fails a cp, mkdir, ln or python3 that names $CUT_GLOB (CUT_KIND=cp|mkdir|ln|python3)\nme="${0##*/}"\nif [ "$me" = "${CUT_KIND:-}" ]; then for a in "$@"; do case "$a" in $CUT_GLOB) echo "%s refused (injected)" >&2; exit 1 ;; esac; done; fi\nexec "$(PATH="${CUT_REALPATH:?}" command -v "$me")" "$@"\n' "cut" >"$T/shimcut/cp"
chmod +x "$T/shimcut/cp" && ln -sf cp "$T/shimcut/mkdir" && ln -sf cp "$T/shimcut/ln" && ln -sf cp "$T/shimcut/python3" || die "shimcut"
run_cut_raw() { # sets CUT_RC, CUT_UNCHANGED, CUT_LOG and CUT_LAYER_MISSING; strip: 0 no layer stripped, 1 only layer B kept, 2 only the guards (A) kept, 3 only the sink guard (G) kept
    local label="${1:?}" file="${2:?}" glob="${3:?}" kind="${4:?}" strip="${5:?}" D="$T/cut$((++ncut))" rc=0 keep=B vrc=0
    CUT_LAYER_MISSING=0; CUT_LOG="$D.log"
    surrounding "$D"
    cp "$file" "$D/$SUT" || die "place $label"
    [ "$strip" != 2 ] || keep=A
    [ "$strip" != 3 ] || keep=G
    if [ "$strip" != 0 ]; then variant "$D/$SUT" "$keep" >/dev/null || vrc=$?; fi
    case "$vrc" in 0) ;; 3) CUT_LAYER_MISSING=1; CUT_RC=0; CUT_UNCHANGED=1; return 0 ;; *) die "variant $label" ;; esac
    g "$D" commit -q -m cut -- "$SUT" || die "commit $label"
    mkdir -p "$D/tmpdir" || die tmp
    printf 'caller work in progress\n' >"$D/wip_caller_change.txt" || die "wip $D"   # the stray git add -A and commit of the incident would take it
    BEFORE="$(state "$D")" || die "state $D"
    (cd "$D" && realpath_="$PATH" && PATH="$T/shimcut:$PATH" CUT_REALPATH="$realpath_" CUT_KIND="$kind" CUT_GLOB="$glob" TMPDIR="$D/tmpdir" timeout -k 10 "${CUTBUD:-$CUTB}" bash "$SUT" --quiet) >"$D.log" 2>&1 || rc=$?
    case "$rc" in 124 | 137 | 143) rm -rf -- "${D:?}/tmpdir" && mkdir -p "${D:?}/tmpdir" || die "clean $D" ;; esac
    AFTER="$(state "$D")" || die "state $D"
    CUT_RC="$rc"; CUT_UNCHANGED=1; [ "$AFTER" = "$BEFORE" ] || CUT_UNCHANGED=0
}
cut_aborted() { [ "$CUT_RC" != 0 ] && [ "$CUT_RC" != 124 ] && [ "$CUT_RC" != 137 ]; }
# run_cut <label> <file> <glob> <cp|mkdir> <0|1|2> <marker (an extended regular expression the log MUST contain)>: the run must abort,
# must REACH the injected failure (a run that died earlier for another reason proves nothing about this site) and leave the
# surrounding repository unchanged.
run_cut() {
    run_cut_raw "${@:1:5}"
    if [ "$CUT_LAYER_MISSING" = 1 ]; then ko "$1: a protection layer the run needs is missing in the copy"
    elif ! cut_aborted; then ko "$1: the injected failure did not abort the run (exit $CUT_RC)"
    elif ! grep -qE -- "${6:?}" "$CUT_LOG"; then ko "$1: aborted (exit $CUT_RC) WITHOUT reaching the injected failure (the log lacks '$6'): $(tail -n 2 "$CUT_LOG" | tr '\n' ' ')"
    elif [ "$CUT_UNCHANGED" = 0 ]; then ko "$1: the surrounding repository CHANGED"
    else ok "$1: aborted (exit $CUT_RC) at the injected failure, the surrounding repository is unchanged"; fi
}
ncut=0
# budgets are scaled from one measured calibration run of a cut (never a fixed number of seconds, §11.4.50): CUTB for a cut, WHOLEB for the whole script
CUTB=600; WHOLEB=3000
prop cut "$ROOT/$SUT" 0 "$T/cal.sh" || die "calibration cut"
cal0=$(date +%s); run_cut_raw calibration "$T/cal.sh" "*/never" cp 3; cal1=$(date +%s)
CALT=$((cal1 - cal0)); [ "$CALT" -ge 1 ] || CALT=1
CUTB=$((CALT * 15)); [ "$CUTB" -ge 120 ] || CUTB=120
WHOLEB=$((CALT * 100)); [ "$WHOLEB" -ge 1500 ] || WHOLEB=1500
sites_of() { prop sites "${1:?}"; }
nsites=0
while IFS=$'\t' read -r idx line glob head; do
    [ -n "$idx" ] || continue
    nsites=$((nsites + 1))
    prop cut "$ROOT/$SUT" "$idx" "$T/site.sh" || die "cut site $idx"
    bash -n "$T/site.sh" || die "cut site $idx does not parse"
    kind=cp; pat="*/$glob"; [ "$head" = xdg ] && { kind=mkdir; pat="*/xdg_$glob/*"; }
    run_cut "site $idx (line $line, $head $glob)" "$T/site.sh" "$pat" "$kind" 1 "cut refused \\(injected\\)"
done < <(sites_of "$ROOT/$SUT")
[ "$nsites" -gt 0 ] || ko "sites: no creator site was injected (the instrument is blind)"
# run_cut_g <label> <file> <glob> <kind>: with ONLY the sink guard (layer G) left, a failed creator leaves an empty path that no git, cd,
# gate or runner call may act on: the run need not abort (a use of the empty path that is no sink is the business of the other
# layers), but the injected failure MUST be reached and the surrounding repository MUST be unchanged.
run_cut_g() {
    run_cut_raw "$1" "$2" "$3" "$4" 3
    if [ "$CUT_LAYER_MISSING" = 1 ]; then ko "$1: the sink guard the run needs is missing in the copy"
    elif [ "$CUT_RC" = 124 ] || [ "$CUT_RC" = 137 ]; then ko "$1: the run timed out"
    elif ! grep -qE -- "refused \\(injected\\)" "$CUT_LOG"; then ko "$1: the injected failure was not reached — $(tail -n 3 "$CUT_LOG" | tr '\n' ' ')"
    elif [ "$CUT_UNCHANGED" = 0 ]; then ko "$1: the surrounding repository CHANGED (exit $CUT_RC)"
    else ok "$1: the injected failure was reached (exit $CUT_RC) and the surrounding repository is unchanged"; fi
}
# the same sites with ONLY the sink guard (layer G) left: no handler (B), no empty-argument guard (A), no cd (D), no ceiling (E).
# The failed fixture leaves an empty path; every helper that would act on it must refuse it.
nsites3=0
while IFS=$'\t' read -r idx line glob head; do
    [ -n "$idx" ] || continue
    nsites3=$((nsites3 + 1))
    prop cut "$ROOT/$SUT" "$idx" "$T/site.sh" || die "cut site $idx"
    bash -n "$T/site.sh" || die "cut site $idx does not parse"
    kind=cp; pat="*/$glob"; [ "$head" = xdg ] && { kind=mkdir; pat="*/xdg_$glob/*"; }
    run_cut_g "site $idx (line $line, $head $glob), layer G alone" "$T/site.sh" "$pat" "$kind"
done < <(sites_of "$ROOT/$SUT")
[ "$nsites3" = "$nsites" ] || ko "sites: layer G alone ran $nsites3 sites, the other legs $nsites"
# every function that takes a path argument, called with an empty one
nfn=0
for fn in $(prop funcs "$ROOT/$SUT"); do
    nfn=$((nfn + 1))
    prop cutcall "$ROOT/$SUT" "$fn" "$T/fn.sh" || die "cutcall $fn"
    bash -n "$T/fn.sh" || die "cutcall $fn does not parse"
    run_cut "function $fn called with an empty path argument" "$T/fn.sh" "NEVER" cp 2 "empty fixture directory|parameter null or not set|empty directory"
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

# the function leg sees a removed guard: with the empty-argument guard of gitc taken out, `gitc "" a b c d` no longer refuses with
# its own message (git only complains about the command `a`), so the leg MUST report that the refusal was not reached
cp "$ROOT/$SUT" "$T/nogitcguard.sh" && sed -i 's|^gitc() { \[ -n "${1:-}" \] \|\| setup_bug "[^"]*"; |gitc() { |' "$T/nogitcguard.sh" || die "gitc mutant"
cmp -s "$ROOT/$SUT" "$T/nogitcguard.sh" && die "gitc mutant changed nothing"
prop cutcall "$T/nogitcguard.sh" gitc "$T/fn.sh" || die "cutcall gitc mutant"
run_cut_raw "gitc without its guard" "$T/fn.sh" "NEVER" cp 2
if [ "$CUT_LAYER_MISSING" = 0 ] && ! grep -qE -- "empty fixture directory|parameter null or not set|empty directory" "$CUT_LOG"; then ok "function leg: with the guard of gitc removed the refusal is not reached (the leg reports it)"
else ko "function leg: a gitc without its empty-argument guard still looked guarded (exit $CUT_RC)"; fi

# ---- creators the analysis does not see, run: the sink guard (layer G) alone must still hold ---------------
# The first hidden-creator mutants of the review (one anchor line replaced by a creator spelled so that no text analysis is relied on)
# are applied to the script; each runs with ONLY the sink guard left (no handler, no empty-argument guard, no cd, no ceiling) and the
# creator made to fail, so the path variable is empty. A mutant that reaches git or cd only by a raw spelling must instead CHANGE the
# surrounding repository (the incident), and the property check must refuse it. Columns: label, anchor, replacement, glob, shim kind,
# static (detected|behaviour-only), expectation (unchanged|CHANGED).
A5='F="$(clone d5)" || exit 2;'
while IFS= read -r row; do
    [ -n "$row" ] || continue
    IFS=$'\t' read -r label new glob kind static expect <<<"${row//\~\~/$'\t'}"
    new="${new//<NL>/$'\n'}"; new="${new//<Q>/\'}"
    cp "$ROOT/$SUT" "$T/hc.sh" || die "copy hidden-creator mutant"
    python3 -I - "$T/hc.sh" "$A5" "$new" <<'PY' || die "hidden-creator mutant '$label' does not apply exactly once"
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY
    bash -n "$T/hc.sh" || die "hidden-creator mutant '$label' does not parse"
    if prop check "$T/hc.sh" >/dev/null; then
        [ "$static" = behaviour-only ] && ok "hidden creator '$label': not seen by the property check (stated), the run decides" || ko "hidden creator '$label': the property check accepted it"
    else
        [ "$static" = detected ] && ok "hidden creator '$label': refused by the property check" || ko "hidden creator '$label': refused by the property check although recorded as behaviour-only"
    fi
    # a cut at the d5 site where there is one (the whole script needs minutes under load, round 7 S1-5); where the mutant leaves no site
    # (command_not_found_handle) the whole script runs under the scaled whole-script budget
    if prop cutd5 "$T/hc.sh" "$T/hc_cut.sh" >/dev/null; then hcf="$T/hc_cut.sh"; hcb="$CUTB"; else hcf="$T/hc.sh"; hcb="$WHOLEB"; fi
    if [ "$expect" = unchanged ]; then
        CUTBUD="$hcb" run_cut_g "hidden creator '$label', layer G alone" "$hcf" "$glob" "$kind"
    else
        CUTBUD="$hcb" run_cut_raw "hidden creator '$label'" "$hcf" "$glob" "$kind" 3
        if [ "$CUT_LAYER_MISSING" = 0 ] && [ "$CUT_UNCHANGED" = 0 ]; then ok "hidden creator '$label': a raw git on the empty path CHANGED the surrounding repository (the incident), as recorded"
        else ko "hidden creator '$label': expected the incident (unchanged=$CUT_UNCHANGED missing=$CUT_LAYER_MISSING)"; fi
    fi
done <<'HIDDEN'
c inline cp -a~~F="$(cp -a "$BASE" "$T/d5c" && printf %s "$T/d5c")";~~*/d5c~~cp~~behaviour-only~~unchanged
d python shutil.copytree~~F="$(python3 -I -c <Q>import shutil,sys; shutil.copytree(sys.argv[1], sys.argv[2])<Q> "$BASE" "$T/d5y" && printf %s "$T/d5y")";~~*/d5y~~python3~~detected~~unchanged
d2 python os.makedirs~~F="$(python3 -I -c <Q>import os,sys; os.makedirs(sys.argv[1])<Q> "$T/d5z" && printf %s "$T/d5z")";~~*/d5z~~python3~~behaviour-only~~unchanged
u cd then indirect git~~cd "$ROOT"; GX=git; H=GX; F="$(\clone d5)"; ${!H} -C "$F" add -A; ${!H} -C "$F" -c user.email=a@b -c user.name=t commit -q -m d5;~~*/d5~~cp~~detected~~CHANGED
g indirect git without cd~~GX=git; H=GX; F="$(\clone d5)"; ${!H} -C "$F" add -A; ${!H} -C "$F" -c user.email=a@b -c user.name=t commit -q -m d5;~~*/d5~~cp~~detected~~CHANGED
a2 prompt transform~~X=<Q>$(clone d5p)<Q>; F="${X@P}";~~*/d5p~~cp~~detected~~unchanged
b mapfile -C~~cb() { clone d5m >/dev/null; }; mapfile -C cb -c 1 -t Z < <(echo x); F="${Z[0]:-}";~~*/d5m~~cp~~detected~~unchanged
e bash -s here-string~~F="$(bash -s <<<"cp -a <Q>$BASE<Q> <Q>$T/d5s<Q> && printf %s <Q>$T/d5s<Q>")";~~*/d5s~~cp~~detected~~unchanged
f xargs sh -c~~F="$(printf <Q>%s\0%s\0<Q> "$BASE" "$T/d5x" | xargs -0 sh -c <Q>cp -a "$0" "$1" && printf %s "$1"<Q>)";~~*/d5x~~cp~~detected~~unchanged
o bash -s here-document~~F="$(bash -s <<EOT<NL>cp -a <Q>$BASE<Q> <Q>$T/d5h<Q> && printf %s <Q>$T/d5h<Q><NL>EOT<NL>)";~~*/d5h~~cp~~detected~~unchanged
h command_not_found_handle~~command_not_found_handle() { cp -a "$BASE" "$T/d5n"; }; F="$(nosuchcmd_d5 && printf %s "$T/d5n")";~~*/d5n~~cp~~detected~~unchanged
HIDDEN

# ---- the sink guard fixdir, executed: the body of the real helper, extracted, against paths in and out of the scratch dir ------
# fixdir is the one run-time check every git, cd and gate call passes through, so it is exercised directly (its body is cut out
# of the script text) and each of its checks is removed in turn: a fixdir without one of them MUST be seen by this probe.
fixdir_probe() { # <script-text-file>: 0 when the helper behaves as required
    local f="$1" d="$T/fdp$((++nfdp))" rc=0
    mkdir -p "$d/in/sub" "$d/inx" "$d/out" || die "fdp dirs"
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git init -q "$d" 2>/dev/null || die "fdp outer repo"   # the scratch dir lies inside a repository
    awk '/^fixdir\(\) \{/{p=1} p{print} p&&/^\}/{exit}' "$f" >"$d/fixdir.sh" || die "extract fixdir"
    [ -s "$d/fixdir.sh" ] || die "fixdir body not found"
    local tr; tr="$(realpath -e -- "$d/in")"
    # a repository inside the scratch dir, one outside it, and a link from inside to the outside one
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git init -q "$d/in/repo" 2>/dev/null || die "fdp repo in"
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git init -q "$d/out/repo" 2>/dev/null || die "fdp repo out"
    ln -s "$d/out/repo" "$d/in/link" || die "fdp link"
    ( T="$tr"; . "$d/fixdir.sh"
      fixdir "" path && exit 11                       # empty
      fixdir "$d/out" path && exit 12                 # outside
      fixdir "$d/out/repo" repo && exit 13            # a repository outside
      fixdir "$tr/link" path && exit 14               # a link out of the scratch dir
      fixdir "$tr/link" repo && exit 15
      fixdir "$tr/../out" path && exit 16             # a dot-dot out
      fixdir "${tr}x" path && exit 17                 # a sibling that merely starts with the same characters
      fixdir "$tr" path || exit 21                    # the dir itself
      fixdir "$tr/sub" path || exit 22                # inside
      fixdir "$tr/nonexistent/x" path || exit 23      # not yet created, still inside
      fixdir "$tr/repo" repo || exit 24               # a repository inside
      fixdir "$tr/sub" repo && exit 25                # inside the scratch dir, its repository is the outer one
      exit 0 ) >/dev/null 2>&1 || rc=$?
    return "$rc"
}
nfdp=0
rc=0; fixdir_probe "$ROOT/$SUT" || rc=$?
if [ "$rc" = 0 ]; then ok "fixdir: refuses empty, outside, linked-out and dot-dot paths, accepts inside paths and repositories"; else ko "fixdir: the helper misbehaves (probe step $rc)"; fi
while IFS= read -r row; do
    [ -n "$row" ] || continue
    label="${row%%@@*}"; rest="${row#*@@}"; old="${rest%%@@*}"; new="${rest#*@@}"
    cp "$ROOT/$SUT" "$T/fdm.sh" || die "copy fixdir mutant"
    python3 -I - "$T/fdm.sh" "$old" "$new" <<'PY' || die "fixdir mutant '$label' does not apply exactly once"
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1:
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY
    bash -n "$T/fdm.sh" || die "fixdir mutant '$label' does not parse"
    rc=0; fixdir_probe "$T/fdm.sh" || rc=$?
    if [ "$rc" != 0 ]; then ok "fixdir mutant '$label' is detected (probe step $rc)"
    elif prop check "$T/fdm.sh" >/dev/null; then ko "fixdir mutant '$label' survived"
    else ok "fixdir mutant '$label' is detected by the property check"; fi
done <<'FIXDIRMUT'
no under-scratch-dir check@@    case "$p" in "${T:?}" | "${T:?}"/*) ;; *) return 1 ;; esac@@    :
no symlink resolution@@p="$(realpath -m -- "$1")" || return 1@@p="$1"
no repository check@@    [ "${2:-}" = repo ] || return 0@@    return 0
repository check against the path, not the top level@@    case "$top" in "${T:?}" | "${T:?}"/*) ;; *) return 1 ;; esac@@    return 0
prefix match instead of directory match@@case "$p" in "${T:?}" | "${T:?}"/*) ;; *) return 1 ;; esac@@case "$p" in "${T:?}"*) ;; *) return 1 ;; esac
FIXDIRMUT

# ---- census: the creator calls of ONE unchanged real run must equal the creator calls of the text --------
# Every creator function of an instrumented copy logs `<caller line> <name>`; the run is the real script, unchanged, from the root
# of a surrounding repository (which it must also leave unchanged). The static set and the run-time set must be EQUAL: a call
# the analysis does not see (any spelling) shows as an extra run-time call, a site the run never made as a missing one.
CENSUS="$T/census.log"; : >"$CENSUS" || die "census log"
D="$T/census_repo"
surrounding "$D"
prop instrument "$ROOT/$SUT" "$D/$SUT" || die "instrument"
stripc "$D/$SUT" || die "strip C of the instrumented copy"   # the census log lives outside the scratch dir, which the sandbox would refuse; line numbers are kept
bash -n "$D/$SUT" || die "the instrumented copy does not parse"
g "$D" commit -q -m instrumented -- "$SUT" || die "commit instrumented"
mkdir -p "$D/tmpdir" || die tmp
BEFORE="$(state "$D")" || die "state $D"
RC=0
(cd "$D" && CENSUS_LOG="$CENSUS" TMPDIR="$D/tmpdir" timeout -k 10 "$WHOLEB" bash "$SUT" --quiet) >"$D.log" 2>&1 || RC=$?
AFTER="$(state "$D")" || die "state $D"
if [ "$RC" = 0 ] && grep -qF "MUTATION PAIR VALID" "$D.log"; then ok "census: the unchanged script ran to MUTATION PAIR VALID"; else ko "census: the unchanged script exited $RC — $(tail -n 3 "$D.log" | tr '\n' ' ')"; fi
[ "$AFTER" = "$BEFORE" ] && ok "census: the unchanged run left the surrounding repository unchanged" || ko "census: the unchanged run changed the surrounding repository"
out="$(prop census "$ROOT/$SUT" "$CENSUS")" && ok "census: $out" || ko "census: $out"
# the instrument itself: a log with one site removed, and one with a call the text does not show, must both be refused
head -n -1 "$CENSUS" >"$T/census_missing.log"
if prop census "$ROOT/$SUT" "$T/census_missing.log" >"$T/census_missing.out"; then ko "census control: a run-time log without one site was accepted"
else grep -q "never executed" "$T/census_missing.out" && ok "census control: a site the run never made is reported" || ko "census control: refused for another reason: $(head -n 1 "$T/census_missing.out")"; fi
{ cat "$CENSUS"; echo "999 clone"; } >"$T/census_extra.log"
if prop census "$ROOT/$SUT" "$T/census_extra.log" >"$T/census_extra.out"; then ko "census control: a run-time call at a line that is no call site was accepted"
else grep -q "not a call site" "$T/census_extra.out" && ok "census control: a run-time call the text does not show is reported" || ko "census control: refused for another reason: $(head -n 1 "$T/census_extra.out")"; fi

# a call made twice that the text shows once (a straight call: not in a function, not in a loop) must be reported; a call at a call-site
# line under the wrong creator name must be reported
dup_refused=0; dup_tried=0
while read -r dl dn; do
    dup_tried=$((dup_tried + 1))
    { cat "$CENSUS"; echo "$dl $dn"; } >"$T/census_dup.log"
    prop census "$ROOT/$SUT" "$T/census_dup.log" >"$T/census_dup.out" || dup_refused=$((dup_refused + 1))
done < <(sort -u "$CENSUS")
if [ "$dup_refused" -ge 1 ]; then ok "census control: a straight call run twice is reported ($dup_refused of $dup_tried duplicated lines refused; the rest stand in a loop or a function, where repetition is expected)"
else ko "census control: no duplicated call was ever reported ($dup_tried tried)"; fi
read -r wl wn < <(head -n 1 "$CENSUS")
wrong=ginit; [ "$wn" != ginit ] || wrong=clone
{ sed 1d "$CENSUS"; echo "$wl $wrong"; } >"$T/census_name.log"
if prop census "$ROOT/$SUT" "$T/census_name.log" >"$T/census_name.out"; then ko "census control: a call at a call-site line under another creator name was accepted"
else ok "census control: a call under the wrong creator name is reported"; fi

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
for keep in A B DE G; do
    for inj in F1 F2; do
        D="$T/only_${keep}_$inj"; label="layer $keep alone, $inj"
        prepare "$D" "$keep" "$inj" || continue
        drive "$D" "$inj" in; unchanged "$label" "$D"; reached "$label" "$D"
    done
done
for keep in "" D E; do
    D="$T/control_${keep:-none}"; label="control '${keep:-no layer}'"
    prepare "$D" "$keep" F2 || continue
    drive "$D" F2 in "$CUTB" poll   # unprotected, the script goes on after the commit: stop it as soon as HEAD moved (the scaled cut budget at most)
    if [ "$AFTER" != "$BEFORE" ]; then ok "$label: the surrounding repository is changed (the assertion sees it)"
    else ko "$label: the repository is unchanged, so the cases above prove nothing"; fi
done

echo "[fixture-failure-isolation] passed=$pass failed=$fail"
[ "$fail" = 0 ]
