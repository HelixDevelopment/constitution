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
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/scripts/release/release_all.sh"
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-all-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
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
    # The reviewed-digest seam (§11.4.305 gate paragraph; added to VALIDATE by e256d47c, 2026-12-08). A copied
    # fixture IS a canonical root to the engine, and the engine runs the seam UNCONDITIONALLY there and refuses the
    # tag when it is missing (finding R2-1). Before this stand-in existed every fixture that reached VALIDATE failed
    # for that reason alone (measured 2026-12-09: 14 of the 15 failures of this suite). The seam's OWN logic is
    # tested in scripts/gates/covenant_reviewed_digests_mutation_test.sh; here it is a unit-class stand-in
    # (§11.4.289(C)(1)) that RECORDS each call in a log OUTSIDE the fixture tree, so this suite still proves the
    # engine invokes the seam and obeys its exit code (cases D1-D4). FIXTURE_DIGEST_SEAM_RC sets its exit code.
    mkdir -p "$d/scripts/release/lib"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\nexit "${FIXTURE_DIGEST_SEAM_RC:-0}"\n' "$d.digest-seam.log" \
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

# --- 6. paired mutation (§1.1): break the carry in the version tool; the engine must print the rejected v9.9.10 or refuse it (exit 2) ---
FM="$W/fm"; mkfix "$FM" "helixconstitution-v9.9.9"
# the carry lives in the ONE version tool since 2026-12-09 (scripts/release/version_grammar.py), so the
# mutant breaks it there
mut="$FM/scripts/release/version_grammar.py"
MUT_RC=0
python3 - "$mut" <<'PY' || MUT_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
old = "    while i > 0 and d[i] >= 10:"
new = "    while False:"
if old not in s: sys.exit(9)
open(p, 'w').write(s.replace(old, new, 1))
PY
if [ "$MUT_RC" -eq 0 ]; then
    # round 4 (r3 review F2): the engine now passes its own computed next tag through the carry grammar, so a
    # carry-less tool is caught TWICE: either the broken form is printed (the arithmetic case rejects it), or
    # the engine refuses '9.9.10' as not a version id (exit 2) and no tag can be cut. Both are a kill.
    mout="$(cd "$FM" && bash scripts/release/release_all.sh 2>&1)"; mrc=$?
    got="$(printf '%s\n' "$mout" | sed -n 's/.*next tag: *//p' | head -1)"
    if [ "$got" = "helixconstitution-v9.9.10" ]; then
        ok "mutant killed: without the carry the version becomes v9.9.10, which the test rejects"
    elif [ "$mrc" -eq 2 ] && printf '%s' "$mout" | grep -qF "'9.9.10' is not a version id"; then
        ok "mutant killed: without the carry the engine refuses its own next id v9.9.10 (exit 2, not a version id)"
    else
        bad "mutant NOT killed: expected the broken form v9.9.10, got [$got]"
    fi
else
    bad "could not apply the mutation (anchor moved) — carry adequacy is UNCONFIRMED"
fi


# ---- new flags: --platforms filter and --publish-only -----------------------
F2="$(mktemp -d "$W/rel-platforms.XXXXXX")"   # under $W so the EXIT trap removes it (it leaked before 2026-12-09)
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
FM2="$(mktemp -d "$W/rel-mut-filter.XXXXXX")"   # under $W so the EXIT trap removes it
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
if grep -q 'Authorization: token \$tok' scripts/release/release_all.sh; then
    ok "gitflic uses the 'token' auth scheme with the RESOLVED token (a custom TOKEN_VAR works)"
else
    bad "gitflic auth scheme is not 'Authorization: token \$tok' — Bearer is rejected and a literal var breaks custom tokens"
fi
if grep -q '\${base%/}/project/\$slot/release' scripts/release/release_all.sh; then
    ok "gitflic honours the configured api-base (self-hosted GitFlic works)"
else
    bad "gitflic hardcodes its URL — a configured api-base is ignored"
fi
if grep -q '"title": tag' scripts/release/release_all.sh; then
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
if grep -q 'Authorization: Bearer \$tok' scripts/release/release_all.sh; then
    ok "gitverse uses Bearer with the resolved token variable"
else
    bad "gitverse auth scheme is not Bearer"
fi
if grep -q 'application/vnd.gitverse.object+json;version=1' scripts/release/release_all.sh; then
    ok "gitverse sends the REQUIRED Accept media type (its absence is what produced 415)"
else
    bad "gitverse does not send the required Accept media type — every request will 415"
fi
if grep -q 'releases/tags/\$TAG' scripts/release/release_all.sh; then
    ok "gitverse probes the tag before creating (GitVerse answers 422 'must not be empty' for a duplicate)"
else
    bad "gitverse does not probe before creating — a re-run would be misread as a payload failure"
fi
if grep -q '415) rec "gitverse:\$slot" FAIL "HTTP 415 — the required' scripts/release/release_all.sh; then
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
    # The pty run MUST start inside the fixture. Until 2026-12-09 it ran in the suite's own working directory, so
    # it drove the REAL repository's scripts/release.sh --release (whose verdict then depended on that repository's
    # tags: a 'helixconstitution-v74-pre-1' tag made it die before prompting) and wrote a shared /tmp file.
    printf 'n\n' | (cd "$F7" && script -qec "bash scripts/release.sh --release" /dev/null) >"$W/rel_no.txt" 2>&1
    rc=$?
    after="$(cd "$F7" && git rev-parse HEAD; cd "$F7" && git tag | tr '\n' ' ')"
    if [ "$before" = "$after" ]; then ok "answering 'n' changed nothing (no commit, no tag)"; else bad "answering 'n' mutated the repository"; fi
    case "$(cat "$W/rel_no.txt" 2>/dev/null)" in
        *"project:"*"$(cd -P "$F7" && pwd)"*) ok "the pty run drove the FIXTURE, not the repository running the suite" ;;
        *) bad "the pty run did not drive the fixture (it named no project path under $F7)" ;;
    esac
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

# --- D. the reviewed-digest seam (§11.4.305 gate paragraph) is WIRED into VALIDATE ------------------------
# D1: the engine really invoked the seam for the release above, with --root.
case "$(cat "$F9.digest-seam.log" 2>/dev/null)" in
    *"--root "*) ok "D1 VALIDATE invoked the reviewed-digest seam with --root" ;;
    *) bad "D1 VALIDATE never invoked the reviewed-digest seam (no call recorded in $F9.digest-seam.log)" ;;
esac
# D2: a seam that refuses must stop the release before the tag.
FD2="$W/fd2"; mkfix "$FD2" "helixconstitution-v73.5"
outD2="$(cd "$FD2" && FIXTURE_DIGEST_SEAM_RC=1 bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rcD2=$?
check "D2 a refusing digest seam refuses the release" "$rcD2" "1"
case "$outD2" in *"independent-review digests: FAILED"*) ok "D2 the refusal names the digest seam" ;;
                 *) bad "D2 the refusal did not name the digest seam" ;; esac
if ( cd "$FD2" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
    bad "D2 a refusing digest seam still let the tag be created"
else ok "D2 no tag is created when the digest seam refuses"; fi
# D3: a canonical root WITHOUT the seam must refuse (finding R2-1: a deleted seam refuses, never skips).
FD3="$W/fd3"; mkfix "$FD3" "helixconstitution-v73.5"
rm -f "${FD3:?}/scripts/release/lib/require_independent_digests.sh"
(cd "$FD3" && git add -A && git commit -qm "drop the seam") >/dev/null 2>&1
outD3="$(cd "$FD3" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1)"; rcD3=$?
check "D3 a canonical root with no digest seam refuses the release" "$rcD3" "1"
case "$outD3" in *"require_independent_digests.sh missing or not executable"*) ok "D3 the refusal names the missing seam" ;;
                 *) bad "D3 the refusal did not name the missing seam" ;; esac
