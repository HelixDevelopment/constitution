#!/usr/bin/env bash
# tests/context/test_consumer_hook_step.sh
#
# Purpose : proves post_update_hook.sh STEP 4h (check_consumer_mode, context-efficiency WP12) on throwaway fixtures: the REAL function
#           text is cut out of the real script and run with the hook's own helper names (header / info / warn / WARNINGS) against a
#           fixture consumer. It is read-only, never fails the hook (return 0 in every case), reports an unsafe consumer as a
#           WARNING that carries the fix command, skips a constitution that is its own root, is time-limited and detaches stdin.
#           The step is also checked to be wired into BOTH paths of main (no-change pull and full run).
# Usage   : bash tests/context/test_consumer_hook_step.sh [path-to-post_update_hook.sh]
# Inputs  : the repository this file lives in (read-only).
# Outputs : "ok"/"FAIL" per case and "RESULT: P passed, F failed".
# Exit    : 0 all pass | 1 a case failed | 2 environment.
# Side-effects: one sandbox directory, removed by a guarded trap.
# Deps    : bash, awk, git, sha256sum.
# Cross-refs: scripts/post_update_hook.sh STEP 4h, scripts/context/consumer_mode.sh, §11.4.289 (honest boundary: the function is run on
#             a fixture; the whole hook, which runs about twenty other steps, is NOT run here), §11.4.287.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
HOOK="${1:-$REPO/scripts/post_update_hook.sh}"
SB="$(mktemp -d "${TMPDIR:-/tmp}/cmhook.XXXXXX")" || exit 2
case "$SB" in /*/cmhook.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'chmod -R u+rwx -- "${SB:?}" 2>/dev/null; rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 400))" ;; esac; }
hasnt() { case "$3" in *"$2"*) bad "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }
sha() { sha256sum -- "$1" | cut -d' ' -f1; }
HOMEDIR="$SB/home"; mkdir -p "$HOMEDIR"

# the real function text
awk '/^check_consumer_mode\(\) \{/ { on = 1 } on { print } on && /^}/ { exit }' "$HOOK" >"$SB/func.sh"
[ -s "$SB/func.sh" ] && ok "S0 check_consumer_mode found in the hook" || { bad "S0 check_consumer_mode not found in $HOOK"; echo "RESULT: $pass passed, $fail failed"; exit 1; }
cat >"$SB/harness.sh" <<'H'
header() { echo "HEADER $*"; }
info()   { echo "INFO $*"; }
warn()   { echo "WARN $*"; }
WARNINGS=()
. "$1"
CONST_DIR="$2"; PROJECT_ROOT="$3"
check_consumer_mode; rc=$?
echo "STEP-RC=$rc WARNINGS=${#WARNINGS[@]}"
for w in "${WARNINGS[@]+"${WARNINGS[@]}"}"; do echo "WARNING-ENTRY $w"; done
H
N=0
mk() { # FORM IMPORT(thin|pin) -> R, C
  N=$((N+1)); R="$SB/p$N"; C="$R/submodules/constitution"; mkdir -p "$C/scripts/context" "$C/carriers/full" "$C/config"
  cp "$REPO/scripts/context/consumer_mode.sh" "$C/scripts/context/"
  printf '# c\n' >"$C/Constitution.md"; printf '# f\n' >"$C/carriers/full/CLAUDE.full.md"
  if [ "$1" = full ]; then cp "$C/carriers/full/CLAUDE.full.md" "$C/CLAUDE.md"; else printf '# core\n' >"$C/CLAUDE.md"; fi
  printf 'CLAUDE.md\t%s\tx\n' "$1" >"$C/config/carrier_forms.tsv"
  local imp="@submodules/constitution/CLAUDE.md"; [ "$2" = pin ] && imp="@submodules/constitution/carriers/full/CLAUDE.full.md"
  printf '## INHERITED FROM submodules/constitution/CLAUDE.md\n\n%s\n' "$imp" >"$R/CLAUDE.md"
}
step() { # CONST PROJECT [extra env...] -> OUT
  local c="$1" p="$2"; shift 2
  OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C "$@" bash "$SB/harness.sh" "$SB/func.sh" "$c" "$p" 2>&1)"
}

mk core thin; b="$(sha "$R/CLAUDE.md")"; step "$C" "$R"
has "S1 an unsafe consumer: the step returns 0 (never fails the hook)" "STEP-RC=0" "$OUT"
has "S1 ... as a WARNING that carries the fix command" "consumer_mode.sh pin-full --root" "$OUT"
has "S1 ... shown as a WARN line (not INFO)" "WARN consumer import form" "$OUT"
has "S1 ... recorded in WARNINGS" "WARNING-ENTRY consumer import form unsafe" "$OUT"
[ "$b" = "$(sha "$R/CLAUDE.md")" ] && ok "S1 CLAUDE.md untouched (read-only)" || bad "S1 CLAUDE.md changed"
[ ! -e "$R/.git" ] && [ -z "$(find "$R" -name 'helix-consumer-mode' -o -name '.helix-consumer-mode' | head -1)" ] && ok "S1 no backup store was created" || bad "S1 a backup store exists"
mk core pin; step "$C" "$R"
has "S2 a pinned consumer: step returns 0" "STEP-RC=0" "$OUT"; has "S2 ... no warning" "WARNINGS=0" "$OUT"; hasnt "S2 ... no WARN line" "WARN " "$OUT"
mk full thin; step "$C" "$R"; has "S3 thin import while carriers are full: info, no warning" "WARNINGS=0" "$OUT"
mk core thin; step "$C" "$C"; has "S4 PROJECT_ROOT is the constitution itself: skipped, rc 0" "not a consumer" "$OUT"; has "S4 ... no warning" "WARNINGS=0" "$OUT"
mk core thin; rm -f -- "${C:?}/scripts/context/consumer_mode.sh"; step "$C" "$R"; has "S5 the check script absent: skipped, rc 0" "STEP-RC=0" "$OUT"; has "S5 ... says so" "not part of this checkout" "$OUT"
mk core thin; mkdir -p "$SB/not-a-project"; step "$C" "$SB/not-a-project"; has "S6 a project without a constitution (exit 3): rc 0, no warning" "WARNINGS=0" "$OUT"
# a check that hangs or reads stdin
mk core thin; printf '#!/usr/bin/env bash\nexec sleep 40\n' >"$C/scripts/context/consumer_mode.sh"
t0=$(date +%s); step "$C" "$R" HELIX_CTX_CHECK_TIMEOUT=2; el=$(( $(date +%s) - t0 ))
has "S7 a stalled check: step returns 0" "STEP-RC=0" "$OUT"; has "S7 ... reports the timeout" "timed out" "$OUT"; has "S7 ... as a WARN line, not info" "WARN consumer import form: the check timed out" "$OUT"; has "S7 ... and records it" "WARNING-ENTRY consumer import form check timed out" "$OUT"
[ "$el" -lt 25 ] && ok "S7 ... and did not wait for it (${el}s)" || bad "S7 waited ${el}s"
mk core thin; printf '#!/usr/bin/env bash\ncat >/dev/null\necho read-stdin-done\n' >"$C/scripts/context/consumer_mode.sh"
mkfifo "$SB/stdin.fifo"; exec 8<>"$SB/stdin.fifo"
t0=$(date +%s); OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" HELIX_CTX_CHECK_TIMEOUT=8 bash "$SB/harness.sh" "$SB/func.sh" "$C" "$R" <&8 2>&1)"; el=$(( $(date +%s) - t0 )); exec 8<&-
[ "$el" -lt 5 ] && ok "S8 stdin is detached: a check that reads it does not block (${el}s)" || bad "S8 blocked ${el}s on stdin"
mk core thin; printf '#!/usr/bin/env bash\nexit 7\n' >"$C/scripts/context/consumer_mode.sh"; step "$C" "$R"
has "S9 a crashing check (exit 7): rc 0 and a warning" "STEP-RC=0" "$OUT"; has "S9 ... shown as a WARN line" "WARN consumer import form" "$OUT"; has "S9 ... recorded" "WARNING-ENTRY consumer import form unsafe (check exit 7)" "$OUT"
# wiring: both paths of main run the step
nrun="$(awk '/^main\(\) \{/ { on = 1 } on && /run_step check_consumer_mode/ { n++ } END { print n+0 }' "$HOOK")"
[ "$nrun" = 2 ] && ok "S10 main runs check_consumer_mode in both the no-change path and the full path" || bad "S10 run_step check_consumer_mode appears $nrun time(s) in main"
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
