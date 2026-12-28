#!/usr/bin/env bash
# tests/context/test_consumer_mode_mutation.sh
#
# Purpose : paired §1.1 mutation runner for context-efficiency WP12. Each mutant (table: tests/context/fixtures/consumer_mutants.py + _rows.py)
#           is a one-edit copy of a shipped script; the matching suite MUST fail on it (KILLED). A mutant that survives is a defect
#           of the suites and fails this runner. The unmutated scripts are the baseline of each suite (run the suites themselves).
# Usage   : bash tests/context/test_consumer_mode_mutation.sh [mutant-name ...]   (default: all, one at a time)
# Inputs  : scripts/context/consumer_mode.sh, scripts/setup.sh, scripts/update.sh, scripts/post_update_hook.sh (read-only);
#           tests/context/test_consumer_mode.sh, test_consumer_mode_safety.sh (real-ENOSPC part skipped: CM_SKIP_ENOSPC=1, covered
#           by the unmutated run), test_consumer_hook_step.sh, test_consumer_setup_bytes.sh, test_consumer_update_wiring.sh.
# Outputs : "KILLED name" / "SURVIVED name" / "BAD-MUTANT name" per mutant and "RESULT: K killed, S survived, B bad".
# Exit    : 0 all killed | 1 a mutant survived or an edit did not apply | 2 environment.
# Side-effects: temporary mutant copies next to the originals (.mut_*), removed by a guarded trap; the suites use their own
#           throwaway sandboxes (env -i, temporary HOME). Never touches the real HOME or any project.
# Deps    : bash, python3, nice.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12 mutations), §1.1, §11.4.224.
# Classification: universal (§11.4.17).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO" || exit 2
T=tests/context
MUT_FILES=()
cleanup() { local f; for f in "${MUT_FILES[@]}"; do [ -n "$f" ] && rm -f -- "${f:?}"; done; }
trap cleanup EXIT
k=0; s=0; b=0
want=("$@")
# Control: the UNMUTATED script must PASS each suite the runner starts (shapes, base, safety: kinds cm and hk use all three); otherwise a "KILLED" could be a suite that never started (review F6).
ctl=0
for s_ in test_consumer_mode_shapes.sh test_consumer_mode.sh test_consumer_mode_safety.sh; do
  # the safety suite is run with the same CM_SKIP_ENOSPC=1 the mutant runs use (its real-disk-full part is covered by the unmutated run)
  CM_SKIP_ENOSPC=1 nice -n 15 bash "$T/$s_" "$REPO/scripts/context/consumer_mode.sh" >/dev/null 2>&1 || { echo "CONTROL-FAIL $s_ (unmutated script does not pass: the runner cannot trust KILLED)"; ctl=1; }
done
[ "$ctl" -eq 0 ] || exit 2
while read -r name kind; do
  [ -n "$name" ] || continue
  if [ "${#want[@]}" -gt 0 ]; then m=0; for w in "${want[@]}"; do [ "$w" = "$name" ] && m=1; done; [ "$m" = 1 ] || continue; fi
  tmp="$(mktemp "${TMPDIR:-/tmp}/mutsrc.XXXXXX")" || exit 2
  src="$(python3 -I "$T/fixtures/consumer_mutants.py" apply "$name" "$tmp" 2>/dev/null)" || { echo "BAD-MUTANT $name (edit did not apply exactly once)"; b=$((b+1)); rm -f -- "${tmp:?}"; continue; }
  mut="$(dirname "$src")/.mut_${name}.sh"; MUT_FILES+=("$mut")
  mv -f -- "$tmp" "$mut"; chmod +x "$mut"
  if ! bash -n "$mut" 2>/dev/null; then echo "BAD-MUTANT $name (does not parse)"; b=$((b+1)); rm -f -- "${mut:?}"; continue; fi
  rc=0
  case "$kind" in
    cm)    nice -n 15 bash "$T/test_consumer_mode.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1
           [ "$rc" -ne 0 ] || { CM_SKIP_ENOSPC=1 nice -n 15 bash "$T/test_consumer_mode_safety.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1; } ;;
    hk)    nice -n 15 bash "$T/test_consumer_mode_shapes.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1
           [ "$rc" -ne 0 ] || { nice -n 15 bash "$T/test_consumer_mode.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1; }
           [ "$rc" -ne 0 ] || { CM_SKIP_ENOSPC=1 nice -n 15 bash "$T/test_consumer_mode_safety.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1; } ;;
    setup) SETUP_UNDER_TEST="$REPO/$mut" nice -n 15 bash "$T/test_consumer_setup_bytes.sh" A >/dev/null 2>&1 || rc=1 ;;
    wire)  nice -n 15 bash "$T/test_consumer_update_wiring.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1 ;;
    hook)  nice -n 15 bash "$T/test_consumer_hook_step.sh" "$REPO/$mut" >/dev/null 2>&1 || rc=1 ;;
    *)     echo "BAD-MUTANT $name (unknown kind $kind)"; b=$((b+1)); rm -f -- "${mut:?}"; continue ;;
  esac
  if [ "$rc" -ne 0 ]; then echo "KILLED $name"; k=$((k+1)); else echo "SURVIVED $name"; s=$((s+1)); fi
  rm -f -- "${mut:?}"
done < <(python3 -I "$T/fixtures/consumer_mutants.py" list)
echo "RESULT: $k killed, $s survived, $b bad"
[ "$s" -eq 0 ] && [ "$b" -eq 0 ]