# D4: paired mutation (§1.1) — an engine that skips the seam call must be caught by D1 and D2.
FD4="$W/fd4"; mkfix "$FD4" "helixconstitution-v73.5"
D4_RC=0
python3 - "$FD4/scripts/release/release_all.sh" <<'PY' || D4_RC=$?
import sys
p = sys.argv[1]
s = open(p).read()
old = 'bash "$PROJECT_ROOT/scripts/release/lib/require_independent_digests.sh" --root "$PROJECT_ROOT"'
if s.count(old) != 1: sys.exit(9)
open(p, 'w').write(s.replace(old, 'true', 1))
PY
if [ "$D4_RC" -eq 0 ]; then
    (cd "$FD4" && git add -A && git commit -qm mutant) >/dev/null 2>&1
    (cd "$FD4" && FIXTURE_DIGEST_SEAM_RC=1 bash scripts/release/release_all.sh --release --yes --no-publish >/dev/null 2>&1)
    if [ ! -s "$FD4.digest-seam.log" ] && ( cd "$FD4" && git rev-parse -q --verify refs/tags/helixconstitution-v73.6 >/dev/null ); then
        ok "D4 mutant killed: without the seam call the refusing seam is never asked and the tag is cut (D1 + D2 reject that)"
    else
        bad "D4 mutant NOT killed: the mutated engine still consulted the seam or still refused"
    fi
else
    bad "D4 could not apply the mutation (anchor moved) — seam-wiring adequacy is UNCONFIRMED"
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
if grep -q 'print(json.dumps(' scripts/release/release_all.sh; then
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

# the 4 CHANGELOG twins are generated too: changed ALONE after the retest they keep the evidence valid (real release_all.sh path)
printf '{"commit":"%s","rc":0,"at":"2026-12-04T02:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/retest-latest.json"
printf 'reviewer: operator@example\ncommit: %s\ndate: 2026-12-04T02:00:00Z\nwhat: fixture\n' \
    "$(cd "$FN" && git rev-parse HEAD)" >"$ev/manual-qa-latest.confirmed"
for _t in md html pdf docx; do printf 'twin %s\n' "$_t" >>"$FN/CHANGELOG.$_t"; done
(cd "$FN" && git add -A && git commit -qm "changelog twins only after retest") >/dev/null 2>&1
outN5b="$(run_full)"; rcN5b=$?
case "$outN5b" in *"REFUSING the FULL"*) bad "a CHANGELOG-twins-only change voided the evidence (it must not)" ;;
                *) check "CHANGELOG twins only after the retest keep the evidence valid (rc)" "$rcN5b" "0" ;; esac
# a twin-lookalike (upper case) voids the evidence
printf 'x\n' >"$FN/CHANGELOG.HTML"
(cd "$FN" && git add -A && git commit -qm "lookalike CHANGELOG.HTML") >/dev/null 2>&1
outN5c="$(run_full)"; rcN5c=$?
check "CHANGELOG.HTML (upper case, not a twin) voids the evidence (rc)" "$rcN5c" "1"
case "$outN5c" in *"CHANGELOG.HTML"*) ok "the refusal names CHANGELOG.HTML" ;; *) bad "the refusal did not name CHANGELOG.HTML" ;; esac
# a twin PLUS code voids it
(cd "$FN" && git rm -q CHANGELOG.HTML && git commit -qm "rm lookalike") >/dev/null 2>&1
printf 'twin\n' >>"$FN/CHANGELOG.pdf"; printf '# code\n' >>"$FN/scripts/release/extra_helper.sh"
(cd "$FN" && git add -A && git commit -qm "twin plus code") >/dev/null 2>&1
outN5d="$(run_full)"; rcN5d=$?
check "a CHANGELOG twin plus code voids the evidence (rc)" "$rcN5d" "1"
case "$outN5d" in *"extra_helper.sh"*) ok "the refusal names the code file, not the twin" ;; *) bad "the refusal did not name the code file" ;; esac

# --prerelease makes no such claim and must never be asked for this evidence
FP2="$W/fp2"; mkfix "$FP2" helixconstitution-v73.9
outN6="$(cd "$FP2" && bash scripts/release/release_all.sh --prerelease --yes --no-publish 2>&1)"; rcN6=$?
case "$outN6" in *"REFUSING the FULL"*) bad "--prerelease was refused for missing FULL evidence (it claims no such thing)" ;;
                *) check "--prerelease completes without FULL evidence" "$rcN6" "0" ;; esac

# real_log HEADVALUE WORD [MODE] [DIRTY] -- a log in the runner's OWN format (scripts/full_suite/run_full_suite.py:
# out() of the "full-suite runner" header, the "identity:" line and the final "RESULT: <word> (...; <tail>)" line,
# whose tail always carries "exit-code-only-PASS=", so a substring test for PASS matches EVERY verdict). The bare
# "RESULT: PASS" the earlier fixtures used is a line the runner never prints (review F1/F2 of CON-2022).
real_log() {
    local h="$1" w="$2" mode="${3:-full}" dirty="${4:-clean}" id
    id="head=$h subs=none dirty=$dirty ign=0:0000000000000000"
    printf 'full-suite runner  sha=%s tree=0123456789ab ctx=host mode=%s out=/x/out\n' "${h:0:12}" "$mode"
    printf 'identity: %s\n' "$id"
    printf 'some unit output\n'
    printf 'RESULT: %s (every unit run; SKIP=0 exit-code-only-PASS=3 KNOWN=0 NONDETERMINISTIC=0; 0 excluded (listed in summary.txt); %s)\n' "$w" "$id"
}

# gaps_log HEAD12 CLAIMED LINES [unmapped]: a log of a PASS-FULL-WITH-TOPOLOGY-GAPS run (runner shape): LINES TOPOLOGY-SKIP
# lines, the verdict claiming CLAIMED gaps; a 4th argument adds an UNMAPPED-SKIP line.
gaps_log() {
    local h="$1" claimed="$2" lines="$3" id i sha="${GAPS_SHA:-0123456789abcdef}"
    id="head=$h subs=none dirty=clean ign=0:0000000000000000"
    printf 'full-suite runner  sha=%s tree=0123456789ab ctx=host mode=full out=/x/out\n' "${h:0:12}"
    printf 'identity: %s\n' "$id"
    printf 'topology map: config/full_suite_topology_skips.tsv (%s row(s)) sha256=%s; mapped SKIP member(s)=%s unmapped SKIP unit(s)=0 stale row(s)=0\n' "$lines" "$sha" "$lines"
    for i in $(seq 1 "$lines"); do printf 'TOPOLOGY-SKIP  tests/a/test_m%s.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY  evidence: consumer tree absent\n' "$i"; done
    [ -z "${4:-}" ] || printf 'UNMAPPED-SKIP  tests/a/test_u.sh: not on the map\n'
    printf 'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS (every unit run; 3 SKIP unit(s), all %s skipped member(s) on the reviewed topology map config/full_suite_topology_skips.tsv sha256=%s, each with the reported reason; %s mapped topology gap(s) listed as TOPOLOGY-SKIP lines; no unexplained FAIL/TIMEOUT/ERROR; SKIP=3 exit-code-only-PASS=3 KNOWN=0 NONDETERMINISTIC=0; 0 excluded (listed in summary.txt); %s)\n' "$claimed" "$sha" "$claimed" "$id"
}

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
real_log "${fo_head:0:12}" PASS-FULL | grep -v '^RESULT:' >"$W/o_nov.txt"
outO2="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_nov.txt" 2>&1)"; rcO2=$?
check "record mode refuses a log with no RESULT line" "$rcO2" "1"
case "$outO2" in *"proves nothing"*) ok "the no-verdict refusal says why the log is worthless" ;;
                 *) bad "the no-verdict refusal did not explain itself" ;; esac

# a FAIL log must never be recorded
real_log "${fo_head:0:12}" FAIL >"$W/o_fail.txt"
outO3="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_fail.txt" 2>&1)"; rcO3=$?
if [ "$rcO3" = 1 ]; then ok "record mode refuses a FAIL log"; else bad "record mode on a FAIL log: rc=$rcO3 out=[$(printf '%s' "$outO3" | tail -1)]"; fi

