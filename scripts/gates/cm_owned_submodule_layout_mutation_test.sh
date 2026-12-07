#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_owned_submodule_layout_mutation_test.sh — paired §1.1 mutation test for
# CM-OWNED-SUBMODULE-LAYOUT (§11.4.28(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. Each case mutates the LAYOUT CONDITION the gate
# asserts — the recorded depth of a dependency, its uniqueness, its block completeness —
# never a literal planted for a grep (D43). The spare direction is tested too: a compliant
# flat tree MUST NOT be refused (§11.4.201(1)).
#
#   G0  golden-FALSE: the real `.gitmodules`                 -> PASS (0)
#   M1  a dependency recorded at `submodules/a/submodules/b` -> FAIL (1), naming the nest
#   M2  the same path recorded twice                        -> FAIL (1), naming the reuse
#   M3  a block with no `path`                              -> FAIL (1)
#   M4  a flat compliant manifest                            -> PASS (0) (spared)
#   M5  a manifest with zero blocks                          -> BLIND (2), never PASS
#   M6  gate mutation: the depth check is removed            -> the MUTANT returns 0 on M1's
#                                                              fixture
#   M6b …while the REAL gate FAILs it                        -> 1 (discriminating)
#   M7  --help                                               -> exit 0
#
# ── Usage / Inputs / Outputs / Side-effects ─────────────────────────────────
#   bash scripts/gates/cm_owned_submodule_layout_mutation_test.sh
#   Fixture manifests are written under `$(mktemp -d)`; the real `.gitmodules` is READ for G0
#   and never written. exit 0 = every assertion passed, exit 1 = at least one failed.
#
# ── Dependencies / Cross-references ─────────────────────────────────────────
#   bash, python3, mktemp. Gate under test: scripts/gates/cm_owned_submodule_layout.sh
#   §1.1 · §11.4.28(C) · §11.4.201(1) · §11.4.201(6) · §11.4.115(F)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_owned_submodule_layout.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/cosl_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf -- "${tmp:?}"' EXIT
run() { bash "$gate" --gitmodules "$1" --quiet >/dev/null 2>&1; echo $?; }

printf '[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n[submodule "b"]\n\tpath = b\n\turl = git@x:o/b.git\n' >"$tmp/flat.gitmodules"
printf '[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n[submodule "b"]\n\tpath = submodules/a/submodules/b\n\turl = git@x:o/b.git\n' >"$tmp/nested.gitmodules"
printf '[submodule "a"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n[submodule "a2"]\n\tpath = submodules/a\n\turl = git@x:o/a.git\n' >"$tmp/dup.gitmodules"
printf '[submodule "a"]\n\turl = git@x:o/a.git\n' >"$tmp/nopath.gitmodules"
printf '# no submodules recorded here\n' >"$tmp/zero.gitmodules"

[ "$(bash "$gate" --repo "$repo" --quiet >/dev/null 2>&1; echo $?)" -eq 0 ] \
    && ok "G0 golden-FALSE: the real .gitmodules PASSes" || bad "G0 the real .gitmodules did not PASS"

[ "$(run "$tmp/nested.gitmodules")" -eq 1 ] && ok "M1 a nested dependency path FAILs (rc=1)" || bad "M1 nested gave rc=$(run "$tmp/nested.gitmodules"), want 1"
# captured FIRST, then grepped (a `| grep -q` pipeline dies of SIGPIPE under `pipefail`).
n_out="$(bash "$gate" --gitmodules "$tmp/nested.gitmodules" --quiet 2>/dev/null)"
printf '%s\n' "$n_out" | grep -q 'levels deep\|nesting signature' \
    && ok "M1b the FAIL names the nest" || bad "M1b the FAIL did not name the nest"

[ "$(run "$tmp/dup.gitmodules")" -eq 1 ] && ok "M2 a duplicated path FAILs (rc=1)" || bad "M2 duplicate gave rc=$(run "$tmp/dup.gitmodules"), want 1"
[ "$(run "$tmp/nopath.gitmodules")" -eq 1 ] && ok "M3 a block with no path FAILs (rc=1)" || bad "M3 no-path gave rc=$(run "$tmp/nopath.gitmodules"), want 1"
[ "$(run "$tmp/flat.gitmodules")" -eq 0 ] && ok "M4 a flat compliant manifest is SPARED (rc=0) — the §11.4.201(1) false-positive case" \
                                         || bad "M4 the flat manifest was refused (rc=$(run "$tmp/flat.gitmodules"), want 0)"
[ "$(run "$tmp/zero.gitmodules")" -eq 2 ] && ok "M5 a zero-block manifest reports BLIND (rc=2), never PASS" || bad "M5 zero blocks gave rc=$(run "$tmp/zero.gitmodules"), want 2"

# The fixture for the DEPTH check must be a deep path that does NOT nest inside another
# recorded path — otherwise C4 (the prefix/nesting check) still catches it and the mutant
# looks load-bearing when it is not. A single `vendor/deep/thing` block isolates the axis.
printf '[submodule "x"]\n\tpath = vendor/deep/thing\n\turl = git@x:o/x.git\n' >"$tmp/deep_only.gitmodules"
[ "$(run "$tmp/deep_only.gitmodules")" -eq 1 ] && ok "M6 a deep non-nesting path FAILs on the depth axis alone (rc=1)" \
                                             || bad "M6 deep-only gave rc=$(run "$tmp/deep_only.gitmodules"), want 1"
python3 - "$gate" "$tmp/mut_depth.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace("        elif len(comps) == 2 and comps[0] == 'submodules':", "        elif True:", 1)
open(dst, "w", encoding='utf-8').write(t)
PY2
if grep -q 'elif True:' "$tmp/mut_depth.sh"; then
    m="$(bash "$tmp/mut_depth.sh" --gitmodules "$tmp/deep_only.gitmodules" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6b the depth-check-deleted MUTANT returns 0 on the deep-only fixture (the depth check is load-bearing)" \
                  || bad "M6b the mutant gave rc=$m, want 0"
else
    bad "M6b the depth mutation site was not found (the gate changed shape)"
fi
[ "$(run "$tmp/nested.gitmodules")" -eq 1 ] && ok "M6c the REAL gate FAILs the nested fixture (the suite discriminates)" \
                  || bad "M6c the real gate did not FAIL the nested fixture"

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
