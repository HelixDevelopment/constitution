#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_active_ci.sh — CM-NO-ACTIVE-CI gate (§11.4.156).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.156 makes "all server-side CI/CD automation is DISABLED" an absolute
# rule for every governed repository and names this gate:
#
#   "(A) Zero active CI at the repository root. No active
#    `.github/workflows/*.yml|*.yaml`, no `.gitlab-ci.yml`, no `.gitlab/**`
#    pipeline include, nor any equivalent provider config may exist at the ROOT
#    of any governed repository/submodule — the only location a provider
#    executes. (B) Disabled means a push triggers ZERO runs. Delete the config
#    OR rename it to a non-active name (the §11.4.75 `.disabled` /
#    `.disabled-local-only` convention — a provider ignores any name that is not
#    its exact trigger filename) … (E) Pre-push verification … `git ls-files |
#    grep -E '^\.github/workflows/.*\.ya?ml$|^\.gitlab-ci\.yml$'` returns empty
#    for authored repos".
#
# This gate performs that pre-push verification, over the tracked INDEX (what a
# push would actually deliver — §11.4.200 verify the artifact, not the intent),
# across the provider set §11.4.156(A) enumerates:
#
#   C1 the index is enumerable and non-empty (an empty index is BLIND, never a
#      clean result — §11.4.201(6));
#   C2 no ROOT-level ACTIVE CI config of any declared provider is tracked;
#   C3 the provider pattern set is non-empty (so the check cannot pass by
#      checking nothing).
#
# ── Why the filename is the whole test (§11.4.6 honest boundary) ────────────
# §11.4.156(A) defines "active" by the provider's exact trigger FILENAME, and
# §11.4.156(B) says a workflow left with live `on:` triggers queues runs even
# when its jobs are `if: false`. So a file present under an active name is a
# violation regardless of its content, and this gate does not read content to
# decide otherwise. It also does NOT prove the provider's SERVER-side settings
# (org-default required workflows, branch-protection required checks,
# provider-side scheduled exports) are off — §11.4.156's own honest boundary
# says the agent documents what it cannot reach rather than claiming
# completeness. Reachability of the mirror is §2.1/§11.4.299's business.
#
# ── Scope: ROOT only, by construction ───────────────────────────────────────
# Every pattern is anchored at the repository root, so a vendored or third-party
# tree that carries its own `.github/workflows` BELOW the root (which a provider
# never executes) is out of scope and is never mass-edited — §11.4.156(C).
#
# ── Control needle (§11.4.201(6)/(7)(b)) ────────────────────────────────────
# Before any verdict, the SAME matcher is run over a synthetic path list that
# plants all three cases at once: a root `.github/workflows/ci.yml` (must be
# flagged), a root `.gitlab-ci.yml` (must be flagged), and two negatives that
# must NOT be flagged — a `.disabled-local-only`-renamed workflow and a nested
# vendored workflow. A matcher that misses a positive OR flags a negative is
# BLIND (exit 2): the first would let CI through, the second would mass-edit a
# vendored tree (§11.4.201(1)).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_no_active_ci.sh [--root <root>] [--quiet]
#     --root DIR   repository to audit (default: this script's repository)
#     --quiet      suppress PASS lines (FAIL/BLIND are always printed)
#     -h|--help    print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   `git -C <root> ls-files` — the tracked index. Read-only.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, a provider census, then a summary.
#   Each offending path is reported with its provider and the canonical fix.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, grep, awk, mktemp. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.156 (the anchor), §11.4.75 (the `.disabled` convention it promotes),
#   §11.4.201(1)(6)(7) (no false refusal / false-null / needle), §11.4.6,
#   §11.4.200 (audit the delivered artifact), §2.1 / §11.4.299 (multi-upstream
#   push), §1.1 (paired mutation: cm_no_active_ci_mutation_test.sh, which was
#   RUN). Guide: docs/scripts/cm_no_active_ci.md.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (index/extractor unusable) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-NO-ACTIVE-CI"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# The provider registry (§11.4.156(A)) — root-anchored, active-filename only.
# Format: <provider>|<extended-regex>. Kept as one DATA block so a consumer adds
# a provider by adding a line, never by editing the matcher.
PROVIDERS='GitHub Actions|^\.github/workflows/[^/]+\.ya?ml$
GitLab CI|^\.gitlab-ci\.ya?ml$
GitLab pipeline include|^\.gitlab/[^/]+\.ya?ml$
Jenkins|^Jenkinsfile(\..*)?$
CircleCI|^\.circleci/.*\.ya?ml$
Travis CI|^\.travis\.ya?ml$
Drone|^\.drone\.ya?ml$
Woodpecker|^(\.woodpecker\.ya?ml|\.woodpecker/.*\.ya?ml)$
Bitbucket Pipelines|^bitbucket-pipelines\.ya?ml$
Azure Pipelines|^(azure-pipelines\.ya?ml|\.azure-pipelines/.*\.ya?ml)$
AppVeyor|^\.appveyor\.ya?ml$
Buildkite|^\.buildkite/.*\.ya?ml$
TeamCity|^\.teamcity/.*\.(kts|xml)$
Codefresh|^codefresh\.ya?ml$
Semaphore|^\.semaphore/.*\.ya?ml$'

