#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/release/release_all.sh — the version arithmetic, the guards,
#           and the dry-run contract (a dry run must write NOTHING: no commit, no tag, no push).
#
#           The publishing paths are NOT exercised here: they talk to real platforms and cannot be
#           faked without a stub, and a stub outside a unit test would itself be the bluff §11.4.27
#           forbids. What IS proven is every decision the script makes before it publishes, plus a
#           dry-run that prints the platform calls without issuing them.
#
# Usage:    bash tests/release/test_release_all.sh
# Inputs:   scripts/release/release_all.sh
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: all fixtures live in a mktemp -d removed by a trap
# Dependencies: bash, git, python3, mktemp
# Cross-references: docs/scripts/release_all.md, §11.4.151, §11.4.230(F.4), §11.4.224, §1.1
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/scripts/release/release_all.sh"
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-all-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

# fixture: a minimal repo that LOOKS like this one to the script (remotes, tag, changelog, scripts)
mkfix() { # dir [tag]
    local d="$1" tag="${2:-helixconstitution-v73.5}"
    mkdir -p "$d/scripts/release" "$d/scripts/badges" "$d/scripts/testing" "$d/scripts/sync" "$d/docs/qa"
    cp "$SRC" "$d/scripts/release/release_all.sh"; chmod +x "$d/scripts/release/release_all.sh"
    # stubs the script calls: they must exist, and they must be honest about being no-ops
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\necho "MANIFEST-OK"\nexit 0\n' >"$d/scripts/testing/sync_issues_docs.sh"
    cp "$REPO/scripts/testing/update_readme_doc_links.sh" "$d/scripts/testing/" 2>/dev/null || true
    cp "$REPO/scripts/doc_revision_bump.sh" "$d/scripts/" 2>/dev/null || true
    cp "$REPO/scripts/testing/doc_revision_bump.sh" "$d/scripts/testing/" 2>/dev/null || true
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    cp "$REPO/scripts/gates/cm_gate_ledger_ratchet.sh" "$d/scripts/" 2>/dev/null || true
    chmod +x "$d"/scripts/*.sh "$d"/scripts/*/*.sh 2>/dev/null
    { printf '# Changelog\n\n'
      printf '## Unreleased — 2026-12-04 — development toward %s\n\n- something landed\n\n' "$tag"
      printf '## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older\n'; } >"$d/CHANGELOG.md"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-x-green)\n\nbody\n' >"$d/README.md"
    (
        cd "$d" || exit 1
        git init -q -b main .; git config user.email t@t; git config user.name t
        git add -A; git commit -qm init
        git remote add alpha "$d/.git"                          # one distinct URL
        git tag -a "$tag" -m "$tag" 2>/dev/null || true
    )
}

# --- 1. dry run writes nothing --------------------------------------------
F1="$W/f1"; mkfix "$F1"
before_head="$(cd "$F1" && git rev-parse HEAD)"; before_tags="$(cd "$F1" && git tag | tr '\n' ' ')"
out="$(cd "$F1" && bash scripts/release/release_all.sh 2>&1)"; rc=$?
check "dry run exits 0" "$rc" "0"
check "dry run left HEAD unchanged" "$(cd "$F1" && git rev-parse HEAD)" "$before_head"
check "dry run created no tag" "$(cd "$F1" && git tag | tr '\n' ' ')" "$before_tags"
check "dry run says it is a dry run" "$(printf '%s' "$out" | grep -c 'DRY RUN')" "1"

# --- 2. version arithmetic: decimal carry (§11.4.151) ----------------------
for spec in "helixconstitution-v73.5|helixconstitution-v73.6" \
            "helixconstitution-v73.9|helixconstitution-v74.0" \
            "helixconstitution-v9.9.9|helixconstitution-v10.0.0" \
            "helixconstitution-v0.0.8|helixconstitution-v0.0.9"; do
    cur="${spec%%|*}"; want="${spec#*|}"
    F="$W/$cur"; mkfix "$F" "$cur"
    got="$(cd "$F" && bash scripts/release/release_all.sh 2>&1 | sed -n 's/.*next tag: *//p' | head -1)"
    check "next version from $cur is $want" "$got" "$want"
done

# --- 3. refuses to reuse an existing tag -----------------------------------
F3="$W/f3"; mkfix "$F3" "helixconstitution-v73.5"
cur_forcing="$(cd "$F3" && bash scripts/release/release_all.sh --tag helixconstitution-v73.5 2>&1)"; rc=$?
check "refuses a tag that already exists" "$rc" "1"
check "refusal names the rule" "$(printf '%s' "$cur_forcing" | grep -c 'refusing to reuse a version')" "1"

