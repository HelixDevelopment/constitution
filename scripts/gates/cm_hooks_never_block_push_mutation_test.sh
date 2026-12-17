#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_hooks_never_block_push_mutation_test.sh — §1.1 paired mutation test for
# CM-HOOKS-NEVER-BLOCK-PUSH.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) rather than decoration. Every mutation
# changes the CONDITION the gate asserts — WHICH HOOK GIT WILL RUN and WHAT IT
# INVOKES (D43: the property, never an artefact the gate merely reads) — and the
# control-needle cases (a benign neighbour non-validating hook, a `--no-verify`
# mention inside a portable COMMENT) make it impossible for a gate that rejects
# everything to score here (§11.4.201(1) false-positive guard).
# All work happens in a disposable `mktemp -d` scratch git repo; the real tree
# is never touched (§11.4.84).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_hooks_never_block_push_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, git
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_hooks_never_block_push.sh · §1.1 · §11.4.234(B) · §11.4.201(1)
# Classification: universal (§11.4.17).
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_hooks_never_block_push.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT

new_repo() { # new_repo <dir> -> a fresh git work tree with git's stock hooks dir
    mkdir -p "$1"; ( cd "$1" && git init -q . ) >/dev/null 2>&1
}
run() { # run <want_rc> <label> <root> [env assignments…]
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    out=$(env "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}
hooks_of() { ( cd "$1" && git rev-parse --git-path hooks ); }

# 0. SKIP, never a PASS, outside a git work tree.
t0="$scratch/t0"; mkdir -p "$t0"
run 3 "SKIP — not a git work tree (no hook can be wired)" "$t0"

# 1. golden-good: a stock repository (only git's non-executable .sample files).
t1="$scratch/t1"; new_repo "$t1"
run 0 "golden-good — stock hooks dir holds only non-executable samples" "$t1"

# 2. CONTROL NEEDLE: a NON-validating executable hook must NOT fire. A gate that
#    rejects every hook would fail here.
printf '#!/bin/sh\nexit 0\n' > "$t1/$(hooks_of "$t1")/pre-push"; chmod +x "$t1/$(hooks_of "$t1")/pre-push"
run 0 "control needle — an executable hook that validates nothing is not blocking" "$t1"

# 3. CONTROL NEEDLE: a non-executable hook is IGNORED by git, so it cannot block.
printf '#!/bin/sh\nbash scripts/gates/cm_anything.sh\n' > "$t1/$(hooks_of "$t1")/pre-commit"; chmod -x "$t1/$(hooks_of "$t1")/pre-commit"
run 0 "control needle — a non-executable validation hook is not runnable, so not blocking" "$t1"

# 4. MUTATION — condition: an AUTOMATIC hook that invokes a gate.
t4="$scratch/t4"; new_repo "$t4"
printf '#!/bin/sh\nbash scripts/gates/cm_no_active_ci.sh || exit 1\n' > "$t4/$(hooks_of "$t4")/pre-push"; chmod +x "$t4/$(hooks_of "$t4")/pre-push"
run 1 "mutation hook — executable pre-push invoking a gate blocks every push" "$t4"

# 5. MUTATION — condition: a hook invoking a multi-minute SWEEP.
t5="$scratch/t5"; new_repo "$t5"
printf '#!/bin/sh\nexec bash scripts/verify-all-constitution-rules.sh\n' > "$t5/$(hooks_of "$t5")/pre-push"; chmod +x "$t5/$(hooks_of "$t5")/pre-push"
run 1 "mutation sweep — executable pre-push invoking the full sweep" "$t5"

# 6. MUTATION — condition: the routine push path bypasses verification.
t6="$scratch/t6"; new_repo "$t6"; mkdir -p "$t6/scripts"
printf '#!/usr/bin/env bash\ngit commit -m x\ngit push --no-verify\n' > "$t6/scripts/commit-push-all.sh"
run 1 "mutation no-verify — the routine push path uses --no-verify" "$t6"

# 7. CONTROL NEEDLE: the SAME flag inside a portable comment (documentation, a
#    remediation hint) must NOT fire.
t7="$scratch/t7"; new_repo "$t7"; mkdir -p "$t7/scripts"
printf '#!/usr/bin/env bash\n# never reach for --no-verify; fix the gate instead\ngit push\n' > "$t7/scripts/commit-push-all.sh"
run 0 "control needle — --no-verify named only in a comment is not usage" "$t7"

# 8. Restore-to-PASS: the gate re-evaluates live, it is not stuck on a verdict.
rm -f "$t4/$(hooks_of "$t4")/pre-push"
run 0 "restore — blocking hook removed, gate PASSes again" "$t4"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