# active_hits <registry-file> : read paths on stdin, print "<provider>\t<path>" for every
# tracked path that is an ACTIVE CI config at the root. A path whose final
# component carries a §11.4.156(B)/§11.4.75 disabled suffix is not active.
# The registry path is an ARGUMENT, never a global read: `PROVIDERS_FILE` is
# assigned below (after this definition), so a global read here would be a
# read-before-assign — an instrument reading an empty path would find no
# patterns and report "no active CI" vacuously (§11.4.201(6)). Passing it in
# also makes an inserted call before the assignment impossible to write.
# The registry is passed to awk through a FILE, never `awk -v`. `-v` performs
# escape processing on the assignment, so `-v reg='\.github/workflows/…'`
# silently degrades `\.` to a wildcard `.` (measured: awk warns "escape
# sequence `\.' treated as plain `.'") and the matcher then accepts paths that
# are not provider configs — a §11.4.201(1) false refusal waiting to happen.
active_hits() {
    local regfile="$1"
    awk -v regfile="$regfile" '
        BEGIN {
            n = 0
            while ((getline line < regfile) > 0) { lines[++n] = line }
            for (i = 1; i <= n; i++) {
                if (lines[i] == "") continue
                p = index(lines[i], "|")
                prov[i] = substr(lines[i], 1, p - 1)
                pat[i] = substr(lines[i], p + 1)
            }
            m = n
        }
        {
            path = $0
            base = path
            sub(/^.*\//, "", base)
            # §11.4.156(B) disabled forms: a renamed file is not executed.
            if (base ~ /\.disabled$/ || base ~ /\.disabled-local-only$/) next
            for (i = 1; i <= m; i++) {
                if (pat[i] == "") continue
                if (path ~ pat[i]) { printf "%s\t%s\n", prov[i], path; next }
            }
        }
    '
}

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_no_active_ci.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT
PROVIDERS_FILE="${TMP:?}/providers.txt"
printf '%s\n' "$PROVIDERS" > "$PROVIDERS_FILE"

# ── C0 control needle: two positives and two negatives, one pass ────────────
cat > "${TMP:?}/needle.paths" <<'EOF'
.github/workflows/ci.yml
.gitlab-ci.yml
.github/workflows/legacy.yml.disabled-local-only
Jenkinsfile.disabled-local-only
vendor/upstream/.github/workflows/vendor.yml
README.md
docs/scripts/ci.md
githubXworkflows/ci.yml
EOF
needle_hits="$(active_hits "$PROVIDERS_FILE" < "${TMP:?}/needle.paths")"
needle_n="$(printf '%s' "$needle_hits" | grep -c . || true)"
needle_gh="$(printf '%s' "$needle_hits" | grep -c '^GitHub Actions' || true)"
needle_gl="$(printf '%s' "$needle_hits" | grep -c '^GitLab CI' || true)"
# The last needle is the escape-integrity probe: `githubXworkflows/ci.yml` is
# NOT `.github/workflows/ci.yml`. It matches only if the registry lost its `\.`
# escapes on the way into the matcher (see PROVIDERS_FILE below), so a hit here
# means the instrument is blind in the permissive direction.
needle_false="$(printf '%s' "$needle_hits" | grep -cE 'disabled-local-only|vendor/upstream|githubXworkflows' || true)"
[ "${needle_n:-0}" -eq 2 ] \
    || blind "needle: the matcher reported ${needle_n:-0} active config(s) in a list with exactly 2 planted positives — it cannot see an active workflow"
[ "${needle_gh:-0}" -eq 1 ] && [ "${needle_gl:-0}" -eq 1 ] \
    || blind "needle: the matcher did not attribute one hit to each planted provider (GitHub Actions=${needle_gh:-0}, GitLab CI=${needle_gl:-0})"
[ "${needle_false:-0}" -eq 0 ] \
    || blind "needle: the matcher flagged ${needle_false:-0} NEGATIVE control(s) — a disabled_renamed config or a vendored nested workflow (§11.4.201(1) false refusal)"
pass "C0 control needle: the matcher flags both planted active providers and clears the disabled-form and vendored-nested negatives"

# ── C1: enumerable, non-empty index ─────────────────────────────────────────
command -v git >/dev/null 2>&1 || blind "git is required to enumerate the tracked index"
index="$(git -C "${ROOT:?}" ls-files 2>/dev/null || true)"
index_n="$(printf '%s' "$index" | grep -c . || true)"
# ONE decider for ONE fact: "there is no usable index here". An unreadable
# repository and an empty repository must not be two separate guard branches —
# a mutant that relaxes one then survives on the other, which measured exactly
# that on the first version of this gate.
[ "${index_n:-0}" -gt 0 ] \
    || blind "C1 no usable index at $ROOT — either it is not a git repository (or git refused) or it tracks zero files; either way every forbidden-pattern audit would pass vacuously (§11.4.201(6))"
pass "C1 index enumerable: ${index_n} tracked path(s) audited"

# ── C3: the provider set is non-empty (checked before C2 so C2 cannot pass
#        by matching nothing) ────────────────────────────────────────────────
prov_n="$(printf '%s\n' "$PROVIDERS" | grep -c '|' || true)"
[ "${prov_n:-0}" -gt 0 ] \
    || blind "C3 the provider registry is empty — 'no active CI' would be vacuously true"
pass "C3 provider registry declares ${prov_n} provider pattern(s)"

# ── C2: zero active root-level CI configs ───────────────────────────────────
hits="$(printf '%s\n' "$index" | active_hits "$PROVIDERS_FILE")"
if [ -z "$hits" ]; then
    pass "C2 no active root-level CI/CD config tracked (§11.4.156(A)/(E))"
else
    while IFS=$'\t' read -r h_prov h_path; do
        [ -n "${h_path:-}" ] || continue
        fail "C2 ACTIVE CI config tracked: $h_path (provider: $h_prov) — §11.4.156(A) forbids it at the repository root; canonical fix: delete it, or rename it to '<file>.disabled-local-only' so no push triggers a run (§11.4.156(B) / §11.4.75)"
    done <<< "$hits"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — no active CI/CD config is tracked at the root; no push to this repository triggers a provider run"
exit 0
