#!/usr/bin/env bash
# scripts/custody/guards/con300_release_facts_shallow_refusal_live.sh
#
# Purpose : LIVE regression guard for CON-300 — the release-fact deriver
#           (`derive_release_facts.sh`) read the commit counts of the range
#           `<prev-tag>..<base>` with a plain `git rev-list --count`. In a
#           SHALLOW clone (a CI checkout, `git clone --depth 1`) the tag's ref
#           still RESOLVES while the history behind it is grafted away, so the
#           count command EXITS 0 and prints a SHORT number. The deriver then
#           published a truncated `commits_since_prev` and the run looked
#           correct: no later check can tell a truncated count from a real one.
#
#           The defect is a property of a REAL deriver run on a REAL shallow
#           repository, so the only honest observation is to execute the
#           artifact inside a shallow clone this guard builds from the live
#           repository and to read the exit status and the facts it printed.
#           Nothing is inferred from the artifact's source text: the pre-fix and
#           post-fix revisions differ in BEHAVIOUR on the same fixture, not in
#           the vocabulary they contain.
#
#           The observation is deliberately three-sided:
#             L0  the FIXTURE control — the shallow clone this guard builds must
#                 really be shallow AND must really truncate the range count.
#                 Without this the whole test would be vacuous (a full clone
#                 would "pass" the defect assertion for the wrong reason).
#             L1  the DEFECT — inside that shallow clone the artifact must
#                 REFUSE (non-zero, no facts on stdout, and a message naming the
#                 shallow condition). The pre-fix artifact exits 0 with a
#                 truncated count here and therefore FAILS L1.
#             L2  the NEGATIVE control — in the SAME repository at FULL depth the
#                 same artifact must NOT refuse: it must exit 0 and report the
#                 TRUE count. This is what stops the guard from rewarding an
#                 artifact that refuses everything.
#
# Usage   : con300_release_facts_shallow_refusal_live.sh [--artifact <path>]
#                                                         [--repo <path>]
#                                                         [--tag <tag>]
#           --artifact  the deriver under test. Default: the repository's
#                       scripts/release/derive_release_facts.sh. The CON-300
#                       custody pair points this at the deployed artifact, so
#                       the guard executes the DEPLOYED bytes.
#           --repo      the git repository the shallow fixture is built from.
#                       Default: `CUSTODY_GUARD_REPO`, else the git toplevel of
#                       this guard's own checkout. This is DATA (§11.4.35): the
#                       guard carries no project path literal, so it works
#                       unchanged in any consuming project.
#           --tag       the previous-release tag the range starts at. Default:
#                       `CUSTODY_GUARD_TAG`, else the newest tag reachable from
#                       HEAD. A repository with no tag cannot build the fixture
#                       and the guard exits 2 (environment error) rather than
#                       reporting a PASS it did not observe.
#
# Inputs  : the artifact file; the repository; git; a writable $TMPDIR.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error — the artifact or repository is absent,
#           git is missing, the repository has no tag, or the fixture cannot be
#           built, in which case a PASS would be a bluff.
# Side-effects: one fixture clone per (repository HEAD, tag) under $TMPDIR,
#           reused so the RED and the GREEN observe the SAME sandbox shape, and
#           removed on exit. Nothing in the repository under test is written.
# Dependencies: bash >= 4, git, sha256sum, awk.
# Cross-refs : scripts/custody/record_custody_pairs.sh (writes the RED+GREEN
#           pair), scripts/custody/probes/live_items.tsv (the data row),
#           scripts/custody/custody_sweep.py (CM-STATUS-CUSTODY-SWEEP).
# Last verified: 2026-12-06
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_ROOT="$(cd "$HERE/../../.." && pwd)"

