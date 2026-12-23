#!/bin/bash
# Purpose : paired proof for the honest-SKIP branch of test_token_stability_red.sh (T119) and
#           test_tool_deferral_red.sh (T116) (tracked CON-PENDING-T119-T116-IMPL). Each test is copied into a
#           throwaway fixture tree laid out like the repo (so its ROOT resolves to the fixture) and run:
#             A absent prerequisite            -> exit 77, last line "SKIP reason=..." naming the tracker id
#             B prerequisite present but broken -> NOT 77 and nonzero (the SKIP cannot mask a present artefact)
#             C no-op control: a fabricated unrelated file does not make either test skip/pass
# Usage   : bash test_skip_t119_t116_mutation.sh   Exit 0 = all held.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "${TMP:?}"' EXIT
FAIL=0; N=0
chk() { N=$((N+1)); if [ "$2" = "1" ]; then echo "PASS[$N]: $1"; else echo "FAIL[$N]: $1"; FAIL=$((FAIL+1)); fi; }

mk() { # $1 = fixture name; copies both tests into <fx>/scripts/fastcycle/tests
  # the tests resolve ROOT as <tests>/../../.. (one level above the scripts/ parent), so the fixture
  # root is <fx>/r and the tests live in <fx>/r/scripts/fastcycle/tests
  local fx="$TMP/$1/r"; mkdir -p "$fx/scripts/fastcycle/tests" "$TMP/$1/config/fastcycle"
  cp "$HERE/test_token_stability_red.sh" "$HERE/test_tool_deferral_red.sh" "$fx/scripts/fastcycle/tests/"
  echo "$TMP/$1"  # the consumer root the tests resolve as ROOT
}
run() { # $1 fx $2 test ; sets RC, LAST
  OUT="$(cd "$1" && timeout -k 5 120 bash "$1/r/scripts/fastcycle/tests/$2" </dev/null 2>&1)"; RC=$?
  LAST="$(printf '%s\n' "$OUT" | tail -n 1)"
}

# A: absent prerequisites
FX="$(mk a)"
for t in test_token_stability_red.sh test_tool_deferral_red.sh; do
  run "$FX" "$t"
  chk "A $t: absent prerequisite exits 77" "$([ "$RC" = 77 ] && echo 1 || echo 0)"
  chk "A $t: last line is a SKIP with closed-set reason and tracker id" \
    "$(printf '%s' "$LAST" | grep -q '^SKIP reason=topology_unsupported .*CON-PENDING-T119-T116-IMPL' && echo 1 || echo 0)"
done

# B: present but broken (empty-content/garbage artefacts, no thresholds, no engine)
FX="$(mk b)"
mkdir -p "$FX/qa-results/fastcycle/tokens/stability"; echo garbage > "$FX/qa-results/fastcycle/tokens/stability/x.json"
printf 'not: [valid\n' > "$FX/config/fastcycle/deferral.yaml"
for t in test_token_stability_red.sh test_tool_deferral_red.sh; do
  run "$FX" "$t"
  chk "B $t: present-but-broken artefact is NOT skipped (rc!=77)" "$([ "$RC" != 77 ] && echo 1 || echo 0)"
  chk "B $t: present-but-broken artefact FAILs (rc!=0)" "$([ "$RC" != 0 ] && echo 1 || echo 0)"
  chk "B $t: no SKIP line printed when the artefact is present" "$(printf '%s\n' "$OUT" | grep -q '^SKIP' && echo 0 || echo 1)"
done

# C: no-op control: unrelated files do not trigger real checks or a PASS
FX="$(mk c)"; mkdir -p "$FX/qa-results/fastcycle/tokens"; echo x > "$FX/config/fastcycle/other.yaml"
for t in test_token_stability_red.sh test_tool_deferral_red.sh; do
  run "$FX" "$t"
  chk "C $t: unrelated file still skips (77), never PASS" "$([ "$RC" = 77 ] && echo 1 || echo 0)"
done

echo "SUMMARY pass=$((N - FAIL)) fail=$FAIL total=$N"
[ "$FAIL" -eq 0 ]
