#!/usr/bin/env bash
# Purpose:  The ONE command that releases a project — any project that incorporates the Helix
#           Constitution, and the Constitution itself. It commits pending work, prepares and validates
#           the release, pushes to every upstream, creates the tag, publishes platform releases, and opens
#           the next development cycle. Run from a project root it releases THAT project; run from the
#           Constitution's own root it releases the Constitution. The behaviour is identical; only the
#           data differs (tag prefix, changelog, targets), read from the project — never hardcoded.
#
# Usage:    scripts/release.sh [options]        (the per-project shim; forwards every argument)
#           scripts/release/release_all.sh [options]
#
#           options:
#             --release         perform a REAL release: asks for interactive confirmation, listing every
#                               platform and repository it will publish to (this is what /release runs)
#             --yes | -y        perform a real release without asking (automation; implies --release)
#             --dry-run         print every action, change nothing (DEFAULT when no --yes is given)
#             --tag TAG         release an explicit tag instead of the derived next version
#             --with-retest     run the heavy full-suite retest as the validation gate (§11.4.40)
#             --production      label the release a full release (default: provisional pre-release)
#             --prerelease      label the release a provisional pre-release (default)
#             --no-publish      skip platform releases (commit + tag + handover only)
#             --platforms "github gitlab codeberg m3w gitverse gitflic|all"   (default: all)
#             --publish-only    publish an EXISTING tag; no commit, no new tag, no handover
#             --allow-dirty     permit an uncommitted tree at tag time (off by default)
#             --conf FILE       read target/tag configuration from FILE
#             --quiet           suppress per-step detail (errors and the summary always print)
#             -h | --help       this text
#
# Inputs:   the git work tree of the project it is invoked in; an optional config/release.conf;
#           ~/api_keys.sh (tokens read by VARIABLE NAME only, never printed)
# Outputs:  one PASS/SKIP/FAIL line per platform; an evidence report at docs/qa/releases/<tag>.md
# Side-effects: commits, pushes to every upstream, creates and pushes a tag, creates platform releases,
#           commits the next-cycle changelog entry. A dry run does NONE of these.
# Exit:     0 complete (or a clean dry run) · 1 aborted or partially published · 2 usage/environment error
# Dependencies: git, curl, python3; gh and/or glab optional (REST fallbacks are built in)
# Cross-references: docs/scripts/release_all.md, §11.4.151, §11.4.230(F), §11.4.290, §11.4.299, §2.1,
#           §11.4.10, §11.4.18, §11.4.224, §1.1
set -uo pipefail

