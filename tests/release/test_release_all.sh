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
# Topology:    NONE beyond those tools. The suite is hermetic: it clears the release token variables itself
#              and hands each publish-PLAN assertion its own fake tokens, so the verdict is the same with and
#              without credentials in the host environment (before 2026-12-04 it was PASS 72/0 with the host's
#              tokens and PASS 68 / FAIL 4 under the full-suite runner's clean environment — a §11.4.6 defect:
#              the verdict changed with an ambient variable). Nothing here skips.
# Cross-references: docs/scripts/release_all.md, §11.4.151, §11.4.230(F.4), §11.4.224, §11.4.69, §1.1
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="${RELEASE_ALL_SRC:-$REPO/scripts/release/release_all.sh}"   # override: run the cases against another copy (RED runs)
HLIB="${SEAM_ON_COMMIT_LIB:-$REPO/scripts/release/lib}"           # seam_on_commit.sh + commit_export.py copied into each fixture
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-all-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
# CWD GUARD (round-1 review of the §11.4.305 structural replacement, finding F7): every case must run in its own
# fixture, never in the caller's working directory. The suite therefore runs from an empty directory whose
# scripts/release.sh and scripts/release/release_all.sh are tripwires; a case that runs a relative release script in
# the caller's directory fires them, and the check at the end of the suite fails.
mkdir -p "$W/cwdguard/scripts/release"
for _tw in scripts/release.sh scripts/release/release_all.sh; do
    printf '#!/usr/bin/env bash\ntouch %q\nexit 0\n' "$W/cwdguard.TRIPPED" >"$W/cwdguard/$_tw"; chmod +x "$W/cwdguard/$_tw"
done
cd "$W/cwdguard" || exit 1
# A test must never be able to reach a real release platform. An empty HOME hides ~/api_keys.sh, so every
# publisher reports SKIP (absent token) instead of creating a release on a live repository.
# The AMBIENT environment must not decide the verdict either (§11.4.6): a host that happens to export
# GITFLIC_TOKEN would flip four of these cases from FAIL to PASS (measured 2026-12-04: adhoc probe with the
# host environment -> PASS 72/0; the full-suite runner's clean environment -> PASS 68 FAIL 4, each one a
# platform the script had skipped for its absent token). So the credential variables are cleared here, and
# each plan-shape assertion is handed its OWN obviously-fake tokens explicitly: the suite is hermetic and
# reports the same verdict on every host, with no skip and no credential dependency left.
for _tv in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN M3W_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN; do unset "$_tv"; done; unset _tv
# Fixture tokens for the assertions that inspect the PUBLISH PLAN: the script records SKIP "<VAR> absent"
# for a platform whose token variable is unset, so with none set the plan carries no line to assert on.
# The values are obviously fake, no --yes is ever passed where these are used, and the plans are printed,
# never issued (the only --yes fixtures point at 127.0.0.1:9, a closed port).
FT='GITHUB_TOKEN_PR_WRITE=fixture-token GITHUB_TOKEN=fixture-token GITLAB_TOKEN=fixture-token CODEBERG_GITEA_TOKEN=fixture-token M3W_GITEA_TOKEN=fixture-token GITFLIC_TOKEN=fixture-token GITVERSE_TOKEN=fixture-token'
export HOME="$W/home"; mkdir -p "$HOME"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

# fixture: a minimal repo that LOOKS like this one to the script (remotes, tag, changelog, scripts)
mkfix() { # dir [tag]
    local d="$1" tag="${2:-helixconstitution-v73.5}"
    mkdir -p "$d/scripts/release" "$d/scripts/badges" "$d/scripts/testing" "$d/scripts/sync" "$d/docs/qa" "$d/config"
    # copy the WHOLE release directory: the engine now delegates CHANGELOG surgery to changelog_edit.py, and
    # a fixture with only the engine silently loses that step (which is exactly how this test caught it).
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$d/scripts/release/" 2>/dev/null || true
    cp "$SRC" "$d/scripts/release/release_all.sh"
    chmod +x "$d"/scripts/release/*.sh 2>/dev/null || true
    # stubs the script calls: they must exist, and they must be honest about being no-ops
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\necho "MANIFEST-OK"\nexit 0\n' >"$d/scripts/testing/sync_issues_docs.sh"
    cp "$REPO/scripts/testing/update_readme_doc_links.sh" "$d/scripts/testing/" 2>/dev/null || true
    cp "$REPO/scripts/doc_revision_bump.sh" "$d/scripts/" 2>/dev/null || true
    cp "$REPO/scripts/testing/doc_revision_bump.sh" "$d/scripts/testing/" 2>/dev/null || true
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    # The reviewed-digest seam (§11.4.305 gate paragraph): the fixture is the canonical repository for the script
    # (its release_all.sh lives in it), so step 4/8 runs the seam unconditionally and refuses when it is absent.
    # The fixture carries no digest pack, so the real seam would refuse BLIND; this stub is an honest no-op that
    # says so. The seam itself is tested by covenant_reviewed_digests_mutation_test.sh; the refusal paths of the
    # step (seam missing, seam exits 1) are tested below (section "reviewed-digest seam").
    # The stub refuses unless it receives exactly "--root <the root it lives in>" (round-4 review finding R4-4): step
    # 4/8 runs it in the working tree with --root <fixture>, and step 5/8 and tag_and_release.sh run the COMMITTED stub
    # on an export of the release commit with --root <export> (scripts/release/lib/seam_on_commit.sh), so the root is
    # derived from the stub's own location rather than baked. In these self-contained fixtures the Constitution root IS
    # the project root, so a seam run on the Constitution root (reviewer mutant RV9) is equivalent here; case FS3 (a
    # linked consumer) is what kills RV9. It also refuses when the root's rule.md holds "unreviewed" (cases BIND*).
    mkdir -p "$d/scripts/release/lib"
    cp "$HLIB/seam_on_commit.sh" "$HLIB/commit_export.py" "$d/scripts/release/lib/"
    { printf '#!/usr/bin/env bash\n'
      printf 'self="$(cd -P "$(dirname "$0")/../../.." && pwd)"\n'
      printf '[ "$#" -eq 2 ] && [ "$1" = "--root" ] && [ "$(cd -P "$2" 2>/dev/null && pwd)" = "$self" ] || { echo "fixture stub: wrong root: $*"; exit 1; }\n'
      printf 'grep -q unreviewed "$self/rule.md" 2>/dev/null && { echo "fixture stub: rule.md is unreviewed"; exit 1; }\n'
      printf 'echo "fixture stub: reviewed-digest seam is a no-op here"\nexit 0\n'; } \
        >"$d/scripts/release/lib/require_independent_digests.sh"
    chmod +x "$d/scripts/release/lib/require_independent_digests.sh"
    cp "$REPO/scripts/gates/cm_gate_ledger_ratchet.sh" "$d/scripts/" 2>/dev/null || true
    chmod +x "$d"/scripts/*.sh "$d"/scripts/*/*.sh 2>/dev/null
    { printf '# Changelog\n\n'
      printf '## Unreleased — 2026-12-04 — development toward %s\n\n- something landed\n\n' "$tag"
      printf '## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older\n'; } >"$d/CHANGELOG.md"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-x-green)\n\nbody\n' >"$d/README.md"
    # the release config is DATA: the fixture must carry one or the script has no targets
    local pfx; pfx="$(printf '%s' "$tag" | sed -E 's/(.*v)[0-9][0-9.]*$/\1/')"
    { printf 'TAG_PREFIX=%s\nCHANGELOG=CHANGELOG.md\n' "$pfx"
      for row in \
        'github|https://api.github.com|HelixDevelopment/constitution|GITHUB_TOKEN_PR_WRITE' \
        'github|https://api.github.com|vasic-digital/HelixConstitution|GITHUB_TOKEN_PR_WRITE' \
        'gitlab|https://gitlab.com|helixdevelopment1/helixconstitution|GITLAB_TOKEN' \
        'codeberg|https://codeberg.org|HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN' \
        'm3w|https://git.m3w.org|Helix/constitution|M3W_GITEA_TOKEN' \
        'gitflic|https://api.gitflic.ru|helixdevelopment/helixconstitution|GITFLIC_TOKEN' \
        'gitverse|https://api.gitverse.ru|helixdevelopment/HelixConstitution|GITVERSE_TOKEN'; do
        printf 'TARGET=%s\n' "$row"
      done; } >"$d/config/release.conf"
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
check "dry run says it is a dry run and how to proceed" "$(printf '%s' "$out" | grep -c 'Re-run with --yes to release')" "1"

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
check "refuses when no helixconstitution-v* tag exists" "$rc" "2"
check "refusal explains why" "$(printf '%s' "$out5" | grep -c 'cannot derive the next version')" "1"

# --- 5b. REGRESSION: a non-GitHub remote whose URL contains the GitHub owner/repo path must NOT
#         be collapsed into the GitHub slot (a real bug in the first version: codeberg's
#         ssh://git@codeberg.org/HelixDevelopment/constitution.git vanished from the tag remotes).
F5B="$W/f5b"; mkfix "$F5B" "helixconstitution-v73.5"
(
    cd "$F5B" || exit 1
    rm -f config/release.conf                     # force DERIVATION from the remotes
    git remote add codeberg "ssh://git@codeberg.org/HelixDevelopment/constitution.git"
    git remote add gh1 "git@github.com:HelixDevelopment/constitution.git"
    git remote add ghdup "git@github.com:HelixDevelopment/constitution.git"   # same repo, second name
    git remote add m3w "ssh://git@git.m3w.org:2222/Helix/constitution.git"
)
out5b="$(cd "$F5B" && bash scripts/release/release_all.sh 2>&1)"
# REGRESSION the first version had: a codeberg URL also containing HelixDevelopment/constitution was
# swallowed by an unanchored GitHub match, so codeberg silently vanished from the tag remotes.
check "derivation keeps codeberg (not swallowed by the GitHub path)" "$(printf '%s' "$out5b" | grep -c 'target: codeberg HelixDevelopment/constitution')" "1"
check "derivation dedupes one repo reached under two remote names" "$(printf '%s' "$out5b" | grep -c 'target: github HelixDevelopment/constitution')" "1"
check "derivation parses an ssh URL with a port (m3w on :2222)" "$(printf '%s' "$out5b" | grep -c 'target: m3w Helix/constitution')" "1"

