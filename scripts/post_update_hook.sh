#!/usr/bin/env bash
# HELIX_HOOK_CAPABILITIES: project-root
# (the line above is a machine-read capability marker: this hook parses
#  --project-root DIR; an updater probes for it before passing the flag)
# ============================================================================
# post_update_hook.sh — Constitution submodule post-update auto-propagation
# ============================================================================
# Purpose:
#   After `git pull` or `git submodule update` fetches new constitution
#   content, detect changed files and install/register/merge them into the
#   consuming project.
#
#   §11.4.164 — Post-update auto-propagation mandate
#
# What it does:
#   1. Detects which files changed in the constitution submodule since HEAD
#   2. Installs newly added/modified skills from constitution/skills/
#   3. Merges newly added/modified MCP configs from constitution/mcp/
#   4. Installs newly added/modified git hooks from constitution/scripts/hooks/
#      (scripts/lib/hook_install.sh: never into a shared hooks dir unless
#      CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH=1; a differing hook is backed up first)
#   4b/4c/4d. Re-wires action directives, the label-sync Claude Code hooks
#      (LABEL_SYNC_AUTOWIRE, dry-run default) and the label-sync CLI-agent
#      adapters (LABEL_SYNC_ADAPTERS, dry-run default)
#   4e. Fires the Jev decision-layer bootstrap (§11.4.281(C)) when a Jev file
#      changed — NON-INTERACTIVE only, fail-open (see install_jev_bootstrap)
#   5. chmod +x and syntax-validate all new/modified scripts (label-sync's too)
#   5b. Hub-structure + §11.4.31 manifest gates + the full-suite manifest gate (every pull, changed files or not)
#   5c. (Every pull) read-only upstream sync check of the whole project tree:
#      scripts/sync/sync_all_upstreams.sh --check [--no-fetch]; CONSTITUTION_SYNC_CHECK=offline (default,
#      no network) | fetch | off; never changes the tree, never fails the hook (BLIND / INCONCLUSIVE warn)
#   5d. (Every pull) "Ask DeepWiki" badge sync of the consuming project:
#      scripts/deepwiki/deepwiki.sh sync --root <project> writes ONE README badge line, and only after a
#      VERIFIED positive. DEEPWIKI_BADGE_SYNC=offline (default: --offline, NO network, no write) | dry-run
#      (probe, write nothing) | apply (write after a verified positive) | off (engine not run). Never fails
#      the hook: the engine exits 0 on every verdict and ANOTHER non-zero exit is only a WARNING.
#   4f. (Every pull; runs right after 5b, before the no-changes early exit) checks
#      the §11.4.182/§11.4.231(F) agent-type label definitions
#      T<N>-<branch>-<model>-<effort> in <project>/.claude/agents via
#      scripts/multitrack/install_agent_label_defs.sh: DRY-RUN by default
#      (reports only); writes only with AGENT_LABEL_DEFS_AUTOWIRE=apply; `off`
#      skips it (idempotent, never touches hand-made agents, non-fatal)
#   6. Reports a summary of what was installed
#   Every step 2-5b is ISOLATED (run_step): it runs under `set -e` in a
#   subshell, a failing step is recorded as an ERROR (exit 1) and the next step
#   still runs; `exit`/unset variables end only that step (a signal can still
#   end the hook).
#
# Usage:
#   bash constitution/scripts/post_update_hook.sh
#   # or from any consuming project root:
#   bash <path-to-constitution>/scripts/post_update_hook.sh
#
# Arguments:
#   --project-root DIR — the consuming project (explicit; wins over every rule below)
#
# Inputs:
#   CONST_DIR  — ALWAYS the checkout this script lives in ($SCRIPT_DIR/..); an
#                environment CONST_DIR naming another directory is refused (exit 1)
#   PROJECT_ROOT — consuming project root: --project-root, else the OWNER of
#                this checkout (its superproject / the work tree of a vendored
#                copy; an ambient PROJECT_ROOT or cwd naming another dir is
#                ignored with a WARNING), else (standalone checkout) $PROJECT_ROOT
#                or pwd
#   CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH=1 — let STEP 4 write into a shared hooks
#                dir (global/system core.hooksPath, symlinked .git/hooks);
#                default: refused with a WARNING.
#   DEEPWIKI_BADGE_SYNC — STEP 5d mode: offline (default: no network, no
#                write) | dry-run (probe the index, write nothing) | apply
#                (write the badge after a VERIFIED positive) | off (skip).
#                An unknown value is treated as offline (never as apply)
#                with a WARNING. The engine's own env (DEEPWIKI_MCP_URL,
#                DEEPWIKI_CONTROL_REPO, DEEPWIKI_TIMEOUT) is passed through.
#   POST_UPDATE_HOOK_TEST_MODE=1 + POST_UPDATE_HOOK_FAULT_STEP / _FAULT_EXIT —
#                TEST ONLY fault seams (see run_step); without TEST_MODE=1 they
#                are ignored.
#
# Outputs:
#   stdout — summary of installed/registered items
#   Exit 0 — all good
#   Exit 1 — errors encountered
#
# Dependencies:
#   git, diff (or git diff), shellcheck (optional, for validate)
#
# Side-effects:
#   - Copies/links skill directories into the consuming project
#   - Merges MCP config JSON snippets
#   - Installs git hooks into the project's hooks dir (`git rev-parse --git-path
#     hooks`), backing up a differing hook to <git common dir>/constitution-hook-backup/
#   - Sets executable bits on scripts
#
# Cross-references:
#   constitution/Constitution.md §11.4.164
#   constitution/scripts/hooks/post-merge
#   constitution/mcp/*.json
#   constitution/skills/*/
#
# Last verified: 2026-06-21
# ============================================================================

set -euo pipefail

# --- Resolve paths ----------------------------------------------------------
# NOTE (§11.4.201 — a guard must assert the REAL condition): CONST_DIR must be
# the CONSTITUTION root. This script lives at <constitution>/scripts/, so the
# root is ONE level up ("..") — NOT two. The previous default ("../..") resolved
# to the PARENT PROJECT root, so `git diff` ran against the parent repo, whose
# changed paths look like "constitution/skills/..." and therefore matched NONE of
# the "skills/*" / "actions/*" / "scripts/hooks/*" classifiers below: the hook
# reported "No relevant changes" and propagated NOTHING, silently. That was a
# reproduced defect (probe: default='<parent>', constitution='<parent>/constitution').
#
# Ambient-environment rule (round 7, §11.4.6): the TARGET of every write is
# never chosen by an ambient variable left in the shell for another project.
#   * CONST_DIR is ALWAYS this script's own checkout ($SCRIPT_DIR/..). A
#     CONST_DIR in the environment is accepted only when it names that same
#     directory (callers pass it for clarity); any other value is REFUSED
#     (exit 1, nothing written) — run that checkout's own post_update_hook.sh.
#   * PROJECT_ROOT, once for EVERY step: an explicit `--project-root DIR`
#     argument wins; otherwise, when this checkout has an OWNER project
#     (its git superproject, or the work tree of a vendored plain copy), the
#     owner is used and an environment PROJECT_ROOT / cwd naming anything else
#     is ignored with a WARNING; only a standalone checkout (no owner) takes
#     $PROJECT_ROOT, else the cwd.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_pu_self="$(cd "$SCRIPT_DIR/.." && pwd)"
# Ambient git environment (round 8): GIT_DIR / GIT_WORK_TREE / GIT_INDEX_FILE &
# co. choose WHICH repository every `git -C <path>` below really reads (GIT_DIR
# beats -C), so a leftover for another repository made the range diff read the
# wrong history and report "nothing to propagate" (a false null). They are
# dropped here, before the first git call (unset-and-proceed; the repository is
# discovered from the project path). Inline list: this script must also run as
# a lone copy; it equals scripts/lib/constitution_layout.sh CL_GIT_SCRUB_VARS
# (tests/layout/test_round8_git_env.sh checks it). The post-merge hook and
# git's own post-checkout export some of these variables to the children they
# start; they scrub first, so no notice is expected from that path.
_pu_dropped=""
for _pu_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do
    if [ -n "${!_pu_v+x}" ]; then _pu_dropped="${_pu_dropped:+$_pu_dropped }$_pu_v"; unset "$_pu_v"; fi
done
if [ -n "$_pu_dropped" ]; then
    echo "[NOTICE] ignoring the ambient git environment ($_pu_dropped): the repository is discovered from the project path, never from these variables." >&2
fi
unset _pu_dropped _pu_v
pu_phys() { ( CDPATH='' cd -- "$1" 2>/dev/null && pwd -P ); }
# pu_owner_of DIR — same rules as cl_owner_project_of (scripts/lib/
# constitution_layout.sh), inlined because this script must also run as a lone
# copy; tests/layout/test_round7_ambient.sh checks the two agree.
pu_owner_of() {
    local c="$1" s t cp l
    command -v git >/dev/null 2>&1 || return 1
    s="$(git -C "$c" rev-parse --show-superproject-working-tree 2>/dev/null)" || s=""
    if [ -n "$s" ]; then
        case "$c" in
            */submodules/constitution) l="${c%/submodules/constitution}" ;;
            */constitution)            l="${c%/constitution}" ;;
            *)                         l="" ;;
        esac
        if [ -n "$l" ] && [ "$(pu_phys "$l")" = "$s" ]; then printf '%s\n' "$l"; else printf '%s\n' "$s"; fi
        return 0
    fi
    t="$(git -C "$c" rev-parse --show-toplevel 2>/dev/null)" || return 1
    [ -n "$t" ] || return 1
    cp="$(pu_phys "$c")" || return 1
    [ "$t" = "$cp" ] && return 1                 # a standalone checkout: no owner
    case "$c" in
        */submodules/constitution) l="${c%/submodules/constitution}" ;;
        */constitution)            l="${c%/constitution}" ;;
        *)                         l="" ;;
    esac
    if [ -n "$l" ] && [ "$(pu_phys "$l")" = "$t" ]; then printf '%s\n' "$l"; else printf '%s\n' "$t"; fi
}
ARG_PROJECT_ROOT=""
while [ $# -gt 0 ]; do
    case "$1" in
        --project-root)
            [ $# -ge 2 ] && [ -n "${2:-}" ] || { echo "[ERROR] --project-root needs a directory" >&2; exit 2; }
            ARG_PROJECT_ROOT="$2"; shift 2 ;;
        --project-root=*)
            ARG_PROJECT_ROOT="${1#--project-root=}"
            [ -n "$ARG_PROJECT_ROOT" ] || { echo "[ERROR] --project-root= needs a directory" >&2; exit 2; }
            shift ;;
        *) echo "[ERROR] unknown argument: $1 (only --project-root DIR is accepted)" >&2; exit 2 ;;
    esac
done
if [ -n "${CONST_DIR:-}" ] && [ "$(pu_phys "$CONST_DIR")" != "$(pu_phys "$_pu_self")" ]; then
    echo "[ERROR] CONST_DIR=$CONST_DIR (from the environment) is not this checkout ($_pu_self)" >&2
    echo "        and does not look like the constitution root of this run: nothing was written." >&2
    echo "        Unset CONST_DIR, or run that checkout's own scripts/post_update_hook.sh." >&2
    exit 1
fi
CONST_DIR="$_pu_self"
_pu_owner="$(pu_owner_of "$CONST_DIR")" || _pu_owner=""
if [ -n "$ARG_PROJECT_ROOT" ]; then
    PROJECT_ROOT="$ARG_PROJECT_ROOT"
elif [ -n "$_pu_owner" ]; then
    _pu_amb="${PROJECT_ROOT:-$(pwd)}"
    if [ "$(pu_phys "$_pu_amb")" != "$(pu_phys "$_pu_owner")" ]; then
        if [ -n "${PROJECT_ROOT:-}" ]; then
            echo "[WARN] ignoring the ambient PROJECT_ROOT=$PROJECT_ROOT: this constitution checkout belongs to $_pu_owner (pass --project-root to choose another project explicitly)." >&2
        fi
        PROJECT_ROOT="$_pu_owner"
    else
        PROJECT_ROOT="$_pu_amb"
    fi
else
    PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"
fi

# Fail loudly rather than silently propagating nothing (§11.4.6): the resolved
# CONST_DIR MUST actually look like the constitution submodule.
if [ ! -f "$CONST_DIR/Constitution.md" ] || [ ! -d "$CONST_DIR/scripts" ]; then
    echo "[ERROR] CONST_DIR does not look like the constitution root: $CONST_DIR" >&2
    echo "        (expected Constitution.md + scripts/ there). CONST_DIR is always this script's own checkout and cannot be set from the environment; run the post_update_hook.sh of a real constitution checkout." >&2
    exit 1
fi

# --- State ----------------------------------------------------------------
CHANGED_SKILLS=()
CHANGED_MCP=()
CHANGED_HOOKS=()
CHANGED_SCRIPTS=()
CHANGED_ACTIONS=()   # actions/registry.yaml + plugins/** — re-wire slash commands
CHANGED_LABELSYNC=() # scripts/label-sync/** + the labeler — re-wire the label-sync hooks (§11.4.228(D))
STALE_JEV_MCP=0      # mcp/jev-decisions.json was deleted/moved => repair v71's unexpanded-placeholder entry (review I-1)
CHANGED_JEV=()       # Jev decision-layer files — re-fire the bootstrap (§11.4.281(C)); NOT exclusive with the classes below
ERRORS=()
WARNINGS=()
# DEFECTS — a THIRD class, added for the SC-09 fail-open fix. A WARNING says "this
# could not be done, and the host is legitimately not able to do it" (no agent
# platform installed, an external CLI absent). A DEFECT says "the wiring this
# repository is responsible for did NOT happen" — and per §11.4.201 a guard that
# cannot fail is decoration, so a DEFECT makes the hook exit non-zero (3) even
# though every later step still runs. Before this change an agent-wiring failure
# printed a WARNING and the hook said "completed successfully" — the exact shape
# the audit's SC-09 row measured.
DEFECTS=()
# Exit code for a run whose only problem is a DEFECT (distinct from 1 = ERRORS).
EXIT_DEFECT=3

# Safe expansion of a possibly-empty array under `set -u` (bash < 4.4).
arr_len() { eval "printf '%s' \"\${#$1[@]}\""; }

# --- Colour helpers -------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; }
header(){ echo -e "\n${CYAN}== $* ==${NC}"; }