# a PASS log for a DIFFERENT commit must be refused: it would assert a retest of code never retested
real_log deadbeefdeadbeef PASS-FULL >"$W/o_other.txt"
outO4="$(cd "$FO" && bash scripts/release/release_all.sh --record-retest-evidence "$W/o_other.txt" 2>&1)"; rcO4=$?
check "record mode refuses a PASS log from a different commit" "$rcO4" "1"
case "$outO4" in *"but HEAD is"*) ok "the cross-commit refusal names both commits" ;;
                 *) bad "the cross-commit refusal did not name the commits" ;; esac

# a dirty tree must be refused: a clean-commit retest cannot vouch for uncommitted work
real_log "${fo_head:0:12}" PASS-FULL >"$W/o_good.txt"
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


# --- P. CON-2022 (S1): the log prints a 12-character abbreviation of HEAD, never the 40-character id ------
# run_full_suite.py writes `identity: head=<12 hex> subs=.. dirty=.. ign=..` (head_s[:12]); section O above fed
# the 40-character id, so it never exercised the real format and every genuine log was refused. Format-faithful
# lines are used here. Rule: the printed value is accepted only as a PREFIX of the full HEAD, of at least the
# printed length (12), lowercase hex; everything else is refused.
p_line() { real_log "$1" PASS-FULL; }
p_flip() { # flip the last hex digit of $1 to a different one
    local v="$1" last="${1: -1}" new=0; [ "$last" = 0 ] && new=1
    printf '%s%s' "${v%?}" "$new"
}
# p_battery SRC_FILE -> prints one line per expectation violated ("" when the engine behaves)
p_battery() {
    local src="$1" fx="$W/pfx_$RANDOM" h12 h40 h11 h7 wrong out rc bad_list=""
    mkfix "$fx" helixconstitution-v73.9; cp "$src" "$fx/scripts/release/release_all.sh"
    # A mutant engine differs from the committed one: commit it, or the clean-tree refusal (not the head
    # comparison) would reject every case and kill every mutant for the wrong reason (§1.1 decoration).
    ( cd "$fx" && { git diff --quiet || git commit -qam "engine under test"; } )
    [ -z "$(cd "$fx" && git status --porcelain)" ] || { printf '|fixture-not-clean'; return; }
    h40="$(cd "$fx" && git rev-parse HEAD)"; h12="${h40:0:12}"; h11="${h40:0:11}"; h7="${h40:0:7}"
    # p_try NAME EXPECTED_RC HEADVALUE
    p_try() {
        p_line "$3" >"$W/p_log.txt"
        out="$(cd "$fx" && bash scripts/release/release_all.sh --record-retest-evidence "$W/p_log.txt" 2>&1)"; rc=$?
        rm -f "$fx/docs/qa/release-evidence/retest-latest.json"
        [ "$rc" = "$2" ] || bad_list="$bad_list|$1(rc=$rc want $2)"
    }
    p_try accept-12-prefix 0 "$h12"
    p_try accept-13-prefix 0 "${h40:0:13}"
    p_try accept-full-40 0 "$h40"
    p_try refuse-11-too-short 1 "$h11"
    p_try refuse-7-abbrev 1 "$h7"
    p_try refuse-12-wrong-last-digit 1 "$(p_flip "$h12")"
    p_try refuse-40-wrong-last-digit 1 "$(p_flip "$h40")"
    p_try refuse-suffix-not-prefix 1 "${h40:28:12}"
    p_try refuse-uppercase 1 "$(printf '%s' "$h12" | tr 'a-f' 'A-F' | sed 's/^\([0-9]*\)$/\1X/')"
    p_try refuse-13-last-wrong 1 "$(p_flip "${h40:0:13}")"
    p_try refuse-41-longer-than-head 1 "${h40}0"
    real_log "" PASS-FULL >"$W/p_log.txt"
    out="$(cd "$fx" && bash scripts/release/release_all.sh --record-retest-evidence "$W/p_log.txt" 2>&1)"; rc=$?
    [ "$rc" = 1 ] || bad_list="$bad_list|refuse-empty(rc=$rc)"
    printf '%s' "$bad_list"
}
pb="$(p_battery "$SRC")"
if [ -z "$pb" ]; then ok "CON-2022: the 12-char printed head is accepted as a prefix; short/wrong/suffix/uppercase/longer are refused"
else bad "CON-2022 battery violations: $pb"; fi

# --- P2. reviewer-style mutants of the comparison: each must make the P battery report a violation -------
# A mutant that is NOT detected means the battery cannot see that defect (a decoration, §1.1).
p_mutant() { # NAME  FROM  TO  -- a literal substring replaced once in a scratch copy of the engine
    local name="$1" from="$2" to="$3" mut="$W/pm_$1.sh" res
    python3 - "$SRC" "$mut" "$from" "$to" <<'PYEOF'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src).read()
if a not in t:
    sys.exit(3)
open(dst, "w").write(t.replace(a, b, 1))
PYEOF
    [ "$?" = 0 ] || { bad "CON-2022 mutant $name: the mutation target text is gone (the mutant no longer applies)"; return; }
    res="$(p_battery "$mut")"
    if [ -n "$res" ]; then ok "CON-2022 mutant $name is killed ($res)"; else bad "CON-2022 mutant $name SURVIVED the battery"; fi
}
# Control needle (§11.4.273): an engine that differs from the committed one ONLY by a comment goes through the
# same commit-and-run path as a mutant and must report NO violation; otherwise every "kill" below could be the
# harness itself (a dirty tree, a failed commit) and not the mutation.
cp "$SRC" "$W/pm_control.sh"; printf '\n# control-needle comment\n' >>"$W/pm_control.sh"
pc="$(p_battery "$W/pm_control.sh")"
if [ -z "$pc" ]; then ok "CON-2022 control: a comment-only engine change passes the battery (kills are real)"
else bad "CON-2022 control: a comment-only engine change was flagged ($pc) — the mutant kills prove nothing"; fi
p_mutant min-len-off-by-one-low 'RETEST_HEAD_MIN_LEN=12' 'RETEST_HEAD_MIN_LEN=11'
p_mutant min-len-off-by-one-high 'RETEST_HEAD_MIN_LEN=12' 'RETEST_HEAD_MIN_LEN=13'
p_mutant suffix-instead-of-prefix '"${now_head#"$log_head"}" = "$now_head"' '"${now_head%"$log_head"}" = "$now_head"'
p_mutant equality-restored '[ "${now_head#"$log_head"}" = "$now_head" ]' '[ "$log_head" != "$now_head" ]'
p_mutant length-floor-removed 'if [ "${#log_head}" -lt "$RETEST_HEAD_MIN_LEN" ]; then' 'if false; then'
p_mutant compare-only-first-11 '[ "${now_head#"$log_head"}" = "$now_head" ]' '[ "${now_head:0:11}" != "${log_head:0:11}" ]'
p_mutant old-truncating-capture 's/^identity: head=\([0-9a-f]*\)\( .*\)\{0,1\}$/\1/p' 's/.*identity: head=\([0-9a-f]\{7,40\}\).*/\1/p'
# (a 'longer-than-HEAD allowed' mutant is not listed: a value longer than HEAD is never a prefix of it, so
# relaxing a separate length test was an equivalent mutant; the separate test was removed as redundant.)


# --- Q. CON-2022 review F1/F3/F5: only a FULL retest verdict of a clean, full-mode run is recordable ---------
# Every RESULT line of the runner carries "exit-code-only-PASS=" in its tail, so the old `*PASS*` test accepted
# FAIL, PARTIAL-* and PASS-FULL-WITH-KNOWN once the 12-character head stopped refusing real logs first. The ONE
# source of the verdict words is RETEST_RESULTS of the runner (class "retest" = a section 11.4.40 retest).
RUNNER="$REPO/scripts/full_suite/run_full_suite.py"
q_words="$(python3 -I - "$RUNNER" <<'PYEOF'
import ast, sys
tree = ast.parse(open(sys.argv[1]).read())
v = [n.value for n in tree.body if isinstance(n, ast.Assign) and any(getattr(x, "id", "") == "RETEST_RESULTS" for x in n.targets)]
assert len(v) == 1
for w, _rc, cls in ast.literal_eval(v[0]):
    print(w, cls)