# --- 4. --help works and documents --yes ----------------------------------
h="$(bash "$SRC" --help 2>&1)"
check "--help exits 0 by printing usage" "$(printf '%s' "$h" | grep -c 'Usage:')" "1"
# the synopsis line AND the prose both mention each flag, so assert PRESENCE, not an exact count
n_yes="$(printf '%s' "$h" | grep -c -- '--yes')"
n_ret="$(printf '%s' "$h" | grep -c -- '--with-retest')"
awk -v n="$n_yes" 'BEGIN{exit !(n>=1)}' && ok "usage documents --yes" || bad "usage does not document --yes"
awk -v n="$n_ret" 'BEGIN{exit !(n>=1)}' && ok "usage documents --with-retest" || bad "usage does not document --with-retest"

# --- 5. a missing current tag is refused (never invents a version) --------
F5="$W/f5"; mkfix "$F5"; ( cd "$F5" && git tag -d helixconstitution-v73.5 >/dev/null 2>&1 )
out5="$(cd "$F5" && bash scripts/release/release_all.sh 2>&1)"; rc=$?
check "refuses when no helixconstitution-v* tag exists" "$rc" "1"
check "refusal explains why" "$(printf '%s' "$out5" | grep -c 'cannot derive the next version')" "1"

# --- 5b. REGRESSION: a non-GitHub remote whose URL contains the GitHub owner/repo path must NOT
#         be collapsed into the GitHub slot (a real bug in the first version: codeberg's
#         ssh://git@codeberg.org/HelixDevelopment/constitution.git vanished from the tag remotes).
F5B="$W/f5b"; mkfix "$F5B" "helixconstitution-v73.5"
(
    cd "$F5B" || exit 1
    git remote add codeberg "ssh://git@codeberg.org/HelixDevelopment/constitution.git"
    git remote add gh1 "git@github.com:HelixDevelopment/constitution.git"
)
out5b="$(cd "$F5B" && bash scripts/release/release_all.sh 2>&1)"
remline="$(printf '%s' "$out5b" | sed -n 's/.*tag remotes (aliases collapsed): //p' | head -1)"
check "codeberg survives the alias collapse" "$(printf '%s' "$remline" | grep -c '\bcodeberg\b')" "1"
check "the two GitHub names collapse to one slot" "$(printf '%s' "$remline" | grep -c 'github_helixdevelopment')" "1"

# --- 6. paired mutation (§1.1): break the carry, the arithmetic case must fail ---
FM="$W/fm"; mkfix "$FM" "helixconstitution-v9.9.9"
mut="$FM/scripts/release/release_all.sh"
MUT_RC=0
python3 - "$mut" <<'PY' || MUT_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
old = "    if parts[i] <= 9 or i == 0:"
new = "    if True:"
if old not in s: sys.exit(9)
open(p, 'w').write(s.replace(old, new, 1))
PY
if [ "$MUT_RC" -eq 0 ]; then
    got="$(cd "$FM" && bash scripts/release/release_all.sh 2>&1 | sed -n 's/.*next tag: *//p' | head -1)"
    if [ "$got" = "helixconstitution-v9.9.10" ]; then
        ok "mutant killed: without the carry the version becomes v9.9.10, which the test rejects"
    else
        bad "mutant NOT killed: expected the broken form v9.9.10, got [$got]"
    fi
else
    bad "could not apply the mutation (anchor moved) — carry adequacy is UNCONFIRMED"
fi


# ---- new flags: --platforms filter and --publish-only -----------------------
F2="$(mktemp -d "${TMPDIR:-/tmp}/rel-platforms.XXXXXX")"
mkfix "$F2" helixconstitution-v1.2.3

out="$(cd "$F2" && bash scripts/release/release_all.sh --platforms bogus 2>&1)"; rc=$?
check "--platforms rejects an unknown platform (exit 2)" "$rc" "2"
case "$out" in *"unknown platform 'bogus'"*) ok "--platforms names the offending value" ;; *) bad "--platforms did not name 'bogus'" ;; esac

out="$(cd "$F2" && bash scripts/release/release_all.sh --platforms github 2>&1)"
case "$out" in
    *"platform filter: github"*) ok "--platforms reports the active filter" ;;
    *) bad "--platforms did not report the filter" ;;
esac
# the filter must actually suppress the other platforms' calls in the plan
case "$out" in
    *"codeberg.org/api"*|*"gitlab.com/api"*)
        bad "--platforms github STILL planned codeberg/gitlab calls (filter not wired)" ;;
    *) ok "--platforms github suppresses the non-selected platform calls" ;;
esac

out="$(cd "$F2" && bash scripts/release/release_all.sh --publish-only 2>&1)"
case "$out" in
    *"publish-only: re-publishing existing tag helixconstitution-v1.2.3"*)
        ok "--publish-only defaults to the EXISTING tag, not the next one" ;;
    *) bad "--publish-only did not default to the current tag" ;;
