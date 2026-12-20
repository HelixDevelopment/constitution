#!/usr/bin/env bash
# test_scanner_cluster_mutations.sh -- paired section 1.1 mutations for the secret-scanner cluster of v74
# (CON-585, CON-586, CON-589, CON-454, CON-455). Each mutant puts ONE defect back into a COPY of
# scripts/gitleaks/gitleaks_run_scan.sh (target S) or scripts/security/history_secret_scan.sh (target H);
# tests/security/test_scanner_cluster.sh must then FAIL (it runs with SEC_TEST_FAILFAST=1, the first failing
# case is printed). Each replacement must match its script EXACTLY ONCE (else the mutant is BROKEN and the
# run fails), and the unmutated copies must pass first (control).
# Mutants M1-M14 target S, N1-N4 target H. The scanner is the fake one by default; GLRS_GITLEAKS passes
# the real gitleaks binary through to the test (live mutation run).
#
# Usage: bash tests/security/test_scanner_cluster_mutations.sh [ID ...]
# Exit: 0 every selected mutant killed and the control passes; 1 otherwise; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "env: python3 missing" >&2; exit 2; }
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/scripts/gitleaks" "$tmp/scripts/security"
cp "$here/scripts/gitleaks/gitleaks_lib.sh" "$tmp/scripts/gitleaks/"
cp -a "$here/scripts/lib" "$tmp/scripts/"
SRC_S="$here/scripts/gitleaks/gitleaks_run_scan.sh"; DST_S="$tmp/scripts/gitleaks/gitleaks_run_scan.sh"
SRC_H="$here/scripts/security/history_secret_scan.sh"; DST_H="$tmp/scripts/security/history_secret_scan.sh"
TEST="$here/tests/security/test_scanner_cluster.sh"
SEL=" $* "; NSEL=$#

# id <TAB> target <TAB> old <TAB> new   (python string reprs)
cat > "$tmp/mutants.tsv" <<'TSV'
M1	S	'if [ -n "${_glrs_nc}" ]; then'	'if false; then'
M2	S	'        case "${ref}" in refs/replace/*) continue ;; esac\n'	''
M3	S	'    case "${v}" in *[[:space:]]*|*[[:cntrl:]]*) return 1 ;; esac\n'	''
M4	S	'        -*) return 1 ;;\n    esac\n    return 0\n}\nglrs_check_extra'	'        -*) return 0 ;;\n    esac\n    return 0\n}\nglrs_check_extra'
M5	S	'--no-color|--no-git) return 0 ;;'	'--no-color|--no-git|*) return 0 ;;'
M6	S	'gl_err "GITLEAKS_CONFIG names a file that is not a readable file: ${GITLEAKS_CONFIG}"; exit 2'	'true'
M7	S	'unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML\n'	''
M8	S	'${CFG_ARGS[@]+"${CFG_ARGS[@]}"} --log-opts'	'--log-opts'
M9	S	'if [ "${SCAN_RC}" -eq 0 ] && [ "${TOTAL}" -gt 0 ]; then'	'if false; then'
M10	S	'if [ "${SCAN_RC}" -eq 1 ] && [ "${TOTAL}" -eq 0 ]; then'	'if false; then'
M11	S	'|| { gl_err "the scanner report is not a JSON array: the scan result cannot be trusted"; exit 2; }'	'|| TOTAL=0'
M12	S	'GLRS_TEXT_OPTS="-m --text --no-textconv"'	'GLRS_TEXT_OPTS="--text --no-textconv"'
M13	S	'export GIT_GRAFT_FILE=/dev/null/no-grafts GIT_SHALLOW_FILE=/dev/null'	'true'
M14	S	'    [ -n "${v}" ] || return 1\n'	''
N1	H	'  git -C "$M" update-ref "refs/fetched/noncommit/$ncn" "$(commit "$ntr")"'	'  true'
N2	H	'[ "$rh" -gt 0 ] || [ "$nch" -gt 0 ]; then exit 1; fi'	'[ "$rh" -gt 0 ]; then exit 1; fi'
N3	H	'[ "$nncb" -ge 1 ] || fail 3'	'true || fail 3'
N4	H	'refs/fetched/noncommit/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'	'refs/fetched/noncommit-none/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'
N5	H	'    tree) ntr=$nid ;;'	'    tree) continue ;;'
N6	H	'jq -r --arg f "$NCF" \'.[]|select((.File|startswith("__hss_needle__/")|not) and .File != $f)|['	'jq -r --arg f "$NCF" \'.[]|select((.File|startswith("__hss_needle__/")|not))|['
TSV

mutate(){ # SRC DST then old/new pairs; exit 3 = BROKEN
  python3 -I - "$@" <<'PY'
import ast, sys
src, dst, pairs = sys.argv[1], sys.argv[2], sys.argv[3:]
s = open(src).read()
for i in range(0, len(pairs), 2):
    old, new = ast.literal_eval(pairs[i]), ast.literal_eval(pairs[i + 1])
    if s.count(old) != 1:
        print("BROKEN: %r matches %d times" % (old, s.count(old))); sys.exit(3)
    s = s.replace(old, new)
open(dst, "w").write(s)
PY
}

cp "$SRC_S" "$DST_S"; cp "$SRC_H" "$DST_H"
if ! GLRS_SCRIPT="$DST_S" HSS_SCRIPT="$DST_H" bash "$TEST" > "$tmp/ctl.out" 2>&1; then
  echo "CONTROL FAILED: the unmutated copies do not pass"; tail -20 "$tmp/ctl.out"; exit 1
fi
echo "control: unmutated copies pass ($(tail -1 "$tmp/ctl.out"))"
killed=0; surv=0; broken=0
while IFS=$'\t' read -r id tgt o n; do
  [ -n "$id" ] || continue
  if [ "$NSEL" -gt 0 ]; then case "$SEL" in *" $id "*) ;; *) continue ;; esac; fi
  cp "$SRC_S" "$DST_S"; cp "$SRC_H" "$DST_H"
  if [ "$tgt" = S ]; then mutate "$SRC_S" "$DST_S" "$o" "$n"; else mutate "$SRC_H" "$DST_H" "$o" "$n"; fi
  rc=$?
  if [ "$rc" != 0 ]; then echo "BROKEN   $id"; broken=$((broken+1)); continue; fi
  if GLRS_SCRIPT="$DST_S" HSS_SCRIPT="$DST_H" SEC_TEST_FAILFAST=1 bash "$TEST" > "$tmp/m.out" 2>&1; then
    echo "SURVIVED $id"; surv=$((surv+1))
  else
    echo "killed   $id ($(grep -m1 '^FAIL' "$tmp/m.out"))"; killed=$((killed+1))
  fi
done < "$tmp/mutants.tsv"
echo "RESULT: killed=$killed survived=$surv broken=$broken"
[ "$surv" -eq 0 ] && [ "$broken" -eq 0 ] && [ "$killed" -gt 0 ]
