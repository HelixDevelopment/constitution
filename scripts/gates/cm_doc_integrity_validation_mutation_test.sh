#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_doc_integrity_validation_mutation_test.sh — §1.1 paired mutation test for
# CM-DOC-INTEGRITY-VALIDATION.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) by mutating the CONDITION — a tracked
# file's CONTENT and its line endings — inside a disposable mktemp -d scratch git
# repository, never an artefact of this repository (§11.4.287). Each mutation
# plants one real corruption class and requires the gate to name it; the honest
# SKIP (empty scope) and BLIND (no git work-tree) paths are covered too, and a
# restore proves no sticky failure state.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_doc_integrity_validation_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_doc_integrity_validation.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

R="$D/repo"
git init -q -b main "$R"
git -C "$R" config user.email t@example.invalid
git -C "$R" config user.name t
mkdir -p "$R/docs" "$R/scripts" "$R/excluded"
printf '# Doc\n\nplain prose\n' > "$R/docs/guide.md"
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/scripts/tool.sh"
printf '# Excluded\n' > "$R/excluded/skip.md"
git -C "$R" add -A
git -C "$R" commit -qm fixture

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$R" --exclude excluded/ >"$OUT" 2>&1
    rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

# T1 golden-good — clean tracked tree
expect_rc "T1 golden-GOOD (clean tracked tree)" 0 "VERDICT: PASS"

# T2 mutation — a committed merge-conflict marker trio (§11.4.41 step 3 class)
printf '# Doc\n<<<<<<< HEAD\nours\n=======\ntheirs\n>>>>>>> branch\n' > "$R/docs/guide.md"
expect_rc "T2 mutation (committed conflict markers)" 1 "reason=CONFLICT-MARKER-OURS"

# T3 mutation — a bare separator line only (the subtle half of the same class)
printf '# Doc\nplain\n=======\nmore\n' > "$R/docs/guide.md"
expect_rc "T3 mutation (bare conflict separator line)" 1 "reason=CONFLICT-MARKER-SEPARATOR"

# T4 mutation — CRLF in a tracked shell script (the shebang-corruption class)
printf '#!/usr/bin/env bash\r\nexit 0\r\n' > "$R/scripts/tool.sh"
git -C "$R" add -A; git -C "$R" commit -qm crlf
expect_rc "T4 mutation (CRLF line endings in a tracked script)" 1 "reason=CRLF-LINE-ENDING"
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/scripts/tool.sh"   # restore LF before the next case

# T5 the DECLARED exclude is honoured: a marker inside an excluded prefix is not measured
printf '# Doc\n\nplain prose\n' > "$R/docs/guide.md"        # restore the clean doc first
printf '<<<<<<< HEAD\nours\n' > "$R/excluded/skip.md"
bash "$gate" --root "$R" --exclude excluded/ >"$OUT" 2>&1; rc=$?
if [ "$rc" -ne 0 ]; then
    note "T5 an EXCLUDED prefix must not be measured (rc=${rc})"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
else
    note "T5 declared exclude honoured (excluded marker not measured, rc=0)"
fi
# ... and the SAME file IS measured when the exclusion is lifted (the scope is
# data, not a hole: widening it finds the corruption).
bash "$gate" --root "$R" --exclude "__nothing__/" >"$OUT" 2>&1; rc=$?
if [ "$rc" -ne 1 ] || ! grep -qF "reason=CONFLICT-MARKER-OURS" "$OUT"; then
    note "T5b lifting the exclusion must reveal the marker (rc=${rc})"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
else
    note "T5b lifting the exclusion reveals the marker (rc=1)"
fi

# T6 honest SKIP — a scope that matches zero tracked text files
git -C "$R" add -A; git -C "$R" commit -qm allgone >/dev/null 2>&1 || true
rm -rf "${R:?}/docs" "${R:?}/scripts" "${R:?}/excluded"
git -C "$R" add -A; git -C "$R" commit -qm empty >/dev/null 2>&1
expect_rc "T6 empty scope correctly SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T7 BLIND — not a git work-tree, so the tracked set cannot be read
mkdir -p "$D/nogit/docs"
printf '# Doc\n' > "$D/nogit/docs/guide.md"
bash "$gate" --root "$D/nogit" >"$OUT" 2>&1; rc=$?
if [ "$rc" -ne 2 ]; then
    note "T7 non-git root INCORRECT rc=${rc} (expected 2)"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
else
    note "T7 non-git root correctly BLINDs (rc=2)"
fi

# T8 restore — clean tree is GREEN again
mkdir -p "$R/docs"
printf '# Doc\n\nplain prose\n' > "$R/docs/guide.md"
git -C "$R" add -A; git -C "$R" commit -qm restored
expect_rc "T8 restore is GREEN again (no sticky failure state)" 0 "VERDICT: PASS"

if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) behaved incorrectly"
    exit 1
fi
echo "MUTATION-TEST: PASS — every sub-case moved the gate as required"
exit 0