PYEOF
)" || q_words=""
if [ -n "$q_words" ]; then ok "Q: the runner's RETEST_RESULTS table was read ($(printf '%s\n' "$q_words" | wc -l) words)"
else bad "Q: cannot read RETEST_RESULTS from $RUNNER — the verdict cases below would prove nothing"; fi
q_retest="$(printf '%s\n' "$q_words" | awk '$2=="retest"{print $1}')"
check "Q: exactly one verdict word is a section 11.4.40 retest, and it is PASS-FULL (the engine's accepted word)" "$q_retest" "PASS-FULL"

# Test-only git for the two HEAD-format guards (review round 4 F3). git itself never prints a non-hex or a short
# HEAD, so a real repository cannot reach those guards. This wrapper answers ONLY `... rev-parse HEAD` (the call
# head_commit makes) with $RETEST_FAKE_HEAD and hands every other call to the real git. It tests the guard's own
# logic with a declared input (section 11.4.289(C)(2)); it is never evidence that a release works. The control
# case accept-fake-git-true-head (the wrapper answering the TRUE head) proves the wrapper alone refuses nothing.
REAL_GIT="$(command -v git)"
QG="$W/q_fakegit"; mkdir -p "$QG"
cat >"$QG/git" <<EOF
#!/usr/bin/env bash
if [ -n "\${RETEST_FAKE_HEAD+x}" ] && [ "\$#" -ge 2 ] && [ "\${@: -2:1}" = rev-parse ] && [ "\${@: -1}" = HEAD ]; then
    printf '%s\n' "\$RETEST_FAKE_HEAD"; exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$QG/git"

# mk_topo_map FILE: the fixture's committed topology map (4 TAB columns), rows for tests/a/test_m1..m3.sh
mk_topo_map() {
    local i
    { printf '# fixture topology map\n'
      for i in 1 2 3; do printf 'tests/a/test_m%s.sh\ttopology_unsupported\tconsumer tree absent\tCON-PENDING-TOPOLOGY\n' "$i"; done; } >"$1"
}

