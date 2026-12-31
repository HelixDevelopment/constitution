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
#             --with-retest     run the heavy full-suite retest as the validation gate (§11.4.40); on
#                               success it RECORDS that evidence for this exact tree, which is one of
#                               the two prerequisites of a --production label
#             --production      label the release a FULL release. This is a CLAIM and it is GATED: the
#                               engine refuses it unless this tree carries BOTH a §11.4.40 retest record
#                               (docs/qa/release-evidence/retest-latest.json, naming the retested COMMIT;
#                               written by --with-retest, or by --record-retest-evidence from a finished log)
#                               on success) AND a human §11.4.185 manual-QA record
#                               (docs/qa/release-evidence/manual-qa-latest.confirmed, human-written; it must be
#                               non-empty, name a commit, and carry a real reviewer and what).
#                               Absence blocks
#                               exactly as a FAIL does (§11.4.236). A --production run never writes the QA
#                               record; the only writer is --confirm-manual-qa below (after the tag).
#             --prerelease      label the release a provisional pre-release (default, and the honest
#                               label whenever the retest or the manual QA is not recorded)
#             --qa-after-tag    (only with --production) operator decision 2026-12-20: cut the production tag
#                               BEFORE the human manual-QA record. The §11.4.40 retest record, the §11.4.236
#                               readiness verdict (badges, suite manifest, independent-review digests), a
#                               well-formed huge-blocker register with no open row
#                               (docs/qa/release-evidence/huge_blockers.tsv; an empty file is refused) and
#                               upstream parity are all still REQUIRED; only the human record is deferred, and
#                               the changelog, tag message, notes and report say
#                               "manual QA: PENDING (post-tag confirmation)". It is refused with --publish-only
#                               (which runs none of those seams) and while an EARLIER production tag carrying
#                               that label has no manual-qa-<tag>.confirmed. Each run writes an owed-confirmation
#                               item file (placeholder id CON-PENDING-MANUAL-QA-<tag>) into the release commit.
#             --confirm-manual-qa TAG --reviewer ID --what TEXT [--findings TEXT]
#                               the post-tag step: after a human confirmed QA on TAG, records it in
#                               docs/qa/release-evidence/ (per-tag + latest). Needs a terminal and an
#                               interactive yes; writes files only, never commits, pushes or tags. The
#                               guard proves that a terminal answered, NOT who sat at it: the record says so
#                               (independence: unverified, engine-written: yes). The release gates do NOT accept
#                               such a record until docs/qa/release-evidence/engine-written-qa-approval.txt
#                               exists (operator approval, §11.4.66: PENDING). Exit codes: 0 recorded;
#                               1 answer was not yes, or the record already exists; 2 usage, unknown or
#                               unusable tag, or no terminal / no answer.
#             --no-publish      skip platform releases (commit + tag + handover only)
#             --platforms "<p> ...|all"  where <p> ∈ github gitlab codeberg m3w gitverse gitflic
#                               bitbucket azuredevops codecommit gitee      (default: all)
#                               Only the platforms the project CONFIGURES are used; a configured
#                               platform whose token is absent is reported SKIP, never an error.
#                               A GitHub target resolves its credential from GITHUB_TOKEN_PR_WRITE, then
#                               GITHUB_TOKEN, then GH_TOKEN — any of the three, in that order, and the
#                               SKIP reason names all three plus the credential TYPES that satisfy it
#                               (see GITHUB_CRED_HINT). A custom variable a config TARGET names is used
#                               alone, never widened to those three.
#             --publish-only    publish an EXISTING tag; no commit, no new tag, no handover
#             --allow-dirty     permit a still-dirty tree at tag time. Rarely needed: phase 5 commits
#                               everything first, so this only covers changes a hook or generator makes
#                               AFTER that commit. It is NOT a way to protect uncommitted work.
#             --conf FILE       read target/tag configuration from FILE
#             --quiet           suppress per-step detail (errors and the summary always print)
#             -h | --help       this text
#
# Inputs:   the git work tree of the project it is invoked in; an optional config/release.conf;
#           ~/api_keys.sh (tokens read by VARIABLE NAME only, never printed)
# Outputs:  one PASS/SKIP/UNCONFIRMED/FAIL line per platform, then the run summary
#             PASS         the release was created AND read back: present at the tag, tag matches, not a draft,
#                          body present and the length sent, pre-release flag as the class says (where the
#                          provider has the flag)
#             SKIP         nothing was attempted or nothing needed doing (token absent, already exists); never a
#                          failure
#             UNCONFIRMED  the create was ACCEPTED but the provider could not be read back, so publication there
#                          is NOT proven — never reported as PASS (§11.4.6)
#             FAIL         the provider refused, or the read-back contradicted the claim
#           an evidence report at docs/qa/releases/<tag>.md
# Side-effects: commits, pushes to every upstream, creates and pushes a tag, creates platform releases,
#           commits the next-cycle changelog entry. A dry run does NONE of these and reads nothing back.
# Exit:     0 complete (or a clean dry run) · 1 aborted or partially published · 2 usage/environment error
#           An UNCONFIRMED platform does not fail the run (the tag IS published and nothing was refused): it is
#           named in the summary as NOT PROVEN PUBLISHED instead.
# Dependencies: git, curl, python3; gh optional (GitHub falls back to REST). GitLab always uses REST.
# Cross-references: docs/scripts/release_all.md, §11.4.151, §11.4.230(F), §11.4.290, §11.4.299, §2.1,
#           §11.4.10, §11.4.18, §11.4.224, §11.4.201(2) (a false-negative PASS is a bluff: this is why every
#           create is read back), §11.4.6, scripts/forge/providers/*.sh (the measured read endpoints), §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

# ---------------------------------------------------------------- self-resolution (symlink-safe)
# A project links scripts/release.sh -> <constitution>/scripts/release/release_all.sh, so $0 is the
# LINK. Resolve it to the real file before deriving anything, or the Constitution root would be the
# project root and every project would be treated as the Constitution.
SELF="${BASH_SOURCE[0]}"
_hop=0
while [ -L "$SELF" ]; do
    _hop=$((_hop+1))
    # Defence in depth, honestly bounded: a chain long enough to exceed this is refused by the KERNEL first
    # (ELOOP, MAXSYMLINKS=40), so this branch is unreachable through execution and deliberately carries no
    # test — a test claiming to exercise it would be a fake.
    [ "$_hop" -le 40 ] || { printf 'release: symlink chain too long while resolving %s\n' "${BASH_SOURCE[0]}" >&2; exit 2; }
    _dir="$(cd -P "$(dirname "$SELF")" && pwd)"
    SELF="$(readlink "$SELF")"
    case "$SELF" in /*) ;; *) SELF="$_dir/$SELF" ;; esac
done
SCRIPT_DIR="$(cd -P "$(dirname "$SELF")" && pwd)"
CONSTITUTION_ROOT="$(cd -P "$SCRIPT_DIR/../.." && pwd)"

# Per-run scratch space. Fixed /tmp/<name> payload files would collide between two concurrent releases and
# were never cleaned up (§11.4.287). One directory per run, removed by the trap, guarded with ${VAR:?}.
RUN_TMP="$(mktemp -d "${TMPDIR:-/tmp}/helix-release.XXXXXX")" || { printf 'release: cannot create a temp dir\n' >&2; exit 2; }
trap 'rm -rf "${RUN_TMP:?}"' EXIT INT TERM HUP

die() { printf 'release: %s\n' "$2" >&2; exit "${1:-1}"; }
say() { [ "${QUIET:-0}" -eq 1 ] || printf '  %s\n' "$*"; }
log() { printf '\n=== %s\n' "$*"; }

# ---------------------------------------------------------------- flags
PUSH_INCOMPLETE=0
DO_IT=0; WANT_REAL=0; WITH_RETEST=0; RECORD_EVIDENCE_FROM=""; PUBLISH=1; ALLOW_DIRTY=0; QUIET=0; CLASS="prerelease"; TAG=""
PUBLISH_ONLY=0; PLATFORMS="all"; CONF=""
QA_AFTER_TAG=0; CONFIRM_QA_TAG=""; QA_REVIEWER=""; QA_WHAT=""; QA_FINDINGS="not stated"
# the literal the tag, the changelog entry, the notes and the report carry while the human record is outstanding
QA_PENDING_TEXT="manual QA: PENDING (post-tag confirmation)"
QA_PENDING_NOW=0   # 1 while the tag being cut or published still has no valid human record (set after the evidence helpers)

while [ $# -gt 0 ]; do
    case "$1" in
        --yes|-y)       DO_IT=1; WANT_REAL=1 ;;
        --release)      WANT_REAL=1 ;;
        --dry-run)      DO_IT=0; WANT_REAL=0 ;;
        --with-retest)  WITH_RETEST=1 ;;
        --record-retest-evidence) RECORD_EVIDENCE_FROM="${2:-}"; shift 2 ;;
        --production)   CLASS="release" ;;
        --prerelease)   CLASS="prerelease" ;;
        --qa-after-tag) QA_AFTER_TAG=1 ;;
        --confirm-manual-qa) shift; [ $# -gt 0 ] || die 2 "--confirm-manual-qa needs a tag"; CONFIRM_QA_TAG="$1" ;;
        --reviewer)     shift; [ $# -gt 0 ] || die 2 "--reviewer needs a value"; QA_REVIEWER="$1" ;;
        --what)         shift; [ $# -gt 0 ] || die 2 "--what needs a value"; QA_WHAT="$1" ;;
        --findings)     shift; [ $# -gt 0 ] || die 2 "--findings needs a value"; QA_FINDINGS="$1" ;;
        --no-publish)   PUBLISH=0 ;;
        --publish-only) PUBLISH_ONLY=1 ;;
        --allow-dirty)  ALLOW_DIRTY=1 ;;
        --quiet)        QUIET=1 ;;
        --tag)          shift; TAG="${1:?--tag needs a value}" ;;
        --platforms)    shift; PLATFORMS="${1:?--platforms needs a value}" ;;
        --conf)         shift; CONF="${1:?--conf needs a value}" ;;
        -h|--help)      awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "$SELF"; exit 0 ;;
        *)              die 2 "unknown argument '$1' (try --help)" ;;
    esac
    shift
done

[ "$QA_AFTER_TAG" -eq 0 ] || [ "$CLASS" = "release" ] \
    || die 2 "--qa-after-tag only applies to a --production release (a --prerelease already claims no manual QA)"
[ "$QA_AFTER_TAG" -eq 0 ] || [ "$PUBLISH_ONLY" -eq 0 ] \
    || die 2 "--qa-after-tag cannot be combined with --publish-only: publish-only runs none of the seams the flag keeps (retest record, readiness, huge-blocker register, parity); cut the tag with --qa-after-tag first, then publish"

# ---------------------------------------------------------------- project identity
PROJECT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || die 2 "not inside a git work tree — run this from the project you want to release"
PROJECT_ROOT="$(cd -P "$PROJECT_ROOT" && pwd)"
PROJECT_NAME="$(basename "$PROJECT_ROOT")"
IS_CONSTITUTION=0
[ "$PROJECT_ROOT" = "$(cd -P "$CONSTITUTION_ROOT" 2>/dev/null && pwd)" ] && IS_CONSTITUTION=1

PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee"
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
TAG_PREFIX=""; CHANGELOG_REL="CHANGELOG.md"; PUSH_REMOTES=""; declare -a CONF_TARGETS=()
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
            PUSH_REMOTES) PUSH_REMOTES="$val" ;;
            TARGET)     CONF_TARGETS+=("$val") ;;
            "")         ;;
            *)          die 2 "config '$CONF_FILE': unknown key '$key' (known: TAG_PREFIX, CHANGELOG, PUSH_REMOTES, TARGET)" ;;
        esac
    done <"$CONF_FILE"
fi

# ---------------------------------------------------------------- tag derivation (§11.4.151)
# The search MUST be scoped by the prefix. Sorting every tag in the repository puts an unrelated `v1.0.0`
# above `helixconstitution-v73.5`, and stripping a prefix that does not match leaves the version intact,
# which then bumps into nonsense (`v0.0.1`). Both are fixed by scoping first and validating the remainder.
if [ -z "$TAG_PREFIX" ]; then
    # no config: take the newest version-looking tag by COMMIT DATE and derive its prefix from it
    # A version tag ENDS in a grammar id after a `v`: REL, REL-dev-GROUP or REL-pre-N (version_grammar.py).
    # The earlier pattern `v[0-9]+\.[0-9]+` was unanchored and dotted-only: an undotted line (`v73`,
    # `v74-pre-1`) had "no version tag", and a name merely containing `v1.2` counted (round 3, F1).
    _vtags="$(git for-each-ref --sort=-creatordate --format='%(refname:short)' refs/tags 2>/dev/null \
        | grep -E 'v[0-9]+(\.[0-9]+)*(-(dev|pre)-[0-9]+(\.[0-9]+)*)?$')"
    newest="$(printf '%s\n' "$_vtags" | head -1)"
    [ -n "$newest" ] || die 2 "no version tag (<prefix>v<release>[-dev-<group>|-pre-<N>]) exists — cannot derive the next version; create one or pass --tag"
    TAG_PREFIX="$(printf '%s' "$newest" | sed -E 's/(.*v)[0-9][0-9.]*(-(dev|pre)-[0-9.]+)?$/\1/')"
    # Never guess between release lines (review finding F1 / O-1, round 3): when the version-looking tags carry
    # more than one prefix, the newest by date may belong to another line (a later `helixcode-v1.1.1` made the
    # engine derive `helixcode-v1.1.2` for this project). Refuse and ask for TAG_PREFIX instead (§11.4.6).
    _vpfx="$(printf '%s\n' "$_vtags" | sed -nE 's/^(.*v)[0-9][0-9.]*(-(dev|pre)-[0-9.]+)?$/\1/p' | sort -u)"
    if [ "$(printf '%s\n' "$_vpfx" | grep -c .)" -gt 1 ]; then
        die 2 "no TAG_PREFIX is configured and the version tags carry more than one prefix ($(printf '%s\n' "$_vpfx" | tr '\n' ' ' | sed 's/ $//')) — set TAG_PREFIX in config/release.conf; refusing to guess which line this release belongs to"
    fi
fi
[ -n "$TAG_PREFIX" ] || die 2 "no TAG_PREFIX could be derived — set TAG_PREFIX in the release config"
# The version ids are ordered by ONE tool that knows the grammar (scripts/release/version_grammar.py):
# REL, REL-dev-GROUP (§11.4.230(F.1)) and REL-pre-N (operator decision 2026-12-09). `git tag
# --sort=-v:refname` cannot be used: it orders `v74-pre-1` AFTER `v74` (a longer string with the same prefix
# sorts higher), so once v74 existed the pre-release would still read as the newest tag. Before this, a
# newest `-pre-1` tag stopped every release with "does not carry the prefix" (exit 2) — the RED of
# tests/release/test_release_pre_grammar.sh. A prefixed tag outside the grammar is IGNORED and every such
# tag is printed (review finding F-A, 2026-12-09); grammar tags whose order is undecided (two spellings of
# one id, -dev- and -pre- ids in one release) are still refused, never guessed (§11.4.6).
VG_TOOL="$SCRIPT_DIR/version_grammar.py"
[ -f "$VG_TOOL" ] || die 2 "the version tool $VG_TOOL is missing — refusing to order version ids without it"
vg() { python3 "$VG_TOOL" "$@"; }
_vg_err="$RUN_TMP/version_grammar.err"
CUR_TAG="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg newest "$TAG_PREFIX" 2>"$_vg_err")" \
    || die 2 "cannot derive the next version for prefix '${TAG_PREFIX}': $(sed -n 's/^refused: //p' "$_vg_err" | head -1)"
while IFS= read -r _ign; do printf '  %s\n' "$_ign" >&2; done < <(grep '^ignored (not the version grammar): ' "$_vg_err")
[ -n "$CUR_TAG" ] || die 2 "no tag matches prefix '${TAG_PREFIX}<version>' — cannot derive the next version"
CUR_VER="${CUR_TAG#"$TAG_PREFIX"}"
# a version id -> the next one: REL -> carry(REL), REL-dev-G -> REL-dev-carry(G) (both §11.4.235(E.5)), and
# REL-pre-N -> REL (INTERPRETATION awaiting operator confirmation, CON-PENDING-PRE-N-TO-FINAL: the alternative is REL-pre-(N+1))
next_version_of() {
    vg next "$1" 2>/dev/null
}
NEXT_VER="$(next_version_of "$CUR_VER")"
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
    # an explicit id inside this prefix must obey the grammar: never reused, never moved back, a pre-release
    # number never skipped or reset, no -dev-/-pre- mix in one release line (version_grammar.py check-explicit)
    git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg check-explicit "$TAG_PREFIX" "$TAG" 2>"$_vg_err" \
        || die 2 "--tag $TAG refused: $(sed -n 's/^refused: //p' "$_vg_err" | head -1)"
fi

# --qa-after-tag: the tag name becomes part of the confirmation file name, so a name that cannot be one is refused now,
# before anything is written, rather than producing a tag that can never be confirmed (m3)
if [ "$QA_AFTER_TAG" -eq 1 ]; then
    case "$TAG" in ""|*/*|*[[:space:]]*|.*) die 2 "--qa-after-tag: tag '$TAG' cannot be confirmed later: it is empty, starts with '.', or contains '/' or whitespace, so it cannot be used in a file name; nothing was written" ;; esac
fi

# The cycle opened after this release is the version AFTER the released one. Using NEXT_TAG here was a
# real bug: when the released tag IS the derived next tag, the "development toward" line named the version
# just released, and the handover phase then found that heading and did nothing.
TAG_VER="${TAG#"$TAG_PREFIX"}"
# (review r1 F6/R12: the `vg parse` half is always true here -- a prefixed TAG has already passed
#  check-explicit above, or is the derived NEXT_TAG, or this is publish-only, which skips the handover; it is
#  kept as an equivalent defensive check, behaviour unchanged.)
if [ "$TAG" != "$TAG_VER" ] && vg parse "$TAG_VER" >/dev/null 2>&1; then
    HANDOVER_VER="$(next_version_of "$TAG_VER")"
else
    HANDOVER_VER="$NEXT_VER"   # an explicit foreign tag: fall back to the derived next
fi
HANDOVER_TAG="$TAG_PREFIX$HANDOVER_VER"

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
    rest="${rest%/}"                              # a trailing slash produced a slot that 404s
    # Provider-specific path shapes, normalised here so every publisher receives `owner/repo`-like slots:
    #   Azure DevOps SSH   ssh.dev.azure.com:v3/<org>/<project>/<repo>   -> org/project/repo
    #   Azure DevOps HTTPS dev.azure.com/<org>/<project>/_git/<repo>     -> org/project/repo
    #   CodeCommit         <region>.amazonaws.com/v1/repos/<repo>        -> repo
    case "$host" in
        ssh.dev.azure.com) host="dev.azure.com"; rest="${rest#v3/}" ;;
    esac
    rest="${rest//_git\//}"
    case "$host" in
        git-codecommit.*|codecommit.*) rest="${rest#v1/repos/}" ;;
    esac
    [ -n "$rest" ] || return 0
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
            bitbucket.org)       add_target bitbucket "https://api.bitbucket.org/2.0" "$slot" BITBUCKET_TOKEN ;;
            gitee.com)           add_target gitee     "https://gitee.com/api/v5"      "$slot" GITEE_TOKEN ;;
            dev.azure.com|*.visualstudio.com) add_target azuredevops "https://dev.azure.com" "$slot" AZURE_DEVOPS_TOKEN ;;
            git-codecommit.*.amazonaws.com)   add_target codecommit  "aws"               "$slot" AWS_PROFILE ;;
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
            gitflic) echo GITFLIC_TOKEN ;; gitverse) echo GITVERSE_TOKEN ;;
            bitbucket) echo BITBUCKET_TOKEN ;; azuredevops) echo AZURE_DEVOPS_TOKEN ;;
            codecommit) echo AWS_PROFILE ;; gitee) echo GITEE_TOKEN ;; esac)"
        add_target "$p" "${b:-}" "$s" "$v"
    done
