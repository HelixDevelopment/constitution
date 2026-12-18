#!/usr/bin/env bash
# install_pi_required_packages.sh — assert the DECLARED Pi package set on a host
# (§11.4.304, §11.4.228(A), §11.4.280, §11.4.3, §11.4.201).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# A Pi package that is missing from the `packages` array in
# ~/.pi/agent/settings.json degrades SILENTLY: nothing fails, the capability is
# absent, and the operator rediscovers the defect from its SYMPTOM. The concrete
# instance this script exists for is `pi-spinner-cpu` (§11.4.304): with the
# working spinner, pi redraws the transcript 12 times a second while the agent
# works — ~40% of a CPU core in fullscreen mode, ~18% in regular mode, versus
# 4–6% without it — which makes a long session appear STUCK. The remedy is a
# declared extension, and a fresh install or an update that drops the package
# brings the stall straight back.
#
# This script DETECTS what the declared set is missing, INSTALLS it through the
# pi CLI (the documented owner of that array), and VERIFIES it landed in BOTH
# surfaces (settings.json AND `pi list`). It is idempotent, it never writes
# settings.json itself, and a failed fetch is a recorded SKIP — never a hard
# failure of the caller's setup/update run (§11.4.3).
#
# It also installs this repository's OWN in-tree extension (`pi-msub`, declared
# with a PATH source — §11.4.28(B): installed FROM its canonical location, never
# copied) and, when a run installs ANYTHING, it says so loudly as
# RESTART-REQUIRED: a Pi session loads its extensions when it STARTS, so a
# package installed during a session cannot run inside that session.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   install_pi_required_packages.sh [options]
#     --check | --dry-run     inspect only; write/install nothing (alias of each other)
#     --home <dir>            resolve the Pi config from <dir> as HOME (FIXTURE mode:
#                             a test points this at a mktemp sandbox; the operator's
#                             real home is never written by a test)
#     --settings <path>       the settings.json to assert (default
#                             <home>/.pi/agent/settings.json)
#     --data <path>           the declared set (default pi_required_packages.tsv
#                             beside this script; override via
#                             HELIX_PI_REQUIRED_PACKAGES_FILE)
#     --non-interactive       never prompt (implied when stdin is not a TTY)
#     --off                   do nothing, report nothing (exit 0). Env:
#                             PI_REQUIRED_PACKAGES=off
#     --quiet                 suppress the per-package lines
#     -h|--help               print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   pi_required_packages.tsv — the DATA pack: one row per package with its
#     requirement class, the capability GROUP it satisfies, the defect id it
#     prevents, and a reason carrying the measured evidence (§11.4.35).
#     A `source` is EITHER an `npm:`-style registry entry, installed verbatim, OR
#     a PATH to a package directory. A path is written REPO-RELATIVE in the
#     declaration (host-independent DATA) and resolved against the constitution
#     root here, at install time; a path whose directory does not exist on this
#     host is a SKIP with reason `source-absent`, never a PASS and never a
#     missing-group FAIL (the in-tree extension is declared before its source
#     lands).
#   <settings.json> — read (never written) for the live `packages` array.
#   `pi` on PATH — the installer, and `pi list` for the second verification
#     surface. With no `pi` on PATH the run is SKIP (3) with reason
#     `unsupported: no pi CLI` — never PASS (§11.4.280).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout, one line per declared row:
#     RESULT <source> <status> <detail>
#       status ∈ present | installed | missing | skipped | unverified | unsupported
#     SUMMARY required-groups=<n> optional-groups=<n> satisfied=<n> missing=<n>
#             installed=<n> present=<n> skipped=<n> mode=<apply|check>
#     RESTART-REQUIRED installed=<n> sources=<comma list>
#       Printed ONLY when this run installed something. An already-running Pi
#       session resolves its `packages` array at session start, so a package
#       installed mid-session is not in the running process's module graph: the
#       capability is absent from THAT session until a new one starts. The line is
#       a machine-greppable instruction, not advice (§11.4.205: a rule that lives
#       only in prose does not bind).
#     VERDICT:<PASS|FAIL|BLIND|SKIP> <one line>
#   Exit: 0 PASS (every required group satisfied) · 1 FAIL (`PI_REQUIRED_PACKAGES_
#   STRICT=1` and a required group is unsatisfied — the caller opted into failure)
#   · 2 BLIND (the settings surface could not be read while pi IS present — an
#   unreadable instrument is never a pass) · 3 SKIP-DEFERRED (a required group is
#   unsatisfied and nothing could install it in this run: `--check`/`--dry-run`,
#   or an install that failed → §11.4.3 SKIP-with-reason, never a hard failure of
#   the caller) · 5 UNSUPPORTED (no `pi` CLI on PATH — the requirement is latent
#   here, §11.4.96, and 5 is deliberately NOT 0 so a wrapper cannot read it as a
#   pass). Usage errors print to stderr and exit 2.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   On a missing required group, in apply mode only: runs
#   `pi install <source>` (bounded by a timeout), which APPENDS the package to
#   the pi-owned `packages` array. This script NEVER rewrites settings.json
#   itself — an operator's existing entries, order and unrelated keys are
#   untouched by construction, and a second run writes nothing at all. Reads no
#   credential, opens no network connection of its own, touches no device.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash ≥ 4, python3 (JSON read), coreutils (`timeout`, `grep`), the `pi` CLI.
#   Parses clean under `bash -n`. No network of its own; `pi install` needs it.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.304 (the anchor this implements), §11.4.228(A)/(D), §11.4.280,
#   §11.4.3 (SKIP-with-reason), §11.4.201 (BLIND is never clean), §11.4.272
#   (on-demand activation), §11.4.287/§11.4.10 (an agent never edits the
#   operator's live configuration on its own initiative).
#   Callers: scripts/agent_extensions/install_agent_extensions.sh (which
#   scripts/setup.sh and scripts/update.sh delegate to).
#   Guide: docs/scripts/install_pi_required_packages.md
#   Gate: scripts/gates/cm_pi_required_extensions_present.sh

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
# The constitution root: a REPO-RELATIVE `source` in the declaration is resolved
# against it, so the declaration never carries any one host's absolute path
# (§11.4.35 DATA, §11.4.6 no host-specific literal).
ROOT_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
DATA_FILE=${HELIX_PI_REQUIRED_PACKAGES_FILE:-$SELF_DIR/pi_required_packages.tsv}

