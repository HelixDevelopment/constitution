#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_code_index_agent_accessible_mutation_test.sh — §1.1 paired mutation test
# for CM-CODE-INDEX-AGENT-ACCESSIBLE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1): a golden-good configuration
# PASSes; each distinct DEFECT CLASS — dangling definition, untracked target,
# empty target, enabled-but-undeclared name — makes it FAIL citing that class;
# an unparseable config is BLIND rather than a pass; a config-free root is SKIP
# rather than a pass; and restoring the good configuration PASSes again (the
# gate re-evaluates live, it is not stuck red). Every mutation changes the
# CONDITION the gate asserts, never the gate or an artefact of it.
#
# All work happens in a disposable mktemp -d scratch repository (§11.4.84 —
# never the real working tree, §11.4.287).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_code_index_agent_accessible_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required.
#   1 — at least one sub-case did NOT behave as required (the gate is decoration).
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_code_index_agent_accessible.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

fail_count=0
OUT="$D/out.txt"
note() { echo "MUTATION-TEST: $*"; }

run_gate() { bash "$gate" --root "$D" >"$OUT" 2>&1; echo $?; }

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    rc="$(run_gate)"
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"
        sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1))
        return
    fi
    if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"
        sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1))
        return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

# ---- scratch repository with a tracked, resolvable index server ------------
git -C "${D:?}" init -q
git -C "${D:?}" config user.email t@example.invalid
git -C "${D:?}" config user.name t
mkdir -p "$D/scripts/codegraph"
printf '#!/usr/bin/env bash\nexit 0\n' > "$D/scripts/codegraph/codegraph_mcp.sh"
cat > "$D/.mcp.json" <<'JSON'
{
  "mcpServers": {
    "codegraph": {
      "command": "bash",
      "args": ["${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh", "serve", "--mcp"]
    }
  }
}
JSON
cat > "$D/opencode.json" <<'JSON'
{ "mcp": { "codegraph": { "type": "local" } } }
JSON
git -C "${D:?}" add -A
git -C "${D:?}" commit -qm fixture

# T1 golden-good
expect_rc "T1 golden-GOOD (declared + tracked target, consistent name set)" 0 "VERDICT: PASS"

# T2 mutation — DANGLING_DEFINITION: the definition names a file that is absent
cat > "$D/.mcp.json" <<'JSON'
{ "mcpServers": { "codegraph": { "command": "bash", "args": ["${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/not_here.sh"] } } }
JSON
expect_rc "T2 mutation (dangling definition)" 1 "DANGLING_DEFINITION"

# T3 mutation — UNTRACKED_TARGET: file present on disk, absent from the index
mkdir -p "$D/scripts/ghost"
printf '#!/usr/bin/env bash\nexit 0\n' > "$D/scripts/ghost/mcp.sh"
cat > "$D/.mcp.json" <<'JSON'
{ "mcpServers": { "ghost": { "command": "bash", "args": ["scripts/ghost/mcp.sh"] } } }
JSON
expect_rc "T3 mutation (untracked target — a fresh clone has no such file)" 1 "UNTRACKED_TARGET"

# T4 mutation — EMPTY_TARGET: zero-length script
: > "$D/scripts/codegraph/empty_mcp.sh"
git -C "${D:?}" add -A
git -C "${D:?}" commit -qm empty
cat > "$D/.mcp.json" <<'JSON'
{ "mcpServers": { "codegraph": { "command": "bash", "args": ["scripts/codegraph/empty_mcp.sh"] } } }
JSON
expect_rc "T4 mutation (zero-length target)" 1 "EMPTY_TARGET"

# T5 mutation — ENABLED_BUT_UNDECLARED: an agent config enables a name the
# committed mcp config does not declare
cat > "$D/.mcp.json" <<'JSON'
{ "mcpServers": { "codegraph": { "command": "bash", "args": ["scripts/codegraph/codegraph_mcp.sh"] } } }
JSON
cat > "$D/opencode.json" <<'JSON'
{ "mcp": { "codegraph": { "type": "local" }, "lumen": { "type": "local" } } }
JSON
git -C "${D:?}" add -A
git -C "${D:?}" commit -qm undeclared
expect_rc "T5 mutation (enabled-but-undeclared server name)" 1 "ENABLED_BUT_UNDECLARED"

# T6 mutation — unparseable config is BLIND, never a pass
printf '{ not json\n' > "$D/.mcp.json"
expect_rc "T6 mutation (unparseable mcp config → BLIND)" 2 "BLIND"

# T7 SKIP: a root with no mcp config and no agent config at all
mkdir -p "$D/empty"
E="$D/empty"
git -C "$E" init -q
git -C "$E" config user.email t@example.invalid
git -C "$E" config user.name t
printf 'x\n' > "$E/README.md"; git -C "$E" add -A; git -C "$E" commit -qm empty
rc_empty=0
bash "$gate" --root "$E" >"$OUT" 2>&1 || rc_empty=$?
if [ "$rc_empty" -eq 3 ] && grep -qF "VERDICT: SKIP" "$OUT"; then
    note "T7 config-free root correctly SKIPs (absence is never a PASS)"
else
    note "T7 config-free root did NOT SKIP (rc=${rc_empty}) — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
fi

# T8 restore → PASS again (the gate is not stuck red)
cat > "$D/.mcp.json" <<'JSON'
{ "mcpServers": { "codegraph": { "command": "bash", "args": ["scripts/codegraph/codegraph_mcp.sh"] } } }
JSON
cat > "$D/opencode.json" <<'JSON'
{ "mcp": { "codegraph": { "type": "local" } } }
JSON
git -C "${D:?}" add -A
git -C "${D:?}" commit -qm restored
expect_rc "T8 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-CODE-INDEX-AGENT-ACCESSIBLE is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes, every defect class (dangling/untracked/empty/undeclared) FAILs citing its own reason, an unparseable config is BLIND, a config-free root SKIPs, and the restore PASSes"
exit 0
