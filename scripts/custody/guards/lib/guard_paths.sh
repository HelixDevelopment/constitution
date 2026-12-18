#!/usr/bin/env bash
# scripts/custody/guards/lib/guard_paths.sh
#
# Purpose : the ONE resolver a §11.4.146(D3) custody guard uses to answer "which
#           repository am I guarding, and which git tag is it at?". Before this
#           library existed, 28 of the 32 guards under scripts/custody/guards/
#           each carried the SAME line
#               REPO="$(cd "$HERE/../../.." && pwd)"
#           — 28 near-identical copies of one resolver (the §11.4.251 pattern
#           this repository forbids), and a resolver that ONLY knows the guard's
#           own depth in THIS tree. A consumer project that vendors the mechanism
#           elsewhere, or invokes a guard from another checkout, had no way to say
#           which repository the guard should observe, and a guard that needs a
#           tag had no non-hardcoded way to ask for it.
#
#           The advertised contract (operator directive) is:
#             repository : $CUSTODY_GUARD_REPO, then `git rev-parse --show-toplevel`
#                          from the guard's own directory, then the guard's
#                          relative fallback (a live-target deployment root is not
#                          a git work tree, so the fallback must survive);
#             tag        : $CUSTODY_GUARD_TAG, then `git describe`.
#
#           Order matters and is deliberate: the env override wins (a consumer
#           pointing a guard at its own checkout), `rev-parse` resolves the
#           INNERMOST enclosing repository of the guard file (for a submodule
#           checkout that is the submodule root, which is exactly the directory
#           the relative fallback would name), and the fallback keeps every
#           existing deployment shape working unchanged.
#
# Usage   : . "${HERE}/lib/guard_paths.sh"
#           REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || exit 2
#           TAG="$(guard_git_tag "$REPO")" || TAG=""
#
# Inputs  : guard_repo_root <start-dir> <relative-fallback> [--allow-empty]
#             $CUSTODY_GUARD_REPO   optional explicit repository root
#           guard_git_tag <repo-dir>
#             $CUSTODY_GUARD_TAG    optional explicit tag
#
# Outputs : stdout carries ONLY the resolved value — one line, never a diagnostic
#           (callers capture it with $(...)); diagnostics go to stderr.
#
# Exit    : guard_repo_root  0 resolved | 2 the caller's override is not a
#               directory, or nothing resolved and no fallback applies — a
#               REFUSAL, never a guess (§11.4.6). With `--allow-empty` an
#               unresolvable repository prints nothing and still exits 0, for a
#               guard that has its own "no repository" path.
#           guard_git_tag   0 resolved | 1 nothing resolved (no override and
#               `git describe` failed) — the caller decides whether that is fatal.
#
# Side-effects: none. Read-only git (`rev-parse`, `describe`); never writes.
#
# Deps    : bash, git (absent git degrades to the fallback, never to an error).
#
# Cross-refs: scripts/custody/guards/con*_live.sh (the callers);
#           scripts/custody/guards/lib/test_guard_paths.sh (the behaviour test);
#           docs/scripts/guard_paths.md (§11.4.18 guide);
#           scripts/custody/probes/live_artifact_probe.sh (deploys guards into a
#           non-git target root, which is why the fallback exists);
#           §11.4.17 (universal: no project literal here), §11.4.28(B)
#           (decoupling: the consumer names its repository), §11.4.35 (its
#           location is consumer DATA), §11.4.251 (one mechanism, never N
#           near-identical copies), §11.4.6 (never guess a path).
# Classification: universal (§11.4.17) — every path, tag and fallback is a
#           parameter or an environment override; the mechanism carries no
#           project literal.

# guard_repo_root <start-dir> <relative-fallback> [--allow-empty]
guard_repo_root() {
    local start="${1:-}" fallback="${2:-}" allow_empty=0
    [ "${3:-}" = "--allow-empty" ] && allow_empty=1

    # 1. the caller's explicit override wins — but an override that does not name
    #    a directory is refused rather than silently ignored (a typo'd override
    #    that fell through to the fallback would guard the WRONG tree quietly).
    if [ -n "${CUSTODY_GUARD_REPO:-}" ]; then
        if [ -d "${CUSTODY_GUARD_REPO}" ]; then
            ( cd "${CUSTODY_GUARD_REPO}" && pwd )
            return 0
        fi
        echo "guard_paths: CUSTODY_GUARD_REPO is set but is not a directory: ${CUSTODY_GUARD_REPO}" >&2
        return 2
    fi

    # 2. the innermost enclosing git repository of the guard itself.
    if [ -n "$start" ] && [ -d "$start" ] && command -v git >/dev/null 2>&1; then
        local top
        top="$(gp__git --no-optional-locks -C "$start" rev-parse --show-toplevel 2>/dev/null)" || top=""
        if [ -n "$top" ] && [ -d "$top" ]; then
            printf '%s\n' "$top"
            return 0
        fi
    fi

    # 3. the caller's relative fallback (a live-target deployment root is not a
    #    git work tree; the guards must keep working there — §11.4.289(D)).
    if [ -n "$fallback" ] && [ -d "$fallback" ]; then
        ( cd "$fallback" && pwd )
        return 0
    fi

    if [ "$allow_empty" -eq 1 ]; then
        return 0
    fi
    echo "guard_paths: no repository resolved (no CUSTODY_GUARD_REPO, git found none above '${start}', and the fallback '${fallback}' is not a directory)" >&2
    return 2
}

# gp__git: git with the caller's repository-locating variables cleared in a subshell (CON-653), so a sourcing
# caller's ambient GIT_DIR cannot change which repository the guard resolves; the caller's shell is untouched.
gp__git() {
  (
    for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: subshell-scoped (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
    exec git "$@"
  )
}

# guard_git_tag <repo-dir>
guard_git_tag() {
    local repo="${1:-}"
    if [ -n "${CUSTODY_GUARD_TAG:-}" ]; then
        printf '%s\n' "${CUSTODY_GUARD_TAG}"
        return 0
    fi
    [ -n "$repo" ] && [ -d "$repo" ] || return 1
    command -v git >/dev/null 2>&1 || return 1
    local tag
    tag="$(gp__git --no-optional-locks -C "$repo" describe --tags --always 2>/dev/null)" || tag=""
    [ -n "$tag" ] || return 1
    printf '%s\n' "$tag"
    return 0
}