HOME_DIR=${HOME:-}
CALLER_HOME=$(cd -- "${HOME:-/nonexistent}" 2>/dev/null && pwd -P || printf '%s' "${HOME:-}")
SETTINGS_PATH=""
MODE=apply
QUIET=0
# There is no NONINTERACTIVE variable: --non-interactive is ACCEPTED for CLI
# compatibility with the sibling installers and is deliberately inert, because
# this script never prompts — an install either succeeds, or it records a SKIP.
INSTALL_TIMEOUT=${HELIX_PI_INSTALL_TIMEOUT:-300}
LIST_TIMEOUT=${HELIX_PI_LIST_TIMEOUT:-120}

usage() { sed -n '2,90p' "$0" | sed 's/^# \{0,1\}//'; }
die_usage() { printf 'install_pi_required_packages: %s\n' "$*" >&2; exit 2; }

while [ $# -gt 0 ]; do
    case "$1" in
        --check|--dry-run) MODE=check; shift ;;
        --home)            HOME_DIR=${2:-}; [ -n "$HOME_DIR" ] || die_usage "--home needs a value"; shift 2 ;;
        --settings)        SETTINGS_PATH=${2:-}; [ -n "$SETTINGS_PATH" ] || die_usage "--settings needs a value"; shift 2 ;;
        --data)            DATA_FILE=${2:-}; [ -n "$DATA_FILE" ] || die_usage "--data needs a value"; shift 2 ;;
        --non-interactive) shift ;;    # accepted, inert: this script never prompts
        --quiet)           QUIET=1; shift ;;
        --off)             printf 'install_pi_required_packages: --off — nothing inspected\n'; exit 0 ;;
        -h|--help)         usage; exit 0 ;;
        *)                 die_usage "unknown argument: $1 (try --help)" ;;
    esac