ARTIFACT="${GUARD_ROOT}/scripts/release/derive_release_facts.sh"
REPO="${CUSTODY_GUARD_REPO:-}"
TAG="${CUSTODY_GUARD_TAG:-}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact) [ $# -ge 2 ] || { echo "guard: --artifact needs a value" >&2; exit 2; }; ARTIFACT="$2"; shift 2 ;;
        --repo)     [ $# -ge 2 ] || { echo "guard: --repo needs a value" >&2; exit 2; };     REPO="$2"; shift 2 ;;
        --tag)      [ $# -ge 2 ] || { echo "guard: --tag needs a value" >&2; exit 2; };      TAG="$2"; shift 2 ;;
        -h|--help)  sed -n '2,60p' "$0"; exit 0 ;;
        *) echo "guard: unknown argument: $1" >&2; exit 2 ;;
    esac
done

# ── environment guards: never a PASS on an unobserved fixture ────────────────
for bin in git awk sha256sum; do
    command -v "$bin" >/dev/null 2>&1 || { echo "guard: $bin is missing; no observation is possible" >&2; exit 2; }
done
[ -f "$ARTIFACT" ] || { echo "guard: the artifact is absent: $ARTIFACT" >&2; exit 2; }
if [ -z "$REPO" ]; then
    REPO="$(git -C "$GUARD_ROOT" rev-parse --show-toplevel 2>/dev/null)"
    [ -n "$REPO" ] || { echo "guard: no --repo and no CUSTODY_GUARD_REPO; set one, the guard does not guess a repository" >&2; exit 2; }
fi
[ -d "$REPO/.git" ] || [ -f "$REPO/.git" ] || { echo "guard: not a git work tree: $REPO" >&2; exit 2; }
if [ -z "$TAG" ]; then
    TAG="$(git -C "$REPO" describe --tags --abbrev=0 2>/dev/null)"
    [ -n "$TAG" ] || { echo "guard: the repository has no reachable tag, so the shallow fixture cannot be built; pass --tag" >&2; exit 2; }
fi
git -C "$REPO" rev-parse -q --verify "refs/tags/${TAG}^{commit}" >/dev/null 2>&1 \
    || { echo "guard: --tag ${TAG} does not resolve to a commit in ${REPO}" >&2; exit 2; }

TODAY="${CUSTODY_GUARD_TODAY:-$(date -u +%Y-%m-%d)}"
ART_SHA="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"
HEAD_SHA="$(git -C "$REPO" rev-parse HEAD)"

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }

# ── the fixture: a real shallow clone of the real repository ────────────────
STAGE="${TMPDIR:-/tmp}/custody-con300-fixture"
mkdir -p "$STAGE" || { echo "guard: cannot create $STAGE" >&2; exit 2; }
# one fixture per (repo head, tag): the RED and the GREEN must observe the SAME
# sandbox shape, and a reused fixture keeps the three GREEN iterations identical.
FIXTURE="${STAGE}/shallow"
CLEANUP="${STAGE}/.ready"
cleanup() {
    if [ -n "${STAGE:-}" ] && [ -d "${STAGE:-}" ]; then rm -rf "${STAGE:?}"; fi
}
trap cleanup EXIT
if [ ! -f "$CLEANUP" ] || [ "$(cat "$CLEANUP" 2>/dev/null)" != "${HEAD_SHA} ${TAG}" ]; then
    rm -rf "${FIXTURE:?}"
    if ! git clone -q --depth 1 --no-single-branch "file://${REPO}" "$FIXTURE" >/dev/null 2>&1; then
        echo "guard: cannot build the shallow fixture from ${REPO}; no observation is possible" >&2
        exit 2
    fi
    printf '%s %s\n' "$HEAD_SHA" "$TAG" > "$CLEANUP"
fi

# ── L0 FIXTURE control: the hazard this guard exists for is really present ──
TRUTH="$(git -C "$REPO" rev-list --count "${TAG}..HEAD" 2>/dev/null)"
if [ -z "$TRUTH" ]; then
    echo "guard: cannot count ${TAG}..HEAD in ${REPO}; the fixture has no truth value to test against" >&2
    exit 2