# --- Cleanup trap ---------------------------------------------------------
cleanup() {
    :
}
trap cleanup EXIT

# ============================================================================
# STEP 1 — Detect changed files
# ============================================================================
detect_changes() {
    header "STEP 1: Detecting changes in constitution submodule"

    # Determine the diff base — if the script was just invoked, diff HEAD
    # against the previous HEAD (ORIG_HEAD if available, otherwise HEAD~1).
    # For `git pull` / `git submodule update` scenarios, ORIG_HEAD is set
    # by git before the merge.
    # Explicit range (set by scripts/hooks/post-merge from the parent repo's gitlink
    # old/new commit ids): used ONLY when BOTH are full ids (40-hex SHA-1 or
    # 64-hex SHA-256 object format) AND exist as commits in
    # this submodule; otherwise fall back to the ORIG_HEAD / HEAD~1 behaviour.
    local old_ref new_ref="HEAD" env_old="${CONSTITUTION_UPDATE_OLD_REF:-}" env_new="${CONSTITUTION_UPDATE_NEW_REF:-}"
    local range_set=0
    if [ -n "$env_old$env_new" ]; then
        if [[ "$env_old" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ && "$env_new" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] \
           && git -C "$CONST_DIR" cat-file -e "${env_old}^{commit}" 2>/dev/null \
           && git -C "$CONST_DIR" cat-file -e "${env_new}^{commit}" 2>/dev/null; then
            old_ref="$env_old"; new_ref="$env_new"; range_set=1
            info "Using explicit update range ${env_old:0:12}..${env_new:0:12} (CONSTITUTION_UPDATE_OLD_REF/NEW_REF)"
        else
            warn "CONSTITUTION_UPDATE_OLD_REF/NEW_REF invalid or unknown commit — falling back to ORIG_HEAD/HEAD~1"
        fi
    fi
    if [ "$range_set" -eq 1 ]; then
        :
    elif git -C "$CONST_DIR" rev-parse --verify ORIG_HEAD 2>/dev/null; then
        old_ref="ORIG_HEAD"
    else
        # Fall back to HEAD~1 — may miss some if HEAD is detached but it's
        # the best we can do without ORIG_HEAD.
        old_ref="HEAD~1"
        warn "ORIG_HEAD not set — using HEAD~1 as baseline (may miss deeper changes)"
    fi

    # List all files that changed (added or modified) in this update.
    # Deleted files are not installed — they stay removed.
    # NUL-separated (-z): without it git C-quotes any non-ASCII or special name
    # ("skills/\303\274/SKILL.md"), which no `case` pattern below matches, so the
    # change was silently ignored (re-review 3 finding 8, whole path-list class).
    local changed_files=()
    mapfile -d '' -t changed_files < <(git -C "$CONST_DIR" diff -z --name-only --diff-filter=AM "$old_ref".."$new_ref" 2>/dev/null || true)   # MUT:diffz

    # Deleted/moved live Jev MCP config (helixconstitution-v71 shipped it and its hook
    # merged the unexpanded ${...} placeholders into consumers' .mcp.json). --no-renames
    # so a move shows as a deletion of the old path.
    local deleted_files=() d
    mapfile -d '' -t deleted_files < <(git -C "$CONST_DIR" diff -z --name-only --no-renames --diff-filter=D "$old_ref".."$new_ref" 2>/dev/null || true)
    for d in "${deleted_files[@]:-}"; do
        [ "$d" = "mcp/jev-decisions.json" ] && STALE_JEV_MCP=1
    done

    if [ "${#changed_files[@]}" -eq 0 ] && [ "$STALE_JEV_MCP" -eq 0 ]; then
        info "No files changed in this update — nothing to propagate."
        return 0
    fi

    # NOTE (§11.4.201 — a guard must assert the REAL condition): this loop MUST
    # NOT be fed by a pipe. `cmd | while ...` runs the loop body in a SUBSHELL,
    # so every `ARR+=(...)` is discarded when the subshell exits and the caller
    # sees EMPTY arrays — the hook then reports "no changes" and installs
    # NOTHING, silently. That was a real, reproduced defect (probe:
    # `AFTER-LOOP count = 0`). Process substitution keeps the loop in THIS shell.
    local f
    for f in "${changed_files[@]}"; do
        [ -n "$f" ] || continue
        # Jev trigger set (§11.4.281(C)) — classified SEPARATELY from the exclusive
        # case below because a path here also belongs to another class
        # (actions/registry.yaml is also an action file): it must still be installed
        # as such AND re-fire the bootstrap. mcp/templates/jev-decisions.json.tmpl is
        # a render TEMPLATE (never a live MCP config, see the mcp/templates/ case
        # below) that only re-fires the bootstrap.
        case "$f" in
            scripts/jev/*|skills/jev-decision-layer/*|mcp/templates/jev-decisions.json.tmpl|actions/registry.yaml|submodules/llmctl|submodules/claude_toolkit)
                CHANGED_JEV+=("$f") ;;
        esac
        # Classify by path prefix
        case "$f" in
            skills/*)
                # Extract the skill directory name (skills/<name>/...)
                local skill_name
                skill_name="${f#skills/}"; skill_name="${skill_name%%/*}"   # no echo|cut: a name may hold a newline
                CHANGED_SKILLS+=("$skill_name")
                ;;
            mcp/templates/*)
                # templates carry unexpanded ${VAR} placeholders: never a live config
                ;;
            mcp/*.json)
                local mcp_name
                mcp_name="$(basename "$f")"
                CHANGED_MCP+=("$mcp_name")
                ;;
            scripts/hooks/*)
                local hook_name
                hook_name="$(basename "$f")"
                CHANGED_HOOKS+=("$hook_name")
                ;;
            actions/*|plugins/*|.claude-plugin/*)
                # A registry row, a plugin manifest, or a generated command changed
                # => the per-agent slash commands + plugin wiring must be refreshed.
                CHANGED_ACTIONS+=("$f")
                ;;
            scripts/label-sync/*|scripts/multitrack/track_branch_label.sh)
                # label-sync hooks/installer/labeler changed => the hook wiring is re-asserted
                # (step 4c; DRY-RUN by default, LABEL_SYNC_AUTOWIRE=apply writes).
                CHANGED_LABELSYNC+=("$f")
                ;;
            scripts/*.sh)
                local script_name
                script_name="$(basename "$f")"
                # Don't double-count hooks that are also under scripts/hooks/
                if [[ "$f" != scripts/hooks/* ]]; then
                    CHANGED_SCRIPTS+=("$script_name")
                fi
                ;;
            *)
                # Ignore other files (docs, md, etc.)
                ;;
        esac
    done

    # Deduplicate arrays (same file may appear multiple times across commits).
    # NUL-safe and glob-free: the former `ARR=($(… | sort -u))` under IFS=$'\n'
    # pathname-expanded a name such as `g*` against the consumer's cwd
    # (re-review 3 finding 8, whole class — step 5 was fixed the same way).
    # Guarded against the empty case: `"${ARR[@]}"` on an empty array is an
    # unbound-variable error under `set -u` on bash < 4.4.
    local _arr
    for _arr in CHANGED_SKILLS CHANGED_MCP CHANGED_HOOKS CHANGED_SCRIPTS CHANGED_ACTIONS CHANGED_LABELSYNC CHANGED_JEV; do
        [ "$(arr_len "$_arr")" -eq 0 ] && continue
        local -n _ref="$_arr"
        mapfile -d '' -t _ref < <(printf '%s\0' "${_ref[@]}" | sort -zu)   # MUT:step1dedupe
        unset -n _ref
    done

    # Any Jev change re-checks too: the repair is idempotent and touches only an entry
    # that still holds an unexpanded placeholder.
    [ "$(arr_len CHANGED_JEV)" -gt 0 ] && STALE_JEV_MCP=1
    info "Detected: ${#CHANGED_SKILLS[@]} skill(s), ${#CHANGED_MCP[@]} MCP config(s), ${#CHANGED_HOOKS[@]} hook(s), ${#CHANGED_SCRIPTS[@]} script(s), ${#CHANGED_ACTIONS[@]} action/plugin file(s), $(arr_len CHANGED_LABELSYNC) label-sync file(s), $(arr_len CHANGED_JEV) jev file(s) changed."
}

# ============================================================================
# STEP 2 — Install/register skills
# ============================================================================
install_skills() {
    header "STEP 2: Installing/registering skills"

    if [ ${#CHANGED_SKILLS[@]} -eq 0 ]; then
        info "No skills to install."
        return 0
    fi

    local project_skills_dir="${PROJECT_ROOT}/skills"
    mkdir -p "$project_skills_dir"

    # CON-655: the ONE link authority writes RELATIVE link text (a bare `ln -s`
    # with an absolute source baked the authoring host's path into the link).
    # shellcheck source=scripts/portable_symlink_lib.sh
    if ! . "$SCRIPT_DIR/portable_symlink_lib.sh"; then
        error "portable_symlink_lib.sh not loadable from $SCRIPT_DIR — skill links not written"
        ERRORS+=("skills: portable_symlink_lib.sh missing")
        return 0
    fi

    for skill_name in "${CHANGED_SKILLS[@]}"; do
        local src="${CONST_DIR}/skills/${skill_name}"
        local dst="${project_skills_dir}/${skill_name}"

        if [ ! -d "$src" ]; then
            warn "Skill source directory '$src' not found — skipping."
            continue
        fi

        info "Installing skill: ${skill_name}"

        # DATA SAFETY (§9.2 / §11.4.122): only ever replace OUR OWN symlink or a
        # free slot. The previous `rm -rf "$dst"` destroyed, without confirmation,
        # any REAL directory a consuming project happened to keep at that path.
        # Never delete an operator's directory to make room for a link.
        if [ -L "$dst" ] || [ ! -e "$dst" ]; then
            # every changed skill is attempted; each failure is an ERROR
            # (re-review 3 finding 6 — step 4 classifies a failed hook copy alike)
            if rm -f "$dst" && hc_ln_relative "$src" "$dst"; then   # MUT:skillerr
                info "  -> Linked: $dst (relative link to $src)"
            else
                error "  -> skill '${skill_name}': link failed ($dst)"
                ERRORS+=("skill '${skill_name}': link failed ($dst)")
                continue
            fi
        else
            warn "  -> $dst exists and is NOT a symlink — left untouched (remove it yourself to re-link)"
            WARNINGS+=("skill '${skill_name}': $dst is a real path, not a symlink — not replaced")
        fi

        # If skill has a registration file, source it
        local register="${src}/register.sh"
        if [ -f "$register" ]; then
            info "  -> Running registration script: $register"
            (bash "$register" "$PROJECT_ROOT") || warn "  -> Registration script exited non-zero (continuing)"
        fi

        # If skill has a README or SKILL.md, note it (SKILL.md first;
        # legacy lowercase skill.md still noted for backward compatibility)
        local skill_doc
        for skill_doc in "SKILL.md" "README.md" "skill.md"; do
            if [ -f "${src}/${skill_doc}" ]; then
                info "  -> Skill documentation: skills/${skill_name}/${skill_doc}"
                break
            fi
        done
    done
}

# ============================================================================
# STEP 2b — Repair a stale `jev` MCP entry left by helixconstitution-v71
# ============================================================================
# v71 shipped mcp/jev-decisions.json with literal ${CLAUDE_TOOLKIT_DIR} /
# ${JEV_CA_FILE} and the hook merged it verbatim. The file is now a template
# (mcp/templates/); nothing else would ever remove the broken live entry. Remove a
# `jev` server entry ONLY if it still holds an unexpanded ${...} placeholder
# (a user-customised entry is never touched), timestamped backup first, all other
# servers kept. Idempotent. Targets: project .mcp.json and ~/.mcp.json.
repair_stale_jev_mcp() {
    header "STEP 2b: Repairing stale jev MCP entry (v71 unexpanded placeholders)"
    [ "$STALE_JEV_MCP" -eq 1 ] || { info "Nothing to repair."; return 0; }
    command -v jq &>/dev/null || { warn "jq not available — stale jev MCP entry NOT checked."; return 0; }
    local f tmp
    for f in "${PROJECT_ROOT}/.mcp.json" "${HOME:-/nonexistent}/.mcp.json"; do
        [ -f "$f" ] || continue
        jq -e '(.mcpServers.jev? // empty) | tojson | contains("${")' "$f" >/dev/null 2>&1 || continue
        tmp="$(mktemp "${f}.repair.XXXXXX")" || { WARNINGS+=("jev MCP repair: no temp file for $f"); continue; }
        if jq 'del(.mcpServers.jev)' "$f" >"$tmp" 2>/dev/null && jq -e 'type == "object"' "$tmp" >/dev/null 2>&1 \
           && cp -p "$f" "${f}.prejev.$(date +%s)" && mv -f "$tmp" "$f"; then
            info "  -> removed stale 'jev' entry (unexpanded placeholder) from $f (backup: ${f}.prejev.*)"
        else
            rm -f "$tmp"; warn "  -> could not repair $f — left unchanged."
            WARNINGS+=("jev MCP repair failed for $f")
        fi
    done
    return 0
}

# ============================================================================
# STEP 3 — Merge MCP configs
# ============================================================================
install_mcp_configs() {
    header "STEP 3: Merging MCP configurations"

    if [ ${#CHANGED_MCP[@]} -eq 0 ]; then
        info "No MCP configs to merge."
        return 0
    fi

    # Determine the consuming project's MCP config path.
    # Claude Code uses .mcp.json in several locations; we try project root first.
    local mcp_dst="${PROJECT_ROOT}/.mcp.json"
    local mcp_src_dir="${CONST_DIR}/mcp"

    if ! command -v jq &>/dev/null; then
        warn "jq not available — MCP configs NOT merged. Merge ${mcp_src_dir}/*.json into $mcp_dst by hand."
        WARNINGS+=("MCP configs not merged: jq missing")
        return 0
    fi
    if [ ! -f "$mcp_dst" ]; then
        # Create a minimal .mcp.json if none exists
        info "Creating new .mcp.json at project root (none existed)."
        echo '{"mcpServers":{}}' > "$mcp_dst" || { warn "cannot create $mcp_dst"; WARNINGS+=("cannot create $mcp_dst"); return 0; }
    fi
    # A consumer .mcp.json jq cannot parse (comments, trailing commas, ...) is
    # NEVER touched and NEVER aborts the hook (review-2 finding C: under
    # `set -e` the failing jq used to end the run before steps 4-5).
    if ! jq -e 'type == "object"' "$mcp_dst" >/dev/null 2>&1; then
        warn "$mcp_dst is not a JSON object jq can parse (comments?) — left untouched; MCP configs NOT merged."
        WARNINGS+=("MCP configs not merged: $mcp_dst is not parseable JSON")
        return 0
    fi

    # Paths in a constitution MCP config are relative to the CONSTITUTION root
    # (e.g. scripts/label-sync/mcp/label-mcp.sh). In a consumer they are
    # rewritten to <constitution-dir-relative-to-project>/<path> (absolute when
    # the constitution lives outside the project). Only strings that name an
    # existing file under the constitution and NOT under the project root are
    # rewritten. A RELATIVE result is not enough (re-review finding 3, measured
    # with Claude Code 2.1.300: the client spawns the command relative to the
    # directory IT was started in — from <project>/sub/deeper a relative command
    # fails with ENOENT — and does not expand ${CLAUDE_PROJECT_DIR} in .mcp.json).
    # So such an entry is wrapped:  sh -c '<walk up from $PWD to the directory
    # holding BOTH <prefix> and .mcp.json — the file Claude Code read; a nested
    # directory that merely holds another <prefix> is skipped (re-review 3
    # finding 4) —; cd there; exec "$0" "$@">' <command> <args...>
    # and fails loudly ("... not found above $PWD", exit 127) outside the project.
    local croot proot cprefix
    croot="$(cd "$CONST_DIR" 2>/dev/null && pwd -P)" || croot="$CONST_DIR"
    proot="$(cd "$PROJECT_ROOT" 2>/dev/null && pwd -P)" || proot="$PROJECT_ROOT"
    case "$croot/" in "$proot"/*) cprefix="${croot#"$proot"/}" ;; *) cprefix="$croot" ;; esac

    for mcp_name in "${CHANGED_MCP[@]}"; do
        local src_file="${mcp_src_dir}/${mcp_name}"

        if [ ! -f "$src_file" ]; then
            warn "MCP config source '$src_file' not found — skipping."
            continue
        fi

        info "Merging MCP config: ${mcp_name}"
        local server_key="${mcp_name%.json}" frag tmpfile
        frag="$(mktemp "${mcp_dst}.frag.XXXXXX")" || { WARNINGS+=("MCP ${mcp_name}: no temp file"); continue; }
        tmpfile="$(mktemp "${mcp_dst}.new.XXXXXX")" || { rm -f "$frag"; WARNINGS+=("MCP ${mcp_name}: no temp file"); continue; }
        # The source has the shape { "mcpServers": { "<name>": {...} } } or is a
        # flat server object (wrapped under its file name).
        if ! jq -e --arg k "$server_key" 'if has("mcpServers") then . else {mcpServers: {($k): .}} end' "$src_file" >"$frag" 2>/dev/null; then
            warn "  -> $src_file is not valid JSON — skipped."; WARNINGS+=("MCP ${mcp_name}: source not valid JSON")
            rm -f "$frag" "$tmpfile"; continue
        fi
        local key idx str rewrote=() k
        while IFS=$'\x1f' read -r key idx str; do
            [ -n "$str" ] || continue
            case "$str" in /*|*://*) continue ;; */*) ;; *) continue ;; esac
            [ -e "$croot/$str" ] && [ ! -e "$proot/$str" ] || continue
            if [ "$idx" = 0 ]; then
                jq --arg k "$key" --arg v "$cprefix/$str" '.mcpServers[$k].command = $v' "$frag" >"$frag.x" && mv -f "$frag.x" "$frag"
            else
                jq --arg k "$key" --argjson i "$((idx - 1))" --arg v "$cprefix/$str" '.mcpServers[$k].args[$i] = $v' "$frag" >"$frag.x" && mv -f "$frag.x" "$frag"
            fi
            info "  -> path resolved for the consumer: $str -> $cprefix/$str"
            for k in ${rewrote[@]+"${rewrote[@]}"}; do [ "$k" = "$key" ] && continue 2; done
            rewrote+=("$key")   # an ARRAY: a server key may contain spaces (re-review 3 finding 5)
        done < <(jq -r '.mcpServers | to_entries[] | .key as $k | ([.value.command] + (.value.args // [])) | to_entries[] | [$k, (.key|tostring), (.value // "" | tostring)] | @tsv' "$frag" 2>/dev/null | tr '\t' '\037')
        if [ "${cprefix#/}" = "$cprefix" ] && [ "${#rewrote[@]}" -gt 0 ]; then
            local qp walk
            qp="'${cprefix//\'/\'\\\'\'}'"     # single-quoted for sh
            walk="d=\$PWD; while [ ! -d \"\$d\"/$qp ] || [ ! -f \"\$d\"/.mcp.json ]; do [ \"\$d\" = / ] && { echo \"label-sync MCP launcher: \"$qp\" not found above \$PWD\" >&2; exit 127; }; d=\$(dirname \"\$d\"); done; cd \"\$d\" && exec \"\$0\" \"\$@\""   # MUT:walkmcpjson
            for key in "${rewrote[@]}"; do   # MUT:mcpwrap
                jq --arg k "$key" --arg w "$walk" \
                   '.mcpServers[$k] |= (.args = (["-c", $w, .command] + (.args // [])) | .command = "sh")' \
                   "$frag" >"$frag.x" && mv -f "$frag.x" "$frag"
            done
            info "  -> launched through sh: the project root is found by walking up to '$cprefix' (any start directory)"
        fi
        if jq -s '.[0].mcpServers = ((.[0].mcpServers // {}) + .[1].mcpServers) | .[0]' "$mcp_dst" "$frag" >"$tmpfile" 2>/dev/null \
           && jq -e 'type == "object"' "$tmpfile" >/dev/null 2>&1 && mv -f "$tmpfile" "$mcp_dst"; then
            info "  -> Merged into: $mcp_dst"
        else
            warn "  -> merge of ${mcp_name} failed — $mcp_dst left unchanged."
            WARNINGS+=("MCP ${mcp_name}: merge failed")
        fi
        rm -f "$frag" "$frag.x" "$tmpfile"
    done
    return 0
}