done

case "$(printf '%s' "${PI_REQUIRED_PACKAGES:-apply}" | tr '[:upper:]' '[:lower:]')" in
    off) printf 'install_pi_required_packages: PI_REQUIRED_PACKAGES=off — nothing inspected\n'; exit 0 ;;
esac

[ -n "$HOME_DIR" ] || die_usage "HOME is unset and --home was not given"
[ -d "$HOME_DIR" ] || die_usage "home is not a directory: $HOME_DIR"
HOME_DIR=$(cd -- "$HOME_DIR" && pwd -P) || die_usage "cannot resolve home: $HOME_DIR"

if [ -z "$SETTINGS_PATH" ]; then
    SETTINGS_PATH="$HOME_DIR/.pi/agent/settings.json"
fi
# The settings path is asserted as given (a consumer may point --settings at a
# project-scoped file); only its DIRECTORY is created when an install is about
# to write, never the file itself.
SETTINGS_DIR=$(dirname -- "$SETTINGS_PATH")
SETTINGS_DIR=$(readlink -m -- "$SETTINGS_DIR" 2>/dev/null || printf '%s' "$SETTINGS_DIR")

# pi_env — the ONE place that decides which config/package location a pi call uses.
# pi picks its agent dir from PI_CODING_AGENT_DIR before HOME, so both are pinned: HOME to the
# resolved home, PI_CODING_AGENT_DIR to the directory that holds the asserted settings.json.
# In FIXTURE mode (the resolved home is not the caller's own HOME) the npm_config_* class (every
# case-variant) and the XDG location variables are also unset, so a caller's npm/XDG settings
# cannot redirect a fixture run; in real mode they are kept (a custom npmrc, a proxy).
# NODE_DISABLE_COMPILE_CACHE=1 stops node writing its compile cache under TMPDIR.
# NOT controlled (stated, not claimed): real pi's managed launcher sets its install root from its
# own location and takes/removes a lock in ~/.pi/agent/install on EVERY call, `list` included;
# no variable can redirect that. A fixture run that must not touch it must not run the real pi
# (PI_REQUIRED_PACKAGES=off, or a stub pi first on PATH).
pi_env() {
    local -a unsets=() v
    if [ "$HOME_DIR" != "$CALLER_HOME" ]; then
        unsets=(-u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME -u XDG_STATE_HOME)
        while IFS= read -r v; do unsets+=(-u "$v"); done < <(compgen -e | grep -i '^npm_config_')
    fi
    env "${unsets[@]}" HOME="$HOME_DIR" PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"
}

[ -r "$DATA_FILE" ] || die_usage "declared-set data file not readable: $DATA_FILE"

# ── the declared set (DATA) ─────────────────────────────────────────────────
# The 5th column (the human reason) is read into $_why and intentionally not
# stored: it documents the row for a reader of the DATA file, and the engine's
# output carries the defect id instead (§11.4.304 names the evidence).
R_SRC=(); R_REQ=(); R_GROUP=(); R_DEFECT=()
_n=0
while IFS=$'\t' read -r _src _req _grp _def _why || [ -n "${_src:-}" ]; do
    case "$_src" in ''|\#*) continue ;; esac
    [ -n "${_req:-}" ] && [ -n "${_grp:-}" ] || die_usage "malformed row in $DATA_FILE (source/requirement/satisfies are mandatory): $_src"
    case "$_req" in
        required|optional|alternate) ;;
        *) die_usage "row '$_src' has requirement='$_req' (closed set: required|optional|alternate)" ;;
    esac
    R_SRC[$_n]=$_src; R_REQ[$_n]=$_req; R_GROUP[$_n]=$_grp
    R_DEFECT[$_n]=${_def:--}
    _n=$((_n + 1))
