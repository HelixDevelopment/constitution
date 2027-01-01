#!/usr/bin/env bash
# tests/release/test_con446_fix3_mutation.sh - paired mutation test of tests/release/test_con446_fix3.sh (section 1.1, review round 2 of CON-446/516/517).
# Each mutant is a COMMITTED clone of this repository with one defence of the N1-N4 fix removed; test_con446_fix3.sh run against it (TREE=<mutant>)
# MUST fail (rc 1). A mutant that passes means the defence is not pinned. Usage: bash tests/release/test_con446_fix3_mutation.sh [mutant name...]
# Slow (one fix3 run per mutant, about 2 minutes each): run it with nice and one heavy suite at a time. Exit 0 every mutant killed, 1 a mutant survived.
# guardrails:allow test harness: the only deletes are safe_rm_rf of the mktemp scratch
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"; TREE="${TREE:-$ROOT}"
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_fix3_mut.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && chmod -R u+w "$W" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t)
pass=0; fail=0
declare -A MF MO MN
def() { MF[$1]=$2; MO[$1]=$3; MN[$1]=$4; ORDER+=("$1"); }
ORDER=()
def M1-guard-removed          scripts/release/lib/ldc_judge.sh '  if [ "$npn" -gt 0 ]; then' '  if [ 0 -gt 1 ]; then'
def M2-gateenv-nul-removed    scripts/gates/cm_gate_env_reads_allowlisted.sh "mapfile -d '' -t gates" "mapfile -t gates"
def M3-badges-count-newline   scripts/badges/compute_badges.sh "'*_mutation_test.sh' -print0 | tr -cd '\\0' | wc -c | tr -d ' ')\"   # NUL-separated" "'*_mutation_test.sh' | wc -l | tr -d ' ')\"   # NUL-separated"
def M4-dup-key-removed        scripts/badges/compute_badges.sh '        case "$_seen" in *" $_fk "*) echo "BLIND: duplicate' '        case "$_seen" in *"ZZ_NEVER"*) echo "BLIND: duplicate'
def M5-key-allowlist-removed  scripts/badges/compute_badges.sh '*) case "$_strkeys" in *" $_fk "*) : ;; *) continue ;; esac ;;' '*) : ;;'
def M6-census-missing-ignored scripts/gates/lib/gate_env_census.py '        if not os.path.isfile(p):
            unresolved.append' '        if False:
            unresolved.append'
def M7-badges-ctl-name        scripts/badges/compute_badges.sh '        case "$g" in *[[:cntrl:]]*) echo "BLIND: a gate file name' '        case "$g" in *ZZ_NEVER*) echo "BLIND: a gate file name'
def M8-accept-newline         scripts/release/lib/ldc_judge.sh "  case \"\$accept\" in *\$'\\n'*|*\$'\\r'*) jblind" "  case \"\$accept\" in *ZZ_NEVER*) jblind"
def M9-prlimit-free-text      scripts/release/lib/ldc_sandbox.sh '! [[ "$LDC_SB_PRLIMIT_DECISION" =~ ^OPDEC-[0-9]{4}-[0-9]{2}-[0-9]{2}-[A-Za-z0-9._-]+$ ]]' '[ -z "$LDC_SB_PRLIMIT_DECISION" ]'
def M10-json-shape-removed    scripts/badges/compute_badges.sh '[[ "$idx_sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$cat_sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$cat_anchors" =~ ^[0-9]+$ ]] ||' '[ -n "$cat_sha" ] ||'
want=("$@"); [ "${#want[@]}" -gt 0 ] || want=("${ORDER[@]}")
for m in "${want[@]}"; do
  [ -n "${MF[$m]:-}" ] || { echo "unknown mutant $m"; exit 2; }
  M="$W/$m"; git clone -q --no-hardlinks "$TREE" "$M" 2>/dev/null || { echo "FAIL $m: clone"; fail=$((fail+1)); continue; }
  python3 -I - "$M/${MF[$m]}" "${MO[$m]}" "${MN[$m]}" <<'PY' || { echo "FAIL $m: MUTANT NOT APPLIED"; fail=$((fail+1)); continue; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(1)
open(p,'w').write(s.replace(o,n))
PY
  ( cd "$M" && "${G[@]}" commit -q -am "mutant $m" )
  TREE="$M" bash "$M/tests/release/test_con446_fix3.sh" > "$W/$m.log" 2>&1; rc=$?
  if [ "$rc" -eq 1 ]; then pass=$((pass+1)); echo "PASS $m killed ($(grep -c '^FAIL' "$W/$m.log") failing cases)"
  else fail=$((fail+1)); echo "FAIL $m SURVIVED (rc $rc)"; tail -3 "$W/$m.log" | sed 's/^/    /'; fi
  chmod -R u+w "$M" 2>/dev/null; . "$ROOT/scripts/lib/safe_rm.sh" && safe_rm_rf "$M"
done
echo "RESULT: killed=$pass survived_or_error=$fail"
[ "$fail" -eq 0 ]
