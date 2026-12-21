#!/usr/bin/env bash
# engine_mutants.sh -- shared driver for the realigned paired mutation suites (scanner redesign, rev3).
# Purpose: the old mutation suites edited text of the removed shell internals. They now put one defect
# back into a COPY of the scan engine tree (scripts + config/security) and run a realigned test
# against that copy; a "K" row must make the test FAIL, an "E" row (behaviour-equivalent, recorded with a
# reason) must leave it passing. The unmutated copy must pass first (control). A replacement must
# match exactly once per file (else BROKEN).
# Usage: engine_mutants.sh TEST SCRIPTVAR FRONT_REL MUTANTS_TSV [ID ...]
#   TEST         test script to run against the copy
#   SCRIPTVAR    name of the environment variable that points the test at a front end (e.g. HSS_SCRIPT)
#   FRONT_REL    front end relative to the repository root (scripts/security/history_secret_scan.sh)
#   MUTANTS_TSV  rows: id<TAB>K|E<TAB>file (relative to root)<TAB>old (python repr)<TAB>new (python repr)[<TAB>file2<TAB>old2<TAB>new2 ...]
# Optional env: ENGINE_MUT_EXTRA_VAR / ENGINE_MUT_EXTRA_REL: a second script variable (e.g. GLRS_SCRIPT) and its front end.
# Exit: 0 all K killed, all E survived, control passes; 1 otherwise; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# harness extras kept (not part of the census list): config redirects are cleared as well
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_ATTR_SOURCE
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../../.." && pwd)"
TEST=$1; VAR=$2; FRONT=$3; TSV=$4; shift 4
EXTRA_VAR=${ENGINE_MUT_EXTRA_VAR:-}; EXTRA_REL=${ENGINE_MUT_EXTRA_REL:-}
SEL=" $* "; NSEL=$#
command -v python3 >/dev/null 2>&1 || { echo "env: python3 missing" >&2; exit 2; }
[ -n "${SCAN_ENGINE_GITLEAKS:-}" ] || { echo "SKIP: needs SCAN_ENGINE_GITLEAKS (real scanner)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
build(){ rm -rf "${tmp:?}/mut"; mkdir -p "$tmp/mut/config"; cp -a "$here/scripts" "$tmp/mut/"; cp -a "$here/config/security" "$tmp/mut/config/"; }
mutate(){ python3 -I - "$tmp/mut" "$@" <<'PY'
import ast, sys
root, args = sys.argv[1], sys.argv[2:]
for i in range(0, len(args), 3):
    f, old, new = args[i], ast.literal_eval(args[i+1]), ast.literal_eval(args[i+2])
    p = root + "/" + f
    s = open(p).read()
    if s.count(old) != 1:
        print("BROKEN: %r matches %d times in %s" % (old, s.count(old), f)); sys.exit(3)
    open(p, "w").write(s.replace(old, new))
PY
}
build
if ! env "$VAR=$tmp/mut/$FRONT" ${EXTRA_VAR:+"$EXTRA_VAR=$tmp/mut/$EXTRA_REL"} bash "$TEST" > "$tmp/ctl.out" 2>&1; then echo "CONTROL FAILED"; tail -20 "$tmp/ctl.out"; exit 1; fi
echo "control: unmutated copy passes ($(tail -n 1 "$tmp/ctl.out"))"
killed=0; surv=0; broken=0; eq_ok=0; eq_bad=0
while IFS=$'\t' read -r id kind f1 o1 n1 f2 o2 n2; do
  [ -n "$id" ] || continue
  if [ "$NSEL" -gt 0 ]; then case "$SEL" in *" $id "*) ;; *) continue ;; esac; fi
  build
  if [ -n "${f2:-}" ]; then mutate "$f1" "$o1" "$n1" "$f2" "$o2" "$n2" > "$tmp/mm.out" 2>&1; else mutate "$f1" "$o1" "$n1" > "$tmp/mm.out" 2>&1; fi
  if [ $? -ne 0 ]; then echo "BROKEN   $id: $(cat "$tmp/mm.out")"; broken=$((broken+1)); continue; fi
  if env "$VAR=$tmp/mut/$FRONT" ${EXTRA_VAR:+"$EXTRA_VAR=$tmp/mut/$EXTRA_REL"} SEC_TEST_FAILFAST=1 bash "$TEST" > "$tmp/m.out" 2>&1; then res=survived; else res=killed; fi
  case "$kind/$res" in
    K/killed) echo "killed   $id ($(grep -m1 '^FAIL' "$tmp/m.out" | cut -c1-120))"; killed=$((killed+1)) ;;
    K/survived) echo "SURVIVED $id"; surv=$((surv+1)) ;;
    E/survived) echo "equiv    $id (behaviour-equivalent, survives as recorded)"; eq_ok=$((eq_ok+1)) ;;
    E/killed) echo "EQUIV-WRONG $id: killed ($(grep -m1 '^FAIL' "$tmp/m.out" | cut -c1-120))"; eq_bad=$((eq_bad+1)) ;;
  esac
done < "$TSV"
echo "RESULT: killed=$killed survived=$surv broken=$broken equivalent_ok=$eq_ok equivalent_wrong=$eq_bad"
[ "$surv" -eq 0 ] && [ "$broken" -eq 0 ] && [ "$eq_bad" -eq 0 ] && { [ "$killed" -gt 0 ] || [ "$NSEL" -gt 0 ]; }