else
    derive_from_remotes
fi
[ "${#T_SLOT[@]}" -gt 0 ] || die 2 "no release targets: no config TARGET rows and no remotes on a supported platform"

# ---------------------------------------------------------------- tokens (§11.4.10 — names only)
if [ -n "${HOME:-}" ] && [ -f "$HOME/api_keys.sh" ]; then   # an unset HOME means no key file, never a crash
    set -a; . "$HOME/api_keys.sh" >/dev/null 2>&1 || true; set +a
    say "tokens sourced from ~/api_keys.sh by name"
else
    say "~/api_keys.sh absent — platform publishing will report SKIP"
fi
tok_state() { # varname -> present|absent
    local v="$1"
    if [ -n "${!v:-}" ]; then echo present; else echo absent; fi
}

# ---------------------------------------------------------------- GitHub credential (§11.4.10 — names only)
# A GitHub release needs ONE credential that can write the repository's contents. Three variable NAMES
# satisfy it, tried in this order and NOWHERE else (so the preflight, the publisher and its SKIP reason
# cannot drift): GITHUB_TOKEN_PR_WRITE (the documented name), GITHUB_TOKEN (the older name) and GH_TOKEN
# (gh's own documented variable, which an operator who followed gh's docs already exports).
#
# WHY THE NAMES MATTER HERE (measured 2026-12-04). The credential TYPE is not interchangeable with a
# fine-grained token: an organisation may forbid a fine-grained PAT whose lifetime exceeds 366 days,
# which blocks CREATING one — it does not block USING a classic PAT (scope `repo`) or a gh OAuth login
# that already exists. The release path therefore never requires a token that policy forbids, and the
# absent-case message says so, so the operator's next action is one step rather than an investigation.
GITHUB_CRED_HINT="set GITHUB_TOKEN_PR_WRITE (or GITHUB_TOKEN, or GH_TOKEN) to a credential that can write repository contents: a classic personal access token carrying the 'repo' scope works, a fine-grained token needs 'Contents: write', and a policy that forbids a fine-grained lifetime above 366 days only constrains CREATING such a token, never using a classic one"
github_token_var() { # -> the NAME of the first variable that supplies a GitHub credential, or nothing
    local n
    for n in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GH_TOKEN; do
        [ -n "${!n:-}" ] && { printf '%s' "$n"; return 0; }
    done
    return 0
}
github_token() { # -> the token itself on stdout (never logged, never echoed), or nothing
    local n
    for n in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GH_TOKEN; do
        [ -n "${!n:-}" ] && { printf '%s' "${!n}"; return 0; }
    done
    return 0
}
cred_names() { # platform tokenvar -> the variable NAME(S) that can supply this target's credential
    if [ "$1" = github ] && [ "$2" = GITHUB_TOKEN_PR_WRITE ]; then printf '%s' 'GITHUB_TOKEN_PR_WRITE/GITHUB_TOKEN/GH_TOKEN'
    else printf '%s' "$2"; fi
}
cred_state() { # platform tokenvar -> present|absent (a custom variable is honoured alone, never widened)
    if [ "$1" = github ] && [ "$2" = GITHUB_TOKEN_PR_WRITE ]; then
        if [ -n "$(github_token_var)" ]; then echo present; else echo absent; fi
    else tok_state "$2"; fi
}

# ---------------------------------------------------------------- release evidence (§11.4.40 / §11.4.185 / §11.4.236 / §11.4.290)
# A FULL ("release") label is a CLAIM: that the complete §11.4.40 suite passed on THIS tree, and that
# §11.4.185 manual QA confirmed a build of THIS tree. The engine previously derived that label from a
# command-line flag and nothing else — which is how v73.8 could ship labelled FULL while the retest it
# implies was still Queued (CON-381, owed since v73.4). A label the engine cannot back is a bluff, so
# the absence of a verdict now blocks exactly as a FAIL does (§11.4.236: absence blocks as FAIL).
RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/docs/qa/release-evidence"
RETEST_EVIDENCE="$RELEASE_EVIDENCE_DIR/retest-latest.json"
QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"

# Evidence is keyed on the COMMIT that was retested, NOT on HEAD^{tree}. This is deliberate and was forced
# by measurement: phase 2 of this engine commits pending work BEFORE phase 4 validates, so a tree id
# captured before a run does not survive the run. A commit id does. "Retested this commit" plus "nothing
# but generated documents has changed since" is the honest claim, and it is decidable.
#
# A change under any of these paths is a change to the CODE the retest covered; it voids the evidence.
# NOTE (S7, review F3, a deliberate LOOSENING of this staleness gate): `changelog.d/<name>.md` fragments are allowed here
# too, because the release commit itself CONSUMES (deletes) them; without this a retry after that commit reports the retest
# STALE. Only `.md` files directly in changelog.d/ qualify; any other path there (a marker, a script) still voids it.
GENERATED_PATH_RE='^(docs/|changelog\.d/[^/]+\.md$|CHANGELOG\.md$|README\.(md|html|pdf)$|VERSION$|Stats\.(md|html|pdf)$|LICENSE$)'
# CON-2022: shortest head abbreviation accepted from a log (= the length run_full_suite.py prints).
RETEST_HEAD_MIN_LEN=12
head_commit() { git -C "$PROJECT_ROOT" rev-parse HEAD 2>/dev/null || echo unknown; }

# non_generated_changes SINCE_COMMIT -> prints the changed paths that are NOT generated docs
non_generated_changes() {
    local since="$1"
    git -C "$PROJECT_ROOT" diff --name-only --no-renames "$since"..HEAD 2>/dev/null \
        | grep -vE "$GENERATED_PATH_RE" || true
}

# evidence_commit FILE KEY -> prints the commit recorded in FILE, or nothing
evidence_commit() {
    local f="$1" key="$2"
    [ -f "$f" ] || return 0
    sed -n "s/.*\"\?${key}\"\?[[:space:]]*[:=][[:space:]]*\"\?\([0-9a-f]\{7,40\}\)\"\?.*/\1/p" "$f" | head -1
}

retest_pt_args() { # BEFORE the retest launch: RETEST_PT = the runner arguments for an out-of-tree passthrough file (empty unless HELIX_RETEST_ENV_PASSTHROUGH is non-empty); RETEST_PT_NOTE = the evidence fields, taken from the file as it is NOW
    RETEST_PT=(); RETEST_PT_NOTE=""
    [ -n "${HELIX_RETEST_ENV_PASSTHROUGH:-}" ] || return 0
    RETEST_PT=(--env-passthrough "$HELIX_RETEST_ENV_PASSTHROUGH")
    # the file shaped the retest environment: record its base name (only [A-Za-z0-9._-], so it needs no JSON escaping) and its sha256
    # (read from stdin, so sha256sum never prefixes a backslash for a path that holds one), never its contents. Taken BEFORE the
    # hours-long run: a file edited or removed meanwhile cannot change what the evidence says the run used.
    if [ -f "$HELIX_RETEST_ENV_PASSTHROUGH" ]; then
        local h; h=$(sha256sum < "$HELIX_RETEST_ENV_PASSTHROUGH" | cut -d' ' -f1)
        RETEST_PT_NOTE=",\"passthrough_file\":\"$(basename "$HELIX_RETEST_ENV_PASSTHROUGH" | tr -cd 'A-Za-z0-9._-')\",\"passthrough_sha256\":\"$h\""
    fi
}
TOPO_MAP_REL="config/full_suite_topology_skips.tsv"
# gaps_log_vs_committed_map LOG PREFIX: a PASS-FULL-WITH-TOPOLOGY-GAPS log is recordable only when it was produced against the
# COMMITTED reviewed map (review F1, PR 133). A runner given another map (--topology-map) or an edited uncommitted one prints the
# same verdict word, so the log is bound here to the map at HEAD: exactly one `topology map:` line naming the default path, its
# sha256 equal to the hash of HEAD's file bytes (also the one in the RESULT line), unmapped=0, mapped=the TOPOLOGY-SKIP count, and
# every TOPOLOGY-SKIP path+reason a committed row. Dies (exit 1) naming the first failure; prints nothing on success.
gaps_log_vs_committed_map() {
    local log="$1" pfx="$2" n_map mline want_sha line_sha res_sha line_unm line_mapped n_skip bad_rows
    local committed_rows log_rows
    git -C "$PROJECT_ROOT" cat-file -e "HEAD:$TOPO_MAP_REL" 2>/dev/null \
        || die 1 "$pfx: HEAD carries no committed $TOPO_MAP_REL, so the gaps verdict has no reviewed map to be checked against"
    want_sha="$(git -C "$PROJECT_ROOT" show "HEAD:$TOPO_MAP_REL" | sha256sum | cut -c1-16)"
    n_map="$(grep -c '^topology map: ' "$log")"
    [ "$n_map" = 1 ] || die 1 "$pfx: the log holds $n_map 'topology map:' line(s); exactly one is required to bind the gaps verdict to a map"
    mline="$(grep '^topology map: ' "$log" | head -1)"
    case "$mline" in
        "topology map: $TOPO_MAP_REL ("*|"topology map: /"*"/$TOPO_MAP_REL ("*) : ;;   # the runner prints the path it was given: the root-relative default or its absolute form
        *) die 1 "$pfx: the run used a map other than the committed $TOPO_MAP_REL ($mline); only the committed reviewed map may back a recorded retest" ;;
    esac
    line_sha="$(printf '%s' "$mline" | sed -n 's/.*) sha256=\([0-9a-f]\{16\}\); mapped SKIP member(s)=.*/\1/p')"
    line_mapped="$(printf '%s' "$mline" | sed -n 's/.*; mapped SKIP member(s)=\([0-9][0-9]*\) unmapped SKIP unit(s)=.*/\1/p')"
    line_unm="$(printf '%s' "$mline" | sed -n 's/.* unmapped SKIP unit(s)=\([0-9][0-9]*\) stale row(s)=.*/\1/p')"
    [ -n "$line_sha" ] && [ -n "$line_mapped" ] && [ -n "$line_unm" ] \
        || die 1 "$pfx: the 'topology map:' line is not in the runner's shape: $mline"
    [ "$line_sha" = "$want_sha" ] \
        || die 1 "$pfx: the run's topology map hash $line_sha is not the committed $TOPO_MAP_REL hash $want_sha"
    res_sha="$(grep -E '^RESULT:' "$log" | tail -1 | sed -n "s#.* [^ ]*$TOPO_MAP_REL sha256=\([0-9a-f]\{16\}\),.*#\1#p")"
    [ "$res_sha" = "$want_sha" ] \
        || die 1 "$pfx: the RESULT line names map hash '${res_sha:-<none>}', not the committed $want_sha"
    [ "$line_unm" = 0 ] || die 1 "$pfx: the map line reports $line_unm unmapped SKIP unit(s)"
    n_skip="$(grep -c '^TOPOLOGY-SKIP  ' "$log")"
    [ "$line_mapped" = "$n_skip" ] \
        || die 1 "$pfx: the map line reports $line_mapped mapped SKIP member(s) but the log lists $n_skip TOPOLOGY-SKIP line(s)"
    committed_rows="$(git -C "$PROJECT_ROOT" show "HEAD:$TOPO_MAP_REL" | awk -F'\t' '!/^#/ && NF >= 4 { print $1 "\t" $2 }' | sort -u)"
    log_rows="$(grep '^TOPOLOGY-SKIP  ' "$log" | while IFS= read -r line; do
        p_="${line#TOPOLOGY-SKIP  }"; p_="${p_%%  *}"
        r_="${line#*  reason=}"; r_="${r_%%  *}"
        printf '%s\t%s\n' "$p_" "$r_"
    done | sort -u)"
    bad_rows="$(comm -23 <(printf '%s\n' "$log_rows") <(printf '%s\n' "$committed_rows") | tr '\t' ' ' | head -5)"
    [ -z "$bad_rows" ] || die 1 "$pfx: TOPOLOGY-SKIP member(s) that are not a committed row (path reason): $(printf '%s' "$bad_rows" | tr '\n' ';')"
}
record_retest_gaps_inline() { # LOG: the --with-retest run ended with exit 13; record it as rc 13 with its gap list, or die
    local log="$1" verdict claimed n
    verdict="$(grep -E '^RESULT:' "$log" | tail -1)"
    case "$verdict" in
        'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS ('*) : ;;
        *) die 1 "--with-retest: the runner exited 13 but its RESULT line is not PASS-FULL-WITH-TOPOLOGY-GAPS: ${verdict:-<none>}" ;;
    esac
    claimed="$(printf '%s' "$verdict" | sed -n 's/.* all \([0-9][0-9]*\) skipped member(s) on the reviewed topology map .*/\1/p')"
    n="$(grep -c '^TOPOLOGY-SKIP  ' "$log")"
    case "$claimed" in ''|*[!0-9]*) die 1 "--with-retest: the gaps verdict does not state its gap count (or names an external map)" ;; esac
    { [ "$claimed" -ge 1 ] && [ "$claimed" = "$n" ]; } || die 1 "--with-retest: the verdict claims $claimed gap(s) but the log lists $n TOPOLOGY-SKIP line(s)"
    ! grep -q '^UNMAPPED-SKIP  ' "$log" || die 1 "--with-retest: the log lists an UNMAPPED-SKIP unit, so the gaps verdict cannot stand"
    gaps_log_vs_committed_map "$log" "--with-retest"
    mkdir -p "$RELEASE_EVIDENCE_DIR" || die 1 "cannot create $RELEASE_EVIDENCE_DIR"
    printf '{"commit":"%s","rc":13,"at":"%s","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":%s%s}\n' \
        "$(head_commit)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$n" "${RETEST_PT_NOTE:-}" >"$RETEST_EVIDENCE" \
        || die 1 "cannot write retest evidence $RETEST_EVIDENCE"
    grep '^TOPOLOGY-SKIP  ' "$log" >"$RELEASE_EVIDENCE_DIR/retest-topology-gaps.txt" || die 1 "cannot write the gap list"
    say "recorded §11.4.40 retest evidence with $n topology gap(s): ${RETEST_EVIDENCE#$PROJECT_ROOT/}; the release changelog MUST enumerate them (render_release_entry.py --gaps)"
}
record_retest_pass() { # called ONLY after run_full_suite.sh --include-heavy exited 0; RETEST_PT_NOTE was set by retest_pt_args before the launch
    mkdir -p "$RELEASE_EVIDENCE_DIR" || die 1 "cannot create $RELEASE_EVIDENCE_DIR"
    printf '{"commit":"%s","rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy"%s}\n' \
        "$(head_commit)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${RETEST_PT_NOTE:-}" >"$RETEST_EVIDENCE" \
        || die 1 "cannot write retest evidence $RETEST_EVIDENCE"
    rm -f "$RELEASE_EVIDENCE_DIR/retest-topology-gaps.txt"   # a stale gap list must never sit beside a clean PASS-FULL (review F5)
    say "recorded §11.4.40 retest evidence: ${RETEST_EVIDENCE#$PROJECT_ROOT/} (commit $(head_commit))"
}

# ---- reading a hand- or engine-written evidence file (round 3, class "an evidence file never read still counts")
# Every read below proves that it READ something: a missing, unreadable, empty, template-copy or placeholder file is a
# refusal, never an assumed pass. The rules live in qa_record_check so the plain FULL gate, the --qa-after-tag chain
# check and the confirmation read-back share ONE copy.
placeholder_value() { # empty, an "unconfirmed"/TBD-class word, a lone dash or <angle> guidance text (m8, N2)
    local v
    v="$(printf '%s' "$1" | tr 'A-Z' 'a-z' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    case "$v" in
        ""|unconfirmed*|tbd|todo|unknown|none|n/a|na|-|--|"<"*">") return 0 ;;
    esac
    return 1
}
qa_record_field() { sed -n "s/^$2:[[:space:]]*//p" "$1" | head -1; }
# The operator's approval of an ENGINE-WRITTEN §11.4.185 record (§11.4.66) is PENDING. Until a tracked approval file
# exists, an engine-written record is NOT accepted by any release gate. No approval file ships with the engine.
ENGINE_QA_APPROVAL="$RELEASE_EVIDENCE_DIR/engine-written-qa-approval.txt"
engine_qa_approved() {
    local a="$ENGINE_QA_APPROVAL"
    [ -f "$a" ] && [ -r "$a" ] && [ -s "$a" ] || return 1
    if placeholder_value "$(qa_record_field "$a" approved-by)"; then return 1; fi
    if placeholder_value "$(qa_record_field "$a" decision)"; then return 1; fi
    return 0
}
# qa_record_check FILE WANT_SHA -> 0 when the record is a readable, non-empty, structurally valid human record;
# WANT_SHA (may be empty) is the commit the record must name. Prints why on refusal.
qa_record_check() {
    local f="$1" want="$2" c r w rel="${1#$PROJECT_ROOT/}"
    if [ ! -f "$f" ]; then say "manual-QA record $rel: absent"; return 1; fi
    if [ ! -r "$f" ]; then say "manual-QA record $rel: not a readable regular file"; return 1; fi
    if [ ! -s "$f" ]; then say "manual-QA record $rel: is EMPTY (zero bytes)"; return 1; fi
    c="$(evidence_commit "$f" commit)"
    if [ -z "$c" ]; then say "manual-QA record $rel: no commit: line holding a bare hex sha (7-40) was read"; return 1; fi
    [ -n "$want" ] || want="$c"   # the plain gate names no tagged commit; the ancestor and staleness rules read the commit
    case "$want" in "$c"*) ;; *) say "manual-QA record $rel: names $c, not the tagged commit ${want:0:12}"; return 1 ;; esac
    r="$(qa_record_field "$f" reviewer)"
    if placeholder_value "$r"; then say "manual-QA record $rel: the reviewer line is empty or a placeholder"; return 1; fi
    w="$(qa_record_field "$f" what)"
    if placeholder_value "$w"; then say "manual-QA record $rel: the what line is empty or a placeholder"; return 1; fi
    if grep -q '^engine-written:' "$f" && ! engine_qa_approved; then
        say "manual-QA record $rel: is engine-written and NOT accepted: ${ENGINE_QA_APPROVAL#$PROJECT_ROOT/} holds no operator approval (§11.4.66, PENDING)"; return 1
    fi
    return 0
}