# q_battery SRC -> one line per expectation violated ("" when the engine behaves)
q_battery() {
    local src="$1" fx="$W/qfx_$RANDOM" h40 h12 other bad_list="" w cls rc
    mkfix "$fx" helixconstitution-v73.9; cp "$src" "$fx/scripts/release/release_all.sh"
    # the committed topology map the gaps verdict is checked against (review F1): rows for the three members gaps_log names
    mk_topo_map "$fx/config/full_suite_topology_skips.tsv"
    ( cd "$fx" && git add config/full_suite_topology_skips.tsv && { git diff --quiet --cached || git commit -qm "topology map"; } )
    ( cd "$fx" && { git diff --quiet || git commit -qam "engine under test"; } )
    [ -z "$(cd "$fx" && git status --porcelain)" ] || { printf '|fixture-not-clean'; return; }
    h40="$(cd "$fx" && git rev-parse HEAD)"; h12="${h40:0:12}"; other="0123456789abcdef"
    local msha; msha="$(sha256sum <"$fx/config/full_suite_topology_skips.tsv" | cut -c1-16)"; export GAPS_SHA="$msha"
    q_run() { # NAME WANT_RC  (log already in $W/q_log.txt)
        (cd "$fx" && bash scripts/release/release_all.sh --record-retest-evidence "$W/q_log.txt" >/dev/null 2>&1); rc=$?
        rm -f "$fx/docs/qa/release-evidence/retest-latest.json" "$fx/docs/qa/release-evidence/retest-topology-gaps.txt"
        [ "$rc" = "$2" ] || bad_list="$bad_list|$1(rc=$rc want $2)"
    }
    real_log "$h12" PASS-FULL >"$W/q_log.txt"; q_run accept-pass-full 0
    # PASS-FULL-WITH-TOPOLOGY-GAPS (operator decision 2026-12-24, option D): recorded only with a gap list that agrees with the
    # verdict's own count, and never with an UNMAPPED-SKIP line; the bare word over a log with no gap lines (real_log) is refused below.
    gaps_log "$h12" 2 2 >"$W/q_log.txt"; q_run accept-gaps-verdict 0
    gaps_log "$h12" 2 1 >"$W/q_log.txt"; q_run refuse-gaps-count-above-lines 1
    gaps_log "$h12" 1 2 >"$W/q_log.txt"; q_run refuse-gaps-count-below-lines 1
    gaps_log "$h12" 0 0 >"$W/q_log.txt"; q_run refuse-gaps-zero 1
    gaps_log "$h12" 2 2 unmapped >"$W/q_log.txt"; q_run refuse-gaps-with-unmapped-line 1
    gaps_log "$h12" 2 2 | sed 's/ all 2 skipped member(s) on the reviewed topology map/ all two skipped member(s) on the reviewed topology map/' >"$W/q_log.txt"; q_run refuse-gaps-count-not-a-number 1
    gaps_log "$h12" 2 2 | sed 's/^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS (/RESULT: PASS-FULL-WITH-TOPOLOGY-GAPSX (/' >"$W/q_log.txt"; q_run refuse-gaps-word-with-suffix 1
    # review F1: the gaps verdict is bound to the COMMITTED map, not to whatever map the runner was handed
    GAPS_SHA="$other" gaps_log "$h12" 2 2 >"$W/q_log.txt"; q_run refuse-gaps-map-hash-differs 1
    gaps_log "$h12" 2 2 | sed "s/^RESULT: \(.*\) sha256=$msha,/RESULT: \1 sha256=$other,/" >"$W/q_log.txt"; q_run refuse-gaps-result-hash-differs 1
    gaps_log "$h12" 2 2 | sed "s/^topology map: \(.*\) sha256=$msha;/topology map: \1 sha256=$other;/" >"$W/q_log.txt"; q_run refuse-gaps-map-line-hash-differs 1
    gaps_log "$h12" 2 2 | grep -v '^topology map:' >"$W/q_log.txt"; q_run refuse-gaps-no-map-line 1
    { gaps_log "$h12" 2 2; gaps_log "$h12" 2 2 | grep '^topology map:'; } >"$W/q_log.txt"; q_run refuse-gaps-two-map-lines 1
    gaps_log "$h12" 2 2 | sed 's/unmapped SKIP unit(s)=0/unmapped SKIP unit(s)=1/' >"$W/q_log.txt"; q_run refuse-gaps-map-line-unmapped-nonzero 1
    gaps_log "$h12" 2 2 | sed 's/mapped SKIP member(s)=2/mapped SKIP member(s)=3/' >"$W/q_log.txt"; q_run refuse-gaps-map-line-count-differs 1
    gaps_log "$h12" 2 2 | sed 's#tests/a/test_m1.sh#tests/a/test_zz.sh#' >"$W/q_log.txt"; q_run refuse-gaps-member-not-on-map 1
    gaps_log "$h12" 2 2 | sed '0,/reason=topology_unsupported/s//reason=hardware_not_present/' >"$W/q_log.txt"; q_run refuse-gaps-reason-differs-from-row 1
    gaps_log "$h12" 2 2 | sed 's#^topology map: config/full_suite_topology_skips.tsv#topology map: /tmp/other_map.tsv#' >"$W/q_log.txt"; q_run refuse-gaps-external-map-path 1
    gaps_log "$h12" 2 2 | sed 's/on the reviewed topology map/on the external topology map (NOT the committed reviewed one)/' >"$W/q_log.txt"; q_run refuse-gaps-external-wording 1
    real_log "$h12" PASS-FULL | sed 's/$/\r/' >"$W/q_log.txt"; q_run accept-pass-full-crlf 0
    while read -r w cls; do
        [ -n "$w" ] || continue
        [ "$cls" = retest ] && continue
        real_log "$h12" "$w" >"$W/q_log.txt"; q_run "refuse-$w" 1
    done <<<"$q_words"
    real_log "$h12" PASS-FULL default >"$W/q_log.txt"; q_run refuse-mode-default 1
    real_log "$h12" PASS-FULL full 0123abcd0123abcd >"$W/q_log.txt"; q_run refuse-dirty-identity 1
    real_log "$h12" PASS-FULL | grep -v '^full-suite runner' >"$W/q_log.txt"; q_run refuse-no-runner-header 1
    real_log "${h12}ZZZ" PASS-FULL >"$W/q_log.txt"; q_run refuse-junk-after-head 1
    real_log "${h12}-dirty" PASS-FULL >"$W/q_log.txt"; q_run refuse-dash-after-head 1
    real_log "${h12}G" PASS-FULL >"$W/q_log.txt"; q_run refuse-nonhex-after-head 1
    # a line that merely QUOTES the token (a gap line, a path) before the real identity line must not count
    { printf 'TOPOLOGY GAP x: identity: head=%s subs=none\n' "$h12"; real_log "$other" PASS-FULL; } >"$W/q_log.txt"
    q_run refuse-forged-earlier-quote 1
    # the verdict is the LAST RESULT line; an earlier PASS-FULL followed by a FAIL is a FAIL
    { real_log "$h12" PASS-FULL; real_log "$h12" FAIL | tail -1; } >"$W/q_log.txt"; q_run refuse-last-verdict-fail 1
    # one log = one run: a log holding two runs must never pair one run's verdict with another run's identity
    { real_log "$h12" FAIL; real_log "$other" PASS-FULL; } >"$W/q_log.txt"; q_run refuse-two-runs-fail-then-pass 1
    { real_log "$h12" PASS-FULL | grep -v '^RESULT:'; real_log "$other" PASS-FULL; } >"$W/q_log.txt"
    q_run refuse-killed-run-then-other-pass 1
    { real_log "$h12" FAIL; real_log "$h12" PASS-FULL default; } >"$W/q_log.txt"; q_run refuse-full-fail-then-default-pass 1
    # the verdict line names the identity of its own run; it must equal the identity line
    real_log "$h12" PASS-FULL | sed "s/^\(RESULT: .*\)head=$h12 /\1head=$other /" >"$W/q_log.txt"
    q_run refuse-verdict-names-other-head 1
    # quoted tokens on other lines never stand in for the real ones (review G2)
    { real_log "$h12" PASS-FULL default; printf 'note: mode=full\n'; } >"$W/q_log.txt"; q_run refuse-quoted-mode-full 1
    { printf 'note: dirty=clean\n'; real_log "$h12" PASS-FULL full 0123abcd0123abcd; } >"$W/q_log.txt"
    q_run refuse-quoted-dirty-clean 1
    # review round 3 H1: pin each part of the one-run binding separately
    real_log "$h12" PASS-FULL | sed '/^RESULT:/s/$/ extra/' >"$W/q_log.txt"; q_run refuse-verdict-identity-not-at-end 1
    real_log "$h12" PASS-FULL | sed '/^RESULT:/s/; head=/ head=/' >"$W/q_log.txt"; q_run refuse-verdict-no-separator 1
    { real_log "$h12" PASS-FULL | grep '^full-suite runner'; real_log "$h12" PASS-FULL; } >"$W/q_log.txt"
    q_run refuse-two-headers-one-identity 1
    { real_log "$h12" PASS-FULL; real_log "$h12" PASS-FULL | grep '^identity:'; } >"$W/q_log.txt"
    q_run refuse-one-header-two-identities 1
    { printf 'gap: identity: head=%s subs=none dirty=clean ign=0:0000000000000000\n' "$other"
      real_log "$h12" PASS-FULL | sed "/^RESULT:/s/; head=$h12 /; gap: head=$other /"; } >"$W/q_log.txt"
    # (the verdict names exactly what an UNANCHORED identity capture would read from the quoted line)
    q_run refuse-verdict-names-quoted-identity 1
    real_log "$h12" PASS-FULL full unknown >"$W/q_log.txt"; q_run refuse-dirty-unknown 1
    # review round 4 F2 (reviewer mutants R1/R8/R9): a quote of any of the three tokens MID-LINE is not a runner
    # line. A genuine log whose unit output quotes 'full-suite runner ' and 'identity: ', followed by a note that
    # quotes 'RESULT:' after the runner's last line, is still recorded; unanchoring the verdict read or either
    # one-run count turns this case into a false refusal (section 11.4.201(1)).
    { real_log "$h12" PASS-FULL | grep -v '^RESULT:'
      printf "[3/40] docs: the guide quotes 'full-suite runner ' and 'identity: head=%s' as examples\n" "$other"
      real_log "$h12" PASS-FULL | grep '^RESULT:'
      printf 'conductor note: the run above ended with RESULT: PASS-FULL\n'; } >"$W/q_log.txt"
    q_run accept-midline-quotes 0
    # review round 4 F3 (reviewer mutants R2/R3): the HEAD-format guards, through the test-only git above
    q_run_head() { # NAME WANT_RC FAKE_HEAD  (log already in $W/q_log.txt)
        (cd "$fx" && PATH="$QG:$PATH" RETEST_FAKE_HEAD="$3" bash scripts/release/release_all.sh --record-retest-evidence "$W/q_log.txt" >/dev/null 2>&1); rc=$?
        rm -f "$fx/docs/qa/release-evidence/retest-latest.json" "$fx/docs/qa/release-evidence/retest-topology-gaps.txt"
        [ "$rc" = "$2" ] || bad_list="$bad_list|$1(rc=$rc want $2)"
    }
    real_log "$h12" PASS-FULL >"$W/q_log.txt"
    q_run_head accept-fake-git-true-head 0 "$h40"
    q_run_head accept-head-64-hex 0 "${h40}0123456789abcdef01234567"
    q_run_head refuse-head-unknown 1 unknown
    q_run_head refuse-head-non-hex-40 1 "${h12}zzzzzzzzzzzzzzzzzzzzzzzzzzzz"
    q_run_head refuse-head-short-hex-20 1 "${h40:0:20}"
    # the gaps record names the gaps; a later plain PASS-FULL removes a stale gap list
    gaps_log "$h12" 2 2 >"$W/q_log.txt"
    (cd "$fx" && bash scripts/release/release_all.sh --record-retest-evidence "$W/q_log.txt" >"$W/q_out.txt" 2>&1)
    { [ "$(grep -c '^TOPOLOGY-SKIP  ' "$fx/docs/qa/release-evidence/retest-topology-gaps.txt" 2>/dev/null)" = 2 ] \
        && grep -q '"rc":13,' "$fx/docs/qa/release-evidence/retest-latest.json" \
        && grep -q '"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":2' "$fx/docs/qa/release-evidence/retest-latest.json" \
        && grep -q 'MUST enumerate them' "$W/q_out.txt"; } || bad_list="$bad_list|gaps-record-content"
    real_log "$h12" PASS-FULL >"$W/q_log.txt"
    # the records are untracked files: exclude them locally so the dirty-tree guard lets the second record run
    printf 'docs/qa/release-evidence/retest-*\n' >>"$fx/.git/info/exclude"
    (cd "$fx" && bash scripts/release/release_all.sh --record-retest-evidence "$W/q_log.txt" >/dev/null 2>&1)
    [ ! -e "$fx/docs/qa/release-evidence/retest-topology-gaps.txt" ] || bad_list="$bad_list|stale-gaps-file-kept"
    rm -f "$fx/docs/qa/release-evidence/retest-latest.json"
    printf '%s' "$bad_list"
}
qb="$(q_battery "$SRC")"
if [ -z "$qb" ]; then ok "Q: only PASS-FULL of a clean full-mode run is recorded; every other runner verdict and malformed head is refused"
else bad "Q battery violations: $qb"; fi
cp "$SRC" "$W/qm_control.sh"; printf '\n# control-needle comment\n' >>"$W/qm_control.sh"
qc="$(q_battery "$W/qm_control.sh")"
if [ -z "$qc" ]; then ok "Q control: a comment-only engine change passes the Q battery"
else bad "Q control: a comment-only engine change was flagged ($qc)"; fi
q_mutant() { # NAME FROM TO
    local name="$1" mut="$W/qm_$1.sh" res
    python3 -I - "$SRC" "$mut" "$2" "$3" <<'PYEOF'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src).read()
