#!/usr/bin/env bash
# tests/test_full_suite_tree_ident_submodules.sh -- CON-652 regression guard:
# tree_ident must read the per-submodule status of a checkout that HAS
# initialised submodules.
#
# Purpose:
#   `tree_ident` runs `git submodule foreach --recursive --quiet '<cmd>'` to
#   collect the status inside every submodule. `git submodule foreach` takes
#   ONE command string: when the command is passed as two argv entries git
#   hands the second to the child shell as a positional parameter, the command
#   breaks, git exits 128, tree_ident fail-closes to `dirty=unknown` and
#   main() returns PARTIAL-DIRTY-TREE (10). That shape was introduced by a
#   lint rewrite (fce6556f, "behaviour proven unchanged") which wrapped the two
#   implicitly concatenated literals in parentheses INSIDE the argv list, so
#   every checkout with at least one initialised submodule -- including this
#   project's own -- could never reach PASS-FULL and therefore never be a
#   section 11.4.40 full retest. CON-030's end-to-end assertion surfaced it.
#
# Oracle strategy (§11.4.245): DERIVED + SPECIFIED. SPECIFIED -- the runner's
#   own documented contract (PASS-FULL/0 on a clean tree, PARTIAL-DIRTY-TREE/10
#   when the tree state cannot be read). DERIVED -- a mutant engine copy that
#   restores the pre-fix two-argument shape must produce the OTHER verdict, so
#   the assertion is proven to distinguish the two shapes instead of agreeing
#   with whatever the engine happens to do (the mutant is the RED artifact).
#
# Usage:
#   bash tests/test_full_suite_tree_ident_submodules.sh
#   FSR_RUNNER=<path> bash tests/test_full_suite_tree_ident_submodules.sh
#
# Inputs: FSR_RUNNER (runner under test, default scripts/run_full_suite.sh).
# Outputs: `ok`/`FAIL` lines; the last line is `passed=N failed=M`; exit 1 when
#   any check fails, 0 otherwise.
#
# Side-effects: builds a throwaway git fixture under a mktemp dir and removes
#   it through safe_rm_rf (section 11.4.287(B)); nothing outside it is touched.
#
# Dependencies: bash, git, python3, scripts/lib/safe_rm.sh.
# Cross-references: scripts/full_suite/run_full_suite.py (tree_ident),
#   tests/test_run_full_suite.sh (its F1 and CON-030 end-to-end checks reach the
#   same defect), Constitution section 11.4.115 (RED on the broken artifact),
#   section 11.4.199 (the exact reproduction sequence), section 11.4.40 (the
#   retest seam this verdict feeds). Workable item CON-652.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
ENGINE="$(cd "$(dirname "$R")" && pwd)/full_suite/run_full_suite.py"
[ -f "$R" ] || { echo "FATAL: runner not found: $R" >&2; exit 2; }
[ -f "$ENGINE" ] || { echo "FATAL: engine not found: $ENGINE" >&2; exit 2; }
T=$(mktemp -d "${TMPDIR:-/tmp}/tree_ident_subs.XXXXXX") || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
gitc() { git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }

# --- fixture: one repo with ONE initialised submodule -----------------------
# The submodule path deliberately contains no space: the defect is about the
# ARGV SHAPE, not about special characters, so it must reproduce with the most
# ordinary path possible.
sp="$T/fx"; mkdir -p "$sp/tests/a" "$sp/config"
git init -q "$sp/lib" && gitc "$sp/lib" commit -q --allow-empty -m i
git init -q "$sp/root" && gitc "$sp/root" commit -q --allow-empty -m init
mkdir -p "$sp/root/tests/a"
printf '#!/usr/bin/env bash\necho "passed=1 failed=0"\n' > "$sp/root/tests/a/test_a.sh"
git -C "$sp/root" -c protocol.file.allow=always submodule add -q "$sp/lib" sub >/dev/null 2>&1
bash "$R" --root "$sp/root" --generate-manifest --write >/dev/null 2>&1
gitc "$sp/root" add -A && gitc "$sp/root" commit -q -m s

# control needle: the fixture really has one initialised submodule, so the
# foreach loop really has a body to run (a zero-submodule fixture would make
# every shape below pass and prove nothing).
nsub=$(git -C "$sp/root" submodule status --recursive 2>/dev/null | grep -c .)
chk "control: the fixture has exactly one initialised submodule (the foreach body really runs)" "$nsub" "1"

# --- GREEN: the CURRENT engine must read the tree and find it clean --------
ident() { # $1 engine path, $2 root -> "dirty=<word>"
    python3 -I - "$1" "$2" <<'PY'
import sys, importlib.util
s = importlib.util.spec_from_file_location("e", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
ident, _dirty = m.tree_ident(sys.argv[2])
print(ident.split("dirty=")[-1].split(" ign=")[0])
PY
}
chk "GREEN: tree_ident on a clean checkout with an initialised submodule reads dirty=clean (not unknown)" \
    "$(ident "$ENGINE" "$sp/root")" "clean"

rc_at() { # $1 root -> RC of a real run
    bash "$R" --root "$1" --out "$T/o_$2" >"$T/o_$2.log" 2>&1
    echo $?
}
chk "GREEN: a real run of that checkout reaches PASS-FULL (rc 0), not PARTIAL-DIRTY-TREE (rc 10)" \
    "$(rc_at "$sp/root" green)" "0"
chk "GREEN: the RESULT line says PASS-FULL" \
    "$(grep -cE '^RESULT: PASS-FULL ' "$T/o_green.log" 2>/dev/null || echo 0)" "1"

# --- RED: the pre-fix two-argument shape must produce the DEFECT -----------
# The mutant changes ONE thing: it splits the single command string back into
# two argv entries, exactly as fce6556f did. Everything else is the current
# engine, so a difference in the verdict can only come from the argv shape.
MUT="$T/mutant/full_suite/run_full_suite.py"
mkdir -p "$(dirname "$MUT")"
python3 -I - "$ENGINE" "$MUT" <<'PY'
import sys
src = open(sys.argv[1], encoding="utf-8").read()
one = ('            (\n'
       '                "o=$(git status --porcelain=v1 --untracked-files=all --ignore-submodules=none) || exit 1; "\n'
       '                + \'[ -z "$o" ] || printf "%s\\\\n" "$o" | sed "s|^|$displaypath: |"\'\n'
       '            ),')
two = ('            "o=$(git status --porcelain=v1 --untracked-files=all --ignore-submodules=none) || exit 1; ",\n'
       '            \'[ -z "$o" ] || printf "%s\\\\n" "$o" | sed "s|^|$displaypath: |"\',')
if src.count(one) != 1:
    sys.exit("PREMISE GONE: the single-argv-entry command was not found exactly once")
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(one, two))
PY
if [ -f "$MUT" ]; then
    chk "RED: the pre-fix two-argument shape makes tree_ident report dirty=unknown" \
        "$(ident "$MUT" "$sp/root")" "unknown"
    MUT_R="$T/mutant/run_full_suite.sh"
    cp "$R" "$MUT_R" && chmod +x "$MUT_R"
    bash "$MUT_R" --root "$sp/root" --out "$T/o_red" >"$T/o_red.log" 2>&1; MUT_RC=$?
    chk "RED: a real run under the two-argument shape returns PARTIAL-DIRTY-TREE (rc 10)" "$MUT_RC" "10"
    chk "RED: its summary names the unreadable tree state" \
        "$(grep -c 'the tree state is unknown' "$T/o_red/summary.txt" 2>/dev/null || echo 0)" "1"
else
    ko "RED: the mutant could not be built (the assertion would be vacuous)"
fi

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
