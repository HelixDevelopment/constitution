#!/usr/bin/env bash
# tests/release/test_release_all_retest_passthrough_mutations.sh -- paired mutation test (section 1.1) for
# tests/release/test_release_all_retest_passthrough.sh: each mutant is ONE exact replacement in a COPY of scripts/release/release_all.sh
# (selected through RELEASE_ALL_SRC) and counts as killed only when the suite exits non-zero with a `FAIL ` line.
# The unmutated control and the no-op mutant (must NOT be killed) must pass. Exit 0 as declared, 1 otherwise, 2 setup error.
# EVIDENCE CLASS gate-logic only (section 11.4.289).
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
root=$(cd "$here/../.." && pwd) || exit 2
suite=$here/test_release_all_retest_passthrough.sh; src=$root/scripts/release/release_all.sh
. "$root/scripts/lib/safe_rm.sh" || exit 2
tmp=$(mktemp -d) || exit 2
trap 'safe_rm_rf "${tmp:?}" >/dev/null 2>&1' EXIT
mutants=(
  'RP1 the passthrough pair is never added|killed|    [ -z "${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] \|\| RETEST_PT=(--env-passthrough "$HELIX_RETEST_ENV_PASSTHROUGH")|||    :'
  'RP2 the pair is added even when the variable is empty|killed|[ -z "${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] \|\| RETEST_PT|||RETEST_PT'
  'RP3 the path is split at blanks (unquoted)|killed|RETEST_PT=(--env-passthrough "$HELIX_RETEST_ENV_PASSTHROUGH")|||RETEST_PT=(--env-passthrough $HELIX_RETEST_ENV_PASSTHROUGH)'
  'RP4 the launch drops the pair|killed|--include-heavy "${RETEST_PT[@]}"|||--include-heavy'
  'RP5 the evidence never names the file|killed|    if [ -n "${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] && [ -f "$HELIX_RETEST_ENV_PASSTHROUGH" ]; then|||    if false; then'
  'RP6 the evidence records the file contents|killed|"passthrough_sha256\":\"$(sha256sum "$HELIX_RETEST_ENV_PASSTHROUGH" \| cut -d'"'"' '"'"' -f1)\""|||"passthrough_sha256\":\"$(tr -d "\\n\\t" < "$HELIX_RETEST_ENV_PASSTHROUGH")\""'
  'RP7 the evidence always carries the fields (no existence check)|killed|"${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] && [ -f "$HELIX_RETEST_ENV_PASSTHROUGH" ]|||"${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] || true'
  'RP0 no-op: a comment on the function line (must NOT be killed)|survives|retest_pt_args() {|||retest_pt_args() { # no-op'
)
# the old/new text uses '\|' for a literal '|' (the field separator is '|')
fail=0; n=0
one() { # one <i>
  local m=${mutants[$1]} id want rest old new d a
  id=${m%% *}; rest=${m#*|}; want=${rest%%|*}; rest=${rest#*|}; old=${rest%%|||*}; new=${rest#*|||}
  old=${old//\\|/|}; new=${new//\\|/|};
  d=$tmp/m$1; mkdir -p "$d"
  python3 -I - "$src" "$d/ra.sh" "$old" "$new" <<'PY' || { echo "FAIL $id: stale mutant (old text matches != 1 time)"; return; }
import sys
s=open(sys.argv[1]).read(); old,new=sys.argv[3],sys.argv[4]
if s.count(old)!=1: sys.exit(1)
open(sys.argv[2],"w").write(s.replace(old,new))
PY
  bash -n "$d/ra.sh" 2>/dev/null || { echo "FAIL $id: mutant does not parse"; return; }
  RELEASE_ALL_SRC="$d/ra.sh" bash "$suite" >"$d/log" 2>&1; a=$?
  if [ "$want" = killed ]; then
    if [ "$a" != 0 ] && grep -q '^FAIL ' "$d/log"; then echo "PASS $id: killed ($(grep -m1 '^FAIL' "$d/log" | cut -c6-70))"; else echo "FAIL $id: survived (rc=$a)"; fi
  else
    if [ "$a" = 0 ]; then echo "PASS $id: survives as declared"; else echo "FAIL $id: no-op mutant was killed"; fi
  fi
}
RELEASE_ALL_SRC="$src" bash "$suite" >"$tmp/ctl.log" 2>&1 && echo "PASS control: unmutated passes" || { echo "FAIL control: $(grep -m1 '^FAIL' "$tmp/ctl.log")"; fail=1; }
for i in "${!mutants[@]}"; do one "$i"; done >"$tmp/res"
cat "$tmp/res"; grep -q '^FAIL' "$tmp/res" && fail=1
echo "RESULT: mutants=${#mutants[@]} $([ "$fail" = 0 ] && echo 'all as declared' || echo FAILED)"
[ "$fail" = 0 ]
