#!/usr/bin/env bash
# mutants_setup_script.sh — §1.1 paired mutations for scripts/setup.sh.
# Each mutant changes ONE place of a copy of setup.sh and runs the matching tests of tests/install/test_setup_script.sh
# against it (SETUP_UNDER_TEST); the tests MUST FAIL (mutant killed). A control run on the unmutated copy MUST pass first.
# The copies live INSIDE this checkout as scripts/zz_*.sh (so the mode detection of t18 sees a constitution checkout, exactly like the
# real file) and are removed on exit. The real setup.sh is never touched.
# Usage: bash tests/install/mutants_setup_script.sh [M1 R3 O2 ...]   Exit 0 all killed · 1 a survivor · 2 environment/control problem
# The tests are gate-logic fixtures (§11.4.289): they prove the script decides correctly, not that codegraph/lumen work.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
src="$repo/scripts/setup.sh"; [ -f "$src" ] || { echo "no $src" >&2; exit 2; }
out="$(mktemp -d "${TMPDIR:-/tmp}/setupmut.XXXXXX")" || exit 2
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$repo/scripts/lib/safe_rm.sh"
trap 'rm -f -- "${repo:?}"/scripts/zz_mut_*.sh "${repo:?}/scripts/zz_control.sh"; SAFE_RM_ALLOWED_ROOTS="$(dirname "${out:?}")" safe_rm_rf "${out:?}"' EXIT
only=" $* "; onlyn=$#
runt() { (cd "$repo" && SETUP_UNDER_TEST="$1" SETUP_TESTS="$2" TMPDIR="$out" timeout 1500 bash tests/install/test_setup_script.sh >"$out/o.$3.txt" 2>&1); }
cp "$src" "$repo/scripts/zz_control.sh"
echo "# control: the unmutated copy must pass"
CTRL_TESTS="t01 t02 t04 t05 t06 t07 t08 t09 t10 t12 t13 t16 t18 t19 t20 t23 t25 t25b t26 t28 t30 t31 t34 t36 t36b t37 t38"
if runt "$repo/scripts/zz_control.sh" "$CTRL_TESTS" ctrl; then echo "  ok   control"; else echo "  FAIL control (the mutants below mean nothing)"; tail -12 "$out/o.ctrl.txt"; exit 2; fi
killed=0; surv=0; n=0
mut() { # id name tests old new
  local id="$1" name="$2" tests="$3" old="$4" new="$5"; n=$((n+1))
  if [ "$onlyn" -gt 0 ]; then case "$only" in *" $id "*) ;; *) return 0 ;; esac; fi
  local f="$repo/scripts/zz_mut_$n.sh"
  OLD="$old" NEW="$new" python3 -I -c 'import os,sys
s=open(sys.argv[1]).read(); o=os.environ["OLD"]; c=s.count(o)
if c!=1: sys.exit("META: old text occurs %d times" % c)
open(sys.argv[2],"w").write(s.replace(o,os.environ["NEW"]))' "$src" "$f" || { echo "META: $id did not apply" >&2; exit 2; }
  if runt "$f" "$tests" "$n"; then echo "  SURVIVED $id $name"; surv=$((surv+1)); else echo "  killed   $id $name"; killed=$((killed+1)); fi
}
mut M1 "prepend drops the original content" "t06 t34" 'if [ "$bom" = 1 ]; then tail -c +4 -- "$f"; else cat -- "$f"; fi; } >"$tmp"' 'true; } >"$tmp"'
mut M2 "existing inheritance not recognised (block added again)" "t02 t07" 'if hs_has_inherit "$f" "$name" "$HS_SUB_ABS"; then HS_CARRIER_RESULT="unchanged"' 'if false; then HS_CARRIER_RESULT="unchanged"'
mut M3 "entry sentinel check removed (truncation safety)" "t10 t18" '[ "${1:-}" = "$HS_SENTINEL" ] ||' 'true ||'
mut M4 "indexing runs even when verification failed" "t12" 'elif [ "$FAILS" -gt 0 ]; then hs_say "  skipped' 'elif false; then hs_say "  skipped'
mut M5 "dry-run writes files" "t13" '[ "$HS_DRY" = 1 ] && { HS_CARRIER_RESULT="would-change"; return 0; }' '[ "$HS_DRY" = 99 ] && { HS_CARRIER_RESULT="would-change"; return 0; }'
mut M6 "failed verification exits 0" "t12 t36" 'return 3; return 5; }' 'return 3; return 0; }'
mut M7 "non-git directory accepted silently" "t08" '      return 3
    fi
  fi' '      :
    fi
  fi'
mut R1 "symlink handling removed (writes over a symlinked carrier)" "t28" '  HS_CARRIER_NOTE=""
  if [ -L "$f" ]; then' '  HS_CARRIER_NOTE=""
  if false; then'
mut R3 "carrier inheritance verification always passes" "t36 t28" 'else chk bad "$name does not inherit $SUBREL/$name"; fi' 'else chk ok "$name"; fi'
mut R4 "installed-hooks --check-only verification always passes" "t36" '|| chk bad "installed hooks differ from the constitution (setup.sh --check-only)"' '|| chk ok "x"'
mut R5 "nested-submodule verification always passes" "t36" '|| chk bad "$miss mandatory nested submodule(s) not initialised"' '|| chk ok "x"'
mut R6 "a failing init of the declared constitution is ignored" "t36b" 'nothing else was changed"; return 1; fi ;;' 'nothing else was changed"; fi ;;'
mut R7 "update target ignores --ref" "t38" 'if [ -n "$REF" ]; then target="$(git -C "$SUB" rev-parse --verify -q "$REF^{commit}"' 'if false; then target="$(git -C "$SUB" rev-parse --verify -q "$REF^{commit}"'
mut R8 "drain of the piped remainder removed" "t37" '  timeout 2 cat >/dev/null 2>&1 || true' '  true'
mut O1 "update gets no explicit target (S1)" "t23" 'ucargs+=(--ref "$target")' ':'
mut O2 "constitution found by URL substring (S3)" "t25 t25b" 'hs_name_is_const "${p##*/}" || hs_name_is_const "$url" || continue' 'case "$p $url" in *onstitution*) ;; *) continue ;; esac'
mut O3 "URL credentials accepted (S4)" "t26" 'hs_url_has_userinfo "$u" && {' 'false && {'
mut O4 "files staged even with unrelated edits (S8)" "t30" 'if [ "$created" = 1 ] || { [ "$tracked" = 1 ] && [ "$dirty" = 0 ]; }; then' 'if true; then'
mut O5 "ambient HELIX_SETUP_MODE read again (S9)" "t31" 'case "${HELIX_SETUP_INTERNAL_MODE:-}" in' 'case "${HELIX_SETUP_INTERNAL_MODE:-${HELIX_SETUP_MODE:-}}" in'
mut O6 "BOM no longer kept first (S12)" "t34" "if [ \"\$bom\" = 1 ]; then printf '\\357\\273\\277'; fi" ':'
mut O7 "update result not verified against the target (S1)" "t23" 'elif git -C "$SUB" merge-base --is-ancestor "$target" HEAD 2>/dev/null; then reached=1' 'elif true; then reached=1'
mut O8 "update.sh used without checking its flags (S2)" "t04 t24" 'if [ -z "$REF" ] && [ -f "$us" ] && hs_update_sh_capable "$us"; then' 'if [ -z "$REF" ] && [ -f "$us" ]; then'
echo "mutants: killed $killed survived $surv"
[ "$surv" -eq 0 ] && { echo "MUTANTS: PASS"; exit 0; }
echo "MUTANTS: FAIL"; exit 1