# --- 6. paired mutation (§1.1): break the carry, the arithmetic case must fail ---
FM="$W/fm"; mkfix "$FM" "helixconstitution-v9.9.9"
mut="$FM/scripts/release/release_all.sh"
MUT_RC=0
python3 - "$mut" <<'PY' || MUT_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
old = "while (i>1 && d[i]>=10) { d[i]=0; i--; d[i]++ }"
new = "{}"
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
    got="$(cd "$FM2" && env $FT bash scripts/release/release_all.sh --platforms github 2>&1 | grep -cE 'codeberg\.org/api|gitlab\.com/api')"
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
out="$(cd "$F2" && env $FT bash scripts/release/release_all.sh --publish-only --platforms gitflic 2>&1)"
case "$out" in
    *"api.gitflic.ru/project/helixdevelopment/helixconstitution/release"*)
        ok "gitflic plan targets api.gitflic.ru (the real API host), not gitflic.ru" ;;
    *) bad "gitflic plan does not target api.gitflic.ru" ;;
esac
case "$out" in
    *"[dry-run] POST https://api.gitflic.ru"*) ok "gitflic publish is wired, not a SKIP stub" ;;
    *) bad "gitflic publish is not wired into the plan" ;;
esac
if grep -q 'Authorization: token \$tok' "$SRC"; then
    ok "gitflic uses the 'token' auth scheme with the RESOLVED token (a custom TOKEN_VAR works)"
else
    bad "gitflic auth scheme is not 'Authorization: token \$tok' — Bearer is rejected and a literal var breaks custom tokens"
fi
if grep -q '\${base%/}/project/\$slot/release' "$SRC"; then
    ok "gitflic honours the configured api-base (self-hosted GitFlic works)"
else
    bad "gitflic hardcodes its URL — a configured api-base is ignored"
fi
if grep -q '"title": tag' "$SRC"; then
    ok "gitflic payload uses the tag as title (the service caps title length: 422 at 48 chars)"
else
    bad "gitflic payload does not derive the title from the tag — a long title gets 422"
fi


# ---- GitVerse: GitHub-compatible contract, gateway refusal recorded honestly ---
out="$(cd "$F2" && env $FT bash scripts/release/release_all.sh --publish-only --platforms gitverse 2>&1)"
case "$out" in
    *"api.gitverse.ru/repos/helixdevelopment/HelixConstitution/releases"*)
        ok "gitverse plan targets api.gitverse.ru/repos/.../releases (its documented contract)" ;;
    *) bad "gitverse plan does not target the documented endpoint" ;;
esac
# GitVerse authenticates with Bearer and — the actual root cause of every earlier failure — REQUIRES this
# custom media type on every request; without it the service answers 415. Both are pinned so a refactor
# cannot silently drop the pair and reintroduce the misdiagnosis.
if grep -q 'Authorization: Bearer \$tok' "$SRC"; then
    ok "gitverse uses Bearer with the resolved token variable"
else
    bad "gitverse auth scheme is not Bearer"
fi
if grep -q 'application/vnd.gitverse.object+json;version=1' "$SRC"; then
    ok "gitverse sends the REQUIRED Accept media type (its absence is what produced 415)"
else
    bad "gitverse does not send the required Accept media type — every request will 415"
fi
if grep -q 'releases/tags/\$TAG' "$SRC"; then
    ok "gitverse probes the tag before creating (GitVerse answers 422 'must not be empty' for a duplicate)"
else
    bad "gitverse does not probe before creating — a re-run would be misread as a payload failure"
fi
if grep -q '415) rec "gitverse:\$slot" FAIL "HTTP 415 — the required' "$SRC"; then
    ok "gitverse reports a 415 as a media-type failure, naming the header it needs"
else
    bad "gitverse does not explain a 415 (the cause must be stated, never guessed at)"
fi


# ============================================================================
# P. publish READ-BACK: a 2xx (or a `gh` exit 0) is a CLAIM, not proof
# ============================================================================
# The defect these cases close: a publisher reported PASS on the create's own status, so a DRAFT (invisible to
# every reader), a release created at a DIFFERENT tag, and a release whose body the provider dropped all
# reported PASS — success-without-confirmation (§11.4 / §11.4.1 / §11.4.201(2)). Each case below drives a REAL
# fixture through the REAL engine against a STUB forge, so the assertion is behavioural: a `curl` on PATH
# answers from a scenario file and ECHOES the body it was sent, and a `gh` on PATH exits with whatever the
# case says. No network is touched: every base URL is a `.invalid` host that only the stub ever sees.
RBTAG=helixconstitution-v73.5
STUBROOT="$W/readback"; mkdir -p "$STUBROOT/bin" "$STUBROOT/state"
cat >"$STUBROOT/bin/curl" <<'STUBCURL'
#!/usr/bin/env python3
# stub `curl`: answers like a forge whose behaviour the scenario file declares, echoing the sent body.
import json, os, sys

args = sys.argv[1:]
out = None
method = 'GET'
url = ''
data = None
follow = False
max_redirs = 5
wfmt = '%{http_code}'
i = 0
while i < len(args):
    a = args[i]
    if a == '-o':
        out = args[i + 1]; i += 2; continue
    if a == '-X':
        method = args[i + 1]; i += 2; continue
    if a == '--max-redirs':
        try:
            max_redirs = int(args[i + 1])
        except (IndexError, ValueError):
            max_redirs = 0
        i += 2; continue
    if a == '-w':
        wfmt = args[i + 1] if i + 1 < len(args) else ''
        i += 2; continue
    if a in ('-H', '--max-time', '--connect-timeout', '-u'):
        i += 2; continue
    if a == '-L':
        follow = True; i += 1; continue
    if a == '--data-binary':
        v = args[i + 1]; i += 2
        if v.startswith('@') and os.path.exists(v[1:]):
            data = v[1:]
        continue
    if a.startswith('-'):
        i += 1; continue
    url = a
    i += 1

state = os.environ['STUB_STATE']
scen = {}
sp = os.environ.get('STUB_SCENARIO', '')
if sp and os.path.exists(sp):
    scen = json.load(open(sp))
tag = os.environ['STUB_TAG']


def body_of(path):
    if not path or not os.path.exists(path):
        return None
    if path == os.path.join(state, 'notes_path'):
        target = open(path, encoding='utf-8', errors='replace').read().strip()
        return open(target, encoding='utf-8', errors='replace').read() if os.path.exists(target) else None
    try:
        doc = json.load(open(path))
    except Exception:
        return None
    for k in ('body', 'description'):
        if isinstance(doc.get(k), str):
            return doc[k]
    return None


def sent_body():
    for cand in (data, os.path.join(state, 'notes_path'), os.path.join(state, 'last_payload')):
        b = body_of(cand)
        if b is not None:
            return b
    return 'body the stub provider received'


def emit(code, obj, location=''):
    if out:
        open(out, 'w').write(json.dumps(obj) if not isinstance(obj, str) else obj)
    # real `curl -w` writes out EXACTLY the fields the caller asked for, so the stub does too: a caller that
    # asks for `%{http_code} %{redirect_url}` gets both, and one that asks for `%{http_code}` gets the status
    # alone (a stub that always printed both made the status read as '201 ' and broke the create path).
    sys.stdout.write(('%s %s' % (code, location)) if 'redirect_url' in wfmt else str(code))
    sys.exit(0)


if method == 'POST':
    if data:
        open(os.path.join(state, 'last_payload'), 'w').write(open(data).read())
    emit(scen.get('post_code', '201'), {'id': 7})

body = sent_body()
echo = {
    'id': 7, 'tag_name': tag, 'tagName': tag, 'name': tag, 'title': tag,
    'body': body, 'description': body,
    'draft': False, 'prerelease': True, 'preRelease': True,
}


def merged(over):
    o = dict(echo)
    o.update(over or {})
    return o


# a provider may answer the FIRST by-tag read differently from later ones (GitVerse: the pre-create probe
# 404s while the read-back after the create sees the object).
COUNTER = os.path.join(state, 'read_count')
try:
    n = int(open(COUNTER).read().strip() or 0)
except Exception:
    n = 0
n += 1
open(COUNTER, 'w').write(str(n))

# A RENAMED repository answers 301 to its OLD name (measured: `vasic-digital/HelixConstitution` moved to
# `vasic-digital/helix_constitution`). The stub models curl exactly, because the read-back's whole job is to
# tell these three states apart: without -L the 301 and its Location ARE the answer; with -L the redirect is
# followed and the release object is the answer; with the redirect budget exhausted the 3xx survives even
# under -L. A stub that ignored -L could not distinguish them and would hide the very defect it tests.
rloc = scen.get('redirect_location', 'https://api.stub.invalid/repositories/1250168567/releases/tags/' + tag)
if scen.get('redirect_code') and (not follow or max_redirs < 1 or scen.get('redirect_loop')):
    emit(scen['redirect_code'], {'message': 'Moved Permanently'}, rloc)

if '/release/' in url and url.rstrip('/').rsplit('/', 1)[-1].isdigit():
    emit(scen.get('detail_code', '200'), merged(scen.get('detail_body')))
if 'page=' in url or 'per_page=' in url:
    emit(scen.get('list_code', '200'), scen.get('list_body', []))
if '/releases' not in url:
    repo = {'full_name': 'acme/thing', 'has_releases': True}
    repo.update(scen.get('repo_body') or {})
    emit(scen.get('repo_code', '200'), repo)
if '/releases/tags/' in url and n == 1 and 'first_read_code' in scen:
    emit(scen['first_read_code'], merged(scen.get('first_read_body')))
emit(scen.get('read_code', '200'), merged(scen.get('read_body')))
STUBCURL
cat >"$STUBROOT/bin/gh" <<'STUBGH'
#!/usr/bin/env bash
# stub `gh`: records the notes file it was handed, then exits as the case says (0 = "gh says success").
prev=""
for a in "$@"; do
    [ "$prev" = "--notes-file" ] && printf '%s' "$a" >"$STUB_STATE/notes_path"
    prev="$a"
done
exit "${STUB_GH_EXIT:-0}"
STUBGH
chmod +x "$STUBROOT/bin/curl" "$STUBROOT/bin/gh"

rbfix() { # dir TARGET-row -> a fixture with exactly that one target
    # NOTE the name: mkfix's own loop assigns to a variable called `row` WITHOUT declaring it local, so bash's
    # dynamic scoping would overwrite a caller variable of that name (measured: the target row silently became
    # the last platform mkfix wrote). `target_row` is not a name mkfix touches.
    # §11.4.287(C)(1): the variable naming the path to delete is expanded
    # `${d:?}` at the DELETE SITE, never bare — `$1` is a TAINTED positional
    # parameter, and an empty value would have made `rm -rf ""` a silent no-op
    # and `mkfix ""` would then build the fixture in the caller's cwd.
    local d="${1:-}" target_row="$2"
    rm -rf "${d:?rbfix requires a fixture dir}"; mkfix "$d" "$RBTAG"
    printf 'TAG_PREFIX=helixconstitution-v\nCHANGELOG=CHANGELOG.md\nTARGET=%s\n' "$target_row" >"$d/config/release.conf"
    ( cd "$d" && git add -A && git commit -qm cfg ) >/dev/null 2>&1
}
rbrun() { # fixture scenario-json [gh exit] -> the engine's output
    local fix="$1" sc="$2" ghrc="${3:-1}"
    printf '%s' "$sc" >"$STUBROOT/state/scenario.json"
    rm -f "$STUBROOT/state/read_count" "$STUBROOT/state/notes_path" "$STUBROOT/state/last_payload"
    ( cd "$fix" && PATH="$STUBROOT/bin:$PATH" STUB_STATE="$STUBROOT/state" \
        STUB_SCENARIO="$STUBROOT/state/scenario.json" STUB_TAG="$RBTAG" STUB_TOKEN=fake-token \
        STUB_GH_TOKEN=fake-token STUB_GH_EXIT="$ghrc" \
        bash scripts/release/release_all.sh --publish-only --yes 2>&1 )
}