# One half of the FULL evidence per function, so the --qa-after-tag mode can require the retest half WITHOUT the
# human half and still use the very same code (no second copy of the staleness rule). Each prints its own diagnostics
# with say and returns 1 when that half is missing, 0 when it holds.
evidence_half_retest() {
    local c changed
    if [ ! -f "$RETEST_EVIDENCE" ]; then
        say "§11.4.40 retest evidence ABSENT"
        say "  expected ${RETEST_EVIDENCE#$PROJECT_ROOT/} (written by --with-retest on success)"
        return 1
    fi
    if [ ! -r "$RETEST_EVIDENCE" ] || [ ! -s "$RETEST_EVIDENCE" ]; then
        say "§11.4.40 retest evidence is unreadable or EMPTY: ${RETEST_EVIDENCE#$PROJECT_ROOT/}"
        return 1
    fi
    RETEST_GAPS=0
    if grep -q '"rc":0[,}]' "$RETEST_EVIDENCE" 2>/dev/null; then
        :
    elif grep -q '"rc":13,' "$RETEST_EVIDENCE" 2>/dev/null \
        && grep -q '"verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":[1-9][0-9]*[,}]' "$RETEST_EVIDENCE" 2>/dev/null; then
        # The runner's exit code 13 IS the gaps verdict (review F3): accepted only with that verdict, a positive gap count and a
        # gap list whose TOPOLOGY-SKIP count equals it. Any other rc 13 (no verdict word, count 0) falls through to the refusal.
        local gcount gfile gn
        gcount="$(sed -n 's/.*"topology_gaps":\([0-9][0-9]*\)[,}].*/\1/p' "$RETEST_EVIDENCE" | head -1)"
        gfile="$RELEASE_EVIDENCE_DIR/retest-topology-gaps.txt"
        gn="$(grep -c '^TOPOLOGY-SKIP  ' "$gfile" 2>/dev/null)"
        if [ -z "$gcount" ] || [ "${gn:-0}" != "$gcount" ]; then
            say "§11.4.40 retest evidence records $gcount topology gap(s) but ${gfile#$PROJECT_ROOT/} lists ${gn:-0}"
            return 1
        fi
        RETEST_GAPS=1; RETEST_GAPS_COUNT="$gcount"
        say "§11.4.40 retest: PASS-FULL-WITH-TOPOLOGY-GAPS — $gcount member(s) were NOT run on the retest host (honest gaps, §11.4.118); list ${gfile#$PROJECT_ROOT/}"
    else
        say "§11.4.40 retest evidence does not record rc 0 (or rc 13 with the topology-gaps verdict): ${RETEST_EVIDENCE#$PROJECT_ROOT/}"
        return 1
    fi
    c="$(evidence_commit "$RETEST_EVIDENCE" commit)"
    if [ -z "$c" ] || ! git -C "$PROJECT_ROOT" merge-base --is-ancestor "$c" HEAD 2>/dev/null; then
        say "§11.4.40 retest evidence names commit '${c:-<none>}', which is not an ancestor of HEAD"
        return 1
    fi
    changed="$(non_generated_changes "$c")"
    if [ -n "$changed" ]; then
        say "§11.4.40 retest is STALE: the code changed since it ran on $c"
        printf '%s\n' "$changed" | head -10 | sed 's/^/      /'
        return 1
    fi
    RETEST_COMMIT_OK="$c"
    return 0
}
retest_gaps_changelog_ok() { # the first changelog section (the tag's entry at gate time) must list exactly the recorded gap set
    local r="$PROJECT_ROOT/scripts/release/render_release_entry.py" why
    if [ ! -f "$r" ]; then
        say "§11.4.40 retest has topology gaps but ${r#$PROJECT_ROOT/} is missing, so the changelog cannot be checked"; return 1
    fi
    if ! why="$(python3 -I "$r" --check-changelog-gaps "$RELEASE_EVIDENCE_DIR/retest-topology-gaps.txt" "$PROJECT_ROOT/$CHANGELOG_REL" 2>&1)"; then
        say "§11.4.40 retest has ${RETEST_GAPS_COUNT:-?} topology gap(s) and the changelog does not enumerate them: $(printf '%s' "$why" | tail -1)"
        return 1
    fi
    return 0
}
evidence_half_qa() {
    local c changed
    if [ ! -f "$QA_EVIDENCE" ]; then
        say "§11.4.185 manual-QA confirmation ABSENT"
        say "  expected ${QA_EVIDENCE#$PROJECT_ROOT/} (written by a HUMAN; the engine's own record is accepted only with an operator approval)"
        return 1
    fi
    qa_record_check "$QA_EVIDENCE" "" || return 1
    c="$(evidence_commit "$QA_EVIDENCE" commit)"
    if [ -z "$c" ] || ! git -C "$PROJECT_ROOT" merge-base --is-ancestor "$c" HEAD 2>/dev/null; then
        say "§11.4.185 manual-QA record names commit '${c:-<none>}', which is not an ancestor of HEAD"
        return 1
    fi
    changed="$(non_generated_changes "$c")"
    if [ -n "$changed" ]; then
        say "§11.4.185 manual QA is STALE: the code changed since it was confirmed on $c"
        printf '%s\n' "$changed" | head -10 | sed 's/^/      /'
        return 1
    fi
    return 0
}

require_full_release_evidence() {
    local missing=0
    # --- half 1: §11.4.40 the complete suite passed on a commit we still carry ---
    evidence_half_retest || missing=1
    # a gaps retest is released only with a changelog entry that lists EVERY recorded gap (review F3; §11.4.135, §11.4.118)
    if [ "$missing" -eq 0 ] && [ "${RETEST_GAPS:-0}" -eq 1 ]; then
        retest_gaps_changelog_ok || missing=1
    fi
    # --- half 2: §11.4.185 a human confirmed a build end-to-end ---
    evidence_half_qa || missing=1
    [ "$missing" -eq 0 ] && return 0
    cat >&2 <<EOF

release: REFUSING the FULL ("release") label.

  A FULL label asserts two things that are not yet true for this tree:
    * §11.4.40  the complete suite passed on a commit we still carry (only generated docs may change after)
    * §11.4.185 a human confirmed a build of that same code end-to-end

  Absence of a verdict blocks exactly as a FAIL does (§11.4.236). Two honest options:

    1. prove it         bash scripts/release/release_all.sh --with-retest --yes
       records ${RETEST_EVIDENCE#$PROJECT_ROOT/}; the human half below is still required

    2. do not claim it  bash scripts/release/release_all.sh --prerelease ...
       A PROVISIONAL label is truthful. v73.5, v73.6, v73.7 and v73.8 shipped FULL while their
       §11.4.40 retest (CON-381) was still Queued — do not make it five.

  A human records the manual-QA half by hand (replace <id> and <what> with real values; a placeholder is refused):
       mkdir -p ${RELEASE_EVIDENCE_DIR#$PROJECT_ROOT/}
       printf 'reviewer: <id>\ncommit: %s\ndate: %s\nwhat: <build + flows tested>\n' \\
           "\$(git rev-parse HEAD)" "\$(date -u +%Y-%m-%dT%H:%M:%SZ)" \\
           > ${QA_EVIDENCE#$PROJECT_ROOT/}
  A record written by --confirm-manual-qa (engine-written: yes) is NOT accepted here until
  ${ENGINE_QA_APPROVAL#$PROJECT_ROOT/} holds an operator approval (§11.4.66; that decision is PENDING).

EOF
    die 1 "FULL release refused: §11.4.40/§11.4.185 evidence absent or stale (use --prerelease for an honest provisional tag, or --with-retest to produce the retest half)"
}

# ---------------------------------------------------------------- --qa-after-tag: the seams that stay (§11.4.40 / §11.4.236 / §11.4.129 / §11.4.299)
# Operator decision 2026-12-20: the human manual-QA record follows the production tag. Nothing ELSE is relaxed, and
# two seams that used to be implicit are now explicit (design note docs/superpowers/plans/2026-12-20-release-tag-before-qa.md):
# the huge-blocker register and the upstream parity read-back. Absence of either blocks exactly as a FAIL does.
HUGE_BLOCKER_REGISTER="$RELEASE_EVIDENCE_DIR/huge_blockers.tsv"
RDY_VERDICT=""; RDY_AT=""; PARITY_VERDICT=""; RETEST_COMMIT_OK=""; OWED_ITEM=""; REG_ROWS=0; REG_PROV=""
huge_blocker_register() { # returns 1 when the register is absent, unreadable, empty, malformed or holds an open row
    local reg="$HUGE_BLOCKER_REGISTER" rows rc=0 line arc=0 rows_seen=0
    if [ ! -f "$reg" ]; then
        say "huge blocker register ABSENT"
        say "  expected ${reg#$PROJECT_ROOT/}: a tracked TSV with header id<TAB>status<TAB>summary, status open|closed"
        say "  (copy ${reg#$PROJECT_ROOT/}.TEMPLATE; an agent must not assert an empty register nobody checked)"
        return 1
    fi
    # The ROWS line is the positive control that the read RAN: awk prints it at END even for a file with no rows, so a
    # read that failed (unreadable file, awk error) produces no ROWS line and is a refusal, never "0 open blockers" (N1).
    rows="$(awk -F'\t' '
        NR==1 { if ($1!="id" || $2!="status" || $3!="summary") print "MALFORMED 1 the header is not id<TAB>status<TAB>summary"; next }
        /^[[:space:]]*$/ || /^#/ { if (NF>=3 && ($2=="open" || $2=="closed")) print "MALFORMED " NR " a row whose id starts with # is ambiguous with a comment: use another id"; next }
        NF<3 || $1=="" || ($2!="open" && $2!="closed") { print "MALFORMED " NR " the row needs id, status (open|closed) and summary"; next }
        { n++ }
        $2=="open" { print "OPEN " $1 }
        END { if (NR==0) print "MALFORMED 0 the file is empty: a register needs its header line"; print "ROWS " n+0 }' "$reg" 2>/dev/null)"; arc=$?
    while IFS= read -r line; do
        case "$line" in
            MALFORMED*) say "huge blocker register MALFORMED at line ${line#MALFORMED }"; rc=1 ;;
            OPEN*)      say "open huge blocker: ${line#OPEN } (${reg#$PROJECT_ROOT/})"; rc=1 ;;
            ROWS*)      REG_ROWS="${line#ROWS }"; rows_seen=1 ;;
        esac
    done <<<"$rows"
    [ "$arc" -eq 0 ] || rows_seen=0
    [ "$rows_seen" -eq 1 ] || {
        say "huge blocker register UNREADABLE (the read produced no row count, awk exit $arc): ${reg#$PROJECT_ROOT/}"
        return 1
    }
    # provenance: the register is a HAND-MAINTAINED file, so the evidence line says who last changed it and when
    REG_PROV="$(git -C "$PROJECT_ROOT" log -1 --format='%H by %an' -- "${reg#$PROJECT_ROOT/}" 2>/dev/null | sed -E 's/^(.{12})[0-9a-f]* /\1 /')"
    [ -n "$REG_PROV" ] || REG_PROV="no commit (the file is not committed yet)"
    return "$rc"
}
require_qa_after_tag_seams() { # called in VALIDATE, after the readiness trio has passed
    local missing=0 rs dig="ok" reg_rel f conf tsha
    # the §11.4.236 readiness verdict is the VALIDATE trio; in this mode a check that cannot run is a FAIL, never a skip
    for rs in scripts/badges/compute_badges.sh scripts/run_full_suite.sh; do
        [ -x "$PROJECT_ROOT/$rs" ] || { say "§11.4.236 readiness check ABSENT: $rs"; missing=1; }
    done
    # The reviewed-digest check needs no second absence test here: VALIDATE (phase 4) already refuses a root that needs
    # it and lacks the script, and only a consumer root with neither a digest pack nor the engine skips it. The state is
    # derived from the SAME condition so the verdict line says "not applicable" when the check did not run.
    if [ "$IS_CONSTITUTION" -ne 1 ] && [ ! -e "$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv" ] \
        && [ ! -e "$PROJECT_ROOT/scripts/gates/lib/covenant_propagation_engine.sh" ]; then
        dig="not applicable (a consumer root with no digest pack and no propagation engine)"
    fi
    evidence_half_retest || missing=1
    # the gaps changelog is gated in this mode too: at VALIDATE time the first section is still the tag's own entry (PR 133 round 2, B1)
    if [ "$missing" -eq 0 ] && [ "${RETEST_GAPS:-0}" -eq 1 ]; then
        retest_gaps_changelog_ok || missing=1
    fi
    huge_blocker_register || missing=1
    # An earlier production tag that was cut with its manual QA pending and was never confirmed blocks the next one:
    # the relaxation is one deferred confirmation at a time, never an unbounded chain (§11.4.185, §11.4.290).
    # Round 3 (class "an evidence file never read still counts"): a confirmation counts only when qa_record_check READS it
    # (non-empty, a commit line naming THAT tag's commit, a real reviewer and what, an approved record if engine-written);
    # only ANNOTATED tags are production tags (a lightweight tag has no message to carry the label, m4); and the listing
    # itself must have run (its exit status is checked, a failed listing is a refusal and not "no earlier tag").
    local _tl _ty _tn _tsha _tsubj _checked=" " _f _ot
    if ! _tl="$(git -C "$PROJECT_ROOT" for-each-ref --merged HEAD --format='%(objecttype)%09%(refname:lstrip=2)%09%(*objectname)%09%(contents:subject)' "refs/tags/${TAG_PREFIX}*" 2>/dev/null)"; then
        say "§11.4.185 the earlier-tag listing (git for-each-ref) FAILED: the chain of unconfirmed production tags cannot be checked"
        missing=1; _tl=""
    fi
    while IFS=$'\t' read -r _ty _tn _tsha _tsubj; do
        [ -n "$_tn" ] || continue
        [ "$_ty" = tag ] || continue
        case "$_tsubj" in *"$QA_PENDING_TEXT"*) ;; *) continue ;; esac
        _checked="$_checked$_tn "
        conf="$RELEASE_EVIDENCE_DIR/manual-qa-${_tn//\//_}.confirmed"; tsha="$_tsha"
        if qa_record_check "$conf" "$tsha"; then continue; fi
        say "§11.4.185 manual-QA confirmation still OWED for the earlier production tag $_tn (${conf#$PROJECT_ROOT/})"
        missing=1
    done <<<"$_tl"
    # An owed-confirmation item file in the tree names a production tag cut with manual QA pending. If that tag is not in
    # this checkout (a shallow clone, tags not fetched, a deleted tag) the tag listing above cannot see it, so the file is
    # the second witness (m2). Known limit: the file of the tag being cut now is skipped, so a retry of the same name
    # after a failed attempt is not blocked by its own leftover file.
    for f in "$RELEASE_EVIDENCE_DIR"/manual-qa-owed-*.md; do
        [ -e "$f" ] || continue
        _ot="${f##*/manual-qa-owed-}"; _ot="${_ot%.md}"
        [ "$_ot" != "${TAG//\//_}" ] || continue
        case "$_checked" in *" $_ot "*) continue ;; esac
        _tn=""
        for _f in $(git -C "$PROJECT_ROOT" for-each-ref --format='%(refname:lstrip=2)' "refs/tags/${TAG_PREFIX}*" 2>/dev/null); do
            [ "${_f//\//_}" = "$_ot" ] && { _tn="$_f"; break; }
        done
        if [ -z "$_tn" ]; then
            say "§11.4.185 the owed confirmation item ${f#$PROJECT_ROOT/} names the tag $_ot, which is not in this checkout (fetch the tags): its confirmation cannot be checked"
            missing=1; continue
        fi
        _tsha="$(git -C "$PROJECT_ROOT" rev-parse "refs/tags/$_tn^{commit}" 2>/dev/null)"
        qa_record_check "$RELEASE_EVIDENCE_DIR/manual-qa-$_ot.confirmed" "$_tsha" && continue
        say "§11.4.185 manual-QA confirmation still OWED for $_tn (named by ${f#$PROJECT_ROOT/})"
        missing=1
    done
    # the changelog entry carries the label too (the notes and the report read it from there)
    if [ -f "$PROJECT_ROOT/$CHANGELOG_REL" ]; then
        grep -qF "$QA_PENDING_TEXT" "$PROJECT_ROOT/$CHANGELOG_REL" || { say "the changelog entry ($CHANGELOG_REL) does not carry the label '$QA_PENDING_TEXT'"; missing=1; }
    fi
    if [ "$missing" -ne 0 ]; then
        cat >&2 <<EOF

