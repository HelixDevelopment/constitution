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
#     * M   paired mutation: with the guards stripped from a COPY of the script, F1 MUST change the
#           surrounding repository, so the assertion is shown to see the damage.
#   Everything, the mutant included, runs inside a mktemp sandbox repository.
# Usage: bash tests/test_fixture_failure_leaves_repo_untouched.sh
# Exit codes: 0 pass, 1 fail, 2 setup failure.
# Dependencies: bash, git, python3, sha256sum, mktemp.
set -u -o pipefail
export LC_ALL=C
while IFS= read -r _v; do unset "$_v"; done < <(git rev-parse --local-env-vars 2>/dev/null)
unset _v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "${HERE:?}/.." && pwd)" || exit 2
SUT=scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
T="$(mktemp -d)" || exit 2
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
state() {
    g "${1:?}" rev-parse HEAD && g "$1" for-each-ref && g "$1" ls-files -s && g "$1" config --local --list &&
        g "$1" status --porcelain --untracked-files=all && g "$1" worktree list --porcelain &&
        (cd "$1" && find . -path ./.git -prune -o -type f -exec sha256sum {} + | sort)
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
# drive <dir> [<PATH-prefix>]: run the real script from the root of the surrounding repository
drive() {
    local d="${1:?}"
    mkdir -p "$d.tmp" || die "tmp"
    RC=0
    (cd "$d" && PATH="${2:+$2:}$PATH" TMPDIR="$d.tmp" bash "$SUT" --quiet) >"$d.log" 2>&1 || RC=$?
}
check() { # <label> <dir> <state-before> <text the log must carry>
    local after
    after="$(state "$2")" || die "state $2"
    if [ "$after" = "$3" ]; then ok "$1: the surrounding repository is unchanged"
    else ko "$1: the surrounding repository CHANGED: $(g "$2" log --format='%h %s' -3 | tr '\n' ' ')"; fi
    if [ "$RC" = 2 ]; then ok "$1: the script reports a setup failure (exit 2)"; else ko "$1: exit $RC, want 2 — $(tail -n 3 "$2.log" | tr '\n' ' ')"; fi
    if grep -qF -- "$4" "$2.log"; then ok "$1: the injected failure was reached"; else ko "$1: the log lacks '$4'"; fi
}

D="$T/f1"; surrounding "$D"; break_accept "$D"; before="$(state "$D")" || die state
drive "$D"; check "F1 refused acceptance" "$D" "$before" "refused (injected)"

D="$T/f2"; surrounding "$D"; before="$(state "$D")" || die state
mkdir -p "$T/shim" || die shim
printf '#!/usr/bin/env bash\n[[ "${1:-}" != -a || "${*: -1}" != */g1 ]] || { echo "cp refused (injected)" >&2; exit 1; }\nexec "%s" "$@"\n' "$REAL_CP" >"$T/shim/cp"
chmod +x "$T/shim/cp" || die chmod
drive "$D" "$T/shim"; check "F2 failed fixture copy" "$D" "$before" "cp refused (injected)"

D="$T/mutant"; surrounding "$D"; break_accept "$D"
python3 -I - "$D/$SUT" <<'PY' || die "build the mutant"
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s2, a = re.subn(r'(="\$\((?:clone|rm_fixture|xdg)\b[^()]*\)") \|\| exit 2', r"\1", s)
s2, b = re.subn(r': "\$\{1:\?[^}]*\}"; ', "", s2)
s2, d = re.subn(r'(?m)^cd "\$\{T:\?\}" \|\| .*$', ":", s2)
s2, c = re.subn(r"\$\{([A-Za-z_]\w*):\?\}", r"$\1", s2)
if not (a and b and d == 1):
    sys.exit(3)
open(p, "w", encoding="utf-8").write(s2)
PY
g "$D" commit -q -m mutant -- "$SUT" || die "commit mutant"
before="$(state "$D")" || die state
drive "$D"
if [ "$(state "$D")" != "$before" ]; then ok "M paired mutation: without the guards the surrounding repository is changed (the assertion sees it)"
else ko "M paired mutation: the unguarded copy left the repository unchanged, so F1/F2 prove nothing"; fi

echo "[fixture-failure-isolation] passed=$pass failed=$fail"
[ "$fail" = 0 ]
