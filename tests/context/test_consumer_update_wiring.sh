#!/usr/bin/env bash
# tests/context/test_consumer_update_wiring.sh
#
# Purpose : proves the read-only consumer import-form check is wired into scripts/update.sh
#           (context-efficiency WP12): an unsafe consumer (thin import, carriers flipped to core, no
#           registered hooks) is WARNED about with the fix command; a pinned or safe consumer is not;
#           the check never writes CLAUDE.md and never fails the update.
# Usage   : bash tests/context/test_consumer_update_wiring.sh [path-to-update.sh]
# Inputs  : the repository this file lives in (read-only). Fixtures are throwaway git repositories
#           under one mktemp -d sandbox; env -i with a temporary HOME; --no-fetch --no-hook.
# Outputs : "ok"/"FAIL" per case and "RESULT: P passed, F failed".
# Exit    : 0 all pass | 1 a case failed | 2 environment.
# Side-effects: one sandbox dir, removed by a guarded trap.
# Deps    : bash, git, sha256sum.
# Cross-refs: scripts/update.sh, scripts/context/consumer_mode.sh, §11.4.289 (real update.sh on a
#             real git fixture; no stub of the code under test), §11.4.287.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
UPD="${1:-$REPO/scripts/update.sh}"
SB="$(mktemp -d "${TMPDIR:-/tmp}/cmupd.XXXXXX")" || exit 2
case "$SB" in /*/cmupd.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'chmod -R u+rwx -- "${SB:?}" 2>/dev/null; rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 500))" ;; esac; }
hasnt() { case "$3" in *"$2"*) bad "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }
HOMEDIR="$SB/home"; mkdir -p "$HOMEDIR"

mk() { # NAME FORM(core|full) IMPORT(thin|pin) -> root in $R
  R="$SB/$1"; local C="$R/submodules/constitution"
  mkdir -p "$C/scripts/context" "$C/carriers/full" "$C/config"
  cp "$REPO/scripts/context/consumer_mode.sh" "$C/scripts/context/"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$C/scripts/post_update_hook.sh"
  printf '# Canon (fixture)\n\n## Overview\n' >"$C/carriers/full/CLAUDE.full.md"
  printf '# Canon (fixture)\n\n## Overview\n' >"$C/Constitution.md"
  if [ "$2" = full ]; then cp "$C/carriers/full/CLAUDE.full.md" "$C/CLAUDE.md"; else printf '# core\n\n## Overview\n' >"$C/CLAUDE.md"; fi
  printf 'CLAUDE.md\t%s\tcarriers/full/CLAUDE.full.md\n' "$2" >"$C/config/carrier_forms.tsv"
  local imp="@submodules/constitution/CLAUDE.md"; [ "$3" = pin ] && imp="@submodules/constitution/carriers/full/CLAUDE.full.md"
  printf '## INHERITED FROM submodules/constitution/CLAUDE.md\n\n%s\n\nProject rules.\n' "$imp" >"$R/CLAUDE.md"
  git -C "$R" init -q; git -C "$R" add -A
  git -C "$R" -c user.name=t -c user.email=t@example.invalid commit -q -m fixture
}
run_upd() { OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C CONSTITUTION_JEV_HOOK=off bash "$UPD" --root "$1" --no-fetch --no-hook 2>&1)"; RC=$?; }
sha() { sha256sum -- "$1" | cut -d' ' -f1; }

mk unsafe core thin; b=$(sha "$R/CLAUDE.md"); run_upd "$R"
[ "$RC" -eq 0 ] && ok "W1 update exits 0 despite an unsafe consumer" || bad "W1 exit $RC: $OUT"
has "W1 warning names the consumer import form" "consumer import form" "$OUT"
has "W1 warning carries the fix command" "consumer_mode.sh pin-full" "$OUT"
ERRONLY="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C CONSTITUTION_JEV_HOOK=off bash "$UPD" --root "$R" --no-fetch --no-hook 2>&1 >/dev/null)"
has "W1 the unsafe verdict is a warning on stderr, not a normal line" "consumer import form" "$ERRONLY"
[ "$b" = "$(sha "$R/CLAUDE.md")" ] && ok "W1 CLAUDE.md untouched" || bad "W1 CLAUDE.md changed"

mk pinned core pin; b=$(sha "$R/CLAUDE.md"); run_upd "$R"
[ "$RC" -eq 0 ] && ok "W2 update exits 0 on a pinned consumer" || bad "W2 exit $RC: $OUT"
has "W2 reports the import form" "consumer import form" "$OUT"
hasnt "W2 no fix command for a pinned consumer" "pin-full --root" "$OUT"
[ "$b" = "$(sha "$R/CLAUDE.md")" ] && ok "W2 CLAUDE.md untouched" || bad "W2 CLAUDE.md changed"

mk full full thin; run_upd "$R"
has "W3 thin import while carriers are full: reported ok, not unsafe" "ok: thin import" "$OUT"
hasnt "W3 no unsafe warning" "unsafe:" "$OUT"

mk dry core thin; OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C CONSTITUTION_JEV_HOOK=off bash "$UPD" --root "$R" --no-fetch --no-hook --dry-run 2>&1)"
hasnt "W4 --dry-run skips the check" "consumer import form" "$OUT"

# W5: a check that stalls is bounded (HELIX_CTX_CHECK_TIMEOUT): the update ends, exits 0, warns, and does not wait for it
mk slow core thin; printf '#!/usr/bin/env bash\nexec sleep 40\n' >"$R/submodules/constitution/scripts/context/consumer_mode.sh"
t0=$(date +%s); OUT="$(env -i PATH=/usr/bin:/bin HOME="$HOMEDIR" TMPDIR="$SB" LC_ALL=C CONSTITUTION_JEV_HOOK=off HELIX_CTX_CHECK_TIMEOUT=2 bash "$UPD" --root "$R" --no-fetch --no-hook 2>&1)"; RC=$?; el=$(( $(date +%s) - t0 ))
[ "$RC" -eq 0 ] && ok "W5 update exits 0 when the check stalls" || bad "W5 exit $RC"
[ "$el" -lt 25 ] && ok "W5 the update did not wait for the stalled check (${el}s)" || bad "W5 waited ${el}s"
has "W5 the timeout is reported" "timed out" "$OUT"

echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
