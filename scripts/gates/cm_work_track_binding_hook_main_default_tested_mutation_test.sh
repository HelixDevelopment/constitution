#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_work_track_binding_hook_main_default_tested_mutation_test.sh — §1.1 paired
# mutation test for CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) by mutating the CONDITION — the set of
# assertions the tracked hook TEST declares — inside a disposable mktemp -d
# scratch git repository, never an artefact of this repository (§11.4.287). The
# decisive mutation is the one §11.4.288's amendment names: dropping the
# main-default ALLOW assertion (the old comparison restored) must make the gate
# FAIL; so must dropping the BLOCKED half, and so must inverting either polarity.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_work_track_binding_hook_main_default_tested_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_work_track_binding_hook_main_default_tested.sh"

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
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/scripts/hooks/guard-work-track-binding.sh"

write_test() {   # <file> <variant>
    local f="$1" v="$2"
    case "$v" in
        both)
            cat > "$f" <<'EOS'
#!/usr/bin/env bash
assert() { local l="$1" w="$2"; [ -n "$l" ] && [ -n "$w" ]; }
assert    "this-track file staged on main, cwd under /mnt/track1 allowed"        0 "$(probe)"
assert    "other-track file staged on main, cwd under /mnt/track1 BLOCKED"       2 "$(probe)"
EOS
            ;;
        no_main_allow)   # the amendment's decisive mutation: old comparison restored
            cat > "$f" <<'EOS'
#!/usr/bin/env bash
assert() { local l="$1" w="$2"; [ -n "$l" ] && [ -n "$w" ]; }
assert    "other-track file staged on main, cwd under /mnt/track1 BLOCKED"       2 "$(probe)"
EOS
            ;;
        no_block)
            cat > "$f" <<'EOS'
#!/usr/bin/env bash
assert() { local l="$1" w="$2"; [ -n "$l" ] && [ -n "$w" ]; }
assert    "this-track file staged on main, cwd under /mnt/track1 allowed"        0 "$(probe)"
EOS
            ;;
        inverted_main)
            cat > "$f" <<'EOS'
#!/usr/bin/env bash
assert() { local l="$1" w="$2"; [ -n "$l" ] && [ -n "$w" ]; }
assert    "this-track file staged on main, cwd under /mnt/track1 allowed"        2 "$(probe)"
assert    "other-track file staged on main, cwd under /mnt/track1 BLOCKED"       2 "$(probe)"
EOS
            ;;
        no_asserts)
            printf '#!/usr/bin/env bash\necho "no assertions here"\n' > "$f"
            ;;
    esac
    chmod +x "$f"
}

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

# T1 golden-good — both halves asserted with the right polarity
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" both
git -C "$R" add -A; git -C "$R" commit -qm fixture
expect_rc "T1 golden-GOOD (both main-default assertions present)" 0 "VERDICT: PASS"

# T2 mutation — the DECISIVE one (§11.4.288): main-default ALLOW assertion removed
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" no_main_allow
git -C "$R" add -A; git -C "$R" commit -qm drop-main-allow
expect_rc "T2 mutation (main-commit ALLOW assertion removed — old comparison restored)" 1 "assertion=MAIN-COMMIT-ALLOWED"

# T3 mutation — the mis-placement half dropped, so §11.4.191 rots silently
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" no_block
git -C "$R" add -A; git -C "$R" commit -qm drop-block
expect_rc "T3 mutation (non-canonical-vehicle BLOCK assertion removed)" 1 "assertion=NON-CANONICAL-VEHICLE-BLOCKED"

# T4 mutation — inverted polarity: main asserted to be BLOCKED
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" inverted_main
git -C "$R" add -A; git -C "$R" commit -qm invert
expect_rc "T4 mutation (main asserted BLOCKED instead of allowed)" 1 "assertion=MAIN-COMMIT-ALLOWED"

# T5 mutation — the test carries no assert calls at all
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" no_asserts
git -C "$R" add -A; git -C "$R" commit -qm no-asserts
expect_rc "T5 mutation (test declares no assertions)" 1 "reason=NO-ASSERTIONS"

# T6 mutation — the test is present but untracked (a fresh clone cannot run it)
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" both
git -C "$R" rm -q --cached scripts/hooks/test_guard_work_track_binding.sh
expect_rc "T6 mutation (test present but untracked)" 1 "reason=UNTRACKED"
git -C "$R" add -A

# T7 honest SKIP — no test file exists for the hook
mv "$R/scripts/hooks/test_guard_work_track_binding.sh" "$D/moved_test.sh"
git -C "$R" rm -q --cached scripts/hooks/test_guard_work_track_binding.sh >/dev/null 2>&1
git -C "$R" add -A
expect_rc "T7 no test file correctly SKIPs (never a PASS)" 3 "VERDICT: SKIP"
cp "$D/moved_test.sh" "$R/scripts/hooks/test_guard_work_track_binding.sh"

# T8 BLIND — not a git work-tree
mkdir -p "$D/nogit/scripts/hooks"
cp "$R/scripts/hooks/guard-work-track-binding.sh" "$D/nogit/scripts/hooks/"
cp "$D/moved_test.sh" "$D/nogit/scripts/hooks/test_guard_work_track_binding.sh"
bash "$gate" --root "$D/nogit" >"$OUT" 2>&1; rc=$?
if [ "$rc" -ne 2 ]; then
    note "T8 non-git root INCORRECT rc=${rc} (expected 2)"; sed 's/^/    /' "$OUT"; fail_count=$((fail_count + 1))
else
    note "T8 non-git root correctly BLINDs (rc=2)"
fi

# T9 restore — the golden-good fixture is GREEN again
write_test "$R/scripts/hooks/test_guard_work_track_binding.sh" both
git -C "$R" add -A; git -C "$R" commit -qm restored
expect_rc "T9 restore is GREEN again (no sticky failure state)" 0 "VERDICT: PASS"

if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) behaved incorrectly"
    exit 1
fi
echo "MUTATION-TEST: PASS — every sub-case moved the gate as required"
exit 0
