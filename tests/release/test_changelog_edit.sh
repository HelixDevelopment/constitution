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
# locale-independent prefix check: echoes $2 when heading of $1 starts with it, else the heading itself
heading_prefix() { local h; h="$(first_heading "$1")"; if [[ "$h" == "$2"* ]]; then printf '%s' "$2"; else printf '%s' "$h"; fi; }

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
check "the first ## heading is the released tag" "$(heading_prefix "$C1" "## helixconstitution-v73.6 — 2")" "## helixconstitution-v73.6 — 2"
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
check "handover did not disturb the first heading" "$(heading_prefix "$C3" "## helixconstitution-v73.5 — 2")" "## helixconstitution-v73.5 — 2"

# --- 4. a changelog with NO release heading is refused (nothing to anchor against) ---
C4="$W/c4"; printf '# C\n\n## Unreleased — 2026-12-04 — x\n\n- y\n' >"$C4"
python3 "$TOOL" handover "$C4" helixconstitution-v73.9 2026-12-04 >/dev/null 2>&1; rc4=$?
check "handover refuses a changelog with no release heading" "$rc4" "2"

# --- 5. a path with '..' is refused (the tool must not be a write primitive) ---
python3 "$TOOL" promote "$W/../escape.md" t l h d >/dev/null 2>&1; rc5=$?
check "a path containing '..' is refused" "$rc5" "2"

# --- 6. promote matches the EXACT tag only: -pre-N sections must survive untouched (V74 incident) ---
C6="$W/c6"
cat >"$C6" <<'EOF2'
# Changelog

## Unreleased — 2026-12-30 — development toward helixconstitution-v75

- next

## helixconstitution-v74-pre-2 — 2026-12-29 — PROVISIONAL pre-release

- Nothing in it is VERIFIED-DONE

## helixconstitution-v74-pre-1 — 2026-12-28 — PROVISIONAL pre-release

- pre-one text

## helixconstitution-v74 — 2026-12-30 — release

- v74 real notes
EOF2
python3 "$TOOL" promote "$C6" helixconstitution-v74 "release" helixconstitution-v75 2026-12-31 >/dev/null 2>&1
check "promote keeps the -pre-2 heading" "$(grep -c '^## helixconstitution-v74-pre-2' "$C6")" "1"
check "promote keeps the -pre-1 heading" "$(grep -c '^## helixconstitution-v74-pre-1' "$C6")" "1"
check "promote makes the exact tag first" "$(heading_prefix "$C6" "## helixconstitution-v74 —")" "## helixconstitution-v74 —"
v74body="$(awk '/^## helixconstitution-v74 — /{f=1;next} /^## /{f=0} f' "$C6")"
case "$v74body" in *VERIFIED-DONE*|*pre-one*) bad "V74 section must not carry pre-release text";; *) ok "V74 section carries no pre-release text";; esac
case "$v74body" in *"v74 real notes"*) ok "V74 section keeps its own notes";; *) bad "V74 section lost its own notes";; esac
C6B="$W/c6b"; cp "$C6" "$C6B"
python3 "$TOOL" handover "$C6" helixconstitution-v75 2026-12-31 >/dev/null 2>&1
check "handover leaves -pre sections alone" "$(grep -c '^## helixconstitution-v74-pre' "$C6")" "2"
C7="$W/c7"; printf '# C\n\n## helixconstitution-v74 (final)\n\n- a\n\n## Unreleasedish thing\n\n- keep\n' >"$C7"
python3 "$TOOL" promote "$C7" helixconstitution-v74 release helixconstitution-v75 2026-12-31 >/dev/null 2>&1
check "promote still owns '## <tag> (…)' style" "$(grep -c '^## helixconstitution-v74' "$C7")" "1"
check "promote does not own '## Unreleasedish'" "$(grep -c '^## Unreleasedish' "$C7")" "1"

# --- 8. review F1/F2: separator + handover exactness ---
C8="$W/c8"; printf '# C\n\n## v1 — r\n\n- a\n\n## Unreleasedish thing\n\n- keep\n' >"$C8"
python3 "$TOOL" handover "$C8" v2 2026-12-31 >/dev/null 2>&1
check "handover keeps '## Unreleasedish thing'" "$(grep -c '^## Unreleasedish thing' "$C8")" "1"
C9="$W/c9"; printf '# C\n\n## v74 is great\n\n- keep\n' >"$C9"
python3 "$TOOL" promote "$C9" v74 rel v75 2026-12-31 >/dev/null 2>&1
check "promote keeps '## v74 is great' (word, not separator)" "$(grep -c '^## v74 is great' "$C9")" "1"
for sep in '-' '–' '—' '('; do
    CS="$W/cs"; printf '# C\n\n## v74 %s rel\n\n- own\n' "$sep" >"$CS"
    python3 "$TOOL" promote "$CS" v74 rel v75 2026-12-31 >/dev/null 2>&1
    check "promote owns '## v74 $sep rel' (one v74 heading)" "$(grep -c '^## v74' "$CS")" "1"
    check "promote on '## v74 $sep rel' regenerated the heading" "$(grep -c '^## v74 — 2026-12-31 — rel' "$CS")" "1"
done

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
