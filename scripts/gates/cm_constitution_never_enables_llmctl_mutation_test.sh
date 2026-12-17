#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_constitution_never_enables_llmctl_mutation_test.sh — §1.1 paired mutation
# test for CM-CONSTITUTION-NEVER-ENABLES-LLMCTL.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1), in BOTH directions:
#   * each forbidden invocation class planted in a TRACKED script makes it FAIL
#     citing that class (enable / disable / boot-unit / switch);
#   * the SANCTIONED on-demand calls (`llmctl start`, `llmctl stop`, `llmctl
#     capacity`, `llmctl require-validated`) do NOT fire, and a commented-out
#     mention does not fire — the §11.4.201(1) false-positive guard, because a
#     check that refuses the anchor's own required behaviour is a FAIL-bluff;
#   * an UNTRACKED script is out of scope;
#   * a repository with no shell script SKIPs rather than passing.
# All work happens in a disposable mktemp -d scratch repository (§11.4.84,
# §11.4.287).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_constitution_never_enables_llmctl_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_constitution_never_enables_llmctl.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

git -C "${D:?}" init -q
git -C "${D:?}" config user.email t@example.invalid
git -C "${D:?}" config user.name t

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$D" >"$OUT" 2>&1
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

# T1 golden-good — only the sanctioned on-demand calls
cat > "$D/decide.sh" <<'SH'
#!/usr/bin/env bash
llmctl capacity --json gemma3-4b
llmctl start gemma3-4b
llmctl require-validated gemma3-4b
llmctl stop gemma3-4b
SH
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm good
expect_rc "T1 golden-GOOD (sanctioned start/stop/capacity/require-validated only)" 0 "VERDICT: PASS"

# T2 mutation — enable-class
printf 'llmctl enable gemma3-4b\n' >> "$D/decide.sh"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm enable
expect_rc "T2 mutation ('llmctl enable' in tracked automation)" 1 "class=enable-class"

# T3 mutation — enable-class via disable
sed -i 's/^llmctl enable gemma3-4b$/llmctl disable gemma3-4b/' "$D/decide.sh"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm disable
expect_rc "T3 mutation ('llmctl disable' in tracked automation)" 1 "class=enable-class"

# T4 mutation — boot-unit-class
sed -i 's/^llmctl disable gemma3-4b$/systemctl --user enable llmctl@vision.service/' "$D/decide.sh"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm bootunit
expect_rc "T4 mutation (systemctl enable of an llmctl unit)" 1 "class=boot-unit-class"

# T5 mutation — eviction-class
sed -i 's|^systemctl --user enable llmctl@vision.service$|llmctl switch vision|' "$D/decide.sh"
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm switch
expect_rc "T5 mutation (evicting 'llmctl switch')" 1 "class=eviction-class"

# T6 restore + commented mention → PASS (the comment is a carrier, not an execution)
cat > "$D/decide.sh" <<'SH'
#!/usr/bin/env bash
# llmctl enable gemma3-4b   -- operator-only, deliberately NOT run here (§11.4.291(G))
llmctl start gemma3-4b
SH
git -C "${D:?}" add -A; git -C "${D:?}" commit -qm commented
expect_rc "T6 commented-out mention plus sanctioned start → PASS (false-positive guard)" 0 "VERDICT: PASS"

# T7 UNTRACKED script is out of scope: an uncommitted scratch script must not
# move the verdict, because it is not SHIPPED automation.
printf 'llmctl enable gemma3-4b\n' > "$D/scratch_untracked.sh"
expect_rc "T7 untracked scratch script is out of scope → PASS unchanged" 0 "VERDICT: PASS"
rm -f "$D/scratch_untracked.sh"

# T8 SKIP: a repository that tracks no shell script was not scanned
E="$D/noscripts"
mkdir -p "$E"
git -C "$E" init -q
git -C "$E" config user.email t@example.invalid
git -C "$E" config user.name t
printf 'text\n' > "$E/README.md"
git -C "$E" add -A; git -C "$E" commit -qm none
rc_none=0
bash "$gate" --root "$E" >"$OUT" 2>&1 || rc_none=$?
if [ "$rc_none" -eq 3 ] && grep -qF "VERDICT: SKIP" "$OUT"; then
    note "T8 script-free repository correctly SKIPs (an empty corpus is never a PASS)"
else
    note "T8 script-free repository did NOT SKIP (rc=${rc_none}) — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
fi

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-CONSTITUTION-NEVER-ENABLES-LLMCTL is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — enable/disable/boot-unit/switch each FAIL citing their class; the sanctioned on-demand path and a commented mention PASS (false-positive guard); an untracked script is out of scope; a script-free repo SKIPs"
exit 0