release: REFUSING the production tag (--qa-after-tag).

  The human manual-QA record is deferred until after the tag (operator decision 2026-12-20); everything else is
  still required and absence blocks exactly as a FAIL does (§11.4.236):
    * §11.4.40  the retest record      ${RETEST_EVIDENCE#$PROJECT_ROOT/}
    * §11.4.236 the readiness checks   badges, suite manifest, independent-review digests
    * §11.4.129 no open huge blocker   ${HUGE_BLOCKER_REGISTER#$PROJECT_ROOT/}
    * §11.4.185 every EARLIER production tag cut with manual QA pending must already be confirmed
                (bash scripts/release/release_all.sh --confirm-manual-qa <tag> --reviewer <id> --what <text>)
    * §11.4.299 upstream parity        (read back after the push, before the tag)

EOF
        die 1 "production tag refused: a seam that --qa-after-tag keeps is absent, stale or failing (see above)"
    fi
    reg_rel="${HUGE_BLOCKER_REGISTER#$PROJECT_ROOT/}"
    RDY_AT="$(head_commit)"
    RDY_VERDICT="badges --check ok; suite manifest ok; independent-review digests $dig; retest record names ${RETEST_COMMIT_OK:0:12}; huge-blocker register $reg_rel: $REG_ROWS rows, 0 open, hand-maintained, last changed in $REG_PROV"
    say "readiness (§11.4.236): the checks ran on the tree prepared from \`${RDY_AT:0:12}\` (the release commit is made next); $RDY_VERDICT"
    # the owed confirmation is a tracked item from the moment of marking (§11.4.290(1), §11.4.197): a placeholder id
    # until the tracker registers it (§11.4.202); the file rides the release commit, so it is in the tagged tree
    OWED_ITEM="CON-PENDING-MANUAL-QA-${TAG//\//_}"
    mkdir -p "$RELEASE_EVIDENCE_DIR" || die 1 "cannot create $RELEASE_EVIDENCE_DIR"
    printf '# Owed: manual-QA confirmation for %s\n\n- item: `%s` (a PLACEHOLDER id: it is NOT yet registered in the workable-items tracker, §11.4.202)\n- tag: `%s` — %s\n- owed: the human §11.4.185 confirmation, recorded with\n  `bash scripts/release/release_all.sh --confirm-manual-qa %s --reviewer <id> --what <build and flows tested>`\n- the next --qa-after-tag production release is refused until `manual-qa-%s.confirmed` exists\n- opened by release_all.sh at %s\n' \
        "$TAG" "$OWED_ITEM" "$TAG" "$QA_PENDING_TEXT" "$TAG" "${TAG//\//_}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        >"$RELEASE_EVIDENCE_DIR/manual-qa-owed-${TAG//\//_}.md" || die 1 "cannot write the owed-confirmation item file"
    [ -s "$RELEASE_EVIDENCE_DIR/manual-qa-owed-${TAG//\//_}.md" ] || die 1 "the owed-confirmation item file is empty after the write"
    say "owed manual-QA confirmation item: $OWED_ITEM (${RELEASE_EVIDENCE_DIR#$PROJECT_ROOT/}/manual-qa-owed-${TAG//\//_}.md)"
}
parity_seam() { # after the push: every upstream must read the pushed commit back (§11.4.299); 2 is never a pass
    local p="$PROJECT_ROOT/scripts/sync/verify_upstream_parity.sh" prc sha branch
    [ -f "$p" ] || die 1 "upstream parity check ABSENT: scripts/sync/verify_upstream_parity.sh — refusing the tag (§11.4.299, absence blocks as FAIL)"
    sha="$(git rev-parse HEAD)"; branch="$(git rev-parse --abbrev-ref HEAD)"
    bash "$p" --repo "$PROJECT_ROOT" --branch "$branch" --sha "$sha" >"$RUN_TMP"/parity.log 2>&1; prc=$?
    if [ "$prc" -ne 0 ]; then
        tail -12 "$RUN_TMP"/parity.log 2>/dev/null | sed 's/^/      /' >&2
        die 1 "upstream parity not proven (verify_upstream_parity.sh exit $prc; 2 means could not determine and is never a pass) — refusing the tag (§11.4.299)"
    fi
    grep -q '^RESULT:' "$RUN_TMP"/parity.log || die 1 "upstream parity not proven: the verifier exited 0 but printed no RESULT line, so nothing was read back — refusing the tag (§11.4.299)"
    PARITY_VERDICT="every upstream reads ${sha:0:12} (the commit tagged next) on $branch (verify_upstream_parity.sh exit 0)"
    say "upstream parity: $PARITY_VERDICT"
}
# The state of the tag in hand, from READ facts only: a fresh --qa-after-tag cut is pending by definition; a --publish-only
# run re-reads the tag object and its per-tag record (N4), so republishing an unconfirmed tag cannot drop the label and
# republishing a confirmed one does not claim a pending state. An unreadable tag is a refusal, never "not pending".
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    _pt="$(git -C "$PROJECT_ROOT" for-each-ref --format='%(objecttype)%09%(*objectname)%09%(contents:subject)' "refs/tags/$TAG" 2>/dev/null)" \
        || die 1 "--publish-only: cannot read the tag object of $TAG"
    [ -n "$_pt" ] || die 1 "--publish-only: the tag listing for $TAG returned nothing"
    IFS=$'\t' read -r _pty _ptsha _ptsubj <<<"$_pt"
    if [ "$_pty" = tag ]; then
        case "$_ptsubj" in
            *"$QA_PENDING_TEXT"*)
                if qa_record_check "$RELEASE_EVIDENCE_DIR/manual-qa-${TAG//\//_}.confirmed" "$_ptsha" >/dev/null; then QA_PENDING_NOW=0; else QA_PENDING_NOW=1; fi ;;
        esac
    fi
else
    QA_PENDING_NOW="$QA_AFTER_TAG"
fi

# ---------------------------------------------------------------- record a finished retest
# A retest that ran OUTSIDE this engine (the conductor running run_full_suite.sh directly, as §11.4.89
# wants for a multi-hour op) still has to be recordable, or three hours of real work produces no evidence.
# This mode consumes the finished log and REFUSES anything that is not a real PASS on the CURRENT commit:
# a record is only as good as the artefact behind it.
if [ -n "$RECORD_EVIDENCE_FROM" ]; then
    [ -f "$RECORD_EVIDENCE_FROM" ] || die 2 "--record-retest-evidence: no such log: $RECORD_EVIDENCE_FROM"
    # CON-2022: the log prints an ABBREVIATED head (run_full_suite.py: head_s[:12]) on its own line, at column 0,
    # ended by a space or the end of the line. The capture is anchored to that line shape, so a value with any
    # other character after the hex run (`<hex>-dirty`, `<hex>G`) captures nothing, and a line that merely QUOTES
    # the token (a gap line, a path) never counts.
    log_head="$(sed -n 's/^identity: head=\([0-9a-f]*\)\( .*\)\{0,1\}$/\1/p' "$RECORD_EVIDENCE_FROM" | head -1)"
    log_dirty="$(sed -n 's/^identity: head=[^ ]* .*dirty=\([^ ]*\).*$/\1/p' "$RECORD_EVIDENCE_FROM" | head -1)"
    log_verdict="$(grep -E '^RESULT:' "$RECORD_EVIDENCE_FROM" | tail -1)"
    now_head="$(head_commit)"
    # Only the runner's section 11.4.40 retest verdict is recordable: PASS-FULL, the one word of class "retest" in
    # RETEST_RESULTS of scripts/full_suite/run_full_suite.py (tests/release/test_release_all.sh section Q checks
    # this word against that table). Every RESULT line of the runner carries "exit-code-only-PASS=" in its tail, so
    # a substring test for PASS accepted FAIL, PARTIAL-* and PASS-FULL-WITH-KNOWN too (CON-2022 review F1).
    # PASS-FULL-WITH-TOPOLOGY-GAPS (operator decision 2026-12-24, option D) is the one other recordable word: every SKIP
    # unit was a member of the reviewed topology map. It is accepted only with its gap list (checked below) and the
    # record names the gaps, so the release changelog can enumerate them (section 11.4.135 / 11.4.118).
    log_gaps=""
    case "$log_verdict" in
        'RESULT: PASS-FULL ('*) : ;;
        'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS ('*) log_gaps=yes ;;
        "") die 1 "--record-retest-evidence: the log has no RESULT: line, so it proves nothing (file: $RECORD_EVIDENCE_FROM)" ;;
        *) die 1 "--record-retest-evidence: the log's verdict is not a full retest (RESULT: PASS-FULL): $log_verdict" ;;
    esac
    # One log = one run (CON-2022 review G1): every fact below must come from the SAME run as the verdict. A log
    # that holds two runs (appended with >> or tee -a, a shared path) could otherwise pair a FAILED or killed run
    # of HEAD with another run's PASS-FULL. The runner prints exactly one header and one identity line at column 0
    # per run, and its PASS-FULL line ends with "; <identity>)", the identity of the run that produced it.
    n_hdr="$(grep -c '^full-suite runner ' "$RECORD_EVIDENCE_FROM")"
    n_id="$(grep -c '^identity: ' "$RECORD_EVIDENCE_FROM")"
    [ "$n_hdr" = 1 ] && [ "$n_id" = 1 ] \
        || die 1 "--record-retest-evidence: the log holds $n_hdr runner header(s) and $n_id identity line(s); exactly one run per log is accepted, so a verdict cannot be paired with another run's identity"
    log_ident="$(sed -n 's/^identity: //p' "$RECORD_EVIDENCE_FROM" | head -1)"
    log_ident="${log_ident%$'\r'}"
    case "${log_verdict%$'\r'}" in
        *"; ${log_ident})") : ;;
        *) die 1 "--record-retest-evidence: the verdict line does not end with the identity of the run in this log ($log_ident); the verdict and the identity are not from the same run" ;;
    esac
    topo_n=0
    if [ -n "$log_gaps" ]; then
        # The verdict line says how many gaps it counted ("... all N skipped member(s) on the reviewed topology map");
        # the log must carry exactly that many TOPOLOGY-SKIP lines, no UNMAPPED-SKIP line, and the map line, so a
        # verdict word pasted over a log with a different gap set is refused.
        claimed="$(printf '%s' "$log_verdict" | sed -n 's/.* all \([0-9][0-9]*\) skipped member(s) on the reviewed topology map .*/\1/p')"
        topo_n="$(grep -c '^TOPOLOGY-SKIP  ' "$RECORD_EVIDENCE_FROM")"
        case "$claimed" in ''|*[!0-9]*) die 1 "--record-retest-evidence: the PASS-FULL-WITH-TOPOLOGY-GAPS line does not state its gap count" ;; esac
        [ "$claimed" -ge 1 ] && [ "$claimed" = "$topo_n" ] \
            || die 1 "--record-retest-evidence: the verdict claims $claimed topology gap(s) but the log lists $topo_n TOPOLOGY-SKIP line(s)"
        ! grep -q '^UNMAPPED-SKIP  ' "$RECORD_EVIDENCE_FROM" \
            || die 1 "--record-retest-evidence: the log lists an UNMAPPED-SKIP unit, so the gaps verdict cannot stand"
        # review F1: the verdict must rest on the COMMITTED reviewed map, not on any map the runner was handed.
        gaps_log_vs_committed_map "$RECORD_EVIDENCE_FROM" "--record-retest-evidence"
    fi
    grep -Eq '^full-suite runner .* mode=full( |$)' "$RECORD_EVIDENCE_FROM" \
        || die 1 "--record-retest-evidence: the log does not show a full-mode run (no 'full-suite runner ... mode=full' line); a default-set run did not execute the heavy units, so it is not a section 11.4.40 retest"
    [ -n "$log_head" ] || die 1 "--record-retest-evidence: the log does not record the commit it ran against (no well-formed 'identity: head=' line), so it cannot be tied to a tree"
    [ "$log_dirty" = clean ] \
        || die 1 "--record-retest-evidence: the log's identity line records dirty=${log_dirty:-<none>}: the code that ran was not the commit"
    # Prefix match, never equality (the log carries an abbreviation) and never a shorter prefix than the printed
    # length: 12 hex characters of a 40/64-hex id. HEAD itself must be a full id, else nothing can be compared.
    case "$now_head" in
        *[!0-9a-f]*|"") die 1 "--record-retest-evidence: HEAD is not a full hexadecimal commit id ($now_head), so the log cannot be tied to it" ;;
    esac
    [ "${#now_head}" -ge 40 ] || die 1 "--record-retest-evidence: HEAD is not a full commit id ($now_head)"
    if [ "${#log_head}" -lt "$RETEST_HEAD_MIN_LEN" ]; then
        die 1 "--record-retest-evidence: the log records head=$log_head (${#log_head} characters); at least $RETEST_HEAD_MIN_LEN are required to tie it to a commit, and a shorter abbreviation is ambiguous"
    fi
    # A value longer than HEAD can never be a prefix of it, so this one test also refuses over-long values.
    if [ "${now_head#"$log_head"}" = "$now_head" ]; then
        die 1 "--record-retest-evidence: the log ran against $log_head but HEAD is $now_head — recording it would assert a retest of code that was not retested"
    fi
    if [ -n "$(git -C "$PROJECT_ROOT" status --porcelain 2>/dev/null)" ]; then
        die 1 "--record-retest-evidence: the working tree is dirty; a retest of a clean commit cannot vouch for uncommitted changes"
    fi
    mkdir -p "$RELEASE_EVIDENCE_DIR" || die 1 "cannot create $RELEASE_EVIDENCE_DIR"
    TOPO_GAPS_FILE="$RELEASE_EVIDENCE_DIR/retest-topology-gaps.txt"
    if [ -n "$log_gaps" ]; then
        printf '{"commit":"%s","rc":13,"at":"%s","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":%s,"log":"%s"}\n' \
            "$now_head" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$topo_n" "$RECORD_EVIDENCE_FROM" >"$RETEST_EVIDENCE" \
            || die 1 "cannot write $RETEST_EVIDENCE"
        grep '^TOPOLOGY-SKIP  ' "$RECORD_EVIDENCE_FROM" >"$TOPO_GAPS_FILE" \
            || die 1 "cannot write $TOPO_GAPS_FILE"
    else
        printf '{"commit":"%s","rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy","log":"%s"}\n' \
            "$now_head" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$RECORD_EVIDENCE_FROM" >"$RETEST_EVIDENCE" \
            || die 1 "cannot write $RETEST_EVIDENCE"
        rm -f "$TOPO_GAPS_FILE"   # a stale gap list from an earlier record must never sit beside a clean PASS-FULL
    fi
    printf 'recorded §11.4.40 retest evidence from a real PASS log:\n  %s\n  names commit %s\n' \
        "${RETEST_EVIDENCE#$PROJECT_ROOT/}" "$now_head"
    if [ -n "$log_gaps" ]; then
        printf 'VERDICT: PASS-FULL-WITH-TOPOLOGY-GAPS — %s member(s) were NOT run on this host (honest topology gaps, section 11.4.118).\n' "$topo_n"
        printf 'The release changelog MUST enumerate them (render_release_entry.py --gaps FILE refuses a retest_statement that does not, and the tagging gate refuses a changelog that omits one); list:\n  %s\n' \
            "${TOPO_GAPS_FILE#$PROJECT_ROOT/}"
        sed 's/^/  /' "$TOPO_GAPS_FILE"
    fi
    printf 'NOTE: a FULL label still additionally requires the HUMAN §11.4.185 record —\n  %s\n' \
        "${QA_EVIDENCE#$PROJECT_ROOT/}"
    exit 0
fi

