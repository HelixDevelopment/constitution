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
#     2. PLAN a link per (extension × detected platform) from a SINGLE canonical
#        source in this repository — a SYMLINK by reference, never a divergent
#        copy (§11.4.228(B)(2) / §11.4.28 / §11.4.177).
#     3. APPLY, or plan only (--dry-run), or do nothing at all (--off).
#     4. SELF-VALIDATE every link it created or found (§11.4.200 verify-after-
#        write): the link resolves, its target exists, and a skill link still
#        carries SKILL.md. A link that does not verify is reported FAILED — the
#        installer never reports a success it did not observe.
#
#   It never writes into a platform CONFIG FILE. It only creates/updates SYMLINKS
#   inside extension directories, and it REFUSES to replace a real directory or
#   file that it did not create. Config-file seams (Claude Code's plugin
#   marketplace install, OpenCode's plugin entry, the MCP registrations) stay
#   with their existing owners and are reported here as delegated, never
#   duplicated (§11.4.177 extend-don't-reimplement).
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
#     --off                do nothing at all (exit 0). Also via
#                          HELIX_AGENT_EXTENSIONS=off — the setup/post-update
#                          opt-out
#     --list               print the platform detection table and exit 0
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
#   skills/*/SKILL.md, plugins/pi-constitution/pi-constitution.ts   sources
#   python3 (only for --json; absent => a WARN and TSV output, never a fake)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout, one line per decision (machine-parseable, TAB separated):
#     RESULT<TAB><platform><TAB><extension><TAB><status><TAB><detail>
#       status = installed | already-present | relinked | would-install |
#                would-relink | unsupported | detection-unsupported | failed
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
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
PLATFORMS_FILE=${HELIX_AGENT_PLATFORMS_FILE:-$SELF_DIR/platforms.tsv}
EXTENSIONS_FILE=${HELIX_AGENT_EXTENSIONS_FILE:-$SELF_DIR/extensions.tsv}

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
JSON=0
QUIET=0
CONSENT=0
PLATFORMS_FILTER=auto
ONLY_EXT=""
FIXTURE_MODE=0

usage() { sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; }

die_usage() { printf 'install_agent_extensions: %s\n' "$*" >&2; exit 2; }

# ── argument parsing ────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
    case "$1" in
        --project-root) PROJECT_ROOT=${2:-}; [ -n "$PROJECT_ROOT" ] || die_usage "--project-root needs a value"; shift 2 ;;
        --scope)        SCOPE=${2:-}; case "$SCOPE" in project|user) ;; *) die_usage "--scope must be project or user" ;; esac; shift 2 ;;
        --home)         HOME_DIR=${2:-}; [ -n "$HOME_DIR" ] || die_usage "--home needs a value"; FIXTURE_MODE=1; shift 2 ;;
        --dry-run)      MODE=dry-run; shift ;;
        --off)          OFF=1; shift ;;
        --list)         LIST_ONLY=1; shift ;;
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
        installed|would-install)         N_INSTALLED=$((N_INSTALLED + 1)) ;;
        relinked|would-relink)           N_RELINKED=$((N_RELINKED + 1)) ;;
        already-present)                 N_ALREADY=$((N_ALREADY + 1)) ;;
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
    local name=$ext target cur want wrc err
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

# ── detection table ─────────────────────────────────────────────────────────
# Read into parallel arrays so --list and the wiring pass share one measurement.
P_IDS=(); P_CLI=(); P_DIRS=(); P_MECH=(); P_PSK=(); P_USK=(); P_PEXT=(); P_UEXT=(); P_EV=()
while IFS=$'\t' read -r _id _cli _dirs _mech _psk _usk _pext _uext _ev; do
    case "$_id" in ''|'#'*) continue ;; esac
    P_IDS+=("$_id"); P_CLI+=("$_cli"); P_DIRS+=("$_dirs"); P_MECH+=("$_mech")
    P_PSK+=("$_psk"); P_USK+=("$_usk"); P_PEXT+=("$_pext"); P_UEXT+=("$_uext"); P_EV+=("$_ev")
done < "$PLATFORMS_FILE"
[ "${#P_IDS[@]}" -gt 0 ] || die_usage "no platform rows in $PLATFORMS_FILE"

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
    printf 'PLATFORM\tDETECTED\tHOW\tMECHANISM\tEVIDENCE\n'
    for i in "${!P_IDS[@]}"; do
        detect_one "$i"
        printf '%s\t%s\t%s\t%s\t%s\n' "${P_IDS[$i]}" \
            "$([ "$DETECTED" -eq 1 ] && echo yes || echo no)" "${DETECT_HOW:--}" \
            "${P_MECH[$i]}" "${P_EV[$i]}"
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

    if [ "${P_MECH[$i]}" = none ]; then
        record "$pid" - unsupported "no verified wiring mechanism: ${P_EV[$i]}"
        continue
    fi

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
done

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
    printf 'SUMMARY\tdetected=%d\tinstalled=%d\talready=%d\trelinked=%d\tunsupported=%d\tfailed=%d\tmode=%s\tscope=%s\n' \
        "$N_DETECTED" "$N_INSTALLED" "$N_ALREADY" "$N_RELINKED" "$N_UNSUPPORTED" "$N_FAILED" "$MODE" "$SCOPE"
fi

if [ "$QUIET" -eq 0 ]; then
    printf '%s\n' "install_agent_extensions: detected=$N_DETECTED installed=$N_INSTALLED already-present=$N_ALREADY relinked=$N_RELINKED unsupported=$N_UNSUPPORTED failed=$N_FAILED (mode=$MODE scope=$SCOPE)" >&2
fi

if [ "$N_DETECTED" -eq 0 ]; then
    printf 'install_agent_extensions: BLIND — no agent platform detected under %s; nothing wired (exit 4)\n' "$HOME_DIR" >&2
    exit 4
fi
[ "$FAIL" -eq 0 ] || exit 1
exit 0
