#!/usr/bin/env bash
# Purpose:  Prove scripts/testing/verify_readme_badge_images.sh actually refuses a README badge whose image
#           does not exist, and accepts one that does.
#
#           Why this exists (measured 2026-12-04): the README carried
#               [![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/...)
#           and that URL is NOT an image endpoint — it answered `HTTP 429 text/html` with a bot-protection
#           page (obfuscated JS with mouse-motion probes). GitHub therefore rendered a broken image, which is
#           exactly what the operator reported. Nothing in the repository noticed, because every other badge
#           check compares TEXT (`compute_badges.sh --check`) and never opens the URL it renders.
#
#           The load-bearing rule this test pins is OFFLINE and deterministic (§11.4.6): a badge image must be
#           either shields.io (the host every working badge in the row already uses) or a vendored asset that
#           really exists on disk. That rule alone catches the DeepWiki defect with no network at all.
#
# Usage:    bash tests/testing/test_verify_readme_badge_images.sh
# Outputs:  PASS/FAIL lines and a total; exit 0 iff every case passed
# Side-effects: writes only inside a mktemp fixture directory
# Dependencies: bash, python3 (no network required; the online probe is exercised only if it answers)
# Cross-references: docs/scripts/verify_readme_badge_images.md, §11.4.259, §11.4.262, §11.4.273, §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -P "$HERE/../.." && pwd)"
VERIFY="$ROOT/scripts/testing/verify_readme_badge_images.sh"

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$*"; }

[ -f "$VERIFY" ] || { bad "scripts/testing/verify_readme_badge_images.sh does not exist"; printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"; exit 1; }
bash -n "$VERIFY" || { bad "the verifier does not parse"; printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"; exit 1; }

FIX="$(mktemp -d)"; trap 'rm -rf "$FIX"' EXIT
GOOD_ROW='[![Version](https://img.shields.io/badge/version-v1-green)](x) [![Readiness](https://img.shields.io/badge/readiness-ready-green)](y)'

# --- case 1: golden-GOOD — a row of shields.io badges plus an existing vendored asset passes -----------
mkdir -p "$FIX/good/assets"; printf '<svg xmlns="http://www.w3.org/2000/svg"></svg>\n' >"$FIX/good/assets/tag.svg"
printf '# r\n\n%s [![Local](assets/tag.svg)](z)\n' "$GOOD_ROW" >"$FIX/good/README.md"
if out="$(bash "$VERIFY" --root "$FIX/good" --offline 2>&1)"; then
    ok "golden-GOOD: shields.io badges and an existing vendored asset pass"
else
    bad "golden-GOOD was refused: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-240)"
fi

# --- case 2: golden-BAD — the exact DeepWiki URL that broke must be refused -----------------------------
mkdir -p "$FIX/bad"; printf '# r\n\n%s [![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/x/y)\n' "$GOOD_ROW" >"$FIX/bad/README.md"
if out="$(bash "$VERIFY" --root "$FIX/bad" --offline 2>&1)"; then
    bad "golden-BAD passed: a badge pointing at deepwiki.com/badge.svg (a bot-gated HTML page, not an image) was accepted"
else
    case "$out" in
        *deepwiki.com/badge.svg*) ok "golden-BAD refused and the offending URL is named" ;;
        *) bad "golden-BAD was refused but the offending URL is not named: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-240)" ;;
    esac
fi

# --- case 3: a vendored asset that does NOT exist on disk is refused -----------------------------------
mkdir -p "$FIX/ghost"; printf '# r\n\n[![Ghost](assets/not-there.svg)](z)\n' >"$FIX/ghost/README.md"
if bash "$VERIFY" --root "$FIX/ghost" --offline >/dev/null 2>&1; then
    bad "a badge pointing at a vendored asset that does not exist was accepted"
else
    ok "a badge pointing at a missing vendored asset is refused"
fi

# --- case 4: the real repository passes (the live contract of this tree) ------------------------------
if out="$(bash "$VERIFY" --root "$ROOT" --offline 2>&1)"; then
    ok "the repository's own README badge row passes the offline rule"
else
    bad "the repository's own README badge row FAILS the offline rule: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"
fi

# --- case 5: paired MUTATION — reintroducing the broken URL must make the check fail -------------------
# Applied to a COPY of the repository's README so the tree is never modified.
MUT_R="$FIX/mutroot"; mkdir -p "$MUT_R"
cp "$ROOT/README.md" "$MUT_R/README.md" 2>/dev/null
sed -i 's#https://img.shields.io/badge/version-[^)]*#https://deepwiki.com/badge.svg#' "$MUT_R/README.md" 2>/dev/null
if cmp -s "$MUT_R/README.md" "$ROOT/README.md"; then
    bad "could not build the mutation (no shields.io version badge to swap)"
elif bash "$VERIFY" --root "$MUT_R" --offline >/dev/null 2>&1; then
    bad "mutation survived: swapping a working badge for the broken deepwiki URL still passed"
else
    ok "mutation killed: reintroducing a non-image badge URL fails the check"
fi

# --- case 6: a badge-free README is not a failure (nothing to verify) ---------------------------------
mkdir -p "$FIX/none"; printf '# r\n\nNo badges here.\n' >"$FIX/none/README.md"
if bash "$VERIFY" --root "$FIX/none" --offline >/dev/null 2>&1; then
    ok "a README with no badge images passes (nothing to verify, not an error)"
else
    bad "a README with no badge images was treated as an error"
fi

# --- case 7: online mode is honest — a PASS requires real image bytes, never a bare 200 ---------------
# Only runs when the network is actually reachable; otherwise it SKIPs with a reason (§11.4.3).
if curl -sS -o /dev/null --max-time 8 https://img.shields.io/badge/x-y-green 2>/dev/null; then
    if out="$(bash "$VERIFY" --root "$FIX/bad" 2>&1)"; then
        bad "online mode accepted the deepwiki badge (429 text/html is not an image)"
    else
        ok "online mode refuses a URL that answers with HTML instead of an image"
    fi
    if out="$(bash "$VERIFY" --root "$FIX/good" 2>&1)"; then
        ok "online mode accepts the golden-GOOD row (real image bytes)"
    else
        bad "online mode refused the golden-GOOD row: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-240)"
    fi
else
    printf 'SKIP  online mode (network unreachable from here; reason=network_absent, §11.4.69)\n'
fi

printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