# ---------------------------------------------------------------- self-resolution (symlink-safe)
# A project links scripts/release.sh -> <constitution>/scripts/release/release_all.sh, so $0 is the
# LINK. Resolve it to the real file before deriving anything, or the Constitution root would be the
# project root and every project would be treated as the Constitution.
SELF="${BASH_SOURCE[0]}"
while [ -L "$SELF" ]; do
    _dir="$(cd -P "$(dirname "$SELF")" && pwd)"
    SELF="$(readlink "$SELF")"
    case "$SELF" in /*) ;; *) SELF="$_dir/$SELF" ;; esac
done
SCRIPT_DIR="$(cd -P "$(dirname "$SELF")" && pwd)"
CONSTITUTION_ROOT="$(cd -P "$SCRIPT_DIR/../.." && pwd)"

die() { printf 'release: %s\n' "$2" >&2; exit "${1:-1}"; }
say() { [ "${QUIET:-0}" -eq 1 ] || printf '  %s\n' "$*"; }
log() { printf '\n=== %s\n' "$*"; }

# ---------------------------------------------------------------- flags
DO_IT=0; WANT_REAL=0; WITH_RETEST=0; PUBLISH=1; ALLOW_DIRTY=0; QUIET=0; CLASS="prerelease"; TAG=""
PUBLISH_ONLY=0; PLATFORMS="all"; CONF=""

while [ $# -gt 0 ]; do
    case "$1" in
        --yes|-y)       DO_IT=1; WANT_REAL=1 ;;
        --release)      WANT_REAL=1 ;;
        --dry-run)      DO_IT=0; WANT_REAL=0 ;;
        --with-retest)  WITH_RETEST=1 ;;
        --production)   CLASS="release" ;;
        --prerelease)   CLASS="prerelease" ;;
        --no-publish)   PUBLISH=0 ;;
        --publish-only) PUBLISH_ONLY=1 ;;
        --allow-dirty)  ALLOW_DIRTY=1 ;;
        --quiet)        QUIET=1 ;;
        --tag)          shift; TAG="${1:?--tag needs a value}" ;;
        --platforms)    shift; PLATFORMS="${1:?--platforms needs a value}" ;;
        --conf)         shift; CONF="${1:?--conf needs a value}" ;;
        -h|--help)      sed -n '2,40p' "$SELF" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)              die 2 "unknown argument '$1' (try --help)" ;;
    esac
    shift
done

# ---------------------------------------------------------------- project identity
PROJECT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || die 2 "not inside a git work tree — run this from the project you want to release"
PROJECT_ROOT="$(cd -P "$PROJECT_ROOT" && pwd)"
PROJECT_NAME="$(basename "$PROJECT_ROOT")"
IS_CONSTITUTION=0
[ "$PROJECT_ROOT" = "$(cd -P "$CONSTITUTION_ROOT" 2>/dev/null && pwd)" ] && IS_CONSTITUTION=1

PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic"
if [ "$PLATFORMS" != "all" ]; then
    for want in $PLATFORMS; do
        case " $PLATFORM_SET " in *" $want "*) ;; *) die 2 "unknown platform '$want' (known: $PLATFORM_SET, or 'all')" ;; esac
    done
fi
want_platform() {
    [ "$PLATFORMS" = "all" ] && return 0
    case " $PLATFORMS " in *" $1 "*) return 0 ;; esac
    return 1
}

# ---------------------------------------------------------------- configuration (data, not code)
# Order: --conf FILE, then <project>/config/release.conf, then derivation from the git remotes.
CONF_FILE="$CONF"
[ -z "$CONF_FILE" ] && [ -f "$PROJECT_ROOT/config/release.conf" ] && CONF_FILE="$PROJECT_ROOT/config/release.conf"
TAG_PREFIX=""; CHANGELOG_REL="CHANGELOG.md"; declare -a CONF_TARGETS=()
if [ -n "$CONF_FILE" ]; then
    [ -r "$CONF_FILE" ] || die 2 "config file '$CONF_FILE' is not readable"
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%%#*}"; line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
        [ -z "$line" ] && continue
        key="${line%%=*}"; val="${line#*=}"
        key="$(printf '%s' "$key" | tr -d '[:space:]')"
        val="$(printf '%s' "$val" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
        case "$key" in
            TAG_PREFIX) TAG_PREFIX="$val" ;;
            CHANGELOG)  CHANGELOG_REL="$val" ;;
            TARGET)     CONF_TARGETS+=("$val") ;;
            "")         ;;
            *)          die 2 "config '$CONF_FILE': unknown key '$key' (known: TAG_PREFIX, CHANGELOG, TARGET)" ;;
        esac
    done <"$CONF_FILE"
fi

# ---------------------------------------------------------------- tag derivation (§11.4.151)
# The search MUST be scoped by the prefix. Sorting every tag in the repository puts an unrelated `v1.0.0`
# above `helixconstitution-v73.5`, and stripping a prefix that does not match leaves the version intact,
# which then bumps into nonsense (`v0.0.1`). Both are fixed by scoping first and validating the remainder.
if [ -z "$TAG_PREFIX" ]; then
    # no config: take the newest version-looking tag by COMMIT DATE and derive its prefix from it
    newest="$(git for-each-ref --sort=-creatordate --format='%(refname:short)' refs/tags 2>/dev/null               | grep -E 'v[0-9]+\.[0-9]+' | head -1)"
    [ -n "$newest" ] || die 2 "no version tag (v<major>.<minor>) exists — cannot derive the next version; create one or pass --tag"
    TAG_PREFIX="$(printf '%s' "$newest" | sed -E 's/(.*v)[0-9][0-9.]*$/\1/')"
fi
[ -n "$TAG_PREFIX" ] || die 2 "no TAG_PREFIX could be derived — set TAG_PREFIX in the release config"
CUR_TAG="$(git tag -l "${TAG_PREFIX}[0-9]*" --sort=-v:refname 2>/dev/null | head -1)"
[ -n "$CUR_TAG" ] || die 2 "no tag matches prefix '${TAG_PREFIX}<version>' — cannot derive the next version"
CUR_VER="${CUR_TAG#"$TAG_PREFIX"}"
case "$CUR_VER" in
    ''|*[!0-9.]*) die 2 "tag '$CUR_TAG' does not carry the prefix '$TAG_PREFIX<version>' — refusing to guess a version" ;;
esac

# decimal carry: every position right of the first is a single digit; 9 carries left (§11.4.151)
bump_version() {
    printf '%s' "$1" | awk -F. '
        { n=NF; for(i=1;i<=n;i++) d[i]=$i+0
          i=n; d[i]++
          while (i>1 && d[i]>=10) { d[i]=0; i--; d[i]++ }
          out=d[1]; for(j=2;j<=n;j++) out=out "." d[j]
          printf "%s", out }'
}
NEXT_VER="$(bump_version "$CUR_VER")"
[ -n "$NEXT_VER" ] || die 2 "could not compute the next version from '$CUR_VER'"
NEXT_TAG="$TAG_PREFIX$NEXT_VER"

if [ "$PUBLISH_ONLY" -eq 1 ]; then
    [ -n "$TAG" ] || TAG="$CUR_TAG"
    git rev-parse -q --verify "refs/tags/$TAG" >/dev/null \
        || die 2 "--publish-only needs an EXISTING tag; '$TAG' does not exist locally"
    say "publish-only: re-publishing existing tag $TAG (no commit, no new tag, no handover)"
else
    [ -z "$TAG" ] && TAG="$NEXT_TAG"
    git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die 1 "tag $TAG already exists — refusing to reuse a version (§11.4.151)"
fi

# ---------------------------------------------------------------- targets
# Either the config's explicit TARGET rows, or derived from the git remotes. A short name maps to the
# platform API that actually serves it; only hosts we support are derived, and anything else is reported
# as an unmapped remote rather than silently dropped.
declare -a T_PLAT=() T_BASE=() T_SLOT=() T_VAR=()
add_target() { # platform base slot tokenvar
    local p="$1" b="$2" s="$3" v="$4" i
    for i in "${!T_SLOT[@]}"; do
        [ "${T_PLAT[$i]}" = "$p" ] && [ "${T_SLOT[$i]}" = "$s" ] && return 0
    done
    T_PLAT+=("$p"); T_BASE+=("$b"); T_SLOT+=("$s"); T_VAR+=("$v")
}
url_host_slot() { # push-url -> "host<TAB>owner/repo" (empty when unparseable)
    local u="$1"
    u="${u%.git}"
    u="${u#ssh://}"; u="${u#git://}"; u="${u#https://}"; u="${u#http://}"
    u="${u#*@}"
    local host rest
    host="${u%%[:/]*}"
    rest="${u#"$host"}"                          # everything after the host
    # strip the separator: '_/'_ for a URL path, ':' for scp-style git@host:owner/repo, ':port/' for ssh
    rest="$(printf '%s' "$rest" | sed -E 's/^(:[0-9]+)?[:\/]//')" 
    host="${host%%:*}"
    case "$host" in ""|/*) return 0 ;; esac
    printf '%s\t%s' "$host" "$rest"
}

derive_from_remotes() {
    local url host slot i
    while IFS= read -r url; do
        [ -n "$url" ] || continue
        host=""; slot=""
        IFS=$'\t' read -r host slot <<<"$(url_host_slot "$url")"
        [ -n "$host" ] && [ -n "$slot" ] || continue
        case "$host" in
            github.com)          add_target github    "https://api.github.com"  "$slot" GITHUB_TOKEN_PR_WRITE ;;
            gitlab.com)          add_target gitlab    "https://gitlab.com"      "$slot" GITLAB_TOKEN ;;
            codeberg.org)        add_target codeberg  "https://codeberg.org"    "$slot" CODEBERG_GITEA_TOKEN ;;
            git.m3w.org)         add_target m3w       "https://git.m3w.org"     "$slot" M3W_GITEA_TOKEN ;;
            gitflic.ru)          add_target gitflic   "https://api.gitflic.ru"  "$slot" GITFLIC_TOKEN ;;
            gitverse.ru)         add_target gitverse  "https://api.gitverse.ru" "$slot" GITVERSE_TOKEN ;;
            *)                   say "remote not a release platform: $host ($slot)" ;;
        esac
    done < <(git remote -v 2>/dev/null | awk '$3=="(push)"{print $2}' | sort -u)
}

if [ "${#CONF_TARGETS[@]}" -gt 0 ]; then
    for row in "${CONF_TARGETS[@]}"; do
        IFS='|' read -r p b s v <<<"$row"
        case " $PLATFORM_SET " in *" $p "*) ;; *) die 2 "config TARGET has unknown platform '$p'" ;; esac
        [ -n "$s" ] || die 2 "config TARGET for '$p' has no owner/repo slot"
        [ -n "$v" ] || v="$(case "$p" in
            github) echo GITHUB_TOKEN_PR_WRITE ;; gitlab) echo GITLAB_TOKEN ;;
            codeberg) echo CODEBERG_GITEA_TOKEN ;; m3w) echo M3W_GITEA_TOKEN ;;
            gitflic) echo GITFLIC_TOKEN ;; gitverse) echo GITVERSE_TOKEN ;; esac)"
        add_target "$p" "${b:-}" "$s" "$v"
    done
else
    derive_from_remotes
fi
[ "${#T_SLOT[@]}" -gt 0 ] || die 2 "no release targets: no config TARGET rows and no remotes on a supported platform"

# ---------------------------------------------------------------- tokens (§11.4.10 — names only)
if [ -f "$HOME/api_keys.sh" ]; then
    set -a; . "$HOME/api_keys.sh" >/dev/null 2>&1 || true; set +a
    say "tokens sourced from ~/api_keys.sh by name"
else
    say "~/api_keys.sh absent — platform publishing will report SKIP"
fi
tok_state() { # varname -> present|absent
    local v="$1"
    if [ -n "${!v:-}" ]; then echo present; else echo absent; fi
}

# ---------------------------------------------------------------- phase 1: preflight
log "1/8 PREFLIGHT"
say "project:     $PROJECT_NAME ($PROJECT_ROOT)"
say "constitution: $([ "$IS_CONSTITUTION" -eq 1 ] && echo 'this project IS the Constitution' || echo "$CONSTITUTION_ROOT")"
say "current tag: $CUR_TAG"
say "next tag:    $NEXT_TAG"
say "release tag: $TAG ($CLASS)"
[ -n "$CONF_FILE" ] && say "config:      $CONF_FILE" || say "config:      none — targets derived from the git remotes"
say "distinct repository URLs: $(printf '%s\n' "${T_SLOT[@]}" | sort -u | wc -l | tr -d ' ')"
for v in $(printf '%s\n' "${T_VAR[@]}" | sort -u); do say "token $v: $(tok_state "$v")"; done
say "platform filter: ${PLATFORMS}"
for i in "${!T_SLOT[@]}"; do say "target: ${T_PLAT[$i]} ${T_SLOT[$i]}"; done
for tool in git curl python3; do command -v "$tool" >/dev/null || die 2 "required tool missing: $tool"; done
command -v gh >/dev/null || say "note: gh absent — GitHub publishing falls back to the REST API"
command -v glab >/dev/null || say "note: glab absent — GitLab publishing uses the REST API"

if [ "$DO_IT" -eq 0 ]; then
    say "DRY RUN — nothing will be committed, tagged or published"
fi

# ---------------------------------------------------------------- confirmation
# A release is irreversible in the ways that matter (a pushed tag, a public release). List exactly what
# will happen and require an explicit yes, read from the terminal so it still works when stdin is piped.
confirm_release() {
    [ "$DO_IT" -eq 1 ] && return 0          # --yes already granted consent
    [ "$WANT_REAL" -eq 1 ] || return 0      # a dry run never prompts
    {
        printf '\n  Release %s (%s) from %s\n' "$TAG" "$CLASS" "$PROJECT_NAME"
        printf '  Platforms and repositories:\n'
        for i in "${!T_SLOT[@]}"; do
            want_platform "${T_PLAT[$i]}" || continue
            printf '    - %-9s %s\n' "${T_PLAT[$i]}" "${T_SLOT[$i]}"
        done
        printf '  This will commit, push to every upstream, tag, and publish.\n'
    } >&2
    if [ "$PUBLISH_ONLY" -eq 1 ]; then printf '  Mode: PUBLISH ONLY (no commit, no new tag).\n' >&2; fi
    local reply=""
    # /dev/tty is REPORTED readable even with no controlling terminal; the failure only surfaces at read
    # time. Allocate the fd explicitly so "no terminal" is detected before asking, and so the message
    # tells the operator the fix instead of blaming them for aborting (§11.4.6 — never a misleading cause).
    if [ -t 0 ]; then
        read -r -p '  Proceed? [y/N] ' reply || reply=""
    else
        if ! { exec 3<>/dev/tty; } 2>/dev/null; then
            die 2 "no terminal to confirm on — re-run with --yes (or -y) to release without a prompt"
        fi
        if ! read -r -p '  Proceed? [y/N] ' reply <&3; then reply=""; fi
        exec 3>&-
    fi
    case "$reply" in
        y|Y|yes|YES) DO_IT=1 ;;
        "") die 2 "no answer on the confirmation prompt — nothing was changed; re-run with --yes to release" ;;
        *) die 1 "aborted by the operator — nothing was changed" ;;
    esac
}

# ---------------------------------------------------------------- publisher helpers
PLAT_ORDER=(); PLAT_RESULT=()
rec() { # platform status detail
    PLAT_ORDER+=("$1"); PLAT_RESULT+=("$2|$3")
    printf '  %s: %s %s\n' "$1" "$2" "$3"
}
NOTES=""
make_notes() { # build the release notes body
    NOTES="/tmp/release_notes_${TAG//\//_}.md"
    printf '%s (%s) — released %s\n\n' "$TAG" "$CLASS" "$(date -u +%Y-%m-%d)" >"$NOTES"
    local clog="$PROJECT_ROOT/$CHANGELOG_REL"
    if [ -f "$clog" ]; then
        python3 - "$clog" "$TAG" >>"$NOTES" <<'PY' 2>/dev/null || true
import re, sys
path, tag = sys.argv[1], sys.argv[2]
text = open(path, encoding='utf-8', errors='replace').read()
lines = text.splitlines()
start = None
for i, ln in enumerate(lines):
    if ln.startswith('## ') and (tag in ln or ln.startswith('## Unreleased')):
        start = i; break
if start is None:
    print('_No changelog section found for this tag._'); raise SystemExit
end = len(lines)
for j in range(start + 1, len(lines)):
    if lines[j].startswith('## '):
        end = j; break
print('\n'.join(lines[start:end]).strip())
PY
    else
        local prev; prev="$(git tag --sort=-v:refname | sed -n '2p')"
        printf '### Changes\n\n' >>"$NOTES"
        if [ -n "$prev" ]; then git log --pretty='- %s' "$prev..HEAD" >>"$NOTES" 2>/dev/null || true
        else git log --pretty='- %s' -20 >>"$NOTES" 2>/dev/null || true; fi
    fi
    [ -s "$NOTES" ] || die 1 "release notes are empty — refusing to publish a blank release"
}

# ---------------------------------------------------------------- GitHub (gh, then REST fallback)
publish_github() { # slot
    local slot="$1" tok used_gh=0
    tok="${GITHUB_TOKEN_PR_WRITE:-${GITHUB_TOKEN:-}}"
    [ -n "$tok" ] || { rec "github:$slot" SKIP "GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        if command -v gh >/dev/null; then
            if GH_TOKEN="$tok" gh release create "$TAG" --repo "$slot" --title "$TAG" \
                   --notes-file "$NOTES" $( [ "$CLASS" = prerelease ] && printf '%s' '--prerelease' ) \
                   >/tmp/gh_release.log 2>&1; then
                rec "github:$slot" PASS "(gh)"; return
            fi
            used_gh=1
        fi
        # REST fallback — same act, same result, no CLI dependency (§11.4.27 no-fake: it is the real API)
        local code body
        body="$(python3 - "$TAG" "$NOTES" "$CLASS" <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
print(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease', "draft": False}))
PY
)"
        code="$(printf '%s' "$body" | curl -sS -o /tmp/gh_rest.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.github+json' \
            -H 'Content-Type: application/json' --data-binary @- \
            "https://api.github.com/repos/$slot/releases")"
        case "$code" in
            201|200) rec "github:$slot" PASS "(REST)" ;;
            422|409) if grep -qi 'already_exists' /tmp/gh_rest.json; then
                         rec "github:$slot" SKIP "already exists (HTTP $code) — idempotent re-run"
                     else
                         rec "github:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gh_rest.json | tr -d '\n')"
                     fi ;;
            401|403) rec "github:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gh_rest.json | tr -d '\n')" ;;
            *)       rec "github:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gh_rest.json | tr -d '\n')" ;;
        esac
        [ "$used_gh" -eq 1 ] && say "(gh failed; used the REST fallback)"
    else
        say "[dry-run] gh release create $TAG --repo $slot (GH_TOKEN=***)  [REST fallback available]"
    fi
}

# ---------------------------------------------------------------- GitLab (glab, then REST fallback)
publish_gitlab() { # slot (group/project, encoded here)
    local slot="$1" tok enc
    tok="${GITLAB_TOKEN:-}"
    [ -n "$tok" ] || { rec "gitlab:$slot" SKIP "GITLAB_TOKEN absent"; return; }
    enc="$(printf '%s' "$slot" | sed 's|/|%2F|g')"
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        local code
        python3 - "$TAG" "$NOTES" "$CLASS" >/tmp/gl_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
print(json.dumps({"name": tag, "tag_name": tag, "description": open(notes).read()}))
PY
        code="$(curl -sS -o /tmp/gl_resp.json -w '%{http_code}' -X POST \
            -H "PRIVATE-TOKEN: $tok" -H 'Content-Type: application/json' \
            --data-binary @/tmp/gl_payload.json \
            "https://gitlab.com/api/v4/projects/$enc/releases")"
        case "$code" in
            201|200) rec "gitlab:$slot" PASS "(HTTP $code)" ;;
            409)     rec "gitlab:$slot" SKIP "already exists (409)" ;;
            400)     if grep -qi 'already exists' /tmp/gl_resp.json; then
                         rec "gitlab:$slot" SKIP "already exists (400)"
                     else
                         rec "gitlab:$slot" FAIL "HTTP 400: $(head -c 160 /tmp/gl_resp.json | tr -d '\n')"
                     fi ;;
            *)       rec "gitlab:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gl_resp.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://gitlab.com/api/v4/projects/$enc/releases (PRIVATE-TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- Gitea-family (codeberg, m3w)
publish_gitea() { # name base slot tokenvar
    local name="$1" base="$2" slot="$3" var="$4"
    local tok; tok="$(eval printf '%s' "\${$var:-}")"
    [ -n "$tok" ] || { rec "$name" SKIP "$var absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >/tmp/gitea_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
print(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o /tmp/gitea_resp.json -w '%{http_code}' -X POST \
            -H "Authorization: token $tok" -H 'Content-Type: application/json' \
            --data-binary @/tmp/gitea_payload.json "$base/api/v1/repos/$slot/releases")"
        case "$code" in
            201|200) rec "$name" PASS "(HTTP $code)" ;;
            409)     rec "$name" SKIP "already exists (409)" ;;
            403)     rec "$name" FAIL "HTTP 403: $(head -c 160 /tmp/gitea_resp.json | tr -d '\n')" ;;
            *)       rec "$name" FAIL "HTTP $code: $(head -c 160 /tmp/gitea_resp.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST $base/api/v1/repos/$slot/releases ($var=***)"
    fi
}

# ---------------------------------------------------------------- GitFlic (measured 2026-12-04)
# api.gitflic.ru · `Authorization: token <t>` (Bearer is rejected 403) · no /api/v1 prefix ·
# POST /project/{owner}/{project}/release with {title,tagName,description,preRelease}.
# The title is length-capped (422 error.release.title.length at 48 chars) -> the tag is the title.
# A missing required field returns 500 NotReadablePropertyException instead of 400.
publish_gitflic() { # slot owner/project
    local slot="$1"
    [ -n "${GITFLIC_TOKEN:-}" ] || { rec "gitflic:$slot" SKIP "GITFLIC_TOKEN absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >/tmp/gitflic_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
json.dump({"title": tag, "tagName": tag, "description": open(notes).read(),
           "preRelease": cls == 'prerelease'}, open('/tmp/gitflic_payload.json', 'w'))
PY
        local code
        code="$(curl -sS -o /tmp/gitflic_release.json -w '%{http_code}' -X POST \
            -H "Authorization: token $GITFLIC_TOKEN" -H 'Content-Type: application/json' \
            --data-binary @/tmp/gitflic_payload.json \
            "https://api.gitflic.ru/project/$slot/release")"
        case "$code" in
            200|201) rec "gitflic:$slot" PASS "(HTTP $code)" ;;
            422|409|500) if grep -qi 'already\|exist\|duplicate' /tmp/gitflic_release.json; then
                             rec "gitflic:$slot" SKIP "already exists (HTTP $code)"
                         else
                             rec "gitflic:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gitflic_release.json | tr -d '\n')"
                         fi ;;
            403) rec "gitflic:$slot" FAIL "HTTP 403 (token rejected: the service expects 'Authorization: token <t>')" ;;
            *)   rec "gitflic:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gitflic_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://api.gitflic.ru/project/$slot/release (GITFLIC_TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- GitVerse (GitHub-compatible API)
# api.gitverse.ru · Authorization: Bearer · POST /repos/{owner}/{repo}/releases · no /api/v1 prefix.
# Measured 2026-12-04: the gateway answers 415 UNSUPPORTED_MEDIA_TYPE to every request from this host
# regardless of credentials — a gateway refusal, not a token problem — so the call is implemented to the
# contract and the real answer is reported verbatim.
publish_gitverse() { # slot owner/repo
    local slot="$1"
    [ -n "${GITVERSE_TOKEN:-}" ] || { rec "gitverse:$slot" SKIP "GITVERSE_TOKEN absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >/tmp/gitverse_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
print(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o /tmp/gitverse_release.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $GITVERSE_TOKEN" -H 'Accept: application/json' \
            -H 'Content-Type: application/json' --data-binary @/tmp/gitverse_payload.json \
            "https://api.gitverse.ru/repos/$slot/releases")"
        case "$code" in
            200|201) rec "gitverse:$slot" PASS "(HTTP $code)" ;;
            409|422) rec "gitverse:$slot" SKIP "already exists (HTTP $code)" ;;
            415) rec "gitverse:$slot" FAIL "HTTP 415 UNSUPPORTED_MEDIA_TYPE — the API gateway refuses this host for every request shape (not a token problem); see docs/scripts/release_all.md" ;;
            401|403) rec "gitverse:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gitverse_release.json | tr -d '\n')" ;;
            *) rec "gitverse:$slot" FAIL "HTTP $code: $(head -c 160 /tmp/gitverse_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://api.gitverse.ru/repos/$slot/releases (GITVERSE_TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- phase 2..6 (skipped by --publish-only)
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    log "2/8..6/8 COMMIT/PREPARE/VALIDATE/TAG — SKIPPED (--publish-only)"
else
    confirm_release

    log "2/8 COMMIT pending work"
    if [ "$DO_IT" -eq 1 ]; then
        if [ -n "$(git status --porcelain)" ]; then
            git add -A || die 1 "git add failed"
            git commit -q -m "chore(release): pre-release commit for $TAG" || die 1 "git commit failed"
            say "committed pending work"
        else
            say "tree already clean — nothing to commit"
        fi
    else
        say "[dry-run] would commit pending work"
    fi

    log "3/8 PREPARE release artifacts"
    prep_step() { # label command...
        local label="$1"; shift
        if [ "$DO_IT" -eq 1 ]; then
            if "$@" >/tmp/prep_step.log 2>&1; then say "$label: ok"
            else say "$label: WARNING ($(tail -1 /tmp/prep_step.log 2>/dev/null))"; fi
        else
            say "[dry-run] $label"
        fi
    }
    # Every preparation step is gated on the script existing, so this works in ANY project: a project
    # without the Constitution's tooling simply skips the steps it does not have (§11.4.96 latent binding).
    if [ -f "$PROJECT_ROOT/$CHANGELOG_REL" ]; then
        if [ "$DO_IT" -eq 1 ]; then
            python3 - "$PROJECT_ROOT/$CHANGELOG_REL" "$TAG" "$CLASS" "$NEXT_TAG" "$(date -u +%Y-%m-%d)" <<'PY' || say "CHANGELOG promotion: WARNING"
import sys
path, tag, cls, nxt, today = sys.argv[1:6]
lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
label = 'PROVISIONAL pre-release' if cls == 'prerelease' else 'release'
want = f"## {tag} — {today} — {label}"
out, promoted = [], False
for ln in lines:
    if ln.startswith('## Unreleased') and not promoted:
        out.append(want); promoted = True
    elif not ln.startswith('## Unreleased'):
        out.append(ln)
if not promoted:
    out.insert(1, ''); out.insert(2, want)
while out and out[-1] == '': out.pop()
out += ['', f"## Unreleased — {today} — development toward {nxt}", '']
open(path, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
PY
            say "CHANGELOG promoted to '$TAG'"
        else
            say "[dry-run] promote CHANGELOG entry for $TAG"
        fi
    else
        say "no $CHANGELOG_REL — release notes will be derived from git log"
    fi
    [ -x "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" ] && prep_step "issues/fixed summaries" bash "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" || true
    [ -x "$PROJECT_ROOT/scripts/testing/update_readme_doc_links.sh" ] && prep_step "README doc links" bash "$PROJECT_ROOT/scripts/testing/update_readme_doc_links.sh" || true
    [ -x "$PROJECT_ROOT/scripts/badges/compute_badges.sh" ] && prep_step "README badges" bash "$PROJECT_ROOT/scripts/badges/compute_badges.sh" --write || true
    [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ] && prep_step "suite manifest" bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --generate-manifest --write || true
    if [ -d "$PROJECT_ROOT/docs/scripts" ] && [ -f "$PROJECT_ROOT/scripts/doc_revision_bump.sh" ]; then
        for doc in "$PROJECT_ROOT"/docs/scripts/*.md; do
            [ -f "$doc" ] || continue
            prep_step "revision header $(basename "$doc")" bash "$PROJECT_ROOT/scripts/doc_revision_bump.sh" "$doc"
        done
    fi

    log "4/8 VALIDATE"
    validate_fail=0
    if [ "$DO_IT" -eq 1 ]; then
        if [ -x "$PROJECT_ROOT/scripts/badges/compute_badges.sh" ]; then
            bash "$PROJECT_ROOT/scripts/badges/compute_badges.sh" --check >/tmp/val_badges.log 2>&1 \
                && say "badges: ok" || { say "badges: FAILED"; validate_fail=1; }
        fi
        if [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --verify-manifest >/tmp/val_manifest.log 2>&1 \
                && say "suite manifest: ok" || { say "suite manifest: FAILED"; validate_fail=1; }
        fi
        if [ "$WITH_RETEST" -eq 1 ] && [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            say "heavy retest (§11.4.40) — this takes hours"
            bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --include-heavy >/tmp/val_retest.log 2>&1 \
                && say "full retest: ok" || { say "full retest: FAILED"; validate_fail=1; }
        fi
        [ "$validate_fail" -eq 0 ] || die 1 "validation failed — refusing to tag (see /tmp/val_*.log)"
    else
        say "[dry-run] badge --check, manifest --verify$( [ "$WITH_RETEST" -eq 1 ] && printf ', heavy retest' )"
    fi

    log "5/8 COMMIT + PUSH the prepared release"
    if [ "$DO_IT" -eq 1 ]; then
        if [ -n "$(git status --porcelain)" ]; then
            git add -A && git commit -q -m "chore(release): $TAG" || die 1 "release commit failed"
        fi
    fi
    if [ -x "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" ]; then
        if [ "$DO_IT" -eq 1 ]; then
            bash "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" --repo "$PROJECT_ROOT" \
                --sha "$(git rev-parse HEAD)" --branch "$(git rev-parse --abbrev-ref HEAD)" --apply \
                >/tmp/push1.log 2>&1 && say "pushed to every upstream" \
                || die 1 "push failed — see /tmp/push1.log (a release whose commits are not on every upstream is not released, §11.4.299)"
        else
            say "[dry-run] push_all_upstreams.sh --apply"
        fi
    else
        if [ "$DO_IT" -eq 1 ]; then
            git push --all >/dev/null 2>&1 || say "WARNING: plain push failed; verify upstreams manually"
        else
            say "[dry-run] git push --all"
        fi
    fi

    log "6/8 TAG $TAG"
    if [ "$DO_IT" -eq 1 ]; then
        [ "$ALLOW_DIRTY" -eq 1 ] || [ -z "$(git status --porcelain)" ] \
            || die 1 "tree is dirty at tag time — commit or pass --allow-dirty"
        if [ -x "$PROJECT_ROOT/scripts/release/tag_and_release.sh" ]; then
            bash "$PROJECT_ROOT/scripts/release/tag_and_release.sh" --tag "$TAG" --yes \
                || die 1 "tagging failed — see the tagger output above"
        else
            git tag -a "$TAG" -m "$TAG" || die 1 "git tag failed"
            git push origin "refs/tags/$TAG" || say "WARNING: could not push the tag to origin"
        fi
        say "tagged $TAG"
    else
        say "[dry-run] git tag -a $TAG -m '$TAG' && push the tag to every upstream"
    fi
fi

log "7/8 PUBLISH platform releases"
if [ "$PUBLISH" -eq 1 ]; then
    for i in "${!T_SLOT[@]}"; do
        want_platform "${T_PLAT[$i]}" || continue
        case "${T_PLAT[$i]}" in
            github)   publish_github   "${T_SLOT[$i]}" ;;
            gitlab)   publish_gitlab   "${T_SLOT[$i]}" ;;
            codeberg) publish_gitea    codeberg "https://codeberg.org" "${T_SLOT[$i]}" CODEBERG_GITEA_TOKEN ;;
            m3w)      publish_gitea    m3w      "https://git.m3w.org"  "${T_SLOT[$i]}" M3W_GITEA_TOKEN ;;
            gitflic)  publish_gitflic  "${T_SLOT[$i]}" ;;
            gitverse) publish_gitverse "${T_SLOT[$i]}" ;;
        esac
    done
else
    say "publishing disabled (--no-publish)"
fi

# ---------------------------------------------------------------- phase 8: handover
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    log "8/8 HANDOVER — SKIPPED (--publish-only)"
else
    log "8/8 HANDOVER — open the next development cycle"
    NEXT2="$NEXT_TAG"
    if [ "$DO_IT" -eq 1 ] && [ -f "$PROJECT_ROOT/$CHANGELOG_REL" ]; then
        if grep -q "^## Unreleased" "$PROJECT_ROOT/$CHANGELOG_REL" 2>/dev/null; then
            say "next cycle heading already present"
        else
            python3 - "$PROJECT_ROOT/$CHANGELOG_REL" "$NEXT2" "$(date -u +%Y-%m-%d)" <<'PY' || say "handover: WARNING"
import sys
path, nxt, today = sys.argv[1:4]
lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
lines.insert(1, '')
lines.insert(2, f"## Unreleased — {today} — development toward {nxt}")
open(path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
        fi
        git add "$PROJECT_ROOT/$CHANGELOG_REL" 2>/dev/null || true
        git commit -q -m "docs(changelog): open the $NEXT2 cycle" 2>/dev/null || say "nothing to commit for the handover"
        if [ -x "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" ]; then
            bash "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" --repo "$PROJECT_ROOT" \
                --sha "$(git rev-parse HEAD)" --branch "$(git rev-parse --abbrev-ref HEAD)" --apply \
                >/tmp/push2.log 2>&1 && say "handover pushed to every upstream" \
                || say "WARNING: handover push incomplete — see /tmp/push2.log"
        fi
    else
        say "[dry-run] open the $NEXT2 cycle and push it"
    fi
fi

# ---------------------------------------------------------------- report
mkdir -p "$PROJECT_ROOT/docs/qa/releases" 2>/dev/null || true
REPORT="$PROJECT_ROOT/docs/qa/releases/${TAG}.md"
npass=0; nskip=0; nfail=0
for r in "${PLAT_RESULT[@]:-}"; do
    case "${r%%|*}" in PASS) npass=$((npass+1)) ;; SKIP) nskip=$((nskip+1)) ;; FAIL) nfail=$((nfail+1)) ;; esac
done
if [ "$DO_IT" -eq 1 ]; then
    {
        printf '# Release %s\n\n' "$TAG"
        printf -- '- project: `%s`\n' "$PROJECT_NAME"
        printf -- '- class: `%s`\n' "$CLASS"
        printf -- '- released: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        printf -- '- commit: `%s`\n\n' "$(git rev-parse HEAD)"
        printf '## Platforms\n\n| target | result | detail |\n|---|---|---|\n'
        i=0
        while [ "$i" -lt "${#PLAT_ORDER[@]}" ]; do
            printf '| %s | %s | %s |\n' "${PLAT_ORDER[$i]}" "${PLAT_RESULT[$i]%%|*}" "${PLAT_RESULT[$i]#*|}"
            i=$((i+1))
        done
        printf '\n## Next candidate\n\n`%s`%s\n' "${NEXT2:-n/a}" "$( [ -n "${NEXT2:-}" ] && echo ' (opened in this run)' || echo ' (not opened: --publish-only)' )"
    } >"$REPORT"
fi

printf '\n  published: %d   skipped: %d   failures: %d\n' "$npass" "$nskip" "$nfail"
[ "$DO_IT" -eq 1 ] && printf '  evidence:  %s\n' "$REPORT"
if [ "$DO_IT" -eq 0 ]; then
    printf '\nDRY RUN — nothing was committed, tagged or published. Re-run with --yes to release.\n'
    exit 0
fi
if [ "$nfail" -eq 0 ]; then
    printf '\nRELEASE COMPLETE — %s\n' "$TAG"; exit 0
fi
printf '\nRELEASE PARTIAL — %s is tagged and pushed; %d platform(s) failed.\n' "$TAG" "$nfail"
exit 1
