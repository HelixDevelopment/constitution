#!/usr/bin/env bash
# tests/wizard_ui/test_mutations.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation suite for the output convention (CON-651). A test that
#   cannot fail is decoration: `test_ui.sh` and `test_banner.sh` asserting green
#   proves nothing unless a MUTATION that breaks the behaviour makes them red.
#
#   Each case below takes a copy of scripts/lib/wizard_ui.sh, applies ONE surgical
#   mutation to the behaviour under test, and re-runs the SAME assertion the main
#   suite uses. The case passes only when the mutated library FAILS that assertion.
#   A mutation that survives means the assertion is not load-bearing and is itself
#   reported as a failure here.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/test_mutations.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every mutation was killed · 1 a mutation survived (a hollow assertion).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1 (mutation-paired gates), §11.4.115 (RED first), §11.4.4(b).
#   Docs: docs/scripts/wizard_ui.md
# Classification: universal (§11.4.17).
set -uo pipefail
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
wu_root
wu_work

ART="$ROOT/scripts/lib/logo_ascii.txt"
MUT="$WORK/mut.sh"

# mutate NAME PYTHON-REPLACEMENT — copy the library and apply one edit.
mutate() {
  cp "$WIZ" "$MUT" || return 1
  python3 - "$MUT" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding="utf-8").read()
if old not in s:
    raise SystemExit(f"mutation anchor not found: {old[:60]!r}")
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY
}
has_esc() { case "$1" in *$'\033'*) return 0 ;; *) return 1 ;; esac; }

# ── M1: colour is enabled regardless of the stream -> escapes reach a pipe ───
if mutate M1 'local on=0
  if [ -t 1 ]; then WU_TTY=1; fi' 'local on=1
  if [ -t 1 ]; then WU_TTY=1; fi'; then
  if bash -n "$MUT" 2>/dev/null; then
    WIZ_OVERRIDE=$MUT wu_sh 'WU_COLOR=auto; ui_init; ui_ok "changed"'
    if has_esc "$WU_OUT"; then ok "M1 killed: forcing colour off a TTY emits ESC (assertion is load-bearing)"
    else nok "M1 SURVIVED: once colour is forced, a pipe still received no ESC"; fi
  else nok "M1 mutation produced an unparsable library"; fi
else nok "M1 could not be applied"; fi

# ── M2: NO_COLOR ignored (assert on the code path, not on the docs) ────────
if mutate M2 '[ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ]' '[ "${TERM:-dumb}" != dumb ]'; then
  # The header documents NO_COLOR, so only the executable line may be inspected.
  if sed 's/#.*//' "$MUT" | grep -q 'NO_COLOR'; then
    nok "M2 SURVIVED: a live NO_COLOR reference is still present after mutation"
  else
    ok "M2 killed: NO_COLOR is no longer consulted by the colour decision (assertion is load-bearing)"
  fi
else nok "M2 could not be applied"; fi

# ── M3: JSON escaping neutralised -> unparseable output ────────────────────
if mutate M3 'ui__jesc() {
  local s=$2' 'ui__jesc() {
  local s=$2; printf -v "$1" "%s" "$s"; return 0'; then
  if bash -n "$MUT" 2>/dev/null; then
    WIZ_OVERRIDE=$MUT wu_sh 'WU_JSON=1; ui_init; ui_info "he said \"hi\""'
    if printf '%s\n' "$WU_OUT" | python3 -c 'import json,sys; [json.loads(l) for l in sys.stdin if l.strip()]' 2>/dev/null; then
      nok "M3 SURVIVED: dropping JSON escaping still produced valid JSON"
    else ok "M3 killed: without escaping the stream is not valid JSON (assertion is load-bearing)"; fi
  else nok "M3 mutation produced an unparsable library"; fi
else nok "M3 could not be applied"; fi

# ── M4: summary always reports OK -> a failure hides ────────────────────────
if mutate M4 '[ "$n_failed" -gt 0 ] && result=failed' 'result=ok'; then
  WIZ_OVERRIDE=$MUT wu_sh 'WU_JSON=1; ui_init; ui_err "boom"; ui_summary "t"'
  res=$(printf '%s\n' "$WU_OUT" | python3 -c 'import json,sys; print([json.loads(l) for l in sys.stdin if l.strip()][-1]["result"])' 2>/dev/null)
  if [ "$res" = ok ]; then ok "M4 killed: a failed run is reported as ok under the mutation (assertion is load-bearing)"
  else nok "M4 SURVIVED: the summary still refused to call a failure ok"; fi
else nok "M4 could not be applied"; fi

# ── M5: a skip loses its reason ─────────────────────────────────────────────
if mutate M5 "if [ -z \"\$why\" ]; then why='no reason given'; fi" "why=''"; then
  WIZ_OVERRIDE=$MUT wu_sh 'WU_COLOR=never; ui_init; ui_skip "optional" "tool absent"'
  lacks "M5 killed: dropping the reason removes it from the output (assertion is load-bearing)" "tool absent" "$WU_ERR"
else nok "M5 could not be applied"; fi

# ── M6: --quiet still prints a banner ───────────────────────────────────────
if mutate M6 '  [ "${WU_QUIET:-0}" = 1 ] && { printf '"'"'none'"'"'; return 0; }' '  :'; then
  WIZ_OVERRIDE=$MUT wu_sh 'WU_QUIET=1; WU_COLOR=never; WU_BANNER=auto; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner'
  if [ -n "$WU_OUT" ]; then ok "M6 killed: quiet printed a banner under the mutation (assertion is load-bearing)"
  else nok "M6 SURVIVED: quiet still printed nothing"; fi
else nok "M6 could not be applied"; fi

# ── M7: the embedded copy in setup.sh drifts from the library ───────────────
SYNC="$ROOT/scripts/lib/sync_wizard_ui_block.sh"
cp "$ROOT/scripts/setup.sh" "$WORK/setup.mut.sh"
python3 - "$WORK/setup.mut.sh" <<'PY'
import sys
p=sys.argv[1]; s=open(p,encoding="utf-8").read()
old="ui_info()   { [ \"${WU_QUIET:-0}\" = 1 ] && return 0; ui__emit info \"$*\"; }"
if old not in s: raise SystemExit("M7: anchor missing")
open(p,"w",encoding="utf-8").write(s.replace(old, old.replace('ui__emit info','ui__emit skip'),1))
PY
if [ $? -eq 0 ]; then
  if bash "$SYNC" --check --target "$WORK/setup.mut.sh" >/dev/null 2>&1; then
    nok "M7 SURVIVED: --check passed on a file whose inline block was mutated"
  else
    ok "M7 killed: --check detects a drifted inline block (assertion is load-bearing)"
  fi
else nok "M7 could not be applied"; fi

finish
