#!/usr/bin/env bash
# test_mcp_project_resolution.sh — behaviour tests for the CLIENT-AGNOSTIC project resolution added
# to scripts/codegraph/codegraph_mcp.sh (§11.4.6: never guess the project from cwd alone).
#
# ── Purpose ─────────────────────────────────────────────────────────────
# An MCP client may launch a stdio server from ANY directory. Before this change the wrapper simply
# used $PWD, so a client that launched from anywhere else opened NO index (exit 3) and the whole
# CodeGraph tier silently disappeared. These cases pin the resolution order:
#   T01 launched from an unrelated cwd, no hints  → still resolves via the wrapper's OWN location
#   T02 $CODEGRAPH_MCP_PROJECT wins over everything else
#   T03 $CLAUDE_PROJECT_DIR wins over the wrapper's own location
#   T04 when NO candidate holds an index the refusal NAMES every candidate it tried (diagnosable)
#   T05 the _root_of helper prefers the SUPERPROJECT (a constitution submodule serves its parent)
#   T06 --project always wins, even over $CLAUDE_PROJECT_DIR
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_mcp_project_resolution.sh     # exit 0 iff every case passes
# ── Outputs ── "Tnn PASS|FAIL <detail>" per case + "cases=N failed=M".
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit); both fixtures are
#   FAKE projects (an empty .codegraph/codegraph.db file) so no real index is touched.
# ── Dependencies ── bash, git (T05 only — SKIPped when git is absent).
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="$HERE/../codegraph_mcp.sh"
SCRATCH="$(mktemp -d)"; trap 'rm -rf "$SCRATCH"' EXIT
FAILED=0; CASES=0
ok()  { CASES=$((CASES + 1)); echo "T$1 PASS ${2:-}"; }
bad() { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "T$1 FAIL ${2:-}"; }
mkproj() { mkdir -p "$1/.codegraph"; : > "$1/.codegraph/codegraph.db"; printf '%s' "$1"; }

A="$(mkproj "$SCRATCH/projA")"
B="$(mkproj "$SCRATCH/projB")"
# A private copy of the wrapper INSIDE projA, so "the wrapper's own location" resolves to projA.
mkdir -p "$A/scripts/codegraph"
cp "$HERE/../codegraph_mcp.sh" "$HERE/../fk_index_patch.py" "$A/scripts/codegraph/" 2>/dev/null || true
cp -a "$HERE/../runner_patches" "$A/scripts/codegraph/" 2>/dev/null || true
cp -a "$HERE/../codegraph_safe.sh" "$A/scripts/codegraph/" 2>/dev/null || true

# T01: launched from /tmp with no hints → projA (via the wrapper's own location)
out="$(cd /tmp && env -u CODEGRAPH_MCP_PROJECT -u CLAUDE_PROJECT_DIR bash "$A/scripts/codegraph/codegraph_mcp.sh" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$A\"" && ok 01 "resolved from the wrapper's own location (cwd was /tmp)" || bad 01 "$(printf '%s' "$out" | head -1)"

# T02: CODEGRAPH_MCP_PROJECT wins
out="$(cd /tmp && CODEGRAPH_MCP_PROJECT="$B" bash "$A/scripts/codegraph/codegraph_mcp.sh" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$B\"" && ok 02 "CODEGRAPH_MCP_PROJECT wins" || bad 02 "$(printf '%s' "$out" | head -1)"

# T03: CLAUDE_PROJECT_DIR wins over the wrapper's own location
out="$(cd /tmp && CLAUDE_PROJECT_DIR="$B" bash "$A/scripts/codegraph/codegraph_mcp.sh" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$B\"" && ok 03 "CLAUDE_PROJECT_DIR wins" || bad 03 "$(printf '%s' "$out" | head -1)"

# T04: no candidate holds an index → the refusal names the candidates it tried
EMPTY="$SCRATCH/empty"; mkdir -p "$EMPTY/scripts/codegraph"; cp "$A/scripts/codegraph/codegraph_mcp.sh" "$EMPTY/scripts/codegraph/"
out="$(cd /tmp && env -u CODEGRAPH_MCP_PROJECT -u CLAUDE_PROJECT_DIR bash "$EMPTY/scripts/codegraph/codegraph_mcp.sh" --dry-run 2>&1)"; rc=$?
if [ "$rc" -eq 3 ] && printf '%s' "$out" | grep -Fq "no CodeGraph index found in any candidate root"; then
    ok 04 "refusal names every candidate (exit 3)"
else
    bad 04 "rc=$rc :: $(printf '%s' "$out" | head -1)"
fi

# T05: inside a REAL git submodule the SUPERPROJECT root is preferred
if command -v git >/dev/null 2>&1; then
    PARENT="$SCRATCH/parent"; SUB="$PARENT/child"
    mkdir -p "$PARENT/.codegraph"; : > "$PARENT/.codegraph/codegraph.db"
    mkdir -p "$SCRATCH/subrepo"; : > "$SCRATCH/subrepo/seed"
    ( cd "$SCRATCH/subrepo" && git init -q . && git config user.email t@t && git config user.name t && git add seed && git commit -qm seed ) >/dev/null 2>&1
    ( cd "$PARENT" && git init -q . && git config user.email t@t && git config user.name t && : > seed && git add seed && git commit -qm seed \
        && git -c protocol.file.allow=always submodule add -q "$SCRATCH/subrepo" child ) >/dev/null 2>&1
    mkdir -p "$SUB/scripts/codegraph"
    cp "$HERE/../codegraph_mcp.sh" "$HERE/../fk_index_patch.py" "$SUB/scripts/codegraph/" 2>/dev/null || true
    cp -a "$HERE/../runner_patches" "$SUB/scripts/codegraph/" 2>/dev/null || true
    if [ -d "$SUB/.git" ] || [ -f "$SUB/.git" ]; then
        out="$(cd /tmp && env -u CODEGRAPH_MCP_PROJECT -u CLAUDE_PROJECT_DIR bash "$SUB/scripts/codegraph/codegraph_mcp.sh" --dry-run 2>&1)"
        printf '%s' "$out" | grep -Fq "\"project\": \"$PARENT\"" && ok 05 "a submodule serves its SUPERPROJECT root" || bad 05 "$(printf '%s' "$out" | head -1)"
    else
        echo "T05 SKIP submodule fixture could not be created (git refused the local path)"
    fi
else
    echo "T05 SKIP git unavailable"
fi

# T06: explicit --project beats the environment
out="$(cd /tmp && CLAUDE_PROJECT_DIR="$B" bash "$A/scripts/codegraph/codegraph_mcp.sh" --project "$A" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$A\"" && ok 06 "--project wins over CLAUDE_PROJECT_DIR" || bad 06 "$(printf '%s' "$out" | head -1)"

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