done < "$DATA_FILE"
[ "$_n" -gt 0 ] || die_usage "no rows in $DATA_FILE — an empty declaration is BLIND, never clean"

# The distinct groups, in declaration order (an ordered set).
GRP_LIST=()
for _i in "${!R_SRC[@]}"; do
    _seen=0
    for _g in ${GRP_LIST[@]+"${GRP_LIST[@]}"}; do [ "$_g" = "${R_GROUP[$_i]}" ] && _seen=1 && break; done
    [ "$_seen" -eq 0 ] && GRP_LIST+=("${R_GROUP[$_i]}")
done

# ── instruments ─────────────────────────────────────────────────────────────
# settings_packages — the live `packages` array, one per line. Sets SP_RC:
#   0 = read, 1 = the file is absent (empty list, a legitimate fresh host),
#   2 = present but unreadable/unparsable (BLIND, never "empty").
SP_RC=0
SP_LIST=""
settings_packages() {
    # Sets the GLOBALS SP_LIST and SP_RC. It must NOT be called in a command
    # substitution: a subshell would swallow SP_RC and an unreadable surface
    # would read as an empty one — the §11.4.201(6) FALSE-NULL this seam exists
    # to prevent (found by the test, T7).
    SP_LIST=""; SP_RC=0
    if [ ! -e "$SETTINGS_PATH" ]; then
        SP_RC=1
        return 0
    fi
    if [ ! -r "$SETTINGS_PATH" ]; then
        SP_RC=2
        return 0
    fi
    local out
    out=$(python3 - "$SETTINGS_PATH" <<'PY' 2>/dev/null
import json, sys
try:
    with open(sys.argv[1], "r", encoding="utf-8") as fh:
        doc = json.load(fh)
except Exception:
    sys.exit(3)
pkgs = doc.get("packages")
if pkgs is None:
    sys.exit(0)
if not isinstance(pkgs, list):
    sys.exit(3)
for p in pkgs:
    if isinstance(p, str):
        print(p)
PY
)
    case $? in
        0) SP_RC=0; SP_LIST=$(printf '%s\n' "$out" | sed '/^$/d') ;;
        *) SP_RC=2 ;;
    esac
    return 0
}

# pi_list — `pi list` once, cached. PI_LIST_RC: 0 available, 1 not (no CLI or it failed).
PI_LIST=""; PI_LIST_RC=1; PI_LIST_DONE=0; HAVE_PI=0
command -v pi >/dev/null 2>&1 && HAVE_PI=1

pi_list() {
    [ "$PI_LIST_DONE" -eq 1 ] && return 0
    PI_LIST_DONE=1
    PI_LIST_RC=1
    [ "$HAVE_PI" -eq 1 ] || return 0
    local out
    if out=$(pi_env timeout "$LIST_TIMEOUT" pi list </dev/null 2>/dev/null); then
        PI_LIST=$out; PI_LIST_RC=0
    fi
}

# in_settings <source> / in_pi_list <source>
#
# ── source forms and source IDENTITY ───────────────────────────────────────
# A declared `source` is ONE OF: an `npm:`-style registry entry, or a PATH to a
# package directory (this repository's own in-tree extension, §11.4.28(B) — it is
# installed FROM its canonical location, never copied into the declaration).
#
# A registry entry is matched verbatim. A PATH entry is matched by IDENTITY, not
# by spelling: pi 1.8.0 stores a local path RELATIVE to its agent dir (and a path
# handed to it absolute stays absolute only on other versions/hosts), so the same
# package appears as an absolute path on one host and a relative path on another. Comparing the strings alone would report the in-tree extension
# ABSENT on a host where it is registered — a FALSE-NULL (§11.4.201(6)) that
# silently reinstalls on every run. So a path entry matches its declaration when
# either side resolves to the same directory, or the basenames agree.
is_path_source() { # is_path_source <source> -> 0 when the source is a filesystem path
    case "$1" in npm:*|file:*|http:*|https:*|git:*|github:*|gitlab:*) return 1 ;; esac
    return 0
}

