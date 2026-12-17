#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_binding_doc_in_repo_mutation_test.sh — §1.1 paired mutation test for
# CM-BINDING-DOC-IN-REPO.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1). The §11.4.215 test is
# mechanical — "can someone who clones ONLY this repository read the binding text
# at its declared path?" — so each sub-case moves the CONDITION across that
# boundary: absent, untracked, empty, `..`-escaping, absolute and
# symlink-resolving-outside, plus a registry that declares nothing (SKIP) and a
# restore (PASS). All work happens in a disposable mktemp -d scratch repository
# (§11.4.84, §11.4.287).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_binding_doc_in_repo_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_binding_doc_in_repo.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
REG="$D/registry.tsv"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

git -C "${D:?}" init -q
git -C "${D:?}" config user.email t@example.invalid
git -C "${D:?}" config user.name t
mkdir -p "$D/docs"
printf '# Binding rules\n\nThis text binds the work.\n' > "$D/docs/binding.md"
printf '# Another binding text\n' > "$D/docs/second.md"
printf 'plain\n' > "$D/README.md"
git -C "${D:?}" add -A
git -C "${D:?}" commit -qm fixture

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$D" --registry "$REG" >"$OUT" 2>&1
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

# T1 golden-good — both registered texts are in-repo, tracked, non-empty
printf '# registry\ndocs/binding.md\tbinds the whole corpus\ndocs/second.md\tbinds a second area\n' > "$REG"
expect_rc "T1 golden-GOOD (registered texts in-repo, tracked, non-empty)" 0 "VERDICT: PASS"

# T2 mutation — ABSENT: the classic out-of-tree / sibling-checkout binding doc
printf 'docs/never_existed.md\tthe out-of-tree case\n' > "$REG"
expect_rc "T2 mutation (registered document absent from this repository)" 1 "reason=ABSENT"

# T3 mutation — UNTRACKED: present on disk, invisible to a fresh clone
printf 'docs/unlisted.md\tnever committed\n' > "$REG"
printf 'binds nothing in a clone\n' > "$D/docs/unlisted.md"
expect_rc "T3 mutation (document present but untracked)" 1 "reason=UNTRACKED"

# T4 mutation — EMPTY: a zero-length binding text binds nothing
printf 'docs/empty.md\tzero length\n' > "$REG"
: > "$D/docs/empty.md"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm empty-doc
expect_rc "T4 mutation (zero-length binding document)" 1 "reason=EMPTY"

# T5 mutation — ESCAPES_ROOT: a '..' declaration reaching a sibling checkout
printf '../elsewhere/rules.md\ta sibling checkout\n' > "$REG"
expect_rc "T5 mutation ('..' path escaping the repository)" 1 "reason=ESCAPES_ROOT"

# T6 mutation — ABSOLUTE_PATH
printf '/tmp/rules.md\tan absolute out-of-tree path\n' > "$REG"
expect_rc "T6 mutation (absolute out-of-tree path)" 1 "reason=ABSOLUTE_PATH"

# T7 mutation — RESOLVES_OUTSIDE_ROOT: a tracked symlink whose target leaves
ln -sfn /etc/hostname "$D/docs/link.md"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm symlink-out
printf 'docs/link.md\tdeclared, but the bytes live outside\n' > "$REG"
expect_rc "T7 mutation (tracked symlink resolving outside the root)" 1 "reason=RESOLVES_OUTSIDE_ROOT"

# T8 SKIP: a registry that declares nothing binds nothing here
printf '# only comments\n\n' > "$REG"
expect_rc "T8 empty registry correctly SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T9 restore → PASS again
printf 'docs/binding.md\tbinds the whole corpus\n' > "$REG"
expect_rc "T9 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-BINDING-DOC-IN-REPO is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; absent, untracked, empty, '..'-escaping, absolute and symlink-out cases each FAIL citing their own reason; an empty registry SKIPs; restore PASSes"
exit 0
