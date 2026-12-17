#!/usr/bin/env bash
# cm_install_upstreams_on_clone.sh — CM-INSTALL-UPSTREAMS-ON-CLONE gate (§11.4.36).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.36: "Every clone / add of a Git repository ... MUST be followed by
# `install_upstreams` invocation from the repository's root IF its tree contains
# `upstreams/` (or legacy `Upstreams/` per §11.4.29) populated with `*.sh` recipe
# files. The utility ... reads recipe files + configures every declared upstream
# as a named git remote + fans out `origin` push URLs. Skipping the invocation
# when `upstreams/` is present silently breaks §2.1 (multi-upstream push is the
# norm)."
#
# That failure is INVISIBLE in the tree and in every other gate: the recipes are
# still on disk, the repository still builds, and the only observable difference
# is that a push silently lands on ONE mirror instead of all of them. So the
# condition this gate asserts is the JOIN between the two facts that
# `install_upstreams` is supposed to make agree:
#   C1 the tree declares upstreams (`upstreams/`-or-`Upstreams/` × `*.sh`
#      recipes) — with none declared the invariant is vacuous and the gate is an
#      honest SKIP (exit 3), never a PASS (§11.4.201(6): a null is not evidence);
#   C2 every recipe DECLARES a repository URL (`UPSTREAMABLE_REPOSITORY="…"`) —
#      a recipe that declares nothing installs nothing;
#   C3 every declared URL is configured as a PUSH URL of some git remote in this
#      repository — the declared-but-unconfigured URL IS the skipped
#      `install_upstreams` invocation, and it is exactly what §11.4.196(F)
#      ("configured ≠ in use") generalises: the tree says the mirror exists, the
#      repository cannot push to it.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# "declared ⊆ configured" and "the URL instrument matched nothing at all" are
# the same quiet empty result. Before any PASS is printed the gate certifies the
# matching instrument both ways against the repository's OWN configured URL set:
# a known-configured URL MUST be reported found (the instrument can see a
# positive) and a fabricated URL MUST be reported absent (it is not reporting
# everything as found). Either needle failing ⇒ BLIND, exit 2.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the DECLARED upstreams are installed as push targets. It does NOT
# prove any remote is reachable, that a push succeeds, that the remote names
# follow any convention, or that `origin` fans out to all of them (§11.4.299
# owns parity-after-push). A repository with no `upstreams/` directory is out of
# scope by the anchor's own "IF its tree contains" clause.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_install_upstreams_on_clone.sh [--root <repo-root>] [--dir <name>] [--quiet]
#     --root DIR    repository root (default: this script's repository)
#     --dir NAME    upstreams directory name (default: upstreams; the legacy
#                   `Upstreams` spelling is tried automatically when the default
#                   is absent, per §11.4.29's transition rule)
#     --quiet       suppress PASS lines (FAIL/BLIND/SKIP lines always print)
#     -h|--help     print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The recipe files under `<root>/<dir>/` and the repository's configured
#   remotes (`git remote get-url --all --push`). No environment variable affects
#   the verdict, and the caller's repository-locating git variables are scrubbed
#   first so the gate can never interrogate a different repository than --root.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only: no remote is added, removed or fetched; nothing is written inside
#   the tree. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, grep, sed, sort, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.36 (the anchor), §2.1 (multi-upstream push is the norm), §11.4.29
#   (upstreams/ vs Upstreams/), §11.4.31 (helix-deps.yaml), §11.4.196(F)
#   (configured-is-not-in-use), §11.4.299 (parity after push — the next link in
#   the chain, not implied here), §11.4.201(1)/(6)/(7)(b), §11.4.6, §1.1
#   (paired mutation: cm_install_upstreams_on_clone_mutation_test.sh), §11.4.18
#   (guide: docs/scripts/cm_install_upstreams_on_clone.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no upstreams declared) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

GATE="CM-INSTALL-UPSTREAMS-ON-CLONE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DIRNAME="upstreams"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --dir)   [ $# -ge 2 ] || { echo "${GATE}: --dir needs a value" >&2; exit 64; }; DIRNAME="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
command -v git >/dev/null 2>&1 || { echo "${GATE}: BLIND -- git is not available" >&2; exit 2; }

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

G() { git -c core.hooksPath=/dev/null -C "${ROOT:?}" "$@"; }

# ── the root must be the top of a git work tree we can interrogate ───────────
G rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || blind "$ROOT is not inside a git work tree — configured remotes cannot be read"
top="$(G rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$top" ] || blind "git did not report a work-tree top-level for $ROOT"
if [ "$(CDPATH='' cd -- "$top" 2>/dev/null && pwd -P)" != "$(CDPATH='' cd -- "$ROOT" 2>/dev/null && pwd -P)" ]; then
    blind "$ROOT is not the TOP of its git work tree ($top) — remotes of a nested path are the wrong repository's"
