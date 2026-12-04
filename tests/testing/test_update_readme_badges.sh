#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/testing/update_readme_badges.sh — the badge-row writer the release
#           engine needs. compute_badges.sh only prints/checks; without a writer the version badge goes stale
#           the moment a release changes the changelog heading (§11.4.259).
#
# Usage:    bash tests/testing/test_update_readme_badges.sh
# Inputs:   scripts/testing/update_readme_badges.sh + scripts/badges/compute_badges.sh
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures in a mktemp -d removed by a trap; the real README is never touched
# Dependencies: bash, python3, mktemp
# Cross-references: docs/scripts/update_readme_badges.md, §11.4.259, §1.1
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRITER="$REPO/scripts/testing/update_readme_badges.sh"
[ -f "$WRITER" ] || { printf 'FATAL: %s missing\n' "$WRITER"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/readme-badges-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

# fixture: a fake root with a stub computer and a README whose badge row is WRONG
mkfix() {
    local d="$1"
    mkdir -p "$d/scripts/badges" "$d/scripts/testing"
    cat >"$d/scripts/badges/compute_badges.sh" <<'STUB'
#!/usr/bin/env bash
# stub: --print echoes the canonical row, --check compares README against it
want='![Version](https://img.shields.io/badge/version-v9.9-amber) ![Gates](https://img.shields.io/badge/gates-1-green)'
# the writer passes "--root DIR" BEFORE the mode flag, so match on the whole argument list
case "$*" in
    *--print*) printf '%s\n' "$want" ;;
    *--check*) grep -qF "$want" "${README_UNDER_TEST:-/dev/null}" 2>/dev/null && exit 0 || exit 1 ;;
    *) exit 0 ;;
esac
STUB
    chmod +x "$d/scripts/badges/compute_badges.sh"
    cp "$WRITER" "$d/scripts/testing/update_readme_badges.sh"
    chmod +x "$d/scripts/testing/update_readme_badges.sh"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-v1.0-old)\n\ntext\n' >"$d/README.md"
}

# --- 1. writes the computed row and leaves the rest of the README intact ----
R1="$W/r1"; mkfix "$R1"
out="$(bash "$R1/scripts/testing/update_readme_badges.sh" --root "$R1" 2>&1)"; rc=$?
check "the writer exits 0" "$rc" "0"
case "$out" in
    *"badge row updated"*) ok "the writer reports that it updated the row" ;;
    *) bad "the writer did not report its outcome" ;;
esac
case "$(cat "$R1/README.md")" in
    *"version-v9.9-amber"*) ok "the badge row was replaced with the computed one" ;;
    *) bad "the badge row was not replaced" ;;
esac
case "$(cat "$R1/README.md")" in
    *text*) ok "the rest of the README is preserved" ;;
    *) bad "the writer damaged the rest of the README" ;;
esac
check "the stale badge is gone" "$(grep -c 'version-v1.0-old' "$R1/README.md")" "0"

# --- 2. idempotent: a second run changes nothing ---------------------------
before="$(cat "$R1/README.md")"
bash "$R1/scripts/testing/update_readme_badges.sh" --root "$R1" --quiet >/dev/null 2>&1
check "a second run changes nothing" "$(cat "$R1/README.md")" "$before"

# --- 3. --check delegates and reports mismatch on a stale README -----------
R2="$W/r2"; mkfix "$R2"
bash "$R2/scripts/testing/update_readme_badges.sh" --root "$R2" --check >/dev/null 2>&1; rc2=$?
check "--check fails on a stale README" "$rc2" "1"
bash "$R2/scripts/testing/update_readme_badges.sh" --root "$R2" >/dev/null 2>&1
README_UNDER_TEST="$R2/README.md" bash "$R2/scripts/testing/update_readme_badges.sh" --root "$R2" --check >/dev/null 2>&1; rc3=$?
check "--check passes once the row is current" "$rc3" "0"

# --- 4. duplicate badge rows: the FIRST is replaced, later ones dropped ----
R3="$W/r3"; mkfix "$R3"
printf '# R\n\n![Version](https://img.shields.io/badge/version-v1.0-old)\n\nbody\n\n![Version](https://img.shields.io/badge/version-v0-dupe)\n' >"$R3/README.md"
bash "$R3/scripts/testing/update_readme_badges.sh" --root "$R3" >/dev/null 2>&1
check "a duplicate badge row is removed (exactly one remains)" "$(grep -c 'shields.io/badge' "$R3/README.md")" "1"

# --- 5. refuses rather than blanking the row when the computer prints nothing
R4="$W/r4"; mkfix "$R4"
printf '#!/usr/bin/env bash\nexit 0\n' >"$R4/scripts/badges/compute_badges.sh"; chmod +x "$R4/scripts/badges/compute_badges.sh"
out5="$(bash "$R4/scripts/testing/update_readme_badges.sh" --root "$R4" 2>&1)"; rc5=$?
[ "$rc5" -ne 0 ] && ok "refuses when the computer prints nothing (never blanks the row)" \
                 || bad "wrote an empty badge row"
case "$out5" in
    *"refusing to blank"*) ok "the refusal says why" ;;
    *) bad "the refusal is unexplained" ;;
esac

# --- 6. an unknown argument is a usage error ------------------------------
bash "$R4/scripts/testing/update_readme_badges.sh" --nonsense >/dev/null 2>&1; rc6=$?
check "an unknown argument exits 2" "$rc6" "2"

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