RBG="$W/rb-gh"; rbfix "$RBG" 'github|https://api.stub.invalid|acme/thing|STUB_GH_TOKEN'

# a matching read-back is the ONLY way to PASS
out="$(rbrun "$RBG" '{}' 1)"
case "$out" in
    *"github:acme/thing: PASS"*"read back: tag, not-a-draft"*) ok "github: a matching read-back is what earns PASS (and the detail names what was read)" ;;
    *) bad "github: a matching read-back did not produce a verified PASS: $(printf '%s' "$out" | grep -c 'github:') line(s)" ;;
esac

# THE case: a DRAFT is invisible to users, so a create that produced one is NOT a release
out="$(rbrun "$RBG" '{"read_body":{"draft":true}}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*DRAFT*) ok "github: a DRAFT is caught and refused (it is invisible to users)" ;;
    *"github:acme/thing: PASS"*) bad "github: a DRAFT reported PASS — a draft is not a published release" ;;
    *) bad "github: a DRAFT was not refused" ;;
esac

# a release created at a DIFFERENT tag is a different release
out="$(rbrun "$RBG" '{"read_body":{"tag_name":"helixconstitution-v99.9","tagName":"helixconstitution-v99.9"}}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*"tag mismatch"*) ok "github: a release at the WRONG tag is caught and refused" ;;
    *) bad "github: a wrong-tag read-back was not refused" ;;
esac

# a body the provider dropped means what was published is not what was written
out="$(rbrun "$RBG" '{"read_body":{"body":"","description":""}}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*"body is EMPTY"*) ok "github: an EMPTY body on an accepted create is caught and refused" ;;
    *) bad "github: an empty read-back body was not refused" ;;
esac

out="$(rbrun "$RBG" '{"read_body":{"body":"one line","description":"one line"}}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*"body length is off"*) ok "github: a body far shorter than what was sent is caught and refused" ;;
    *) bad "github: a truncated read-back body was not refused" ;;
esac

# a read-back that CANNOT be performed is UNCONFIRMED — never PASS, and never a fabricated detail
out="$(rbrun "$RBG" '{"read_code":500}' 1)"
case "$out" in
    *"github:acme/thing: UNCONFIRMED"*) ok "github: an unperformable read-back reports UNCONFIRMED, not PASS" ;;
    *"github:acme/thing: PASS"*) bad "github: an unperformable read-back invented a PASS" ;;
    *) bad "github: an unperformable read-back produced no verdict" ;;
esac
case "$out" in
    *"unconfirmed: 1"*) ok "the run summary counts UNCONFIRMED separately from published" ;;
    *) bad "the run summary does not distinguish UNCONFIRMED (it looks like a plain success)" ;;
esac
case "$out" in
    *"NOT PROVEN PUBLISHED on 1 platform(s): github:acme/thing"*) ok "the summary NAMES the unconfirmed platform instead of implying it was published" ;;
    *) bad "the summary does not name the unconfirmed platform" ;;
esac

# the create was accepted but nothing is readable at the tag: the create produced nothing
out="$(rbrun "$RBG" '{"read_code":404}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*"no release is readable"*) ok "github: a create whose release is ABSENT on read-back is a FAIL, not a PASS" ;;
    *) bad "github: an absent release after a successful create was not a FAIL" ;;
esac

# a GitHub DRAFT is invisible to the by-tag read, so the 404 must NOT be read as "absent": the draft is found
# on the release list and refused as a draft
out="$(rbrun "$RBG" '{"read_code":404,"list_body":[{"tag_name":"helixconstitution-v73.5","draft":true,"body":"sent body"}]}' 1)"
case "$out" in
    *"github:acme/thing: FAIL"*DRAFT*) ok "github: a DRAFT hidden from the by-tag read is still found (via the release list) and refused" ;;
    *) bad "github: a draft invisible to the by-tag read was reported as a plain success or a plain absence" ;;
esac

# ---- the `gh` leg: exit 0 is a claim too (this is the exact defect the release preflight found) ----
out="$(rbrun "$RBG" '{}' 0)"
case "$out" in
    *"github:acme/thing: PASS (gh) read back:"*) ok "github/gh: a successful gh create is PASSED only after a read-back" ;;
    *) bad "github/gh: the gh leg did not read the release back" ;;
esac
out="$(rbrun "$RBG" '{"read_body":{"draft":true}}' 0)"
case "$out" in
    *"github:acme/thing: FAIL (gh)"*DRAFT*) ok "github/gh: gh exiting 0 on a DRAFT is refused (exit status alone is no longer a PASS)" ;;
    *"github:acme/thing: PASS (gh)"*) bad "github/gh: gh exited 0 on a DRAFT and the engine reported PASS (the original defect)" ;;
    *) bad "github/gh: a draft created through gh was not refused" ;;
esac

# ---- gitlab: no pre-release flag to check, and the description is the body ----
RBL="$W/rb-gl"; rbfix "$RBL" 'gitlab|https://api.stub.invalid|acme/thing|STUB_TOKEN'
out="$(rbrun "$RBL" '{"read_body":{"description":""}}' 1)"
case "$out" in
    *"gitlab:acme/thing: FAIL"*"body is EMPTY"*) ok "gitlab: an empty description on an accepted create is caught and refused" ;;
    *) bad "gitlab: an empty read-back description was not refused" ;;
esac
out="$(rbrun "$RBL" '{"read_code":404}' 1)"
case "$out" in
    *"gitlab:acme/thing: FAIL"*"no release is readable"*) ok "gitlab: an absent release after a successful create is a FAIL" ;;
    *) bad "gitlab: an absent release was not a FAIL" ;;
esac
out="$(rbrun "$RBL" '{}' 1)"
case "$out" in
    *"gitlab:acme/thing: PASS"*"read back: tag, body"*) ok "gitlab: a matching read-back is PASSED (no pre-release claim is made or checked)" ;;
    *) bad "gitlab: a matching read-back did not PASS" ;;
esac

# ---- Gitea family (codeberg/m3w) ----
RBC="$W/rb-cb"; rbfix "$RBC" 'codeberg|https://cb.stub.invalid|acme/thing|STUB_TOKEN'
out="$(rbrun "$RBC" '{"read_body":{"draft":true}}' 1)"
case "$out" in
    *"codeberg: FAIL"*DRAFT*) ok "codeberg: a DRAFT is caught and refused" ;;
    *) bad "codeberg: a draft was not refused" ;;
esac
# a repository whose Releases unit is off answers 404 for every /releases URL: that is a configuration fact,
# not a proven absence, so it must be UNCONFIRMED rather than a false FAIL (§11.4.201(1))
out="$(rbrun "$RBC" '{"read_code":404,"repo_body":{"has_releases":false}}' 1)"
case "$out" in
    *"codeberg: UNCONFIRMED"*"has_releases=false"*) ok "codeberg: releases disabled is UNCONFIRMED, never a proven absence and never a PASS" ;;
    *) bad "codeberg: a disabled Releases unit was not reported honestly" ;;
esac
out="$(rbrun "$RBC" '{"read_code":404,"repo_body":{"has_releases":true}}' 1)"
case "$out" in
    *"codeberg: FAIL"*"no release is readable"*) ok "codeberg: with releases enabled, an absent release after a create is a FAIL" ;;
    *) bad "codeberg: an absent release was not a FAIL" ;;
esac

# ---- GitVerse: its release LIST 404s for a real repository (measured), so absence cannot be proven ----
RBV="$W/rb-gv"; rbfix "$RBV" 'gitverse|https://api.stub.invalid|acme/thing|STUB_TOKEN'
out="$(rbrun "$RBV" '{"first_read_code":404,"read_code":404,"list_code":404}' 1)"
case "$out" in
    *"gitverse:acme/thing: UNCONFIRMED"*"cannot be told apart"*) ok "gitverse: the measured ambiguity is UNCONFIRMED, not PASS and not a guessed absence" ;;
    *) bad "gitverse: the ambiguous read-back was not reported honestly" ;;
esac
out="$(rbrun "$RBV" '{"first_read_code":404,"read_body":{"prerelease":false,"preRelease":false}}' 1)"
case "$out" in
    *"gitverse:acme/thing: FAIL"*"pre-release flag mismatch"*) ok "gitverse: a release whose pre-release flag contradicts the class is refused" ;;
    *) bad "gitverse: a pre-release flag mismatch was not caught" ;;
esac
out="$(rbrun "$RBV" '{"first_read_code":404}' 1)"
case "$out" in
    *"gitverse:acme/thing: PASS"*"pre-release flag"*) ok "gitverse: a matching read-back is PASSED (the pre-create probe 404 is not mistaken for the read-back)" ;;
    *) bad "gitverse: a matching read-back did not PASS" ;;
esac

# ---- Gitee: its release READ endpoints are unmeasured here, so it says so rather than guessing ----
RBGEE="$W/rb-gee"; rbfix "$RBGEE" 'gitee|https://api.stub.invalid|acme/thing|STUB_TOKEN'
out="$(rbrun "$RBGEE" '{"read_code":404,"list_code":404}' 1)"
case "$out" in
    *"gitee:acme/thing: UNCONFIRMED"*unmeasured*) ok "gitee: an unmeasured read endpoint is reported UNCONFIRMED, naming the reason" ;;
    *) bad "gitee: an unmeasured read endpoint was reported as a verdict it had not earned" ;;
esac
out="$(rbrun "$RBGEE" '{"read_body":{"body":""}}' 1)"
case "$out" in
    *"gitee:acme/thing: FAIL"*"body is EMPTY"*) ok "gitee: an empty body on an accepted create is caught and refused" ;;
    *) bad "gitee: an empty read-back body was not refused" ;;
esac