fi

# ── C1: does the tree declare upstreams at all? ─────────────────────────────
DIR="$ROOT/$DIRNAME"
if [ ! -d "$DIR" ] && [ "$DIRNAME" = "upstreams" ] && [ -d "$ROOT/Upstreams" ]; then
    DIR="$ROOT/Upstreams"   # §11.4.29 legacy spelling, accepted during the transition
fi
if [ ! -d "$DIR" ]; then
    echo "⏭  SKIP  C1 no upstreams/ (or Upstreams/) directory at ${ROOT} — nothing is declared, so §11.4.36's 'IF its tree contains' clause does not bind here"
    echo "----------------------------------------------------------------------"
    echo "⏭  ${GATE}: SKIP — the repository declares no upstream recipes (a null is not a PASS)"
    exit 3
fi

RECIPES="$(mktemp "${TMPDIR:-/tmp}/cm_upstreams_recipes.XXXXXX")" || blind "cannot create a scratch file"
CONFIGURED="$(mktemp "${TMPDIR:-/tmp}/cm_upstreams_configured.XXXXXX")" || blind "cannot create a scratch file"
trap 'rm -rf -- "${RECIPES:?}" "${CONFIGURED:?}"' EXIT

find "$DIR" -maxdepth 1 -name '*.sh' -type f 2>/dev/null | sort > "$RECIPES"
RECIPE_N="$(grep -c . "$RECIPES" 2>/dev/null || true)"
RECIPE_N="${RECIPE_N:-0}"
if [ "$RECIPE_N" -eq 0 ]; then
    echo "⏭  SKIP  C1 ${DIR#"$ROOT"/}/ carries no *.sh recipe — §11.4.36 binds only a tree 'populated with bash script files (recipes)'"
    echo "----------------------------------------------------------------------"
    echo "⏭  ${GATE}: SKIP -- an empty recipes directory declares nothing"
    exit 3
fi
pass "C1 ${RECIPE_N} upstream recipe(s) declared under ${DIR#"$ROOT"/}/"

# ── configured push URLs (the actual, installed state) ──────────────────────
G remote -v 2>/dev/null | awk '$3 ~ /^\(push\)$/ {print $2}' | LC_ALL=C sort -u > "$CONFIGURED"
CONF_N="$(grep -c . "$CONFIGURED" 2>/dev/null || true)"
CONF_N="${CONF_N:-0}"
[ "$CONF_N" -gt 0 ] || blind "no configured push URL could be read — 'declared but not installed' cannot be distinguished from 'no remotes at all'"

is_configured() { # is_configured <url> -> 0 found
    grep -Fxq -- "$1" "$CONFIGURED"
}

# ── control needles: certify the matching instrument BOTH ways ──────────────
needle_present="$(head -n 1 "$CONFIGURED")"
is_configured "$needle_present" \
    || blind "the URL-matching instrument did not find a URL it just read from the repository (it cannot see a positive)"
if is_configured "cm-needle-absent-$$:nowhere/nothing.git"; then
    blind "the URL-matching instrument reported a FABRICATED url as configured (it matches everything)"
fi
pass "control needles: the URL instrument finds a configured URL and rejects a fabricated one (${CONF_N} configured push URL(s))"

# ── C2/C3: every recipe declares a URL, and every declared URL is installed ─
while IFS= read -r r; do
    [ -n "$r" ] || continue
    url="$(sed -n 's/^[[:space:]]*\(export[[:space:]]\+\)\{0,1\}UPSTREAMABLE_REPOSITORY=["'"'"']\{0,1\}\([^"'"'"'[:space:]]*\)["'"'"']\{0,1\}[[:space:]]*$/\2/p' "$r" | head -n 1)"
    if [ -z "$url" ]; then
        fail "C2 ${r#"$ROOT"/} declares no UPSTREAMABLE_REPOSITORY — a recipe that declares nothing installs nothing"
        continue
    fi
    if is_configured "$url"; then
        continue
    fi
    fail "C3 ${r#"$ROOT"/} declares '${url}' but NO git remote of this repository pushes to it — this is the skipped install_upstreams invocation §11.4.36 forbids (§2.1 multi-upstream push is silently broken)"
done < "$RECIPES"
[ "$FAILN" -eq 0 ] && pass "C2/C3 every declared upstream URL is installed as a push target"

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${RECIPE_N} declared upstream(s) are all installed as push targets"
exit 0
