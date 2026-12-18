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
# Usage: bash tests/test_fixture_failure_leaves_repo_untouched.sh
# Exit codes: 0 pass, 1 fail, 2 setup failure.
# Dependencies: bash, git, python3, sha256sum, mktemp.
set -u -o pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
export LC_ALL=C
while IFS= read -r _v; do unset "$_v"; done < <(git rev-parse --local-env-vars 2>/dev/null)
unset _v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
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
# state: HEAD, refs, index, config, status, worktrees, every directory (empty ones too) and file content
state() {
    g "${1:?}" rev-parse HEAD && g "$1" for-each-ref && g "$1" ls-files -s && g "$1" config --local --list &&
        g "$1" status --porcelain --untracked-files=all && g "$1" worktree list --porcelain &&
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

# structure <file>: the script's own checks, on the text. Prints the problems, exit 1 when there are any.
#   S1 every `X="$(clone|rm_fixture|xdg ...)"` substitution is followed by `|| exit 2`;
#   S2 every call of those three is such a substitution (none escapes S1);
#   S3 gitc, ginit and runner refuse an empty first argument;
#   S4 every use of a fixture path variable inside a path is `${F:?}` / `${f:?}`, never bare.
structure() {
    python3 -I - "${1:?}" <<'PY'
import re, sys
s = open(sys.argv[1], encoding="utf-8").read()
bad = []
subs = list(re.finditer(r'="\$\((?:clone|rm_fixture|xdg)\b[^()\n]*\)"( \|\| exit 2)?', s))
for m in subs:
    if not m.group(1):
        bad.append("S1 no `|| exit 2`: " + s[s.rfind("\n", 0, m.start()) + 1:s.find("\n", m.end())].strip()[:90])
calls = len(re.findall(r'\$\((?:clone|rm_fixture|xdg)\b', s))
if calls != len(subs) or calls < 40:
    bad.append("S2 %d calls, %d checked substitutions" % (calls, len(subs)))
for h in ("gitc", "ginit", "runner"):
    if not re.search(r'(?m)^' + h + r'\(\) \{ \[ -n "\$\{1:-\}" \] \|\| setup_bug ', s):
        bad.append("S3 " + h + " has no empty-argument guard")
for m in re.finditer(r'"\$\{?([Ff])\}?/', s):
    bad.append("S4 bare $%s in a path: %s" % (m.group(1), s[s.rfind("\n", 0, m.start()) + 1:s.find("\n", m.end())].strip()[:90]))
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
}

# drive <dir> <F1|F2> <out|in|rel> [<seconds>]: run the script of <dir> from that repository's root with the failure
# injected and TMPDIR outside it, inside it, or given relative to it; sets RC, BEFORE and MARK
drive() {
    local d="${1:?}" tmp path="$PATH"
    case "${2:?}" in
        F1) break_accept "$d"; MARK="refused (injected)" ;;
        F2) path="$T/shim:$PATH"; MARK="cp refused (injected)" ;;
    esac
    case "${3:?}" in
        out) tmp="$d.tmp"; mkdir -p "$tmp" || die tmp ;;
        in) tmp="$d/tmpdir"; mkdir -p "$tmp" || die tmp ;;
        rel) tmp=reltmp; mkdir -p "$d/$tmp" || die tmp ;;
    esac
    BEFORE="$(state "$d")" || die "state $d"
    RC=0
    (cd "$d" && PATH="$path" TMPDIR="$tmp" timeout -k 10 "${4:-600}" bash "$SUT" --quiet) >"$d.log" 2>&1 || RC=$?
    AFTER="$(state "$d")" || die "state $d"
}
reached() { if grep -qF -- "$MARK" "$2.log"; then ok "$1: the injected failure was reached"; else ko "$1: the log lacks '$MARK'"; fi; }
unchanged() { # <label> <dir>
    if [ "$AFTER" = "$BEFORE" ]; then ok "$1: the surrounding repository is unchanged"
    else ko "$1: the surrounding repository CHANGED: $(g "$2" log --format='%h %s' -3 | tr '\n' ' ')$(diff <(printf '%s\n' "$BEFORE") <(printf '%s\n' "$AFTER") | grep '^[<>]' | head -n 3 | tr '\n' ' ')"; fi
}

# ---- the text of the script: every fixture site checked, and the check proven on mutants -----------
out="$(structure "$ROOT/$SUT")" && ok "structure: every fixture substitution, helper guard and fixture path is guarded" || ko "structure: $out"
m=0
for mut in 's/="\$(clone w5)" || exit 2/="$(clone w5)"/' 's/="\$(rm_fixture rm4ok alice bob)" || exit 2/="$(rm_fixture rm4ok alice bob)"/' \
           's/="\$(xdg a1 attributes \(.*\))" || exit 2/="$(xdg a1 attributes \1)"/' \
           's/^ginit() { \[ -n "\${1:-}" \] || setup_bug "[^"]*"; /ginit() { /' 's/"\${F:?}\/scripts\/helper_notes/"$F\/scripts\/helper_notes/'; do
    m=$((m + 1)); cp "$ROOT/$SUT" "$T/mut$m.sh" || die "copy mutant"
    sed -i "$mut" "$T/mut$m.sh" || die "mutate $m"
    cmp -s "$ROOT/$SUT" "$T/mut$m.sh" && die "mutant $m changed nothing"
    if structure "$T/mut$m.sh" >/dev/null; then ko "structure mutant $m survived"; else ok "structure mutant $m is detected"; fi
done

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
    drive "$D" F2 in 45   # unprotected, the script goes on after the commit: the commit is seconds in, stop it
    if [ "$AFTER" != "$BEFORE" ]; then ok "$label: the surrounding repository is changed (the assertion sees it)"
    else ko "$label: the repository is unchanged, so the cases above prove nothing"; fi
done

echo "[fixture-failure-isolation] passed=$pass failed=$fail"
[ "$fail" = 0 ]