fi
SHALLOW_FLAG="$(git -C "$FIXTURE" rev-parse --is-shallow-repository 2>/dev/null)"
SHALLOW_COUNT="$(git -C "$FIXTURE" rev-list --count "${TAG}..HEAD" 2>/dev/null)"
if [ "$SHALLOW_FLAG" = "true" ] && [ -n "$SHALLOW_COUNT" ] && [ "$SHALLOW_COUNT" != "$TRUTH" ]; then
    ok "L0: fixture control — the shallow clone is shallow and really truncates the range count (${TAG}..HEAD reports ${SHALLOW_COUNT} at depth 1 against the true ${TRUTH}), so the defect is observable here"
else
    bad "L0: fixture control — the shallow clone is flag=${SHALLOW_FLAG:-unreadable} reporting ${SHALLOW_COUNT:-unreadable} against the true ${TRUTH}: the fixture does NOT reproduce the truncation, so an L1 verdict on it would prove nothing"
fi

# run_in <cwd> <artifact> -> writes <cwd>/.out and <cwd>/.err, echoes the exit
run_in() {
    ( cd "$1" && bash "$2" --base HEAD --prev-tag "$TAG" --today "$TODAY" >"$1/.out" 2>"$1/.err" )
    printf '%s' "$?"
}

# ── L1 the defect: in a shallow clone the artifact must REFUSE ──────────────
SHALLOW_RC="$(run_in "$FIXTURE" "$ARTIFACT")"
SHALLOW_FACT="$(grep -E '^commits_since_prev=' "$FIXTURE/.out" 2>/dev/null | head -1)"
SHALLOW_STDOUT_LINES="$(grep -c . "$FIXTURE/.out" 2>/dev/null || true)"
SHALLOW_NAMED="$(grep -qi 'shallow' "$FIXTURE/.err" 2>/dev/null && echo yes || echo no)"
if [ "$SHALLOW_RC" -ne 0 ] && [ -z "$SHALLOW_FACT" ] && [ "${SHALLOW_STDOUT_LINES:-0}" -eq 0 ] && [ "$SHALLOW_NAMED" = yes ]; then
    ok "L1: a shallow clone is REFUSED — exit ${SHALLOW_RC}, no fact on stdout, and the message names the shallow condition, so no truncated count can be published"
else
    bad "L1: the artifact did NOT refuse a shallow clone (exit ${SHALLOW_RC}, stdout ${SHALLOW_STDOUT_LINES:-?} line(s), fact '${SHALLOW_FACT:-none}', shallow named in the message: ${SHALLOW_NAMED}) — a truncated count is published with exit 0 (the CON-300 defect)"
fi

# ── L2 negative control: at FULL depth the same artifact must NOT refuse ────
FULL_STAGE="${STAGE}/full"
if [ ! -d "$FULL_STAGE/.git" ]; then
    if ! git clone -q --no-hardlinks "file://${REPO}" "$FULL_STAGE" >/dev/null 2>&1; then
        echo "guard: cannot build the full-depth control clone from ${REPO}; the negative control cannot run" >&2
        exit 2
    fi
fi
FULL_RC="$(run_in "$FULL_STAGE" "$ARTIFACT")"
FULL_FACT="$(grep -E '^commits_since_prev=' "$FULL_STAGE/.out" 2>/dev/null | head -1)"
if [ "$FULL_RC" -eq 0 ] && [ "$FULL_FACT" = "commits_since_prev=${TRUTH}" ]; then
    ok "L2: negative control — in a FULL clone the same artifact exits 0 and reports the true count (${FULL_FACT}), so L1's refusal is caused by the shallow condition and not by a blanket refusal"
else
    bad "L2: negative control — in a FULL clone the artifact exited ${FULL_RC} reporting '${FULL_FACT:-none}' against the true ${TRUTH}; a refusal that also fires on a full clone proves nothing about the shallow condition"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact sha256 ${ART_SHA}; repo ${REPO}@${HEAD_SHA}; tag ${TAG})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed; artifact sha256 ${ART_SHA})"
exit 1
