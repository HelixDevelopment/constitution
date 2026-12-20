#!/usr/bin/env bash
# test_scanner_cluster_mutations.sh -- paired section 1.1 mutations for the secret-scanner cluster of v74
# (CON-585, CON-586, CON-589, CON-454, CON-455). Each mutant puts ONE defect back into a COPY of
# scripts/gitleaks/gitleaks_run_scan.sh (target S) or scripts/security/history_secret_scan.sh (target H);
# tests/security/test_scanner_cluster.sh must then FAIL (it runs with SEC_TEST_FAILFAST=1, the first failing
# case is printed). Each replacement must match its script EXACTLY ONCE (else the mutant is BROKEN and the
# run fails), and the unmutated copies must pass first (control).
# Mutants M1-M29 (M7, M14 retired in round 2, M20 in round 3), C1-C10 and D1-D8 (round 3: the repository-config allow-list and the raw object dump) target S, N1-N21 target H (round 2 adds the F1-F6, F12 members and the reviewer survivors
# RM1 = M23, RM6 = M24, RM8b = N8). The scanner is the fake one by default; GLRS_GITLEAKS passes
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
M3	S	'    [ "$1" = "--all" ]\n'	'    case "$1" in --all*) return 0 ;; esac; return 1\n'
M5	S	'--no-color|--no-git) return 0 ;;'	'--no-color|--no-git|*) return 0 ;;'
M6	S	'gl_err "GITLEAKS_CONFIG names a file that is not a readable file: ${GITLEAKS_CONFIG}"; exit 2'	'true'
M8	S	'${CFG_ARGS[@]+"${CFG_ARGS[@]}"} --log-opts'	'--log-opts'
M9	S	'if [ "${SCAN_RC}" -eq 0 ] && [ "${TOTAL}" -gt 0 ]; then'	'if false; then'
M10	S	'if [ "${SCAN_RC}" -eq 1 ] && [ "${TOTAL}" -eq 0 ]; then'	'if false; then'
M11	S	'|| { gl_err "the scanner report is not a JSON array: the scan result cannot be trusted"; exit 2; }'	'|| TOTAL=0'
M12	S	'GLRS_TEXT_OPTS="-m --text --no-textconv --no-color --no-ext-diff"'	'GLRS_TEXT_OPTS="-m --text --no-textconv --no-ext-diff"'
M13	S	'export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null/no-grafts GIT_SHALLOW_FILE=/dev/null'	'export GIT_NO_REPLACE_OBJECTS=1'
M29	S	'export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null/no-grafts GIT_SHALLOW_FILE=/dev/null'	'export GIT_NO_REPLACE_OBJECTS=1 GIT_SHALLOW_FILE=/dev/null'
M30	S	'export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null/no-grafts GIT_SHALLOW_FILE=/dev/null'	'export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null/no-grafts'
N1	H	'  git -C "$M" update-ref "refs/fetched/noncommit/$ncn" "$(commit "$ntr")"'	'  true'
N2	H	'[ "$rh" -gt 0 ] || [ "$nch" -gt 0 ]; then exit 1; fi'	'[ "$rh" -gt 0 ]; then exit 1; fi'
N3	H	'[ "$nncb" -ge 1 ] || fail 3'	'true || fail 3'
N4	H	'refs/fetched/noncommit/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'	'refs/fetched/noncommit-none/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'
N5	H	'    tree) ntr=$nid ;;'	'    tree) continue ;;'
N6	H	'jq -r --arg f "$NCF" \'.[]|select((.File|startswith("__hss_needle__/")|not) and .File != $f)|['	'jq -r --arg f "$NCF" \'.[]|select((.File|startswith("__hss_needle__/")|not))|['
M15	S	'    [ "$1" = "--all" ]'	'    [ -n "$1" ]'
M16	S	'    git -C "${ROOT}" for-each-ref --format=\'%(refname)\' | while IFS= read -r ref; do\n'	'    git -C "${ROOT}" for-each-ref --format=\'%(refname)\' | while IFS= read -r ref; do\n        case "${ref}" in refs/replace/*) continue ;; esac\n'
M17	S	'_glrs_mrc=0; glrs_scan_msgs "${ROOT}" "${GLRS_MD}" "${EVID}/findings_messages.json" || _glrs_mrc=$?'	'echo \'[]\' >"${EVID}/findings_messages.json"; _glrs_mrc=0'
M18	S	'if [ "${rc}" = 0 ] && { [ "${nmc}" -lt 1 ] || [ "${nmt}" -lt 1 ] || [ "${nmh}" -lt 1 ]; }; then rc=3; fi'	'true'
M19	S	'GLRS_TEXT_OPTS="-m --text --no-textconv --no-color --no-ext-diff"'	'GLRS_TEXT_OPTS="-m --text --no-textconv"'
M22	S	'for _glrs_v in $(compgen -v GITLEAKS_ || true); do unset "${_glrs_v}"; done; unset _glrs_v\n'	''
M23	S	'rm -f -- "${EVID:?}/findings.json"\n'	''
M24	S	'if type=="array" then length else error("not an array") end\' "${EVID}/findings.json"'	'length\' "${EVID}/findings.json"'
M26	S	'            d=$((d + 1))'	'            d=100'
M27	S	'echo "PASS: gitleaks scan completed — ${TOTAL} real leak(s) found; ${GLRS_SCOPE}"'	'echo "PASS: gitleaks scan completed — ${TOTAL} real leak(s) found"'
M28	S	'NO HISTORY READ (--no-git: working tree only; commits, merge diffs, messages and tags were not read)'	'full history'
N7	H	'  case "$ref" in refs/fetched/noncommit/*|refs/fetched/messages/*) continue ;; esac'	'  case "$ref" in refs/replace/*|refs/fetched/r[0-9]*/replace/*|refs/fetched/noncommit/*|refs/fetched/messages/*) continue ;; esac'
N8	H	'nch=$(wc -l < "$NCR")'	'nch=$(awk -F\'\\t\' \'$3=="blob"\' "$NCR" | wc -l)'
N9	H	"--exclude='refs/fetched/messages/*' --all\n"	"--exclude='refs/fetched/messages/*' --max-count=0 --all\n"
N10	H	'    [ "$t" = tag ] || continue\n'	'    continue\n'
N11	H	'[ "$nmsc" -ge 1 ] || fail 3'	'true || fail 3'
N11b	H	'[ "$nmst" -ge 1 ] || fail 3'	'true || fail 3'
N12	H	'for _ge_g in $(compgen -v GITLEAKS_ || true); do unset "$_ge_g"; done; unset _ge_g\n'	''
N13	H	'"$GL" git --config "$WORK/hss_gitleaks.toml" --redact'	'"$GL" git --redact'
N14	H	'--no-banner --log-opts="--all -m --text --no-textconv --no-color --no-ext-diff"'	'--no-banner --log-opts="--all -m --text --no-textconv"'
N15	H	'      d=$((d+1))'	'      d=100'
C1	S	'glrs_config_key_ok "${key}" || {'	'true || {'
C2	S	'        color.*) return 0 ;;'	'        color.*|log.*) return 0 ;;'
C3	S	'        diff.*.textconv|diff.*.cachetextconv'	'        diff.*|diff.*.textconv|diff.*.cachetextconv'
C4	S	'    return 1\n}\n# glrs_check_repo_config'	'    return 0\n}\n# glrs_check_repo_config'
C6	S	'export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1'	'true'
C7	S	'for _ge_c in $(compgen -v GIT_ || true); do unset "${_ge_c}"; done; unset _ge_c\n'	''
C9	S	'if [ "${GLRS_NOGIT}" = 0 ]; then\n    _glrs_crc=0;'	'if true; then\n    _glrs_crc=0;'
C10	S	'        core.repositoryformatversion|core.filemode|'	'        core.*|core.repositoryformatversion|core.filemode|'
D1	S	'    [ ! -s "${dir}/dump.err" ] || return 1\n'	''
D2	S	'    [ "$(wc -l <"${dir}/types.lst")" = "${n}" ] && [ "$(grep -c -x commit "${dir}/types.lst" || true)" = "${n}" ] || return 1\n'	''
D3	S	'if { [ "${_glrs_mrc}" = 1 ] && [ "${_glrs_mt}" -eq 0 ]; }; then gl_err "message scan exited 1 but its report holds none: inconsistent"; exit 2; fi'	'true'
D4a	S	' || [ "${nmt}" -lt 1 ] || [ "${nmh}" -lt 1 ]; }; then rc=3; fi'	' || [ "${nmh}" -lt 1 ]; }; then rc=3; fi'
D4b	S	' || [ "${nmh}" -lt 1 ]; }; then rc=3; fi'	'; }; then rc=3; fi'
D4c	S	'{ [ "${nmc}" -lt 1 ] || [ "${nmt}" -lt 1 ]'	'{ [ "${nmt}" -lt 1 ]'
D5	S	'    rm -f -- "${EVID:?}/findings_messages.json"\n'	''
D7	S	'git -C "${repo}" cat-file --batch <"${dir}/revs.lst" >"${dir}/commit_objects.txt" 2>>"${dir}/dump.err" || return 1'	'git -C "${repo}" log --all --format=%B >"${dir}/commit_objects.txt" 2>>"${dir}/dump.err" || return 1'
D8	S	'            [ "${d}" -lt "${GLRS_TAG_CHAIN_MAX}" ] || return 1\n'	''
N16	H	'[ "$nmsh" -ge 1 ] || fail 3'	'true || fail 3'
N17	H	'refs/fetched/messages/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'	'refs/fetched/messages-none/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"\n[ -z "$held" ]'
N18	H	'cat-file --batch <"$WORK/revs.lst" >"$oc" 2>>"$WORK/git.err"'	'log "$@" --format=%B >"$oc" 2>>"$WORK/git.err"'
N19	H	'  [ "$(wc -l < "$WORK/types.lst")" = "$n" ] && [ "$(grep -c -x commit "$WORK/types.lst" || true)" = "$n" ] || fail 7 "git error: a listed object is missing or is not a commit"\n'	''
N20	H	'  [ ! -s "$WORK/git.err" ] || fail 7 "git error: git wrote to stderr while reading commit objects"\n'	''
N21	H	'      [ "$d" -lt "$TAGCHAIN_MAX" ] || fail 3'	'      true || fail 3'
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