resolve_source() { # resolve_source <source> -> printable resolved form
    local s=$1
    is_path_source "$s" || { printf '%s' "$s"; return 0; }
    case "$s" in
        /*) printf '%s' "$s" ;;
        *)  printf '%s' "$ROOT_DIR/${s#./}" ;;
    esac
}

same_source() { # same_source <declared> <live-entry> -> 0 when they are one package
    local decl=$1 live=$2 r1 r2 b1 b2
    [ "$decl" = "$live" ] && return 0
    is_path_source "$decl" || return 1     # a registry entry is compared verbatim
    is_path_source "$live" || return 1     # npm:... never equals a path
    r1=$(resolve_source "$decl"); r2=$(resolve_source "$live")
    [ "$r1" = "$r2" ] && return 0
    # `pi list` prints the resolved absolute path under each entry, so realpath
    # equality catches a relative/absolute spelling pair without a basename guess.
    if [ -e "$r1" ] && [ -e "$r2" ]; then
        r1=$(cd -- "$r1" 2>/dev/null && pwd -P) || :
        r2=$(cd -- "$r2" 2>/dev/null && pwd -P) || :
        [ "$r1" = "$r2" ] && return 0
        return 1
    fi
    b1=$(basename -- "${decl%/}"); b2=$(basename -- "${live%/}")
    [ -n "$b1" ] && [ "$b1" = "$b2" ] && return 0
    return 1
}

in_settings() { # in_settings <live-settings-list> <source>
    local want=$2 line
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        same_source "$want" "$line" && return 0
    done <<<"$1"
    return 1
}

in_pi_list() { # in_pi_list <source>
    [ "$PI_LIST_RC" -eq 0 ] || return 1
    local want=$1 line
    while IFS= read -r line; do
        line=${line#  }; line=${line#  }; line=${line% }   # indent-stripped
        [ -n "$line" ] || continue
        same_source "$want" "$line" && return 0
    done <<<"$PI_LIST"
    return 1
}

# ── decision + action per row ───────────────────────────────────────────────
# ST[source]=status — the ONLY per-row state the group decision reads. A counter
# nobody reads is decoration (§11.4.201(8)), so no second parallel table exists.
declare -A ST=()
N_INSTALLED=0; N_SKIPPED=0; N_PRESENT=0
INSTALLED_SOURCES=""

emit() { # emit <source> <status> <detail>
    ST[$1]=$2
    [ "$QUIET" -eq 0 ] && printf 'RESULT %s %s %s\n' "$1" "$2" "$3"
    return 0
}

install_one() { # install_one <declared-source> — 0 installed+verified, 1 skipped
    local decl=$1 src=$1 out rc target
    if is_path_source "$src"; then
        target=$(resolve_source "$src")
        if [ ! -d "$target" ]; then
            # Declared, but its source is not on this host (yet). Never fatal and
            # never a pass: a declared `optional` path row exists precisely so the
            # declaration is COMPLETE before its source lands (§11.4.3
            # SKIP-with-reason, §11.4.201(1) — failing here would be a false refusal).
            emit "$decl" skipped "source-absent($target) — declared, the package directory does not exist on this host"
            N_SKIPPED=$((N_SKIPPED + 1))
            return 1
        fi
        src=$target        # install FROM the canonical location (§11.4.28(B))
    fi
    if [ ! -d "$SETTINGS_DIR" ]; then
        mkdir -p "$SETTINGS_DIR" 2>/dev/null || return 1
    fi
    # pi_env pins HOME and PI_CODING_AGENT_DIR, and in FIXTURE mode only (the resolved home is not the
    # caller's own HOME) also unsets the XDG location variables and the npm_config_* class: the pi CLI
    # reads and WRITES its own config, so without this a --home fixture run wrote into the real ~/.pi.
    out=$(pi_env timeout "$INSTALL_TIMEOUT" pi install "$src" </dev/null 2>&1); rc=$?
    if [ "$rc" -ne 0 ]; then
        emit "$decl" skipped "install-failed(rc=$rc) — recorded, not fatal (§11.4.3): $(printf '%s' "$out" | tail -n 1 | cut -c1-160)"
        N_SKIPPED=$((N_SKIPPED + 1))
        return 1
    fi
    return 0
}

if [ "$HAVE_PI" -eq 0 ]; then
    for _i in "${!R_SRC[@]}"; do
        emit "${R_SRC[$_i]}" unsupported "no pi CLI on PATH — no extension mechanism on this host (§11.4.280)"
    done
fi

LIVE_SETTINGS=""
if [ "$HAVE_PI" -eq 1 ]; then
    settings_packages
    LIVE_SETTINGS=$SP_LIST
    if [ "$SP_RC" -eq 2 ]; then
        for _i in "${!R_SRC[@]}"; do
            emit "${R_SRC[$_i]}" unverified "settings unreadable: $SETTINGS_PATH"
        done
        printf 'VERDICT:BLIND settings surface unreadable while pi is present: %s\n' "$SETTINGS_PATH"
        exit 2
    fi
    pi_list
fi

# GROUP_SAT[group]=1 once a member is present or installed. One satisfier is
# ENOUGH (§11.4.304(A), the §11.4.228 duplicate rule): the declared set must never
# force two remedies for one defect onto a host. Rows are visited in declaration
# order, so a `required` member always precedes its `alternate`.
declare -A GROUP_SAT=()

for _i in "${!R_SRC[@]}"; do
    src=${R_SRC[$_i]}
    [ -n "${ST[$src]:-}" ] && continue    # already classified (the no-pi arm)
    grp=${R_GROUP[$_i]}
    if [ "${GROUP_SAT[$grp]:-0}" -eq 1 ]; then
        emit "$src" skipped "group '$grp' is already satisfied by another declared member — not installed (one satisfier is enough)"
        continue
    fi
    if in_settings "$LIVE_SETTINGS" "$src"; then
        if in_pi_list "$src"; then
            emit "$src" present "settings.json + pi list"
            GROUP_SAT[$grp]=1
            N_PRESENT=$((N_PRESENT + 1))
        else
            # Registered but not listed: the two surfaces disagree. Never a pass.
            emit "$src" unverified "in settings.json but NOT in 'pi list' (surfaces disagree)"
        fi
        continue
    fi
    if [ "$MODE" = check ]; then
        emit "$src" missing "not registered (check mode — nothing installed)"
        N_SKIPPED=$((N_SKIPPED + 1))
        continue
    fi
    if install_one "$src"; then
        # Verify AFTER write on BOTH surfaces (§11.4.200 / §11.4.108 layer 3):
        # the install command's own exit status is not proof.
        settings_packages
        LIVE_SETTINGS=$SP_LIST
        if [ "$SP_RC" -eq 0 ] && in_settings "$LIVE_SETTINGS" "$src"; then
            PI_LIST_DONE=0
            pi_list
            if in_pi_list "$src"; then
                emit "$src" installed "verified in settings.json AND pi list"
                GROUP_SAT[$grp]=1
                N_INSTALLED=$((N_INSTALLED + 1))
                INSTALLED_SOURCES="${INSTALLED_SOURCES:+$INSTALLED_SOURCES,}$src"
            else
                emit "$src" unverified "installed but 'pi list' does not show it"
            fi
        else
            emit "$src" unverified "install reported success but settings.json does not carry it"
        fi
    fi
done

defect_of() { # defect_of <group> — the defect id the group prevents
    local g=$1
    for _i in "${!R_GROUP[@]}"; do
        [ "${R_GROUP[$_i]}" = "$g" ] && { printf '%s' "${R_DEFECT[$_i]}"; return 0; }
    done
    printf '%s' '-'
}

# ── group satisfaction (§11.4.228 duplicate rule: one member is enough) ─────
# A group is REQUIRED when at least one member is declared `required`; a group
# built only of `optional`/`alternate` members can never be counted missing —
# `optional` means "declare it, install it when it is absent, but do not fail the
# assertion on it" (the in-tree extension is declared before its source lands).
N_MISSING=0; N_SAT=0; N_REQ_GROUPS=0; N_OPT_GROUPS=0
for g in "${GRP_LIST[@]}"; do
    _sat=0; _required=0; _members=""
    for _i in "${!R_SRC[@]}"; do
        [ "${R_GROUP[$_i]}" = "$g" ] || continue
        src=${R_SRC[$_i]}
        _members="$_members $src"
        [ "${R_REQ[$_i]}" = required ] && _required=1
        case "${ST[$src]:-}" in present|installed) _sat=1 ;; esac
    done
    if [ "$_required" -eq 1 ]; then
        N_REQ_GROUPS=$((N_REQ_GROUPS + 1))
    else
        N_OPT_GROUPS=$((N_OPT_GROUPS + 1))
    fi
    if [ "$_sat" -eq 1 ]; then
        N_SAT=$((N_SAT + 1))
    elif [ "$_required" -eq 1 ]; then
        N_MISSING=$((N_MISSING + 1))
        printf 'GROUP-UNSATISFIED %s defect=%s members:%s\n' "$g" "$(defect_of "$g")" "$_members" >&2
    fi
done

printf 'SUMMARY required-groups=%d optional-groups=%d satisfied=%d missing=%d installed=%d present=%d skipped=%d mode=%s\n' \
    "$N_REQ_GROUPS" "$N_OPT_GROUPS" "$N_SAT" "$N_MISSING" "$N_INSTALLED" "$N_PRESENT" "$N_SKIPPED" "$MODE"

# ── RESTART-REQUIRED ───────────────────────────────────────────────────────
# A Pi session resolves its `packages` array when it STARTS and loads those
# extension modules into that process; a module installed while the session runs
# is not in the running process's module graph, so the capability is absent from
# THAT session no matter what settings.json now says. Reporting the install as
# done and saying nothing about the restart is how a host reads "installed" while
# the session keeps running without the extension — the shape that left the
# operator believing five subscriptions were pooled when one was
# (docs/multi_subscription/EXTENSION_OWNERSHIP.md).
if [ "$N_INSTALLED" -gt 0 ]; then
    printf 'RESTART-REQUIRED installed=%d sources=%s\n' "$N_INSTALLED" "$INSTALLED_SOURCES"
    printf 'RESTART-REQUIRED a Pi session loads its extensions at session start: start a NEW Pi session before relying on them (they are NOT active in the session that installed them)\n'
fi

if [ "$HAVE_PI" -eq 0 ]; then
    printf 'VERDICT:UNSUPPORTED no pi CLI on PATH — the declared set cannot be asserted here (latent, §11.4.96)\n'
    exit 5
fi
if [ "$N_MISSING" -eq 0 ]; then
    printf 'VERDICT:PASS every required group is satisfied\n'
    exit 0
fi
if [ "${PI_REQUIRED_PACKAGES_STRICT:-0}" = 1 ]; then
    printf 'VERDICT:FAIL %d required group(s) unsatisfied and PI_REQUIRED_PACKAGES_STRICT=1\n' "$N_MISSING"
    exit 1
fi
printf 'VERDICT:SKIP %d required group(s) unsatisfied and deferred — see the RESULT lines (never a pass, §11.4.3)\n' "$N_MISSING"
exit 3
