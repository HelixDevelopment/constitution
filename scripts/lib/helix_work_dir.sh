#!/usr/bin/env bash
# scripts/lib/helix_work_dir.sh — resolve the project's WORK-DATA root.
#
# Purpose
#   The host's root filesystem filled to 100% on 2026-12-03 because agent
#   scratch, logs, evidence and temp dirs defaulted to `/` (operator decision
#   D17). This library gives every Helix script ONE resolved place for large,
#   disposable work data, with an explicit override, so nothing large ever has
#   to land on `/` again.
#
# Usage
#   . "$(dirname "$0")/lib/helix_work_dir.sh"      # or source from any script
#   helix_work_dir                                  # prints the resolved root
#   helix_work_subdir evidence                      # prints <root>/evidence (creates it)
#   helix_tmp_dir                                   # prints a per-run temp dir (creates it)
#   helix_work_report                               # prints the resolution + provenance
#
# Resolution order (first match wins; every step recorded for the report)
#   1. $HELIX_WORK_DIR                        explicit operator/project override
#   2. $HELIX_WORK_DIR_FILE                   a file whose first non-empty line is the root
#   3. <project>/.helix/work                   project-local (git-ignored by convention)
#   4. /mnt/DATA7TB/helix-work                 the host's large volume (D17), if it exists
#   5. /mnt/DATA1TB/helix-work                 second large volume, if it exists
#   6. ${TMPDIR}                               whatever the caller's TMPDIR says, if writable
#   7. <project>/.helix/work                   last resort on the same filesystem as the project
#
# Inputs
#   HELIX_WORK_DIR, HELIX_WORK_DIR_FILE, HELIX_PROJECT_ROOT (optional),
#   TMPDIR (fallback only).
#
# Outputs
#   Prints an absolute path on stdout; exit 0 on success. Diagnostics on stderr
#   only when HELIX_WORK_VERBOSE=1. Never writes outside the resolved root.
#
# Side-effects
#   Creates the resolved root (mode 0700) and any subdirectory you ask for.
#   Creates one temp dir per call of helix_tmp_dir, registered for cleanup with
#   the caller's traps (EXIT/INT/TERM/HUP) via helix_tmp_cleanup.
#
# Dependencies
#   bash >= 4, coreutils, and (for step 1 validation) a writable directory.
#
# Cross-references
#   Operator decision D17 (storage relocation) in docs/jev/DECISIONS.md;
#   canon §11.4.287 (destructive-path safety — every removal is ${VAR:?}-guarded);
#   docs/scripts/helix_work_dir.md (external user guide);
#   scripts/lib/tmp_run_dir.sh (per-run TMPDIR jail for tests).

# Resolve the project root without trusting $PWD (§11.4.6): walk up from this
# file's directory to the nearest directory that looks like a project root.
_helix_wd_project_root() {
    if [ -n "${HELIX_PROJECT_ROOT:-}" ]; then
        ( cd "${HELIX_PROJECT_ROOT}" 2>/dev/null && pwd -P ) && return 0
    fi
    local d
    d="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )" || return 1
    while [ -n "$d" ] && [ "$d" != "/" ]; do
        if [ -e "$d/.git" ] || [ -e "$d/Constitution.md" ] || [ -e "$d/helix-deps.yaml" ]; then
            printf '%s\n' "$d"
            return 0
        fi
        d="$( dirname "$d" )"
    done
    printf '%s\n' "$( cd "$( dirname "${BASH_SOURCE[0]}" )/../.." && pwd -P )"
}

