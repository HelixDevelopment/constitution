#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/release/changelog_edit.py — the CHANGELOG surgery that guarantees
#           the structure `tag_and_release.sh` demands: the FIRST `## ` heading is the tag being released.
#
#           Why it exists: measured 2026-12-04, a promotion that edited the heading "wherever the Unreleased
#           heading happened to be" left an older release first, so the tagger refused with
#           "unknown argument: --yes" ... no — with a heading check; the release stopped after pushing.
#
# Usage:    bash tests/release/test_changelog_edit.sh
# Inputs:   scripts/release/changelog_edit.py
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures in a mktemp -d removed by a trap
# Dependencies: bash, python3, mktemp
# Cross-references: docs/scripts/changelog_edit.md, §11.4.151, §11.4.230(F.4), §1.1
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOL="$REPO/scripts/release/changelog_edit.py"
[ -f "$TOOL" ] || { printf 'FATAL: %s missing\n' "$TOOL"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/changelog-edit-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
first_heading() { grep -m1 '^## ' "$1"; }

# a changelog shaped like the real one: prose first, then releases newest-first, Unreleased in the middle
mk() {
    cat >"$1" <<'EOF'
# Changelog

Some introductory prose that must survive.

## helixconstitution-v73.5 — 2026-12-04 — PROVISIONAL pre-release

- older release notes

## Unreleased — 2026-12-01 — development toward helixconstitution-v73.5

- the pending work

## helixconstitution-v73.4 — 2026-11-18 — release

- oldest
EOF
}

# --- 1. promote puts the TAG heading FIRST (the tagger's hard requirement) ---
C1="$W/c1"; mk "$C1"
python3 "$TOOL" promote "$C1" helixconstitution-v73.6 "PROVISIONAL pre-release" helixconstitution-v73.7 2026-12-04 \
    && ok "promote exits 0" || bad "promote failed"
check "the first ## heading is the released tag" "$(first_heading "$C1" | cut -c1-30)" "## helixconstitution-v73.6 — 2"
case "$(cat "$C1")" in
    *"introductory prose that must survive"*) ok "the preamble before the first heading is preserved" ;;
    *) bad "the preamble was lost" ;;
esac
check "the pending Unreleased work was merged into the release (not dropped)" \
    "$(grep -c 'the pending work' "$C1")" "1"
check "the older release is still present" "$(grep -c 'helixconstitution-v73.4' "$C1")" "1"
check "exactly one Unreleased heading exists after promote" "$(grep -c '^## Unreleased' "$C1")" "1"
case "$(cat "$C1")" in
    *"development toward helixconstitution-v73.7"*) ok "the next cycle names the version AFTER the release" ;;
    *) bad "the next cycle names the wrong version" ;;
esac
# the Unreleased heading must sit AFTER the release heading, or the tagger sees Unreleased first
rel_line=$(grep -n '^## helixconstitution-v73.6' "$C1" | cut -d: -f1)
unr_line=$(grep -n '^## Unreleased' "$C1" | cut -d: -f1)
if [ "${rel_line:-0}" -lt "${unr_line:-0}" ]; then ok "Unreleased follows the release heading"; else bad "Unreleased precedes the release heading"; fi

# --- 2. promote is IDEMPOTENT (a re-run after a partial failure must not duplicate) ---
before_sum="$(grep -c '^## ' "$C1")"
python3 "$TOOL" promote "$C1" helixconstitution-v73.6 "PROVISIONAL pre-release" helixconstitution-v73.7 2026-12-04
check "a second promote adds no heading (idempotent)" "$(grep -c '^## ' "$C1")" "$before_sum"
check "a second promote keeps one v73.6 heading" "$(grep -c '^## helixconstitution-v73.6' "$C1")" "1"

# --- 3. handover rewrites a heading that names the wrong version, and never adds a second ---
C3="$W/c3"; mk "$C3"
python3 "$TOOL" handover "$C3" helixconstitution-v73.9 2026-12-04 && ok "handover exits 0" || bad "handover failed"
check "handover leaves exactly one Unreleased heading" "$(grep -c '^## Unreleased' "$C3")" "1"
case "$(cat "$C3")" in
    *"toward helixconstitution-v73.9"*) ok "handover renamed the cycle to the requested version" ;;
    *) bad "handover did not rename the cycle" ;;
esac
check "handover did not disturb the first heading" "$(first_heading "$C3" | cut -c1-30)" "## helixconstitution-v73.5 — 2"

# --- 4. a changelog with NO release heading is refused (nothing to anchor against) ---
C4="$W/c4"; printf '# C\n\n## Unreleased — 2026-12-04 — x\n\n- y\n' >"$C4"
python3 "$TOOL" handover "$C4" helixconstitution-v73.9 2026-12-04 >/dev/null 2>&1; rc4=$?
check "handover refuses a changelog with no release heading" "$rc4" "2"

# --- 5. a path with '..' is refused (the tool must not be a write primitive) ---
python3 "$TOOL" promote "$W/../escape.md" t l h d >/dev/null 2>&1; rc5=$?
check "a path containing '..' is refused" "$rc5" "2"

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
