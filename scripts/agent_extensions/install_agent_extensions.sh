#!/usr/bin/env bash
# scripts/agent_extensions/install_agent_extensions.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The ONE idempotent seam that makes this repository's extensions REACHABLE to
#   every CLI coding agent installed on the host (§11.4.228(D) auto-wiring,
#   §11.4.272 on-demand activation, §11.4.164 pull-time propagation).
#
#   It closes the exact gap §11.4.228's own EXTENSION text records: extensions
#   that exist in the source tree but were never wired into ANY platform
#   (source-present, runtime-absent — the §11.4.108 gap). What it does:
#
#     1. DETECT the agent platforms that really exist on this host, from their
#        own configuration directories and CLIs — never from a hardcoded list.
#        The detection table is DATA: scripts/agent_extensions/platforms.tsv.
#        Three INDEPENDENT mechanism axes are wired per platform, because a
#        platform can support any subset: SKILLS (a SKILL.md directory), MCP
#        CONFIG (a server entry in the platform's own config file),
#        INSTRUCTIONS (a marked block in the platform's instruction file) and
#        HOOKS (a PreToolUse guard entry in the platform's settings file).
#        Every axis is DATA-driven: platforms.tsv, extensions.tsv, hooks.tsv
#        and guard_hooks.tsv.
#     2. PLAN a link per (extension × detected platform) from a SINGLE canonical
#        source in this repository — a SYMLINK by reference, never a divergent
#        copy (§11.4.228(B)(2) / §11.4.28 / §11.4.177).
#     3. APPLY, or plan only (--dry-run), or do nothing at all (--off).
#     3b. ASSERT the DECLARED Pi package set (§11.4.304) by DELEGATING to
#        install_pi_required_packages.sh. The Pi `packages` array in
#        <home>/.pi/agent/settings.json is owned by the pi CLI, so this installer
#        never edits it (the "no config files" invariant stays true); the
#        delegated engine installs what is missing and re-verifies BOTH surfaces
#        (settings.json AND `pi list`). A missing package degrades SILENTLY — the
#        named instance is the working spinner (~40% of a core, session looks
#        STUCK) — so it is asserted on every pass. Report-only here: a skip is a
#        recorded SKIP (§11.4.3), never a failure of this installer.
#     4. SELF-VALIDATE every link it created or found (§11.4.200 verify-after-
#        write): the link resolves, its target exists, and a skill link still
#        carries SKILL.md. A link that does not verify is reported FAILED — the
#        installer never reports a success it did not observe.
#
#   It creates/updates SYMLINKS inside extension directories, and it REFUSES to
#   replace a real directory or file that it did not create. Config-file seams
#   are DELEGATED to their existing single owner and never duplicated
#   (§11.4.177 extend-don't-reimplement): Claude Code's plugin marketplace, the
#   MCP registrations (agent_ext_mcp_config.py) and — the hooks axis — the
#   PreToolUse guard entries, merged by agent_ext_hooks_config.py.
#
#   THE HOOKS AXIS is the fix for a MEASURED defect (§11.4.287): this repository
#   SHIPPED six PreToolUse guards (destructive-path, forbidden-command, …) and
#   registered them NOWHERE, so a consumer with no settings file had zero
#   protection. wire_hooks() registers them for every platform whose hook
#   mechanism this repository has VERIFIED (hooks.tsv carries the verdict per
#   platform: SUPPORTED / UNVERIFIED / UNSUPPORTED) and, before reporting
#   success, RUNS the registered command with a probe payload and observes the
#   refusal. A guard whose block cannot be observed is reported `unsupported`
#   with the reason — never written as a block that looks like protection.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/agent_extensions/install_agent_extensions.sh [OPTIONS]
#     --project-root DIR   project whose project-scope extension dirs are wired
#                          (default: $PROJECT_ROOT, else the git top level of
#                          $PWD, else $PWD)
#     --scope project|user which scope to wire (default: project — nothing is
#                          written into the operator's HOME unless user scope is
#                          asked for explicitly)
#     --home DIR           resolve EVERY home-relative path under DIR and ignore
#                          $HOME/XDG_*/the CLIs — the TEST mode: a run with
#                          --home can never touch the real home
#     --dry-run            plan and report; write nothing
#     --no-mcp             skip the MCP axis (register no server)
#     --no-instructions    skip the instruction axis (append no marked block)
#     --no-hooks           skip the HOOKS axis (register no PreToolUse guard)
#     --guards WHICH       which guards the hooks axis registers: `default`
#                          (guard_hooks.tsv rows marked `on`; the default),
#                          `all` (every declared guard), `none`, or a comma list
#                          of guard ids. A guard with no verification probe in
#                          guard_hooks.tsv is REFUSED with that reason even
#                          under `all` — an unobservable block is not written.
#     --only AXES          comma list of axes to wire: skills,mcp,instructions,hooks
#     --off                do nothing at all (exit 0). Also via
#                          HELIX_AGENT_EXTENSIONS=off — the setup/post-update
#                          opt-out
#     --list               print the platform detection table and exit 0
#     --status             report the WIRED state of every axis + the CodeGraph /
#                          Lumen / SpecKit readiness of --project-root, then exit 0.
#                          Read-only: writes nothing. Presence only — the real
#                          verification is lumen_verify.sh and
#                          scripts/extensions/probe_bridge_layers.sh, which this
#                          mode NAMES rather than impersonates.
#     --platforms auto|a,b only these platforms (default: auto = detected)
#     --platforms auto|a,b only these platforms (default: auto = detected).
#                          An EXPLICIT list is the caller's declared intent and
#                          is wired even when detection of that platform is
#                          inconclusive (the delegating installer
#                          scripts/install_cli_agent_plugins.sh relies on this).
#     --only-ext ID        wire just this one declared extension id
#                          (scripts/install_cli_agent_plugins.sh --skill) 
#     --non-interactive    consent already given; never prompt
#     --yes                alias of --non-interactive
#     --json               machine-readable report on stdout
#     --quiet              suppress the human summary (RESULT lines stay)
#     -h|--help            this usage
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   scripts/agent_extensions/platforms.tsv   platform detection + wiring dirs
#                                            (override: HELIX_AGENT_PLATFORMS_FILE)
#   scripts/agent_extensions/extensions.tsv  per-extension compatibility
#                                            declaration
#                                            (override: HELIX_AGENT_EXTENSIONS_FILE)
#   scripts/agent_extensions/hooks.tsv       per-platform HOOK mechanism + its
#                                            verification verdict
#                                            (override: HELIX_AGENT_HOOKS_FILE)
#   scripts/agent_extensions/guard_hooks.tsv WHICH guards to register, with the
#                                            probe each one must refuse
#                                            (override: HELIX_GUARD_HOOKS_FILE)
#   scripts/agent_extensions/agent_ext_hooks_config.py  the hook-entry merge
#                                            helper (the single owner of the
#                                            hooks.<event> entries it writes)
#   scripts/agent_extensions/agent_ext_mcp_config.py  the MCP merge helper
#   scripts/codegraph/codegraph_mcp_serve.sh the read-only MCP server the entries
#                                            launch (never `codegraph serve` raw)
#   skills/*/SKILL.md, plugins/pi-constitution/pi-constitution.ts   sources
#   python3 (only for --json; absent => a WARN and TSV output, never a fake)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout, one line per decision (machine-parseable, TAB separated):
#     RESULT<TAB><platform><TAB><extension><TAB><status><TAB><detail>
#       status = installed | already-present | relinked | would-install |
#                would-relink | unsupported | detection-unsupported |
#                delegated | skipped | failed
#     SUMMARY<TAB>detected=<n> <TAB>installed=.. already=.. relinked=..
#             unsupported=.. failed=..
#   --json replaces both with one JSON array of the same records.
#   Symlinks under <scope>/<platform extension dir> when --apply (default).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS — every planned link is present and verified (a no-op second run
#      stays 0), or --off / --list asked for no wiring
#   1  FAIL — at least one link failed to write or failed to verify, or a target
#      exists that this installer did not create (a CONFLICT it will not clobber)
#   2  usage error, unreadable data file, or NO TTY and no --non-interactive
#      (refuses immediately — it never waits for input that cannot arrive)
#   4  BLIND — no agent platform was detected: nothing was wired, and every
#      declared platform is reported detection-unsupported (never a PASS)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates extension directories (mkdir -p) and SYMLINKS. Never copies, never
#   edits a config file, never removes anything, never touches the network.
#   Writes nothing at all under --dry-run / --off / --list.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, coreutils (readlink, ln, mv), git (optional, project-root
#   discovery), python3 (optional, --json).
#
# ── THIS SCRIPT IS THE SINGLE LINK AUTHORITY (§11.4.227 / CON-655 SC-01) ────
#   Exactly ONE script in this repository writes agent-extension symlinks:
#   this one. Every entry point — scripts/setup.sh, scripts/update.sh and
#   scripts/post_update_hook.sh — ends up here, and the other CLI-agent
#   installer (scripts/install_cli_agent_plugins.sh) DELEGATES its
#   .claude/skills wiring to this script instead of writing the same
#   destinations itself.
#
#   Why the rule exists (forensic, CON-655 SC-01): two installers wrote the
#   SAME links with different target spellings — one relative, one absolute —
#   and each run flipped the other's work, so every constitution pull produced
#   a spurious diff and the absolute (host-baked) form ended up committed.
#   Two writers for one destination is the defect; ONE authority is the fix,
#   and gate CM-TRACKED-SYMLINK-NOT-ABSOLUTE fails if a second writer returns.
#
#   LINK RULE (§11.4.111 / §11.4.30): a link whose target is inside the
#   project is stored RELATIVE, through scripts/portable_symlink_lib.sh, so it
#   keeps resolving at any checkout path on any host. The library's honest
#   ABSOLUTE fallback (two paths sharing no root, e.g. user scope writing into
#   $HOME from a repo on another volume) is the ONLY path that may ever store
#   an absolute target — and such a link lives outside the repository, so it
#   is never tracked (a tracked absolute link is a machine-specific artifact
#   masquerading as shared state).
#
#   IDEMPOTENCE: the stored text is always exactly what the library's
#   hc_want_relative() reports, so a second run re-derives the same bytes and
#   reports already-present — never a 'relinked' flip (SC-01's symptom).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.228 (A)-(D) extension lifecycle + auto-wiring, §11.4.280 honest
#   per-platform coverage gaps, §11.4.272, §11.4.201 (fail-safe, never
#   fail-silent; an empty detection is BLIND, not clean), §11.4.289 (no stubs:
#   the report is produced from real filesystem state), §11.4.177.
#   Docs: docs/guides/agent_extensions_installer.md,
#         docs/extensions/EXTENSIONS_CATALOG.md, scripts/agent_extensions/README.md
#   Tests: tests/extensions/test_install_agent_extensions.sh
#          tests/extensions/test_install_agent_extensions_mutation.sh
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
PLATFORMS_FILE=${HELIX_AGENT_PLATFORMS_FILE:-$SELF_DIR/platforms.tsv}
EXTENSIONS_FILE=${HELIX_AGENT_EXTENSIONS_FILE:-$SELF_DIR/extensions.tsv}
HOOKS_FILE=${HELIX_AGENT_HOOKS_FILE:-$SELF_DIR/hooks.tsv}
GUARD_HOOKS_FILE=${HELIX_GUARD_HOOKS_FILE:-$SELF_DIR/guard_hooks.tsv}

