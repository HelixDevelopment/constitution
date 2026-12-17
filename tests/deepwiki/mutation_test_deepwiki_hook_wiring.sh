#!/usr/bin/env bash
# mutation_test_deepwiki_hook_wiring.sh — the paired §1.1 mutation for the DeepWiki hook wiring: proves the wiring
# tests in tests/deepwiki/test_deepwiki_hook_wiring.sh are LOAD-BEARING, by mutating scripts/post_update_hook.sh
# three ways and requiring the unmodified test suite to go RED each time.
#
# ── Mutants (§1.1: a gate no mutation can break is a bluff gate) ─────────
#   W-M1 remove the `run_step sync_deepwiki_badge` invocation  -> the step never runs: W1/W4/W7/W8 must FAIL
#   W-M2 drop the `--offline` argument the offline mode passes  -> "offline" reaches the network: W4 must FAIL
#   W-M3 make the step `return 1` on CANNOT-DETERMINE           -> a third-party outage fails the pull: W3 must FAIL
#   Control (golden-FALSE, §11.4.201(1)): the UNMODIFIED hook must leave the suite GREEN, with no case missing — a
#   "mutation test" that is red on the pristine tree would prove nothing about the mutants.
#
# ── Usage ────────────────────────────────────────────────────────────────
#   bash tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh
#     Exit 0 — the control is GREEN and every mutant is caught · 1 — a mutant SURVIVED (or the control was red)
#     Exit 2 — environment error (a mutation that could not be applied is an error, never a pass)
#
# ── Inputs ───────────────────────────────────────────────────────────────
#   scripts/post_update_hook.sh, tests/deepwiki/test_deepwiki_hook_wiring.sh, python3, bash, git.
#
# ── Outputs ──────────────────────────────────────────────────────────────
#   One `KILLED <mutant>` / `SURVIVED <mutant>` line per mutant, one `CONTROL …` line, a final `RESULT:` line, and the
#   captured suite runs under the temp dir.
#
# ── Side-effects ─────────────────────────────────────────────────────────
#   Writes only inside `mktemp -d` (deleted on exit; DEEPWIKI_WIRING_KEEP=1 keeps it). The repository is never
#   modified: every mutant is a copy under the temp dir, handed to the suite via DEEPWIKI_WIRING_HOOK_SRC.
#
# ── Dependencies ─────────────────────────────────────────────────────────
#   bash 4.4+, python3, git. No network.
#
# ── Cross-references ─────────────────────────────────────────────────────
#   tests/deepwiki/test_deepwiki_hook_wiring.sh, scripts/post_update_hook.sh (STEP 5d),
#   docs/scripts/mutation_test_deepwiki_hook_wiring.md, §1.1, §11.4.115(F), §11.4.201(1)
# Classification: universal (§11.4.17) — no project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
unset _ge_v