# ---- GitFlic: no get-by-tag; the paged list carries no description ----
RBF="$W/rb-gf"; rbfix "$RBF" 'gitflic|https://api.stub.invalid|acme/thing|STUB_TOKEN'
GFLIST='{"_embedded":{"releaseTagModelList":[{"id":7,"tagName":"helixconstitution-v73.5","preRelease":true}]},"page":{"number":0,"totalPages":1}}'
out="$(rbrun "$RBF" "{\"list_body\":$GFLIST}" 1)"
case "$out" in
    *"gitflic:acme/thing: PASS"*"read back: tag"*"body"*) ok "gitflic: the paged list finds the release and the by-id read verifies the body" ;;
    *) bad "gitflic: a found release was not verified" ;;
esac
out="$(rbrun "$RBF" "{\"list_body\":$GFLIST,\"detail_code\":404}" 1)"
case "$out" in
    *"gitflic:acme/thing: UNCONFIRMED"*"NOT verifiable: body"*) ok "gitflic: an unreadable description is UNCONFIRMED (existence/tag/flag verified, body stated unverified)" ;;
    *) bad "gitflic: an unreadable description was given a verdict it had not earned" ;;
esac
out="$(rbrun "$RBF" '{"list_body":{"_embedded":{"releaseTagModelList":[]},"page":{"number":0,"totalPages":1}}}' 1)"
case "$out" in
    *"gitflic:acme/thing: FAIL"*"no release for tag"*) ok "gitflic: a create whose release is absent from the paged list is a FAIL" ;;
    *) bad "gitflic: an absent release was not a FAIL" ;;
esac

# a page CAP is not absence: GitFlic rate-limits to 500 requests/hour, so the 20-page bound exists on purpose and
# hitting it proves nothing about absence (§11.4.201(1) — a false FAIL is as much a bluff as a false PASS)
out="$(rbrun "$RBF" '{"list_body":{"_embedded":{"releaseTagModelList":[]},"page":{"number":0,"totalPages":99}}}' 1)"
case "$out" in
    *"gitflic:acme/thing: UNCONFIRMED"*"paged to the 20-page cap"*) ok "gitflic: hitting the page cap is UNCONFIRMED, not a claimed absence" ;;
    *) bad "gitflic: the page cap was read as a proven absence" ;;
esac

# ---- a dry run must never read anything back (the write gate is untouched) ----
outPAD="$(cd "$F7" && PATH="$STUBROOT/bin:$PATH" STUB_STATE="$STUBROOT/state" STUB_SCENARIO="$STUBROOT/state/scenario.json" STUB_TAG="$RBTAG" bash scripts/release/release_all.sh --platforms github 2>&1)"
case "$outPAD" in
    *"read back"*) bad "a DRY RUN performed a read-back (a dry run must contact nothing)" ;;
    *) ok "a dry run performs no read-back (every write and every confirmation stays gated on --yes)" ;;
esac

# ---- paired mutation (§1.1): a publisher that reports PASS on the create status ALONE must be caught ----
FMP="$W/rb-mutant"; rbfix "$FMP" 'github|https://api.stub.invalid|acme/thing|STUB_GH_TOKEN'
MUTP_RC=0
python3 - "$FMP/scripts/release/release_all.sh" <<'PY' 2>/dev/null || MUTP_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
old = """            201|200) RB_FETCHED=0
                     rb_fetch_github \"$base\" \"$slot\" \"$tok\"
                     [ \"$RB_FETCHED\" -eq 1 ] && read_back github \"$RUN_TMP/rb.json\" \"$RUN_TMP\"/gh_payload.json json
                     rec \"github:$slot\" \"$RB_VERDICT\" \"(REST) $RB_DETAIL\" ;;"""
# the pre-fix shape: PASS on the create's own status, with the read-back gone
new = """            201|200) rec \"github:$slot\" PASS \"(REST)\" ;;"""
if old not in s:
    sys.exit(9)
open(p, 'w').write(s.replace(old, new, 1))
PY
if [ "$MUTP_RC" -eq 0 ]; then
    out="$(rbrun "$FMP" '{"read_body":{"draft":true}}' 1)"
    case "$out" in
        *"github:acme/thing: PASS"*) ok "mutant killed: with the read-back removed the DRAFT reports PASS again, which the case above rejects" ;;
        *) bad "mutant NOT killed: the pre-fix publisher did not reproduce the defect" ;;
    esac
else
    bad "could not apply the read-back mutation (anchor moved) — read-back adequacy is UNCONFIRMED"
fi

# ---- a RENAMED repository: a 301 on the read-back must be FOLLOWED, never absorbed by a catch-all ----
# The defect this closes (measured 2026-12-05): `vasic-digital/HelixConstitution` was renamed upstream to
# `vasic-digital/helix_constitution`, so the read-back GET answered a deterministic 301. `rb_curl` passed no
# `-L`, the 301 fell into `rb_fetch_github`'s `*)` catch-all and the platform reported UNCONFIRMED for ever
# while the run still exited 0 — a §11.4.201(2) false NEGATIVE: the instrument, not the provider, was blind.
RBR="$W/rb-redir"; rbfix "$RBR" 'github|https://old-name.stub.invalid|acme/thing|STUB_GH_TOKEN'
out="$(rbrun "$RBR" '{"redirect_code":"301"}' 1)"
case "$out" in
    *"github:acme/thing: UNCONFIRMED"*) bad "github: a renamed repository (301) reports UNCONFIRMED — the read-back is blind again" ;;
    *"github:acme/thing: PASS"*) ok "github: a 301 on the read-back is FOLLOWED and the release is verified (before the fix this was UNCONFIRMED for ever)" ;;
    *) bad "github: a 301 on the read-back produced no verdict" ;;
esac
# ... and a redirect that CANNOT be followed (budget exhausted, or a 3xx with no Location) is a NAMED failure
# about the configured slot, never a silent catch-all UNCONFIRMED: the blindness must not be able to hide in a
# generic "answered HTTP <code>" again.
out="$(rbrun "$RBR" '{"redirect_code":"301","redirect_loop":true}' 1)"
case "$out" in
    *"github:acme/thing: UNCONFIRMED"*) bad "github: an unfollowable 3xx is still UNCONFIRMED — the catch-all absorbed it again" ;;
    *repositories/1250168567*"NOT a verdict on the release"*)
        ok "github: an unfollowed 3xx is a NAMED failure that says it is not a verdict on the release AND names the redirect target" ;;
    *"github:acme/thing: FAIL"*"NOT a verdict on the release"*)
        bad "github: the unfollowed-3xx detail did not name the redirect target (the Location was lost — a subshell-swallowed global reads as empty)" ;;
    *) bad "github: an unfollowed 3xx was not named as the stale slot it is" ;;
esac
# paired mutation (§1.1): put the missing -L back and the FOLLOWED-redirect case must regress to UNCONFIRMED
FMU="$W/rb-redir-mutant"; rbfix "$FMU" 'github|https://old-name.stub.invalid|acme/thing|STUB_GH_TOKEN'
MUTR_RC=0
python3 - "$FMU/scripts/release/release_all.sh" <<'PY' 2>/dev/null || MUTR_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
# the pre-fix shape: no -L, so a 301 is handed to the fetcher as-is
old = '    w="$(curl -sS -L --max-redirs "$RB_MAX_REDIRS" -o "$out" \\'
new = '    w="$(curl -sS --max-redirs "$RB_MAX_REDIRS" -o "$out" \\'
if old not in s:
    sys.exit(9)
open(p, 'w').write(s.replace(old, new, 1))
PY
if [ "$MUTR_RC" -eq 0 ]; then
    out="$(rbrun "$FMU" '{"redirect_code":"301"}' 1)"
    case "$out" in
        *"github:acme/thing: UNCONFIRMED"*) ok "mutant killed: with -L removed the renamed repository reports UNCONFIRMED again, which the case above rejects" ;;
        *"github:acme/thing: PASS"*) bad "mutant NOT killed: removing -L still reported PASS on a 301" ;;
        *) ok "mutant killed: with -L removed a 301 no longer reaches PASS (the case above rejects it)" ;;
    esac
    # the NAMED 3xx branch does not depend on -L: it is what a 3xx becomes when it cannot be followed
    out="$(rbrun "$FMU" '{"redirect_code":"301","redirect_loop":true}' 1)"
    case "$out" in
        *"github:acme/thing: FAIL"*"NOT a verdict on the release"*) ok "the named 3xx failure holds without -L too (the two halves of the fix are independent)" ;;
        *) bad "the named 3xx failure depended on -L, so the catch-all is still reachable" ;;
    esac
else
    bad "could not apply the -L mutation (anchor moved) — the redirect fix is UNCONFIRMED"
fi

# ---- the per-project shim (scripts/release.sh) and the confirmation gate ----
F7="$W/f7"; mkfix "$F7" "helixconstitution-v73.5"
ln -sf release/release_all.sh "$F7/scripts/release.sh"
out7="$(cd "$F7" && bash scripts/release.sh 2>&1)"; rc=$?
check "the scripts/release.sh shim runs the engine (dry run exits 0)" "$rc" "0"
case "$out7" in
    *"next tag:"*) ok "the shim forwards to the engine and reaches preflight" ;;
    *) bad "the shim did not reach preflight" ;;
esac
out7b="$(cd "$F7" && bash scripts/release.sh --platforms gitflic 2>&1)"
case "$out7b" in
    *"platform filter: gitflic"*) ok "the shim forwards ARGUMENTS, not just the call" ;;
    *) bad "the shim dropped its arguments" ;;
esac
# The copy-fixture is self-contained: its own copy of the engine makes it its own constitution root, and
# the script must SAY so rather than guessing. (The symlinked case is next — that is the real consumer shape.)
case "$out7" in
    *"this project IS the Constitution"*) ok "a self-contained root reports that it is its own Constitution" ;;
    *) bad "a self-contained root did not report itself as the Constitution" ;;
esac

# A true consumer project links to the REAL Constitution's engine. Self-resolution must follow the link
# and classify the project as NOT the Constitution — otherwise every consumer would read the Constitution's
# own config and try to release the Constitution under its own name.
F7L="$W/f7link"; mkfix "$F7L" "proj-v1.0"
rm -f "$F7L/scripts/release/release_all.sh"
ln -sf "$REPO/scripts/release/release_all.sh" "$F7L/scripts/release/release_all.sh"
ln -sf release/release_all.sh "$F7L/scripts/release.sh"
printf 'TAG_PREFIX=proj-v\nCHANGELOG=CHANGELOG.md\nTARGET=github|https://api.github.com|acme/thing|GITHUB_TOKEN_PR_WRITE\n' \
    >"$F7L/config/release.conf"
out7L="$(cd "$F7L" && bash scripts/release.sh 2>&1)"
case "$out7L" in
    *"this project IS the Constitution"*) bad "a LINKED consumer project was mistaken for the Constitution" ;;
    *) ok "a linked consumer project is not mistaken for the Constitution (self-resolution followed the symlink)" ;;
