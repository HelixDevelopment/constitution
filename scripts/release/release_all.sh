#!/usr/bin/env bash
# Purpose:  ONE operator-triggerable release command for this repository.
#
#           `scripts/release/release_all.sh` takes the working tree from "whatever is uncommitted" to
#           "released + every platform published + next version opened", in eight phases, and refuses
#           to skip a phase silently:
#
#             1. PREFLIGHT   tokens resolvable by NAME, remotes distinct, clean-tree policy, required tools
#             2. COMMIT      stage and commit pending work (unless the tree is already clean)
#             3. PREPARE     promote the CHANGELOG entry to `## helixconstitution-v<next> — <date> — …`,
#                            bump §11.4.44 revision headers, regenerate summaries / badge row /
#                            README doc-link table / suite-manifest rows and the runner guide
#             4. VALIDATE    badge `--check`, `run_full_suite.sh --verify-manifest`, gate ledger; a
#                            `--with-retest` flag additionally runs the §11.4.40 heavy suite
#             5. COMMIT      the prepared release commit, then push to ALL upstreams
#             6. TAG         delegate to scripts/release/tag_and_release.sh (atomic main+tag push,
#                            per-remote read-back, duplicate-remote detection) — never reimplemented
#             7. PUBLISH     GitHub (gh CLI), GitLab (glab CLI, API fallback), Codeberg + m3w (Gitea
#                            API), GitFlic and GitVerse — each platform reports PASS / SKIP / FAIL with
#                            its captured response, and a FAIL never aborts the rest
#             8. HANDOVER    open the NEXT development cycle (`## Unreleased — … v<next+1>`), commit,
#                            push to all upstreams again, verify every upstream carries it
#
#           Default mode is --dry-run: every command it WOULD run is printed, nothing is written,
#           nothing is pushed, no tag is created. Pass --yes to actually release.
#
# Usage:    scripts/release/release_all.sh [--yes] [--tag TAG] [--with-retest] [--prerelease|--production]
#                                         [--no-publish] [--allow-dirty] [--quiet]
#                                         [--platforms "github gitlab codeberg m3w gitverse gitflic|all"]
#                                         [--publish-only]
#
#           --platforms restricts PHASE 7 to the named platforms (default: all). Useful when one
#           platform's token is stale: publish the rest now, fix the token, then re-publish just
#           that one with `--publish-only --platforms github`.
#           --publish-only skips phases 2-6 and 8 (no commit, no tag, no handover) and only runs the
#           preflight token report plus the publish phase for the EXISTING tag. This is how a single
#           platform is (re)published without cutting a new version.
# Inputs:   the git working tree; ~/api_keys.sh (tokens read by VARIABLE NAME only, never printed)
# Outputs:  the tag, the platform releases, docs/qa/releases/<tag>.md evidence report
# Side-effects: commits, pushes to every upstream, creates a git tag, creates platform releases
# Dependencies: git, gh, glab (optional), curl, python3, jq-free JSON built in python; the repository's
#               own scripts/testing, scripts/badges and scripts/release helpers
# Cross-references: docs/scripts/release_all.md, §11.4.40, §11.4.151, §11.4.230(F.4), §11.4.290,
#                   §11.4.299, §2.1, §9.2, §11.4.10
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || { echo "release_all: cannot cd to $ROOT" >&2; exit 2; }

DO_IT=0; WITH_RETEST=0; PUBLISH=1; ALLOW_DIRTY=0; QUIET=0; CLASS="prerelease"; TAG=""
PUBLISH_ONLY=0; PLATFORMS="all"
while [ $# -gt 0 ]; do
    case "$1" in
        --yes)          DO_IT=1 ;;
        --with-retest)  WITH_RETEST=1 ;;
        --no-publish)   PUBLISH=0 ;;
        --allow-dirty)  ALLOW_DIRTY=1 ;;
        --production)   CLASS="production" ;;
        --prerelease)   CLASS="prerelease" ;;
        --tag)          shift; TAG="${1:?--tag needs a value}" ;;
        --publish-only) PUBLISH_ONLY=1 ;;
        --platforms)    shift; PLATFORMS="${1:?--platforms needs a value}" ;;
        --quiet)        QUIET=1 ;;
        -h|--help)      sed -n '2,40p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "release_all: unknown argument $1" >&2; exit 2 ;;
    esac
    shift
