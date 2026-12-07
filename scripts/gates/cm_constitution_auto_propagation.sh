#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_constitution_auto_propagation.sh — CM-CONSTITUTION-AUTO-PROPAGATION gate (§11.4.164).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.164 requires that a constitution pull AUTOMATICALLY propagates to the
# consuming project. The anchor's recommended gate is stated as:
#
#   "`CM-CONSTITUTION-AUTO-PROPAGATION` (post_update_hook.sh exists +
#    executable, invoked after every pull, logs changes or failures, ...)".
#
# This script asserts the promise MECHANICALLY, in the shape §11.4.205 requires
# — a seam, not prose:
#   C1 the hook exists as a regular file;
#   C2 it is executable;
#   C3 it parses under `bash -n` (§11.4.67 — a hook that only *looks* like a
#      script propagates nothing);
#   C4 it carries the §11.4.18 `# Purpose:` documentation line AND the
#      machine-read `HELIX_HOOK_CAPABILITIES:` marker the invoking seam probes
#      before it passes `--project-root`;
#   C5 the constitution-pull seam script exists (the git post-checkout hook that
#      runs after a submodule update);
#   C6 that seam BINDS the hook path (`HOOK=…/scripts/post_update_hook.sh`);
#   C7 that seam actually INVOKES it (`bash "$HOOK"`), not merely names it —
#      a bound-but-never-invoked hook is the §11.4.205 "configured is not
#      in-use" bluff shape;
#   C8 the seam CAPTURES the invocation's exit status on the next executable
#      line, so a failing propagation is recorded and retried instead of being
#      silently discarded.
#
# ── Control needle (§11.4.201(7)(b)) ────────────────────────────────────────
# Before any "the seam does not invoke the hook" verdict is believed, the SAME
# grep that looks for the invocation is run against a synthetic line carrying
# one; if it cannot see that needle, the gate is BLIND (exit 2) and claims
# nothing.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the propagation SEAM is present, parseable, bound, invoked
# and status-captured. It does NOT execute the hook (executing it mutates the
# project), so it does not prove that any particular step inside it works, and
# it does not prove the git hook is INSTALLED in a given clone — install
# state is CM-GIT-HOOKS-INSTALL-SCRIPT / the operator's `core.hooksPath`
# territory, not this gate's.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_constitution_auto_propagation.sh [--root <project-root>] [--quiet]
#     --root DIR   project root (default: this script's repository)
#     --quiet      suppress PASS lines (FAIL/BLIND lines always print)
#     -h|--help    print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <root>/scripts/post_update_hook.sh and
#   <root>/scripts/hooks/constitution-submodule-post-checkout. No environment
#   variable affects the verdict.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. The hook is parsed (`bash -n`), never executed. The needle sample
#   lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.164 (the anchor), §11.4.205 (prose is not a seam), §11.4.108
#   (source-present/runtime-absent), §11.4.18 (script documentation),
#   §11.4.67 (target-shell parseability), §11.4.201(1)/(7)(b), §1.1 (paired
#   mutation: cm_constitution_auto_propagation_mutation_test.sh), §11.4.18
#   (guide: docs/scripts/cm_constitution_auto_propagation.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CONSTITUTION-AUTO-PROPAGATION"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,75p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

HOOK="$ROOT/scripts/post_update_hook.sh"
SEAM="$ROOT/scripts/hooks/constitution-submodule-post-checkout"
INVOKE_RE='bash[[:space:]]+"\$HOOK"'
BIND_RE='^[[:space:]]*HOOK=.*scripts/post_update_hook\.sh'

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# ── Control needle: certify the invocation instrument before believing a null ─
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_auto_prop.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
printf '%s\n' 'CONSTITUTION_PENDING_UPDATE_RUNNING=1 bash "$HOOK" --project-root "$PROJECT_ROOT" ) >&2' \
    > "${needle_dir:?}/needle.sh"
if [ "$(grep -cE "$INVOKE_RE" "${needle_dir:?}/needle.sh" 2>/dev/null || true)" -lt 1 ]; then
    blind "the invocation-search instrument did not see a known-present 'bash \"\$HOOK\"' line — a null on the seam would be blindness, not absence"