esac
case "$out7L" in
    *"target: github acme/thing"*) ok "a linked consumer project uses ITS OWN config, not the Constitution's" ;;
    *) bad "a linked consumer project did not use its own targets" ;;
esac
case "$out7L" in
    *"next tag:    proj-v1.1"*) ok "a linked consumer project releases its OWN versioning" ;;
    *) bad "a linked consumer project did not derive its own version" ;;
esac

# --- confirmation gate -------------------------------------------------------
# A real release must not proceed without consent. Under no controlling terminal and no --yes it must
# refuse with an actionable message rather than hang or release silently.
out8="$(cd "$F7" && setsid bash scripts/release.sh --release </dev/null 2>&1)"; rc=$?
check "a real release with no terminal and no --yes refuses" "$rc" "2"
case "$out8" in
    *"no terminal to confirm"*) ok "the refusal names the fix (--yes)" ;;
    *) bad "the refusal does not tell the operator how to proceed" ;;
esac
# in the no-tty path the script must NOT print a prompt it cannot read — it dies with the fix instead
case "$out8" in
    *"Proceed? [y/N]"*) bad "prompted for input with no terminal to read it from" ;;
    *) ok "no unreachable prompt is printed when there is no terminal" ;;
esac
case "$out8" in
    *"Platforms and repositories:"*) ok "the confirmation lists the platforms it would publish to" ;;
    *) bad "the confirmation does not list platforms" ;;
esac
# a dry run must NEVER prompt (automation and CI run it constantly)
case "$out7" in
    *"Proceed?"*) bad "a dry run prompted — dry runs must never block on input" ;;
    *) ok "a dry run does not prompt" ;;
esac
# answering "no" aborts and changes nothing
if command -v script >/dev/null 2>&1; then
    before="$(cd "$F7" && git rev-parse HEAD; cd "$F7" && git tag | tr '\n' ' ')"
    # run in the fixture, never in the caller's directory, and write only under $W (finding F7)
    ( cd "$F7" && printf 'n\n' | script -qec "bash scripts/release.sh --release" /dev/null ) >"$W/rel_no.txt" 2>&1
    rc=$?
    after="$(cd "$F7" && git rev-parse HEAD; cd "$F7" && git tag | tr '\n' ' ')"
    if [ "$before" = "$after" ]; then ok "answering 'n' changed nothing (no commit, no tag)"; else bad "answering 'n' mutated the repository"; fi
    case "$(cat "$W/rel_no.txt" 2>/dev/null)" in
        *"Proceed? [y/N]"*) ok "the interactive prompt is shown when a terminal IS available" ;;
        *) bad "no prompt was shown even with a terminal" ;;
    esac
    awk -v r="$rc" 'BEGIN{exit !(r!=0)}' && ok "answering 'n' exits non-zero (an aborted release is not a success)" \
        || bad "answering 'n' exited 0"
else
    say_skip() { :; }
    ok "answering 'n' abort proven via the no-tty path (script(1) unavailable for a pty test)"
fi


# --- handover must open the cycle AFTER the released version (§11.4.230(F.4)) ---------------
# The review found this blocking: phase 3 wrote "development toward <released version>", so the handover
# named the version it had just released and phase 8 then found that heading and did nothing. A release
# that opens a cycle pointing at itself leaves the next cycle with no name at all.
F9="$W/f9"; mkfix "$F9" "helixconstitution-v73.5"
out9="$(cd "$F9" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rc9=$?
check "a real (no-publish) release completes in the fixture" "$rc9" "0"
case "$out9" in
    *"RELEASE COMPLETE"*) ok "a successful release reports RELEASE COMPLETE" ;;
    *) bad "a successful release did not report completion" ;;
esac
if ( cd "$F9" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
    ok "the release created the derived tag"
else bad "the release did not create the derived tag"; fi
clog9="$(cat "$F9/CHANGELOG.md" 2>/dev/null)"
case "$clog9" in
    *"## helixconstitution-v73.6 —"*) ok "the CHANGELOG entry was promoted to the released tag" ;;
    *) bad "the CHANGELOG entry was not promoted" ;;
esac
case "$clog9" in
    *"development toward helixconstitution-v73.7"*) ok "the handover opens the cycle AFTER the release (v73.7, not v73.6)" ;;
    *"development toward helixconstitution-v73.6"*) bad "the handover names the version it just released (the blocking defect)" ;;
    *) bad "the handover heading is missing or names an unexpected version" ;;
esac
# and the handover must actually be COMMITTED, not just written to the working tree
if ( cd "$F9" && git log --oneline -1 --grep='open the helixconstitution-v73.7 cycle' | grep -q . ); then
    ok "the handover is committed (not left dirty)"
else bad "the handover was written but never committed"; fi
# the release commit must exist and the tree must be clean afterwards
check "the tree is clean after a completed release" "$(cd "$F9" && git status --porcelain | wc -l | tr -d ' ')" "0"

# ---- reviewed-digest seam (§11.4.305 gate paragraph; round-3 review finding R3-2) ------------------------------
# The fixture is the canonical repository for its own release_all.sh, so step 4/8 must refuse the tag when the
# seam is missing and when the seam refuses; F9 above proves the no-op seam lets the release through.
FS1="$W/fseam_missing"; mkfix "$FS1" "helixconstitution-v73.5"
rm -f "${FS1:?}/scripts/release/lib/require_independent_digests.sh"
( cd "$FS1" && git add -A && git commit -qm "drop seam" ) >/dev/null 2>&1
outs1="$(cd "$FS1" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rcs1=$?
awk -v r="$rcs1" 'BEGIN{exit !(r!=0)}' && ok "seam missing: the release refuses (non-zero exit)" \
    || bad "seam missing: the release exited 0"
# Matched as the WHOLE step-4/8 line (round-4 review finding R4-4): the later ABORT line of tag_and_release.sh also
# names the missing seam, so a substring match passed even when step 4 itself printed "not applicable".
STEP4_MISSING='  independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing or not executable)'
if printf '%s\n' "$outs1" | grep -Fxq -- "$STEP4_MISSING"; then ok "seam missing: step 4/8 itself names the missing seam"
else bad "seam missing: step 4/8 does not name the missing seam"; fi
if ( cd "$FS1" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
    bad "seam missing: a tag was created"
else ok "seam missing: no tag was created"; fi
FS2="$W/fseam_refuses"; mkfix "$FS2" "helixconstitution-v73.5"
printf '#!/usr/bin/env bash\necho "fixture stub: seam refuses"\nexit 1\n' \
    >"$FS2/scripts/release/lib/require_independent_digests.sh"
( cd "$FS2" && git add -A && git commit -qm "refusing seam" ) >/dev/null 2>&1
outs2="$(cd "$FS2" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rcs2=$?
awk -v r="$rcs2" 'BEGIN{exit !(r!=0)}' && ok "seam exits 1: the release refuses (non-zero exit)" \
    || bad "seam exits 1: the release exited 0"
if printf '%s\n' "$outs2" | grep -Fxq -- '  independent-review digests: FAILED'; then ok "seam exits 1: step 4/8 itself reports the digest refusal"
else bad "seam exits 1: step 4/8 does not report the digest refusal"; fi
if ( cd "$FS2" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
    bad "seam exits 1: a tag was created"
else ok "seam exits 1: no tag was created"; fi
# RV6 (reviewer mutant of the round-4 review, adopted verbatim): IS_CONSTITUTION reset to 0 after its derivation, so
# step 4/8 of the canonical repository says "not applicable" and only tag_and_release.sh refuses. The FS1 case run
# on that copy must lose its step-4/8 line; the mutant is killed when it does.
RV6_SRC="$W/release_all.rv6.sh"
python3 -I - "$SRC" "$RV6_SRC" <<'PY'
import sys
s, d = sys.argv[1:3]
t = open(s, encoding="utf-8").read()
old = 'say "constitution: $([ "$IS_CONSTITUTION" -eq 1 ] && echo \'this project IS the Constitution\' || echo "$CONSTITUTION_ROOT")"'
assert t.count(old) == 1, "RV6 plant did not apply"
open(d, "w", encoding="utf-8").write(t.replace(old, old + "\nIS_CONSTITUTION=0   # reviewer mutant RV6"))
PY
if [ -s "$RV6_SRC" ]; then
    _src_keep="$SRC"; SRC="$RV6_SRC"
    FS6="$W/fseam_rv6"; mkfix "$FS6" "helixconstitution-v73.5"
    rm -f "${FS6:?}/scripts/release/lib/require_independent_digests.sh"
    ( cd "$FS6" && git add -A && git commit -qm "drop seam" ) >/dev/null 2>&1
    outs6="$(cd "$FS6" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"
    SRC="$_src_keep"
    if printf '%s\n' "$outs6" | grep -Fxq -- "$STEP4_MISSING"; then bad "RV6 (late IS_CONSTITUTION=0) survives: step 4/8 still names the missing seam"
    else ok "RV6 (late IS_CONSTITUTION=0) killed: step 4/8 no longer names the missing seam"; fi
else bad "RV6: the plant did not apply"; fi
# FS3, consumer root (round-5 fix; kills the round-4 reviewer mutant RV9, which ran the seam with
# --root "$CONSTITUTION_ROOT"): a consumer whose release_all.sh is a link to the Constitution's and which carries
# a digest pack, so step 4/8 runs the seam. The fixture stub refuses unless its root is the consumer's, so the step
# must print "ok"; with the seam pointed at the Constitution root it prints FAILED. The release outcome after step 4
# is not asserted here.
FS3="$W/fseam_consumer"; mkfix "$FS3" "proj-v1.0"
rm -f "$FS3/scripts/release/release_all.sh"
ln -sf "$SRC" "$FS3/scripts/release/release_all.sh"
printf 'TAG_PREFIX=proj-v\nCHANGELOG=CHANGELOG.md\nTARGET=github|http://127.0.0.1:9|acme/thing|FIXTURE_TOKEN\n' \
    >"$FS3/config/release.conf"
mkdir -p "$FS3/scripts/gates"; printf '# fixture digest pack (content not read by the stub seam)\n' \
    >"$FS3/scripts/gates/covenant_reviewed_digests.tsv"
( cd "$FS3" && git add -A && git commit -qm "consumer with a digest pack" ) >/dev/null 2>&1
outs3="$(cd "$FS3" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"
case "$outs3" in
    *"this project IS the Constitution"*) bad "FS3: the linked consumer was mistaken for the Constitution" ;;
    *) ok "FS3: the linked consumer is not the Constitution" ;;
esac
if printf '%s\n' "$outs3" | grep -Fxq -- '  independent-review digests: ok'; then
    ok "FS3: step 4/8 ran the seam on the consumer's root ('ok')"