done

log()  { [ "$QUIET" -eq 1 ] || printf '\n=== %s\n' "$*"; }
say()  { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
die()  { printf 'release_all: %s\n' "$1" >&2; exit "${2:-1}"; }
run()  { # run <cmd...> — print, then execute (or only print in dry-run)
    if [ "$DO_IT" -eq 1 ]; then
        say "\$ $*"; "$@" || die "command failed: $*"
    else
        say "[dry-run] $*"
    fi
}

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="docs/qa/releases/PLACEHOLDER.md"   # set once the tag is known
FAILS=0; SKIPS=0; PUBLISHED=""

# ---------------------------------------------------------------- 1. preflight
log "1/8 PREFLIGHT"
command -v git >/dev/null || die "git missing"
command -v curl >/dev/null || die "curl missing"
command -v python3 >/dev/null || die "python3 missing"

# tokens by NAME only (§11.4.10): source in a subshell, export, never echo a value
if [ -f "$HOME/api_keys.sh" ]; then
    set -a; . "$HOME/api_keys.sh" >/dev/null 2>&1 || true; set +a
    say "tokens sourced from ~/api_keys.sh by name"
else
    say "~/api_keys.sh absent — platform publishing will report SKIP"
fi
tok_state() { [ -n "$(eval printf '%s' "\${$1:-}")" ] && echo "present" || echo "absent"; }
for v in GITHUB_TOKEN GITHUB_TOKEN_PR_WRITE GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN; do
    say "token $v: $(tok_state "$v")"
done

PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic"
if [ "$PLATFORMS" != "all" ]; then
    for want in $PLATFORMS; do
        case " $PLATFORM_SET " in *" $want "*) ;; *) die "unknown platform '$want' (known: $PLATFORM_SET, or 'all')" 2 ;; esac
    done
    say "platform filter: $PLATFORMS"
fi
want_platform() { # name -> 0 when selected
    [ "$PLATFORMS" = "all" ] && return 0
    case " $PLATFORMS " in *" $1 "*) return 0 ;; esac
    return 1
}

CUR_TAG="$(git tag --sort=-v:refname | grep '^helixconstitution-v' | head -1)"
[ -n "$CUR_TAG" ] || die "no helixconstitution-v* tag found — cannot derive the next version"
NEXT_TAG="$(python3 - "$CUR_TAG" <<'PY'
import re, sys
t = sys.argv[1]
m = re.match(r'^(.*?)(\d+(?:\.\d+)+)$', t)
if not m:
    print(""); raise SystemExit(0)
head, nums = m.group(1), m.group(2)
parts = [int(x) for x in nums.split('.')]
# §11.4.151 / §11.4.235(E.5) decimal carry: increment the LAST position; 9 -> 0 with a carry left
i = len(parts) - 1
while i >= 0:
    parts[i] += 1
    if parts[i] <= 9 or i == 0:
        break
    parts[i] = 0
    i -= 1
print(head + ".".join(str(p) for p in parts))
PY
)"
[ -n "$NEXT_TAG" ] || die "could not compute the next tag from $CUR_TAG"
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    [ -n "$TAG" ] || TAG="$CUR_TAG"
    git rev-parse -q --verify "refs/tags/$TAG" >/dev/null \
        || die "--publish-only needs an EXISTING tag; '$TAG' does not exist locally" 2
    say "publish-only: re-publishing existing tag $TAG (no commit, no new tag, no handover)"
else
    [ -z "$TAG" ] && TAG="$NEXT_TAG"
