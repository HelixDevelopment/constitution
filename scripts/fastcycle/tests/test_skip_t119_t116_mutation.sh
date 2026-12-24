#!/bin/bash
# Purpose : paired proof for the per-section honest SKIPs in test_token_stability_red.sh (T119) and
#           test_tool_deferral_red.sh (T116) (tracked CON-PENDING-T119-T116-IMPL). Each test runs from a throwaway
#           CONSUMER layout <fx>/constitution/scripts/fastcycle/tests (so ROOT = <fx>, as in a real consumer):
#             A absent artefacts       -> exit 77, named SKIP-SECTION lines, and the artefact-free sections STILL RAN
#             B present but broken     -> the test FAILs because of THAT artefact (a named FAIL line), never 77:
#                T119: unparseable thresholds.yaml, empty stability dir, dangling stability symlink,
#                      unreadable stability dir (skipped when running as root)
#                T116: deferral.yaml naming an unlistable capability, dangling deferral.yaml symlink
#             C misplaced              -> artefact under the canon root but not under ROOT FAILs (never SKIPs)
#             D present and good       -> T116 (a listable capability) exits 0; T119 (valid thresholds + evidence) exits 0
#             E no-op control          -> an unrelated file does not satisfy either test
#           T119 honesty: the test checks PRESENCE of stability evidence only; it does not judge its contents,
#           so no leg claims that garbage evidence FAILs.
# Usage   : bash test_skip_t119_t116_mutation.sh   Exit 0 = all held.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FC="$(cd "$HERE/.." && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'chmod -R u+rwx "$TMP" 2>/dev/null; rm -rf "${TMP:?}"' EXIT
trap 'exit 130' INT; trap 'exit 143' TERM; trap 'exit 129' HUP
FAIL=0; N=0
chk() { N=$((N+1)); if [ "$2" = "1" ]; then echo "PASS[$N]: $1"; else echo "FAIL[$N]: $1"; FAIL=$((FAIL+1)); fi; }
b() { [ "$1" = 0 ] && echo 1 || echo 0; }

mk() { # $1 name -> consumer root $TMP/$1 with the canon copy at $TMP/$1/constitution
  local c="$TMP/$1/constitution"; mkdir -p "$c/scripts/fastcycle/tests" "$c/scripts/skill_activation"
  cp "$HERE/test_token_stability_red.sh" "$HERE/test_tool_deferral_red.sh" "$c/scripts/fastcycle/tests/"
  cp -r "$HERE/lib" "$c/scripts/fastcycle/tests/lib"
  cp -r "$FC/lib" "$c/scripts/fastcycle/lib" 2>/dev/null
  cp "$FC/../skill_activation/"* "$c/scripts/skill_activation/" 2>/dev/null
  cp -r "$FC/../../skills" "$c/skills" 2>/dev/null
  cp "$FC/../portable_symlink_lib.sh" "$c/scripts/portable_symlink_lib.sh"; cp -r "$FC/../lib" "$c/scripts/lib" 2>/dev/null
  mkdir -p "$TMP/$1/config/fastcycle"
  echo "$TMP/$1"
}
run() { # $1 consumer-root $2 test ; sets RC OUT
  # host-limit: test-fixture per-command wall-clock cap of 120 s (5 s kill grace) on this fixture invocation so a hang fails the test, not the suite
  OUT="$(cd "$1/constitution" && timeout -k 5 120 bash "scripts/fastcycle/tests/$2" </dev/null 2>&1)"; RC=$?
}
has() { printf '%s\n' "$OUT" | grep -q -- "$1" && echo 1 || echo 0; }
TS=test_token_stability_red.sh; TD=test_tool_deferral_red.sh
STAB=qa-results/fastcycle/tokens/stability; GOODTHR='schema_version: 1
token_stability_tolerance_pct: 10'

# ---- A absent
C="$(mk a)"
run "$C" $TS
chk "A $TS: exit 77" "$([ "$RC" = 77 ] && echo 1 || echo 0)"
chk "A $TS: SKIP-SECTION names CON-PENDING-T119-T116-IMPL and the resolved ROOT" "$(has "SKIP-SECTION: T119 stability evidence (CON-PENDING-T119-T116-IMPL).*under $C")"
chk "A $TS: artefact-free sections still ran (>=8 PASS lines, 0 FAIL)" "$([ "$(printf '%s\n' "$OUT" | grep -c '^PASS')" -ge 8 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^FAIL')" = 0 ] && echo 1 || echo 0)"
run "$C" $TD
chk "A $TD: exit 77" "$([ "$RC" = 77 ] && echo 1 || echo 0)"
chk "A $TD: SKIP-SECTION names the tracker id and the resolved ROOT" "$(has "SKIP-SECTION: T116 deferral.yaml (CON-PENDING-T119-T116-IMPL).*under $C")"
chk "A $TD: artefact-free sections still ran (>=8 PASS lines, 0 FAIL)" "$([ "$(printf '%s\n' "$OUT" | grep -c '^PASS')" -ge 8 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^FAIL')" = 0 ] && echo 1 || echo 0)"

# ---- A2 an artefact-free section still FAILs when its mechanism breaks (the skip does not mask it)
C="$(mk a2)"; : > "$C/constitution/scripts/skill_activation/skill_activate.sh"
run "$C" $TD
chk "A2 $TD: broken engine (empty skill_activate.sh) FAILs in the artefact-free sections, not 77" "$([ "$RC" = 1 ] && echo 1 || echo 0)"