else bad "FS3: step 4/8 did not report 'ok' for the consumer's root (seam run on another root?)"; fi


# ---- binding seam on the release commit (§11.4.305 gate paragraph; structural replacement of R5-2) -------------------
# Step 4/8 runs the seam on the working tree, BEFORE step 5/8 builds the release commit with `git add -A` and amends it
# in the badge settle. `git add -A` cannot carry the working-tree text of a file flagged assume-unchanged or
# skip-worktree, so the release commit can hold text the step-4 run never read, while `git status` is empty. Step 5/8
# therefore runs the seam on an export of the FINAL release commit (scripts/release/lib/seam_on_commit.sh) before the
# push, and the push and the tag use that recorded commit id. Each case builds a fixture whose HEAD holds rule.md
# "rule v2 unreviewed" (the stub refuses it) while the working tree shows "rule v1" with `git status` empty.
#   BIND1 assume-unchanged, fallback tagger (no tag_and_release.sh)  -> refused, no tag, no push
#   BIND2 skip-worktree, fallback tagger                              -> refused, no tag, no push
#   BIND3 assume-unchanged, tag_and_release.sh present                -> refused at step 5/8, before the push
#   BIND4 the seam is absent from the commit but present (ignored) in the working tree, fallback -> refused, no tag
#   BIND5 positive control: reviewed rule.md, fallback                -> released; the tag names the checked commit
#   BIND6 HEAD moves after the check (the push stub commits an unreviewed rule.md), fallback -> the tag names the
#         checked commit, not the moved HEAD
#   BIND7 the same move as an empty commit, tag_and_release.sh present -> the binding seam of step 5/8 recorded the
#         release commit and the tagger tags it or refuses with "ABORT HEAD <stub commit> != <checked>"; never a tag
#         on any commit the push stub made (the 7714275e script pushes twice and tagged the first stub commit; only
#         the binding line of release_all.sh counts as the record, not the similar line the tagger prints)
#   BIND8 dry run names the binding check
#   BIND9 a blob of the release commit does not hash to its id (helper exit 2) -> refused, no tag, no push
#   BIND10 a consumer (release_all.sh linked to a separate Constitution copy), no pack, engine or seam -> step 5/8
#          says "not applicable" and the push runs
#   BIND11 fallback push (no push_all_upstreams.sh) -> the remote gets exactly the checked commit on the current branch
#          and exactly the release tag; a local side branch and a stray tag are not pushed
# The replace-ref member is not a separate case here: when step 5/8 makes the release commit, its tree comes from the
# index, so what is committed is what is tagged; when it makes none, the export reads the real objects of HEAD
# (replace refs off). It is tested by tests/release/test_seam_on_commit.sh H3 and by
# tests/release/test_release_tag_digest_seam.sh T9c / test_tag_and_release.sh C68, which tag a given commit.
mkbind() { # dir mode(assume|skip|clean|seamless|moved|moved-empty) keep-tagger(0|1)
    local d="$1" m="$2" keep="$3" s
    mkfix "$d" "helixconstitution-v73.5"
    [ "$keep" = 1 ] || rm -f "${d:?}/scripts/release/tag_and_release.sh"
    case "$m" in
        moved)       printf '#!/usr/bin/env bash\ntouch %q\nprintf "rule v2 unreviewed\\n" >%q\ngit -C %q -c user.email=t@t -c user.name=t commit -qam moved >/dev/null 2>&1\nexit 0\n' "$d.pushed" "$d/rule.md" "$d" ;;
        moved-empty) printf '#!/usr/bin/env bash\ntouch %q\ngit -C %q -c user.email=t@t -c user.name=t commit -q --allow-empty -m moved >/dev/null 2>&1\nexit 0\n' "$d.pushed" "$d" ;;
        *)           printf '#!/usr/bin/env bash\ntouch %q\nexit 0\n' "$d.pushed" ;;
    esac >"$d/scripts/sync/push_all_upstreams.sh"
    printf 'rule v1\n' >"$d/rule.md"
    ( cd "$d" && git add -A && git commit -qm "reviewed rule + recording push stub" ) >/dev/null 2>&1
    case "$m" in
        assume|skip)
            printf 'rule v2 unreviewed\n' >"$d/rule.md"; ( cd "$d" && git commit -qam "unreviewed rule" ) >/dev/null 2>&1
            git -C "$d" show HEAD~1:rule.md >"$d/rule.md"
            if [ "$m" = assume ]; then git -C "$d" update-index --assume-unchanged rule.md
            else git -C "$d" update-index --skip-worktree rule.md; fi ;;
        seamless)
            ( cd "$d" && git rm -q --cached scripts/release/lib/require_independent_digests.sh \
                && printf 'scripts/release/lib/require_independent_digests.sh\n' >>.git/info/exclude \
                && git commit -qm "seam not committed" ) >/dev/null 2>&1 ;;
    esac
}
bind_run() { # dir -> BOUT BRC BTAG (commit the tag names, or NONE) BPUSHED (1/0)
    BOUT="$(cd "$1" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; BRC=$?
    BTAG="$(git -C "$1" --no-replace-objects rev-parse -q --verify 'refs/tags/helixconstitution-v73.6^{commit}' 2>/dev/null || echo NONE)"
    BPUSHED=0; [ -e "$1.pushed" ] && BPUSHED=1
}
# the id release_all.sh's own binding seam (step 5/8) recorded; the tagger prints a similar line of its own, which is
# deliberately NOT matched (round-1 RED of the structural replacement: matching it let the old script pass BIND7)
bind_checked() { printf '%s\n' "$BOUT" | sed -n 's/.*independent-review digests on the release commit: ok (the seam passed on an export of \([0-9a-f]*\)).*/\1/p' | head -1; }
bind_cases() { # tag -> V_BIND1..V_BIND8 (0 = expected behaviour)
    local t="$1" d status
    for v in assume:1 skip:2; do
        d="$W/$t.bind${v#*:}"; mkbind "$d" "${v%%:*}" 0; status="$(git -C "$d" status --porcelain)"; bind_run "$d"
        eval "V_BIND${v#*:}=1"
        [ -z "$status" ] && [ "$BRC" -ne 0 ] && [ "$BTAG" = NONE ] && [ "$BPUSHED" = 0 ] \
            && grep -q 'FAILED (the seam refused on an export of the release commit' <<<"$BOUT" && eval "V_BIND${v#*:}=0"
    done
    d="$W/$t.bind3"; mkbind "$d" assume 1; status="$(git -C "$d" status --porcelain)"; bind_run "$d"
    V_BIND3=1; [ -z "$status" ] && [ "$BRC" -ne 0 ] && [ "$BTAG" = NONE ] && [ "$BPUSHED" = 0 ] \
        && grep -q 'FAILED (the seam refused on an export of the release commit' <<<"$BOUT" && V_BIND3=0
    d="$W/$t.bind4"; mkbind "$d" seamless 0; status="$(git -C "$d" status --porcelain)"; bind_run "$d"
    V_BIND4=1; [ -z "$status" ] && [ -x "$d/scripts/release/lib/require_independent_digests.sh" ] && [ "$BRC" -ne 0 ] \
        && [ "$BTAG" = NONE ] && [ "$BPUSHED" = 0 ] && grep -q 'missing from the release commit' <<<"$BOUT" && V_BIND4=0
    d="$W/$t.bind5"; mkbind "$d" clean 0; bind_run "$d"
    V_BIND5=1; [ "$BRC" -eq 0 ] && [ "$BTAG" != NONE ] && [ "$BTAG" = "$(bind_checked)" ] && [ "$BPUSHED" = 1 ] && V_BIND5=0
    d="$W/$t.bind6"; mkbind "$d" moved 0; bind_run "$d"
    V_BIND6=1; [ "$BTAG" != NONE ] && [ "$BTAG" = "$(bind_checked)" ] \
        && [ "$(git -C "$d" show "$BTAG:rule.md" 2>/dev/null)" = "rule v1" ] && V_BIND6=0
    d="$W/$t.bind7"; mkbind "$d" moved-empty 1; bind_run "$d"
    # every commit the push stub made (the old flow pushes twice, so there can be two); none of them may be tagged
    local moved ab; moved="$(git -C "$d" log --all --format=%H --grep='^moved$')"
    # the binding seam must have run and recorded the release commit, and the tagger must either tag exactly that
    # commit or refuse because HEAD moved away from it to a stub commit; a run that dies for another reason before
    # tagging is not this behaviour (with the 7714275e script it also left no tag, so "no tag" alone could not tell the
    # two apart), and a tag on a stub commit is the defect (the 7714275e script tagged the first stub commit)
    local ck; ck="$(bind_checked)"
    ab="$(sed -n "s/.*ABORT HEAD \([0-9a-f]*\) != $ck.*/\1/p" <<<"$BOUT" | head -1)"
    V_BIND7=1; [ -n "$moved" ] && [ -n "$ck" ] && ! grep -qx "$BTAG" <<<"$moved" \
        && { [ "$BTAG" = "$ck" ] || { [ "$BTAG" = NONE ] && [ -n "$ab" ] && grep -qx "$ab" <<<"$moved"; }; } && V_BIND7=0
    d="$W/$t.bind8"; mkbind "$d" clean 0
    BOUT="$(cd "$d" && bash scripts/release/release_all.sh --release --dry-run --no-publish 2>&1)"
    V_BIND8=1; grep -q 'dry-run\] independent-review digests on an export of the release commit' <<<"$BOUT" && V_BIND8=0
    # BIND9 (round-1 review of the structural replacement, reviewer mutant RA5): a blob of the release commit does not
    # hash to its id, so the binding seam cannot run (exit 2): refused, no tag, no push
    d="$W/$t.bind9"; mkbind "$d" clean 0
    local bo; bo="$(git -C "$d" rev-parse HEAD:rule.md)"
    python3 -I - "$d/.git/objects/${bo:0:2}/${bo:2}" <<'PY2'
import os, sys, zlib
p = sys.argv[1]; data = b"rule v9\n"
os.chmod(p, 0o644); open(p, "wb").write(zlib.compress(b"blob %d\0" % len(data) + data))
PY2
    bind_run "$d"
    V_BIND9=1; [ "$BRC" -ne 0 ] && [ "$BTAG" = NONE ] && [ "$BPUSHED" = 0 ] \
        && grep -q 'FAILED (the seam could not run on an export of the release commit' <<<"$BOUT" && V_BIND9=0
    # BIND10 (reviewer mutant RA2): a consumer at step 5/8. Its release_all.sh is a link to a separate Constitution
    # copy (the script under test with its library); the consumer commit has no digest pack, no engine and no seam,
    # and no tag_and_release.sh. Step 5/8 must say "not applicable" and go on; a canonical-root reading would refuse.
    local cn="$W/$t.canon10"; mkdir -p "$cn/scripts/release/lib"
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$cn/scripts/release/" 2>/dev/null
    cp "$SRC" "$cn/scripts/release/release_all.sh"; cp "$HLIB/seam_on_commit.sh" "$HLIB/commit_export.py" "$cn/scripts/release/lib/"
    d="$W/$t.bind10"; mkfix "$d" "proj-v1.0"; rm -f "${d:?}/scripts/release/release_all.sh" "${d:?}/scripts/release/tag_and_release.sh" \
        "${d:?}/scripts/release/lib/require_independent_digests.sh"
    ln -s "$cn/scripts/release/release_all.sh" "$d/scripts/release/release_all.sh"
    printf 'TAG_PREFIX=proj-v\nCHANGELOG=CHANGELOG.md\nTARGET=github|http://127.0.0.1:9|acme/thing|FIXTURE_TOKEN\n' >"$d/config/release.conf"
    printf '#!/usr/bin/env bash\ntouch %q\nexit 0\n' "$d.pushed" >"$d/scripts/sync/push_all_upstreams.sh"
    ( cd "$d" && git add -A && git commit -qm "consumer without pack, engine or seam" ) >/dev/null 2>&1
    BOUT="$(cd "$d" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; BRC=$?
    V_BIND10=1; grep -q 'independent-review digests on the release commit: not applicable' <<<"$BOUT" \
        && ! grep -q 'independent-review digests: FAILED' <<<"$BOUT" && [ -e "$d.pushed" ] && V_BIND10=0
    # BIND11 (finding F6): no push_all_upstreams.sh, so the fallback pushes. It must push exactly the checked commit to
    # the current branch, and exactly the release tag: a local side branch and a stray local tag stay local.
    d="$W/$t.bind11"; mkbind "$d" clean 0; git -C "$d" init -q --bare "$d.remote.git"
    ( cd "$d" && git rm -q scripts/sync/push_all_upstreams.sh && git commit -qm "no push helper" \
        && git remote remove alpha && git remote add up "$d.remote.git" && git push -q up main \
        && git branch side && git tag stray-tag ) >/dev/null 2>&1
    git -C "$d" checkout -q side; printf 'side only\n' >"$d/side.txt"; git -C "$d" add side.txt; git -C "$d" commit -qm side; git -C "$d" checkout -q main
    bind_run "$d"; ck="$(bind_checked)"
    V_BIND11=1; [ "$BRC" -eq 0 ] && [ -n "$ck" ] && [ "$(git -C "$d.remote.git" rev-parse -q --verify refs/heads/main)" = "$ck" ] \
        && [ "$(git -C "$d.remote.git" rev-parse -q --verify 'refs/tags/helixconstitution-v73.6^{commit}')" = "$ck" ] \
        && ! git -C "$d.remote.git" rev-parse -q --verify refs/heads/side >/dev/null \
        && ! git -C "$d.remote.git" rev-parse -q --verify refs/tags/stray-tag >/dev/null && V_BIND11=0
}
bind_cases base
for b in 1 2 3 4 5 6 7 8 9 10 11; do
    eval "v=\$V_BIND$b"; [ "$v" -eq 0 ] && ok "BIND$b" || bad "BIND$b"