fi
say "current tag: $CUR_TAG"
say "next tag:    $TAG"
[ "$PUBLISH_ONLY" -eq 1 ] || { git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag $TAG already exists — refusing to reuse a version (§11.4.151)"; }

DISTINCT_REMOTES="$(git remote | while read -r r; do git remote get-url "$r" 2>/dev/null; done | sed -E 's#^(git@|ssh://git@|https://)##; s#:#/#' | sort -u | wc -l | tr -d ' ')"
REMOTES_LIST="$(git remote | tr '\n' ' ')"
say "remotes: $REMOTES_LIST"
say "distinct repository URLs: $DISTINCT_REMOTES"
REPORT="docs/qa/releases/$TAG.md"

DIRTY="$(git status --porcelain | wc -l | tr -d ' ')"
say "working tree: $DIRTY path(s) to commit"
[ "$DIRTY" -gt 0 ] && [ "$ALLOW_DIRTY" -eq 0 ] && [ "$DO_IT" -eq 0 ] && say "note: a real run will commit these first (phase 2)"

# ---------------------------------------------------------------- 2. commit
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    log "2/8..6/8 COMMIT/PREPARE/VALIDATE/TAG — SKIPPED (--publish-only)"
else
log "2/8 COMMIT pending work"
if [ "$DIRTY" -gt 0 ]; then
    if [ "$DO_IT" -eq 1 ]; then
        git add -A
        git commit -q -m "chore(release): pre-release commit for $TAG

Everything uncommitted at release time, captured so the tag is cut from a clean tree.

Roadmap-Item: CON-624
Classification: universal (§11.4.17)" || die "pre-release commit failed"
        say "committed $(git rev-parse --short HEAD)"
    else
        say "[dry-run] git add -A && git commit -m 'chore(release): pre-release commit for $TAG'"
    fi
else
    say "tree already clean"
fi

# ---------------------------------------------------------------- 3. prepare
log "3/8 PREPARE the release entry and derived artefacts"
if [ "$DO_IT" -eq 1 ]; then
    python3 - "$TAG" "$CLASS" <<'PY' || die "changelog preparation failed"
import datetime, re, sys
tag, cls = sys.argv[1], sys.argv[2]
p = 'CHANGELOG.md'
s = open(p).read()
label = "PROVISIONAL pre-release" if cls == 'prerelease' else "release"
today = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d')
head = f"## {tag} — {today} — {label}"
m = re.search(r'^## (Unreleased[^\n]*|' + re.escape(tag) + r'[^\n]*)$', s, re.M)
if m:
    s = s[:m.start()] + head + s[m.end():]
else:
    # no Unreleased entry: insert a fresh one right after the title block
    lines = s.split('\n')
    for i, l in enumerate(lines):
        if l.startswith('## '):
            lines.insert(i, head + '\n'); break
    else:
        lines.insert(1, head)
    s = '\n'.join(lines)
open(p, 'w').write(s)
print("changelog heading:", head)
PY
    # §11.4.44 revision bumps for the documents that carry the header
    for f in docs/qa/release-readiness.md docs/qa/release-runbook.md docs/CONTINUATION.md; do
        [ -f "$f" ] && bash scripts/doc_revision_bump.sh "$f" >/dev/null 2>&1 || true
    done
    # derived artefacts, in dependency order
    TMPDIR="${TMPDIR:-/tmp}" bash scripts/testing/sync_issues_docs.sh >/dev/null 2>&1 || say "WARN sync_issues_docs reported a problem"
    bash scripts/testing/update_readme_doc_links.sh >/dev/null 2>&1 || say "WARN doc-link table reported a problem"
    ROW="$(bash scripts/badges/compute_badges.sh --print 2>/dev/null | tail -1)"
    if [ -n "$ROW" ]; then
        python3 - "$ROW" <<'PY' || say "WARN could not rewrite the badge row"
import sys
row = sys.argv[1]
p = 'README.md'; lines = open(p).read().split('\n')
for i, l in enumerate(lines[:20]):
    if 'shields.io' in l and l.strip().startswith('!['):
        lines[i] = row; break
else:
    raise SystemExit(1)
open(p, 'w').write('\n'.join(lines))
PY
    fi
    bash scripts/run_full_suite.sh --generate-manifest --write >/dev/null 2>&1 || say "WARN manifest regeneration reported a problem"
    bash scripts/run_full_suite.sh --sync-guide >/dev/null 2>&1 || say "WARN guide sync reported a problem"
    say "changelog promoted, revisions bumped, summaries/badges/doc-links/manifest regenerated"
else
    say "[dry-run] promote CHANGELOG to '## $TAG — <today> — $( [ "$CLASS" = prerelease ] && echo PROVISIONAL\ pre-release || echo release )'"
    say "[dry-run] doc_revision_bump on readiness/runbook/CONTINUATION; sync_issues_docs; doc-links; badge row; manifest; guide"
fi

# ---------------------------------------------------------------- 4. validate
log "4/8 VALIDATE"
if [ "$DO_IT" -eq 1 ]; then
    bash scripts/badges/compute_badges.sh --check >/dev/null 2>&1 && say "badge row: PASS" || { say "badge row: FAIL"; FAILS=$((FAILS+1)); }
    VM="$(bash scripts/run_full_suite.sh --verify-manifest 2>&1 | tail -1)"
    case "$VM" in *MANIFEST-OK*) say "manifest: PASS" ;; *) say "manifest: FAIL ($VM)"; FAILS=$((FAILS+1)) ;; esac
    bash scripts/gates/cm_gate_ledger_ratchet.sh >/dev/null 2>&1 && say "gate ledger: PASS" || { say "gate ledger: FAIL"; FAILS=$((FAILS+1)); }
    if [ "$WITH_RETEST" -eq 1 ]; then
        say "running the §11.4.40 heavy suite (this takes hours)…"
        TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy >/tmp/release_retest.log 2>&1 \
            && say "retest: PASS" || { say "retest: FAIL (see /tmp/release_retest.log) — a production tag is not justified"; FAILS=$((FAILS+1)); }
    else
        say "retest: SKIPPED (--with-retest not given)"
    fi
    [ "$FAILS" -eq 0 ] || die "$FAILS validation(s) failed — fix them before releasing" 1