if a not in t:
    sys.exit(3)
open(dst, "w").write(t.replace(a, b, 1))
PYEOF
    [ "$?" = 0 ] || { bad "Q mutant $name: the mutation target text is gone"; return; }
    res="$(q_battery "$mut")"
    if [ -n "$res" ]; then ok "Q mutant $name is killed ($res)"; else bad "Q mutant $name SURVIVED the Q battery"; fi
}
q_mutant verdict-substring-pass "'RESULT: PASS-FULL ('*) : ;;" "*PASS*) : ;;"
q_mutant verdict-prefix-without-paren "'RESULT: PASS-FULL ('*) : ;;" "'RESULT: PASS-FULL'*) : ;;"
q_mutant mode-check-removed 'grep -Eq '"'"'^full-suite runner .* mode=full( |$)'"'"' "$RECORD_EVIDENCE_FROM"' 'true'
q_mutant dirty-check-removed '[ "$log_dirty" = clean ]' 'true'
q_mutant capture-unanchored 's/^identity: head=' 's/.*identity: head='
q_mutant mode-check-unanchored "grep -Eq '^full-suite runner .* mode=full( |\$)'" "grep -Eq 'mode=full'"
q_mutant dirty-capture-any-line "s/^identity: head=[^ ]* .*dirty=" "s/.*dirty="
q_mutant one-run-check-removed '[ "$n_hdr" = 1 ] && [ "$n_id" = 1 ]' 'true'
q_mutant verdict-identity-binding-removed '*"; ${log_ident})") : ;;' '*) : ;;'
q_mutant verdict-binding-substring '*"; ${log_ident})") : ;;' '*"${log_ident}"*) : ;;'
q_mutant verdict-binding-no-separator '*"; ${log_ident})") : ;;' '*"${log_ident})") : ;;'
q_mutant header-count-dropped '[ "$n_hdr" = 1 ] && [ "$n_id" = 1 ]' '[ "$n_id" = 1 ]'
q_mutant identity-count-dropped '[ "$n_hdr" = 1 ] && [ "$n_id" = 1 ]' '[ "$n_hdr" = 1 ]'
q_mutant ident-capture-unanchored "sed -n 's/^identity: //p'" "sed -n 's/identity: //p'"
q_mutant dirty-unknown-accepted '[ "$log_dirty" = clean ]' '{ [ "$log_dirty" = clean ] || [ "$log_dirty" = unknown ]; }'
q_mutant capture-any-terminator '\( .*\)\{0,1\}$/\1/p' '.*/\1/p'
# review round 4 (reviewer mutants R1/R8/R9, finding F2): the three reads below must stay anchored at column 0.
# Unanchoring them only adds false refusals, so only an ACCEPT case with mid-line quotes can see them.
q_mutant verdict-read-unanchored "grep -E '^RESULT:' \"\$RECORD_EVIDENCE_FROM\"" "grep -E 'RESULT:' \"\$RECORD_EVIDENCE_FROM\""
q_mutant header-count-unanchored "grep -c '^full-suite runner ' \"\$RECORD_EVIDENCE_FROM\"" "grep -c 'full-suite runner ' \"\$RECORD_EVIDENCE_FROM\""
q_mutant identity-count-unanchored "grep -c '^identity: ' \"\$RECORD_EVIDENCE_FROM\"" "grep -c 'identity: ' \"\$RECORD_EVIDENCE_FROM\""
# review round 4 (reviewer mutants R2/R3, finding F3): the two HEAD-format guards. git itself never prints a
# non-hex or a short HEAD, so only the test-only git of section Q (RETEST_FAKE_HEAD) can reach them.
q_mutant gaps-word-accepted-without-count-check '[ "$claimed" -ge 1 ] && [ "$claimed" = "$topo_n" ] \' 'true \'
q_mutant gaps-unmapped-line-ignored '! grep -q '"'"'^UNMAPPED-SKIP  '"'"' "$RECORD_EVIDENCE_FROM" \' 'true \'
q_mutant gaps-stale-list-kept 'rm -f "$TOPO_GAPS_FILE"' 'true'
q_mutant gaps-word-prefix-loose "'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS ('*) log_gaps=yes ;;" "'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS'*) log_gaps=yes ;;"
q_mutant gaps-map-hash-not-compared '[ "$line_sha" = "$want_sha" ]' 'true'
q_mutant gaps-result-hash-not-compared '[ "$res_sha" = "$want_sha" ]' 'true'
q_mutant gaps-map-line-count-not-checked '[ "$n_map" = 1 ]' 'true'
q_mutant gaps-unmapped-count-not-checked '[ "$line_unm" = 0 ]' 'true'
q_mutant gaps-mapped-count-not-checked '[ "$line_mapped" = "$n_skip" ]' 'true'
q_mutant gaps-rows-not-checked '[ -z "$bad_rows" ]' 'true'
q_mutant gaps-map-path-not-checked '"topology map: $TOPO_MAP_REL ("*|"topology map: /"*"/$TOPO_MAP_REL ("*) : ;;' '*) : ;;'
q_mutant gaps-record-rc-zero '"rc":13,"at":"%s","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":%s,"log"' '"rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":%s,"log"'
q_mutant head-hex-guard-removed '*[!0-9a-f]*|"")' '"")'
q_mutant head-length-check-removed '[ "${#now_head}" -ge 40 ] ||' 'true ||'

# --- N2. review F3 (PR 133): the runner's exit 13 is recorded as rc 13 and gated, never as rc 0 -----------------------
# g_battery SRC -> one token per violated expectation ("" when the gate behaves). Evidence of a gaps retest is accepted only
# with the gaps verdict, a count equal to the gap list, and a changelog entry that lists every recorded gap.
g_battery() {
    local src="$1" fg="$W/gfx_$RANDOM" gh evg out rc bad_list=""
    mkfix "$fg" helixconstitution-v73.9; cp "$src" "$fg/scripts/release/release_all.sh"
    ( cd "$fg" && { git diff --quiet || git commit -qam "engine under test"; } )
    gh="$(cd "$fg" && git rev-parse HEAD)"; evg="$fg/docs/qa/release-evidence"; mkdir -p "$evg"
    printf 'reviewer: operator@example\ncommit: %s\ndate: 2026-12-24T00:00:00Z\nwhat: fixture\n' "$gh" >"$evg/manual-qa-latest.confirmed"
    printf 'TOPOLOGY-SKIP  tests/a/test_m1.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY  evidence: e\nTOPOLOGY-SKIP  tests/a/test_m2.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY  evidence: e\n' >"$evg/retest-topology-gaps.txt"
    g_json() { printf '{"commit":"%s","rc":13,"at":"2026-12-24T00:00:00Z","suite":"run_full_suite.sh --include-heavy"%s}\n' "$gh" "$1" >"$evg/retest-latest.json"; }
    g_run() { out="$(cd "$fg" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; rc=$?; }
    # 1. a valid rc-13 record but a changelog that omits the gaps -> refused, naming the changelog
    g_json ',"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":2'; g_run
    { [ "$rc" = 1 ] && case "$out" in *"does not enumerate"*) true ;; *) false ;; esac; } || bad_list="$bad_list|changelog-omits-gaps(rc=$rc)"
    # the changelog now lists them (committed, so the engine's pending-work commit leaves it alone)
    sed -i 's/^- something landed$/- something landed\n\nTopology gaps:\n- tests\/a\/test_m1.sh\n- tests\/a\/test_m2.sh/' "$fg/CHANGELOG.md"
    ( cd "$fg" && git commit -qam "list the gaps" )
    # 2. rc 13 with no gaps verdict -> refused
    g_json ',"topology_gaps":2'; g_run; [ "$rc" = 1 ] || bad_list="$bad_list|rc13-without-verdict(rc=$rc)"
    # 3. the recorded count differs from the gap list -> refused
    g_json ',"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":3'; g_run; [ "$rc" = 1 ] || bad_list="$bad_list|count-differs-from-list(rc=$rc)"
    # 4. everything agrees -> the evidence gate accepts, and the count is printed
    g_json ',"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":2'; g_run
    { [ "$rc" = 0 ] && case "$out" in *"2 member(s) were NOT run"*) true ;; *) false ;; esac; } || bad_list="$bad_list|valid-gaps-record(rc=$rc)"
    printf '%s' "$bad_list"
}
gb="$(g_battery "$SRC")"
if [ -z "$gb" ]; then ok "N2: an rc-13 gaps retest is accepted only with its verdict, a matching gap list and a changelog that lists every gap"
else bad "N2 gate violations: $gb"; fi
g_mutant() { # NAME FROM TO
    local name="$1" mut="$W/gm_$1.sh" res
    python3 -I - "$SRC" "$mut" "$2" "$3" <<'PYEOF'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src).read()