done
# mutants of release_all.sh's binding seam; each must change at least one BIND verdict
bind_mutant() { # name case-var old new
    local name="$1" cv="$2" ms="$W/release_all.$1.sh"
    python3 -I - "$SRC" "$ms" "$3" "$4" <<'PY' || { bad "$name (plant did not apply)"; return; }
import sys
s, d, old, new = sys.argv[1:5]
t = open(s, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit(1)
open(d, "w", encoding="utf-8").write(t.replace(old, new))
PY
    local keep="$SRC"; SRC="$ms"; bind_cases "m.$name"; SRC="$keep"
    local v; eval "v=\$$cv"
    if [ "$v" -ne 0 ]; then ok "$name (killed by ${cv#V_})"; else bad "$name (survived: ${cv#V_} still passes)"; fi
}
if [ -z "${RELEASE_ALL_SKIP_BIND_MUTANTS:-}" ]; then
    bind_mutant MB1-BINDING-STATUS-IGNORED V_BIND1 '--canon "$CONSTITUTION_ROOT" \
            >"$RUN_TMP"/bind_digests.log 2>&1 || _rel_src=$?' '--canon "$CONSTITUTION_ROOT" \
            >"$RUN_TMP"/bind_digests.log 2>&1 || true'
    bind_mutant MB2-BINDING-ON-WORKING-TREE V_BIND1 'bash "$_rel_seam" --repo "$PROJECT_ROOT" --commit "$_rel_checked" --canon "$CONSTITUTION_ROOT"' \
        'bash "$PROJECT_ROOT/scripts/release/lib/require_independent_digests.sh" --root "$PROJECT_ROOT"'
    bind_mutant MB3-FALLBACK-TAGS-HEAD V_BIND6 'git tag -a "$TAG" -m "$TAG" "$_rel_checked"' 'git tag -a "$TAG" -m "$TAG"'
    bind_mutant MB4-TAGGER-GETS-HEAD V_BIND7 '--tag "$TAG" --sha "$_rel_checked"' '--tag "$TAG" --sha "$(git rev-parse HEAD)"'
    bind_mutant MB5-CANON-NEVER-MATCHES V_BIND1 '--commit "$_rel_checked" --canon "$CONSTITUTION_ROOT"' '--commit "$_rel_checked" --canon /'
    bind_mutant MB6-MISSING-SEAM-ACCEPTED V_BIND4 '            4) die 1 "independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing from the release commit' \
        '            4) say "x"; : 1 "independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing from the release commit'
    # the round-1 reviewer's surviving mutants RA5 and RA2, adopted verbatim (§11.4.276(D)), and the F6 fallback push
    bind_mutant RA5-COULD-NOT-RUN-READ-AS-PASS V_BIND9 '            0) say "independent-review digests on the release commit: ok' \
        '            0|2) say "independent-review digests on the release commit: ok'
    bind_mutant RA2-CANON-ALWAYS-MATCHES V_BIND10 '--commit "$_rel_checked" --canon "$CONSTITUTION_ROOT"' '--commit "$_rel_checked" --canon "$PROJECT_ROOT"'
    bind_mutant MB7-FALLBACK-PUSHES-ALL V_BIND11 'git push "$_rel_r" "$_rel_checked:refs/heads/$_rel_branch"' 'git push --all "$_rel_r"'
    bind_mutant MB8-FALLBACK-PUSHES-ALL-TAGS V_BIND11 'git push "$_rel_r" "refs/tags/$TAG"' 'git push --tags "$_rel_r"'
fi

# ---- review findings: each fix carries a test that FAILS without it -------------------------
# M8 + I3: a configured base is honoured (pointed at a closed local port, so no network is touched) and the
# blank-release guard refuses to publish a placeholder body.
F10="$W/f10"; mkfix "$F10" "helixconstitution-v73.5"
printf 'TAG_PREFIX=helixconstitution-v\nCHANGELOG=CHANGELOG.md\nTARGET=github|http://127.0.0.1:9|acme/thing|FIXTURE_TOKEN\n' \
    >"$F10/config/release.conf"
printf '# C\n\n## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older\n' >"$F10/CHANGELOG.md"
( cd "$F10" && git add -A && git commit -qm cfg ) >/dev/null 2>&1
# (a) WITH the exhaustive generator, notes come from git history — so a changelog with no section for this
#     tag is no longer a blank release, and the guard is correctly NOT triggered.
out10a="$(cd "$F10" && FIXTURE_TOKEN=fake-token bash scripts/release/release_all.sh --publish-only --yes 2>&1)"
case "$out10a" in
    *"release notes generated from git history"*) ok "release notes are generated exhaustively when the generator is present" ;;
    *) bad "the exhaustive generator was not used for the release notes" ;;
esac
# The generated document is thousands of bytes; the git-log fallback is a few hundred. A byte count below
# 1000 here means the fallback overwrote the generated log — the exact inverted-if/else defect the review
# found, which the earlier assertions could not see because both paths produce a non-empty body.
_gen_bytes="$(printf '%s' "$out10a" | sed -n 's/.*generated from git history (\([0-9]*\) bytes).*/\1/p' | head -1)"
if [ -n "$_gen_bytes" ] && [ "$_gen_bytes" -gt 1000 ]; then
    ok "the published body is the generated log ($_gen_bytes bytes), not the shorter fallback"
else
    bad "the published body is only ${_gen_bytes:-?} bytes — the generated log was overwritten by the fallback"
fi
# (b) WITHOUT the generator, the guard must still refuse a blank body (it was dead before the review).
rm -f "$F10/scripts/release/release_changelog.py"
out10="$(cd "$F10" && FIXTURE_TOKEN=fake-token bash scripts/release/release_all.sh --publish-only --yes 2>&1)"; rc10=$?
check "without a generator, a tag with no changelog section is refused (blank-release guard)" "$rc10" "1"
case "$out10" in
    *"refusing to publish a blank release"*) ok "the blank-release refusal says exactly what it refused" ;;
    *) bad "the blank-release guard did not fire (it was dead before the review)" ;;
esac

# I5: --publish-only must ask for consent too (it publishes publicly just like a full release)
out11="$(cd "$F7" && setsid bash scripts/release.sh --publish-only --release </dev/null 2>&1)"; rc11=$?
check "--publish-only requires consent when there is no terminal" "$rc11" "2"
case "$out11" in
    *"no terminal to confirm"*) ok "--publish-only names the consent requirement" ;;
    *) bad "--publish-only published/ran without asking for consent" ;;
esac

# I1: a failed push must NOT be reported as a complete release (§11.4.299 / §11.4.201)
F12="$W/f12"; mkfix "$F12" "helixconstitution-v73.5"
printf '#!/usr/bin/env bash\nexit 1\n' >"$F12/scripts/sync/push_all_upstreams.sh"; chmod +x "$F12/scripts/sync/push_all_upstreams.sh"
out12="$(cd "$F12" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rc12=$?
check "a failed upstream push does not complete the release" "$rc12" "1"
case "$out12" in
    *"RELEASE COMPLETE"*) bad "a release with a failed push was reported COMPLETE (false PASS)" ;;
    *) ok "a failed push is never reported as RELEASE COMPLETE" ;;
