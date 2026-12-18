#!/usr/bin/env bash
# scripts/custody/guards/lib/test_guard_paths_mutations.sh
#
# Purpose : paired §1.1 mutation test for scripts/custody/guards/lib/guard_paths.sh.
#           A behaviour test that has never been seen to FAIL proves nothing
#           (§11.4.115(F)), so this test injects each named mutant into a COPY of
#           the library, runs the behaviour test against the mutant, and REQUIRES
#           it to go RED. The real library is never modified (§11.4.287: no
#           in-place mutation of a tracked file).
#
#           Mutants (each the realistic wrong implementation, not a syntax break):
#             M1 override-always-wins   `CUSTODY_GUARD_REPO` is trusted even when it
#                                       is not a directory, so a typo'd override
#                                       silently guards the wrong tree.
#             M2 override-ignored       the env override is never read, so a guard
#                                       invoked from outside the repository cannot
#                                       name its tree (the operator directive's whole
#                                       point) — the pre-fix shape.
#             M3 no-fallback            step 2's failure is fatal instead of falling
#                                       through, so every guard breaks inside a
#                                       live-target deployment root (not a git tree).
#             M4 tag-fabricated         `guard_git_tag` invents a tag from the path
#                                       instead of refusing (§11.4.6).
#             M5 empty-is-a-path        `--allow-empty` prints the start dir instead
#                                       of nothing, so a guard's "no repository"
#                                       path gets a bogus path to guard.
#
# Usage   : bash scripts/custody/guards/lib/test_guard_paths_mutations.sh
# Inputs  : the library, the behaviour test beside it; bash; sed; mktemp.
# Outputs : one `<mutant> PASS|FAIL <detail>` line per mutant, then
#           `VERDICT: PASS|FAIL` and a `<n>/<n>` summary line.
# Exit    : 0 every mutant was killed | 1 a mutant SURVIVED (the behaviour test is
#           not load-bearing for that behaviour) | 2 environment error.
# Side-effects: one mktemp station holding the mutant copies, removed on exit
#           through `safe_rm_rf` (§11.4.287, `${VAR:?}`-guarded).
# Deps    : bash, sed, mktemp, scripts/lib/safe_rm.sh.
# Cross-refs: guard_paths.sh; test_guard_paths.sh; docs/scripts/guard_paths.md;
#           §1.1, §11.4.115(F), §11.4.201(1), §11.4.251, §11.4.287.
# Classification: universal (§11.4.17) — no project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
LIB="${HERE}/guard_paths.sh"
BEHAVIOUR="${HERE}/test_guard_paths.sh"
SAFE_RM="${HERE}/../../../lib/safe_rm.sh"

[ -f "$LIB" ] || { echo "guard_paths_mutations 0/1 FAIL the library is absent"; echo "VERDICT: FAIL"; exit 2; }
[ -f "$BEHAVIOUR" ] || { echo "guard_paths_mutations 0/1 FAIL the behaviour test is absent"; echo "VERDICT: FAIL"; exit 2; }
[ -f "$SAFE_RM" ] || { echo "guard_paths_mutations 0/1 FAIL scripts/lib/safe_rm.sh is absent"; echo "VERDICT: FAIL"; exit 2; }
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "guard_paths_mutations 0/1 FAIL cannot load safe_rm.sh"; echo "VERDICT: FAIL"; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/guard_paths_mut.XXXXXX")" || { echo "VERDICT: FAIL mktemp station"; exit 2; }
trap 'safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '%s PASS %s\n' "$1" "$2"; }
bad() { fail=$((fail + 1)); printf '%s FAIL %s\n' "$1" "$2"; }

