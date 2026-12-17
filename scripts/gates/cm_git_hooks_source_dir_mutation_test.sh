#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_git_hooks_source_dir_mutation_test.sh — §1.1 paired mutation test for
# CM-GIT-HOOKS-SOURCE-DIR.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1): each sub-case mutates the CONDITION
# (the hooks source tree) inside a disposable mktemp -d scratch git repository —
# never an artefact of this repository (§11.4.287) — and requires the gate to
# move off PASS in the specific way that condition deserves, including the
# honest SKIP (no hook body) and the BLIND (no git work-tree) paths.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_git_hooks_source_dir_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_git_hooks_source_dir.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

R="$D/repo"
git init -q -b main "$R"
git -C "$R" config user.email t@example.invalid
git -C "$R" config user.name t
mkdir -p "$R/scripts/hooks"
printf 'plain\n' > "$R/README.md"
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/scripts/hooks/guard-one.sh"
printf '#!/usr/bin/env bash\ntrue\n' > "$R/scripts/hooks/lib-helper.sh"
printf 'not a script\n' > "$R/scripts/hooks/README.txt"
git -C "$R" add -A
git -C "$R" commit -qm fixture

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$R" >"$OUT" 2>&1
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

# T1 golden-good — tracked hooks dir, two parse-clean hook bodies
expect_rc "T1 golden-GOOD (tracked hooks dir, hook bodies parse)" 0 "VERDICT: PASS"

# T2 mutation — ABSENT hooks dir
mv "$R/scripts/hooks" "$D/hooks_moved"
expect_rc "T2 mutation (declared hooks dir absent)" 1 "reason=ABSENT"
mv "$D/hooks_moved" "$R/scripts/hooks"

# T3 mutation — UNTRACKED hooks dir: present on disk, invisible to a fresh clone
git -C "$R" rm -r -q --cached scripts/hooks
expect_rc "T3 mutation (hooks dir present but untracked)" 1 "reason=UNTRACKED"
git -C "$R" add -A

# T4 mutation — a hook body that cannot parse
printf 'if then fi\n' > "$R/scripts/hooks/guard-broken.sh"
git -C "$R" add -A; git -C "$R" commit -qm broken
expect_rc "T4 mutation (hook body does not parse)" 1 "reason=UNPARSABLE"
rm -f "$R/scripts/hooks/guard-broken.sh"; git -C "$R" add -A; git -C "$R" commit -qm unbroken

# T5 mutation — a zero-length hook body
: > "$R/scripts/hooks/guard-empty.sh"
git -C "$R" add -A; git -C "$R" commit -qm empty
expect_rc "T5 mutation (zero-length hook body)" 1 "reason=EMPTY"
rm -f "$R/scripts/hooks/guard-empty.sh"; git -C "$R" add -A; git -C "$R" commit -qm unempty

# T6 honest SKIP — tracked hooks dir with no '*.sh' hook body at all
git -C "$R" rm -q --cached scripts/hooks/guard-one.sh scripts/hooks/lib-helper.sh
rm -f "$R/scripts/hooks/guard-one.sh" "$R/scripts/hooks/lib-helper.sh"
git -C "$R" add -A; git -C "$R" commit -qm nohooks
expect_rc "T6 zero hook bodies correctly SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T7 BLIND — not a git work-tree, so tracked-ness cannot be read
mkdir -p "$D/nogit/scripts/hooks"
printf '#!/usr/bin/env bash\ntrue\n' > "$D/nogit/scripts/hooks/guard-one.sh"
bash "$gate" --root "$D/nogit" >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 2 ]; then
    note "T7 non-git root INCORRECT rc=${rc} (expected 2)"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
elif grep -qF "VERDICT" "$OUT"; then
    note "T7 non-git root must not print a VERDICT line (a BLIND is not a verdict)"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
else
    note "T7 non-git root correctly BLINDs (rc=2, no verdict line)"
fi

# T8 restore — the fixture is clean again and the gate is GREEN (no sticky state)
git -C "$R" add -A; git -C "$R" commit -qm restore >/dev/null 2>&1
mkdir -p "$R/scripts/hooks"
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/scripts/hooks/guard-one.sh"
git -C "$R" add -A; git -C "$R" commit -qm restored
expect_rc "T8 restore is GREEN again (no sticky failure state)" 0 "VERDICT: PASS"

if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) behaved incorrectly"
    exit 1
fi
echo "MUTATION-TEST: PASS — every sub-case moved the gate as required"
exit 0