else
    say "[dry-run] badge --check; run_full_suite.sh --verify-manifest; gate ledger$( [ "$WITH_RETEST" -eq 1 ] && echo '; + heavy retest' )"
fi

# ---------------------------------------------------------------- 5. commit+push
log "5/8 COMMIT the release commit and push to ALL upstreams"
if [ "$DO_IT" -eq 1 ]; then
    git add -A
    if git diff --cached --quiet; then say "nothing staged (release entry already committed)"; else
        git commit -q -F - <<EOT
release: $TAG

Prepared by scripts/release/release_all.sh: CHANGELOG promoted to the release heading (§11.4.44
revision headers bumped, summaries/badge row/README doc-links/suite manifest regenerated),
validated with the badge check, the manifest verifier and the gate ledger.

Class: $CLASS.
Roadmap-Item: CON-624
Classification: universal (§11.4.17)
EOT
        say "committed $(git rev-parse --short HEAD)"
    fi
    SHA="$(git rev-parse HEAD)"
    bash scripts/sync/push_all_upstreams.sh --repo . --sha "$SHA" --branch main --apply >/tmp/release_push1.log 2>&1 \
        && say "push 1: $(tail -1 /tmp/release_push1.log)" || { say "push 1: FAILED"; tail -3 /tmp/release_push1.log; die "push failed" 1; }
else
    say "[dry-run] git add -A && git commit && scripts/sync/push_all_upstreams.sh --apply"
fi

