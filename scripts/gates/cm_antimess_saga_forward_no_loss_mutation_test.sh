#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_antimess_saga_forward_no_loss_mutation_test.sh — §1.1 paired mutation test
# for cm_antimess_saga_forward_no_loss.sh (§11.4.233(D)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by planting a REAL destructive
# reconciliation shape in a declared reconciler inside a disposable scratch tree
# (§11.4.84). D43: the mutations add/remove the destructive invocation itself —
# never decoration, and never a comment that merely NAMES the shape.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (a reconciler that finishes the legs forward) PASSES.
#   T2 mutate CONDITION: `git push --force` in a detector -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: `git reset --hard` in a detector -> FAILs.
#   T5 mutate CONDITION: `git merge -s ours` in a detector -> FAILs.
#   T6 mutate CONDITION: `git branch -D` in a detector -> FAILs.
#   T7 false-positive guard: a COMMENT naming a destructive shape does not FAIL
#      (the carrier-vs-thing rule, §11.4.201(7)(a)).
#   T8 false-positive guard: a mutation test's scratch-repo `git reset --hard`
#      is out of scope (paired tests are not real-tree reconcilers) -> PASSes.
#   T9 mutate CONDITION: a declared detector path that does not exist -> FAILs.
#   T10 SKIP path: no catalogue -> exit 3, never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_saga_forward_no_loss_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)). No git operation is run by
#   the gate or this harness outside the scratch tree.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.233(D), §9.2, §11.4.113, cm_antimess_saga_forward_no_loss.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_antimess_saga_forward_no_loss.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-220)"
    fi
}

# The fixture's reconciler converges FORWARD: it fetches, merges main into the
# mirror and fast-forwards the push. Nothing destructive.
mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/config" "${scratch}/proj/scripts/gates"
    cat > "${scratch}/proj/config/antimess_invariants.tsv" << 'EOF'
# test catalogue
INV-R-01	R	the mirror holds the landed tip	scripts/gates/cm_recon.sh	scripts/gates/cm_recon_mutation_test.sh	auto-safe	exit-code
EOF
    cat > "${scratch}/proj/scripts/gates/cm_recon.sh" << 'EOF'
#!/usr/bin/env bash
# forward-only reconciler: finish the remaining leg
set -eu
git fetch --all --prune
git merge --ff-only "origin/main"
git push origin "HEAD:main"
EOF
    chmod +x "${scratch}/proj/scripts/gates/cm_recon.sh"
    cat > "${scratch}/proj/scripts/gates/cm_recon_mutation_test.sh" << 'EOF'
#!/usr/bin/env bash
# a §1.1 mutation test: its scratch-repo git state is disposable by design
d="$(mktemp -d)"
( cd "$d" && git init -q . && git reset -q --hard HEAD~1 ) || true
EOF
    chmod +x "${scratch}/proj/scripts/gates/cm_recon_mutation_test.sh"
}

# ---- T1 golden-good ----
mk_fixture
expect_rc 0 "T1 golden-GOOD: a forward-only reconciler PASSES" --root "${scratch}/proj"

# ---- T2 mutate the CONDITION: force-push ----
mk_fixture
printf 'git push --force origin HEAD:main\n' >> "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 1 "T2 mutate CONDITION: git push --force in a detector FAILs" --root "${scratch}/proj"

# ---- T3 restore ----
mk_fixture
expect_rc 0 "T3 restore -> PASSES again" --root "${scratch}/proj"

# ---- T4 mutate the CONDITION: reset --hard ----
mk_fixture
printf 'git reset --hard HEAD~3\n' >> "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 1 "T4 mutate CONDITION: git reset --hard in a detector FAILs" --root "${scratch}/proj"

# ---- T5 mutate the CONDITION: merge -s ours ----
mk_fixture
printf 'git merge -s ours origin/main\n' >> "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 1 "T5 mutate CONDITION: git merge -s ours in a detector FAILs" --root "${scratch}/proj"

# ---- T6 mutate the CONDITION: delete an unmerged branch ----
mk_fixture
printf 'git branch -D feature/unmerged\n' >> "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 1 "T6 mutate CONDITION: git branch -D in a detector FAILs" --root "${scratch}/proj"

# ---- T7 false-positive guard: a comment naming the shape is a CARRIER ----
mk_fixture
printf '# never run `git push --force` here; the saga converges forward\n' >> "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 0 "T7 false-positive guard: a COMMENT naming a destructive shape does not FAIL (§11.4.201(7)(a))" --root "${scratch}/proj"

# ---- T8 false-positive guard: paired-test scratch repos are out of scope ----
mk_fixture
expect_rc 0 "T8 false-positive guard: the paired test's scratch-repo git reset --hard is out of scope" --root "${scratch}/proj"

# ---- T9 mutate the CONDITION: the declared detector does not exist ----
mk_fixture
rm -f "${scratch}/proj/scripts/gates/cm_recon.sh"
expect_rc 1 "T9 mutate CONDITION: declared detector missing FAILs" --root "${scratch}/proj"

# ---- T10 SKIP path ----
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T10 SKIP path: no catalogue -> exit 3, never PASS" --root "${scratch}/empty"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