# ---- B present but broken
C="$(mk b1)"; echo 'not a number' > "$C/config/fastcycle/thresholds.yaml"; mkdir -p "$C/$STAB"; echo x > "$C/$STAB/e.json"
run "$C" $TS
chk "B1 $TS: unparseable thresholds.yaml FAILs because of it (rc 1, named FAIL)" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*thresholds\|^FAIL.*tolerance')" = 1 ] && echo 1 || echo 0)"
C="$(mk b2)"; echo "$GOODTHR" > "$C/config/fastcycle/thresholds.yaml"; mkdir -p "$C/$STAB"
run "$C" $TS
chk "B2 $TS: EMPTY stability dir is a FAIL (rc 1), never a SKIP" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*EMPTY')" = 1 ] && echo 1 || echo 0)"
C="$(mk b3)"; echo "$GOODTHR" > "$C/config/fastcycle/thresholds.yaml"; mkdir -p "$C/qa-results/fastcycle/tokens"; ln -s "$C/nowhere" "$C/$STAB"
run "$C" $TS
chk "B3 $TS: dangling stability symlink is a FAIL (rc 1), never 'absent'" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*unreadable or a dangling')" = 1 ] && echo 1 || echo 0)"
if [ "$(id -u)" != 0 ]; then
  C="$(mk b4)"; echo "$GOODTHR" > "$C/config/fastcycle/thresholds.yaml"; mkdir -p "$C/$STAB"; echo x > "$C/$STAB/e.json"; chmod 000 "$C/$STAB"
  run "$C" $TS; chmod 755 "$C/$STAB"
  chk "B4 $TS: unreadable stability dir is a FAIL (rc 1), never 'absent'" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*unreadable or a dangling')" = 1 ] && echo 1 || echo 0)"
fi
C="$(mk b5)"; printf 'deferred:\n  - zzz-no-such-capability-zzz\n' > "$C/config/fastcycle/deferral.yaml"
run "$C" $TD
chk "B5 $TD: a deferral naming an unlistable capability FAILs the real after-check (rc 1)" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*every capability named in config/fastcycle/deferral.yaml')" = 1 ] && echo 1 || echo 0)"
C="$(mk b6)"; ln -s "$C/nowhere.yaml" "$C/config/fastcycle/deferral.yaml"
run "$C" $TD
chk "B6 $TD: dangling deferral.yaml symlink is a FAIL (rc 1), never 'absent'" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*unreadable or a dangling')" = 1 ] && echo 1 || echo 0)"

# ---- C misplaced (artefact under the canon root, none under ROOT)
C="$(mk c1)"; mkdir -p "$C/constitution/$STAB"; echo x > "$C/constitution/$STAB/e.json"
run "$C" $TS
chk "C1 $TS: evidence only under the canon root FAILs as misplaced (rc 1)" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*misplaced')" = 1 ] && echo 1 || echo 0)"
C="$(mk c2)"; mkdir -p "$C/constitution/config/fastcycle"; printf 'deferred:\n  - x\n' > "$C/constitution/config/fastcycle/deferral.yaml"
run "$C" $TD
chk "C2 $TD: deferral.yaml only under the canon root FAILs as misplaced (rc 1)" "$([ "$RC" = 1 ] && [ "$(has '^FAIL.*misplaced')" = 1 ] && echo 1 || echo 0)"

# ---- D present and good (the checks really run and can PASS)
C="$(mk d1)"; echo "$GOODTHR" > "$C/config/fastcycle/thresholds.yaml"; mkdir -p "$C/$STAB"; echo x > "$C/$STAB/e.json"
run "$C" $TS
chk "D1 $TS: valid thresholds + non-empty evidence runs everything and exits 0 (no SKIP)" "$([ "$RC" = 0 ] && [ "$(has 'SKIP')" = 0 ] && echo 1 || echo 0)"
C="$(mk d2)"; mkdir -p "$C/.helix/skills/legit-cap"
printf -- '---\nname: legit-cap\ndescription: fixture\n---\nbody\n' > "$C/.helix/skills/legit-cap/SKILL.md"
printf 'schema_version: 1\ncore:\n  - nothing-core\nsources:\n  - .helix/skills\n' > "$C/.helix/skill-manifest.yaml"
printf 'deferred:\n  - legit-cap\n' > "$C/config/fastcycle/deferral.yaml"
run "$C" $TD
chk "D2 $TD: a listable on-demand capability exits 0, no SKIP" "$([ "$RC" = 0 ] && [ "$(has 'SKIP')" = 0 ] && echo 1 || echo 0)"

# ---- E no-op control
C="$(mk e)"; echo x > "$C/config/fastcycle/other.yaml"; mkdir -p "$C/qa-results/fastcycle/tokens"
run "$C" $TS; chk "E $TS: unrelated files still SKIP (77), never PASS" "$([ "$RC" = 77 ] && echo 1 || echo 0)"
run "$C" $TD; chk "E $TD: unrelated files still SKIP (77), never PASS" "$([ "$RC" = 77 ] && echo 1 || echo 0)"

echo "SUMMARY pass=$((N - FAIL)) fail=$FAIL total=$N"
[ "$FAIL" -eq 0 ]