esac
case "$out" in
    *"SKIPPED (--publish-only)"*) ok "--publish-only skips commit/prepare/tag/handover" ;;
    *) bad "--publish-only did not skip the release phases" ;;
esac
case "$out" in
    *"8/8 HANDOVER"*"SKIPPED"*) ok "--publish-only skips the handover explicitly (not silently)" ;;
    *) bad "--publish-only handover skip is not stated" ;;
esac

out="$(cd "$F2" && bash scripts/release/release_all.sh --publish-only --tag helixconstitution-v9.9.9 2>&1)"; rc=$?
check "--publish-only refuses a tag that does not exist" "$rc" "2"
case "$out" in *"EXISTING tag"*) ok "--publish-only says why it refused" ;; *) bad "--publish-only refusal is unexplained" ;; esac

# paired mutation (§1.1): remove the want_platform guard -> the filter stops filtering
FM2="$(mktemp -d "${TMPDIR:-/tmp}/rel-mut-filter.XXXXXX")"
cp -a "$F2/." "$FM2/" 2>/dev/null || true
if perl -0pi -e 's/want_platform\(\) \{[^}]*\}/want_platform() { return 0; }/' "$FM2/scripts/release/release_all.sh" \
   && grep -q 'want_platform() { return 0; }' "$FM2/scripts/release/release_all.sh"; then
    got="$(cd "$FM2" && bash scripts/release/release_all.sh --platforms github 2>&1 | grep -cE 'codeberg\.org/api|gitlab\.com/api')"
    if [ "${got:-0}" -gt 0 ]; then
        ok "mutant killed: with the guard neutered, --platforms github leaks the other platforms"
    else
        bad "mutant NOT killed: other platforms still suppressed after neutering the guard"
    fi
else
    bad "could not apply the filter mutation (anchor moved) — filter adequacy is UNCONFIRMED"
fi


# ---- GitFlic: the facts that took a live investigation are pinned here ---------
# These are contract assertions on the script's own source, deliberately, because the endpoint and the
# auth scheme are the parts that were WRONG for a long time (a Bearer header is rejected with 403 by
# api.gitflic.ru; the Gitea shape 302s). A behavioural test cannot reach the network, so it pins the
# shape instead and the live run in docs/scripts/release_all.md carries the behavioural proof.
out="$(cd "$F2" && bash scripts/release/release_all.sh --publish-only --platforms gitflic 2>&1)"
case "$out" in
    *"api.gitflic.ru/project/helixdevelopment/helixconstitution/release"*)
        ok "gitflic plan targets api.gitflic.ru (the real API host), not gitflic.ru" ;;
    *) bad "gitflic plan does not target api.gitflic.ru" ;;
esac
case "$out" in
    *"[dry-run] POST https://api.gitflic.ru"*) ok "gitflic publish is wired, not a SKIP stub" ;;
    *) bad "gitflic publish is not wired into the plan" ;;
esac
if grep -q 'Authorization: token \$GITFLIC_TOKEN' scripts/release/release_all.sh; then
    ok "gitflic uses the 'token' auth scheme (Bearer is rejected with 403 by the service)"
else
    bad "gitflic auth scheme is not 'Authorization: token' — Bearer will be rejected"
fi
if grep -q '"title": tag' scripts/release/release_all.sh; then
    ok "gitflic payload uses the tag as title (the service caps title length: 422 at 48 chars)"
else
    bad "gitflic payload does not derive the title from the tag — a long title gets 422"
fi


# ---- GitVerse: GitHub-compatible contract, gateway refusal recorded honestly ---
out="$(cd "$F2" && bash scripts/release/release_all.sh --publish-only --platforms gitverse 2>&1)"
case "$out" in
    *"api.gitverse.ru/repos/helixdevelopment/HelixConstitution/releases"*)
        ok "gitverse plan targets api.gitverse.ru/repos/.../releases (its documented contract)" ;;
    *) bad "gitverse plan does not target the documented endpoint" ;;
esac
if grep -q 'Authorization: Bearer \$GITVERSE_TOKEN' scripts/release/release_all.sh; then
    ok "gitverse uses Bearer (its API is GitHub-compatible, not Gitea)"
else
    bad "gitverse auth scheme is not Bearer"
fi
if grep -q '415) rec "gitverse" FAIL "HTTP 415 UNSUPPORTED_MEDIA_TYPE' scripts/release/release_all.sh; then
    ok "gitverse reports the observed 415 gateway refusal verbatim instead of a vague FAIL"
else
    bad "gitverse does not report the 415 gateway refusal explicitly"
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