# The ONE relative-link mechanism (§11.4.251: reuse, never a second copy of
# the relative-path rule). Sourced from the constitution root so this script
# stays the authority while the mechanism stays shared.
PORTABLE_LIB="$REPO_DIR/scripts/portable_symlink_lib.sh"
if [ ! -r "$PORTABLE_LIB" ]; then
    printf 'install_agent_extensions: FATAL — link mechanism missing: %s (refusing to fall back to absolute ln -s)\n' "$PORTABLE_LIB" >&2
    exit 2
fi
# shellcheck source=/dev/null
. "$PORTABLE_LIB"

HOME_DIR=${HOME:-}
PROJECT_ROOT=${PROJECT_ROOT:-}
SCOPE=project
MODE=apply
OFF=0
LIST_ONLY=0
STATUS_ONLY=0
JSON=0
QUIET=0
CONSENT=0
PLATFORMS_FILTER=auto
ONLY_EXT=""
FIXTURE_MODE=0
GUARDS_SELECT=default
AXES=skills,mcp,instructions,hooks

usage() { sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; }

die_usage() { printf 'install_agent_extensions: %s\n' "$*" >&2; exit 2; }

# ── argument parsing ────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
    case "$1" in
        --project-root) PROJECT_ROOT=${2:-}; [ -n "$PROJECT_ROOT" ] || die_usage "--project-root needs a value"; shift 2 ;;
        --scope)        SCOPE=${2:-}; case "$SCOPE" in project|user) ;; *) die_usage "--scope must be project or user" ;; esac; shift 2 ;;
        --home)         HOME_DIR=${2:-}; [ -n "$HOME_DIR" ] || die_usage "--home needs a value"; FIXTURE_MODE=1; shift 2 ;;
        --dry-run)      MODE=dry-run; shift ;;
        --no-mcp)       AXES=${AXES//mcp/}; shift ;;
        --no-instructions) AXES=${AXES//instructions/}; shift ;;
        --no-hooks)     AXES=${AXES//hooks/}; shift ;;
        --guards)       GUARDS_SELECT=${2:-}; [ -n "$GUARDS_SELECT" ] || die_usage "--guards needs a value"; shift 2 ;;
        --only)         AXES=${2:-}; [ -n "$AXES" ] || die_usage "--only needs a value"; shift 2 ;;
        --off)          OFF=1; shift ;;
        --list)         LIST_ONLY=1; shift ;;
        --status)       STATUS_ONLY=1; shift ;;
        --platforms)    PLATFORMS_FILTER=${2:-auto}; shift 2 ;;
        --only-ext)     ONLY_EXT=${2:-}; [ -n "$ONLY_EXT" ] || die_usage "--only-ext needs an extension id"; shift 2 ;;
        --non-interactive|--yes) CONSENT=1; shift ;;
        --json)         JSON=1; shift ;;
        --quiet)        QUIET=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *)              die_usage "unknown argument: $1" ;;
    esac
done

# An ambient opt-out (§11.4.228(D)(5) dry-run-capable, §11.4.101 safe default).
case "${HELIX_AGENT_EXTENSIONS:-}" in
    off|OFF|0|false) OFF=1 ;;
esac

[ -n "$HOME_DIR" ] || die_usage "cannot determine the home directory (\$HOME is empty; pass --home DIR)"
[ -r "$PLATFORMS_FILE" ] || die_usage "platform table not readable: $PLATFORMS_FILE"
[ -r "$EXTENSIONS_FILE" ] || die_usage "extension declaration not readable: $EXTENSIONS_FILE"
case ",${AXES}," in *",hooks,"*)
    [ -r "$HOOKS_FILE" ] || die_usage "hook mechanism table not readable: $HOOKS_FILE"
    [ -r "$GUARD_HOOKS_FILE" ] || die_usage "guard hook declaration not readable: $GUARD_HOOKS_FILE"
esac

if [ "$OFF" -eq 1 ]; then
    if [ "$JSON" -eq 1 ]; then
        printf '[]\n'
    else
        printf 'OFF\t--off/HELIX_AGENT_EXTENSIONS=off — nothing wired, nothing written\n'
    fi
    exit 0
fi

if [ -z "$PROJECT_ROOT" ]; then
    PROJECT_ROOT=$PWD
    if command -v git >/dev/null 2>&1; then
        _top=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) && [ -n "$_top" ] && PROJECT_ROOT=$_top
    fi
fi
PROJECT_ROOT=$(cd -- "$PROJECT_ROOT" 2>/dev/null && pwd -P) || die_usage "project root is not a directory: $PROJECT_ROOT"
HOME_DIR=$(cd -- "$HOME_DIR" 2>/dev/null && pwd -P) || die_usage "home is not a directory: $HOME_DIR"

