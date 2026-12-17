#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_gitignore_precommit_audit.sh — CM-GITIGNORE-PRECOMMIT-AUDIT gate (§11.4.30).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.30 requires every module/submodule/service to ship a proper .gitignore
# AND states the load-bearing invariant verbatim:
#
#   "Anti-bluff invariant: ignore-line alone is not enough — no file matching
#    forbidden patterns may be tracked."
#
# So the gate checks BOTH halves: an ignore file that covers the secret classes,
# and a TRACKED-FILE scan that proves nothing forbidden is versioned.
#
# Checks:
#   C0 control needle — a synthetic tracked-path list containing one forbidden
#      path (`.env`) and one clean path is run through the SAME detector. If the
#      detector does not flag exactly the forbidden one, the gate is BLIND
#      (exit 2), because a zero-violation tracked scan would then prove nothing
#      (§11.4.201(6)-(7)).
#   C1 the ignore file exists and is non-empty, else FAIL.
#   C2 zero tracked files match any declared forbidden class, else FAIL.
#   C3 every required ignore RULE is present (default: the `.env` secret rule).
#   C4 the tracked-file enumeration is non-empty; zero tracked files is BLIND
#      (an empty tree or a broken enumeration is never PASS, §11.4.201(6)).
#
# ── Out-of-the-box (no project literals) ────────────────────────────────────
#   CM_GITIGNORE_ROOT      project root (default: git top-level of $PWD, else
#                          the tree above this script)
#   CM_GITIGNORE_FILE      ignore file to read (default .gitignore)
#   CM_GITIGNORE_CLASSES   `;`-separated EREs of FORBIDDEN-TRACKED classes.
#                          Default: the §11.4.30 classes that have NO legitimate
#                          tracked use — sensitive data (`.env`, SSH/cert keys),
#                          caches (`node_modules/`, `__pycache__/`), compiled
#                          artefacts (`*.pyc|*.class|*.so|*.exe|*.o`), temp files
#                          (`*.tmp|*.swp`), OS/IDE state (`.DS_Store`), coverage
#                          output. §11.4.30's `*.log` and `dist/`-style classes
#                          are deliberately NOT in the default: a captured
#                          evidence log (§11.4.5/§11.4.69) and a fixture tree's
#                          `dist/` are legitimate TRACKED content, so a blanket
#                          default would refuse true positives while catching
#                          nothing real (the §11.4.201(1) false-positive
#                          failure). A consumer that bans them sets this
#                          variable.
#   CM_GITIGNORE_IGNORE_EXCEPTIONS  `;`-separated EREs of ALLOWED paths inside
#                          those classes (default: `(^|/)\.env\.example$` —
#                          §11.4.30 carves the placeholder out explicitly).
#   CM_GITIGNORE_REQUIRED_RULES     `;`-separated literals that MUST appear in
#                          the ignore file (default: `.env`).
# Nothing in this gate knows a consumer's name, host or directory layout.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# C2 is a TEXT match over `git ls-files` output: it sees tracked PATHS, not file
# contents, so a secret committed under an innocuous name is out of reach
# (§11.4.10 / CONST-042 credential scanning owns content). C3 proves a rule
# EXISTS, not that git applies it to every path a future commit adds — C2 is the
# invariant that actually binds, exactly as §11.4.30 says.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_gitignore_precommit_audit.sh [--root DIR] [--ignore RELPATH] [--quiet]
#     -h|--help  print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The ignore file, the git index (read-only `git ls-files`), the environment
#   variables above.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, one line per tracked violation, a summary.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle list lives in a `mktemp -d`.
#   bash, git, grep, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.30 (anchor), §11.4.10 + §11.4.303 (credential/sensitive-data handling
#   — content scanning, a different instrument), §11.4.201(1)/(6)/(7), §1.1
#   (paired mutation: cm_gitignore_precommit_audit_mutation_test.sh), §11.4.18
#   (guide: docs/scripts/cm_gitignore_precommit_audit.md), §11.4.177 (paths are
#   consumer DATA).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (not a git work tree) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-GITIGNORE-PRECOMMIT-AUDIT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# The root is a scan root; the rest are the forbidden-class EREs, the allowed exceptions, the required literals,
# the ignore-file NAME (joined to the root, so value not path) and the quiet flag — every one decides the verdict.
cm_gate_env_set ROOT CM_GITIGNORE_ROOT "" path
cm_gate_env_set IGNORE_FILE CM_GITIGNORE_FILE ".gitignore" value

CLASSES_DEFAULT='(^|/)\.env(\.[A-Za-z0-9_-]+)?$;(^|/)(id_rsa|id_ed25519|id_ecdsa)(\.pub)?$;\.(pem|key|p12|pfx)$;\.(pyc|class|so|exe|o)$;(^|/)__pycache__/;(^|/)node_modules/;\.(tmp|swp)$;(^|/)\.DS_Store$;(^|/)(coverage\.out|htmlcov)/'
EXCEPTIONS_DEFAULT='(^|/)\.env\.example$'
REQUIRED_RULES_DEFAULT='.env'