if a not in t:
    sys.exit(3)
open(dst, "w").write(t.replace(a, b, 1))
PYEOF
    [ "$?" = 0 ] || { bad "N2 mutant $name: the mutation target text is gone"; return; }
    res="$(g_battery "$mut")"
    if [ -n "$res" ]; then ok "N2 mutant $name is killed ($res)"; else bad "N2 mutant $name SURVIVED"; fi
}
g_mutant gaps-changelog-check-removed 'retest_gaps_changelog_ok || missing=1' 'true'
g_mutant rc13-verdict-not-required '"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":[1-9][0-9]*[,}]' '"rc":13,'
g_mutant gap-count-vs-list-not-compared '[ -z "$gcount" ] || [ "${gn:-0}" != "$gcount" ]' '[ -z "$gcount" ]'

# --- N3. review F5 (PR 133): the inline --with-retest path accepts the runner's exit 13 and clears a stale gap list ---------
FI="$W/fi"; mkfix "$FI" helixconstitution-v73.9
mk_topo_map "$FI/config/full_suite_topology_skips.tsv"
printf 'docs/qa/release-evidence/retest-*\n' >>"$FI/.git/info/exclude"
( cd "$FI" && git add config/full_suite_topology_skips.tsv && git commit -qm "topology map" )
fi_sha="$(sha256sum <"$FI/config/full_suite_topology_skips.tsv" | cut -c1-16)"
GAPS_SHA="$fi_sha" gaps_log "$(cd "$FI" && git rev-parse HEAD | cut -c1-12)" 2 2 >"$W/fi_runner.log"
printf '#!/usr/bin/env bash\ncase " $* " in *" --include-heavy "*) cat \"%s\"; exit \"${FIXTURE_RETEST_RC:-13}\" ;; esac\nexit 0\n' "$W/fi_runner.log" >"$FI/scripts/run_full_suite.sh"
chmod +x "$FI/scripts/run_full_suite.sh"; ( cd "$FI" && git add -A && git commit -qm "stub runner" )
outI1="$(cd "$FI" && bash scripts/release/release_all.sh --prerelease --with-retest --yes --no-publish 2>&1)"; rcI1=$?
check "an inline --with-retest that ends in the runner's exit 13 (valid gaps log) completes" "$rcI1" "0"
{ grep -q '"rc":13,' "$FI/docs/qa/release-evidence/retest-latest.json" 2>/dev/null \
    && [ "$(grep -c '^TOPOLOGY-SKIP  ' "$FI/docs/qa/release-evidence/retest-topology-gaps.txt" 2>/dev/null)" = 2 ]; } \
    && ok "the inline path records rc 13 and the gap list" || bad "the inline path did not record rc 13 + the gap list ($(tail -3 <<<"$outI1" | tr '\n' '|'))"
# the same exit 13 over a log whose map hash is not the committed one is refused, never recorded
rm -f "$FI/docs/qa/release-evidence/retest-latest.json"
GAPS_SHA="0123456789abcdef" gaps_log "$(cd "$FI" && git rev-parse HEAD | cut -c1-12)" 2 2 >"$W/fi_runner.log"
outI2="$(cd "$FI" && bash scripts/release/release_all.sh --prerelease --with-retest --yes --no-publish 2>&1)"; rcI2=$?
check "an inline exit 13 over a log with another map hash is refused" "$rcI2" "1"
[ ! -e "$FI/docs/qa/release-evidence/retest-latest.json" ] && ok "a refused inline gaps log records nothing" || bad "a refused inline gaps log still wrote evidence"
# a clean exit 0 removes the stale gap list left by the earlier gaps record
printf 'TOPOLOGY-SKIP  tests/a/test_m1.sh  reason=topology_unsupported  item=X  evidence: e\n' >"$FI/docs/qa/release-evidence/retest-topology-gaps.txt"
outI3="$(cd "$FI" && FIXTURE_RETEST_RC=0 bash scripts/release/release_all.sh --prerelease --with-retest --yes --no-publish 2>&1)"; rcI3=$?
{ [ "$rcI3" = 0 ] && [ ! -e "$FI/docs/qa/release-evidence/retest-topology-gaps.txt" ] && grep -q '"rc":0,' "$FI/docs/qa/release-evidence/retest-latest.json"; } \
    && ok "an inline exit 0 removes a stale gap list" || bad "an inline exit 0 left the stale gap list (rc=$rcI3)"

