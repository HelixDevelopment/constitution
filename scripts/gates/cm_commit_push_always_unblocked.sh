#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_commit_push_always_unblocked.sh — CM-COMMIT-PUSH-ALWAYS-UNBLOCKED gate (§11.4.234(B),(C),(D)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.234(B) forbids an automatic git hook that can leave the repository
# uncommittable or unpushable:
#
#   "Automatic git hooks wired via `core.hooksPath` MUST NOT gate routine
#    commit/push in a way that can leave the repository uncommittable or
#    unpushable. Disconnecting means: `core.hooksPath` unset, the hook file
#    itself preserved UNMODIFIED in the repo".
#
# §11.4.234(C) forbids losing a check when the hook is disconnected, and (D)
# requires the commit/push mechanism to always be able to complete, with a
# documented remediation path and a recorded deferral for anything skipped.
#
# Checks (each a decidable condition on the tree, C0 first — §11.4.201(7)(b)):
#   C0 CONTROL NEEDLE — the same detector, same code path, is run against a
#      SYNTHETIC repo whose `core.hooksPath` points at an executable pre-push
#      hook. The detector MUST report BLOCKED there; if it cannot see a planted
#      blocker it is blind and the gate claims nothing (exit 2, never PASS).
#   C1 the routine commit/push path carries no `--no-verify`: a tracked script
#      that runs `git commit` / `git push` MUST NOT pass `--no-verify`
#      (§11.4.234(B) "`--no-verify` NEVER used as the routine path"). Test and
#      gate sources are excluded by construction — they assert the rule.
#   C2 the repository's own git config does not wire an automatic BLOCKING hook:
#      `core.hooksPath` is unset, or every hook file in that directory is
#      non-executable (a non-executable hook cannot block a commit or a push).
#   C3 §11.4.234(C) no-gate-lost: the hook logic is still present in the tree —
#      the declared hook directory (scripts/hooks by default) exists and holds
#      at least one file, so disconnecting the wiring did not delete the checks.
#   C4 §11.4.234(D) the documented escape exists: the project's guide corpus
#      documents a recorded-deferral / skip mechanism for the long gate stage
#      (the docs/ guide that §11.4.18 mandates carries the term).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the MECHANISM stays reachable: no blocking hook is wired, no
# routine `--no-verify`, the hook logic is preserved, and the deferral is
# documented. It does NOT prove the gates themselves are strong (their own
# mutation tests do, §1.1) and it does not run the commit/push path.
#
# ── Control needle (§11.4.201(6)/(7)(b)) ────────────────────────────────────
# Without C0 an unset `core.hooksPath` and a detector that never looks at the
# config would produce the identical quiet PASS.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_commit_push_always_unblocked.sh [--root DIR] [--hooks-dir REL] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --hooks-dir REL  in-tree hook-logic directory (default scripts/hooks)
#     --quiet          suppress PASS lines (FAIL/BLIND/SKIP always print)
#     -h|--help        print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   The repository's git config (`core.hooksPath`), tracked shell scripts, the
#   in-tree hook directory and the docs/ guide corpus. No environment variable
#   is read; no network.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   Human-readable PASS/FAIL/BLIND lines on stdout. Nothing is written.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None in the project tree. The control needle works in a `mktemp -d` scratch
#   repository that is removed on exit.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, git, grep, find, mktemp. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.234 (this anchor), §11.4.108 (layer honesty), §11.4.201 (guard
#   honesty), §11.4.6 (no-guessing), §11.4.18 (script documentation),
#   docs/scripts/cm_commit_push_always_unblocked.md, §1.1 (paired mutation).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (control needle failed) · 3 SKIP (no git repo)
#
# ── Last verified ───────────────────────────────────────────────────────────
#   2026-12-06 — real tree PASS, paired mutation FAIL (see
#   cm_commit_push_always_unblocked_mutation_test.sh).
set -u

ROOT=""
HOOKS_REL="scripts/hooks"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT=${2:?--root needs a value}; shift 2 ;;
        --hooks-dir) HOOKS_REL=${2:?--hooks-dir needs a value}; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,70p' "$0"; exit 0 ;;
        *) echo "usage: $0 [--root DIR] [--hooks-dir REL] [--quiet]" >&2; exit 2 ;;
    esac
done

if [ -z "$ROOT" ]; then
    ROOT=$(cd "$(dirname "$0")/../.." && pwd)
fi
[ -d "$ROOT" ] || { echo "CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: SKIP — root '$ROOT' is not a directory"; exit 3; }

pass() { [ "$QUIET" -eq 1 ] || echo "  PASS $*"; }
FAILS=0
fail() { FAILS=$((FAILS+1)); echo "  FAIL $*"; }