cm_gate_env_set CLASSES CM_GITIGNORE_CLASSES "$CLASSES_DEFAULT" value
cm_gate_env_set EXCEPTIONS CM_GITIGNORE_IGNORE_EXCEPTIONS "$EXCEPTIONS_DEFAULT" value
cm_gate_env_set REQUIRED_RULES CM_GITIGNORE_REQUIRED_RULES "$REQUIRED_RULES_DEFAULT" value
cm_gate_env_set QUIET CM_GITIGNORE_QUIET "0" value

while [ $# -gt 0 ]; do
    case "$1" in
        --root)   [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --ignore) [ $# -ge 2 ] || { echo "${GATE}: --ignore needs a value" >&2; exit 64; }; IGNORE_FILE="$2"; shift 2 ;;
        --quiet)  QUIET=1; shift ;;
        -h|--help) sed -n '1,110p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

[ -n "$ROOT" ] || ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()   { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass()  { say "✅ PASS  $1"; }
fail()  { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v git >/dev/null 2>&1 || blind "git is required to enumerate tracked files"
git -C "${ROOT:?}" rev-parse --is-inside-work-tree >/dev/null 2>&1 || skip "not a git work tree (${ROOT:?}) — no index to audit, never PASS"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_gitignore.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# detector <path-list-file> <classes> <exceptions> -> matching forbidden paths
detector() {
    python3 - "$1" "$2" "$3" <<'PY'
import re, sys
path_list, classes, exceptions = sys.argv[1], sys.argv[2], sys.argv[3]
cls = [re.compile(p) for p in classes.split(';') if p]
exc = [re.compile(p) for p in exceptions.split(';') if p]
for raw in open(path_list, encoding='utf-8', errors='replace'):
    p = raw.rstrip('\n')
    if not p:
        continue
    if any(e.search(p) for e in exc):
        continue
    if any(c.search(p) for c in cls):
        print(p)
PY
}

# ── C0 control needle ──────────────────────────────────────────────────────
printf '%s\n' 'src/main.c' '.env' 'docs/README.md' 'node_modules/left-pad/index.js' > "$WORK/needle.tsv"
needle_hits=$(detector "$WORK/needle.tsv" "$CLASSES" "$EXCEPTIONS")
needle_n=$(printf '%s\n' "$needle_hits" | grep -c . || true)
if [ "$needle_n" -ne 2 ]; then
    blind "control needle not seen (${needle_n}/2 hits on a planted .env + node_modules path) — the detector is blind, so a clean tracked scan proves nothing (§11.4.201(6))"
fi
pass "C0 control needle: the detector flags a tracked .env and a tracked node_modules path"

# ── C1 ignore file ─────────────────────────────────────────────────────────
IGNORE_ABS="$ROOT/$IGNORE_FILE"
if [ ! -f "$IGNORE_ABS" ]; then
    fail "C1 no $IGNORE_FILE at $ROOT — §11.4.30 requires every module to ship one"
else
    nonblank=$(grep -cvE '^[[:space:]]*(#|$)' "$IGNORE_ABS" || true)
    if [ "$nonblank" -lt 1 ]; then
        fail "C1 $IGNORE_FILE is empty (no rule lines) — declaring nothing is not shipping a .gitignore"
    else
        pass "C1 $IGNORE_FILE present with $nonblank rule line(s)"
    fi
fi

# ── C4 tracked enumeration must be non-empty ───────────────────────────────
git -C "${ROOT:?}" ls-files > "$WORK/tracked.tsv" 2>/dev/null || blind "git ls-files failed in ${ROOT:?}"
tracked_n=$(grep -c . "$WORK/tracked.tsv" || true)
[ "$tracked_n" -ge 1 ] || blind "the tracked-file enumeration is empty — an empty index is BLIND, never PASS (§11.4.201(6))"
pass "C4 tracked-file enumeration: $tracked_n path(s)"

# ── C2 zero forbidden tracked paths ────────────────────────────────────────
hits=$(detector "$WORK/tracked.tsv" "$CLASSES" "$EXCEPTIONS")
hit_n=$(printf '%s\n' "$hits" | grep -c . || true)
if [ "$hit_n" -eq 0 ]; then
    pass "C2 no tracked file matches a §11.4.30 forbidden class ($tracked_n paths scanned)"
else
    while IFS= read -r p; do
        [ -n "$p" ] && fail "C2 tracked forbidden path: $p — un-stage it, add the ignore rule, and scrub if it already reached history (§11.4.30)"
    done <<< "$hits"
fi

# ── C3 required ignore rules present ───────────────────────────────────────
IFS=';' read -r -a reqs <<< "$REQUIRED_RULES"
for rule in "${reqs[@]}"; do
    rule="${rule# }"; rule="${rule% }"
    [ -n "$rule" ] || continue
    if [ ! -f "$IGNORE_ABS" ]; then
        fail "C3 required ignore rule '$rule' cannot be present — no $IGNORE_FILE"
    elif grep -qF -- "$rule" "$IGNORE_ABS"; then
        pass "C3 ignore rule '$rule' present"
    else
        fail "C3 ignore rule '$rule' absent from $IGNORE_FILE (§11.4.30 sensitive-data class)"
    fi
done

echo "── ${GATE}: ${tracked_n} tracked path(s), ${FAILN} violation(s)"
[ "$FAILN" -eq 0 ] || exit 1
say "✅ ${GATE}: PASS"
exit 0