# ---------------------------------------------------------------- --confirm-manual-qa: the post-tag human confirmation
# §11.4.185 is a HUMAN act. The engine never decides it: it records what a human states, only after a yes read from
# a terminal, only for an existing tag reachable from HEAD, and it never overwrites a record, commits, pushes or
# tags. HONEST LIMIT: the guard proves that a TERMINAL answered, not WHO sat at it. A pseudo-terminal driven by an
# automated process passes it (the test suite does exactly that), so the record carries `independence: unverified`
# and `engine-written: yes`, and the operator's approval of an engine-written §11.4.185 record (§11.4.66) is PENDING.
# The record names the TAGGED commit, so the unchanged evidence parser reads it, and it goes stale by the same rule
# as any other evidence when the code changes after it.
if [ -n "$CONFIRM_QA_TAG" ]; then
    qtag="$CONFIRM_QA_TAG"
    qsingle() { case "$2" in *$'\n'*|*$'\r'*) die 2 "--confirm-manual-qa: $1 must be a single line" ;; esac; }
    qsingle reviewer "$QA_REVIEWER"; qsingle what "$QA_WHAT"; qsingle findings "$QA_FINDINGS"
    ! placeholder_value "$QA_REVIEWER" || die 2 "--confirm-manual-qa: --reviewer must name the human who ran the QA (not empty, not UNCONFIRMED, not a placeholder such as TBD or <id>)"
    ! placeholder_value "$QA_WHAT" || die 2 "--confirm-manual-qa: --what must state the build and flows tested (not empty, not UNCONFIRMED, not a placeholder such as TBD)"
    # the tag name becomes part of a file name: refuse one that cannot, BEFORE anything is written
    case "$qtag" in ""|*/*|*[[:space:]]*|.*) die 2 "--confirm-manual-qa: tag '$qtag' cannot be used in a file name (it is empty, starts with '.', or contains '/' or whitespace); nothing was written" ;; esac
    git rev-parse -q --verify "refs/tags/$qtag" >/dev/null 2>&1 \
        || die 2 "--confirm-manual-qa: tag '$qtag' does not exist in this checkout"
    qsha="$(git -C "$PROJECT_ROOT" rev-parse "refs/tags/$qtag^{commit}" 2>/dev/null)" \
        || die 2 "--confirm-manual-qa: cannot resolve the commit of tag '$qtag'"
    git -C "$PROJECT_ROOT" merge-base --is-ancestor "$qsha" HEAD 2>/dev/null \
        || die 2 "--confirm-manual-qa: the commit of '$qtag' ($qsha) is not an ancestor of HEAD; run this from a checkout that contains the tag"
    q_tag_file="$RELEASE_EVIDENCE_DIR/manual-qa-$qtag.confirmed"
    [ ! -e "$q_tag_file" ] || die 1 "--confirm-manual-qa: ${q_tag_file#$PROJECT_ROOT/} already exists; a confirmation is never overwritten"
    {
        printf '\n  Record the HUMAN §11.4.185 manual-QA confirmation:\n'
        printf '    tag       %s (commit %s)\n    reviewer  %s\n    what      %s\n    findings  %s\n' "$qtag" "$qsha" "$QA_REVIEWER" "$QA_WHAT" "$QA_FINDINGS"
        printf '  This asserts that YOU ran the flows on that build. It writes files only; nothing is committed, pushed or tagged.\n'
    } >&2
    qreply=""
    if [ -t 0 ]; then
        read -r -p '  Record it? [y/N] ' qreply || qreply=""
    else
        if ! { exec 3<>/dev/tty; } 2>/dev/null; then
            die 2 "no terminal to confirm on — the manual-QA record is a human act and cannot be written without an interactive yes"
        fi
        if ! read -r -p '  Record it? [y/N] ' qreply <&3; then qreply=""; fi
        exec 3>&-
    fi
    case "$qreply" in
        y|Y|yes|YES) : ;;
        "") die 2 "no answer on the confirmation prompt — nothing was written" ;;
        *) die 1 "aborted — nothing was written" ;;
    esac
    mkdir -p "$RELEASE_EVIDENCE_DIR" || die 1 "cannot create $RELEASE_EVIDENCE_DIR"
    q_tmp="$(mktemp "$RELEASE_EVIDENCE_DIR/.manual-qa.XXXXXX")" || die 1 "cannot create a temp file in $RELEASE_EVIDENCE_DIR"
    # `commit:` is the FIRST line on purpose: the evidence parser takes the first match, and the free-text fields
    # below are written after it so they can never shadow it.
    printf 'commit: %s\ntag: %s\ndate: %s\nreviewer: %s\nwhat: %s\nfindings: %s\nrecorded-by: release_all.sh --confirm-manual-qa after a yes read from a terminal\nindependence: unverified — no independence tier of the closed set instance|model|capability is established: the engine proved only that a terminal answered the prompt, not who sat at it\nengine-written: yes — NOT accepted by the release gates until an operator approval exists (engine-written-qa-approval.txt, §11.4.66); that approval is PENDING\n' \
        "$qsha" "$qtag" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$QA_REVIEWER" "$QA_WHAT" "$QA_FINDINGS" >"$q_tmp" \
        || { rm -f "${q_tmp:?}"; die 1 "cannot write the record"; }
    # per-tag file first (a failure leaves the latest record untouched), then the latest copy; the temp file never stays
    if mv -f "$q_tmp" "$q_tag_file" && cp "$q_tag_file" "$QA_EVIDENCE"; then :; else rm -f "${q_tmp:?}"; die 1 "cannot place the record"; fi
    # read the written record back: the commit line it holds must be the tagged commit, or something went wrong in the write
    [ "$(evidence_commit "$q_tag_file" commit)" = "$qsha" ] || die 1 "the written record does not read back with the tagged commit $qsha: ${q_tag_file#$PROJECT_ROOT/}"
    printf 'recorded the human §11.4.185 confirmation for %s:\n  %s\n  %s\n  names commit %s\nNOTE: nothing was committed, pushed or tagged; land these two files through the normal pull request.\nNOTE: this record is engine-written: the release gates do NOT accept it until an operator approval exists (engine-written-qa-approval.txt; that decision is PENDING).\n' \
        "$qtag" "${q_tag_file#$PROJECT_ROOT/}" "${QA_EVIDENCE#$PROJECT_ROOT/}" "$qsha"
    exit 0
fi

# ---------------------------------------------------------------- phase 1: preflight
log "1/8 PREFLIGHT"
say "project:     $PROJECT_NAME ($PROJECT_ROOT)"
say "constitution: $([ "$IS_CONSTITUTION" -eq 1 ] && echo 'this project IS the Constitution' || echo "$CONSTITUTION_ROOT")"
say "current tag: $CUR_TAG"
say "next tag:    $NEXT_TAG"
say "release tag: $TAG ($CLASS)"
[ "$QA_AFTER_TAG" -eq 0 ] || say "manual QA:   deferred until after the tag — $QA_PENDING_TEXT"
[ -n "$CONF_FILE" ] && say "config:      $CONF_FILE" || say "config:      none — targets derived from the git remotes"
say "distinct repository URLs: $(printf '%s\n' "${T_SLOT[@]}" | sort -u | wc -l | tr -d ' ')"
for v in $(printf '%s\n' "${T_VAR[@]}" | sort -u); do say "token $v: $(tok_state "$v")"; done
say "platform filter: ${PLATFORMS}"
_usable=0; _unusable=0; _gh_skipped=0
for i in "${!T_SLOT[@]}"; do
    want_platform "${T_PLAT[$i]}" || continue
    _ok=0
    [ "$(cred_state "${T_PLAT[$i]}" "${T_VAR[$i]}")" = present ] && _ok=1
    # CodeCommit carries no HTTP token: it is usable only when the AWS CLI is present
    [ "${T_PLAT[$i]}" = codecommit ] && { command -v aws >/dev/null 2>&1 && _ok=1 || _ok=0; }
    if [ "$_ok" -eq 1 ]; then
        say "target: ${T_PLAT[$i]} ${T_SLOT[$i]}  [will publish]"
        _usable=$((_usable+1))
    else
        say "target: ${T_PLAT[$i]} ${T_SLOT[$i]}  [SKIP — $(cred_names "${T_PLAT[$i]}" "${T_VAR[$i]}") absent]"
        _unusable=$((_unusable+1))
        [ "${T_PLAT[$i]}" = github ] && _gh_skipped=1
    fi
done
say "publishable targets: ${_usable} of $((_usable+_unusable)) (the rest are skipped, not failures)"
if [ "$PUBLISH" -eq 1 ] && [ "$_usable" -eq 0 ] && [ "$_unusable" -gt 0 ]; then
    say "NOTE: no configured platform has a usable credential — this run will TAG and open the next cycle"
    say "      but will NOT publish a platform release. Add a token to ~/api_keys.sh to change that."
fi
if [ "$PUBLISH" -eq 1 ] && [ "$_gh_skipped" -eq 1 ]; then
    say "NOTE: a GitHub target has no credential — $GITHUB_CRED_HINT"
fi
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
make_notes() { # build the release notes body, then assert it says something
    NOTES="$RUN_TMP/release_notes_${TAG//\//_}.md"
    local body="" clog="$PROJECT_ROOT/$CHANGELOG_REL"
    # Release notes must be EXHAUSTIVE (§11.4.30/§11.4.41). One release shipped a 49-byte "log" — a heading
    # and nothing else — so the body is generated from the commit range whenever the generator is present.
    local _gen="$SCRIPT_DIR/release_changelog.py"
    if [ -f "$_gen" ]; then
        body="$(python3 "$_gen" "$PROJECT_ROOT" "$TAG" --print 2>/dev/null)" || body=""
        [ -n "$body" ] && say "release notes generated from git history ($(printf '%s' "$body" | wc -c) bytes)"
    fi
    # FALLBACKS, strictly only when the generator produced nothing (the first version had this if/else
    # INVERTED, so a successful generated log was overwritten by the short git-log fallback — the exhaustive
    # log we had just built was thrown away. Caught by independent review, not by the tests.)
    if [ -z "$body" ] && [ -f "$clog" ]; then
        body="$(python3 - "$clog" "$TAG" 2>/dev/null <<'PY'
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
)" || body=""
    fi
    if [ -z "$body" ]; then
        # the PREDECESSOR of $TAG in this line, in the version grammar's order (review r3, finding F5): the
        # newest OTHER tag is not it (publishing v74 while v75 exists picked v75). `vg prev` excludes $TAG,
        # needs no tag to exist yet, and refuses a tag outside the prefix (then no previous release is named).
        # The range ends at $TAG when the tag exists (a re-publish of an older release must not list the
        # commits of later releases), at HEAD when it does not exist yet.
        local prev end=HEAD
        prev="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg prev "$TAG_PREFIX" "$TAG" 2>/dev/null)" || prev=""
        git rev-parse -q --verify "refs/tags/$TAG" >/dev/null 2>&1 && end="$TAG"
        body="### Changes"
        body="$body
$( [ -n "$prev" ] && git log --pretty='- %s' "$prev..$end" 2>/dev/null || git log --pretty='- %s' -20 "$end" 2>/dev/null )"
    fi
    case "$(printf '%s' "$body" | tr -d '[:space:]')" in
        ''|'_Nochangelogsectionfoundforthistag._')
            die 1 "release notes are empty or a placeholder — refusing to publish a blank release body for $TAG" ;;
    esac
    # A platform will refuse an oversized body (GitHub: HTTP 422 "body is too long", limit 125000). Cap it
    # and say where the rest lives — an honest truncation beats a failed publish with no release at all.
    local limit=100000
    if [ "$(printf '%s' "$body" | wc -c)" -gt "$limit" ]; then
        body="$(printf '%s' "$body" | head -c "$limit")

_Release notes truncated at ${limit} characters. The full entry is in \`$CHANGELOG_REL\`._"
        say "release notes truncated to ${limit} characters (the platform limits the body)"
    fi
    local _qa_note=""
    [ "$QA_PENDING_NOW" -eq 0 ] || _qa_note="**$QA_PENDING_TEXT.** The human §11.4.185 record follows the tag; its findings become the next release's scope.

"
    printf '%s (%s) — released %s\n\n%s%s\n' "$TAG" "$CLASS" "$(date -u +%Y-%m-%d)" "$_qa_note" "$body" >"$NOTES"
}

# ---------------------------------------------------------------- publish READ-BACK
# A successful create is a CLAIM, not proof. `gh release create` exits 0, and every REST/GitLab/Gitea/
# GitFlic/GitVerse/Gitee path answers 200/201, for a release that is a DRAFT (invisible to every reader),
# for one created at a DIFFERENT tag, and for one whose body the provider silently dropped. Reporting PASS
# on the status alone is exactly the success-without-confirmation bluff §11.4 / §11.4.1 forbid, so every
# create is READ BACK and compared with what was claimed (§11.4.201(2): a false-negative PASS is a bluff):
#
#   * the release is readable at the tag that was just created (absent ⇒ FAIL, the create produced nothing);
#   * its tag matches EXACTLY (a different tag is a different release);
#   * it is NOT a draft (a draft is not released, whatever the status code said);
#   * its body is non-empty and within a tolerant band of what was sent (a provider that ate the body, or
#     replaced it, published something we did not write);
#   * where the provider carries the flag, its pre-release flag matches the release class.
#
# When the read-back cannot be PERFORMED — endpoint absent, provider ambiguous, response unparseable, the
# provider reports no such field — the verdict is UNCONFIRMED, never PASS: absence of proof is not proof
# (§11.4.6), and an invented PASS here is the very defect this block exists to remove.
#
# The endpoints are the ones already measured by this repository in scripts/forge/providers/*.sh (same APIs,
# same project), reused rather than re-derived; that file is also where the GitHub draft-invisibility fact
# comes from. Bounded, opt-in retries exist because a provider may need a moment before a freshly created
# object is readable: one read would turn propagation lag into a false FAIL (§11.4.201(1)).
RB_TRIES="${RELEASE_READBACK_TRIES:-2}"; case "$RB_TRIES" in ''|*[!0-9]*|0) RB_TRIES=2 ;; esac
RB_DELAY="${RELEASE_READBACK_DELAY:-1}"; case "$RB_DELAY" in ''|*[!0-9]*) RB_DELAY=1 ;; esac
RB_VERDICT=""     # PASS | FAIL | UNCONFIRMED, set by read_back / the rb_fetch_* helpers
RB_DETAIL=""      # the detail that travels with it
RB_FETCHED=0       # 1 only when a release object is sitting in $RUN_TMP/rb.json ready to be judged
RB_PRE=no          # yes | no | na — what the release class claims about the pre-release flag
# A renamed repository is a LIVE state of this project's own upstreams, so the read-back MUST follow it:
# `vasic-digital/HelixConstitution` was renamed to `vasic-digital/helix_constitution` and the API answers a
# deterministic 301 on every read (measured 2026-12-07: `301 → /repositories/1250168567`, N=3). Without -L the
# read-back received the 301 ITSELF, fell into a fetcher's `*)` catch-all and reported UNCONFIRMED — a
# §11.4.201(2) false negative in which the INSTRUMENT, not the provider, was blind, while the create (which
# follows the redirect) worked. Hence two rules: follow redirects, and if a 3xx still comes back (the budget
# below exhausted, or a 3xx with no Location) name it through rb_redirect_verdict — never a catch-all.
RB_MAX_REDIRS="${RELEASE_READBACK_MAX_REDIRS:-5}"; case "$RB_MAX_REDIRS" in ''|*[!0-9]*) RB_MAX_REDIRS=5 ;; esac

rb_curl() { # out-file url [curl args...] -> the HTTP status, or an empty string when no answer arrived
    local out="$1" url="$2"; shift 2
    local w
    # -L follows 301/302/303/307/308, so what gets judged is the status of the RELEASE OBJECT and not of the
    # redirect notice; %{redirect_url} is captured so an unfollowable redirect can be NAMED rather than guessed.
    w="$(curl -sS -L --max-redirs "$RB_MAX_REDIRS" -o "$out" \
            -w '%{http_code} %{redirect_url}' --max-time 30 "$@" "$url" 2>/dev/null)"
    # The redirect target travels through a FILE, not a variable: every caller runs this inside a command
    # substitution, and a variable set in a subshell never reaches the caller — a global would read as empty
    # for ever and the 3xx detail would silently lose the one fact it exists to report (measured: exactly that).
    printf '%s' "${w#* }" >"$out.redirect"
    printf '%s' "${w%% *}"
}

rb_redirect_verdict() { # status redirect-url-file -> RB_VERDICT/RB_DETAIL for a 3xx the read-back could not follow
    # An unfollowed redirect is a STALE SLOT, not a statement about the release: the detail says so in as many
    # words, so this FAIL can never be read as 'the release is absent' and the cause is not left to be guessed.
    local code="$1" loc=""
    [ -s "$2" ] && loc="$(cat "$2" 2>/dev/null)"
    RB_VERDICT=FAIL
    if [ -n "$loc" ]; then
        RB_DETAIL="the read-back was NOT performed: the endpoint answers HTTP $code redirecting to $loc and that redirect could not be followed (RELEASE_READBACK_MAX_REDIRS=$RB_MAX_REDIRS) — the configured slot is stale (the repository was renamed upstream), which is NOT a verdict on the release; point TARGET at the canonical name"
    else
        RB_DETAIL="the read-back was NOT performed: the endpoint answers HTTP $code and reported no redirect target, so there is nothing to follow — the configured slot or the API base is wrong, which is NOT a verdict on the release"
    fi
}

rb_get_json() { # out-file url [args...] -> the last HTTP status (retried only when NO answer arrived)
    local out="$1" url="$2"; shift 2
    local code="" i
    for ((i = 1; i <= RB_TRIES; i++)); do
        code="$(rb_curl "$out" "$url" "$@")"
        [ -n "$code" ] && break
        [ "$i" -lt "$RB_TRIES" ] && sleep "$RB_DELAY"
    done
    printf '%s' "$code"
}

read_back() { # provider readback-json payload-file payload-kind(json|text) -> RB_VERDICT/RB_DETAIL
    local prov="$1" rbf="$2" pl="$3" kind="${4:-json}" out
    RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back was not performed"
    if [ ! -s "$rbf" ]; then
        RB_DETAIL="the read-back returned no response body, so nothing could be checked"
        return 0
    fi
    out="$(python3 - "$prov" "$rbf" "$pl" "$kind" "$TAG" "$RB_PRE" <<'PY'
import json, sys
prov, rb_path, payload_path, kind, tag, pre = sys.argv[1:7]
# field names per provider, taken from the measured provider contracts (scripts/forge/providers/*.sh):
# (tag field, body field, draft field, pre-release field). None = the provider has no such field.
FIELDS = {
    'github':   ('tag_name', 'body',        'draft', 'prerelease'),
    'gitea':    ('tag_name', 'body',        'draft', 'prerelease'),
    'gitverse': ('tag_name', 'body',        'draft', 'prerelease'),
    'gitee':    ('tag_name', 'body',        'draft', 'prerelease'),
    'gitlab':   ('tag_name', 'description', None,    None),
    'gitflic':  ('tagName',  'description', None,    'preRelease'),
}
tagf, bodyf, draftf, pref = FIELDS[prov]


def load(path):
    with open(path, 'rb') as fh:
        return json.loads(fh.read().decode('utf-8', 'replace'))


try:
    rb = load(rb_path)
except Exception:
    sys.stdout.write('UNCONFIRMED\tthe read-back response is not JSON, so nothing in it can be checked')
    raise SystemExit
if not isinstance(rb, dict):
    sys.stdout.write('UNCONFIRMED\tthe read-back response is not a release object')
    raise SystemExit
if tagf not in rb:
    sys.stdout.write('UNCONFIRMED\tthe read-back response carries no release object '
                     '(no %s field), so it can neither confirm nor refute the claim' % tagf)
    raise SystemExit

# How many bytes of body were actually SENT: the payload's own body field, or the notes file for the `gh`
# leg. A body we cannot measure makes the length check unverifiable — it never silently passes.
sent = None
try:
    if kind == 'text':
        with open(payload_path, 'rb') as fh:
            sent = len(fh.read())
    else:
        sent = len(load(payload_path).get(bodyf) or '')
except Exception:
    sent = None

verified, unverified, fails = [], [], []

got_tag = rb.get(tagf)
if got_tag != tag:
    fails.append('tag mismatch: sent %r, the provider reports %r' % (tag, got_tag))
else:
    verified.append('tag')

if draftf:
    draft = rb.get(draftf)
    if draft is True:
        fails.append('the release is a DRAFT — invisible to users until it is published, so it is not released')
    elif draft is False:
        verified.append('not-a-draft')
    else:
        unverified.append('draft state (no %s field in the response)' % draftf)

body = rb.get(bodyf)
if not isinstance(body, str):
    unverified.append('body (no %s field in the response)' % bodyf)
elif body.strip() == '':
    fails.append('the release body is EMPTY — the release that was published is not the one that was sent')
elif sent is not None and (len(body) < sent * 0.5 or len(body) > sent * 2 + 4096):
    fails.append('body length is off: sent %d bytes, read back %d' % (sent, len(body)))
elif sent is not None:
    verified.append('body %d/%d bytes' % (len(body), sent))
else:
    unverified.append('body length (what was sent could not be measured)')

if pref:
    flag = rb.get(pref)
    if pre == 'na':
        unverified.append('pre-release flag (this provider has no such flag)')
    elif flag is None:
        unverified.append('pre-release flag (no %s field in the response)' % pref)
    elif bool(flag) is not (pre == 'yes'):
        fails.append('pre-release flag mismatch: the class is %s, the provider reports %s'
                     % ('prerelease' if pre == 'yes' else 'release',
                        'prerelease' if flag else 'release'))
    else:
        verified.append('pre-release flag')

if fails:
    sys.stdout.write('FAIL\t' + '; '.join(fails))
elif unverified:
    sys.stdout.write('UNCONFIRMED\tverified %s; NOT verifiable: %s'
                     % (', '.join(verified) or 'nothing', ', '.join(unverified)))
else:
    sys.stdout.write('PASS\tread back: %s' % ', '.join(verified))
PY
)" || out=""
    case "$out" in
        PASS$'\t'*|FAIL$'\t'*|UNCONFIRMED$'\t'*)
            RB_VERDICT="${out%%$'\t'*}"; RB_DETAIL="${out#*$'\t'}" ;;
        *)
            RB_VERDICT=UNCONFIRMED
            RB_DETAIL="the read-back verdict could not be computed (the response is not a release object)" ;;
    esac
    return 0
}

# ---- per-provider read-back fetchers: they only FETCH (and decide whether fetching is possible at all);
# the judging is read_back's job, so every provider is held to the same claims.
rb_fetch_github() { # base slot token
    local base="${1%/}" slot="$2" tok="$3" code lcode found
    code="$(rb_get_json "$RUN_TMP/rb.json" "$base/repos/$slot/releases/tags/$TAG" \
        -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.github+json')"
    case "$code" in
        200) RB_FETCHED=1; return 0 ;;
        404) ;;                                  # absent — or a DRAFT, which is invisible here
        '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET got no HTTP answer (the create may have landed)"; return 0 ;;
        3??) rb_redirect_verdict "$code" "$RUN_TMP/rb.json.redirect"; return 0 ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET answered HTTP $code"; return 0 ;;
    esac
    # A DRAFT is invisible to GET /releases/tags/<tag> (measured: scripts/forge/providers/github.sh), so the
    # 404 above is NOT proof of absence. Search the first page of the release list for a draft of THIS tag; a
    # draft found becomes the object under test and the judge fails it for being a draft.
    lcode="$(rb_get_json "$RUN_TMP/rb_list.json" "$base/repos/$slot/releases?per_page=100" \
        -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.github+json')"
    if [ "$lcode" = 200 ]; then
        found="$(python3 - "$RUN_TMP/rb_list.json" "$TAG" "$RUN_TMP/rb.json" <<'PY'
import json, sys
src, tag, dst = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    items = json.load(open(src))
except Exception:
    raise SystemExit(0)
if isinstance(items, list):
    hit = next((it for it in items if isinstance(it, dict) and it.get('tag_name') == tag
                and it.get('draft') is True), None)
    if hit is not None:
        json.dump(hit, open(dst, 'w'))
        print('draft')
PY
)"
        if [ "$found" = draft ]; then RB_FETCHED=1; return 0; fi
        RB_VERDICT=FAIL
        RB_DETAIL="the create succeeded, but no release is readable at releases/tags/$TAG (HTTP 404) and no draft of that tag is on the first page of the release list — the create did not produce a readable release"
        return 0
    fi
    RB_VERDICT=UNCONFIRMED
    RB_DETAIL="the by-tag read-back answered HTTP 404 (where a GitHub DRAFT is invisible) and the release list answered HTTP ${lcode:-no answer}, so absence could not be proven"
    return 0
}

rb_fetch_gitlab() { # base encoded-project token
    local code
    code="$(rb_get_json "$RUN_TMP/rb.json" "${1%/}/api/v4/projects/$2/releases/$TAG" -H "PRIVATE-TOKEN: $3")"
    case "$code" in
        200) RB_FETCHED=1 ;;
        404) RB_VERDICT=FAIL; RB_DETAIL="the create succeeded, but no release is readable at projects/$2/releases/$TAG (HTTP 404)" ;;
        '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET got no HTTP answer (the create may have landed)" ;;
        3??) rb_redirect_verdict "$code" "$RUN_TMP/rb.json.redirect" ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET answered HTTP $code" ;;
    esac
    return 0
}

rb_fetch_gitea() { # base slot token
    local code rcode
    code="$(rb_get_json "$RUN_TMP/rb.json" "${1%/}/api/v1/repos/$2/releases/tags/$TAG" -H "Authorization: token $3")"
    case "$code" in
        200) RB_FETCHED=1 ;;
        404) # Gitea/Forgejo answers 404 for EVERY /releases URL while the repository's Releases unit is off
             # (Codeberg ships it off), which is a configuration fact — not a proven absence (§11.4.201(1)).
             rcode="$(rb_get_json "$RUN_TMP/rb_repo.json" "${1%/}/api/v1/repos/$2" -H "Authorization: token $3")"
             if [ "$rcode" = 200 ] && grep -q '"has_releases"[[:space:]]*:[[:space:]]*false' "$RUN_TMP/rb_repo.json"; then
                 RB_VERDICT=UNCONFIRMED
                 RB_DETAIL="the repository reports has_releases=false, so no release can be read back (the create returned a success status anyway)"
             else
                 RB_VERDICT=FAIL
                 RB_DETAIL="the create succeeded, but no release is readable at releases/tags/$TAG (HTTP 404)"
             fi ;;
        '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET got no HTTP answer (the create may have landed)" ;;
        3??) rb_redirect_verdict "$code" "$RUN_TMP/rb.json.redirect" ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET answered HTTP $code" ;;
    esac
    return 0
}

rb_fetch_gitverse() { # base slot token
    local acc='application/vnd.gitverse.object+json;version=1' code lcode
    code="$(rb_get_json "$RUN_TMP/rb.json" "${1%/}/repos/$2/releases/tags/$TAG" \
        -H "Authorization: Bearer $3" -H "Accept: $acc")"
    case "$code" in
        200) RB_FETCHED=1; return 0 ;;
        404) ;;
        '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET got no HTTP answer (the create may have landed)"; return 0 ;;
        3??) rb_redirect_verdict "$code" "$RUN_TMP/rb.json.redirect"; return 0 ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET answered HTTP $code"; return 0 ;;
    esac
    lcode="$(rb_get_json "$RUN_TMP/rb_list.json" "${1%/}/repos/$2/releases?per_page=1" \
        -H "Authorization: Bearer $3" -H "Accept: $acc")"
    case "$lcode" in
        200) RB_VERDICT=FAIL
             RB_DETAIL="the create succeeded, but no release is readable at releases/tags/$TAG (HTTP 404) while the release list IS readable — the release is absent" ;;
        404) RB_VERDICT=UNCONFIRMED
             RB_DETAIL="GitVerse answers 404 for the by-tag read AND for the release list (measured ambiguity: that state cannot be told apart from 'no release yet'), so the create could not be confirmed" ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the release list answered HTTP ${lcode:-no answer}, so absence could not be proven" ;;
    esac
    return 0
}

rb_fetch_gitee() { # base slot token
    # Gitee is Gitea-shaped but authenticates with a query parameter. Its release READ endpoints are NOT
    # measured by this project, so a read-back that cannot be performed is reported UNCONFIRMED — a guess
    # about what a 404 there means would be exactly the invention this block forbids.
    local q="access_token=$3" code lcode
    code="$(rb_get_json "$RUN_TMP/rb.json" "${1%/}/repos/$2/releases/tags/$TAG?$q")"
    case "$code" in
        200) RB_FETCHED=1; return 0 ;;
        404) ;;
        '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET got no HTTP answer (the create may have landed)"; return 0 ;;
        3??) rb_redirect_verdict "$code" "$RUN_TMP/rb.json.redirect"; return 0 ;;
        *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back GET answered HTTP $code"; return 0 ;;
    esac
    lcode="$(rb_get_json "$RUN_TMP/rb_list.json" "${1%/}/repos/$2/releases?per_page=1&$q")"
    case "$lcode" in
        200) RB_VERDICT=FAIL
             RB_DETAIL="the create succeeded, but no release is readable at releases/tags/$TAG (HTTP 404) while the release list IS readable — the release is absent" ;;
        3??) rb_redirect_verdict "$lcode" "$RUN_TMP/rb_list.json.redirect" ;;
        *)   RB_VERDICT=UNCONFIRMED
             RB_DETAIL="Gitee's release read endpoints are unmeasured in this project: the create was accepted, but neither read path answered 200, so publication could not be confirmed" ;;
    esac
    return 0
}

rb_fetch_gitflic() { # base slot token
    # GitFlic has NO get-by-tag: the release list is paged through and matched on tagName (measured:
    # scripts/forge/providers/gitflic.sh, whose page cap is reused here — gitflic.ru allows 500 requests/hour).
    local base="${1%/}" slot="$2" tok="$3" p code found id capped=0
    for ((p = 0; p < 20; p++)); do
        code="$(rb_get_json "$RUN_TMP/rb_page.json" "$base/project/$slot/release?page=$p&size=50" \
            -H "Authorization: token $tok")"
        [ "$code" = 200 ] || break
        found="$(python3 - "$RUN_TMP/rb_page.json" "$TAG" "$RUN_TMP/rb.json" <<'PY'
import json, sys
src, tag, dst = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    doc = json.load(open(src))
except Exception:
    raise SystemExit(0)
rows = ((doc.get('_embedded') or {}).get('releaseTagModelList')) or []
hit = next((r for r in rows if isinstance(r, dict) and r.get('tagName') == tag), None)
if hit is not None:
    json.dump(hit, open(dst, 'w'))
    print('found')
    raise SystemExit
page = doc.get('page') or {}
num, total = page.get('number'), page.get('totalPages')
if isinstance(num, int) and isinstance(total, int) and num + 1 >= total:
    print('last')
PY
)"
        case "$found" in
            found) RB_FETCHED=1; break ;;
            last)  capped=0; break ;;
            *)     [ "$p" -lt 19 ] && capped=1 ;;
        esac
    done
    if [ "$RB_FETCHED" -eq 0 ]; then
        if [ "$capped" -eq 1 ]; then
            # Hitting the page cap is NOT absence (gitflic.ru allows 500 requests/hour, so the cap exists on
            # purpose). This is the same distinction scripts/forge/providers/gitflic.sh draws with
            # readback_page_cap — never a proven absence (§11.4.201(1)).
            RB_VERDICT=UNCONFIRMED
            RB_DETAIL="the release list was paged to the 20-page cap without a match for tag $TAG, so absence could not be proven"
            return 0
        fi
        case "$code" in
            200) RB_VERDICT=FAIL
                 RB_DETAIL="the create succeeded, but no release for tag $TAG appears in GitFlic's paged release list" ;;
            '')  RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back list request got no HTTP answer (the create may have landed)" ;;
            404) RB_VERDICT=UNCONFIRMED; RB_DETAIL="GitFlic answered 404 for its paged release list (endpoint assumption unmeasured), so the create could not be confirmed" ;;
            3??) rb_redirect_verdict "$code" "$RUN_TMP/rb_page.json.redirect" ;;
            *)   RB_VERDICT=UNCONFIRMED; RB_DETAIL="the read-back list answered HTTP $code" ;;
        esac
        return 0
    fi
    # The list row carries no description, so fetch the full object by id: without it the body claim stays
    # UNVERIFIED, which read_back reports as UNCONFIRMED rather than inventing a PASS.
    id="$(python3 - "$RUN_TMP/rb.json" <<'PY'
import json, sys
v = json.load(open(sys.argv[1])).get('id')
print(v if isinstance(v, int) or (isinstance(v, str) and v.isdigit()) else '')
PY
)"
    if [ -n "$id" ]; then
        case "$id" in *[!0-9]*) id="" ;; esac
    fi
    if [ -n "$id" ]; then
        code="$(rb_get_json "$RUN_TMP/rb_detail.json" "$base/project/$slot/release/$id" -H "Authorization: token $tok")"
        if [ "$code" = 200 ] && python3 - "$RUN_TMP/rb_detail.json" <<'PY'
import json, sys
try:
    doc = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit(1)
raise SystemExit(0 if isinstance(doc, dict) and isinstance(doc.get('description'), str) else 1)
PY
        then
            cp "$RUN_TMP/rb_detail.json" "$RUN_TMP/rb.json"
        fi
    fi
    return 0
}

# ---------------------------------------------------------------- GitHub (gh, then REST fallback)
publish_github() { # base slot tokenvar
    local base="${1:-https://api.github.com}" slot="$2" var="${3:-GITHUB_TOKEN_PR_WRITE}" tok used_gh=0
    # The default variable resolves through the documented name order (github_token); a CUSTOM variable a
    # config TARGET declares is honoured exactly as declared and never widened to the default names.
    if [ "$var" = "GITHUB_TOKEN_PR_WRITE" ]; then tok="$(github_token)"
    else tok="${!var:-}"; fi
    [ -n "$tok" ] || { rec "github:$slot" SKIP "$(cred_names github "$var") absent — $GITHUB_CRED_HINT"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        RB_PRE=no; [ "$CLASS" = prerelease ] && RB_PRE=yes
        if command -v gh >/dev/null; then
            if GH_TOKEN="$tok" gh release create "$TAG" --repo "$slot" --title "$TAG" \
                   --notes-file "$NOTES" $( [ "$CLASS" = prerelease ] && printf '%s' '--prerelease' ) \
                   >"$RUN_TMP"/gh_release.log 2>&1; then
                # `gh` exiting 0 is a CLAIM: a DRAFT, a release at a different tag and a release whose body it
                # dropped all exit 0. Read the release back and report what the API actually says.
                RB_FETCHED=0
                rb_fetch_github "$base" "$slot" "$tok"
                [ "$RB_FETCHED" -eq 1 ] && read_back github "$RUN_TMP/rb.json" "$NOTES" text
                rec "github:$slot" "$RB_VERDICT" "(gh) $RB_DETAIL"
                return
            fi
            used_gh=1
        fi
        # REST fallback — same act, same result, no CLI dependency (§11.4.27 no-fake: it is the real API)
        local code
        python3 - "$TAG" "$NOTES" "$CLASS" >"$RUN_TMP"/gh_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
sys.stdout.write(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease', "draft": False}))
PY
        code="$(curl -sS -L -o "$RUN_TMP"/gh_rest.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.github+json' \
            -H 'Content-Type: application/json' --data-binary @"$RUN_TMP"/gh_payload.json \
            "${base%/}/repos/$slot/releases")"
        case "$code" in
            201|200) RB_FETCHED=0
                     rb_fetch_github "$base" "$slot" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back github "$RUN_TMP/rb.json" "$RUN_TMP"/gh_payload.json json
                     rec "github:$slot" "$RB_VERDICT" "(REST) $RB_DETAIL" ;;
            422|409) if grep -qi 'already_exists' "$RUN_TMP"/gh_rest.json; then
                         rec "github:$slot" SKIP "already exists (HTTP $code) — idempotent re-run"
                     else
                         rec "github:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gh_rest.json | tr -d '\n')"
                     fi ;;
            401|403) rec "github:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gh_rest.json | tr -d '\n')" ;;
            *)       rec "github:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gh_rest.json | tr -d '\n')" ;;
        esac
        [ "$used_gh" -eq 1 ] && say "(gh failed; used the REST fallback)"
    else
        say "[dry-run] gh release create $TAG --repo $slot (GH_TOKEN=***)  [REST fallback available]"
    fi
}

# ---------------------------------------------------------------- GitLab (REST API — no glab leg is needed)
publish_gitlab() { # base slot tokenvar (group/project, encoded here)
    local base="${1:-https://gitlab.com}" slot="$2" var="${3:-GITLAB_TOKEN}" tok enc
    tok="${!var:-}"
    [ -n "$tok" ] || { rec "gitlab:$slot" SKIP "GITLAB_TOKEN absent"; return; }
    enc="$(printf '%s' "$slot" | sed 's|/|%2F|g')"
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        local code
        python3 - "$TAG" "$NOTES" "$CLASS" >"$RUN_TMP"/gl_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
sys.stdout.write(json.dumps({"name": tag, "tag_name": tag, "description": open(notes).read()}))
PY
        code="$(curl -sS -o "$RUN_TMP"/gl_resp.json -w '%{http_code}' -X POST \
            -H "PRIVATE-TOKEN: $tok" -H 'Content-Type: application/json' \
            --data-binary @"$RUN_TMP"/gl_payload.json \
            "${base%/}/api/v4/projects/$enc/releases")"
        case "$code" in
            201|200) # GitLab releases carry NO pre-release flag, so that part of the claim is not made here
                     RB_PRE=na; RB_FETCHED=0
                     rb_fetch_gitlab "$base" "$enc" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back gitlab "$RUN_TMP/rb.json" "$RUN_TMP"/gl_payload.json json
                     rec "gitlab:$slot" "$RB_VERDICT" "$RB_DETAIL" ;;
            409)     rec "gitlab:$slot" SKIP "already exists (409)" ;;
            400)     if grep -qi 'already exists' "$RUN_TMP"/gl_resp.json; then
                         rec "gitlab:$slot" SKIP "already exists (400)"
                     else
                         rec "gitlab:$slot" FAIL "HTTP 400: $(head -c 160 "$RUN_TMP"/gl_resp.json | tr -d '\n')"
                     fi ;;
            *)       rec "gitlab:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gl_resp.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://gitlab.com/api/v4/projects/$enc/releases (PRIVATE-TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- Gitea-family (codeberg, m3w)
publish_gitea() { # name base slot tokenvar
    local name="$1" base="$2" slot="$3" var="$4"
    local tok=""
    case "$var" in
        ''|*[!A-Za-z0-9_]*) rec "$name" SKIP "token variable name '$var' is not a valid identifier"; return ;;
        *) tok="${!var:-}" ;;
    esac
    [ -n "$tok" ] || { rec "$name" SKIP "$var absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >"$RUN_TMP"/gitea_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
sys.stdout.write(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o "$RUN_TMP"/gitea_resp.json -w '%{http_code}' -X POST \
            -H "Authorization: token $tok" -H 'Content-Type: application/json' \
            --data-binary @"$RUN_TMP"/gitea_payload.json "$base/api/v1/repos/$slot/releases")"
        case "$code" in
            201|200) RB_PRE=no; [ "$CLASS" = prerelease ] && RB_PRE=yes
                     RB_FETCHED=0
                     rb_fetch_gitea "$base" "$slot" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back gitea "$RUN_TMP/rb.json" "$RUN_TMP"/gitea_payload.json json
                     rec "$name" "$RB_VERDICT" "$RB_DETAIL" ;;
            409)     rec "$name" SKIP "already exists (409)" ;;
            403)     rec "$name" FAIL "HTTP 403: $(head -c 160 "$RUN_TMP"/gitea_resp.json | tr -d '\n')" ;;
            *)       rec "$name" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitea_resp.json | tr -d '\n')" ;;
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
publish_gitflic() { # base slot owner/project tokenvar
    local base="${1:-https://api.gitflic.ru}" slot="$2" var="${3:-GITFLIC_TOKEN}" tok="${!3:-${GITFLIC_TOKEN:-}}"
    [ -n "$tok" ] || { rec "gitflic:$slot" SKIP "$var absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" <<'PY' >"$RUN_TMP"/gitflic_payload.json
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
LIMIT = 8000          # measured 2026-12-04: 9188 bytes accepted, 282067 rejected with a 422 on "description"
body = open(notes).read()
if len(body) > LIMIT:
    body = body[:LIMIT] + "\n\n_Notes truncated; the full entry is in the repository CHANGELOG._"
sys.stdout.write(json.dumps({"title": tag, "tagName": tag, "description": body,
                  "preRelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o "$RUN_TMP"/gitflic_release.json -w '%{http_code}' -X POST \
            -H "Authorization: token $tok" -H 'Content-Type: application/json' \
            --data-binary @"$RUN_TMP"/gitflic_payload.json \
            "${base%/}/project/$slot/release")"
        case "$code" in
            200|201) RB_PRE=no; [ "$CLASS" = prerelease ] && RB_PRE=yes
                     RB_FETCHED=0
                     rb_fetch_gitflic "$base" "$slot" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back gitflic "$RUN_TMP/rb.json" "$RUN_TMP"/gitflic_payload.json json
                     rec "gitflic:$slot" "$RB_VERDICT" "$RB_DETAIL" ;;
            422|409|500) if grep -qi 'already\|exist\|duplicate' "$RUN_TMP"/gitflic_release.json; then
                             rec "gitflic:$slot" SKIP "already exists (HTTP $code)"
                         else
                             rec "gitflic:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitflic_release.json | tr -d '\n')"
                         fi ;;
            403) rec "gitflic:$slot" FAIL "HTTP 403 (token rejected: the service expects 'Authorization: token <t>')" ;;
            *)   rec "gitflic:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitflic_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST https://api.gitflic.ru/project/$slot/release (GITFLIC_TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- GitVerse (GitHub-compatible API)
# ROOT CAUSE OF EVERY EARLIER FAILURE, found by systematic investigation 2026-12-04: GitVerse REQUIRES a
# custom media type on EVERY request —
#     Accept: application/vnd.gitverse.object+json;version=1
# Without it the service answers 415 UNSUPPORTED_MEDIA_TYPE (or 400 VALIDATION_ERROR on some paths), which
# I had wrongly recorded as "the gateway refuses this host". It does not: with the documented Accept header
# the same host answers 200 for GET /repos/{owner}/{repo} and 201 for POST .../releases. The lesson is kept
# here deliberately: a 415 is a CONTENT/TYPE negotiation failure, and reading it as a network block cost a
# release cycle.
#
# Contract: api.gitverse.ru · `Authorization: Bearer <t>` · `Accept: application/vnd.gitverse.object+json;version=1`
# · no /api/v1 prefix · POST /repos/{owner}/{repo}/releases with tag_name/name/body/prerelease/draft.
publish_gitverse() { # base slot owner/repo tokenvar
    local base="${1:-https://api.gitverse.ru}" slot="$2" var="${3:-GITVERSE_TOKEN}" tok="${!3:-${GITVERSE_TOKEN:-}}"
    # GitVerse requires this custom media type on EVERY request; without it the service answers 415
    # UNSUPPORTED_MEDIA_TYPE (measured 2026-12-04 — reading that as a network block was a misdiagnosis).
    local acc='application/vnd.gitverse.object+json;version=1'
    [ -n "$tok" ] || { rec "gitverse:$slot" SKIP "$var absent"; return; }
    local url="${base%/}/repos/$slot/releases"
    if [ "$DO_IT" -eq 1 ]; then
        # PROBE FIRST. GitVerse answers HTTP 422 with the misleading message "Request body must not be empty"
        # when a release for that tag ALREADY EXISTS (measured: the same 201-able payload returns 422 once the
        # tag is released). Probing the tag first makes this idempotent by construction and keeps a re-run
        # from being reported as a payload bug.
        local exists
        exists="$(curl -sS -o "$RUN_TMP"/gitverse_probe.json -w '%{http_code}' --max-time 30 \
            -H "Authorization: Bearer $tok" -H "Accept: $acc" "$url/tags/$TAG")"
        if [ "$exists" = "200" ]; then
            rec "gitverse:$slot" SKIP "already exists (probe: GET .../releases/tags/$TAG = 200)"
            return
        fi
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >"$RUN_TMP"/gitverse_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
sys.stdout.write(json.dumps({"tag_name": tag, "name": tag, "body": open(notes).read(),
                  "prerelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o "$RUN_TMP"/gitverse_release.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $tok" -H "Accept: $acc" \
            -H 'Content-Type: application/json' --data-binary @"$RUN_TMP"/gitverse_payload.json "$url")"
        case "$code" in
            200|201) RB_PRE=no; [ "$CLASS" = prerelease ] && RB_PRE=yes
                     RB_FETCHED=0
                     rb_fetch_gitverse "$base" "$slot" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back gitverse "$RUN_TMP/rb.json" "$RUN_TMP"/gitverse_payload.json json
                     rec "gitverse:$slot" "$RB_VERDICT" "$RB_DETAIL" ;;
            409) rec "gitverse:$slot" SKIP "already exists (409)" ;;
            422) if grep -qi 'must not be empty' "$RUN_TMP"/gitverse_release.json; then
                     # the duplicate-tag signature: re-probe so the verdict rests on evidence, not a guess
                     local again
                     again="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 \
                         -H "Authorization: Bearer $tok" -H "Accept: $acc" "$url/tags/$TAG")"
                     if [ "$again" = "200" ]; then
                         rec "gitverse:$slot" SKIP "already exists (HTTP 422 on POST is GitVerse's duplicate-tag signature; GET tags/$TAG = 200)"
                     else
                         rec "gitverse:$slot" FAIL "HTTP 422 and the tag does NOT exist on GitVerse — a real payload rejection: $(head -c 160 "$RUN_TMP"/gitverse_release.json | tr -d '\n')"
                     fi
                 else
                     rec "gitverse:$slot" FAIL "HTTP 422: $(head -c 160 "$RUN_TMP"/gitverse_release.json | tr -d '\n')"
                 fi ;;
            415) rec "gitverse:$slot" FAIL "HTTP 415 — the required 'Accept: application/vnd.gitverse.object+json;version=1' was not accepted" ;;
            401|403) rec "gitverse:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitverse_release.json | tr -d '\n')" ;;
            *) rec "gitverse:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitverse_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST $url (GITVERSE_TOKEN=***; Accept: application/vnd.gitverse.object+json;version=1; probes tags/$TAG first)"
    fi
}

# Consent covers BOTH modes: a publish-only run publishes publicly just as a full release does.
confirm_release_for_mode() { confirm_release; }
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    confirm_release_for_mode
fi

# ---------------------------------------------------------------- Bitbucket Cloud
# Bitbucket Cloud has NO release object. A "release" there is a TAG plus optional files under Downloads,
# so this publisher does exactly that and says so: it verifies the tag exists on the remote and uploads the
# release notes as a download. Reporting PASS here means "the tag is published and the notes are attached",
# never "a release object was created", because the provider has no such object.
publish_bitbucket() { # base slot(workspace/repo) tokenvar
    local base="${1:-https://api.bitbucket.org/2.0}" slot="$2" var="${3:-BITBUCKET_TOKEN}" tok="${!3:-${BITBUCKET_TOKEN:-}}"
    [ -n "$tok" ] || { rec "bitbucket:$slot" SKIP "$var absent"; return; }
    local url="${base%/}/repositories/$slot"
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        local code
        code="$(curl -sS -o "$RUN_TMP"/bb_tag.json -w '%{http_code}' --max-time 30 \
            -H "Authorization: Bearer $tok" -H 'Accept: application/json' "$url/refs/tags/$TAG")"
        case "$code" in
            200) rec "bitbucket:$slot" PASS "tag present (Bitbucket has no release objects; tag verified)" ;;
            404) rec "bitbucket:$slot" FAIL "the tag is not on Bitbucket — the git push did not land (HTTP 404)" ;;
            401|403) rec "bitbucket:$slot" FAIL "HTTP $code: token rejected (needs a workspace/repo access token with repository:write)" ;;
            *) rec "bitbucket:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/bb_tag.json | tr -d '\n')" ;;
        esac
        # attach the notes as a download so the "release" has an artefact (best effort, reported)
        local dcode
        dcode="$(curl -sS -o "$RUN_TMP"/bb_dl.json -w '%{http_code}' -X POST \
            -H "Authorization: Bearer $tok" -F "files=@$NOTES;filename=$TAG.md" "$url/downloads")"
        case "$dcode" in
            200|201) say "bitbucket:$slot notes uploaded as a download" ;;
            *) say "bitbucket:$slot notes NOT uploaded (HTTP $dcode) — the tag is still published" ;;
        esac
    else
        say "[dry-run] GET $url/refs/tags/$TAG then POST $url/downloads ($var=***)"
    fi
}

# ---------------------------------------------------------------- Azure DevOps
# Azure Repos also has NO release object (releases live in Pipelines). This verifies the TAG ref and reports
# honestly. The slot is org/project/repo; auth is HTTP Basic with an empty user and the PAT as the password.
publish_azuredevops() { # base slot(org/project/repo) tokenvar
    local base="${1:-https://dev.azure.com}" slot="$2" var="${3:-AZURE_DEVOPS_TOKEN}" tok="${!3:-${AZURE_DEVOPS_TOKEN:-}}"
    [ -n "$tok" ] || { rec "azuredevops:$slot" SKIP "$var absent"; return; }
    local org project repo
    org="${slot%%/*}"; slot="${slot#*/}"; project="${slot%%/*}"; repo="${slot#*/}"
    if [ -z "$repo" ] || [ "$repo" = "$project" ]; then
        rec "azuredevops:$slot" SKIP "slot must be org/project/repo (git@ssh.dev.azure.com:v3/<org>/<project>/<repo>)"
        return
    fi
    local url="${base%/}/$org/$project/_apis/git/repositories/$repo/refs?filter=tags/$TAG&api-version=7.0"
    if [ "$DO_IT" -eq 1 ]; then
        local code
        code="$(curl -sS -o "$RUN_TMP"/az_refs.json -w '%{http_code}' --max-time 30 -u ":$tok" "$url")"
        case "$code" in
            200) if grep -q "refs/tags/$TAG" "$RUN_TMP"/az_refs.json; then
                     rec "azuredevops:$slot" PASS "tag present (Azure Repos has no release objects; tag verified)"
                 else
                     rec "azuredevops:$slot" FAIL "the tag is not in Azure Repos (API reachable, ref absent)"
                 fi ;;
            401|403) rec "azuredevops:$slot" FAIL "HTTP $code: PAT rejected (needs Code (Read & Write))" ;;
            *) rec "azuredevops:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/az_refs.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] GET $url (AZURE_DEVOPS_TOKEN=***)"
    fi
}