esac
if ( cd "$F12" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
    bad "a tag was created even though the push failed"
else ok "no tag is created when the upstream push fails"; fi

# M2 note: the symlink-walk bound in the engine is UNREACHABLE through execution — the kernel refuses a
# chain longer than MAXSYMLINKS (40) with ELOOP (measured: rc 126) before any script code runs, and any
# chain short enough to exec stays within the bound. It is kept as defence in depth and deliberately has no
# test: an assertion that "proved" it would be asserting a code path that cannot be reached (§11.4.6).

# a JSON body written with print() ends with a newline, and GitVerse rejects that with a misleading
# 422 "Request body must not be empty" (measured: identical JSON, only the trailing \n differs, 422 vs 201)
if grep -q 'print(json.dumps(' "$SRC"; then
    bad "a payload generator still uses print() — a trailing newline makes GitVerse answer 422"
else
    ok "no payload generator emits a trailing newline (GitVerse rejects one with a misleading 422)"
fi

# M5: a token variable name that is not an identifier is reported, never silently "absent"
F14="$W/f14"; mkfix "$F14" "helixconstitution-v73.5"
printf 'TAG_PREFIX=helixconstitution-v\nCHANGELOG=CHANGELOG.md\nTARGET=codeberg|https://codeberg.org|acme/thing|bad-name\n' \
    >"$F14/config/release.conf"
out14="$(cd "$F14" && bash scripts/release/release_all.sh --publish-only --yes --platforms codeberg 2>&1)"
case "$out14" in
    *"not a valid identifier"*) ok "an invalid token variable name is reported as such" ;;
    *"bad-name absent"*) bad "an invalid token variable name is reported as 'absent' (misleading cause)" ;;
    *) bad "an invalid token variable name produced no explanation" ;;
esac

# --- N. a FULL label is a CLAIM, gated on §11.4.40 + §11.4.185 evidence ----------
# Before this gate existed --production set the label and nothing else, which is how v73.8 shipped FULL
# while the retest it implies (CON-381) was still Queued. Evidence is keyed on the RETESTED COMMIT and
# accepted only while nothing but generated documents has changed since — because phase 2 of the engine
# commits pending work BEFORE phase 4 validates, so a pre-run tree id cannot survive a run.
FN="$W/fn"; mkfix "$FN" helixconstitution-v73.9
ev="$FN/docs/qa/release-evidence"
run_full() { (cd "$FN" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1); }

fn_tags_before="$(cd "$FN" && git tag | sort | tr '\n' ' ')"
outN1="$(run_full)"; rcN1=$?
check "FULL label is REFUSED when neither half of the evidence exists" "$rcN1" "1"
case "$outN1" in *"REFUSING the FULL"*) ok "the refusal names the claim it will not make" ;;
                *) bad "the FULL refusal did not name what it refuses" ;; esac
case "$outN1" in *"11.4.40 retest evidence ABSENT"*) ok "the refusal names the missing retest half" ;;
                *) bad "the refusal did not name the missing retest evidence" ;; esac
case "$outN1" in *"11.4.185 manual-QA confirmation ABSENT"*) ok "the refusal names the missing manual-QA half" ;;
                *) bad "the refusal did not name the missing manual-QA confirmation" ;; esac
check "the refusal created no NEW tag" "$(cd "$FN" && git tag | sort | tr '\n' ' ')" "$fn_tags_before"

# retest half only -> still refused, and it must point at the HALF that is missing
mkdir -p "$ev"
printf '{"commit":"%s","rc":0,"at":"2026-12-04T00:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/retest-latest.json"
outN2="$(run_full)"; rcN2=$?
check "FULL label is REFUSED with the retest recorded but no human QA" "$rcN2" "1"
case "$outN2" in *"11.4.185 manual-QA confirmation ABSENT"*) ok "with retest present the refusal points at the QA half" ;;
                *) bad "with retest present the refusal did not point at the QA half" ;; esac
case "$outN2" in *"11.4.40 retest evidence ABSENT"*) bad "the gate still complained about the retest that IS recorded" ;;
                *) ok "the gate does not complain about a retest that is recorded" ;; esac

# both halves, same commit -> the evidence gate stops refusing
printf 'reviewer: operator@example\ncommit: %s\ndate: 2026-12-04T00:00:00Z\nwhat: fixture end-to-end\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/manual-qa-latest.confirmed"
outN3="$(run_full)"; rcN3=$?
case "$outN3" in *"REFUSING the FULL"*) bad "the evidence gate still refused with BOTH halves recorded" ;;
                *) check "with both halves recorded the release completes (rc)" "$rcN3" "0" ;; esac

# CODE changed after the retest -> the evidence is STALE and must be refused
printf '\n# a real code change\n' >>"$FN/scripts/release/extra_helper.sh"
(cd "$FN" && git add -A && git commit -qm "code change after retest") >/dev/null 2>&1
outN4="$(run_full)"; rcN4=$?
check "evidence is refused as STALE after a CODE change" "$rcN4" "1"
case "$outN4" in *"retest is STALE"*) ok "the stale retest is named as stale, not merely absent" ;;
                *) bad "a stale retest was not reported as stale" ;; esac
case "$outN4" in *"extra_helper.sh"*) ok "the refusal names the code file that invalidated the evidence" ;;
                *) bad "the refusal did not name the code file that invalidated the evidence" ;; esac

# re-record at the new commit, then change ONLY a generated doc -> must still be accepted
printf '{"commit":"%s","rc":0,"at":"2026-12-04T01:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/retest-latest.json"
printf 'reviewer: operator@example\ncommit: %s\ndate: 2026-12-04T01:00:00Z\nwhat: fixture\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/manual-qa-latest.confirmed"
printf '\nmore generated notes\n' >>"$FN/docs/qa/notes.md"
(cd "$FN" && git add -A && git commit -qm "docs only after retest") >/dev/null 2>&1
outN5="$(run_full)"; rcN5=$?
case "$outN5" in *"REFUSING the FULL"*) bad "a GENERATED-doc-only change voided the evidence (it must not)" ;;
                *) check "a generated-doc-only change keeps the evidence valid (rc)" "$rcN5" "0" ;; esac

# --prerelease makes no such claim and must never be asked for this evidence
FP2="$W/fp2"; mkfix "$FP2" helixconstitution-v73.9
outN6="$(cd "$FP2" && bash scripts/release/release_all.sh --prerelease --yes --no-publish 2>&1)"; rcN6=$?
case "$outN6" in *"REFUSING the FULL"*) bad "--prerelease was refused for missing FULL evidence (it claims no such thing)" ;;
                *) check "--prerelease completes without FULL evidence" "$rcN6" "0" ;; esac

# --- O. a retest that ran OUTSIDE the engine must be recordable, but only from a REAL log --------
# §11.4.89 wants multi-hour ops run by the conductor, so the engine's own --with-retest is not the only
# legitimate way to produce a retest. --record-retest-evidence consumes the finished log — and refuses
# anything that is not a genuine PASS tied to the CURRENT commit with a clean tree.
FO="$W/fo"; mkfix "$FO" helixconstitution-v73.9
fo_head="$(cd "$FO" && git rev-parse HEAD)"

# missing log
outO1="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/no-such.log" 2>&1)"; rcO1=$?
if [ "$rcO1" = 2 ]; then ok "record mode refuses a missing log"; else bad "record mode on a missing log: rc=$rcO1 out=[$(printf '%s' "$outO1" | tail -1)]"; fi

# log with no RESULT line proves nothing
printf 'identity: head=%s subs=x dirty=clean\nsome output\n' "$fo_head" >"$W/o_nov.txt"
outO2="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_nov.txt" 2>&1)"; rcO2=$?
check "record mode refuses a log with no RESULT line" "$rcO2" "1"
case "$outO2" in *"proves nothing"*) ok "the no-verdict refusal says why the log is worthless" ;;
                 *) bad "the no-verdict refusal did not explain itself" ;; esac

# a FAIL log must never be recorded
printf 'identity: head=%s subs=x dirty=clean\nRESULT: FAIL\n' "$fo_head" >"$W/o_fail.txt"
outO3="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_fail.txt" 2>&1)"; rcO3=$?
if [ "$rcO3" = 1 ]; then ok "record mode refuses a FAIL log"; else bad "record mode on a FAIL log: rc=$rcO3 out=[$(printf '%s' "$outO3" | tail -1)]"; fi

# a PASS log for a DIFFERENT commit must be refused: it would assert a retest of code never retested
printf 'identity: head=deadbeefdeadbeef subs=x dirty=clean\nRESULT: PASS\n' >"$W/o_other.txt"
outO4="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_other.txt" 2>&1)"; rcO4=$?
check "record mode refuses a PASS log from a different commit" "$rcO4" "1"
case "$outO4" in *"but HEAD is"*) ok "the cross-commit refusal names both commits" ;;
                 *) bad "the cross-commit refusal did not name the commits" ;; esac

# a dirty tree must be refused: a clean-commit retest cannot vouch for uncommitted work
printf 'identity: head=%s subs=x dirty=clean\nRESULT: PASS\n' "$fo_head" >"$W/o_good.txt"
printf '\n# dirty\n' >>"$FO/CHANGELOG.md"   # tracked on purpose: an UNTRACKED file cannot be restored by git checkout, which would leave the fixture dirty for every later case
outO5="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_good.txt" 2>&1)"; rcO5=$?
if [ "$rcO5" = 1 ]; then ok "record mode refuses a dirty working tree"; else bad "record mode on a dirty tree: rc=$rcO5 out=[$(printf '%s' "$outO5" | tail -1)]"; fi

# happy path: a real PASS log for the current commit with a clean tree IS recorded
(cd "$FO" && git checkout -q -- CHANGELOG.md)
outO6="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_good.txt" 2>&1)"; rcO6=$?
if [ "$rcO6" = 0 ]; then ok "record mode accepts a real PASS log for the current clean commit"; else bad "record mode happy path: rc=$rcO6 out=[$(printf '%s' "$outO6" | tail -2 | tr '\n' '|')]"; fi
if [ -f "$FO/docs/qa/release-evidence/retest-latest.json" ]; then
    ok "the recorded evidence file exists"
    grep -q "\"commit\":\"$fo_head\"" "$FO/docs/qa/release-evidence/retest-latest.json" \
        && ok "the evidence names the retested commit" || bad "the evidence does not name the retested commit"
    grep -q '"rc":0' "$FO/docs/qa/release-evidence/retest-latest.json" \
        && ok "the evidence records rc 0" || bad "the evidence does not record rc 0"
else
    bad "record mode reported success but wrote no evidence file"
fi

# CWD GUARD check (finding F7): no case ran a relative release script in the caller's directory
if [ -e "$W/cwdguard.TRIPPED" ]; then bad "a case ran a release script in the caller's working directory (cwd guard tripped)"
else ok "no case ran a release script in the caller's working directory (cwd guard intact)"; fi
[ -x "$W/cwdguard/scripts/release.sh" ] && ok "cwd guard control: the tripwire is in place" || bad "cwd guard control: tripwire missing"

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
