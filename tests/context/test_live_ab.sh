#!/usr/bin/env bash
# test_live_ab.sh - tests of the WP8 live A/B HARNESS (scripts/context/live_ab.py).
# Purpose  : prove the harness plans exactly 246 runs under a 260 cap, refuses unsafe live conditions, records
#            provider usage only, and reports honestly. These are GATE-LOGIC UNIT TESTS (section 11.4.289(C)(2)):
#            they prove the harness decides correctly on declared inputs. They start no real claude, kimi, pi or
#            opencode, use no network and never pass --live.
# Usage    : bash tests/context/test_live_ab.sh          (LIVE_AB=<path> tests a copy, used by the mutation runner)
# Outputs  : one PASS/FAIL line per case; exit 0 only if every case passes.
# Side-effects: writes only inside a mktemp -d directory under TMPDIR, removed at the end.
# Cases   : tests/context/fixtures/live_ab_cases.py
# See also : docs/scripts/test_live_ab.md, test_live_ab_mutation.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
export TMPDIR="${TMPDIR:-/mnt/DATA7TB/claude-tmp}"
H="$(mktemp -d)"; : "${H:?}"
trap 'rm -rf -- "${H:?}"' EXIT
env -i HOME="$H" PATH="$PATH" TMPDIR="$TMPDIR" LIVE_AB="${LIVE_AB:-}" nice -n 15 python3 -I "$HERE/fixtures/live_ab_cases.py" "$ROOT"