# ---------------------------------------------------------------- AWS CodeCommit
# CodeCommit has NO release objects either; releases are tags. It is also not an HTTP-token service: it needs
# AWS credentials and the `aws` CLI (SigV4). This verifies the tag through the AWS CLI and reports the real
# reason when the tooling or credentials are absent — never a fake PASS.
publish_codecommit() { # base("aws") slot(owner/repo or region/repo) tokenvar
    local slot="${2#/}" var="${3:-AWS_PROFILE}"
    if ! command -v aws >/dev/null 2>&1; then
        rec "codecommit:$slot" SKIP "the aws CLI is not installed — CodeCommit needs SigV4 (aws codecommit list-tags-for-resource)"
        return
    fi
    local repo="${slot##*/}"
    if [ "$DO_IT" -eq 1 ]; then
        local arn tags
        arn="$(aws codecommit get-repository --repository-name "$repo" --query 'repositoryMetadata.Arn' --output text 2>"$RUN_TMP"/aws_err.txt)"
        if [ -z "$arn" ] || [ "$arn" = "None" ]; then
            rec "codecommit:$slot" FAIL "cannot resolve the repository via the aws CLI: $(head -c 140 "$RUN_TMP"/aws_err.txt | tr -d '\n')"
            return
        fi
        tags="$(aws codecommit list-tags-for-resource --resource-arn "$arn" --query 'tags' --output json 2>/dev/null)"
        if printf '%s' "$tags" | grep -q "\"$TAG\""; then
            rec "codecommit:$slot" PASS "tag present (CodeCommit has no release objects; tag verified)"
        else
            rec "codecommit:$slot" FAIL "the tag is not on CodeCommit (git push to the CodeCommit remote may not have landed)"
        fi
    else
        say "[dry-run] aws codecommit list-tags-for-resource for $repo (AWS_PROFILE=***)"
    fi
}

