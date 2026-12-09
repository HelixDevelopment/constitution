#!/usr/bin/env bash
# test_host_capacity_mutation.sh - paired §1.1 mutations for scripts/lib/host_capacity.sh.
# Each mutation copies the library to a mktemp sandbox, applies one sed edit, and runs
# test_host_capacity.sh against the copy: the suite MUST fail (mutation killed). A mutation
# whose sed did not change the file is reported as a broken mutation (not a kill).
# Usage: bash scripts/lib/test_host_capacity_mutation.sh      Exit: 0 all killed, 1 otherwise.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lib="$here/host_capacity.sh"; test="$here/test_host_capacity.sh"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'rm -rf "${sb:?}"' EXIT
muts=(
  "ceiling 60 -> 90|s#_t \* 60 / 100#_t * 90 / 100#"  # host-limit: test-fixture mutation text
  "drop cpu reserve|s#_j=\$(( _c - _rc ))#_j=\$(( _c ))#"
  "drop memory bound|s#_j=\$(_hc_min \"\$_j\" \"\$_mb\")#:#"
  "drop thread bound|s#_j=\$(_hc_min \"\$_j\" \"\$_tb\")#:#"
  "timeout clamp removed|s#_hc_clamp \$(( _f1 \* _f2 / 100 )) 100 1000#_hc_clamp \$(( _f1 * _f2 / 100 )) 100 99999#"
  "weak-cpu factor removed|s#_f1=\$(_hc_max 100 \$(( 400 / _c )))#_f1=100#"
  "load factor removed|s#_f2=\$(_hc_max 100 \$(( _l / _c )))#_f2=100#"
  "mem floor not capped|s#if \[ \"\$_n\" -gt \"\$_ce\" \]; then#if false; then#"
  "override may shorten|s#\"\$(_hc_norm \"\$HELIX_TIMEOUT_SCALE\")\" -ge 100#\"\$(_hc_norm \"\$HELIX_TIMEOUT_SCALE\")\" -ge 1#"
  "bad input guessed|s#_hc_isnum \"\${1-}\" \&\& _hc_isnum \"\${2-}\" || return 2#:#"
  "thread reserve floor 64 -> 0|s#_hc_clamp \$(( _l \* 5 / 100 )) 64 1024#_hc_clamp \$(( _l * 5 / 100 )) 0 1024#"
)
killed=0; survived=0; broken=0
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"
  cp "$lib" "$sb/lib.sh"; sed -i "$expr" "$sb/lib.sh"
  if cmp -s "$lib" "$sb/lib.sh"; then echo "BROKEN  $name (sed changed nothing)"; broken=$((broken+1)); continue; fi
  if bash "$test" --lib "$sb/lib.sh" >/dev/null 2>&1; then echo "SURVIVED $name"; survived=$((survived+1))
  else echo "KILLED  $name"; killed=$((killed+1)); fi
done
# control: the unmutated library passes
bash "$test" >/dev/null 2>&1 && echo "CONTROL unmutated library passes" || { echo "CONTROL FAILED"; survived=$((survived+1)); }
echo "mutations: $killed killed, $survived survived, $broken broken"
[ "$survived" -eq 0 ] && [ "$broken" -eq 0 ]
