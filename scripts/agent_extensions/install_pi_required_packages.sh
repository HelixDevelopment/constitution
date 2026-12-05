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
#   <settings.json> — read (never written) for the live `packages` array.
#   `pi` on PATH — the installer, and `pi list` for the second verification
#     surface. With no `pi` on PATH the run is SKIP (3) with reason
#     `unsupported: no pi CLI` — never PASS (§11.4.280).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout, one line per declared row:
#     RESULT <source> <status> <detail>
#       status ∈ present | installed | missing | skipped | unverified | unsupported
#     SUMMARY required-groups=<n> satisfied=<n> missing=<n> installed=<n> skipped=<n>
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

set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
DATA_FILE=${HELIX_PI_REQUIRED_PACKAGES_FILE:-$SELF_DIR/pi_required_packages.tsv}

HOME_DIR=${HOME:-}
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
        required|alternate) ;;
        *) die_usage "row '$_src' has requirement='$_req' (closed set: required|alternate)" ;;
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
    if out=$(timeout "$LIST_TIMEOUT" pi list </dev/null 2>/dev/null); then
        PI_LIST=$out; PI_LIST_RC=0
    fi
}

# in_settings <source> / in_pi_list <source>
in_settings() { case $'\n'"$1"$'\n' in *$'\n'"$2"$'\n'*) return 0 ;; esac; return 1; }
in_pi_list() {
    [ "$PI_LIST_RC" -eq 0 ] || return 1
    printf '%s\n' "$PI_LIST" | tr -d ' ' | grep -qxF -- "$1"
}

# ── decision + action per row ───────────────────────────────────────────────
# ST[source]=status — the ONLY per-row state the group decision reads. A counter
# nobody reads is decoration (§11.4.201(8)), so no second parallel table exists.
declare -A ST=()
N_INSTALLED=0; N_SKIPPED=0; N_PRESENT=0

emit() { # emit <source> <status> <detail>
    ST[$1]=$2
    [ "$QUIET" -eq 0 ] && printf 'RESULT %s %s %s\n' "$1" "$2" "$3"
    return 0
}

install_one() { # install_one <source> — 0 installed+verified, 1 skipped
    local src=$1 out rc
    if [ ! -d "$SETTINGS_DIR" ]; then
        mkdir -p "$SETTINGS_DIR" 2>/dev/null || return 1
    fi
    out=$(timeout "$INSTALL_TIMEOUT" pi install "$src" </dev/null 2>&1); rc=$?
    if [ "$rc" -ne 0 ]; then
        emit "$src" skipped "install-failed(rc=$rc) — recorded, not fatal (§11.4.3): $(printf '%s' "$out" | tail -n 1 | cut -c1-160)"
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
N_MISSING=0; N_SAT=0
for g in "${GRP_LIST[@]}"; do
    _sat=0; _required=0; _members=""
    for _i in "${!R_SRC[@]}"; do
        [ "${R_GROUP[$_i]}" = "$g" ] || continue
        src=${R_SRC[$_i]}
        _members="$_members $src"
        [ "${R_REQ[$_i]}" = required ] && _required=1
        case "${ST[$src]:-}" in present|installed) _sat=1 ;; esac
    done
    if [ "$_sat" -eq 1 ]; then
        N_SAT=$((N_SAT + 1))
    elif [ "$_required" -eq 1 ]; then
        N_MISSING=$((N_MISSING + 1))
        printf 'GROUP-UNSATISFIED %s defect=%s members:%s\n' "$g" "$(defect_of "$g")" "$_members" >&2
    fi
done

printf 'SUMMARY required-groups=%d satisfied=%d missing=%d installed=%d present=%d skipped=%d mode=%s\n' \
    "${#GRP_LIST[@]}" "$N_SAT" "$N_MISSING" "$N_INSTALLED" "$N_PRESENT" "$N_SKIPPED" "$MODE"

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