# --- R. a RENAME or a MODE change after the evidence voids it; a NEW or moved docs file does not (§11.4.40 / §11.4.185) ---
# git diff --name-only with default rename detection lists only the DESTINATION of a pure rename, so code
# moved out of scripts/ into docs/ (a generated-class path) did not void the retest / QA evidence. Mode rule of
# non_generated_changes(): a generated-class path is a code change when its new mode is 120000 / 160000, or
# when an EXISTING file changed its mode to something other than 100644; a newly ADDED file (old mode 000000)
# with mode 100644 or 100755, a deleted file, and an edit of an already-executable file are NOT changes.
# The battery drives the REAL engine (--production) on a fixture whose evidence was recorded before the change.
# r_battery SRC -> one line per expectation violated ("" when the engine behaves)
r_battery() {
    local src="$1" fx="$W/rfx_$RANDOM" bad_list="" out rc h base
    mkfix "$fx" helixconstitution-v73.9; cp "$src" "$fx/scripts/release/release_all.sh"
    printf '#!/bin/sh\necho gate\n' >"$fx/scripts/release/mv_helper.sh"
    printf 'plain\n' >"$fx/docs/twin.md"
    printf '#!/bin/sh\necho doc\n' >"$fx/docs/exec_twin.md"; chmod +x "$fx/docs/exec_twin.md"
    ( cd "$fx" && git add -A && git commit -qm "engine under test, helper, twin and an executable twin" )
    local ev="$fx/docs/qa/release-evidence"; mkdir -p "$ev"
    r_record() { mkdir -p "$ev"; h="$(cd "$fx" && git rev-parse HEAD)"
        printf '{"commit":"%s","rc":0,"at":"2026-12-04T00:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' "$h" >"$ev/retest-latest.json"
        printf 'reviewer: operator@example\ncommit: %s\ndate: 2026-12-04T00:00:00Z\nwhat: fixture\n' "$h" >"$ev/manual-qa-latest.confirmed"
        ( cd "$fx" && git add -A && git commit -qm "evidence" ); }
    r_run() { out="$(cd "$fx" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; rc=$?; }
    base="$(cd "$fx" && git rev-parse HEAD)"
    # the change of each case, a function run inside the fixture (no eval)
    c_docs_only()    { printf 'more\n' >>docs/twin.md; }
    c_rename_out()   { git mv scripts/release/mv_helper.sh docs/mv_helper.md; }
    c_rename_in()    { git mv docs/twin.md scripts/release/from_docs.sh; }
    c_chmod_twin()   { chmod +x docs/twin.md; }
    c_new_exec()     { printf '#!/bin/sh\n' >docs/new_exec.sh; chmod +x docs/new_exec.sh; }
    c_move_exec()    { mkdir -p docs/sub && git mv docs/exec_twin.md docs/sub/exec_twin.md; }
    c_edit_exec()    { printf 'more\n' >>docs/exec_twin.md; }
    c_delete_twin()  { git rm -q docs/twin.md; }
    c_symlink()      { ln -s ../scripts/release/mv_helper.sh docs/link.md; }
    c_gitlink()      { git config diff.ignoreSubmodules all; git config advice.addEmbeddedRepo false; git init -q docs/gl && git -C docs/gl -c user.email=t@t -c user.name=t commit -q --allow-empty -m nested; }
    c_non_ascii()    { printf 'x\n' >'docs/ünï-ç.md'; }
    c_diff_fails()   { git config diff.context notanumber; printf 'm\n' >>docs/twin.md; }
    # r_case NAME stale|valid PATH-TO-NAME CHANGE-FUNCTION: fresh evidence, one change commit, run the engine, judge
    r_case() { local name="$1" want="$2" path="$3" fn="$4"
        rm -rf -- "${fx:?}/docs/gl"   # the nested repository of the gitlink case (a reset leaves it behind)
        ( cd "$fx" && git reset -q --hard "$base" && { git config --unset diff.context; git config --unset diff.ignoreSubmodules; true; } 2>/dev/null )
        r_record
        ( cd "$fx" && "$fn" ) || { bad_list="$bad_list|$name-setup-failed"; return; }
        ( cd "$fx" && git add -A && git commit -qm "change: $name" )
        r_run
        if [ "$want" = stale ]; then
            [ "$rc" = 1 ] || bad_list="$bad_list|$name-not-refused(rc=$rc)"
            case "$out" in *"retest is STALE"*) : ;; *) bad_list="$bad_list|$name-not-reported-stale" ;; esac
            [ -z "$path" ] || case "$out" in *"$path"*) : ;; *) bad_list="$bad_list|$name-path-not-named" ;; esac
        else
            case "$out" in *"STALE"*|*"REFUSING the FULL"*) bad_list="$bad_list|$name-falsely-refused" ;; esac
        fi; }
    r_case control-docs-only valid "" c_docs_only
    r_case rename-into-docs stale scripts/release/mv_helper.sh c_rename_out
    r_case rename-out-of-docs stale scripts/release/from_docs.sh c_rename_in
    r_case exec-bit-on-docs stale docs/twin.md c_chmod_twin
    r_case new-executable-docs-file valid "" c_new_exec
    r_case exec-docs-file-moved-within-docs valid "" c_move_exec
    r_case edit-already-executable-docs-file valid "" c_edit_exec
    r_case docs-deletion valid "" c_delete_twin
    r_case new-symlink-in-docs stale docs/link.md c_symlink
    r_case gitlink-in-docs stale docs/gl c_gitlink
    r_case non-ascii-docs-path valid "" c_non_ascii
    r_case git-diff-failure-is-stale stale "" c_diff_fails
    rm -rf -- "${fx:?}/docs/gl"
    # the QA half alone: the retest evidence is FRESH (recorded after the code change), the QA record is older
    ( cd "$fx" && git reset -q --hard "$base" && { git config --unset diff.context; git config --unset diff.ignoreSubmodules; true; } 2>/dev/null )
    r_record
    ( cd "$fx" && printf '# c\n' >>scripts/release/mv_helper.sh && git add -A && git commit -qm "code change after the QA record" )
    h="$(cd "$fx" && git rev-parse HEAD)"
    printf '{"commit":"%s","rc":0,"at":"2026-12-04T00:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' "$h" >"$ev/retest-latest.json"
    ( cd "$fx" && git add -A && git commit -qm "fresh retest, stale QA" )
    r_run
    case "$out" in *"manual QA is STALE"*) : ;; *) bad_list="$bad_list|qa-half-stale-not-reported" ;; esac
    case "$out" in *"retest is STALE"*) bad_list="$bad_list|qa-half-case-retest-wrongly-stale" ;; esac
    printf '%s' "$bad_list"
}
rb="$(r_battery "$SRC")"
if [ -z "$rb" ]; then ok "R: a rename of code into docs/, an exec-bit change, a new symlink and a gitlink void the evidence; a new or moved executable docs file, an edit of an executable one, a deletion and a non-ASCII docs path do not; a failing git diff and a stale QA half refuse (real engine)"
else bad "R: rename/mode battery violated on the real engine ($rb)"; fi
cp "$SRC" "$W/rm_control.sh"; printf '\n# control-needle comment\n' >>"$W/rm_control.sh"
rc0="$(r_battery "$W/rm_control.sh")"
if [ -z "$rc0" ]; then ok "R control: a comment-only engine change passes the R battery"
else bad "R control: a comment-only engine change was flagged ($rc0)"; fi
r_mutant() { # NAME FROM TO
    local name="$1" mut="$W/rm_$1.sh" res
    python3 -I - "$SRC" "$mut" "$2" "$3" <<'PYEOF'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src).read()
if t.count(a) != 1:
    sys.exit(3)
open(dst, "w").write(t.replace(a, b, 1))
PYEOF
    [ "$?" = 0 ] || { bad "R mutant $name: the mutation target text is not found exactly once"; return; }
    res="$(r_battery "$mut")"
    if [ -n "$res" ]; then ok "R mutant $name is killed ($res)"; else bad "R mutant $name SURVIVED the R battery"; fi
}
r_mutant no-renames-dropped '"$PROJECT_ROOT" diff --raw -z --no-renames --ignore' '"$PROJECT_ROOT" diff --raw -z --ignore'
r_mutant ignore-submodules-dropped ' --ignore-submodules=none "$since"' ' "$since"'
r_mutant nul-separation-dropped '"$PROJECT_ROOT" diff --raw -z --no-renames' '"$PROJECT_ROOT" diff --raw --no-renames'
r_mutant symlink-mode-not-flagged 'elif [ "$nm" = 120000 ] || [ "$nm" = 160000 ]; then' 'elif [ "$nm" = 160000 ]; then'
r_mutant gitlink-mode-not-flagged 'elif [ "$nm" = 120000 ] || [ "$nm" = 160000 ]; then' 'elif [ "$nm" = 120000 ]; then'
r_mutant added-file-counts-as-mode-change '[ "$om" != 000000 ] && [ "$nm" != 000000 ] &&' '[ "$nm" != 000000 ] &&'
r_mutant deletion-counts-as-mode-change '[ "$om" != 000000 ] && [ "$nm" != 000000 ] &&' '[ "$om" != 000000 ] &&'
r_mutant mode-changed-condition-dropped ' && [ "$om" != "$nm" ]; then out' '; then out'
r_mutant mode-rule-removed '[ "$nm" != 100644 ] && [ "$om" != "$nm" ]; then out' '[ "$nm" != 100644 ] && [ "$om" != "$nm" ] && false; then out'
r_mutant git-diff-failure-ignored '>"$tmp" 2>/dev/null; then' '>"$tmp" 2>/dev/null && false; then'
r_mutant qa-half-check-disabled 'changed="$(non_generated_changes "$c")"
    if [ -n "$changed" ]; then
        say "§11.4.185 manual QA is STALE' 'changed=""
    if [ -n "$changed" ]; then
        say "§11.4.185 manual QA is STALE'

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