# ---------------------------------------------------------------- Gitee
# Gitee is Gitea-shaped (api/v5) but authenticates with an `access_token` query parameter, not a header.
publish_gitee() { # base slot(owner/repo) tokenvar
    local base="${1:-https://gitee.com/api/v5}" slot="$2" var="${3:-GITEE_TOKEN}" tok="${!3:-${GITEE_TOKEN:-}}"
    [ -n "$tok" ] || { rec "gitee:$slot" SKIP "$var absent"; return; }
    if [ "$DO_IT" -eq 1 ]; then
        make_notes
        python3 - "$TAG" "$NOTES" "$CLASS" >"$RUN_TMP"/gitee_payload.json <<'PY'
import json, sys
tag, notes, cls = sys.argv[1], sys.argv[2], sys.argv[3]
body = open(notes).read()
if len(body) > 60000:
    body = body[:60000] + "\n\n_Notes truncated; the full entry is in the repository CHANGELOG._"
sys.stdout.write(json.dumps({"tag_name": tag, "name": tag, "body": body, "prerelease": cls == 'prerelease'}))
PY
        local code
        code="$(curl -sS -o "$RUN_TMP"/gitee_release.json -w '%{http_code}' -X POST \
            -H 'Content-Type: application/json' --data-binary @"$RUN_TMP"/gitee_payload.json \
            "${base%/}/repos/$slot/releases?access_token=$tok")"
        case "$code" in
            200|201) RB_PRE=no; [ "$CLASS" = prerelease ] && RB_PRE=yes
                     RB_FETCHED=0
                     rb_fetch_gitee "$base" "$slot" "$tok"
                     [ "$RB_FETCHED" -eq 1 ] && read_back gitee "$RUN_TMP/rb.json" "$RUN_TMP"/gitee_payload.json json
                     rec "gitee:$slot" "$RB_VERDICT" "$RB_DETAIL" ;;
            400|409|422) if grep -qi 'already\\|exist' "$RUN_TMP"/gitee_release.json; then
                             rec "gitee:$slot" SKIP "already exists (HTTP $code)"
                         else
                             rec "gitee:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitee_release.json | tr -d '\n')"
                         fi ;;
            401|403) rec "gitee:$slot" FAIL "HTTP $code: token rejected (needs projects scope)" ;;
            *) rec "gitee:$slot" FAIL "HTTP $code: $(head -c 160 "$RUN_TMP"/gitee_release.json | tr -d '\n')" ;;
        esac
    else
        say "[dry-run] POST ${base%/}/repos/$slot/releases (GITEE_TOKEN=***)"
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
            # What is about to be committed here is then PUSHED to every upstream and published, so the
            # staged set is inspected first (§11.4.30). Forbidden artefacts abort the release.
            say "pending changes to be released:"
            git status --porcelain | sed 's/^/      /'
            _forbidden="$(git status --porcelain | awk '{print $2}' \
                | grep -E '(^|/)(\.env(\..*)?|id_rsa.*|.*\.(pem|key|p12|keystore)|__pycache__/|node_modules/|.*\.(log|pyc|class|so|exe))$' || true)"
            if [ -n "$_forbidden" ]; then
                printf '%s\n' "$_forbidden" | sed 's/^/      /' >&2
                die 1 "refusing to commit/publish forbidden artefacts (§11.4.30): unstage them, add them to .gitignore, and re-run"
            fi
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
            if "$@" >"$RUN_TMP"/prep_step.log 2>&1; then say "$label: ok"
            else say "$label: WARNING ($(tail -1 "$RUN_TMP"/prep_step.log 2>/dev/null))"; fi
        else
            say "[dry-run] $label"
        fi
    }
    # Every preparation step is gated on the script existing, so this works in ANY project: a project
    # without the Constitution's tooling simply skips the steps it does not have (§11.4.96 latent binding).
    if [ -f "$PROJECT_ROOT/$CHANGELOG_REL" ]; then
        if [ "$DO_IT" -eq 1 ]; then
            _label="PROVISIONAL pre-release"; [ "$CLASS" = release ] && _label="release"
            [ "$QA_AFTER_TAG" -eq 0 ] || _label="release — $QA_PENDING_TEXT"
            # Speed wave S7: fragments in changelog.d/ are assembled into the Unreleased section BEFORE the promotion
            # (so promote collapses them into the release entry) and consumed AFTER it (only what is provably in the
            # changelog is deleted). OPT-IN: only a project that has the marker file changelog.d/.assemble uses it, so a
            # consumer with its own changelog.d/ (towncrier style) is never touched. Exit codes of the tool: 0 ok,
            # 3 BLIND (no fragments = nothing to do), anything else (invalid, usage, IO) refuses the release.
            _asm="$SCRIPT_DIR/changelog_assemble.py"; _frd="$PROJECT_ROOT/changelog.d"; _frag_used=0
            if [ -f "$_asm" ] && [ -f "$_frd/.assemble" ]; then
                if ! grep -qE '^## Unreleased([[:space:]]|$)' "$PROJECT_ROOT/$CHANGELOG_REL"; then
                    # a changelog without an Unreleased section cannot take the block; fragments already released are still consumed
                    _frag_used=1; say "CHANGELOG fragments: not assembled (no '## Unreleased' section in $CHANGELOG_REL); fragments already in it are consumed"
                else
                    python3 -I "$_asm" apply "$_frd" "$PROJECT_ROOT/$CHANGELOG_REL" >"$RUN_TMP"/frag_apply.log 2>&1; _frc=$?
                    case "$_frc" in
                        0) _frag_used=1; say "CHANGELOG fragments assembled ($(tail -1 "$RUN_TMP"/frag_apply.log))" ;;
                        3) say "CHANGELOG fragments: none (changelog.d has no fragments: $(tail -1 "$RUN_TMP"/frag_apply.log))" ;;
                        *) die 2 "CHANGELOG fragments failed (exit $_frc), release refused: $(tail -1 "$RUN_TMP"/frag_apply.log)" ;;
                    esac
                fi
            fi
            _editor="$SCRIPT_DIR/changelog_edit.py"
            if [ -f "$_editor" ] && python3 "$_editor" promote "$PROJECT_ROOT/$CHANGELOG_REL" \
                    "$TAG" "$_label" "$HANDOVER_TAG" "$(date -u +%Y-%m-%d)"; then
                :
            else
                say "CHANGELOG promotion: WARNING (changelog_edit.py failed; the tagger may refuse)"
            fi
            [ "$_frag_used" -eq 0 ] || python3 -I "$_asm" consume "$_frd" "$PROJECT_ROOT/$CHANGELOG_REL" >/dev/null 2>&1 || say "CHANGELOG fragments: WARNING (consume failed; fragments are kept, nothing is lost)"
            say "CHANGELOG promoted to '$TAG'"
        else
            say "[dry-run] promote CHANGELOG entry for $TAG"
        fi
    else
        say "no $CHANGELOG_REL — release notes will be derived from git log"
    fi
    # ORDER MATTERS. Every step that MUTATES a §11.4.60 document must run before the export pass, and the
    # badge writer must run after it: the Twins badge counts fresh .html/.pdf siblings, so writing badges
    # before the exports (or bumping revision headers after them) publishes a stale badge row — measured:
    # "twins-0/7_current" while the README said 1/7, which made tag_and_release.sh refuse the tag.
    if [ -d "$PROJECT_ROOT/docs/scripts" ] && [ -f "$PROJECT_ROOT/scripts/doc_revision_bump.sh" ]; then
        for doc in "$PROJECT_ROOT"/docs/scripts/*.md; do
            [ -f "$doc" ] || continue
            prep_step "revision header $(basename "$doc")" bash "$PROJECT_ROOT/scripts/doc_revision_bump.sh" "$doc"
        done
    fi
    if [ -x "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" ]; then
        # trackers + summaries only; the exports are regenerated once, below, after every .md writer has run
        prep_step "issues/fixed summaries" bash "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" --skip-formats
    fi
    [ -x "$PROJECT_ROOT/scripts/testing/update_readme_doc_links.sh" ] && prep_step "README doc links" bash "$PROJECT_ROOT/scripts/testing/update_readme_doc_links.sh" || true
    if [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
        prep_step "suite manifest" bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --generate-manifest --write
        prep_step "runner guide census" bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --sync-guide
    fi
    # ROOT GOVERNANCE TWINS (§11.4.60). The exporter's class set stops at the §11.4.60 class instances, so
    # Constitution/CLAUDE/AGENTS/QWEN/GEMINI/CHANGELOG have their own producer — and nothing in this engine
    # ever called it, so every release republished whatever twins happened to be on disk. Measured
    # 2026-12-05 on this tree: TWIN_DOCS_STALE=6, so the Twins badge read RED and the Readiness gauge read
    # `blocked` for a reason the release could have fixed and never did. Guarded like every other step, so a
    # project without the script (or without pandoc) simply skips it (§11.4.96).
    if [ -x "$PROJECT_ROOT/scripts/testing/sync_governance_twins.sh" ]; then
        prep_step "governance twins" bash "$PROJECT_ROOT/scripts/testing/sync_governance_twins.sh" --root "$PROJECT_ROOT"
    fi
    # one final export pass, now that nothing will change a .md again
    if [ -x "$PROJECT_ROOT/scripts/testing/export_docs_formats.sh" ]; then
        prep_step "html + pdf exports" bash "$PROJECT_ROOT/scripts/testing/export_docs_formats.sh" --root "$PROJECT_ROOT"
    elif [ -x "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" ]; then
        prep_step "html + pdf exports" bash "$PROJECT_ROOT/scripts/testing/sync_issues_docs.sh" --skip-trackers
    fi
    # a durable per-release log document (§11.4.41: docs/changelogs/<tag>.md), generated not typed
    if [ -f "$SCRIPT_DIR/release_changelog.py" ]; then
        if [ "$DO_IT" -eq 1 ]; then
            # PREPARE runs BEFORE the tag is created, so describe HEAD while still naming the tag — and the
            # document then rides INSIDE the release commit instead of being written after publication.
            if python3 "$SCRIPT_DIR/release_changelog.py" "$PROJECT_ROOT" "$TAG" --rev HEAD \
                    --out-dir "$PROJECT_ROOT/docs/changelogs" >/dev/null 2>&1; then
                say "release log written: docs/changelogs/$TAG.md"
            else
                say "release log: WARNING (generator failed; the release continues)"
            fi
        else
            say "[dry-run] write docs/changelogs/$TAG.md from git history"
        fi
    fi
    # badges LAST: they summarise the whole tree, including export freshness
    if [ -x "$PROJECT_ROOT/scripts/testing/update_readme_badges.sh" ]; then
        prep_step "README badges" bash "$PROJECT_ROOT/scripts/testing/update_readme_badges.sh" --root "$PROJECT_ROOT" --quiet
    fi

    log "4/8 VALIDATE"
    validate_fail=0
    if [ "$DO_IT" -eq 1 ]; then
        # Retest preflight (CON-PENDING-CYCLE-TIME): the cheap refusals of the multi-hour retest (recent-work artefact,
        # manifest classification) are answered first, so a missing precondition costs seconds, not the validate phase.
        if [ "$WITH_RETEST" -eq 1 ] && [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --preflight >"$RUN_TMP"/val_preflight.log 2>&1 \
                && say "retest preflight: ok" \
                || { say "retest preflight: REFUSED (nothing was run)"; tail -5 "$RUN_TMP"/val_preflight.log 2>/dev/null | sed 's/^/      /'; die 1 "retest preflight refused: fix the precondition before the hours-long run"; }
        fi
        if [ -x "$PROJECT_ROOT/scripts/badges/compute_badges.sh" ]; then
            bash "$PROJECT_ROOT/scripts/badges/compute_badges.sh" --check >"$RUN_TMP"/val_badges.log 2>&1 \
                && say "badges: ok" || { say "badges: FAILED"; tail -3 "$RUN_TMP"/val_badges.log 2>/dev/null | sed 's/^/      /'; validate_fail=1; }
        fi
        if [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --verify-manifest >"$RUN_TMP"/val_manifest.log 2>&1 \
                && say "suite manifest: ok" || { say "suite manifest: FAILED"; tail -3 "$RUN_TMP"/val_manifest.log 2>/dev/null | sed 's/^/      /'; validate_fail=1; }
        fi
        # Reviewed-digest seam (§11.4.305 gate paragraph, §11.4.240): every locked governance body must carry a digest
        # recorded by an independent review and bound to a tracked review file; a producer-recorded digest refuses the tag.
        # It runs UNCONDITIONALLY in the canonical repository and wherever a digest pack or the propagation engine exists:
        # the seam itself refuses (BLIND, rc 2) an absent or unreadable pack, so a deleted pack refuses the tag instead of
        # skipping the step (round-2 review of the §11.4.305 second structural round, finding R2-1). Only a consumer root
        # that has neither a pack nor the engine prints "not applicable"; that line is never silent.
        # Tested by running this region of the file: covenant_reviewed_digests_mutation_test.sh, cases V1-V7 and VM1-VM4.
        if [ "$IS_CONSTITUTION" -ne 1 ] && [ ! -e "$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv" ] \
            && [ ! -e "$PROJECT_ROOT/scripts/gates/lib/covenant_propagation_engine.sh" ]; then
            say "independent-review digests: not applicable (a consumer root with no digest pack and no propagation engine)"
        elif [ -x "$PROJECT_ROOT/scripts/release/lib/require_independent_digests.sh" ]; then
            bash "$PROJECT_ROOT/scripts/release/lib/require_independent_digests.sh" --root "$PROJECT_ROOT" >"$RUN_TMP"/val_digests.log 2>&1 \
                && say "independent-review digests: ok" || { say "independent-review digests: FAILED"; tail -8 "$RUN_TMP"/val_digests.log 2>/dev/null | sed 's/^/      /'; validate_fail=1; }
        else
            say "independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing or not executable)"; validate_fail=1
        fi
        if [ "$WITH_RETEST" -eq 1 ] && [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            say "heavy retest (§11.4.40) — this takes hours"
            # HELIX_RETEST_ENV_PASSTHROUGH names an OUT-OF-TREE passthrough file (see config/full_suite_env_passthrough.tsv); when set it
            # is handed to the runner as --env-passthrough. Unset: the runner's own default file is used (CON-PENDING-OPERATOR-DECISIONS-1223).
            retest_pt_args
            bash "$PROJECT_ROOT/scripts/run_full_suite.sh" --include-heavy "${RETEST_PT[@]}" >"$RUN_TMP"/val_retest.log 2>&1; retest_rc=$?
            if [ "$retest_rc" -eq 0 ]; then
                say "full retest: ok"
                record_retest_pass
            elif [ "$retest_rc" -eq 13 ]; then
                # review F5: the runner's exit 13 is PASS-FULL-WITH-TOPOLOGY-GAPS; recorded only after the same map checks as --record-retest-evidence
                say "full retest: PASS-FULL-WITH-TOPOLOGY-GAPS (exit 13)"
                record_retest_gaps_inline "$RUN_TMP"/val_retest.log
            else
                say "full retest: FAILED"; tail -5 "$RUN_TMP"/val_retest.log 2>/dev/null | sed 's/^/      /'; validate_fail=1
            fi
        fi
        [ "$validate_fail" -eq 0 ] || die 1 "validation failed — refusing to tag (the failing step printed its own output above)"
        # A FULL label needs BOTH halves of evidence for THIS tree. Checked AFTER validation so the
        # message reports what is actually missing rather than what a flag asked for.
        if [ "$CLASS" = "release" ]; then
            if [ "$QA_AFTER_TAG" -eq 1 ]; then require_qa_after_tag_seams; else require_full_release_evidence; fi
        fi
    else
        say "[dry-run] badge --check, manifest --verify, independent-review digests$( [ "$WITH_RETEST" -eq 1 ] && printf ', heavy retest' )"
        [ "$QA_AFTER_TAG" -eq 0 ] || say "[dry-run] --qa-after-tag: would require the retest record, the readiness checks, a well-formed huge-blocker register (its header line is required) with no open row, no earlier unconfirmed PENDING production tag and upstream parity, and would open the owed confirmation item; $QA_PENDING_TEXT"
    fi

    log "5/8 COMMIT + PUSH the prepared release"
    if [ "$DO_IT" -eq 1 ]; then
        _rel_committed=0
        if [ -n "$(git status --porcelain)" ]; then
            git add -A && git commit -q -m "chore(release): $TAG" || die 1 "release commit failed"
            _rel_committed=1
        fi
        # SETTLE THE BADGE ROW AGAINST THE RELEASE COMMIT, BEFORE ANYTHING IS PUSHED.
        # compute_badges.sh judges a twin from its GIT COMMIT TIME, so the row written in PREPARE — before
        # this commit exists — cannot equal the row computed after it whenever the commit changes a twin's
        # freshness. That is the normal case, not an edge: PREPARE regenerates the twins, so the release
        # commit is the first commit in which they are current. MEASURED 2026-12-05 in a scratch clone:
        # three `git add -A; git commit` with NO tag created — `compute_badges.sh --check` exited 0 BEFORE the
        # commit and 1 AFTER it (twins 1/7 → 6/7), and phase 6's tagger refuses on exactly that check
        # ("compute_badges.sh --check fails at $SHA"), so the release could not fire. Rewrite the row, fold it
        # into the release commit, repeat until the check agrees (measured: settles in two rounds, the loop is
        # bounded so a non-converging tree fails loudly instead of looping), then ASSERT the agreement so the
        # tagger can never be the first thing to notice a disagreeing row. Both amendments happen BEFORE the
        # push, so nothing already published is ever rewritten (§11.4.113).
        if [ -x "$PROJECT_ROOT/scripts/testing/update_readme_badges.sh" ] \
                && [ -f "$PROJECT_ROOT/scripts/badges/compute_badges.sh" ]; then
            if [ "$_rel_committed" -eq 1 ]; then
                for _settle_round in 1 2 3 4; do
                    bash "$PROJECT_ROOT/scripts/testing/update_readme_badges.sh" --root "$PROJECT_ROOT" --quiet \
                        >/dev/null 2>&1 || say "badge row settle: WARNING (update_readme_badges.sh failed)"
                    [ -n "$(git status --porcelain)" ] || break
                    git add -A && git commit -q --amend --no-edit \
                        || die 1 "folding the refreshed badge row into the release commit failed"
                done
            fi
            if ! bash "$PROJECT_ROOT/scripts/badges/compute_badges.sh" --root "$PROJECT_ROOT" --check \
                    >"$RUN_TMP"/post_commit_badges.log 2>&1; then
                die 1 "the badge row still disagrees with the committed tree after the release commit — refusing to tag (§11.4.259): $(tail -2 "$RUN_TMP"/post_commit_badges.log 2>/dev/null | tr '\n' ' ')"
            fi
            say "badge row settled against the release commit"
        fi
    fi
    if [ -x "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" ]; then
        if [ "$DO_IT" -eq 1 ]; then
            bash "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" --repo "$PROJECT_ROOT" \
                --sha "$(git rev-parse HEAD)" --branch "$(git rev-parse --abbrev-ref HEAD)" --apply \
                >"$RUN_TMP"/push1.log 2>&1 && say "pushed to every upstream" \
                || die 1 "push failed — see "$RUN_TMP"/push1.log (a release whose commits are not on every upstream is not released, §11.4.299)"
        else
            say "[dry-run] push_all_upstreams.sh --apply"
        fi
    else
        if [ "$DO_IT" -eq 1 ]; then
            git push --all >/dev/null 2>&1 \
                || { say "FAILED: push to the upstreams failed"; PUSH_INCOMPLETE=1; }
        else
            say "[dry-run] git push --all"
        fi
    fi

    if [ "$QA_AFTER_TAG" -eq 1 ]; then
        if [ "$DO_IT" -eq 1 ]; then parity_seam; else say "[dry-run] upstream parity read-back before the tag"; fi
    fi

log "6/8 TAG $TAG"
    # the tag message states the pending QA on EVERY path (the tagger and the plain fallback), and in the dry-run line
    _tagmsg="$TAG"; [ "$QA_AFTER_TAG" -eq 0 ] || _tagmsg="$TAG — $QA_PENDING_TEXT"
    if [ "$DO_IT" -eq 1 ]; then
        [ "$ALLOW_DIRTY" -eq 1 ] || [ -z "$(git status --porcelain)" ] \
            || die 1 "tree is dirty at tag time — commit or pass --allow-dirty"
        if [ -x "$PROJECT_ROOT/scripts/release/tag_and_release.sh" ]; then
            # One remote NAME per distinct push URL: several names can point at the same repository, and the
            # tagger would otherwise push the same atomic pair twice for no benefit.
            if [ -n "$PUSH_REMOTES" ]; then
                for _r in $PUSH_REMOTES; do
                    git remote get-url "$_r" >/dev/null 2>&1 \
                        || die 2 "config PUSH_REMOTES names '$_r', which is not a configured remote"
                done
                _remotes="$PUSH_REMOTES"
            else
                # best effort when nothing is declared: one remote per distinct host+path, lowercased
                _remotes="$(git remote -v | awk '$3=="(push)"{print $1"\t"$2}' | while IFS=$'\t' read -r nm url; do
                    key="$(printf '%s' "$url" | sed -E 's#^[a-z]+://##; s#^git@##; s#:#/#; s#\.git$##' | tr 'A-Z' 'a-z')"
                    printf '%s\t%s\n' "$key" "$nm"
                done | awk -F'\t' '!seen[$1]++{print $2}' | tr '\n' ' ')"
            fi
            _cls=""; [ "$CLASS" = prerelease ] && _cls="--prerelease"
            bash "$PROJECT_ROOT/scripts/release/tag_and_release.sh" \
                --tag "$TAG" --sha "$(git rev-parse HEAD)" --remotes "$_remotes" $_cls --message "$_tagmsg" \
                || die 1 "tagging failed — see the tagger output above"
        else
            git tag -a "$TAG" -m "$_tagmsg" || die 1 "git tag failed"
            git push origin "refs/tags/$TAG" \
                || { git push --tags >/dev/null 2>&1 || { say "FAILED: the tag was created but NOT pushed"; PUSH_INCOMPLETE=1; }; }
        fi
        # read the tag message back: a tagger that ignored --message would leave a production tag with no PENDING label
        _tagback="$QA_PENDING_TEXT"; [ "$QA_AFTER_TAG" -eq 0 ] || _tagback="$(git tag -l --format='%(contents)' "$TAG" 2>/dev/null)"
        case "$_tagback" in *"$QA_PENDING_TEXT"*) ;; *) die 1 "tag $TAG was created but its message does not carry '$QA_PENDING_TEXT' (the tagger dropped --message); the tag exists locally — do not publish it" ;; esac
        say "tagged $TAG"
    else
        say "[dry-run] git tag -a $TAG -m '$_tagmsg' && push the tag to every upstream"
    fi
fi

log "7/8 PUBLISH platform releases"
if [ "$PUBLISH" -eq 1 ]; then
    for i in "${!T_SLOT[@]}"; do
        want_platform "${T_PLAT[$i]}" || continue
        case "${T_PLAT[$i]}" in
            github)   publish_github   "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            gitlab)   publish_gitlab   "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            codeberg) publish_gitea    codeberg "${T_BASE[$i]:-https://codeberg.org}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            m3w)      publish_gitea    m3w      "${T_BASE[$i]:-https://git.m3w.org}"  "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            gitflic)  publish_gitflic  "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            gitverse) publish_gitverse "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            bitbucket)   publish_bitbucket   "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            azuredevops) publish_azuredevops "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            codecommit)  publish_codecommit  "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
            gitee)       publish_gitee       "${T_BASE[$i]}" "${T_SLOT[$i]}" "${T_VAR[$i]}" ;;
        esac
    done
else
    say "publishing disabled (--no-publish)"
fi

# ---------------------------------------------------------------- evidence report (§11.4.262)
# Written BEFORE the handover commit: writing it afterwards left a permanently dirty tree and meant the
# evidence for a release was never committed or pushed — the release would have no artefact. Found by the
# handover regression test, not by inspection.
[ "$DO_IT" -eq 1 ] && { mkdir -p "$PROJECT_ROOT/docs/qa/releases" 2>/dev/null || true; }
REPORT="$PROJECT_ROOT/docs/qa/releases/${TAG}.md"
npass=0; nskip=0; nfail=0; nunconf=0
for r in "${PLAT_RESULT[@]:-}"; do
    case "${r%%|*}" in
        PASS) npass=$((npass+1)) ;;
        SKIP) nskip=$((nskip+1)) ;;
        FAIL) nfail=$((nfail+1)) ;;
        UNCONFIRMED) nunconf=$((nunconf+1)) ;;
    esac
done
# The UNCONFIRMED targets by name: they are NOT proven published, so the summary must name them rather than
# let a count imply success (§11.4.6).
unconf_names=""
i=0; while [ "$i" -lt "${#PLAT_ORDER[@]}" ]; do
    [ "${PLAT_RESULT[$i]%%|*}" = UNCONFIRMED ] && unconf_names="$unconf_names ${PLAT_ORDER[$i]}"
    i=$((i+1))
done
if [ "$DO_IT" -eq 1 ]; then
    _prev_qa_lines="$(grep -E '^- (readiness \(|upstream parity \(|owed manual-QA)' "$REPORT" 2>/dev/null || true)"
    {
        printf '# Release %s\n\n' "$TAG"
        printf -- '- project: `%s`\n' "$PROJECT_NAME"
        printf -- '- class: `%s`\n' "$CLASS"
        if [ "$QA_AFTER_TAG" -eq 1 ]; then
            printf -- '- %s\n' "$QA_PENDING_TEXT"
            printf -- '- readiness (§11.4.236): the checks ran on the tree prepared from `%s`; the tagged commit is `%s`: %s\n' "${RDY_AT:-NOT RUN}" "$(git rev-parse HEAD)" "${RDY_VERDICT:-NOT RUN}"
            printf -- '- upstream parity (§11.4.299): %s\n' "${PARITY_VERDICT:-NOT RUN}"
            printf -- '- owed manual-QA confirmation item: `%s` (a placeholder id, not yet in the tracker)\n' "${OWED_ITEM:-NOT OPENED}"
        elif [ "$PUBLISH_ONLY" -eq 1 ]; then
            # a republish keeps what the cut recorded (N4): the pending label follows the tag's READ state, and the cut's
            # readiness, parity and owed-item lines are carried over rather than silently dropped
            [ "$QA_PENDING_NOW" -eq 0 ] || printf -- '- %s\n' "$QA_PENDING_TEXT"
            [ "$QA_PENDING_NOW" -eq 1 ] || _prev_qa_lines="$(printf '%s\n' "$_prev_qa_lines" | grep -v 'owed manual-QA' || true)"
            if [ -n "$_prev_qa_lines" ]; then printf '%s\n' "$_prev_qa_lines"
            else printf -- '- readiness / upstream parity: NOT RUN in this publish-only run (no earlier line was found in the previous report)\n'; fi
        fi
        printf -- '- released: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        printf -- '- commit: `%s`\n' "$(git rev-parse HEAD)"
        printf -- '- platform results: %d verified, %d unconfirmed, %d skipped, %d failed\n\n' \
            "$npass" "$nunconf" "$nskip" "$nfail"
        printf '## Platforms\n\n| target | result | detail |\n|---|---|---|\n'
        i=0
        while [ "$i" -lt "${#PLAT_ORDER[@]}" ]; do
            printf '| %s | %s | %s |\n' "${PLAT_ORDER[$i]}" "${PLAT_RESULT[$i]%%|*}" "${PLAT_RESULT[$i]#*|}"
            i=$((i+1))
        done
        printf '\n## Next candidate\n\n`%s`%s\n' "${NEXT2:-n/a}" "$( [ -n "${NEXT2:-}" ] && echo ' (opened in this run)' || echo ' (not opened: --publish-only)' )"
    } >"$REPORT"
fi


# --publish-only has no handover phase, so the report would otherwise be left uncommitted
if [ "$PUBLISH_ONLY" -eq 1 ] && [ "$DO_IT" -eq 1 ] && [ -f "$REPORT" ]; then
    if [ -n "$(git status --porcelain)" ]; then
        git add "$REPORT" 2>/dev/null && git commit -q -m "docs(release): $TAG publish evidence" 2>/dev/null \
            && say "publish evidence committed" || say "WARNING: publish evidence not committed"
    fi
fi

# ---------------------------------------------------------------- phase 8: handover
if [ "$PUBLISH_ONLY" -eq 1 ]; then
    log "8/8 HANDOVER — SKIPPED (--publish-only)"
else
    log "8/8 HANDOVER — open the next development cycle"
    NEXT2="$HANDOVER_TAG"
    if [ "$DO_IT" -eq 1 ] && [ -f "$PROJECT_ROOT/$CHANGELOG_REL" ]; then
        _editor="$SCRIPT_DIR/changelog_edit.py"
        if [ -f "$_editor" ]; then
            python3 "$_editor" handover "$PROJECT_ROOT/$CHANGELOG_REL" "$NEXT2" "$(date -u +%Y-%m-%d)" \
                || say "handover: WARNING (changelog_edit.py failed)"
            say "next cycle opened: $NEXT2"
        else
            say "WARNING: changelog_edit.py missing — the next cycle heading was not opened"
        fi
        git add "$PROJECT_ROOT/$CHANGELOG_REL" "$REPORT" 2>/dev/null \
            || git add -A 2>/dev/null || true
        git commit -q -m "docs(release): $TAG evidence + open the $NEXT2 cycle" 2>/dev/null \
            || say "nothing to commit for the handover"
        if [ -x "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" ]; then
            bash "$PROJECT_ROOT/scripts/sync/push_all_upstreams.sh" --repo "$PROJECT_ROOT" \
                --sha "$(git rev-parse HEAD)" --branch "$(git rev-parse --abbrev-ref HEAD)" --apply \
                >"$RUN_TMP"/push2.log 2>&1 && say "handover pushed to every upstream" \
                || say "WARNING: handover push incomplete — see "$RUN_TMP"/push2.log"
        fi
    else
        say "[dry-run] open the $NEXT2 cycle and push it"
    fi
fi

printf '\n  published: %d   skipped: %d   unconfirmed: %d   failures: %d\n' "$npass" "$nskip" "$nunconf" "$nfail"
[ "$DO_IT" -eq 1 ] && printf '  evidence:  %s\n' "$REPORT"
if [ "$DO_IT" -eq 0 ]; then
    printf '\nDRY RUN — nothing was committed, tagged or published. Re-run with --yes to release.\n'
    exit 0
fi
if [ "$nfail" -eq 0 ] && [ "$PUSH_INCOMPLETE" -eq 0 ]; then
    if [ "$npass" -eq 0 ] && [ "$nunconf" -eq 0 ] && [ "$nskip" -gt 0 ]; then
        printf '\nRELEASE COMPLETE — %s (tagged and pushed)\n' "$TAG"
        printf 'NOTHING PUBLISHED — %d configured target(s) were skipped (no credential, or the provider\n' "$nskip"
        printf 'needs other tooling). The TAG exists on every upstream; no platform release was created.\n'
    else
        printf '\nRELEASE COMPLETE — %s\n' "$TAG"
    fi
    if [ "$nunconf" -gt 0 ]; then
        # An UNCONFIRMED platform is not a failure and not a success: the create was accepted, but the provider
        # could not be read back, so publication there is UNPROVEN. Said plainly, never folded into the PASS count.
        printf '  NOT PROVEN PUBLISHED on %d platform(s):%s\n' "$nunconf" "$unconf_names"
        printf '  Their create was accepted but the release could not be read back (see each line above).\n'
    fi
    exit 0
fi
if [ "$PUSH_INCOMPLETE" -eq 1 ]; then
    printf '\nRELEASE PARTIAL — %s is tagged locally but NOT on every upstream (§11.4.299).\n' "$TAG"
    exit 1
fi
printf '\nRELEASE PARTIAL — %s is tagged and pushed; %d platform(s) failed.\n' "$TAG" "$nfail"
exit 1