fi
say "✅ PASS  control needle: the invocation-search instrument sees a known-present invocation"

# ── C1/C2: the hook exists and is executable ────────────────────────────────
if [ -f "$HOOK" ]; then
    pass "C1 post-update hook present at scripts/post_update_hook.sh"
else
    fail "C1 no scripts/post_update_hook.sh — §11.4.164 auto-propagation has no implementation to run"
fi
if [ -x "$HOOK" ]; then
    pass "C2 post-update hook is executable"
elif [ -f "$HOOK" ]; then
    fail "C2 scripts/post_update_hook.sh is not executable — the seam cannot run it as a program"
fi

# ── C3/C4: parseable and documented ─────────────────────────────────────────
if [ -f "$HOOK" ]; then
    if bash -n "$HOOK" 2>/dev/null; then
        pass "C3 post-update hook parses under bash -n"
    else
        fail "C3 scripts/post_update_hook.sh does not parse under bash -n — a broken hook propagates nothing"
    fi
    if grep -qE '^#[[:space:]]*Purpose:' "$HOOK" 2>/dev/null; then
        pass "C4a post-update hook carries the §11.4.18 'Purpose:' documentation line"
    else
        fail "C4a scripts/post_update_hook.sh carries no '# Purpose:' line (§11.4.18)"
    fi
    if grep -qE '^#[[:space:]]*HELIX_HOOK_CAPABILITIES:' "$HOOK" 2>/dev/null; then
        pass "C4b post-update hook declares the machine-read HELIX_HOOK_CAPABILITIES marker the seam probes"
    else
        fail "C4b scripts/post_update_hook.sh carries no 'HELIX_HOOK_CAPABILITIES:' marker — the seam cannot know it may pass --project-root"
    fi
fi

# ── C5: the pull seam exists ────────────────────────────────────────────────
if [ -f "$SEAM" ]; then
    pass "C5 constitution-pull seam present at scripts/hooks/constitution-submodule-post-checkout"
else
    fail "C5 no scripts/hooks/constitution-submodule-post-checkout — nothing runs the hook after a constitution pull"
fi

if [ -f "$SEAM" ]; then
    # ── C6: the seam binds the hook path ────────────────────────────────────
    if grep -qE "$BIND_RE" "$SEAM" 2>/dev/null; then
        pass "C6 the seam binds HOOK to scripts/post_update_hook.sh"
    else
        fail "C6 the seam does not bind HOOK to scripts/post_update_hook.sh — the invocation has no resolved target"
    fi

    # ── C7: the seam invokes it ─────────────────────────────────────────────
    invoke_ln="$(grep -nE "$INVOKE_RE" "$SEAM" 2>/dev/null | tail -1 | cut -d: -f1 || true)"
    if [ -n "$invoke_ln" ]; then
        pass "C7 the seam invokes the hook (line ${invoke_ln})"
        # ── C8: the status is captured ──────────────────────────────────────
        next_nonblank=""
        next_ln=0
        off=1
        while [ "$off" -le 5 ]; do
            cand_ln=$((invoke_ln + off))
            cand="$(sed -n "${cand_ln}p" "$SEAM" 2>/dev/null || true)"
            if [ -n "$(printf '%s' "$cand" | tr -d '[:space:]')" ]; then
                next_nonblank="$cand"; next_ln="$cand_ln"; break
            fi
            off=$((off + 1))
        done
        case "$next_nonblank" in
            *'$?'*) pass "C8 the invocation's exit status is captured (line ${next_ln}) — a failed propagation is recorded, not swallowed" ;;
            *) fail "C8 the line after the invocation (line ${next_ln}) does not capture \$?: a failing propagation is silently discarded" ;;
        esac
    else
        fail "C7 the seam names the hook but never runs it ('bash \"\$HOOK\"' absent) — §11.4.205 configured-is-not-in-use"
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the post-update hook is present, executable, parseable, and wired into the constitution-pull seam with its status captured"
exit 0
