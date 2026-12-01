#!/usr/bin/env bash
# mutants_setup_script.sh — §1.1 paired mutations for scripts/setup.sh bootstrap mode.
# Each mutant changes ONE line of a scratch copy of setup.sh and runs the matching tests of
# tests/install/test_setup_script.sh against it (SETUP_UNDER_TEST); the tests MUST FAIL (mutant killed).
# A control run on the unmutated copy MUST pass. The real setup.sh is never touched.
# Usage: bash tests/install/mutants_setup_script.sh     Exit 0 every mutant killed · 1 a survivor · 2 environment
# The tests are gate-logic fixtures (§11.4.289): they prove the script decides correctly, not that codegraph/lumen work.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$repo/scripts/lib/safe_rm.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/setupmut.XXXXXX")" || exit 2
trap 'SAFE_RM_ALLOWED_ROOTS="$(dirname "${tmp:?}")" safe_rm_rf "${tmp:?}"' EXIT
src="$repo/scripts/setup.sh"; [ -f "$src" ] || exit 2
killed=0; surv=0; n=0
runt() { (cd "$repo" && SETUP_UNDER_TEST="$1" SETUP_TESTS="$2" timeout 900 bash tests/install/test_setup_script.sh >"$tmp/out.$n.txt" 2>&1); }
echo "# control: unmutated copy passes"
cp "$src" "$tmp/control.sh"
if runt "$tmp/control.sh" "t01 t02 t06 t07 t10 t12 t13 t18"; then echo "  ok   control"; else echo "  FAIL control"; tail -8 "$tmp/out.$n.txt"; exit 2; fi
mut() { # name tests old new
  local name="$1" tests="$2" old="$3" new="$4"; n=$((n+1)); local f="$tmp/m$n.sh"
  OLD="$old" NEW="$new" python3 -I -c 'import os,sys
s=open(sys.argv[1]).read(); o=os.environ["OLD"]; assert s.count(o)==1,(o,s.count(o)); open(sys.argv[2],"w").write(s.replace(o,os.environ["NEW"]))' "$src" "$f" || { echo "META: $name did not apply" >&2; exit 2; }
  if runt "$f" "$tests"; then echo "  SURVIVED $name"; surv=$((surv+1)); else echo "  killed   $name"; killed=$((killed+1)); fi
}
mut "M1 prepend drops the original content" "t06" '{ hs_block_for "$name" "$sub"; cat -- "$f"; }' '{ hs_block_for "$name" "$sub"; true; }'
mut "M2 existing inheritance not recognised (block added again)" "t02 t07" 'if hs_has_inherit "$f" "$name"; then HS_CARRIER_RESULT="unchanged"' 'if false; then HS_CARRIER_RESULT="unchanged"'
mut "M3 entry sentinel check removed (truncation safety)" "t10 t18" '[ "${1:-}" = "$HS_SENTINEL" ] ||' 'true ||'
mut "M4 indexing runs even when verification failed" "t12" 'elif [ "$FAILS" -gt 0 ]; then hs_say "  skipped' 'elif false; then hs_say "  skipped'
mut "M5 dry-run writes files" "t13" '[ "$HS_DRY" = 1 ] && { HS_CARRIER_RESULT="would-change"; return 0; }' '[ "$HS_DRY" = 99 ] && { HS_CARRIER_RESULT="would-change"; return 0; }'
mut "M6 failed verification exits 0" "t12" 'return 3; return 5; }' 'return 3; return 0; }'
mut "M7 non-git directory accepted silently (no refusal)" "t08" '      return 3
    fi
  fi' '      :
    fi
  fi'
echo "mutants: killed $killed survived $surv"
[ "$surv" -eq 0 ] && { echo "MUTANTS: PASS"; exit 0; }
echo "MUTANTS: FAIL"; exit 1
