#!/usr/bin/env bash
# cm_wizard_ui_block_consistent_mutation_test.sh — paired §1.1 mutation test
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Proves cm_wizard_ui_block_consistent.sh DISCRIMINATES instead of passing whatever
# it is shown. It copies the three files the gate reads into a scratch root, then:
#   G1 an untouched copy                    MUST PASS
#   G2 the inline block mutated by one word  MUST FAIL
#   G3 the canonical library mutated instead MUST FAIL
#   G4 the checker deleted                   MUST be BLIND (exit 2, never 0)
#   G5 the canonical library deleted         MUST be BLIND (exit 2, never 0)
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   bash cm_wizard_ui_block_consistent_mutation_test.sh
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 every mutant was killed · 1 a mutant survived · 2 harness could not run
# Docs: docs/scripts/cm_wizard_ui_block_consistent.md
# Classification: universal (§11.4.17).
set -uo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
repo="$(cd -- "$here/../.." && pwd -P)"
gate="$here/cm_wizard_ui_block_consistent.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/cm_wuiblock.XXXXXX")" || exit 2
trap 'rm -rf -- "${work:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); printf '  ok   %s\n' "$*"; }
nok() { fail=$((fail+1)); printf '  FAIL %s\n' "$*"; }
seed() { # build a pristine scratch root
  rm -rf -- "${work:?}/r"; mkdir -p "$work/r/scripts/lib" "$work/r/scripts/gates"
  cp "$repo/scripts/lib/wizard_ui.sh" "$repo/scripts/lib/sync_wizard_ui_block.sh" "$work/r/scripts/lib/"
  cp "$repo/scripts/setup.sh" "$work/r/scripts/"
  cp "$gate" "$work/r/scripts/gates/"
}
run_gate() { bash "$work/r/scripts/gates/cm_wizard_ui_block_consistent.sh" --root "$work/r" >"$work/o" 2>&1; echo $?; }

seed; rc=$(run_gate); [ "$rc" = 0 ] && ok "G1 control: an untouched copy PASSES (rc=0)" || nok "G1 control: expected 0, got $rc"

seed; python3 - "$work/r/scripts/setup.sh" <<'PY'
import sys
p=sys.argv[1]; s=open(p,encoding="utf-8").read()
old="ui_info()   { [ \"${WU_QUIET:-0}\" = 1 ] && return 0; ui__emit info \"$*\"; }"
assert old in s, "anchor missing"
open(p,"w",encoding="utf-8").write(s.replace(old, old.replace("ui__emit info","ui__emit skip"),1))
PY
rc=$(run_gate); [ "$rc" = 1 ] && ok "G2 killed: a drifted inline block FAILS (rc=1)" || nok "G2 survived: expected 1, got $rc"

# G3 mutates a line INSIDE the marked block: an edit after the END marker is a
# legitimate change to the library's own tail and must NOT be reported as drift.
seed; python3 - "$work/r/scripts/lib/wizard_ui.sh" <<'PYM'
import sys
p=sys.argv[1]; s=open(p,encoding="utf-8").read()
old="    ok)     prefix='  ok '; esc=$WU_C_GREEN ;;"
assert old in s, "G3 anchor missing"
open(p,"w",encoding="utf-8").write(s.replace(old, "    ok)     prefix='  OK '; esc=$WU_C_GREEN ;;",1))
PYM
rc=$(run_gate); [ "$rc" = 1 ] && ok "G3 killed: an edit inside the canonical block FAILS (rc=1)" || nok "G3 survived: expected 1, got $rc"

seed; rm -f "$work/r/scripts/lib/sync_wizard_ui_block.sh"
rc=$(run_gate); [ "$rc" = 2 ] && ok "G4 killed: a missing checker is BLIND (rc=2, never 0)" || nok "G4 survived: expected 2, got $rc"

seed; rm -f "$work/r/scripts/lib/wizard_ui.sh"
rc=$(run_gate); [ "$rc" = 2 ] && ok "G5 killed: a missing library is BLIND (rc=2, never 0)" || nok "G5 survived: expected 2, got $rc"

printf '\n%s: %d passed, %d failed\n' "${0##*/}" "$pass" "$fail"
[ "$fail" -eq 0 ] || exit 1