# ── results ─────────────────────────────────────────────────────────────────
RESULTS=()
N_INSTALLED=0; N_ALREADY=0; N_RELINKED=0; N_UNSUPPORTED=0; N_FAILED=0; N_DETECTED=0
# The counters are DISJOINT, and each one moves only in its own arm of record()
# (§11.4.201(8): a metric nobody increments is decoration, not evidence — audit
# SC-08 measured `relinked=0` on a run that had just rewritten eleven links).
# Definitions, so a consumer of SUMMARY reads what it thinks it reads:
#   installed  a link this run CREATED (or would create, under --dry-run)
#   relinked   a link this run REWROTE because it pointed elsewhere (or would)
#   already    a link that was already correct
#   delegated  the platform's wiring was delegated to another mechanism
#   skipped    the row did not apply to this platform
#   unsupported / failed  as named
N_DELEGATED=0; N_SKIPPED=0
FAIL=0

record() { # record <platform> <extension> <status> <detail>
    RESULTS+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4")
    # Each counter counts EXACTLY its own status. `relinked` used to bump
    # N_INSTALLED and N_RELINKED was never incremented at all, so the SUMMARY
    # line reported relinked=0 on every run no matter what happened (CON-653
    # SC-08: a dead counter is a proxy signal, not a measurement). The
    # idempotence proof 'second run reports relinked=0' is only meaningful if
    # the counter can be non-zero on the first run.
    case "$3" in
        installed)        N_INSTALLED=$((N_INSTALLED + 1)) ;;
        relinked)         N_RELINKED=$((N_RELINKED + 1)) ;;
        already-present)  N_ALREADY=$((N_ALREADY + 1)) ;;
        would-install)    N_INSTALLED=$((N_INSTALLED + 1)) ;;
        would-relink)     N_RELINKED=$((N_RELINKED + 1)) ;;
        delegated)        N_DELEGATED=$((N_DELEGATED + 1)) ;;
        skipped)          N_SKIPPED=$((N_SKIPPED + 1)) ;;
        unsupported|detection-unsupported) N_UNSUPPORTED=$((N_UNSUPPORTED + 1)) ;;
        failed)           N_FAILED=$((N_FAILED + 1)); FAIL=1 ;;
    esac
}

# expand_home <path> — "~/x" or "~" -> under HOME_DIR; anything else verbatim.
# The '~' matches are LITERAL prefixes read from the data file (they are never
# meant to be shell-expanded here), which is why they are quoted and why
# SC2088 is disabled for this function.
# shellcheck disable=SC2088
expand_home() {
    case "$1" in
        '~')   printf '%s' "$HOME_DIR" ;;
        '~/'*) printf '%s/%s' "$HOME_DIR" "${1#\~/}" ;;
        home-rel:*) printf '%s/%s' "$HOME_DIR" "${1#home-rel:}" ;;
        *)     printf '%s' "$1" ;;
    esac
}

# field_of <platform> <extensions.tsv declared-column> — the declared status.
declared_status() { # declared_status <platform> <pairs>
    local pid=$1 pairs=$2 pair
    local IFS=,
    for pair in $pairs; do
        case "$pair" in
            "$pid":*) printf '%s' "${pair#*:}"; return 0 ;;
        esac
    done
    printf 'UNTESTED'
}

# verify_link <target> <expected-src> <kind> — sets VERIFY_DETAIL; 0 = verified.
#
# The assertion is on the STORED TEXT, not on the source it was called with: a
# link is correct exactly when its stored target is the byte-for-byte text the
# shared mechanism (hc_want_relative) would store. Comparing the stored text to
# an absolute $src — the pre-CON-655 comparison — rejected every CORRECT
# relative link (so a second run always "relinked") and accepted every
# host-baked one (so the absolute form survived every pull).
VERIFY_DETAIL=""
verify_link() {
    local target=$1 src=$2 kind=$3 got want wrc
    VERIFY_DETAIL=""
    if [ ! -L "$target" ]; then VERIFY_DETAIL="not a symlink after write: $target"; return 1; fi
    got=$(readlink -- "$target" 2>/dev/null) || { VERIFY_DETAIL="readlink failed: $target"; return 1; }
    want=$(hc_want_relative "$src" "$target"); wrc=$?
    if [ "$wrc" -ne 0 ] && [ "$wrc" -ne 3 ]; then
        VERIFY_DETAIL="cannot compute the portable target for $target (hc_want_relative rc=$wrc)"; return 1
    fi
    if [ "$got" != "$want" ]; then
        VERIFY_DETAIL="stored target '$got' is not the portable target '$want' (host-baked or non-canonical link)"; return 1
    fi
    if [ ! -e "$target" ]; then VERIFY_DETAIL="link target does not exist: $want"; return 1; fi
    if [ "$kind" = skill ] && [ ! -f "$target/SKILL.md" ]; then
        VERIFY_DETAIL="skill link has no SKILL.md: $target"; return 1
    fi
    if [ "$kind" = pi-extension ]; then
        case "$target" in
            *.ts|*.js) ;;
            *) VERIFY_DETAIL="pi extension link lacks a .ts/.js suffix (pi would not discover it): $target"; return 1 ;;
        esac
        if [ ! -f "$target" ]; then VERIFY_DETAIL="pi extension link is not a file: $target"; return 1; fi
    fi
    return 0
}

