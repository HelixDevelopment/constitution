#!/usr/bin/env bash
# tests/wizard_ui/test_banner.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves the banner degradation matrix of scripts/lib/wizard_ui.sh holds, and in
#   particular the property an operator cares about in automation: NO escape
#   sequence and NO carriage return ever reaches a stream that is not a terminal.
#   Off a TTY the log must be clean text a CI system can store and a test can grep.
#
#   Covered rows of the matrix:
#     never / --no-banner            -> nothing
#     always (off a TTY)             -> full art, ONE static frame, no animation
#     auto  + TTY                    -> art (animated)
#     auto  + no TTY                 -> one title line, no art
#     auto  + TERM=dumb              -> one title line
#     auto  + CI set                 -> one title line
#     auto  + quiet                  -> nothing
#     art requested but unreadable    -> title + an honest reason, never a blank box
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/test_banner.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 all passed (skips allowed, each with a reason) · 1 a real failure.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.201 (degradation states a reason), §11.4.289 (the art is real or it is
#   absent — never a stand-in), §11.4.50 (determinism), §11.4.69 (a platform with
#   no pty is a SKIP with a reason, never a silent pass).
#   Docs: docs/scripts/wizard_ui.md
# Classification: universal (§11.4.17).
set -uo pipefail
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
wu_root
wu_work

ART="$ROOT/scripts/lib/logo_ascii.txt"

echo "== the generated art exists and carries provenance =="
if [ -r "$ART" ]; then
  ok "art data file present"
  contains "art records its source logo" "source: assets/helix-seal-512.png" "$(cat "$ART")"
  contains "art records the source sha256" "source-sha256: " "$(cat "$ART")"
  contains "art has an art marker" "--- art ---" "$(cat "$ART")"
  art_rows=$(sed -n '/^--- art ---$/,$p' "$ART" | sed '1d' | grep -c '' || true)
  if [ "$art_rows" -ge 8 ]; then ok "art has $art_rows rows (non-degenerate)"; else nok "art has only $art_rows rows (degenerate?)"; fi
else
  nok "art data file present ($ART missing)"
  art_rows=0
fi

echo "== never -> nothing at all =="
wu_sh 'WU_COLOR=never; WU_BANNER=never; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "sub"'
eq "never prints nothing" "" "$WU_OUT"

echo "== always off a TTY -> full art, one static frame, no control bytes =="
wu_sh 'WU_COLOR=never; WU_BANNER=always; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "sub"'
n=$(printf '%s\n' "$WU_OUT" | grep -c '' || true)
if [ "$n" -ge 8 ]; then ok "always emits the art ($n lines)"; else nok "always emits the art (got $n lines)"; fi
if wu_has_esc "$WU_OUT"; then nok "always off-TTY emits no ESC"; else ok "always off-TTY emits no ESC"; fi
if wu_has_cr "$WU_OUT"; then nok "always off-TTY emits no CR"; else ok "always off-TTY emits no CR"; fi

echo "== auto off a TTY -> one title line, no art =="
wu_sh 'WU_COLOR=never; WU_BANNER=auto; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "install wizard"'
eq "auto off-TTY is one line" "1" "$(printf '%s\n' "$WU_OUT" | grep -c '' || true)"
contains "auto off-TTY names the project" "Helix Constitution" "$WU_OUT"
contains "auto off-TTY carries the subtitle" "install wizard" "$WU_OUT"
if wu_has_esc "$WU_OUT"; then nok "auto off-TTY emits no ESC"; else ok "auto off-TTY emits no ESC"; fi

echo "== auto + TERM=dumb -> title only =="
wu_sh 'TERM=dumb; WU_COLOR=auto; WU_BANNER=auto; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner'
eq "TERM=dumb degrades to one line" "1" "$(printf '%s\n' "$WU_OUT" | grep -c '' || true)"
if wu_has_esc "$WU_OUT"; then nok "TERM=dumb emits no ESC"; else ok "TERM=dumb emits no ESC"; fi

echo "== auto + CI -> title only (an animated banner in a CI log is a defect) =="
wu_sh 'CI=1; WU_COLOR=never; WU_BANNER=auto; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner'
eq "CI degrades to one line" "1" "$(printf '%s\n' "$WU_OUT" | grep -c '' || true)"
if wu_has_esc "$WU_OUT"; then nok "CI emits no ESC"; else ok "CI emits no ESC"; fi

echo "== auto + quiet -> nothing =="
wu_sh 'WU_QUIET=1; WU_COLOR=never; WU_BANNER=auto; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner'
eq "quiet prints no banner" "" "$WU_OUT"

echo "== art requested but unreadable -> title + an honest reason =="
wu_sh 'WU_COLOR=never; WU_BANNER=always; WU_ART_FILE="/nonexistent/logo_ascii.txt"; ui_init; ui_banner'
contains "unreadable art still names the project" "Helix Constitution" "$WU_OUT"
contains "unreadable art states its reason" "banner art unavailable" "$WU_OUT"
if wu_has_esc "$WU_OUT"; then nok "unreadable art emits no ESC"; else ok "unreadable art emits no ESC"; fi

echo "== animation only on a real terminal =="
if wu_have_pty; then
  cat >"$WORK/snippet" <<'EOS'
WU_COLOR=never; WU_BANNER=auto; WU_BANNER_DELAY=0; ui_init; ui_banner "pty"
EOS
  wu_on_pty ignored
  n=$(printf '%s\n' "$WU_OUT" | grep -c '' || true)
  if [ "$n" -ge 8 ]; then ok "a TTY gets the art ($n lines)"; else nok "a TTY gets the art (got $n lines)"; fi
  contains "a TTY is told the project" "Helix Constitution" "$WU_OUT"
else
  skip "pty banner test: this platform has no 'script' command (§11.4.69)"
fi

echo "== determinism: the static banner is byte-identical across 3 runs =="
wu_sh 'WU_COLOR=never; WU_BANNER=always; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "s"'; b1=$WU_OUT
wu_sh 'WU_COLOR=never; WU_BANNER=always; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "s"'; b2=$WU_OUT
wu_sh 'WU_COLOR=never; WU_BANNER=always; WU_ART_FILE="'"$ART"'"; ui_init; ui_banner "s"'; b3=$WU_OUT
if [ "$b1" = "$b2" ] && [ "$b2" = "$b3" ]; then ok "3 banner runs identical"; else nok "3 banner runs identical"; fi

echo "== the generator and its output agree (reproducibility) =="
if command -v python3 >/dev/null 2>&1 && python3 -c 'import PIL' 2>/dev/null; then
  chk_out=$(cd "$ROOT" && python3 scripts/lib/gen_logo_ascii.py --check 2>&1); chk_rc=$?
  eq "gen_logo_ascii --check passes" 0 "$chk_rc"
else
  skip "generator freshness check: python3+Pillow unavailable (§11.4.69)"
fi

finish