# the behaviour test resolves the library BESIDE itself, so each mutant gets its
# own station holding a copy of both files.
run_against_mutant() { # $1 mutant id, $2 python patch expression
    local id="$1" dir="${T}/$1"
    mkdir -p "$dir" || return 2
    cp "$BEHAVIOUR" "$dir/" || return 2
    cp "$LIB" "$dir/guard_paths.sh" || return 2
    # mirror the relative paths the behaviour test resolves (safe_rm.sh)
    mkdir -p "${dir}/../../../lib" || return 2
    cp "$SAFE_RM" "${dir}/../../../lib/" || return 2
    cp "${HERE}/../../../lib/protected_paths.list" "${dir}/../../../lib/" 2>/dev/null || true
    python3 -I - "$dir/guard_paths.sh" <<PY || return 2
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text()
$2
p.write_text(s)
PY
    local out rc
    out="$(bash "${dir}/test_guard_paths.sh" 2>&1)"; rc=$?
    printf '%s\n' "$out" > "${T}/${id}.log"
    if [ "$rc" -ne 0 ]; then return 0; else return 1; fi
}

# ── M1: the override is trusted without a directory check ────────────────────
if run_against_mutant M1 's = s.replace("""        if [ -d "${CUSTODY_GUARD_REPO}" ]; then\n            ( cd "${CUSTODY_GUARD_REPO}" && pwd )\n            return 0\n        fi""", """        ( cd "${CUSTODY_GUARD_REPO}" 2>/dev/null && pwd ) || printf "%s\\\\n" "${CUSTODY_GUARD_REPO}"\n        return 0""")'; then
    ok M1 "override-always-wins killed the behaviour test"
else
    bad M1 "SURVIVED: test_guard_paths.sh still passes when a bad override is trusted"
fi

# ── M2: the override is never read (the pre-fix shape) ───────────────────────
if run_against_mutant M2 's = s.replace("""    if [ -n "${CUSTODY_GUARD_REPO:-}" ]; then""", """    if false; then""")'; then
    ok M2 "override-ignored killed the behaviour test"
else
    bad M2 "SURVIVED: test_guard_paths.sh cannot tell that the override is ignored"
fi

# ── M3: no fallback (a live-target root would break every guard) ─────────────
if run_against_mutant M3 's = s.replace("""    if [ -n "$fallback" ] && [ -d "$fallback" ]; then\n        ( cd "$fallback" && pwd )\n        return 0\n    fi""", """    if false; then\n        :\n    fi""")'; then
    ok M3 "no-fallback killed the behaviour test"
else
    bad M3 "SURVIVED: test_guard_paths.sh cannot tell that the fallback step is gone"
fi

# ── M4: guard_git_tag fabricates a tag instead of refusing ───────────────────
if run_against_mutant M4 's = s.replace("""    [ -n "$tag" ] || return 1""", """    [ -n "$tag" ] || tag="v0.0.0-fabricated" """)'; then
    ok M4 "tag-fabricated killed the behaviour test"
else
    bad M4 "SURVIVED: test_guard_paths.sh accepts an invented tag"
fi

# ── M5: --allow-empty returns a path instead of nothing ──────────────────────
if run_against_mutant M5 's = s.replace("""    if [ "$allow_empty" -eq 1 ]; then\n        return 0\n    fi""", """    if [ "$allow_empty" -eq 1 ]; then\n        printf "%s\\\\n" "$start"\n        return 0\n    fi""")'; then
    ok M5 "empty-is-a-path killed the behaviour test"
else
    bad M5 "SURVIVED: test_guard_paths.sh accepts a bogus path for --allow-empty"
fi

# ── golden control: the UNMUTATED library must still pass, so the mutations
#    prove the test discriminates rather than the station being broken.
out="$(bash "${T}/M5/test_guard_paths.sh" 2>&1 || true)"
cp "$LIB" "${T}/M5/guard_paths.sh"
if bash "${T}/M5/test_guard_paths.sh" >/dev/null 2>&1; then
    ok C0 "golden control: the unmutated library passes in the same station"
else
    bad C0 "the station itself is broken: the unmutated library fails there"
fi

echo "VERDICT: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
echo "$pass/$((pass + fail)) mutants killed"
[ "$fail" -eq 0 ] || exit 1
exit 0
