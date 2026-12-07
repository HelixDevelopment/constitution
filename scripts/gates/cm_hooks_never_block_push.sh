#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_hooks_never_block_push.sh — CM-HOOKS-NEVER-BLOCK-PUSH gate (§11.4.234(B)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.234's forensic anchor: a consumer wired its whole local CI gate as an
# automatic pre-push hook, so a failing or stalling stage REJECTED the push and
# stranded commits locally with no operator-usable path forward short of a
# forbidden `--no-verify` bypass. Clause (B) fixes the shape: an automatic git
# hook may not gate routine commit/push, and `--no-verify` may not be the
# routine path.
#
# This gate asserts the CONDITION (risk-free at any moment, no push performed):
#   (i)  no AUTOMATIC hook wired through `core.hooksPath` invokes a validation
#        (a gate / sweep / build / verification invocation) — such a hook is the
#        blocking hook of the forensic anchor;
#   (ii) the routine commit/push scripts never pass `--no-verify`.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_hooks_never_block_push.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_HOOKS_PATH          hooks directory to judge. Default: the repository's
#                          own `core.hooksPath`, else `$(git rev-parse --git-path
#                          hooks)` (git's default hooks dir — its samples are not
#                          executable, so a stock repo PASSes legitimately).
#                          Empty string = "no hooks path" (declared disconnected).
#   CM_ROUTINE_PUSH_SCRIPTS  colon-separated repo-relative paths of the routine
#                          commit/push entrypoint(s) scanned for `--no-verify`
#                          (default: scripts/commit-push-all.sh:scripts/push-all.sh:
#                          scripts/commit_all.sh; absent files are simply skipped)
#   CM_VALIDATION_INVOKE_RE  extended regex marking a line as a VALIDATION
#                          invocation inside a hook (default: a gate path, the
#                          word gate/sweep/mutation/build/verif, or a CM- id)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` + one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (config unreadable) · 3 SKIP (not a git
#            work tree — latent binding, never a fabricated PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only (git config / git rev-parse / stat / grep).
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   Judges the hooks git WILL run and the flags the declared scripts carry. It
#   does not prove a hook is fast when it is non-validating, does not inspect a
#   server-side hook (unreachable from here), and does not claim any push was
#   attempted. §11.4.234(C) (no check LOST by the disconnect) is the sibling
#   gate CM-NO-GATE-LOST-ON-HOOK-DISCONNECT, deliberately not duplicated here.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, git
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.234(B) (mandate) · §11.4.234(A) (sibling: the dedicated script) ·
#   §11.4.234(C) (sibling: no gate lost) · §11.4.201 (honest verdicts, control
#   needles) · §1.1 (paired test: cm_hooks_never_block_push_mutation_test.sh)
#   guide: docs/scripts/cm_hooks_never_block_push.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE="CM-HOOKS-NEVER-BLOCK-PUSH"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,62p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }

[ -d "$ROOT" ] || blind "root not found: $ROOT"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# Both lists decide what this gate looks at: a narrowed invoker regex or an emptied routine-script list would make
# "no hook invokes a validation" true by construction. The hooks path is the scan root for check (i).
cm_gate_env_set INVOKE_RE CM_VALIDATION_INVOKE_RE '(^|[^A-Za-z0-9_])(gate|gates/|sweep|mutation_test|pre_build|pre-build|verif|build-all|CM-[A-Z0-9])' value
DEFAULT_SCRIPTS="scripts/commit-push-all.sh:scripts/push-all.sh:scripts/commit_all.sh"
cm_gate_env_set SCRIPTS CM_ROUTINE_PUSH_SCRIPTS "$DEFAULT_SCRIPTS" value
cm_gate_env_set HOOKS_PATH CM_HOOKS_PATH "" path

is_git=0
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 && is_git=1

findings=0
note() { echo "${GATE}: $*"; }
bad()  { echo "${GATE}: FAIL -- $*"; findings=$((findings+1)); }

# ── (ii) the routine path never disables verification ────────────────────────
IFS=':' read -r -a script_list <<< "$SCRIPTS"
for rel in "${script_list[@]}"; do
    [ -n "$rel" ] || continue
    f="$ROOT/$rel"
    [ -f "$f" ] || continue
    # A comment naming the flag (documentation, a remediation hint) is not usage.
    hits=$(grep -nE '(^|[^A-Za-z0-9_])--no-verify([^A-Za-z0-9_]|$)' "$f" | grep -vE '^[0-9]+:[[:space:]]*#' || true)
    if [ -n "$hits" ]; then
        while IFS= read -r line; do bad "$rel uses --no-verify on the routine path: $line"; done <<< "$hits"
    fi
done

# ── (i) no AUTOMATIC hook invokes a validation ───────────────────────────────
hooks_dir=""
# An EMPTY hooks path is NOT an exemption: treating it as "no hooks path"
# would let a caller with a wired blocking hook hide it (§11.4.201(1)/(6)).
if [ -n "$HOOKS_PATH" ]; then
    hooks_dir="$HOOKS_PATH"
elif [ "$is_git" -eq 1 ]; then
    configured=$(git -C "$ROOT" config --get core.hooksPath 2>/dev/null || true)
    if [ -n "$configured" ]; then hooks_dir="$configured"
    else hooks_dir=$(git -C "$ROOT" rev-parse --git-path hooks 2>/dev/null || true); fi
fi

if [ -z "$hooks_dir" ]; then
    note "no hooks path resolvable (root is not a git work tree)"
else
    case "$hooks_dir" in
        /*) hd="$hooks_dir" ;;
        *)  hd="$ROOT/$hooks_dir" ;;
    esac
    if [ ! -d "$hd" ]; then
        bad "declared hooks path is not a directory: $hooks_dir"
    else
        for h in pre-push pre-commit pre-commit-submodule-pin-not-downgraded; do
            hf="$hd/$h"
            [ -f "$hf" ] || continue
            [ -x "$hf" ] || continue          # git ignores a non-executable hook
            # git's stock .sample files are never named pre-push; a bare sample set is fine.
            if grep -qE "$INVOKE_RE" "$hf"; then
                bad "automatic hook '$h' at $hooks_dir invokes a validation — it can block every push (§11.4.234(B))"
            fi
        done
        # CONTROL NEEDLE: prove the instrument can SEE a validation invocation,
        # so "no blocking hook found" is evidence rather than blindness.
        probe="$hd/.cm_needle_probe.$$"
        printf '#!/bin/sh\nscripts/gates/cm_needle_probe.sh\n' > "$probe"
        if ! grep -qE "$INVOKE_RE" "$probe"; then
            rm -f "$probe"; blind "control needle not seen: the validation-invocation extractor is blind"
        fi
        rm -f "$probe"
    fi
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi

if [ "$is_git" -eq 0 ]; then
    echo "VERDICT: SKIP"
    echo "${GATE}: SKIP -- root is not a git work tree: no automatic hook can be wired (§11.4.96 latent binding, never a PASS)"
    exit 3
fi

echo "VERDICT: PASS"
echo "${GATE}: PASS -- no automatic hook invokes a validation (needle-certified extractor) and no routine push path uses --no-verify"
exit 0