# _blocking_hooks <repo-dir> — prints the blocking hook names, one per line.
# A hook is BLOCKING when it is executable and named like a hook that gates
# commit/push (§11.4.234(B)).
_blocking_hooks() {
    local repo=$1 hp dir f
    hp=$(git -C "$repo" config --get core.hooksPath 2>/dev/null) || hp=""
    [ -n "$hp" ] || return 0
    case "$hp" in
        /*) dir=$hp ;;
        *)  dir=$repo/$hp ;;
    esac
    [ -d "$dir" ] || return 0
    for f in "$dir"/pre-commit "$dir"/pre-push "$dir"/commit-msg "$dir"/pre-merge-commit; do
        [ -f "$f" ] && [ -x "$f" ] && printf '%s\n' "$(basename "$f")"
    done
}

# ── C0 control needle ───────────────────────────────────────────────────────
NEEDLE=$(mktemp -d)
trap 'rm -rf "${NEEDLE:?}"' EXIT
git -C "${NEEDLE:?}" init -q -b main 2>/dev/null || { echo "CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: BLIND — cannot create the control-needle repo"; exit 2; }
mkdir -p "$NEEDLE/hooks"
printf '#!/bin/sh\nexit 0\n' > "$NEEDLE/hooks/pre-push"
chmod +x "$NEEDLE/hooks/pre-push"
git -C "${NEEDLE:?}" config core.hooksPath hooks
NEEDLE_HIT=$(_blocking_hooks "${NEEDLE:?}" | grep -c '^pre-push$' 2>/dev/null || true)
[ "${NEEDLE_HIT:-0}" -ge 1 ] || {
    echo "CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: BLIND — the detector did not see a planted executable pre-push hook"
    exit 2
}
pass "C0 control needle: a planted blocking pre-push hook is detected"

# ── C1 no routine --no-verify ───────────────────────────────────────────────
# _exec_lines <file> — prints the file's EXECUTABLE lines with `#`-comments
# removed and heredoc BODIES dropped. A heredoc body is fixture DATA (a
# planted shape written by a test), never the routine commit/push path, so
# judging it would be the §11.4.201(1) false-positive refusal.
_exec_lines() {
    awk '
    { line = $0 }
    inh > 0 {
        seg = line
        sub(/^[ \t]+/, "", seg); sub(/[ \t]+$/, "", seg)
        if (seg == hd) { inh = 0 }
        next
    }
    {
        if (match(line, /<<-?[\047\042]?[A-Za-z_][A-Za-z0-9_]*/)) {
            op = substr(line, RSTART, RLENGTH)
            sub(/^<<-?/, "", op); gsub(/[\047\042]/, "", op)
            hd = op; inh = 1
        }
        sub(/#.*/, "")
        print
    }
    ' "$1"
}
C1_BAD=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in */tests/*|*_mutation_test.sh|*_test.sh|*/gates/*) continue ;; esac
    # Judge EXECUTABLE text only: a `#`-comment that names the flag (the guard
    # that forbids it, or a guide) is a CARRIER, never a use (§11.4.201(7)(a)),
    # and `--no-verify-signatures` is a different flag (§11.4.201(1)).
    if _exec_lines "$f" 2>/dev/null \
        | grep -qE 'git[[:space:]]+([^|;&]*[[:space:]])?(commit|push)([[:space:]][^|;&]*)?[[:space:]]--no-verify([[:space:]]|$)'; then
        fail "C1 routine --no-verify in $f (§11.4.234(B))"
        C1_BAD=$((C1_BAD+1))
    fi
done < <(grep -rl --include='*.sh' -E 'git[[:space:]]+(commit|push)' "$ROOT/scripts" "$ROOT/bin" 2>/dev/null)
[ "$C1_BAD" -eq 0 ] && pass "C1 no routine git commit/push carries --no-verify"

# ── C2 no wired blocking hook ───────────────────────────────────────────────
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    BLOCKING=$(_blocking_hooks "$ROOT")
    if [ -n "$BLOCKING" ]; then
        fail "C2 an automatic blocking hook is wired via core.hooksPath: $(printf '%s' "$BLOCKING" | tr '\n' ' ') (§11.4.234(B))"
    else
        pass "C2 no automatic blocking commit/push hook is wired"
    fi
else
    echo "CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: SKIP — '$ROOT' is not a git working tree"
    exit 3
fi

# ── C3 hook logic preserved (§11.4.234(C)) ─────────────────────────────────
if [ -d "$ROOT/$HOOKS_REL" ] && [ -n "$(find "$ROOT/$HOOKS_REL" -maxdepth 1 -type f -print -quit 2>/dev/null)" ]; then
    pass "C3 hook logic preserved in $HOOKS_REL (no gate lost on disconnect)"
else
    fail "C3 no hook-logic directory at $HOOKS_REL — a disconnected hook must not delete its checks (§11.4.234(C))"
fi

# ── C4 documented deferral (§11.4.234(D)) ──────────────────────────────────
if [ -d "$ROOT/docs" ] && grep -rqE 'recorded deferral|LAVA_SYNC_SKIP_CI|deferred gate' "$ROOT/docs" 2>/dev/null; then
    pass "C4 the recorded-deferral escape is documented (§11.4.234(D))"
else
    fail "C4 no documented recorded-deferral escape for a skipped long gate (§11.4.234(D))"
fi

if [ "$FAILS" -ne 0 ]; then
    echo "❌ CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: FAIL — $FAILS condition(s) violated (§11.4.234)"
    exit 1
fi
[ "$QUIET" -eq 1 ] || echo "✅ CM-COMMIT-PUSH-ALWAYS-UNBLOCKED: PASS — the commit/push mechanism is never blocked (§11.4.234)"
exit 0
