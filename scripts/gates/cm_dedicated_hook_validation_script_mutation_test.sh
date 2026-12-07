#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_dedicated_hook_validation_script_mutation_test.sh — §1.1 paired mutation
# test for CM-DEDICATED-HOOK-VALIDATION-SCRIPT.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Every mutation changes the CONDITION —
# the EXISTENCE, EXECUTABILITY, PARSEABILITY, ORDER or BYPASS-FREE-ness of the
# dedicated five-stage entrypoint (D43: the property, never an artefact the gate
# merely reads) — and the control-needle cases (an unrelated extra script in the
# tree, a stage word appearing in prose) make it impossible for a gate that
# rejects everything to score here (§11.4.201(1)).
# Disposable `mktemp -d` scratch tree; the real tree is never touched.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_dedicated_hook_validation_script_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_dedicated_hook_validation_script.sh · §1.1 · §11.4.234(A) ·
#   §11.4.201(1)
# Classification: universal (§11.4.17).
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_dedicated_hook_validation_script.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf "$scratch"' EXIT

run() { # run <want_rc> <label> <root> [env assignments…]
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    # HELIX_TEST_MODE=1 is the documented test seam of the gate's verdict-affecting overrides
    # (scripts/lib/gate_env_override.sh): without it the gate ignores every override and uses its real defaults.
    out=$(env HELIX_TEST_MODE=1 "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

mk_good() { # mk_good <root> — the five stages, in the mandated order, executable
    mkdir -p "$1/scripts"
    cat > "$1/scripts/commit-push-all.sh" <<'EOS'
#!/usr/bin/env bash
set -euo pipefail
echo "== stage 1/n: sync submodules =="
git submodule update --init --recursive
echo "== stage 2/n: commit pending state =="
git add -A && git commit -m wip || true
echo "== stage 3/n: validate =="
bash scripts/verify-all-constitution-rules.sh
echo "== stage 4/n: push to all upstreams =="
git push --all origin
echo "== stage 5/n: verify clean =="
test -z "$(git status --porcelain)"
EOS
    chmod +x "$1/scripts/commit-push-all.sh"
}

# 0. SKIP, never a PASS: no wiring and no script means no mechanism at all.
t0="$scratch/t0"; mkdir -p "$t0"
run 3 "SKIP — no hook wiring and no dedicated script (latent, not PASS)" "$t0" CM_HOOK_WIRING=off

# 1. FAIL: wiring present but the destination script is absent — half a mechanism.
run 1 "mutation absent — hooks wired, dedicated script missing" "$t0" CM_HOOK_WIRING=on

# 2. golden-good.
t1="$scratch/t1"; mk_good "$t1"
run 0 "golden-good — five stages, in order, executable, parseable" "$t1" CM_HOOK_WIRING=off

# 3. CONTROL NEEDLE: an unrelated extra script in the tree must NOT fire.
printf '#!/usr/bin/env bash\necho unsync\n' > "$t1/scripts/unrelated.sh"; chmod +x "$t1/scripts/unrelated.sh"
run 0 "control needle — a benign neighbour script does not trigger rejection" "$t1" CM_HOOK_WIRING=off

# 4. MUTATION — condition: EXECUTABILITY.
t4="$scratch/t4"; mk_good "$t4"; chmod -x "$t4/scripts/commit-push-all.sh"
run 1 "mutation exec — the entrypoint is not executable" "$t4" CM_HOOK_WIRING=off

# 5. MUTATION — condition: a STAGE IS MISSING (the closing verification).
t5="$scratch/t5"; mk_good "$t5"
sed -i '/stage 5\/n/d; /git status --porcelain/d' "$t5/scripts/commit-push-all.sh"
run 1 "mutation stage — the closing verify stage removed" "$t5" CM_HOOK_WIRING=off

# 6. MUTATION — condition: STAGE ORDER (validate after push; rows renumbered so
#    the labels are still present the mandated order is broken).
t6="$scratch/t6"; mk_good "$t6"
python3 - "$t6/scripts/commit-push-all.sh" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
a = 'echo "== stage 3/n: validate =="\nbash scripts/verify-all-constitution-rules.sh\n'
b = 'echo "== stage 4/n: push to all upstreams =="\ngit push --all origin\n'
assert a in s and b in s
open(p, 'w').write(s.replace(a + b, b + a))
PY
run 1 "mutation order — validate moved after push" "$t6" CM_HOOK_WIRING=off

# 7. MUTATION — condition: PARSEABILITY under the interpreter the shebang names
#    (`local x=1` at top level of a #!/bin/sh script parses nowhere).
t7="$scratch/t7"; mk_good "$t7"
printf '#!/bin/sh\nif then fi\n' > "$t7/scripts/commit-push-all.sh"
run 1 "mutation parse — the script does not parse" "$t7" CM_HOOK_WIRING=off

# 8. MUTATION — condition: the routine path BYPASSES verification.
t8="$scratch/t8"; mk_good "$t8"
printf 'git push --no-verify origin\n' >> "$t8/scripts/commit-push-all.sh"
run 1 "mutation bypass — the entrypoint carries --no-verify" "$t8" CM_HOOK_WIRING=off

# 9. Restore-to-PASS: the gate re-evaluates live, it is not stuck on a verdict.
mk_good "$t4"
run 0 "restore — stage 1..5 back in order, gate PASSes again" "$t4" CM_HOOK_WIRING=off

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
