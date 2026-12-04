#!/usr/bin/env bash
# tests/run_all.sh — run every anchors test in one pass.
# Purpose: the anchors suite is a set of standalone scripts, not a unittest package, so
#   something has to iterate them; this is that something, and it also refuses to call an
#   empty match a pass.
# Usage: bash scripts/anchors/tests/run_all.sh — no arguments, no options. Run it from
#   any cwd: every test resolves the canon from its own location (`_paths.py`).
# Inputs: every `test_*.py` and `test_*.sh` next to this script.
# Outputs: one `=== <name> ===` banner per test file, a `FAIL: <name>` line per failure,
#   a final `ran N test file(s)` count.
# Side-effects: none of its own; each test manages its own temporary directories.
# Dependencies: bash and python3.
# Cross-references: docs/scripts/run_all.md; docs/scripts/_paths.md; Constitution.md
#   §11.4.201(6) (a blind instrument must never read as a pass).
# Exit codes: 0 all tests passed; 1 at least one failed; 2 ZERO test files matched — the
#   harness is blind and that is explicitly NOT a pass.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fail=0
ran=0
for t in "$here"/test_*.py "$here"/test_*.sh; do
  [ -e "$t" ] || continue
  ran=$((ran + 1))
  echo "=== $(basename "$t") ==="
  case "$t" in
    *.py) runner=(python3 "$t") ;;
    *.sh) runner=(bash "$t") ;;
  esac
  if ! "${runner[@]}"; then
    echo "FAIL: $(basename "$t")"
    fail=1
  fi
done
if [ "$ran" -eq 0 ]; then
  echo "FATAL: zero test files matched — the harness is blind, this is NOT a pass" >&2
  exit 2
fi
echo "ran $ran test file(s)"
exit "$fail"