_helix_wd_usable() {   # a candidate root is usable when it exists or can be created AND is writable
    local p="${1:-}"
    [ -n "$p" ] || return 1
    case "$p" in /*) : ;; *) return 1 ;; esac      # absolute only — a relative root is a bug
    [ -d "$p" ] || mkdir -p "$p" 2>/dev/null || return 1
    [ -w "$p" ] || return 1
    return 0
}

_helix_wd_say() { [ "${HELIX_WORK_VERBOSE:-0}" = "1" ] && printf 'helix-work-dir: %s\n' "$*" >&2 || true; }

helix_work_report() {
    local i=0
    printf 'resolved : %s\n' "$( helix_work_dir )"
    printf 'source   : %s\n' "${HELIX_WORK_SOURCE:-unknown}"
    printf 'tried    :\n'
    for i in "${HELIX_WORK_TRIED[@]:-}"; do printf '  - %s\n' "$i"; done
}

helix_work_dir() {
    local project cand
    HELIX_WORK_TRIED=()
    project="$(_helix_wd_project_root)"

    # 1. explicit override
    if [ -n "${HELIX_WORK_DIR:-}" ]; then
        HELIX_WORK_TRIED+=("HELIX_WORK_DIR=${HELIX_WORK_DIR}")
        if _helix_wd_usable "${HELIX_WORK_DIR}"; then
            HELIX_WORK_SOURCE="HELIX_WORK_DIR"
            ( cd "${HELIX_WORK_DIR}" && pwd -P )
            return 0
        fi
        _helix_wd_say "HELIX_WORK_DIR=${HELIX_WORK_DIR} is not a usable absolute writable directory; falling through"
    fi

    # 2. pointer file
    if [ -n "${HELIX_WORK_DIR_FILE:-}" ] && [ -r "${HELIX_WORK_DIR_FILE}" ]; then
        cand="$( sed -n '1{/^[[:space:]]*$/d;p;q}' "${HELIX_WORK_DIR_FILE}" 2>/dev/null )"
        HELIX_WORK_TRIED+=("HELIX_WORK_DIR_FILE=${HELIX_WORK_DIR_FILE} -> ${cand:-<empty>}")
        if _helix_wd_usable "$cand"; then
            HELIX_WORK_SOURCE="HELIX_WORK_DIR_FILE"
            ( cd "${cand:?}" && pwd -P )
            return 0
        fi
    fi

    # 3-5. well-known large volumes, project-local, then TMPDIR
    for cand in \
        "${project:-}/.helix/work" \
        "/mnt/DATA7TB/helix-work" \
        "/mnt/DATA1TB/helix-work" \
        "${TMPDIR:-}"
    do
        [ -n "$cand" ] || continue
        HELIX_WORK_TRIED+=("candidate ${cand}")
        if _helix_wd_usable "$cand"; then
            HELIX_WORK_SOURCE="candidate:${cand}"
            ( cd "$cand" && pwd -P )
            return 0
        fi
    done

    # 7. last resort: project-local (created above unless everything failed)
    cand="${project:-}/.helix/work"
    HELIX_WORK_TRIED+=("last-resort ${cand}")
    mkdir -p "$cand" 2>/dev/null || { printf 'helix_work_dir: no usable work directory (tried %s)\n' "${HELIX_WORK_TRIED[*]}" >&2; return 1; }
    HELIX_WORK_SOURCE="last-resort:${cand}"
    ( cd "$cand" && pwd -P )
}

# helix_work_subdir NAME — absolute path of a named subdirectory, created 0700.
helix_work_subdir() {
    local name="${1:?helix_work_subdir: name required}" root d
    case "$name" in */*|.|..) printf 'helix_work_subdir: invalid name %s\n' "$name" >&2; return 2 ;; esac
    root="$( helix_work_dir )" || return 1
    d="$root/$name"
    mkdir -p "$d" 2>/dev/null || return 1
    chmod 700 "$d" 2>/dev/null || true
    printf '%s\n' "$d"
}

# helix_tmp_dir [PREFIX] — a fresh per-run temp dir inside <work>/tmp,
# registered for removal on EXIT/INT/TERM/HUP.
HELIX_TMP_DIRS=()
helix_tmp_cleanup() {
    local d
    for d in "${HELIX_TMP_DIRS[@]:-}"; do
        [ -n "$d" ] || continue
        case "$d" in
            */tmp/*) [ -d "$d" ] && rm -rf -- "${d:?}" 2>/dev/null || true ;;
        esac
    done
    HELIX_TMP_DIRS=()
}

helix_tmp_dir() {
    local prefix="${1:-helix}" base d
    base="$( helix_work_subdir tmp )" || return 1
    d="$( mktemp -d "$base/$prefix.XXXXXXXX" )" || return 1
    HELIX_TMP_DIRS+=("$d")
    # Install the cleanup traps once; callers may add their own afterwards.
    if [ "${HELIX_TMP_TRAPPED:-0}" != "1" ]; then
        trap 'helix_tmp_cleanup' EXIT INT TERM HUP
        HELIX_TMP_TRAPPED=1
    fi
    printf '%s\n' "$d"
}