here="$(cd -P "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
hook="$here/scripts/post_update_hook.sh"
suite="$here/tests/deepwiki/test_deepwiki_hook_wiring.sh"
[ -r "$hook" ] || { echo "env: hook not readable: $hook" >&2; exit 2; }
[ -r "$suite" ] || { echo "env: wiring suite not readable: $suite" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "env: python3 not found" >&2; exit 2; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/deepwiki_wiring_mut.XXXXXX")" || { echo "env: mktemp failed" >&2; exit 2; }
trap '[ "${DEEPWIKI_WIRING_KEEP:-0}" = 1 ] && echo "keeping $tmp" >&2 || rm -rf -- "${tmp:?must be non-empty}"' EXIT

fail=0
# run_suite <label> <hook-path>: runs the wiring suite against that hook; sets $SUITE_RC and $SUITE_OUT.
run_suite() {
    local label="$1" path="$2"
    SUITE_OUT="$(DEEPWIKI_WIRING_HOOK_SRC="$path" bash "$suite" 2>&1)"
    SUITE_RC=$?
    printf '%s\n' "$SUITE_OUT" >"$tmp/$label.suite.log"
}

# control: the pristine hook must keep the suite GREEN, with every case present (no case silently disappeared).
run_suite control "$hook"
want="W1 W2 W3 W4 W6 W7 W8 W9"
ctl_ok=1
[ "$SUITE_RC" -eq 0 ] || ctl_ok=0
for w in $want; do
    grep -q "^PASS $w " "$tmp/control.suite.log" || { ctl_ok=0; echo "  control: case '$w' did not PASS"; }
done
if [ "$ctl_ok" -eq 1 ]; then
    echo "CONTROL green: the unmodified hook passes all 8 wiring cases (so the mutants below are meaningful)"
else
    echo "CONTROL RED: the unmodified hook does not pass the wiring suite — the mutations prove nothing"
    sed -n '1,40p' "$tmp/control.suite.log"
    exit 1
fi

# mutate <label> <python-expr-body>: copies the hook, applies the mutation, and REFUSES to continue when the text it
# expects is not there (a mutation that silently does not apply would be a bluff — §11.4.6).
mutate() {
    local label="$1" body="$2" dst="$tmp/$1.post_update_hook.sh"
    cp -- "$hook" "$dst"
    if ! MUTATE_BODY="$body" MUTATE_PATH="$dst" python3 - <<'PY'
import os, sys
path = os.environ["MUTATE_PATH"]
src = open(path, encoding="utf-8").read()

def must_replace(old, new):
    if old not in src:
        sys.exit("the text to mutate was not found: %r" % old[:70])
    return src.replace(old, new, 1)

invocation = "    run_step sync_deepwiki_badge      # 5d:"
offline_arg = "        offline) args+=(--offline) ;;"
cannot = "        0:CANNOT-DETERMINE)"

which = os.environ["MUTATE_BODY"]
if which.endswith("M1"):
    # remove the invocation line entirely: the step is defined but nothing calls it (§11.4.196(F) configured-not-in-use)
    src2 = must_replace(invocation + " every pull; README badge sync (DEEPWIKI_BADGE_SYNC, offline by default)\n", "")
elif which.endswith("M2"):
    # offline mode no longer passes --offline: the "no network" promise is gone
    src2 = must_replace(offline_arg, "        offline) : ;;")
elif which.endswith("M3"):
    # a CANNOT-DETERMINE now ends the step non-zero -> run_step records an ERROR -> the pull fails
    src2 = must_replace(cannot, cannot + "\n            return 1")
else:
    sys.exit("unknown mutation %r" % which)
open(path, "w", encoding="utf-8").write(src2)
PY
    then
        echo "env: mutation $label could not be applied to $hook" >&2
        exit 2
    fi
    printf '%s\n' "$dst"
}

# check_mutant <label> <expected-failing-case>: KILLED when the suite is RED and that case FAILED.
check_mutant() {
    local label="$1" case="$2"
    local path; path="$(mutate "$label" "$label")" || exit 2
    run_suite "$label" "$path"
    if [ "$SUITE_RC" -eq 0 ]; then
        fail=$((fail + 1)); echo "SURVIVED $label: the suite stayed GREEN — the wiring test does not assert this"
        return 0
    fi
    if grep -q "^FAIL $case" "$tmp/$label.suite.log"; then
        echo "KILLED   $label: suite RED, and '$case' failed — $(grep -c '^FAIL ' "$tmp/$label.suite.log") case(s) red"
    else
        fail=$((fail + 1)); echo "SURVIVED $label: the suite went RED but not on '$case' (see $tmp/$label.suite.log)"
    fi
}

check_mutant W-M1 "W1 indexed"
check_mutant W-M2 "W4 offline"
check_mutant W-M3 "W3 cannot-determine"

echo ""
if [ "$fail" -eq 0 ]; then
    echo "RESULT: PASS — 3/3 mutants killed, control green (the STEP 5d wiring is load-bearing)"
    exit 0
fi
echo "RESULT: FAIL — $fail mutant(s) survived"
exit 1