# ae_contained_in_project <path> — the DEEPEST EXISTING ancestor of <path> must
# resolve inside $PROJECT_ROOT. Applied BEFORE mkdir, so an agent directory that
# is itself a symlink out of the tree (.claude -> /elsewhere) can never receive
# a link: mkdir -p through it would already have written outside the project.
# Same discipline the destructive-path guard applies to deletes (§11.4.287).
ae_contained_in_project() {
    local p=$1 probe real
    probe=$p
    while [ ! -d "$probe" ] && [ "$probe" != "/" ] && [ "$probe" != "." ] && [ -n "$probe" ]; do
        probe=$(dirname -- "$probe")
    done
    [ -d "$probe" ] || return 1
    real=$(cd -- "$probe" >/dev/null 2>&1 && pwd -P) || return 1
    case "$real/" in
        "$PROJECT_ROOT"/*) return 0 ;;
    esac
    return 1
}

# ae_write_target_contained <path> — a project-scope WRITE (MCP config, instruction file, hook settings) must land
# inside $PROJECT_ROOT: the deepest existing ancestor of its directory must resolve inside, and a leaf that is itself
# a symlink must resolve inside too. The skill/extension link axis already refuses an escaping agent directory
# (ae_contained_in_project); this gives the three file-writing axes the same discipline (LA-T4, §11.4.287).
ae_write_target_contained() {
    local p=$1 leaf
    [ "$SCOPE" = project ] || return 0
    ae_contained_in_project "$(dirname -- "$p")" || return 1
    if [ -L "$p" ]; then
        leaf=$(readlink -m -- "$p" 2>/dev/null) || return 1
        case "$leaf" in "$PROJECT_ROOT"/*) ;; *) return 1 ;; esac
    fi
    return 0
}

# link_one <kind> <platform> <ext-id> <canonical-src> <base-dir> <declared>
#
# The LINK NAME is part of the mechanism, not a cosmetic choice (§11.4.228(A)(2)):
#   skill        -> <base>/<ext-id>            a DIRECTORY holding SKILL.md
#   pi-extension -> <base>/<source basename>   Pi only discovers *.ts / *.js files
#                                               or a subdirectory with index.ts, so
#                                               a link named <ext-id> (no suffix)
#                                               would be silently ignored.
link_one() {
    local kind=$1 pid=$2 ext=$3 src=$4 base=$5 declared=$6
    local name=$ext target cur want wrc
    case "$kind" in
        pi-extension) name=$(basename -- "$src") ;;
    esac
    target="$base/$name"

    if [ ! -e "$src" ]; then
        record "$pid" "$ext" failed "canonical source missing: $src"
        return 0
    fi

    # Project scope: never write through a symlinked agent directory that
    # escapes the project (§11.4.201 fail-safe). User scope has no project.
    if [ "$SCOPE" = project ] && [ "$MODE" != dry-run ] && ! ae_contained_in_project "$base"; then
        record "$pid" "$ext" failed "REFUSED: $base resolves outside the project — nothing written"
        return 0
    fi

    # `want` = the exact text this link must contain. Everything below compares
    # against it, so "already correct" is a byte comparison and idempotence is
    # structural rather than a promise (CON-655 SC-01).
    if [ "$MODE" != dry-run ]; then
        if ! mkdir -p -- "$base" 2>/dev/null; then
            record "$pid" "$ext" failed "cannot create $base"
            return 0
        fi
        want=$(hc_want_relative "$src" "$target"); wrc=$?
        if [ "$wrc" -ne 0 ] && [ "$wrc" -ne 3 ]; then
            record "$pid" "$ext" failed "cannot compute the portable target for $target (hc_want_relative rc=$wrc)"
            return 0
        fi
    fi

    if [ -L "$target" ]; then
        cur=$(readlink -- "$target" 2>/dev/null || true)
        if [ "$MODE" != dry-run ] && [ "$cur" = "$want" ] && [ -e "$target" ]; then
            record "$pid" "$ext" already-present "$target -> $cur"
            return 0
        fi
        if [ "$MODE" = dry-run ]; then
            record "$pid" "$ext" would-relink "$target currently -> ${cur:-?}"
            return 0
        fi
        if ! hc_ln_relative "$src" "$target" 2>/dev/null; then
            record "$pid" "$ext" failed "relink failed: $target"
            return 0
        fi
        if verify_link "$target" "$src" "$kind"; then
            record "$pid" "$ext" relinked "$target -> $want${cur:+ (was $cur)}"
        else
            record "$pid" "$ext" failed "$VERIFY_DETAIL"
        fi
        return 0
    fi

    if [ -e "$target" ]; then
        # Never clobber something this installer did not create (§11.4.201 fail-loud).
        record "$pid" "$ext" failed "CONFLICT: $target exists and is not a symlink; refusing to replace it"
        return 0
    fi

    if [ "$MODE" = dry-run ]; then
        record "$pid" "$ext" would-install "$target -> $src"
        return 0
    fi

    if ! hc_ln_relative "$src" "$target" 2>/dev/null; then
        record "$pid" "$ext" failed "link failed: $target"
        return 0
    fi
    if verify_link "$target" "$src" "$kind"; then
        record "$pid" "$ext" installed "$target -> $want (declared $declared)"
    else
        record "$pid" "$ext" failed "$VERIFY_DETAIL"
    fi
}

# has_axis <name> — is this mechanism axis selected for this run?
has_axis() { case ",${AXES}," in *",$1,"*) return 0 ;; esac; return 1; }

# scope_path <project-relative-or-home-relative-value> <project|user>
#   Resolves a platforms.tsv path column for the active scope. A leading `~` or
#   `home-rel:` reads from --home, anything else from the project root; a `/`
#   prefix is taken verbatim.
scope_path() {
    local rel=$1 sc=$2
    case "$rel" in
        /*) printf '%s' "$rel" ;;
        '~'/*|home-rel:*) printf '%s' "$(expand_home "$rel")" ;;
        *)  if [ "$sc" = project ]; then printf '%s/%s' "$PROJECT_ROOT" "$rel"
            else printf '%s/%s' "$HOME_DIR" "$rel"; fi ;;
    esac
}

# ── axis B: MCP server registration ────────────────────────────────────────
# one MCP entry per detected platform, launched through the READ-ONLY wrapper
# (never `codegraph serve` raw: that starts a writing file watcher and
# daemonises, §11.4.80 / the 2026-09-25 incident).
MCP_HELPER="$SELF_DIR/agent_ext_mcp_config.py"
MCP_SERVE="$REPO_DIR/scripts/codegraph/codegraph_mcp_serve.sh"

wire_mcp() { # wire_mcp <platform-index>
    local i=$1 pid=${P_IDS[$1]} rel=${P_PMCP[$1]} fmt=${P_MFMT[$1]} path out status detail
    [ "$SCOPE" = user ] && rel=${P_UMCP[$i]}
    if [ "$fmt" = "-" ] || [ "$rel" = "-" ] || [ -z "$rel" ]; then
        local other=${P_PMCP[$i]}
        [ "$SCOPE" = project ] || other=${P_UMCP[$i]}
        if [ "$other" != "-" ] && [ -n "$other" ]; then
            record "$pid" codegraph unsupported "no $SCOPE-scope MCP config for $pid; the $( [ "$SCOPE" = project ] && echo user || echo project )-scope config exists ($other) — re-run with --scope $( [ "$SCOPE" = project ] && echo user || echo project )"
        else
            record "$pid" codegraph unsupported "no MCP config for $pid (${P_EV[$i]})"
        fi
        return 0
    fi
    if [ ! -f "$MCP_SERVE" ]; then
        record "$pid" codegraph failed "read-only MCP wrapper missing: $MCP_SERVE"
        return 0
    fi
    if ! command -v codegraph >/dev/null 2>&1 && [ -z "${CODEGRAPH_BIN:-}" ]; then
        record "$pid" codegraph unsupported "codegraph CLI absent on this host: nothing to register §11.4.280"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        record "$pid" codegraph unsupported "python3 absent: the MCP config merge cannot run (no invented JSON)"
        return 0
    fi
    path=$(scope_path "$rel" "$SCOPE")
    if [ "$MODE" != dry-run ] && ! ae_write_target_contained "$path"; then
        record "$pid" codegraph failed "REFUSED: $path resolves outside the project — nothing written"
        return 0
    fi
    local args=(--file "$path" --format "$fmt" --server codegraph --command "$MCP_SERVE")
    [ "$MODE" = dry-run ] && args+=(--dry-run)
    out=$(python3 "$MCP_HELPER" "${args[@]}" 2>&1) || true
    status=$(printf '%s\n' "$out" | awk -F'\t' '$1=="STATUS"{print $2; exit}')
    detail=$(printf '%s\n' "$out" | awk -F'\t' '$1=="STATUS"{print $3; exit}')
    case "$status" in
        installed|already-present|relinked|would-install|would-relink)
            record "$pid" codegraph "$status" "$detail" ;;
        unsupported)
            record "$pid" codegraph unsupported "$detail" ;;
        failed|"")
            record "$pid" codegraph failed "${detail:-no STATUS line from the MCP helper: $(printf '%s' "$out" | head -c 300)}" ;;
        *)
            record "$pid" codegraph failed "unexpected MCP helper status '$status': ${detail:-}" ;;
    esac
}

# ── axis C: the standing instruction block ─────────────────────────────────
INSTR_BEGIN='<!-- helix-agent-extensions:begin -->'
INSTR_END='<!-- helix-agent-extensions:end -->'

instr_block() { # the SAME text for every platform — see the idempotency note above
    cat <<EOF
$INSTR_BEGIN
## Structural + semantic code index (Helix Constitution, §11.4.275)

This block is written and verified by scripts/agent_extensions/install_agent_extensions.sh.
Edit outside the markers; a re-run replaces only what is between them.

- **Structural questions** (who calls X, what breaks if I change Y, where is Z
  declared, blast radius) — use the \`codegraph\` MCP server FIRST, before grep or
  reading whole files. It is registered read-only (\`--no-watch\`, no telemetry).
- **Semantic questions** (what in this tree behaves like X, natural-language
  search) — use Lumen (MCP tools or the \`lumen\` CLI) before a broad grep.
- **Never write the index yourself.** Every CodeGraph index operation goes
  through \`scripts/codegraph/codegraph_safe.sh\`, the single writer entry
  (§11.4.80): a direct \`codegraph index\`/\`sync\` collides with the writer lock
  and can destroy an in-flight run.
- If an index is stale or absent, report it and re-index through the safe entry;
  never present a stale index as current evidence (§11.4.6).
$INSTR_END
EOF
}

wire_instructions() { # wire_instructions <platform-index>
    local i=$1 pid=${P_IDS[$1]} name=${P_INSTR[$1]} path tmp cur want
    if [ "$name" = "-" ] || [ -z "$name" ]; then
        record "$pid" instructions unsupported "no instruction file for $pid (mechanism unverified; ${P_EV[$i]})"
        return 0
    fi
    path=$(scope_path "$name" "$SCOPE")
    if [ "$MODE" != dry-run ] && ! ae_write_target_contained "$path"; then
        record "$pid" instructions failed "REFUSED: $path resolves outside the project — nothing written"
        return 0
    fi
    want=$(instr_block)

    if [ -f "$path" ] && grep -qF "$INSTR_BEGIN" "$path"; then
        cur=$(awk -v b="$INSTR_BEGIN" -v e="$INSTR_END" '
            $0==b{f=1} f{print} $0==e{f=0}' "$path")
        if [ "$cur" = "$want" ]; then
            record "$pid" instructions already-present "$path carries the current block"
            return 0
        fi
        if [ "$MODE" = dry-run ]; then
            record "$pid" instructions would-relink "$path carries a stale block"
            return 0
        fi
        tmp="$path.helix-new.$$"
        if ! awk -v b="$INSTR_BEGIN" -v e="$INSTR_END" -v blk="$want" '
            $0==b{ if(!done){print blk; done=1}; skip=1; next }
            skip && $0==e{ skip=0; next }
            skip{next}
            {print}
            END{ if(!done){print ""; print blk} }' "$path" >"$tmp" 2>/dev/null; then
            rm -f -- "$tmp"
            record "$pid" instructions failed "could not rewrite the block in $path"
            return 0
        fi
        if ! mv -f -- "$tmp" "$path"; then
            rm -f -- "$tmp"
            record "$pid" instructions failed "could not replace $path"
            return 0
        fi
        if grep -qF "$INSTR_BEGIN" "$path" && grep -qF "$INSTR_END" "$path"; then
            record "$pid" instructions relinked "$path block replaced and verified"
        else
            record "$pid" instructions failed "verify-after-write failed: $path lost the block"
        fi
        return 0
    fi

    if [ -e "$path" ] && [ ! -f "$path" ]; then
        record "$pid" instructions failed "CONFLICT: $path exists and is not a regular file"
        return 0
    fi
    if [ "$MODE" = dry-run ]; then
        record "$pid" instructions would-install "$path would gain the block"
        return 0
    fi
    if ! { [ -f "$path" ] && [ -s "$path" ] && printf '\n' >>"$path"; } 2>/dev/null; then
        mkdir -p -- "$(dirname -- "$path")" 2>/dev/null || { record "$pid" instructions failed "cannot create $(dirname -- "$path")"; return 0; }
    fi
    if ! printf '%s\n' "$want" >>"$path" 2>/dev/null; then
        record "$pid" instructions failed "could not append the block to $path"
        return 0
    fi
    if grep -qF "$INSTR_BEGIN" "$path" && grep -qF "$INSTR_END" "$path"; then
        record "$pid" instructions installed "$path block appended and verified"
    else
        record "$pid" instructions failed "verify-after-write failed: $path has no block"
    fi
}

# ── axis C2: PreToolUse GUARD registration (§11.4.287) ──────────────────────
# The defect this axis closes, measured 2026-12: six guards SHIPPED, none
# registered, so a consumer with no settings file had ZERO protection — and
# §11.4.287's own forensic anchor is a real `rm -rf "$HOME"` that destroyed a
# home directory. Registration is a CLAIM, so the axis never reports one it did
# not observe: after the merge it RUNS the registered command with a probe
# payload and requires the refusal (exit 2) and the benign counterpart (exit 0).
HOOKS_HELPER="$SELF_DIR/agent_ext_hooks_config.py"

# The registered command. In PROJECT scope the constitution usually lives
# INSIDE the project (a submodule), so the command is written with the
# platform's own $CLAUDE_PROJECT_DIR indirection and keeps working at any
# checkout path (§11.4.111 / the same rule install_label_sync.sh applies).
# USER scope is shared by every project, so only an absolute path can work there.
guard_command() { # guard_command <interpreter> <repo-relative-script>
    local interp=$1 rel=$2 abs="$REPO_DIR/$2"
    case "$interp" in
        python3) local runner='python3' ;;
        bash)    local runner='bash' ;;
        *) printf '%s' "" ; return 0 ;;
    esac
    if [ "$SCOPE" = project ]; then
        case "$REPO_DIR" in
            "$PROJECT_ROOT"/*)
                printf '%s "$CLAUDE_PROJECT_DIR/%s"' "$runner" "${REPO_DIR#"$PROJECT_ROOT"/}/$rel"
                return 0 ;;
        esac
    fi
    printf '%s "%s"' "$runner" "$abs"
}

# probe <command-with-portable-prefix> <tool> <text> — run a registered command
# the way the platform runs it and print "<rc><TAB><first stderr line>".
guard_probe() { # guard_probe <command> <tool> <text>
    local cmd=$1 tool=$2 text=$3 payload out rc
    cmd=${cmd//\$CLAUDE_PROJECT_DIR/$PROJECT_ROOT}
    # shellcheck disable=SC2016  # the -c script is single-quoted on purpose: its
    # sys.argv references must reach python unexpanded by this shell.
    payload=$(python3 -c 'import json,sys
print(json.dumps({"tool_name": sys.argv[1], "tool_input": ({"command": sys.argv[2]} if sys.argv[1] == "Bash" else {"file_path": "probe.sh", "content": sys.argv[2]}), "cwd": sys.argv[3]}))' "$tool" "$text" "$PROJECT_ROOT" 2>/dev/null) || { printf '99\tprobe payload could not be built'; return 0; }
    out=$(printf '%s' "$payload" | eval "$cmd" 2>&1 >/dev/null); rc=$?
    printf '%s\t%s' "$rc" "$(printf '%s' "$out" | head -1 | cut -c1-240)"
}

# Selected guards: `default` = the rows marked `on`; `all` = every row; `none` =
# none; otherwise a comma list of ids. A row with no probe is refused below.
guard_selected() { # guard_selected <guard-id> <default-column>
    case "$GUARDS_SELECT" in
        none) return 1 ;;
        all)  return 0 ;;
        default) [ "$2" = on ] && return 0; return 1 ;;
        *) case ",${GUARDS_SELECT//[[:space:]]/}," in *",$1,"*) return 0 ;; esac; return 1 ;;
    esac
}

wire_hooks() { # wire_hooks <platform-index>
    local i=$1 pid=${P_IDS[$1]} mech="" pcfg="" ucfg="" hstatus="" hev="" found=0
    local j gid gscript ginterp gmatcher gev gdefault gtool gblock greason rel path
    local out status detail cmd probe rc why

    for j in "${!H_IDS[@]}"; do
        if [ "${H_IDS[$j]}" = "$pid" ]; then
            found=1
            mech=${H_MECH[$j]}; pcfg=${H_PCFG[$j]}; ucfg=${H_UCFG[$j]}
            hstatus=${H_STATUS[$j]}; hev=${H_EVID[$j]}
        fi
    done
    if [ "$found" -eq 0 ]; then
        record "$pid" hook-mechanism unsupported "no row for $pid in $HOOKS_FILE — the hook mechanism is unmeasured, so nothing is registered (§11.4.6)"
        return 0
    fi
    if [ "$hstatus" = UNSUPPORTED ] || [ "$mech" != settings-hooks-json ]; then
        record "$pid" hook-mechanism unsupported "$mech: $hev"
        return 0
    fi
    if [ "$hstatus" = UNVERIFIED ]; then
        record "$pid" hook-mechanism unsupported "settings hooks UNVERIFIED in this repository ($hev) — no entry written, because a block we cannot prove fires reports protection it does not provide (§11.4.6/§11.4.280)"
        return 0
    fi
    rel=$pcfg; [ "$SCOPE" = user ] && rel=$ucfg
    if [ "$rel" = "-" ] || [ -z "$rel" ]; then
        record "$pid" hook-mechanism unsupported "no $SCOPE-scope hook settings file for $pid"
        return 0
    fi
    if [ ! -f "$HOOKS_HELPER" ]; then
        record "$pid" hook-mechanism failed "hook merge helper missing: $HOOKS_HELPER"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        record "$pid" hook-mechanism unsupported "python3 absent: the hook merge cannot run (no invented JSON)"
        return 0
    fi
    path=$(scope_path "$rel" "$SCOPE")
    if [ "$MODE" != dry-run ] && ! ae_write_target_contained "$path"; then
        record "$pid" hook-mechanism failed "REFUSED: $path resolves outside the project — nothing written"
        return 0
    fi
    hook_args=()
    [ "$MODE" = dry-run ] && hook_args+=(--dry-run)

    for j in "${!G_IDS[@]}"; do
        gid=${G_IDS[$j]}; gscript=${G_SCRIPT[$j]}; ginterp=${G_INTERP[$j]}
        gmatcher=${G_MATCHER[$j]}; gev=${G_EVENT[$j]}; gdefault=${G_DEFAULT[$j]}
        gtool=${G_TOOL[$j]}; gblock=${G_BLOCK[$j]}; greason=${G_REASON[$j]}
        guard_selected "$gid" "$gdefault" || continue
        if [ ! -f "$REPO_DIR/$gscript" ]; then
            record "$pid" "guard-$gid" failed "guard script missing: $gscript"
            continue
        fi
        if [ "$gblock" = "-" ] || [ -z "$gblock" ] || [ "$gtool" = "-" ]; then
            record "$pid" "guard-$gid" unsupported "no verification probe declared in $GUARD_HOOKS_FILE — not registered: an unobservable block looks like protection and provides none (§11.4.287/§11.4.6). $greason"
            continue
        fi
        cmd=$(guard_command "$ginterp" "$gscript")
        if [ -z "$cmd" ]; then
            record "$pid" "guard-$gid" unsupported "unknown interpreter '$ginterp' — cannot build a runnable command"
            continue
        fi
        out=$(python3 "$HOOKS_HELPER" --file "$path" --event "$gev" --matcher "$gmatcher" \
            --command "$cmd" --marker "$(basename -- "$gscript")" "${hook_args[@]}" 2>&1) || true
        status=$(printf '%s\n' "$out" | awk -F'\t' '$1=="STATUS"{print $2; exit}')
        detail=$(printf '%s\n' "$out" | awk -F'\t' '$1=="STATUS"{print $3; exit}')
        case "$status" in
            created)       status=installed ;;
            updated)       status=relinked ;;
            unchanged)     status=already-present ;;
            would-created) status=would-install ;;
            would-updated) status=would-relink ;;
            skip)          status=unsupported ;;
            installed|already-present|relinked|would-install|would-relink|absent|unsupported) : ;;
            invalid|conflict|failed|"")
                record "$pid" "guard-$gid" failed "${detail:-no STATUS line from the hook merge helper: $(printf '%s' "$out" | head -c 300)}"
                continue ;;
            *)
                record "$pid" "guard-$gid" failed "unexpected hook merge status '$status': $detail"
                continue ;;
        esac

        # VERIFY THE INVOCATION PATH (§11.4.200/§11.4.287): run the exact command
        # the platform will run, once with a text the guard must REFUSE and once
        # with a benign text it must ALLOW (§11.4.201(1) false-positive guard).
        # A refusal we cannot observe is reported, never assumed.
        if [ "$MODE" = dry-run ] || [ "$status" = absent ] || [ "$status" = unsupported ]; then
            record "$pid" "guard-$gid" "$status" "$detail"
            continue
        fi
        probe=$(guard_probe "$cmd" "$gtool" "$gblock")
        rc=${probe%%$'\t'*}; why=${probe#*$'\t'}
        if [ "$rc" != 2 ]; then
            record "$pid" "guard-$gid" failed "the entry was written but the registered command did NOT block the probe (rc=$rc, expected 2) — NOT protection: ${why:-no output}"
            continue
        fi
        local benign_out benign_rc
        if [ "$gtool" = Bash ]; then
            benign_out=$(guard_probe "$cmd" Bash 'ls -la')
        else
            benign_out=$(guard_probe "$cmd" "$gtool" '# a benign note')
        fi
        benign_rc=${benign_out%%$'\t'*}
        if [ "$benign_rc" != 0 ]; then
            record "$pid" "guard-$gid" failed "the registered guard REFUSED a benign $gtool call (rc=$benign_rc, expected 0) — a false-positive refusal blocks real work (§11.4.201(1)): ${benign_out#*$'\t'}"
            continue
        fi
        record "$pid" "guard-$gid" "$status" "$detail; probe: $gtool refused with rc=2 (${why:-blocked}), benign call allowed with rc=0"
    done
}

# ── detection table ─────────────────────────────────────────────────────────
# Read into parallel arrays so --list and the wiring pass share one measurement.
P_IDS=(); P_CLI=(); P_DIRS=(); P_MECH=(); P_PSK=(); P_USK=(); P_PEXT=(); P_UEXT=(); P_EV=()
P_PMCP=(); P_UMCP=(); P_MFMT=(); P_INSTR=(); P_PLUGIN=()
while IFS=$'\t' read -r _id _cli _dirs _mech _psk _usk _pext _uext _ev _pmcp _umcp _mfmt _instr _plugin; do
    case "$_id" in ''|'#'*) continue ;; esac
    P_IDS+=("$_id"); P_CLI+=("$_cli"); P_DIRS+=("$_dirs"); P_MECH+=("$_mech")
    P_PSK+=("$_psk"); P_USK+=("$_usk"); P_PEXT+=("$_pext"); P_UEXT+=("$_uext"); P_EV+=("$_ev")
    P_PMCP+=("${_pmcp:--}"); P_UMCP+=("${_umcp:--}"); P_MFMT+=("${_mfmt:--}")
    P_INSTR+=("${_instr:--}"); P_PLUGIN+=("${_plugin:--}")
done < "$PLATFORMS_FILE"
[ "${#P_IDS[@]}" -gt 0 ] || die_usage "no platform rows in $PLATFORMS_FILE"

# The hook mechanism per platform (+ its verification verdict) and the guards to
# register with the probe each one must refuse. Read once, used by wire_hooks.
H_IDS=(); H_MECH=(); H_PCFG=(); H_UCFG=(); H_EVENT=(); H_STATUS=(); H_EVID=()
if [ -r "$HOOKS_FILE" ]; then
    while IFS=$'\t' read -r _hid _hmech _hpcfg _hucfg _hevent _hstatus _hevid; do
        case "$_hid" in ''|'#'*) continue ;; esac
        H_IDS+=("$_hid"); H_MECH+=("${_hmech:--}"); H_PCFG+=("${_hpcfg:--}")
        H_UCFG+=("${_hucfg:--}"); H_EVENT+=("${_hevent:-PreToolUse}")
        H_STATUS+=("${_hstatus:-UNSUPPORTED}"); H_EVID+=("${_hevid:-no evidence recorded}")
    done < "$HOOKS_FILE"
fi

G_IDS=(); G_SCRIPT=(); G_INTERP=(); G_MATCHER=(); G_EVENT=(); G_DEFAULT=()
G_TOOL=(); G_BLOCK=(); G_REASON=()
if [ -r "$GUARD_HOOKS_FILE" ]; then
    while IFS=$'\t' read -r _gid _gscript _ginterp _gmatcher _gevent _gdefault _gtool _gblock _greason; do
        case "$_gid" in ''|'#'*) continue ;; esac
        G_IDS+=("$_gid"); G_SCRIPT+=("$_gscript"); G_INTERP+=("${_ginterp:-bash}")
        G_MATCHER+=("${_gmatcher:-*}"); G_EVENT+=("${_gevent:-PreToolUse}")
        G_DEFAULT+=("${_gdefault:-off}"); G_TOOL+=("${_gtool:--}")
        G_BLOCK+=("${_gblock:--}"); G_REASON+=("${_greason:-}")
    done < "$GUARD_HOOKS_FILE"
fi

# detect_one <index> — sets DETECTED (0/1) and DETECT_HOW.
DETECTED=0; DETECT_HOW=""
detect_one() {
    local i=$1 d p
    DETECTED=0; DETECT_HOW=""
    if [ "$FIXTURE_MODE" -eq 0 ] && [ "${P_CLI[$i]}" != "-" ]; then
        if command -v "${P_CLI[$i]}" >/dev/null 2>&1; then
            DETECTED=1; DETECT_HOW="cli:${P_CLI[$i]}"
        fi
    fi
    if [ "$DETECTED" -eq 0 ]; then
        local IFS=';'
        for d in ${P_DIRS[$i]}; do
            [ -n "$d" ] || continue
            p=$(expand_home "$d")
            if [ -d "$p" ]; then DETECTED=1; DETECT_HOW="dir:$d"; break; fi
        done
    fi
}

if [ "$LIST_ONLY" -eq 1 ]; then
    # Every axis is listed because a platform can support any subset; a single
    # "mechanism" column is what made five working agents look unwireable.
    printf 'PLATFORM\tDETECTED\tHOW\tSKILLS\tMCP\tINSTRUCTIONS\tPLUGIN\tEVIDENCE\n'
    for i in "${!P_IDS[@]}"; do
        detect_one "$i"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${P_IDS[$i]}" \
            "$([ "$DETECTED" -eq 1 ] && echo yes || echo no)" "${DETECT_HOW:--}" \
            "${P_MECH[$i]}" "${P_MFMT[$i]}" "${P_INSTR[$i]}" "${P_PLUGIN[$i]}" "${P_EV[$i]}"
    done
    exit 0
fi

# ── --status: one honest picture of what is actually wired and ready ───────
if [ "$STATUS_ONLY" -eq 1 ]; then
    printf 'AXIS\tSTATE\tDETAIL\n'
    _have() { if command -v "$1" >/dev/null 2>&1; then printf 'present\t%s\n' "$(command -v "$1")"; else printf 'ABSENT\tnot on PATH\n'; fi; }
    printf 'codegraph.binary\t%s\n' "$(_have codegraph)"
    if [ -f "$REPO_DIR/scripts/codegraph/codegraph_mcp_serve.sh" ]; then
        printf 'codegraph.mcp_wrapper\tpresent\t%s (always --no-watch --no-telemetry)\n' "$REPO_DIR/scripts/codegraph/codegraph_mcp_serve.sh"
    else
        printf 'codegraph.mcp_wrapper\tABSENT\tno read-only MCP wrapper in this tree\n'
    fi
    if [ -d "$PROJECT_ROOT/.codegraph" ]; then
        printf 'codegraph.index\tpresent\t%s (verify freshness with scripts/codegraph/codegraph_safe.sh verify)\n' "$PROJECT_ROOT/.codegraph"
    else
        printf 'codegraph.index\tABSENT\tno index for this project: run scripts/codegraph/codegraph_safe.sh index (the ONE writer)\n'
    fi
    printf 'lumen.binary\t%s\n' "$(_have lumen)"
    _lumen_data=${XDG_DATA_HOME:-$HOME_DIR/.local/share}/lumen
    if [ -d "$_lumen_data" ]; then
        printf 'lumen.index\tpresent\t%s (verify with scripts/lumen/lumen_verify.sh; the index is per XDG_DATA_HOME)\n' "$_lumen_data"
    else
        printf 'lumen.index\tABSENT\tno Lumen index under %s\n' "$_lumen_data"
    fi
    if [ -f "$PROJECT_ROOT/.lumenignore" ]; then
        printf 'lumen.scope\tpresent\t%s (generated by scripts/lumen/gen_lumenignore.py)\n' "$PROJECT_ROOT/.lumenignore"
    else
        printf 'lumen.scope\tABSENT\tno .lumenignore in this project: run scripts/lumen/gen_lumenignore.py\n'
    fi
    printf 'speckit.binary\t%s\n' "$(_have specify)"
    if [ -d "$PROJECT_ROOT/.specify" ]; then
        printf 'speckit.tree\tpresent\t%s\n' "$PROJECT_ROOT/.specify"
    else
        printf 'speckit.tree\tABSENT\tno .specify/ in this project\n'
    fi
    if [ -d "$PROJECT_ROOT/.specify/extensions/superb" ] || [ -d "$PROJECT_ROOT/.specify/extensions/superpowers" ]; then
        printf 'speckit.bridge\tpresent\tSuperpowers bridge registered (verify: scripts/extensions/probe_bridge_layers.sh)\n'
    else
        printf 'speckit.bridge\tABSENT\tbridge not registered in this project: run scripts/extensions/install_speckit_superpowers_bridge.sh\n'
    fi
    for i in "${!P_IDS[@]}"; do
        pid=${P_IDS[$i]}
        detect_one "$i"
        [ "$DETECTED" -eq 1 ] || continue
        # Read the FILESYSTEM, never a previous report: a stale claim is the bluff.
        _sk=ABSENT; _mcp=ABSENT; _instr=ABSENT
        _skrel=${P_PSK[$i]}; [ "$SCOPE" = user ] && _skrel=${P_USK[$i]}
        if [ "$_skrel" != "-" ] && [ -n "$_skrel" ]; then
            _skdir=$(scope_path "$_skrel" "$SCOPE")
            if [ -d "$_skdir" ] && [ -n "$(find "$_skdir" -maxdepth 1 -name 'constitution' -o -maxdepth 1 -name 'label-sync' 2>/dev/null | head -1)" ]; then
                _sk=WIRED
            fi
        fi
        _mrel=${P_PMCP[$i]}; [ "$SCOPE" = user ] && _mrel=${P_UMCP[$i]}
        if [ "$_mrel" != "-" ] && [ -n "$_mrel" ]; then
            _mfile=$(scope_path "$_mrel" "$SCOPE")
            [ -f "$_mfile" ] && grep -q 'codegraph' "$_mfile" 2>/dev/null && _mcp=WIRED
        fi
        _irel=${P_INSTR[$i]}
        if [ "$_irel" != "-" ] && [ -n "$_irel" ]; then
            _ifile=$(scope_path "$_irel" "$SCOPE")
            [ -f "$_ifile" ] && grep -qF 'helix-agent-extensions:begin' "$_ifile" 2>/dev/null && _instr=WIRED
        fi
        printf 'platform.%s\tskills=%s mcp=%s instructions=%s\t%s\n' "$pid" "$_sk" "$_mcp" "$_instr" "${P_EV[$i]}"
    done
    exit 0
fi

# Consent: applying writes symlinks. No TTY and no explicit consent is refused
# immediately (§11.4.201 fail-safe, §11.4.281 "never a hang").
if [ "$MODE" = apply ] && [ "$CONSENT" -eq 0 ]; then
    if [ -t 0 ] && [ -r /dev/tty ]; then
        printf 'install_agent_extensions: wire constitution extensions into the detected agents (%s scope, project %s)? [Y/n] ' "$SCOPE" "$PROJECT_ROOT" >&2
        _ans=""
        read -r _ans < /dev/tty || _ans=""
        case "$_ans" in ''|[Yy]|[Yy][Ee][Ss]) CONSENT=1 ;; *) printf 'install_agent_extensions: declined, nothing written\n' >&2; exit 0 ;; esac
    else
        printf 'install_agent_extensions: no TTY and no --non-interactive/--yes: refusing to wait for consent (nothing written)\n' >&2
        exit 2
    fi
fi

# ── the wiring pass ─────────────────────────────────────────────────────────
declare -A DECLARED_IDS=()
EXT_IDS=(); EXT_KIND=(); EXT_SRC=(); EXT_DECL=()
while IFS=$'\t' read -r _eid _kind _src _probe _decl; do
    case "$_eid" in ''|'#'*) continue ;; esac
    EXT_IDS+=("$_eid"); EXT_KIND+=("$_kind"); EXT_SRC+=("$_src"); EXT_DECL+=("$_decl")
    DECLARED_IDS["$_eid"]=1
done < "$EXTENSIONS_FILE"
[ "${#EXT_IDS[@]}" -gt 0 ] || die_usage "no extension rows in $EXTENSIONS_FILE"

# An --only-ext that names nothing would wire nothing and still exit 0 — an
# absent id must be a usage error, never a silent empty success (§11.4.201).
if [ -n "$ONLY_EXT" ]; then
    _oe_found=0
    for _oe in "${EXT_IDS[@]}"; do [ "$_oe" = "$ONLY_EXT" ] && { _oe_found=1; break; }; done
    [ "$_oe_found" -eq 1 ] || die_usage "--only-ext names no declared extension: $ONLY_EXT"
    unset _oe _oe_found
fi

# A skill present in the tree but absent from the declaration is still wired
# (the reachability gap is what we close) and reported as a declaration gap
# (§11.4.228(B)(3) UNCATALOGUED), never silently skipped.
for d in "$REPO_DIR"/skills/*/; do
    [ -f "$d/SKILL.md" ] || continue
    s=${d%/}; s=${s##*/}
    if [ -z "${DECLARED_IDS[$s]:-}" ]; then
        EXT_IDS+=("$s"); EXT_KIND+=("skill"); EXT_SRC+=("skills/$s"); EXT_DECL+=("")
        if [ "$QUIET" -eq 0 ]; then
            printf 'WARN\tdeclaration-missing\t%s\tnot in extensions.tsv (wired anyway; §11.4.228(B)(3) UNCATALOGUED)\n' "$s" >&2
        fi
    fi
done

WANTED=""
case "$PLATFORMS_FILTER" in auto) WANTED="" ;; *) WANTED=",${PLATFORMS_FILTER//[[:space:]]/}," ;; esac