# ---------------------------------------------------------------- 6. tag
log "6/8 TAG $TAG"
TAG_REMOTES="$(git remote | while read -r r; do
    u="$(git remote get-url "$r" 2>/dev/null)"
    case "$u" in
        # ONLY github.com URLs collapse: a codeberg/gitverse URL also contains
        # "HelixDevelopment/constitution", so an unanchored match silently swallowed codeberg
        # (caught by this script's own dry run, 2026-12-04).
        *github.com[:/]HelixDevelopment/*) echo "github_helixdevelopment" ;;
        *) echo "$r" ;;
    esac
done | awk '!seen[$0]++' | tr '\n' ' ')"
say "tag remotes (aliases collapsed): $TAG_REMOTES"
if [ "$DO_IT" -eq 1 ]; then
    SHA="$(git rev-parse HEAD)"
    bash scripts/release/tag_and_release.sh --tag "$TAG" --sha "$SHA" --remotes "$TAG_REMOTES" \
        $( [ "$CLASS" = prerelease ] && echo --prerelease ) >/tmp/release_tag.log 2>&1 \
        && say "tag: PASS ($(grep -c '^VERIFY.*OK' /tmp/release_tag.log) upstream(s) verified)" \
        || { tail -6 /tmp/release_tag.log; die "tagging failed" 1; }
else
    say "[dry-run] scripts/release/tag_and_release.sh --tag $TAG --sha <HEAD> --remotes \"$TAG_REMOTES\" $( [ "$CLASS" = prerelease ] && echo --prerelease )"
fi

# ---------------------------------------------------------------- 7. publish
fi   # end of phases 2..6

log "7/8 PUBLISH platform releases"
NOTES=/tmp/release_notes_$TAG.md
if [ "$DO_IT" -eq 1 ] || [ -f CHANGELOG.md ]; then
    python3 - "$TAG" "$NOTES" <<'PY' 2>/dev/null || true
import sys
tag, out = sys.argv[1], sys.argv[2]
lines = open('CHANGELOG.md').read().split('\n'); keep = []; on = False
for l in lines:
    if l.startswith('## '):
        if l.startswith('## ' + tag): on = True; keep.append(l); continue
        elif on: break
    if on: keep.append(l)
open(out, 'w').write('\n'.join(keep).strip() + '\n')
PY
fi
TITLE="$TAG"
rec() { # rec <platform> <PASS|SKIP|FAIL> <detail>
    say "$1: $2 ${3:-}"
    case "$2" in PASS) PUBLISHED="$PUBLISHED$1 "; ;; FAIL) FAILS=$((FAILS+1)) ;; SKIP) SKIPS=$((SKIPS+1)) ;; esac
}

# GitVerse is NOT Gitea-shaped on its current API. Facts measured 2026-12-04 from its own docs
# (gitverse.ru/docs/developers/public-api/): the API host is api.gitverse.ru, it is GitHub-COMPATIBLE
# (Authorization: Bearer, /repos/{owner}/{repo}/releases, tag_name/name/body/prerelease) and paths carry
# NO /api/v1 prefix. The service currently answers 415 UNSUPPORTED_MEDIA_TYPE to every request from this
# host — GET and POST alike, with and without credentials, with Content-Type/Accept set and with a browser
# User-Agent — while its own docs site answers 200. That is a gateway-level refusal, NOT a token problem,
# so the call is implemented to the documented contract and its real answer is reported verbatim: it will
# start publishing the moment the gateway stops refusing, with no code change.
publish_gitverse() { # owner repo
    local owner="$1" repo="$2"
    [ -n "${GITVERSE_TOKEN:-}" ] || { rec "gitverse" SKIP "GITVERSE_TOKEN absent"; return; }
    local payload="/tmp/gitverse_payload_$TAG.json"
    python3 - "$TAG" "$TITLE" "$NOTES" "$payload" "$CLASS" <<'PY'
import json, sys
tag, title, notes, out, cls = sys.argv[1:6]
json.dump({"tag_name": tag, "name": title, "body": open(notes).read(),
           "prerelease": cls == 'prerelease'}, open(out, 'w'))
PY
    if [ "$DO_IT" -eq 1 ]; then
        local code
        code="$(curl -sS -o /tmp/gitverse_release.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $GITVERSE_TOKEN" -H 'Accept: application/json' \
            -H 'Content-Type: application/json' --data-binary "@$payload" \
            "https://api.gitverse.ru/repos/$owner/$repo/releases")"
        case "$code" in
            200|201) rec "gitverse" PASS "(HTTP $code)" ;;
            409|422) rec "gitverse" SKIP "already exists (HTTP $code)" ;;
            415) rec "gitverse" FAIL "HTTP 415 UNSUPPORTED_MEDIA_TYPE — the API gateway refuses this host for every request shape (not a token problem); see docs/scripts/release_all.md" ;;
            401|403) rec "gitverse" FAIL "HTTP $code — token rejected" ;;
            *) rec "gitverse" FAIL "HTTP $code: $(head -c 160 /tmp/gitverse_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://api.gitverse.ru/repos/$owner/$repo/releases (GITVERSE_TOKEN=***)"
    fi
}

# GitFlic is NOT Gitea-shaped. Facts measured 2026-12-04 against the live service and its own docs
# (docs.gitflic.ru/latest/api/): the API host is api.gitflic.ru, the auth scheme is
# `Authorization: token <t>` (a Bearer header is rejected with 403 AuthenticationException), paths carry
# NO /api/v1 prefix, and a release is POST /project/{owner}/{project}/release with a body of
# {title, tagName, description, preRelease}. Two service quirks are handled rather than rediscovered:
#   * `title` is length-limited (422 error.release.title.length at 48 chars) -> the tag name is used,
#     which is short by construction;
#   * a missing required field returns 500 NotReadablePropertyException instead of 400 -> any 5xx is
#     reported FAIL with the body, never retried blindly.
publish_gitflic() { # owner project
    local owner="$1" proj="$2"
    [ -n "${GITFLIC_TOKEN:-}" ] || { rec "gitflic" SKIP "GITFLIC_TOKEN absent"; return; }
    local payload="/tmp/gitflic_payload_$TAG.json"
    python3 - "$TAG" "$NOTES" "$payload" "$CLASS" <<'PY'
import json, sys
tag, notes, out, cls = sys.argv[1:5]
json.dump({"title": tag, "tagName": tag, "description": open(notes).read(),
           "preRelease": cls == 'prerelease'}, open(out, 'w'))
PY
    if [ "$DO_IT" -eq 1 ]; then
        local code
        code="$(curl -sS -o /tmp/gitflic_release.json -w '%{http_code}' -X POST \
            -H "Authorization: token $GITFLIC_TOKEN" -H 'Content-Type: application/json' \
            --data-binary "@$payload" \
            "https://api.gitflic.ru/project/$owner/$proj/release")"
        case "$code" in
            200|201) rec "gitflic" PASS "(HTTP $code)" ;;
            422|409|500) if grep -qi 'already\|exist\|duplicate' /tmp/gitflic_release.json; then
                             rec "gitflic" SKIP "already exists (HTTP $code)"
                         else
                             rec "gitflic" FAIL "HTTP $code: $(head -c 160 /tmp/gitflic_release.json | tr -d '\n')"
                         fi ;;
            403) rec "gitflic" FAIL "HTTP 403 (token rejected: the service expects 'Authorization: token <t>')" ;;
            *)   rec "gitflic" FAIL "HTTP $code: $(head -c 160 /tmp/gitflic_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://api.gitflic.ru/project/$owner/$proj/release (GITFLIC_TOKEN=***)"
    fi
}

publish_github() { # repo
    local repo="$1" tok="${GITHUB_TOKEN_PR_WRITE:-${GITHUB_TOKEN:-}}"
    [ -n "$tok" ] || { rec "github:$repo" SKIP "no token"; return; }
    if command -v gh >/dev/null; then
        if [ "$DO_IT" -eq 1 ]; then
            if GH_TOKEN="$tok" gh release create "$TAG" --repo "$repo" --title "$TITLE" \
                 --notes-file "$NOTES" $( [ "$CLASS" = prerelease ] && echo --prerelease ) >/tmp/gh_release.log 2>&1; then
                rec "github:$repo" PASS "(gh)"
            else
                if grep -qi 'already_exists\|HTTP 422' /tmp/gh_release.log; then
                    rec "github:$repo" SKIP "already exists (HTTP 422) — idempotent re-run"
                else
                    rec "github:$repo" FAIL "$(head -1 /tmp/gh_release.log)"
                fi
            fi
        else
            say "[dry-run] GH_TOKEN=*** gh release create $TAG --repo $repo --notes-file $NOTES"
        fi
    else
        rec "github:$repo" SKIP "gh CLI absent"
    fi
}

publish_gitlab() { # encoded-project-path
    local proj="$1" tok="${GITLAB_TOKEN:-}"
    [ -n "$tok" ] || { rec "gitlab:$proj" SKIP "no token"; return; }
    local payload="/tmp/gl_payload_$TAG.json"
    python3 - "$TAG" "$TITLE" "$NOTES" "$payload" <<'PY' 2>/dev/null || true
import json, sys
tag, title, notes, out = sys.argv[1:5]
json.dump({"tag_name": tag, "name": title, "description": open(notes).read()}, open(out, 'w'))
PY
    if [ "$DO_IT" -eq 1 ]; then
        local code
        code="$(curl -sS -o /tmp/gl_release.json -w '%{http_code}' -X POST \
            -H "PRIVATE-TOKEN: $tok" -H 'Content-Type: application/json' \
            --data-binary "@$payload" "https://gitlab.com/api/v4/projects/$proj/releases")"
        case "$code" in
            201|200) rec "gitlab:$proj" PASS "(HTTP $code)" ;;
            409)     rec "gitlab:$proj" SKIP "already exists (409)" ;;
            *)       rec "gitlab:$proj" FAIL "HTTP $code" ;;
        esac
    else
        say "[dry-run] POST https://gitlab.com/api/v4/projects/$proj/releases (PRIVATE-TOKEN=***)"
    fi
}

publish_gitea() { # name base-url owner/repo token-var
    local name="$1" base="$2" slot="$3" var="$4"
    local tok; tok="$(eval printf '%s' "\${$var:-}")"
    [ -n "$tok" ] || { rec "gitea:$name" SKIP "$var absent"; return; }
    local payload="/tmp/gitea_payload_$TAG.json"
    python3 - "$TAG" "$TITLE" "$NOTES" "$payload" "$CLASS" <<'PY' 2>/dev/null || true
import json, sys
tag, title, notes, out, cls = sys.argv[1:6]
json.dump({"tag_name": tag, "name": title, "body": open(notes).read(),
           "prerelease": cls == 'prerelease'}, open(out, 'w'))
PY
    if [ "$DO_IT" -eq 1 ]; then
        local code
        code="$(curl -sS -o /tmp/gitea_release.json -w '%{http_code}' -X POST \
            -H "Authorization: token $tok" -H 'Content-Type: application/json' \
            --data-binary "@$payload" "$base/api/v1/repos/$slot/releases")"
        case "$code" in
            201|200) rec "gitea:$name" PASS "(HTTP $code)" ;;
            409)     rec "gitea:$name" SKIP "already exists (409)" ;;
            403)     rec "gitea:$name" FAIL "HTTP 403 (token scope or WAF)" ;;
            *)       rec "gitea:$name" FAIL "HTTP $code" ;;
        esac
    else
        say "[dry-run] POST $base/api/v1/repos/$slot/releases ($var=***)"
    fi
}

if [ "$PUBLISH" -eq 1 ]; then
    want_platform github   && { publish_github "HelixDevelopment/constitution"; publish_github "vasic-digital/HelixConstitution"; }
    want_platform gitlab   && { publish_gitlab "helixdevelopment1%2Fhelixconstitution"; publish_gitlab "vasic-digital%2FHelixConstitution"; }
    want_platform codeberg && publish_gitea "codeberg" "https://codeberg.org" "HelixDevelopment/constitution" "CODEBERG_GITEA_TOKEN"
    want_platform m3w      && publish_gitea "m3w" "https://git.m3w.org" "Helix/constitution" "M3W_GITEA_TOKEN"
    want_platform gitverse && publish_gitverse "helixdevelopment" "HelixConstitution"
    want_platform gitflic  && publish_gitflic "helixdevelopment" "helixconstitution"
else
    rec "all-platforms" SKIP "--no-publish"
fi

# ---------------------------------------------------------------- 8. handover
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    log "8/8 HANDOVER — SKIPPED (--publish-only)"
else
log "8/8 HANDOVER — open the next development cycle"
NEXT2="$(python3 - "$TAG" <<'PY2'
import re, sys
t = sys.argv[1]
m = re.match(r'^(.*?)(\d+(?:\.\d+)+)$', t); head, nums = m.group(1), m.group(2)
parts = [int(x) for x in nums.split('.')]; i = len(parts) - 1
while i >= 0:
    parts[i] += 1
    if parts[i] <= 9 or i == 0: break
    parts[i] = 0; i -= 1
print(head + ".".join(str(p) for p in parts))
PY2
)"
say "next candidate after $TAG: $NEXT2"
if [ "$DO_IT" -eq 1 ]; then
    python3 - "$NEXT2" <<'PY' || say "WARN could not open the next cycle"
import datetime, sys
tag = sys.argv[1]
today = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d')
p = 'CHANGELOG.md'; s = open(p).read()
head = f"## Unreleased — {today} — development toward {tag}\n"
if head not in s:
    i = s.index('\n## ') + 1
    s = s[:i] + head + '\n' + s[i:]
    open(p, 'w').write(s)
print("opened the next cycle heading for", tag)
PY
    git add -A
    if git diff --cached --quiet; then say "handover: nothing to commit"; else
        git commit -q -m "chore(release): open the next development cycle toward $NEXT2 (§11.4.230(F.4))

Roadmap-Item: CON-624
Classification: universal (§11.4.17)"
        say "committed $(git rev-parse --short HEAD)"
    fi
    SHA2="$(git rev-parse HEAD)"
    bash scripts/sync/push_all_upstreams.sh --repo . --sha "$SHA2" --branch main --apply >/tmp/release_push2.log 2>&1 \
        && say "push 2: $(tail -1 /tmp/release_push2.log)" || { say "push 2: FAILED"; FAILS=$((FAILS+1)); }
else
    say "[dry-run] open '## Unreleased — <today> — development toward $NEXT2', commit, push to all upstreams"
fi

fi   # end of phase 8

# ---------------------------------------------------------------- report
if [ "$DO_IT" -eq 1 ]; then
    mkdir -p docs/qa/releases
    {
        printf '# Release %s\n\n| Field | Value |\n|---|---|\n' "$TAG"
        printf '| Class | %s |\n| Tag object | `%s` |\n| Release commit | `%s` |\n| Generated | %s |\n\n' \
            "$CLASS" "$(git rev-parse "$TAG" 2>/dev/null)" "$(git rev-parse "$TAG^{commit}" 2>/dev/null)" "$STAMP"
        printf '## Published\n\n`%s`\n\n## Skipped (%d)\n\n## Failures (%d)\n\nSee the run log for each platform response.\n' \
            "${PUBLISHED:-none}" "$SKIPS" "$FAILS"
        printf '\n## Next candidate\n\n`%s`%s\n' "${NEXT2:-n/a}" "$( [ -n "${NEXT2:-}" ] && echo ' (opened in this run)' || echo ' (not opened: --publish-only)' )"
    } >"$REPORT"
    git add "$REPORT" >/dev/null 2>&1 || true
    say "report: $REPORT"
fi

log "RESULT"
say "tag:      $TAG ($CLASS)"
say "published: ${PUBLISHED:-none}"
say "skipped:  $SKIPS   failures: $FAILS"
if [ "$DO_IT" -eq 0 ]; then
    say "DRY RUN — nothing was committed, tagged or published. Re-run with --yes to release."
    exit 0
fi
[ "$FAILS" -eq 0 ] && { say "RELEASE COMPLETE"; exit 0; } || { say "RELEASE PARTIAL — see the failures above; the tag itself is published"; exit 1; }