# ============================================================================
# STEP 4 — Install git hooks
# ============================================================================
install_hooks() {
    header "STEP 4: Installing git hooks"

    if [ ${#CHANGED_HOOKS[@]} -eq 0 ]; then
        info "No hooks to install."
        return 0
    fi

    # NOTE (§11.4.201 + review finding 6): this step NEVER returns non-zero —
    # the script runs under `set -e`, and a failing step here used to abort the
    # WHOLE hook before step 4c (label-sync) and step 5 ever ran. Worktrees and
    # submodule checkouts have NO <root>/.git/hooks directory (.git is a FILE),
    # so the hooks dir is asked from git itself (`--git-path hooks`, which also
    # honours core.hooksPath), never assumed.
    # Policy (round-4 I-B; the SAME implementation as setup.sh, from
    # scripts/lib/hook_install.sh): a hooks dir that is shared (core.hooksPath
    # at a global/system/command-line scope, or a dir that PHYSICALLY resolves
    # outside the project's git dir / common dir / work tree, e.g. a symlinked
    # .git/hooks) is NEVER written unless CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH=1;
    # a differing existing hook is BACKED UP to
    # <git common dir>/constitution-hook-backup/<UTC stamp>/post-update/<name>
    # before it is replaced; an identical hook is left alone.
    local hooks_src="${CONST_DIR}/scripts/hooks" hooks_dst="" hlib="${SCRIPT_DIR}/lib/hook_install.sh"
    local common_dir="" bstamp
    if [ ! -f "$hlib" ]; then
        warn "hook install library missing: $hlib — git hooks NOT installed (re-run setup.sh)."
        WARNINGS+=("git hooks not installed: $hlib missing")
        return 0
    fi
    # shellcheck source=lib/hook_install.sh
    . "$hlib"
    # (The ambient PROJECT_ROOT rule is applied ONCE, at the top, for every step.)
    hooks_dst="$(cd "$PROJECT_ROOT" 2>/dev/null && git rev-parse --path-format=absolute --git-path hooks 2>/dev/null)" || hooks_dst=""
    if [ -z "$hooks_dst" ]; then   # git < 2.31 has no --path-format: absolutise by hand
        hooks_dst="$(cd "$PROJECT_ROOT" 2>/dev/null && git rev-parse --git-path hooks 2>/dev/null)" || hooks_dst=""
        case "$hooks_dst" in ''|/*) ;; *) hooks_dst="$PROJECT_ROOT/$hooks_dst" ;; esac
    fi
    if [ -z "$hooks_dst" ]; then
        warn "$PROJECT_ROOT is not a git work tree — git hooks cannot be installed (skipped)."
        WARNINGS+=("git hooks not installed: $PROJECT_ROOT is not a git work tree")
        return 0
    fi
    if ! chi_hooks_dir_check "$PROJECT_ROOT" "$hooks_dst" repo; then
        if [ "${CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH:-}" = 1 ]; then
            warn "$CHI_WHY: installing there anyway (CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH=1)."
        else
            warn "$CHI_WHY: git hooks NOT installed there (it may be shared by other repositories)."
            warn "  Use a repository-local hooks dir and re-run setup.sh, or set CONSTITUTION_ALLOW_GLOBAL_HOOKS_PATH=1 to write there anyway."
            WARNINGS+=("git hooks not installed: shared hooks dir ($CHI_WHY)")
            return 0
        fi
    fi
    if chi_tracked_hooks_dir "$PROJECT_ROOT" "$hooks_dst"; then
        warn "the git hooks dir $hooks_dst resolves to $CHI_TRACKED_PHYS, a directory TRACKED by the project: refreshing hooks there modifies TRACKED files (differing ones are backed up first) — review 'git status' before committing."
        WARNINGS+=("git hooks dir holds tracked files: $CHI_TRACKED_PHYS")
    fi
    common_dir="$(git -C "$PROJECT_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || common_dir=""
    if [ -z "$common_dir" ] || [ ! -d "$common_dir" ]; then
        warn "cannot resolve the git common dir of $PROJECT_ROOT — hooks not installed (no safe backup location)."
        WARNINGS+=("git hooks not installed: git common dir unresolved")
        return 0
    fi
    bstamp="$(date -u +%Y%m%dT%H%M%SZ)"
    if ! mkdir -p "$hooks_dst" 2>/dev/null; then
        warn "cannot create the git hooks dir $hooks_dst — hooks not installed."
        WARNINGS+=("git hooks dir $hooks_dst not writable")
        return 0
    fi

    local hook_name
    for hook_name in "${CHANGED_HOOKS[@]}"; do
        # ONLY real git hook names are installed: scripts/hooks/ also holds
        # Claude Code guards (guard-*.sh) and test suites (test_*.sh) that must
        # never be copied into .git/hooks.
        case "$hook_name" in
            applypatch-msg|pre-applypatch|post-applypatch|pre-commit|pre-merge-commit|\
            prepare-commit-msg|commit-msg|post-commit|pre-rebase|post-checkout|post-merge|\
            pre-push|pre-receive|update|proc-receive|post-receive|post-update|\
            reference-transaction|push-to-checkout|pre-auto-gc|post-rewrite|\
            sendemail-validate|fsmonitor-watchman|post-index-change) ;;
            *) info "Not a git hook name — not installed: ${hook_name}"; continue ;;
        esac
        local src_file="${hooks_src}/${hook_name}"
        local dst_file="${hooks_dst}/${hook_name}"

        if [ ! -f "$src_file" ]; then
            warn "Hook source '$src_file' not found — skipping."
            continue
        fi

        info "Installing hook: ${hook_name}"
        if chi_install_hook "$src_file" "$hook_name" post-update "$hooks_dst" "$common_dir/constitution-hook-backup" "$bstamp"; then
            info "  -> Installed: $dst_file"
        else
            # an attempted install that failed is an ERROR, like a failed skill
            # link (re-review 3 finding 6); a consumer without git hooks at all
            # stays a WARNING above (nothing to install into).
            error "git hook ${hook_name}: install failed ($dst_file)"
            ERRORS+=("git hook ${hook_name}: install failed ($dst_file)")   # MUT:hookerr
        fi
    done
    return 0
}

# ============================================================================
# Agent-wiring failure classification (SC-09, §11.4.201 both directions)
# ============================================================================
# The audit's SC-09 row measured this shape: every agent-wiring failure was
# downgraded to a WARNING and the hook still printed "completed successfully". A
# guard that cannot fail is decoration, so the wiring steps classify their outcome
# into three DIFFERENT verdicts — evidence-based in BOTH directions, because a
# DEFECT on a legitimately empty host is a false refusal, forbidden as strongly as
# a false pass (§11.4.201(1)):
#
#   PASS     the wiring happened
#   EXTERNAL it cannot happen on THIS host for a named external reason (no platform
#            installed; the external `claude` CLI absent; this checkout does not
#            carry the mechanism) -> WARNING, hook still exits 0
#   DEFECT   the repository's own wiring did not happen -> DEFECTS, hook exits 3
#
# The classifier itself is a LIBRARY (scripts/lib/agent_wiring_verdict.sh) so it can
# be unit-tested in both directions without running this whole hook: a classifier
# whose golden-bad case is never exercised is an unvalidated instrument
# (§11.4.115(F)). tests/lib/test_agent_wiring_verdict.sh is that test.
# shellcheck source=lib/agent_wiring_verdict.sh
_awv_lib="$SCRIPT_DIR/lib/agent_wiring_verdict.sh"
if [ -r "$_awv_lib" ]; then
    . "$_awv_lib"
else
    # The classifier itself cannot be judged BY the classifier, so this one check is
    # inline. Two different absences, two different answers:
    if git -C "$CONST_DIR" cat-file -e "HEAD:scripts/lib/agent_wiring_verdict.sh" 2>/dev/null; then
        # 1. HEAD TRACKS it and the checkout does not have it: a broken checkout. No
        #    wiring outcome can be classified, so the hook must not claim success.
        echo "[ERROR] the agent-wiring classifier is tracked at HEAD but missing here: $_awv_lib" >&2
        echo "        (broken checkout — every agent-wiring verdict would be undecidable)" >&2
        exit 1
    fi
    # 2. This checkout does not carry it (a minimal vendored subset, or a test
    #    fixture). Nothing is decidable, so nothing is claimed: every classifier
    #    answers EXTERNAL, which the steps report as a WARNING — never as a DEFECT
    #    (a defect fired on a checkout that cannot hold the mechanism is the false
    #    refusal §11.4.201(1) forbids) and never as a PASS.
    _agent_wiring_classify_extensions() { printf 'EXTERNAL'; }
    _agent_wiring_classify_plugins() { printf 'EXTERNAL'; }
    _agent_wiring_missing_mechanism() { printf 'MISSING-EXTERNAL'; }
    warn "agent-wiring classifier not part of this checkout ($_awv_lib) — every wiring verdict below is an honest WARNING, not a pass and not a defect (BLIND)."
fi

# ============================================================================
# STEP 4b — Re-wire CLI-agent action directives (plugins + slash commands)
# ============================================================================
# §11.4.140 + §11.4.164: when a registry row, a plugin manifest, a generated
# command, or ANY skill changes, the per-agent slash commands are regenerated
# and the Claude Code plugin + skills are (re-)wired into the consuming project.
# Idempotent — safe on every pull.
install_action_plugins() {
    header "STEP 4b: Wiring CLI-agent action directives (plugins + skills)"

    if [ "$(arr_len CHANGED_ACTIONS)" -eq 0 ] && [ "$(arr_len CHANGED_SKILLS)" -eq 0 ]; then
        info "No action/plugin/skill changes — nothing to re-wire."
        return 0
    fi

    # NOTE (§11.4.201, same class as step 4's review finding 6): this step
    # NEVER returns non-zero. The script runs under `set -e`, so a non-zero
    # return here aborted the WHOLE hook before step 4c (label-sync) and
    # step 5 ever ran. A missing installer is surfaced as a WARNING (shown
    # in the step-6 summary), never as a silent success and never as an abort.
    local installer="${CONST_DIR}/scripts/install_cli_agent_plugins.sh"
    if [ ! -f "$installer" ]; then
        case "$(_agent_wiring_missing_mechanism scripts/install_cli_agent_plugins.sh)" in
            MISSING-DEFECT)
                warn "installer missing but TRACKED at HEAD: $installer — action directives NOT re-wired."
                DEFECTS+=("install_cli_agent_plugins.sh is tracked at HEAD but absent on disk — slash commands and skills were NOT re-wired (broken checkout)") ;;
            *)
                warn "installer absent and not tracked at HEAD ($installer) — this checkout does not carry the mechanism; nothing to wire."
                WARNINGS+=("install_cli_agent_plugins.sh not part of this checkout — slash commands not wired here") ;;
        esac
        return 0
    fi

    info "Running: $installer $PROJECT_ROOT"
    local out rc=0 verdict
    out="$(bash "$installer" "$PROJECT_ROOT" 2>&1)" || rc=$?
    while IFS= read -r line; do [ -n "$line" ] && info "  $line"; done <<<"$out"
    verdict="$(_agent_wiring_classify_plugins "$rc" "$out")"
    case "$verdict" in
        PASS) info "  -> Action directives + skills wired." ;;
        EXTERNAL)
            # The installer's OWN line says the external CLI is absent. Honest,
            # operator-visible, and it does NOT fail the pull.
            warn "the external \`claude\` CLI is absent — the helix PLUGIN is NOT installed (skills + commands ARE wired). Not a wiring defect of this repository."
            WARNINGS+=("install_cli_agent_plugins.sh: external claude CLI absent (plugin not installed)") ;;
        *)
            error "install_cli_agent_plugins.sh exited $rc and the failure is NOT an external prerequisite — the wiring did not happen."
            DEFECTS+=("install_cli_agent_plugins.sh exited $rc — skills/commands NOT wired (see its lines above)") ;;
    esac

    # --- §11.4.272 dynamic skill activation: bring the declared CORE up ------
    # ADDITIVE. Never removes anything the installer linked; it only ensures
    # the manifest's core set is active and reports the resulting surface.
    # A missing engine is an honest WARNING, never a silent success (§11.4.6).
    local sa="${CONST_DIR}/scripts/skill_activation/skill_activate.sh"
    if [ -x "$sa" ]; then
        info "Running: skill_activate.sh session-init $PROJECT_ROOT"
        if bash "$sa" session-init "$PROJECT_ROOT"; then
            info "  -> Skill activation baseline applied (§11.4.272)."
        else
            error "skill_activate.sh session-init failed — a CORE skill may NOT be available."
            DEFECTS+=("skill activation: a core skill failed to activate")   # MUT:skillact
        fi
    else
        warn "skill_activate.sh not executable/missing at $sa — dynamic skill activation NOT applied."
        case "$(_agent_wiring_missing_mechanism scripts/skill_activation/skill_activate.sh)" in
            MISSING-DEFECT) DEFECTS+=("skill_activate.sh is tracked at HEAD but not executable/absent — dynamic skill activation inactive (broken checkout)") ;;
            *) WARNINGS+=("skill_activate.sh not part of this checkout — dynamic skill activation inactive here") ;;
        esac
    fi
    return 0
}

# ============================================================================
# STEP 4f — (Re)generate the §11.4.182 / §11.4.231(F) agent-type label definitions
# ============================================================================
# Every pull CHECKS the consumer's T<N>-<branch>-<model>-<effort> agent types in
# <project>/.claude/agents (idempotent; hand-made agents are never touched; a
# collision is a WARNING, never fatal). Runs on EVERY pull, not only when a
# tracked category changed, so a consumer that never had the types learns
# about them on its next pull. Definitions are loaded by the agent platform, so
# new types may only become dispatchable after a short delay or a restart.
#
# DEFAULT IS NON-DESTRUCTIVE (review 2026-11-03, F1; same consent pattern as
# STEP 4c): without AGENT_LABEL_DEFS_AUTOWIRE=apply the installer runs with
# --dry-run and this step only REPORTS what it WOULD write or prune; nothing
# is written to the consumer. Modes (env AGENT_LABEL_DEFS_AUTOWIRE):
#   dry-run (default) | apply (write + prune stale generated files) | off (skip)
# The installer itself refuses (exit 6) a project root that is the home
# directory, an ancestor of it, or a user-level agent config directory.
install_agent_label_defs() {
    header "STEP 4f: Agent-type label definitions (T<N>-<branch>-<model>-<effort>)"

    local installer="${CONST_DIR}/scripts/multitrack/install_agent_label_defs.sh"
    if [ ! -f "$installer" ]; then
        warn "install_agent_label_defs.sh missing: $installer — agent-type label definitions NOT generated."
        WARNINGS+=("install_agent_label_defs.sh missing — agent-type label definitions not generated")
        return 0
    fi

    local mode="${AGENT_LABEL_DEFS_AUTOWIRE:-dry-run}" rc=0
    local -a args=()
    case "$mode" in
        off)     info "AGENT_LABEL_DEFS_AUTOWIRE=off — agent-type label definitions skipped."; return 0 ;;
        apply)   args=() ;;
        dry-run) args=(--dry-run) ;;
        *)       warn "unknown AGENT_LABEL_DEFS_AUTOWIRE='$mode' — treating as dry-run (non-destructive)."
                 mode="dry-run"; args=(--dry-run) ;;
    esac
    info "Running: install_agent_label_defs.sh --project-root $PROJECT_ROOT ${args[*]:-}  (mode: $mode)"
    bash "$installer" --project-root "$PROJECT_ROOT" "${args[@]}" || rc=$?
    if [ "$mode" = "dry-run" ]; then
        info "agent-type label definitions are in DRY-RUN mode (default, non-destructive): nothing was written."
        info "  To write them into $PROJECT_ROOT/.claude/agents re-run with AGENT_LABEL_DEFS_AUTOWIRE=apply."
    fi
    case "$rc" in
        0) [ "$mode" = apply ] && info "  -> Agent-type label definitions current." ;;
        6) warn "  -> the installer REFUSED the project root (home directory or user-level config dir); nothing written."
           WARNINGS+=("agent-type label definitions: installer refused project root $PROJECT_ROOT (exit 6)") ;;
        3) warn "  -> a hand-made agent file collides with a label definition name; left untouched."
           WARNINGS+=("agent-type label definitions: a hand-made file collides with a generated name (hand-made kept)") ;;
        4) warn "  -> a generated label definition was hand-edited; left untouched."
           WARNINGS+=("agent-type label definitions: a generated file was hand-edited (kept; delete it to regenerate)") ;;
        *) warn "  -> install_agent_label_defs.sh exited $rc — label definitions may be stale."
           WARNINGS+=("agent-type label definitions: installer exited $rc") ;;
    esac
    return 0
}

# ============================================================================
# STEP 4c — label-sync auto-wiring (hooks + statusLine into the consumer)
# ============================================================================
# §11.4.228(D) + §11.4.164 + §11.4.182: when label-sync scripts, the installer or
# the canonical labeler change, the Claude Code hook entries + statusLine of the
# consuming project's .claude/settings.json are re-asserted by the idempotent
# installer scripts/label-sync/install_label_sync.sh.
#
# DEFAULT IS NON-DESTRUCTIVE: without LABEL_SYNC_AUTOWIRE=apply the installer
# runs in --dry-run --brief mode and this step only RECORDS what WOULD be wired
# (nothing is written to the consumer). Modes (env LABEL_SYNC_AUTOWIRE):
#   dry-run (default) | apply (write; backup first) | off (skip silently)
install_label_sync() {
    header "STEP 4c: label-sync auto-wiring (§11.4.228(D))"

    if [ "$(arr_len CHANGED_LABELSYNC)" -eq 0 ]; then
        info "No label-sync changes — nothing to wire."
        return 0
    fi

    local installer="${CONST_DIR}/scripts/label-sync/install_label_sync.sh"
    if [ ! -f "$installer" ]; then
        warn "installer missing: $installer — label-sync hooks NOT (re-)wired."
        WARNINGS+=("install_label_sync.sh missing — label-sync auto-wiring inactive")
        return 0
    fi

    local mode="${LABEL_SYNC_AUTOWIRE:-dry-run}" out rc=0
    local -a args
    case "$mode" in
        off)     info "LABEL_SYNC_AUTOWIRE=off — label-sync auto-wiring skipped."; return 0 ;;
        apply)   args=(--apply) ;;
        dry-run) args=(--dry-run --brief) ;;
        *)       warn "unknown LABEL_SYNC_AUTOWIRE='$mode' — treating as dry-run (non-destructive)."
                 mode="dry-run"; args=(--dry-run --brief) ;;
    esac

    info "Running: install_label_sync.sh --project-root $PROJECT_ROOT ${args[*]}  (mode: $mode)"
    out="$(bash "$installer" --project-root "$PROJECT_ROOT" "${args[@]}" 2>&1)" || rc=$?
    while IFS= read -r line; do [ -n "$line" ] && info "  $line"; done <<<"$out"
    if [ "$rc" -ne 0 ]; then
        warn "label-sync installer exited $rc — see lines above (hooks NOT changed unless reported as wired)."
        WARNINGS+=("install_label_sync.sh exited $rc")
        return 0
    fi
    if [ "$mode" = "dry-run" ]; then
        info "label-sync auto-wiring is in DRY-RUN mode (default, non-destructive): nothing was written."
        info "  To wire the hooks + statusLine into $PROJECT_ROOT/.claude/settings.json re-run with LABEL_SYNC_AUTOWIRE=apply."
    fi
    return 0
}

# ============================================================================
# STEP 4d — label-sync CLI-agent adapters (kimi/opencode/crush/aider/codex/...)
# ============================================================================
# review-2 finding E: install_adapters.sh claimed post_update_hook ran it; it
# did not. It now runs here, OPT-IN like step 4c: dry-run by default (records
# what WOULD be wired into the user's agent configs, writes nothing). Modes
# (env LABEL_SYNC_ADAPTERS): dry-run (default) | apply | off. Agents are
# auto-detected by install_adapters.sh; their configs live in the USER's home
# (not the project), which is why writing is never the default.
install_label_sync_adapters() {
    header "STEP 4d: label-sync CLI-agent adapters (§11.4.228(D))"
    local changed=0 f
    for f in ${CHANGED_LABELSYNC[@]+"${CHANGED_LABELSYNC[@]}"}; do
        case "$f" in scripts/label-sync/adapters/*) changed=1 ;; esac
    done
    if [ "$changed" -eq 0 ]; then
        info "No adapter changes — nothing to wire."
        return 0
    fi
    local inst="${CONST_DIR}/scripts/label-sync/adapters/install_adapters.sh"
    if [ ! -f "$inst" ]; then
        warn "adapter installer missing: $inst"; WARNINGS+=("install_adapters.sh missing"); return 0
    fi
    local mode="${LABEL_SYNC_ADAPTERS:-dry-run}" out rc=0
    local -a args
    case "$mode" in
        off)     info "LABEL_SYNC_ADAPTERS=off — adapter wiring skipped."; return 0 ;;
        apply)   args=(--apply) ;;
        dry-run) args=(--dry-run) ;;
        *)       warn "unknown LABEL_SYNC_ADAPTERS='$mode' — treating as dry-run."; mode=dry-run; args=(--dry-run) ;;
    esac
    info "Running: install_adapters.sh ${args[*]}  (mode: $mode)"
    out="$(bash "$inst" "${args[@]}" 2>&1)" || rc=$?
    while IFS= read -r line; do [ -n "$line" ] && info "  $line"; done <<<"$out"
    if [ "$rc" -ne 0 ]; then
        warn "install_adapters.sh exited $rc — see lines above."; WARNINGS+=("install_adapters.sh exited $rc")
    fi
    [ "$mode" = dry-run ] && info "  Adapters are in DRY-RUN mode (default): nothing written. Re-run with LABEL_SYNC_ADAPTERS=apply to wire them."
    return 0
}

# ============================================================================
# STEP 4g — cross-agent extension wiring (§11.4.228(D))
# ============================================================================
# §11.4.228(A)1/(B)/(D): the constitution's extensions (the skills in skills/
# and the Pi extension in plugins/pi-constitution/) are LINKED from their ONE
# canonical source into every agent platform DETECTED on this host — a symlink by
# reference, never a divergent copy (B)(2). This is the seam that closes the
# source-present/runtime-absent gap the anchor itself records (§11.4.108).
# Idempotent by construction: the installer compares each link with its canonical
# target and reports already-present, so running it on every pull costs a stat
# per (extension × platform) and changes nothing. PROJECT scope by default: it
# writes into <project>/.pi, <project>/.claude and <project>/.opencode, never into
# the operator's HOME (that needs an explicit --scope user).
# Modes (env AGENT_EXTENSIONS): apply (default) | dry-run | off.
# It never returns non-zero (house rule for this hook: a broken step must not
# abort the remaining steps); every problem becomes a WARNING in the summary
# (§11.4.201: never fail-silent), and `detected=0` (exit 4, BLIND) is reported as
# such — a host with no agent is not a pass.
install_agent_extensions() {
    header "STEP 4g: cross-agent extension wiring (§11.4.228(D))"
    local inst="${CONST_DIR}/scripts/agent_extensions/install_agent_extensions.sh"
    if [ ! -f "$inst" ]; then
        warn "agent-extension installer missing: $inst — extensions stay UNWIRED"
        case "$(_agent_wiring_missing_mechanism scripts/agent_extensions/install_agent_extensions.sh)" in
            MISSING-DEFECT) DEFECTS+=("install_agent_extensions.sh is tracked at HEAD but absent on disk — extensions not wired to any agent (broken checkout)") ;;
            *) WARNINGS+=("install_agent_extensions.sh not part of this checkout — extensions not wired here") ;;
        esac
        return 0
    fi
    local mode out rc=0 verdict
    mode=$(printf '%s' "${AGENT_EXTENSIONS:-apply}" | tr 'A-Z' 'a-z')
    case "$mode" in
        off) info "AGENT_EXTENSIONS=off — cross-agent extension wiring skipped."; return 0 ;;
        apply) set -- --non-interactive ;;
        dry-run) set -- --dry-run --non-interactive ;;
        *) warn "unknown AGENT_EXTENSIONS='$mode' — treating as dry-run."; mode=dry-run; set -- --dry-run --non-interactive ;;
    esac
    info "Running: install_agent_extensions.sh $* --project-root $PROJECT_ROOT  (mode: $mode)"
    out="$(bash "$inst" "$@" --project-root "$PROJECT_ROOT" 2>&1)" || rc=$?
    while IFS= read -r line; do [ -n "$line" ] && info "  $line"; done <<<"$out"
    verdict="$(_agent_wiring_classify_extensions "$rc")"
    case "$verdict" in
        PASS) info "  -> extensions wired/verified (§11.4.228(D))." ;;
        EXTERNAL)
            # No platform from platforms.tsv is installed here: an empty host is an
            # honest BLIND, never a pass and never a defect (a CI container must
            # not fail the pull).
            warn "no agent platform detected on this host — nothing wired (BLIND, not a pass)."
            WARNINGS+=("agent extensions: BLIND — no platform detected (DETECTION_UNSUPPORTED for all)") ;;
        *)
            if [ "$rc" -eq 4 ]; then
                error "installer reported detected=0 (BLIND) while a platform from platforms.tsv IS installed — that contradiction is a wiring DEFECT, not an empty host."
                DEFECTS+=("agent extensions: installer saw no platform, but platforms.tsv shows one installed (exit 4/BLIND on a host with a platform)")   # MUT:blinddefect
            else
                error "install_agent_extensions.sh exited $rc — the extensions were NOT wired."
                DEFECTS+=("install_agent_extensions.sh exited $rc — extensions not wired")   # MUT:extdefect
            fi ;;
    esac
    return 0
}

# ============================================================================
# STEP 4h — consumer import-form check (context-efficiency WP12)
# ============================================================================
# A consumer that imports the thin carrier without registered hooks loses rules once the constitution's carriers are flipped to thin
# files. scripts/context/consumer_mode.sh check is READ-ONLY: it exits 0 ok, 1 unsafe (its output names the fix command), 3 when
# PROJECT_ROOT holds no constitution checkout (the constitution's own repository is such a root). It never fails this hook: an unsafe
# consumer becomes a WARNING that carries the fix command (the operator decides when to pin; this step never writes CLAUDE.md).
check_consumer_mode() {
    header "STEP 4h: consumer import form (context-efficiency WP12)"
    local cm="${CONST_DIR}/scripts/context/consumer_mode.sh" out rc=0
    if [ ! -f "$cm" ]; then
        info "consumer_mode.sh is not part of this checkout — nothing to check."
        return 0
    fi
    if [ "$(cd "$PROJECT_ROOT" 2>/dev/null && pwd -P)" = "$(cd "$CONST_DIR" 2>/dev/null && pwd -P)" ]; then
        info "PROJECT_ROOT is the constitution checkout itself — not a consumer, nothing to check."
        return 0
    fi
    # time-limited (HELIX_CTX_CHECK_TIMEOUT, default 60 s), stdin detached: a stalled read must not hold the hook
    if command -v timeout >/dev/null 2>&1; then
        out="$(timeout -k 5 "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$cm" check --root "$PROJECT_ROOT" 2>&1 </dev/null)" || rc=$?
    else
        out="$(bash "$cm" check --root "$PROJECT_ROOT" 2>&1 </dev/null)" || rc=$?
    fi
    case "$rc" in
        0) info "  $out" ;;
        3) info "  $out" ;;
        124|137) warn "consumer import form: the check timed out and was skipped (HELIX_CTX_CHECK_TIMEOUT)"
           WARNINGS+=("consumer import form check timed out (exit $rc)") ;;
        *) warn "consumer import form: ${out//$'\n'/ }"
           WARNINGS+=("consumer import form unsafe (check exit $rc): ${out//$'\n'/ }") ;;
    esac
    return 0
}

# ============================================================================
# STEP 4e — Jev decision-layer bootstrap trigger (§11.4.281(C))
# ============================================================================
# Fires scripts/jev/bootstrap.sh when a Jev-relevant file changed (CHANGED_JEV).
# Marker block asserted by gate CM-JEV-BOOTSTRAP-IDEMPOTENT; do not reword the
# marker lines. Design decisions (each one deliberate):
#   * ALWAYS --non-interactive. A post-update hook runs inside `git pull` /
#     `git submodule update`, possibly over ssh or from a script that merely
#     inherits a TTY; a prompt there blocks the pull on a human who may not be
#     watching. (An earlier draft ran the INTERACTIVE wizard whenever stdin and
#     stdout were TTYs and fell back to --defer on any failure, so a declined or
#     Ctrl-C'd prompt silently became "deferred".) The interactive wizard is the
#     operator's explicit act: `bash scripts/jev/bootstrap.sh`, or /jev_bootstrap.
#     bootstrap.sh additionally exits rc 2 on a non-TTY without --non-interactive,
#     so passing the flag is also what keeps it from refusing here.
#   * FAIL-OPEN (§9 data safety: a decision-layer provisioning problem must never
#     break or roll back a constitution pull). A bootstrap failure is first
#     degraded to `--defer` (writes the pending stamp, exits 0), and is recorded
#     as a WARNING — never an ERROR — so the hook still exits 0; it is NEVER
#     silent (a warn line + the WARNINGS summary). rc 3 (operator-required stop:
#     diverged managed clone) is NOT deferred over — it is surfaced as-is.
#     Fail-CLOSED would hold a pull hostage to network/model availability.
#   * Opt-outs, each logged and never silent: marker file
#     $PROJECT_ROOT/.jev/bootstrap.disabled (per project) and env
#     CONSTITUTION_JEV_HOOK=off (consumer emergency kill-switch).
#   * Bounded: `timeout` (JEV_HOOK_TIMEOUT seconds, default 900) when available,
#     so a hung provisioning step cannot stall the pull forever.
#   * Idempotent: bootstrap.sh is marker/stamp-guarded and reports "no-change"
#     on unchanged inputs. It fires on a Jev-relevant change, AND (operator
#     standing order 2026-11-12, §11.4.280 dated note) on EVERY pull while a
#     non-placeholder decision key is present, so a layer that is not yet wired
#     gets wired; checked by NAME through lib_keys.sh, value never read here.
#   * DEFAULT-ON: always passes --default-on. bootstrap.sh engages it only with a
#     non-placeholder key and without the opt-out ($JEV_CONFIG_DIR/wiring.disabled
#     or JEV_WIRING=off); it logs loudly and records consent.json.
#   * rc 5 ("detected, not wired" / "no usable decision endpoint") is a WARNING,
#     never deferred over and never an ERROR: the pull succeeded, the layer is
#     honestly not serving yet.
jev__real_key_present() { # 0 when a pinned decision key variable holds a non-placeholder value (names only)
    local lk="${CONST_DIR}/scripts/jev/lib_keys.sh"
    [ -f "$lk" ] || return 1
    ( cd "$PROJECT_ROOT" 2>/dev/null || exit 1
      # shellcheck source=/dev/null
      . "$lk" >/dev/null 2>&1 || exit 1
      for v in TYPESAFE_API_KEY OPENROUTER_API_KEY LLMCTL_API_KEY; do
          [ "$(key_state "$v" 2>/dev/null | cut -f1)" = real ] && exit 0
      done
      exit 1 )
}
install_jev_bootstrap() {
    header "STEP 4e: Jev decision-layer bootstrap (§11.4.281(C))"
    if [ "$(arr_len CHANGED_JEV)" -eq 0 ]; then
        if jev__real_key_present; then
            info "jev-bootstrap: no Jev file changed, but a real decision key present - running the idempotent bootstrap (default-on wiring, standing order 2026-11-12)"
        else
            info "No Jev decision-layer changes — nothing to bootstrap."
            return 0
        fi
    fi
    # >>> helix-jev-bootstrap >>>
    local boot="${CONST_DIR}/scripts/jev/bootstrap.sh"
    if [ -f "${PROJECT_ROOT}/.jev/bootstrap.disabled" ]; then
        info "jev-bootstrap: SKIPPED — opt-out marker .jev/bootstrap.disabled present (logged per §11.4.281(C))"
        return 0
    fi
    if [ "${CONSTITUTION_JEV_HOOK:-on}" = "off" ]; then
        info "jev-bootstrap: SKIPPED — CONSTITUTION_JEV_HOOK=off (consumer emergency kill-switch, logged)"
        return 0
    fi
    if [ ! -f "$boot" ]; then
        warn "jev-bootstrap: scripts/jev/bootstrap.sh not present in this checkout — recorded as pending"
        WARNINGS+=("jev-bootstrap: scripts/jev/bootstrap.sh missing (pending)")
        # the marker goes where bootstrap.sh / jev-status.sh read it: <state dir>/bootstrap.pending, from the ONE resolver in
        # lib_decide.sh when this checkout has it; the inline fallback mirrors that default (r7 m7-5)
        local pdir
        pdir="$( (cd "$PROJECT_ROOT" 2>/dev/null; [ -f "${CONST_DIR}/scripts/jev/lib_decide.sh" ] && . "${CONST_DIR}/scripts/jev/lib_decide.sh" >/dev/null 2>&1 && jev_state_dir) 2>/dev/null )" || pdir=""
        [ -n "$pdir" ] || pdir="${JEV_STATE_DIR:-${JEV_HOME:-${HOME:-}}/.local/state/jev}"   # jev-path-ok: fallback when lib_decide.sh is absent
        mkdir -p "$pdir" 2>/dev/null && : >"$pdir/bootstrap.pending" 2>/dev/null || :
        return 0
    fi
    # bounded by timeout when it is installed. SIGTTIN/SIGTTOU are ignored first (in the subshell only): timeout runs
    # its command in a background process group of the terminal, and uutils timeout does not ignore the two signals
    # itself, so a child that touched the terminal would stop timeout too and the limit would never fire (measured,
    # docs/qa/installer_followups_2026_11_14/). GNU and uutils timeout reset both signals for bootstrap.sh.
    local tmo=""
    if command -v timeout >/dev/null 2>&1; then tmo="${JEV_HOOK_TIMEOUT:-900}"; fi
    local rc=0
    # cd to PROJECT_ROOT (the .jev/bootstrap.disabled opt-out marker is project-level; the bootstrap.pending stamp is state-level: <state dir>/bootstrap.pending, the file jev-status reads). Evidence is NOT written here: bootstrap.sh resolves it via lib_decide.sh (<state>/evidence unless JEV_EVIDENCE_DIR is set), independent of the cwd.
    (cd "$PROJECT_ROOT" || exit 1; if [ -n "$tmo" ]; then trap '' TTIN TTOU; exec timeout "$tmo" bash "$boot" --non-interactive --default-on; fi; exec bash "$boot" --non-interactive --default-on) || rc=$?
    if [ "$rc" -eq 0 ]; then
        info "jev-bootstrap: completed (non-interactive)"
    elif [ "$rc" -eq 5 ]; then
        warn "jev-bootstrap: rc 5 - decision endpoint(s) detected, not wired or not usable (see scripts/jev/jev-status.sh); NOT deferred"
        WARNINGS+=("jev-bootstrap: rc 5 detected, not wired / no usable endpoint")
    elif [ "$rc" -eq 3 ]; then
        warn "jev-bootstrap: operator action required (rc 3, e.g. diverged managed clone) — nothing overwritten; run it interactively"
        WARNINGS+=("jev-bootstrap: operator action required (rc 3)")
    else
        warn "jev-bootstrap: failed (rc $rc) — degrading to --defer (never breaks the pull)"
        if (cd "$PROJECT_ROOT" || exit 1; if [ -n "$tmo" ]; then trap '' TTIN TTOU; exec timeout "$tmo" bash "$boot" --defer; fi; exec bash "$boot" --defer); then
            WARNINGS+=("jev-bootstrap: failed (rc $rc), deferred — run /jev_bootstrap")
        else
            WARNINGS+=("jev-bootstrap: failed (rc $rc) even with --defer")
        fi
    fi
    # <<< helix-jev-bootstrap <<<
    return 0
}

# run_step <function> : run one step ISOLATED, with errexit ACTIVE inside it
# (re-review finding 1: calling the step as `"$fn" || rc=$?` disabled errexit
# for every command in the step, so a command failing mid-step passed silently
# and the summary said "completed successfully" — a false green).
#   * the step runs in a subshell under `set -e`: the FIRST failing command ends
#     the step; `exit` and an unset variable (`set -u`) end only the step;
#   * WARNINGS/ERRORS the step recorded come back through a private temp dir;
#   * a step ending non-zero is recorded as an ERROR (the hook then exits 1 and
#     the summary says "completed with errors"), and the NEXT step still runs.
#   What can still end the whole hook: a signal (e.g. SIGKILL/SIGTERM) — nothing
#   in-process can contain that.
# Test-only fault seams, honoured ONLY when POST_UPDATE_HOOK_TEST_MODE=1 (inert
# otherwise; scripts/hooks/test_label_sync_hooks.sh §20/§22):
#   POST_UPDATE_HOOK_FAULT_STEP=<fn>  the real step runs, then its status is forced to 97
#   POST_UPDATE_HOOK_FAULT_EXIT=<fn>  the step's subshell runs `exit 7` before the step
run_step() {
    local fn="$1" rc=0 st x
    st="$(mktemp -d "${TMPDIR:-/tmp}/post_update_step.XXXXXX")" \
        || { error "step $fn: cannot create a temp dir — step NOT run"; ERRORS+=("step $fn not run (no temp dir)"); return 0; }
    set +e
    (
        set -e
        WARNINGS=(); ERRORS=(); DEFECTS=()
        # shellcheck disable=SC2064
        trap "_ls_step_save '$st'" EXIT
        if [ "${POST_UPDATE_HOOK_TEST_MODE:-}" = 1 ] && [ "${POST_UPDATE_HOOK_FAULT_EXIT:-}" = "$fn" ]; then exit 7; fi
        "$fn"
    )
    rc=$?   # MUT:stepsubshell
    set -e
    while IFS= read -r -d '' x; do WARNINGS+=("$x"); done <"$st/w" 2>/dev/null || :
    while IFS= read -r -d '' x; do ERRORS+=("$x"); done <"$st/e" 2>/dev/null || :
    while IFS= read -r -d '' x; do DEFECTS+=("$x"); done <"$st/d" 2>/dev/null || :
    rm -rf -- "${st:?must be non-empty}"
    if [ "${POST_UPDATE_HOOK_TEST_MODE:-}" = 1 ] && [ "${POST_UPDATE_HOOK_FAULT_STEP:-}" = "$fn" ]; then rc=97; fi
    if [ "$rc" -ne 0 ]; then
        error "step $fn FAILED (exit $rc) — its first failing command ended it; recorded as an ERROR, the next step still runs"
        ERRORS+=("step $fn failed (exit $rc)")   # MUT:steperror
    fi
    return 0
}
# _ls_step_save <dir> : EXIT trap of a step subshell — hands the step's
# WARNINGS/ERRORS (NUL-separated) back to run_step.
_ls_step_save() {
    { [ ${#WARNINGS[@]} -eq 0 ] || printf '%s\0' "${WARNINGS[@]}"; } >"$1/w" 2>/dev/null || :
    { [ ${#ERRORS[@]} -eq 0 ] || printf '%s\0' "${ERRORS[@]}"; } >"$1/e" 2>/dev/null || :
    { [ ${#DEFECTS[@]} -eq 0 ] || printf '%s\0' "${DEFECTS[@]}"; } >"$1/d" 2>/dev/null || :
}

# ============================================================================
# STEP 5 — Validate scripts (chmod +x, syntax check)
# ============================================================================
validate_scripts() {
    header "STEP 5: Validating scripts (chmod +x, syntax)"

    # Collect all new/modified .sh files from ALL categories
    local all_scripts=()

    # Scripts from CHANGED_SCRIPTS
    for s in "${CHANGED_SCRIPTS[@]}"; do
        local full="${CONST_DIR}/scripts/${s}"
        [ -f "$full" ] && all_scripts+=("$full")
    done

    # Hook scripts
    for h in "${CHANGED_HOOKS[@]}"; do
        local full="${CONST_DIR}/scripts/hooks/${h}"
        [ -f "$full" ] && all_scripts+=("$full")
    done

    # Skill scripts (validate .sh files inside skill dirs)
    for sk in "${CHANGED_SKILLS[@]}"; do
        local skill_dir="${CONST_DIR}/skills/${sk}"
        if [ -d "$skill_dir" ]; then
            while IFS= read -r -d '' sh_file; do
                all_scripts+=("$sh_file")
            done < <(find "$skill_dir" -name '*.sh' -type f -print0 2>/dev/null)
        fi
    done

    # label-sync shell scripts (review-2 finding L: they were classified as
    # CHANGED_LABELSYNC and so skipped this syntax check). Only *.sh: the zsh /
    # fish integrations are not bash and are not checked with `bash -n`.
    for f in ${CHANGED_LABELSYNC[@]+"${CHANGED_LABELSYNC[@]}"}; do
        case "$f" in *.sh) [ -f "${CONST_DIR}/$f" ] && all_scripts+=("${CONST_DIR}/$f") ;; esac
    done

    # This script itself
    all_scripts+=("${SCRIPT_DIR}/post_update_hook.sh")

    if [ ${#all_scripts[@]} -eq 0 ]; then
        info "No scripts to validate."
        return 0
    fi

    # Deduplicate NUL-safely: a path may contain a newline (re-review 3 finding 8)
    local unique_scripts=()
    mapfile -d '' -t unique_scripts < <(printf '%s\0' "${all_scripts[@]}" | sort -zu)   # MUT:nuldedupe

    local validated=0
    for script in "${unique_scripts[@]}"; do
        # Never change the mode of a TRACKED file: the chmod would dirty the
        # consumer's submodule (" M file") and the next update would refuse with
        # "local changes". Tracked files keep the mode recorded in the index; an
        # untracked file (or a checkout that is not a repo) may be made executable.
        if git -C "$CONST_DIR" ls-files --error-unmatch -- "${script#"$CONST_DIR"/}" >/dev/null 2>&1; then   # MUT:chmodtracked
            [ -x "$script" ] || warn "tracked script is not executable (mode left unchanged): ${script#"$CONST_DIR"/}"
        else
            chmod +x "$script" 2>/dev/null || true
        fi

        # Bash syntax check (works for almost all our scripts)
        if bash -n "$script" 2>/dev/null; then
            validated=$((validated + 1))
        else
            local err_msg="SYNTAX ERROR in $script"
            error "$err_msg"
            ERRORS+=("$err_msg")

            # Attempt to get the exact error
            # diagnostics only: `bash -n` exits non-zero here by definition, which
            # under pipefail + errexit used to END this step after the FIRST
            # broken script (re-review 1) — the error is already recorded above.
            { bash -n "$script" 2>&1 || :; } | while IFS= read -r line; do   # MUT:validatecontinue
                error "  $line"
            done
        fi
    done

    info "Validated $validated/${#unique_scripts[@]} scripts (syntax OK)."

    # Optional: shellcheck if available
    if command -v shellcheck &>/dev/null; then
        info "Running shellcheck on scripts..."
        for script in "${unique_scripts[@]}"; do
            shellcheck -x -s bash "$script" 2>/dev/null || {
                warn "shellcheck warnings/errors in $script (non-blocking)"
            }
        done
    else
        warn "shellcheck not installed — skipping static analysis"
    fi
}

# ============================================================================
# STEP 5b — Hub-structure gates (§11.4.28(C) single source of truth, §11.4.277(B)) + §11.4.31 manifest gate
# ============================================================================
# Runs on EVERY pull, changed files or not: a nested own-org/constitution pin can arrive
# with a submodule bump that touches no skill/hook/script (§11.4.196(F) — a gate nobody
# invokes is configured, not in use). Verdicts are mapped honestly (§11.4.201):
#   0 PASS · 1 FAIL -> ERROR (hook exits non-zero) · 2 BLIND -> WARNING · 3 SKIP -> SKIP (never PASS).
validate_hub_structure() {
    header "STEP 5b: Hub-structure gates (one source of truth)"
    local gate tok rc groot
    # cm_helix_deps_manifest_present.sh (§11.4.31) is pointed at the CONSUMER project root: it walks the
    # root, <root>/submodules/* and <root>/constitution/submodules/*; the two hub gates inspect the hub itself.
    # cm_provisional_done_anchor_wired.sh (§11.4.290) inspects the hub's own canon, mirrors and skill, so it runs
    # against the hub too: a pull that delivers a half-wired §11.4.290 (missing mirror, back-pointer, index row)
    # is reported here instead of being discovered later. cm_repro_first_anchor_wired.sh (§11.4.292) inspects the hub's
    # canon, mirrors, item template and skills the same way, so it also runs against the hub; so does
    # cm_scope_and_image_noworse_anchor_wired.sh (§11.4.293), which inspects the hub's canon, mirrors and skill; so does
    # cm_state_fields_anchor_wired.sh (§11.4.294), which inspects the hub's canon, mirrors, item template and skills; and
    # cm_geo_substitute_anchor_wired.sh (§11.4.295), which inspects the hub's canon and mirrors; and
    # cm_github_issues_source_anchor_wired.sh (§11.4.296), which inspects the hub's canon, mirrors and generated rule files; and
    # cm_pr_delivery_anchor_wired.sh (§11.4.297), which inspects the hub's canon, mirrors and generated rule files, and
    # cm_pr_delivery_account_name_free.sh (§11.4.297(D)), which reads the consumer's reviewer accounts from
    # <hub>/config/delivery.conf and <hub>/../config/delivery.conf at run time and scans the hub's rule corpus for them (exit 3 SKIP when none is declared); and
    # cm_release_gate_anchor_wired.sh (§11.4.298), which inspects the hub's canon, mirrors and generated rule files; and
    # cm_agent_extension_surface_complete.sh (§11.4.228(A)(4)/(D), §11.4.280), which inventories the Pi extension
    # surface of THIS host — every entry of ~/.pi/agent/extensions classified (managed symlink vs declared external),
    # every registered Pi package declared, no two live implementations of one capability, and every capability cell
    # declared REACHABLE re-verified against the config the platform actually loads. Its exit 5 is PENDING (a recorded,
    # tracked debt with an operator removal outstanding) and is reported as such — never as a pass and never as SKIP; and
    # cm_full_suite_manifest_complete.sh (§11.4.40 runner manifest), which runs the hub's own
    # `scripts/run_full_suite.sh --verify-manifest` against the hub: a pulled main whose test files have no manifest rows
    # (the bd0036bd incident, and CON-086 before it) is reported here instead of at the next full-suite run.
    # cm_waiver_rostered_expiry_tracked.sh (§11.4.271) reads the CONSUMER's waiver register and refuses a
    # waiver whose authoriser is not rostered, whose authoriser is the producer, whose expiry is absent or
    # elapsed, or which names no tracked item; cm_firebase_review_cadence.sh (§11.4.47) runs the hub's own
    # review pass in `--mode check` to answer the consumer's freshness question and asserts that pass exists,
    # is complete and is behaviourally proven. Both SKIP with a closed reason code when the consumer has bound
    # nothing (this hub had no waiver register until 2027-01-01, when docs/operator_decisions/waivers/ was added; it has no Firebase project), and a SKIP is reported as SKIP — never
    # as a PASS.
    for gate in cm_hub_engine_no_ownorg_nesting.sh cm_llmctl_submodule_nonrecursive.sh cm_helix_deps_manifest_present.sh cm_provisional_done_anchor_wired.sh cm_repro_first_anchor_wired.sh cm_scope_and_image_noworse_anchor_wired.sh cm_state_fields_anchor_wired.sh cm_geo_substitute_anchor_wired.sh cm_github_issues_source_anchor_wired.sh cm_pr_delivery_anchor_wired.sh cm_pr_delivery_account_name_free.sh cm_release_gate_anchor_wired.sh cm_agent_extension_surface_complete.sh cm_full_suite_manifest_complete.sh cm_waiver_rostered_expiry_tracked.sh cm_firebase_review_cadence.sh; do
        groot="$CONST_DIR"
        case "$gate" in
            cm_hub_engine_no_ownorg_nesting.sh)   tok="CM-HUB-ENGINE-NO-OWNORG-NESTING" ;;
            cm_llmctl_submodule_nonrecursive.sh)  tok="CM-LLMCTL-SUBMODULE-NONRECURSIVE" ;;
            cm_helix_deps_manifest_present.sh)    tok="CM-HELIX-DEPS-MANIFEST-PRESENT"; groot="$PROJECT_ROOT" ;;
            cm_provisional_done_anchor_wired.sh)  tok="CM-PROVISIONAL-DONE-ANCHOR-WIRED" ;;
            cm_repro_first_anchor_wired.sh)       tok="CM-REPRO-FIRST-ANCHOR-WIRED" ;;
            cm_scope_and_image_noworse_anchor_wired.sh) tok="CM-SCOPE-AND-IMAGE-NOWORSE-ANCHOR-WIRED" ;;
            cm_state_fields_anchor_wired.sh)      tok="CM-STATE-FIELDS-ANCHOR-WIRED" ;;
            cm_geo_substitute_anchor_wired.sh)    tok="CM-GEO-SUBSTITUTE-ANCHOR-WIRED" ;;
            cm_github_issues_source_anchor_wired.sh) tok="CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED" ;;
            cm_pr_delivery_anchor_wired.sh)       tok="CM-PR-DELIVERY-ANCHOR-WIRED" ;;
            cm_pr_delivery_account_name_free.sh)  tok="CM-PR-DELIVERY-ACCOUNT-NAME-FREE" ;;
            cm_release_gate_anchor_wired.sh)      tok="CM-RELEASE-GATE-ANCHOR-WIRED" ;;
            cm_agent_extension_surface_complete.sh) tok="CM-AGENT-EXTENSION-SURFACE-COMPLETE" ;;
            cm_full_suite_manifest_complete.sh)   tok="CM-FULL-SUITE-MANIFEST-COMPLETE" ;;
            # Both inspect the CONSUMER project: its waiver register, its Firebase
            # binding and its review cadence are the project's facts, not the hub's.
            cm_waiver_rostered_expiry_tracked.sh) tok="CM-WAIVER-ROSTERED-EXPIRY-TRACKED"; groot="$PROJECT_ROOT" ;;
            cm_firebase_review_cadence.sh)        tok="CM-AF-FIREBASE-REVIEW-CADENCE"; groot="$PROJECT_ROOT" ;;
        esac
        if [ ! -f "$CONST_DIR/scripts/gates/$gate" ]; then
            warn "$tok: gate file missing ($gate) — BLIND"; WARNINGS+=("$tok: gate file missing (BLIND)"); continue
        fi
        rc=0; bash "$CONST_DIR/scripts/gates/$gate" --root "$groot" || rc=$?
        case "$rc" in
            0) info "$tok: PASS" ;;
            1) error "$tok: FAIL"; ERRORS+=("$tok: FAIL (see its output above)") ;;
            3) warn "$tok: SKIP (nothing inspected — not a PASS)"; WARNINGS+=("$tok: SKIP (nothing inspected)") ;;
            4) warn "$tok: SKIP/REFUSE (rc=4 — nothing enforced on this host, NOT a PASS)"; WARNINGS+=("$tok: SKIP/REFUSE (rc=4, not a PASS)") ;;
            5) warn "$tok: PENDING (recorded tracked debt, operator action outstanding — not a PASS)"; WARNINGS+=("$tok: PENDING (operator action owed)") ;;
            *) warn "$tok: BLIND (rc=$rc)"; WARNINGS+=("$tok: BLIND (rc=$rc)") ;;
        esac
    done
    return 0
}

# ============================================================================
# STEP 5c — Upstream sync check (read-only) of the whole project tree
# ============================================================================
# Runs on EVERY pull, changed files or not. scripts/sync/sync_all_upstreams.sh in CHECK mode only (it never
# fast-forwards, stages or commits from here): CONSTITUTION_SYNC_CHECK=offline (default: --check --no-fetch,
# no network, reports from the refs already present), fetch (--check: fetches every remote of the project and of
# every submodule), off (skipped). The verdict is printed; CURRENT / UPDATES-AVAILABLE / ATTENTION never change
# this hook's exit status (they describe the tree, not the propagation); BLIND and INCONCLUSIVE (the engine
# could not decide) are recorded as WARNINGS; LOCKED (another run holds the lock) is reported.
check_upstream_sync() {
    header "STEP 5c: Upstream sync check (scripts/sync/sync_all_upstreams.sh --check)"
    local m="${CONSTITUTION_SYNC_CHECK:-offline}" lib="$CONST_DIR/scripts/sync/sync_step_lib.sh"
    case "$m" in
        off) info "upstream sync check: off (CONSTITUTION_SYNC_CHECK=off)"; return 0 ;;
        offline|fetch) ;;
        *) warn "CONSTITUTION_SYNC_CHECK=$m is not offline|fetch|off: skipped"; WARNINGS+=("upstream sync check: unknown mode $m"); return 0 ;;
    esac
    if [ ! -f "$lib" ]; then info "upstream sync check: SKIP (this constitution has no scripts/sync/)"; return 0; fi
    # shellcheck source=sync/sync_step_lib.sh
    . "$lib"
    sync_step "$([ "$m" = fetch ] && echo check || echo offline)" "$PROJECT_ROOT" "$CONST_DIR/scripts/sync/sync_all_upstreams.sh" || :
    if [ "$SYNC_STEP_VERDICT" = BLIND ] || [ "$SYNC_STEP_VERDICT" = INCONCLUSIVE ] || [ "$SYNC_STEP_VERDICT" = INTERRUPTED ]; then
        warn "upstream sync check: $SYNC_STEP_VERDICT (exit $SYNC_STEP_RC)"; WARNINGS+=("upstream sync check: $SYNC_STEP_VERDICT (exit $SYNC_STEP_RC)")
    else
        info "upstream sync check: $SYNC_STEP_VERDICT"
    fi
    return 0
}

# ============================================================================
# STEP 5d — "Ask DeepWiki" badge sync (scripts/deepwiki/deepwiki.sh sync)
# ============================================================================
# Runs on EVERY pull, changed files or not, so a consumer that never had the
# badge learns about it on its next pull (the same rule as 5b, 5c and 4f).
#
# The engine lives in THIS constitution checkout and is invoked BY REFERENCE
# (§11.4.28 / §11.4.177); the consumer supplies only data (its remotes/
# upstreams recipes, optionally config/deepwiki_badge.conf).
#
# NEVER FAILS THE HOOK. The engine's `sync` exits 0 on EVERY verdict (PASS /
# SKIP / CANNOT-DETERMINE / DEFERRED / DRY-RUN — see scripts/deepwiki/
# deepwiki.py), the call below keeps `|| rc=$?`, and this function always
# returns 0, so an unreachable third party can never break a consumer's
# constitution pull (§11.4.201(1): a false refusal is as wrong as a missed
# defect). Every outcome is printed as its verdict line; an unexpected non-zero
# exit, and a CANNOT-DETERMINE while `apply` was asked for, are recorded as
# WARNINGS — never as ERRORS, so the hook's exit status is untouched.
#
# DEFAULT IS OFFLINE, NO NETWORK — the same default as STEP 5c's
# CONSTITUTION_SYNC_CHECK=offline: a constitution pull must never make an
# unsolicited request to a third-party service, and the badge is a write into
# the consumer's README, a reviewed document. Modes (env DEEPWIKI_BADGE_SYNC):
#   offline (default) | dry-run (probe the index, write nothing) |
#   apply (write the badge after a VERIFIED positive) | off (skip, engine not run)
# An unknown value is treated as offline — never as apply — with a WARNING.
# A missing engine (an older constitution revision) is an honest SKIP.
sync_deepwiki_badge() {
    header "STEP 5d: DeepWiki badge sync (scripts/deepwiki/deepwiki.sh sync)"

    local m="${DEEPWIKI_BADGE_SYNC:-offline}" engine="$CONST_DIR/scripts/deepwiki/deepwiki.sh"
    case "$m" in
        off) info "deepwiki badge: off (DEEPWIKI_BADGE_SYNC=off) — the engine was not run."; return 0 ;;
        offline|dry-run|apply) ;;
        *)   warn "DEEPWIKI_BADGE_SYNC='$m' is not offline|dry-run|apply|off — treating it as offline (no network, no write)."
             WARNINGS+=("deepwiki badge: unknown mode '$m' treated as offline")
             m="offline" ;;
    esac

    if [ ! -f "$engine" ]; then
        info "deepwiki badge: SKIP (this constitution revision has no scripts/deepwiki/deepwiki.sh) — nothing to run."
        return 0
    fi

    local -a args=(sync --root "$PROJECT_ROOT")
    case "$m" in
        offline) args+=(--offline) ;;
        dry-run) args+=(--dry-run) ;;
    esac

    info "Running: scripts/deepwiki/deepwiki.sh ${args[*]}  (mode: $m)"
    local out="" rc=0 l verdict="" reason=""
    out="$(bash "$engine" "${args[@]}" 2>&1)" || rc=$?
    while IFS= read -r l; do
        [ -n "$l" ] || continue
        info "  $l"
        case "$l" in DEEPWIKI_SYNC\ verdict=*) verdict="${l#*verdict=}"; verdict="${verdict%% *}" ;; esac
        case "$l" in DEEPWIKI_SYNC\ verdict=*reason=*) reason="${l#*reason=}"; reason="${reason%% *}" ;; esac
    done < <(printf '%s\n' "$out")

    case "$rc:$verdict" in
        0:PASS)     info "  -> the README badge is present and correct for $PROJECT_ROOT (see the verdict line above)." ;;
        0:DRY-RUN)  info "  -> dry run: the README would have been updated; nothing was written (DEEPWIKI_BADGE_SYNC=apply writes)." ;;
        0:SKIP)
            info "  -> SKIP (reason=${reason:-?}) — nothing was written."
            if [ "$m" = offline ]; then
                info "  -> this is the DEFAULT mode: no network call and no write. Set DEEPWIKI_BADGE_SYNC=apply to keep the badge, or dry-run to probe the index without writing."
            fi ;;
        0:DEFERRED) info "  -> DEFERRED (reason=${reason:-?}) — another run holds the lock for this root." ;;
        0:CANNOT-DETERMINE)
            if [ "$m" = apply ]; then
                warn "  -> CANNOT-DETERMINE (reason=${reason:-?}): the index could not be verified, so no badge was written."
                WARNINGS+=("deepwiki badge: CANNOT-DETERMINE (${reason:-?}) — no badge written")
            else
                info "  -> CANNOT-DETERMINE (reason=${reason:-?}): the index could not be verified; no badge asserted."
            fi ;;
        *)          warn "  -> the engine exited $rc with verdict '${verdict:-none}' — the badge state is unchanged."
                    WARNINGS+=("deepwiki badge: engine exit $rc (verdict ${verdict:-none})") ;;
    esac
    return 0
}

# ============================================================================
# STEP 5e — §11.4.32 post-constitution-pull validation sweep
# ============================================================================
# The mandate: "Whenever a consuming project's constitution submodule is fetched +
# pulled with ANY content change, the consuming project MUST execute a full-project
# + recursive-submodule validation sweep BEFORE the new constitution HEAD is treated
# as canonical." This hook IS the pull-time seam, so it is where the sweep runs.
#
# Verdict mapping is the sweep's own, honoured verbatim (§11.4.201):
#   0 PASS          -> info
#   1 FAIL          -> ERROR (the new HEAD is NOT canonical until these are fixed;
#                      §11.4.32(4) says each FAIL populates the tracker as
#                      Status Reopened / Type Bug)
#   2 BLIND         -> ERROR as well: an undecidable sweep is never a pass, and a
#                      blind enforcement engine is the defect §11.4.32 exists for.
#   4 PARTIAL-SKIP  -> WARNING (a topology-absent skip is a partial sweep, not a PASS)
#
# Cost control, stated honestly rather than hidden:
#   CONSTITUTION_RULES_SWEEP=full        (default) every declared check, including
#                                        the covenant-cascade family (~8 min on the
#                                        hub's own tree: 113 gates).
#   CONSTITUTION_RULES_SWEEP=rules-only  the four built-in CONST audits + the
#                                        CONST-051(C) gate (~35 s). Reported as an
#                                        explicitly PARTIAL sweep — never a §11.4.32
#                                        PASS, because the cascade family did not run.
#   CONSTITUTION_RULES_SWEEP=off         explicit opt-out, WARNed on every pull.
# An artifact is written to <const dir>/.constitution-rules-sweep.json when the
# directory is writable, so a verdict can be attached to a tracker item.
# The old commit of the update range, ONLY when STEP 1's own validation of CONSTITUTION_UPDATE_OLD_REF/NEW_REF holds (both full
# object ids, both real commits of this submodule); empty otherwise. The sweep forwards it as --pre-update-ref to the rows that
# declare it (CM-HOST-LIMITS-DERIVED): in a consumer `git submodule update` HEAD is the trunk and there is no ORIG_HEAD, so
# without it that gate would compare the tree with itself (BLIND). The gate itself never reads the environment variable.
update_range_old_ref() {
    local o="${CONSTITUTION_UPDATE_OLD_REF:-}" n="${CONSTITUTION_UPDATE_NEW_REF:-}"
    [[ "$o" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ && "$n" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 0
    git -C "$CONST_DIR" cat-file -e "${o}^{commit}" 2>/dev/null || return 0
    git -C "$CONST_DIR" cat-file -e "${n}^{commit}" 2>/dev/null || return 0
    printf '%s' "$o"
}
validate_constitution_rules() {
    header "STEP 5e: Constitution-rules sweep (§11.4.32)"
    local sweep="$CONST_DIR/scripts/verify-all-constitution-rules.sh"
    local mode="${CONSTITUTION_RULES_SWEEP:-full}"
    local out="" rc=0 line
    case "$mode" in
        off)
            warn "§11.4.32 sweep DISABLED via CONSTITUTION_RULES_SWEEP=off — the constitution HEAD is NOT validated (never a PASS)"
            WARNINGS+=("§11.4.32 sweep: disabled by CONSTITUTION_RULES_SWEEP=off (HEAD unvalidated)")
            return 0 ;;
        full|rules-only) ;;
        *)
            warn "CONSTITUTION_RULES_SWEEP=$mode is not one of full|rules-only|off — running the FULL sweep"
            mode="full" ;;
    esac
    if [ ! -f "$sweep" ]; then
        # The engine is missing: that is the CON-671 state this step was added to end.
        error "§11.4.32 sweep NOT FOUND at $sweep — the enforcement engine is absent (BLIND)"
        ERRORS+=("§11.4.32 sweep: scripts/verify-all-constitution-rules.sh missing (BLIND)")
        return 0
    fi
    local -a args=(--root "$CONST_DIR" --json-out "$CONST_DIR/.constitution-rules-sweep.json")
    local pre_ref; pre_ref="$(update_range_old_ref)"
    [ -z "$pre_ref" ] || args+=(--pre-update-ref "$pre_ref")
    if [ "$mode" = "rules-only" ]; then
        args+=(--only CONST-051C-nested-own-org,CONST-053-gitignore,CONST-052-case,CONST-050A-mock-from-production,CONST-035-anti-bluff-smoke)
    fi
    out="$(bash "$sweep" "${args[@]}" 2>&1)" || rc=$?
    while IFS= read -r line; do
        case "$line" in
            SWEEP\|*|SWEEP-RESULT\|*|FAIL:\ *|NOT-CHECKED\ *|AUDIT\|*|NOTE\ *|STORE-WRITE-FAILED\|*) info "  $line" ;;
            '') ;;
        esac
    done <<< "$out"
    local counts
    counts="$(printf '%s\n' "$out" | grep -E '^SWEEP-RESULT\|' | tail -1)"
    case "$rc" in
        0)
            if [ "$mode" = "rules-only" ]; then
                info "§11.4.32 sweep: PASS on the rules-only subset — PARTIAL (the covenant-cascade family did not run; not a full §11.4.32 PASS)"
                WARNINGS+=("§11.4.32 sweep: rules-only PARTIAL PASS (cascade family not run)")
            else
                info "§11.4.32 sweep: PASS — every declared check ran and passed (${counts#SWEEP-RESULT|})"
            fi ;;
        1)
            error "§11.4.32 sweep: FAIL — a rule gate reports a violation or a check exceeded its timeout (TIMEOUT). Per §11.4.32(4) each FAIL is a Reopened/Bug item, and the new HEAD MUST NOT be treated as canonical until resolved."
            ERRORS+=("§11.4.32 sweep: FAIL (${counts#SWEEP-RESULT|}) — see the FAIL: lines above") ;;
        2)
            error "§11.4.32 sweep: BLIND — a check could not be decided, so nothing is proven (${counts#SWEEP-RESULT|})"
            ERRORS+=("§11.4.32 sweep: BLIND — the enforcement engine could not decide; never a pass") ;;
        4)
            warn "§11.4.32 sweep: PARTIAL-SKIP — ${counts#SWEEP-RESULT|} (topology absent, nothing inspected; never a PASS)"
            WARNINGS+=("§11.4.32 sweep: PARTIAL-SKIP (${counts#SWEEP-RESULT|})") ;;
        *)
            error "§11.4.32 sweep: unusable exit $rc — the enforcement engine did not produce a verdict (never a pass)"
            ERRORS+=("§11.4.32 sweep: exit $rc with no verdict") ;;
    esac
    return 0
}

# ============================================================================
# STEP 6 — Report summary
# ============================================================================
report_summary() {
    header "SUMMARY"

    echo ""
    echo -e "  ${CYAN}Skills installed:${NC}   ${#CHANGED_SKILLS[@]}"
    for s in "${CHANGED_SKILLS[@]}"; do
        echo "    - $s"
    done

    echo ""
    echo -e "  ${CYAN}MCP configs merged:${NC} ${#CHANGED_MCP[@]}"
    for m in "${CHANGED_MCP[@]}"; do
        echo "    - $m"
    done

    echo ""
    echo -e "  ${CYAN}Hooks installed:${NC}    ${#CHANGED_HOOKS[@]}"
    for h in "${CHANGED_HOOKS[@]}"; do
        echo "    - $h"
    done

    echo ""
    echo -e "  ${CYAN}Scripts validated:${NC}  ${#CHANGED_SCRIPTS[@]}"

    if [ ${#WARNINGS[@]} -gt 0 ]; then
        echo ""
        echo -e "  ${YELLOW}Warnings (${#WARNINGS[@]}):${NC}"
        for w in "${WARNINGS[@]}"; do
            echo "    - $w"
        done
    fi

    if [ ${#DEFECTS[@]} -gt 0 ]; then
        echo ""
        echo -e "  ${RED}Defects (${#DEFECTS[@]}) — wiring this repository is responsible for did NOT happen:${NC}"
        for d in "${DEFECTS[@]}"; do
            echo "    - $d"
        done
    fi

    if [ ${#ERRORS[@]} -gt 0 ]; then
        echo ""
        echo -e "  ${RED}Errors (${#ERRORS[@]}):${NC}"
        for e in "${ERRORS[@]}"; do
            echo "    - $e"
        done
        echo ""
        echo -e "  ${RED}Post-update hook completed with errors.${NC}"
        return 1
    fi

    if [ ${#DEFECTS[@]} -gt 0 ]; then
        # §11.4.201: a guard that cannot fail is decoration. The wiring did not
        # happen, so the hook must not claim success — but every later step DID
        # run (that part of the design was correct and is kept).
        echo ""
        echo -e "  ${RED}Post-update hook completed with agent-wiring DEFECTS (exit $EXIT_DEFECT).${NC}"
        return "$EXIT_DEFECT"
    fi

    echo ""
    echo -e "  ${GREEN}Post-update hook completed successfully.${NC}"
    return 0
}

# ============================================================================
# Installed-hook drift hint (never fails): the hooks setup.sh installed are
# COPIES. STEP 4 above refreshes a project git hook (e.g. post-merge) ONLY when
# its source changed in the update range, and only into a non-shared hooks dir;
# it NEVER refreshes the submodule consumer (constitution-submodule-post-checkout
# is not a git hook name; only setup.sh installs it). This hint runs BEFORE the
# steps, so it reports the drift as found when this hook started: when the
# installed submodule consumer (post-checkout) or the project post-merge
# differs from its source in this checkout, it prints ONE line telling the user
# to re-run setup.sh.
# ============================================================================
hint_installed_hook_drift() {
    local hd inst src drift=""
    hd="$(git -C "$CONST_DIR" rev-parse --path-format=absolute --git-path hooks 2>/dev/null)" || hd=""
    inst="$hd/post-checkout"; src="$CONST_DIR/scripts/hooks/constitution-submodule-post-checkout"
    if [ -n "$hd" ] && [ -f "$src" ] && [ -f "$inst" ] && \
       grep -q 'constitution-pending-update-consumer' "$inst" 2>/dev/null && ! cmp -s "$inst" "$src"; then
        drift="submodule post-checkout ($inst)"
    fi
    hd="$(git -C "$PROJECT_ROOT" rev-parse --path-format=absolute --git-path hooks 2>/dev/null)" || hd=""
    inst="$hd/post-merge"; src="$CONST_DIR/scripts/hooks/post-merge"
    if [ -n "$hd" ] && [ -f "$src" ] && [ -f "$inst" ] && \
       grep -q 'constitution auto-propagation after a merge' "$inst" 2>/dev/null && ! cmp -s "$inst" "$src"; then
        drift="${drift:+$drift and }project post-merge ($inst)"
    fi
    if [ -n "$drift" ]; then
        info "hint: the installed $drift differs from this constitution checkout; re-run setup.sh to refresh it (setup.sh --check-only shows the hashes)."
    fi
    return 0
}

# ============================================================================
# Main
# ============================================================================
# >>> SD_PDFTOTEXT_PROBE v2 (byte-identical in every copy: scripts/lib/setup_dependencies.sh, scripts/post_update_hook.sh,
# scripts/setup.sh, scripts/install_constitution.sh; tests/deps/test_pdftotext_setup_dependency.sh compares their sha256)
# sd_pdftotext_usable: exit 0 only when `pdftotext` is an executable regular file on PATH that EXTRACTS a per-run random
# token from a tiny embedded PDF within SD_PROBE_TIMEOUT seconds (positive number, default 10). Nothing else counts: a stub
# that prints nothing, prints another text, exits non-zero, crashes, hangs, or only answers `-v` is absent (§11.4.201(11),
# §11.4.289). Exit 1 = the tool is absent/unusable; exit 2 = the CHECK could not run (invalid SD_PROBE_TIMEOUT, no usable
# temporary directory; the cause is in SD_PROBE_WHY), which is a problem of the host environment, never of the tool.
# Only its own temporary directory is written (and removed on every path). A timeout kills the probe's own child and, on the
# no-`timeout` branch, the child's whole process group (never a group id <= 1).
sd_pdftotext_usable() {
    local pt tmp tok body pdf o rc=0 t="${SD_PROBE_TIMEOUT:-10}" tm lim pid w
    SD_PROBE_WHY=""
    pt="$(type -P -- pdftotext 2>/dev/null)" || return 1
    { [ -n "$pt" ] && [ -f "$pt" ] && [ -x "$pt" ]; } || return 1
    case "$t" in ''|*[!0-9.]*|*.*.*|.|*.) lim="" ;; *) lim="$(awk -v t="$t" 'BEGIN { if (t + 0 > 0) printf "%d", t * 5 + 0.999 }' 2>/dev/null)" ;; esac
    if [ -z "$lim" ] || [ "$lim" -lt 1 ] 2>/dev/null; then
        SD_PROBE_WHY="SD_PROBE_TIMEOUT='$t' is not a positive number of seconds (0 would disable the time bound)"; return 2
    fi
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/sdprobe.XXXXXX" 2>/dev/null)" && [ -d "$tmp" ] \
        || { SD_PROBE_WHY="cannot create a temporary directory under '${TMPDIR:-/tmp}' (TMPDIR missing or not writable)"; return 2; }
    tok="HLX${RANDOM}${RANDOM}${RANDOM}X$$"
    body="BT /F1 12 Tf 72 700 Td ($tok) Tj ET"
    pdf="$tmp/p.pdf"; o="$tmp/o.txt"
    printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 612 792]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n4 0 obj<</Length %d>>stream\n%s\nendstream\nendobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n' "${#body}" "$body" > "$pdf" 2>/dev/null \
        || { SD_PROBE_WHY="cannot write the test PDF under '$tmp'"; rm -f -- "${pdf:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null; return 2; }
    if [ "$rc" = 0 ]; then
        tm="$(type -P -- timeout 2>/dev/null)" || tm="$(type -P -- gtimeout 2>/dev/null)" || tm=""
        if [ -n "$tm" ]; then
            { "$tm" -k 1 "$t" "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null; } 2>/dev/null || rc=$?
        else
            # no timeout/gtimeout: poll in a job-control subshell so the child leads its own process group
            ( set -m; "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null & pid=$!
              w=0; while kill -0 "$pid" 2>/dev/null && [ "$w" -lt "$lim" ]; do sleep 0.2; w=$((w + 1)); done
              if kill -0 "$pid" 2>/dev/null; then
                  if [ "$pid" -gt 1 ]; then kill -9 -- "-$pid" 2>/dev/null || kill -9 "$pid" 2>/dev/null; fi
                  wait "$pid" 2>/dev/null; exit 124
              fi
              wait "$pid"; w=$?; exit "$w" ) 2>/dev/null || rc=$?
        fi
    fi
    if [ "$rc" = 0 ]; then grep -qF -- "$tok" "$o" 2>/dev/null || rc=1; fi
    rm -f -- "${pdf:?}" "${o:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null
    [ "$rc" = 0 ]
}
# <<< SD_PDFTOTEXT_PROBE v2

# Setup-dependency preflight. Recorded operator decision (2026-12-18, memory project_operator_decisions_2026_12_18.md):
# poppler's pdftotext is a hard setup dependency, an ERROR on pull; pdftotext stays setup-only and the exported-doc
# gate is NOT registered in the sweep before v74. This preflight runs FIRST, before any step can write, and stops the hook
# (exit 1) with the per-distro install line; there is no skip-as-pass class. The two declared sweep modes
# CONSTITUTION_RULES_SWEEP=rules-only|off do not check it, and in them its absence is not reported: that is this
# implementation's reading (no step of those two modes reads a PDF), NOT a recorded operator decision, and it is open
# for the operator to confirm or reverse (tracked item: see docs/guides/setup_script.md, "Open decisions").
require_setup_dependencies() {
    case "${CONSTITUTION_RULES_SWEEP:-full}" in rules-only|off) return 0 ;; esac
    if [ -f "$SCRIPT_DIR/lib/setup_dependencies.sh" ]; then
        # shellcheck source=lib/setup_dependencies.sh
        . "$SCRIPT_DIR/lib/setup_dependencies.sh"
        sd_require_pdftotext
    else
        # Lone copy of this file (no scripts/lib next to it): the byte-identical probe above, the same stop, the same six lines.
        local prc=0
        sd_pdftotext_usable || prc=$?
        [ "$prc" = 0 ] && return 0
        if [ "$prc" = 2 ]; then
            {
                echo "ERROR: the setup dependency check for 'pdftotext' (poppler) could not run: ${SD_PROBE_WHY:-unknown cause}."
                echo "  This is a problem of this host's environment, not of the tool: fix it and re-run. Nothing was written."
            } >&2
            return 3
        fi
        {
            echo "ERROR: 'pdftotext' (poppler) is a setup dependency of the constitution and was not found on PATH, or it did not extract text from a test PDF."
            echo "  The document-export validation (§11.4.168) reads PDF exports with it; nothing was written."
            echo "  Install the package that provides it, then re-run:"
            echo "  Debian / Ubuntu : sudo apt-get install poppler-utils"
            echo "  Fedora / RHEL   : sudo dnf install poppler-utils"
            echo "  Arch            : sudo pacman -S poppler"
            echo "  openSUSE        : sudo zypper install poppler-tools"
            echo "  Alpine          : sudo apk add poppler-utils"
            echo "  macOS (Homebrew): brew install poppler"
        } >&2
        return 3
    fi
}

main() {
    require_setup_dependencies || { error "setup dependency missing — the post-update hook stopped before any step ran"; exit 1; }
    echo ""
    echo -e "${CYAN}=================================================${NC}"
    echo -e "${CYAN}  Constitution Post-Update Auto-Propagation${NC}"
    echo -e "${CYAN}=================================================${NC}"
    echo ""
    info "Constitution dir:  $CONST_DIR"
    info "Project root:      $PROJECT_ROOT"
    info "Script dir:        $SCRIPT_DIR"

    hint_installed_hook_drift
    detect_changes
    run_step validate_hub_structure   # 5b: every pull, changed files or not; isolated like steps 2-5
    run_step validate_constitution_rules # 5e: §11.4.32 post-pull sweep (CONSTITUTION_RULES_SWEEP=full|rules-only|off)
    run_step check_upstream_sync      # 5c: every pull; read-only --check of the whole tree (CONSTITUTION_SYNC_CHECK)
    run_step sync_deepwiki_badge      # 5d: every pull; README badge sync (DEEPWIKI_BADGE_SYNC, offline by default)

    # §11.4.182 / §11.4.231(F): always (idempotent), independent of what changed.
    run_step install_agent_label_defs

    if [ "$(arr_len CHANGED_SKILLS)" -eq 0 ] && \
       [ "$(arr_len CHANGED_MCP)" -eq 0 ] && \
       [ "$(arr_len CHANGED_HOOKS)" -eq 0 ] && \
       [ "$(arr_len CHANGED_SCRIPTS)" -eq 0 ] && \
       [ "$(arr_len CHANGED_ACTIONS)" -eq 0 ] && \
       [ "$(arr_len CHANGED_LABELSYNC)" -eq 0 ] && \
       [ "$(arr_len CHANGED_JEV)" -eq 0 ] && \
       [ "$STALE_JEV_MCP" -eq 0 ]; then
        info "No relevant changes detected. Nothing to propagate."
        # default-on (standing order 2026-11-12): a real decision key keeps STEP 4e running on every pull
        if jev__real_key_present; then run_step install_jev_bootstrap; fi
        # STEP 4g runs even on a no-change pull: a platform may have been installed
        # on this host SINCE the last pull, and the wiring is idempotent.
        run_step install_agent_extensions
        run_step check_consumer_mode
        if [ "$(arr_len ERRORS)" -gt 0 ] || [ "$(arr_len DEFECTS)" -gt 0 ]; then
            report_summary
            return $?
        fi
        return 0
    fi

    run_step install_skills
    run_step repair_stale_jev_mcp
    run_step install_mcp_configs
    run_step install_hooks
    run_step install_action_plugins
    run_step install_label_sync
    run_step install_label_sync_adapters
    run_step install_agent_extensions
    run_step check_consumer_mode
    run_step install_jev_bootstrap
    run_step validate_scripts
    report_summary
}

main "$@"