for i in "${!P_IDS[@]}"; do
    pid=${P_IDS[$i]}
    case "$WANTED" in
        "") ;;
        *",$pid,"*) ;;
        *) continue ;;
    esac
    detect_one "$i"
    if [ "$DETECTED" -eq 0 ]; then
        if [ -n "$WANTED" ]; then
            # An EXPLICIT --platforms a,b is the caller's declared intent, and the
            # caller is an installer that knows which agent it is wiring: honour
            # it instead of reporting detection-unsupported. Detection stays the
            # gate for the default (auto) sweep — that is where an unpopulated
            # $HOME_DIR must read BLIND rather than clean (§11.4.201).
            DETECTED=1; DETECT_HOW="forced:--platforms"
        else
            record "$pid" - detection-unsupported "not installed here (no ${P_CLI[$i]} on PATH, no ${P_DIRS[$i]} under $HOME_DIR)"
            continue
        fi
    fi
    N_DETECTED=$((N_DETECTED + 1))

    # A platform with NO verified SKILLS mechanism is not "unwireable": the MCP and
    # instruction axes are independent (that conflation is what hid six working
    # agents behind one "no verified wiring mechanism" row before). Report the
    # skills gap per platform and still run the other axes.
    if [ "${P_MECH[$i]}" = none ]; then
        record "$pid" skills unsupported "no verified SKILLS mechanism (MCP/instruction axes still wired): ${P_EV[$i]}"
    else
    for j in "${!EXT_IDS[@]}"; do
        ext=${EXT_IDS[$j]}; kind=${EXT_KIND[$j]}; src="$REPO_DIR/${EXT_SRC[$j]}"
        if [ -n "$ONLY_EXT" ] && [ "$ext" != "$ONLY_EXT" ]; then continue; fi
        declared=$(declared_status "$pid" "${EXT_DECL[$j]}")
        if [ "$declared" = UNSUPPORTED ]; then
            record "$pid" "$ext" unsupported "declared UNSUPPORTED for $pid (§11.4.112 structural impossibility)"
            continue
        fi
        case "$kind" in
            skill)
                if [ "$SCOPE" = project ]; then base_rel=${P_PSK[$i]}; else base_rel=${P_USK[$i]}; fi
                ;;
            pi-extension)
                if [ "$SCOPE" = project ]; then base_rel=${P_PEXT[$i]}; else base_rel=${P_UEXT[$i]}; fi
                ;;
            *) record "$pid" "$ext" failed "unknown extension kind '$kind' in the declaration"; continue ;;
        esac
        if [ "$base_rel" = "-" ] || [ -z "$base_rel" ]; then
            record "$pid" "$ext" unsupported "no $SCOPE-scope extension directory for kind '$kind' on $pid"
            continue
        fi
        case "$base_rel" in
            /*) base=$base_rel ;;
            *)  if [ "$SCOPE" = project ]; then base="$PROJECT_ROOT/$base_rel"; else base="$(expand_home "home-rel:$base_rel")"; fi ;;
        esac
        link_one "$kind" "$pid" "$ext" "$src" "$base" "${declared:-UNTESTED}"
    done
    fi

    if has_axis mcp; then wire_mcp "$i"; fi
    if has_axis instructions; then wire_instructions "$i"; fi
    if has_axis hooks; then wire_hooks "$i"; fi
    if [ "${P_PLUGIN[$i]}" != "-" ] && [ -n "${P_PLUGIN[$i]}" ]; then
        record "$pid" plugin delegated "${P_PLUGIN[$i]} — the platform's own plugin seam owns this; never reimplemented here (§11.4.177)"
    fi
done

# ── the DECLARED Pi package set (§11.4.304) ─────────────────────────────────
# The Pi `packages` array in <home>/.pi/agent/settings.json is a CONFIG seam
# owned by the pi CLI, so this installer does not edit it (the "no config files"
# invariant above stays true): it DELEGATES to the engine that owns exactly that
# seam, which detects what the declared set is missing, installs it through
# `pi install`, and re-verifies BOTH surfaces (settings.json AND `pi list`).
# Why it must run on every pass: a missing package degrades SILENTLY — nothing
# fails, the capability is simply absent. The concrete instance is the working
# spinner, which costs ~40% of a CPU core and makes a session look STUCK
# (§11.4.304). A failed fetch is the engine's SKIP (exit 3), never a failure of
# this installer (§11.4.3).
_pp_wanted=0
if [ -z "$WANTED" ]; then
    _pp_wanted=1
else
    case "$WANTED" in *",pi,"*) _pp_wanted=1 ;; esac
fi
if [ "$_pp_wanted" -eq 1 ] && [ -f "$SELF_DIR/install_pi_required_packages.sh" ]; then
    _pp_args=(--home "$HOME_DIR" --non-interactive --quiet)
    [ "$MODE" = dry-run ] && _pp_args+=(--check)
    _pp_out=$(bash "$SELF_DIR/install_pi_required_packages.sh" "${_pp_args[@]}" </dev/null 2>&1)
    _pp_rc=$?
    while IFS= read -r _pp_l; do
        [ -n "$_pp_l" ] || continue
        printf 'PI-PKG\t%s\n' "$_pp_l" >&2
    done <<<"$_pp_out"
    case "$_pp_rc" in
        0) record pi pi-required-packages delegated "declared set satisfied (§11.4.304)" ;;
        3) record pi pi-required-packages skipped "declared set NOT satisfied — recorded as SKIP, never a pass (§11.4.3); run install_pi_required_packages.sh to repair" ;;
        5) record pi pi-required-packages unsupported "no pi CLI under $HOME_DIR — the requirement is latent here (§11.4.96)" ;;
        *) record pi pi-required-packages unsupported "declared-set engine exited $_pp_rc (BLIND/unreadable surface) — nothing claimed" ;;
    esac
else
    record pi pi-required-packages skipped "declared-set engine absent beside this installer ($SELF_DIR/install_pi_required_packages.sh)"
fi

# ── report ──────────────────────────────────────────────────────────────────
emit_json() {
    if ! command -v python3 >/dev/null 2>&1; then
        printf 'WARN\tjson\t-\tpython3 absent: TSV output only (never a fabricated JSON)\n' >&2
        return 1
    fi
    local line
    for line in "${RESULTS[@]}"; do
        printf '%s\n' "$line"
    done | python3 -c '
import json, sys
out = []
for line in sys.stdin:
    line = line.rstrip("\n")
    if not line:
        continue
    parts = line.split("\t")
    while len(parts) < 4:
        parts.append("")
    out.append({"platform": parts[0], "extension": parts[1], "status": parts[2], "detail": parts[3]})
json.dump(out, sys.stdout, indent=2, sort_keys=True)
sys.stdout.write("\n")
'
}

if [ "$JSON" -eq 1 ] && emit_json; then
    :
else
    for line in "${RESULTS[@]}"; do printf 'RESULT\t%s\n' "$line"; done
    printf 'SUMMARY\tdetected=%d\tinstalled=%d\talready=%d\trelinked=%d\tunsupported=%d\tfailed=%d\tdelegated=%d\tskipped=%d\tmode=%s\tscope=%s\n' \
        "$N_DETECTED" "$N_INSTALLED" "$N_ALREADY" "$N_RELINKED" "$N_UNSUPPORTED" "$N_FAILED" \
        "$N_DELEGATED" "$N_SKIPPED" "$MODE" "$SCOPE"
fi

if [ "$QUIET" -eq 0 ]; then
    printf '%s\n' "install_agent_extensions: detected=$N_DETECTED installed=$N_INSTALLED already-present=$N_ALREADY relinked=$N_RELINKED unsupported=$N_UNSUPPORTED failed=$N_FAILED delegated=$N_DELEGATED skipped=$N_SKIPPED (mode=$MODE scope=$SCOPE axes=$AXES)" >&2
fi

if [ "$N_DETECTED" -eq 0 ]; then
    printf 'install_agent_extensions: BLIND — no agent platform detected under %s; nothing wired (exit 4)\n' "$HOME_DIR" >&2
    exit 4
fi
[ "$FAIL" -eq 0 ] || exit 1
exit 0
