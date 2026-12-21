#!/usr/bin/env bash
# scripts/lib/storage_budget.sh — §12.9 storage pre-flight: free-space floor
# per volume, byte budget per scratch area, and no-clone-in-scratch.
#
# Purpose
#   §12 covers memory (§12.6), dynamic build resources (§12.11) and thread
#   headroom (§12.12) but nothing about DISK, and §12.9 was cited by
#   Constitution.md without existing as normative text. The 2026-12-03 incident
#   (the host root filesystem at 100% because agent scratch defaulted to `/`) and
#   the consumer's own host_session_safety rules showed the missing rules are
#   substantive: a free-space floor checked BEFORE a build instead of discovered
#   mid-write, a byte budget per scratch area so one runaway job cannot fill the
#   disk, no full clone or worktree inside a scratch area, and a single wait for
#   background jobs instead of polling or spawning duplicates (the last is
#   normative text in §12.9, not a function of this library).
#
#   This library is the PRE-FLIGHT seam, not the runtime watcher: it measures and
#   refuses BEFORE the write starts. A long-running writer is guarded at run time
#   by the existing watcher scripts/codegraph/disk_tripwire.sh (§12.9 composes
#   with it; nothing here duplicates or replaces it).
#
# Usage
#   . "$(dirname "$0")/lib/storage_budget.sh"
#
#   # declared requirement, supplied by the consuming project (never invented here)
#   export STORAGE_FLOOR_MIN_BYTES=21474836480     # absolute floor, bytes
#   #   or:  export STORAGE_FLOOR_PCT=5             # percent of the measured volume total
#   export STORAGE_SCRATCH_MAX_BYTES=107374182400  # byte budget per scratch area
#
#   storage_preflight /var/lib/build "$PWD/.work/scratch" "$STORAGE_SCRATCH_MAX_BYTES"
#   storage_check_floor /var/lib/build              # floor only
#   storage_check_budget "$SCRATCH" 10737418240     # budget only
#   storage_check_no_clone "$SCRATCH"               # no clone/worktree inside
#   storage_free_bytes /var/lib/build               # prints free bytes
#   storage_dir_bytes  "$SCRATCH"                   # prints bytes used
#   storage_floor_bytes /var/lib/build              # prints the resolved floor
#
# Inputs (all consumer DATA, §11.4.35 — no project path, name or home dir here)
#   STORAGE_FLOOR_MIN_BYTES      absolute free-space floor in bytes (wins if set)
#   STORAGE_FLOOR_PCT            floor as a percentage of the MEASURED volume
#                                total, integer 1..99 (used only when the byte
#                                floor is unset; 100% is unsatisfiable by
#                                definition, so it is a configuration error)
#   STORAGE_SCRATCH_SCAN_DEPTH   how deep storage_check_no_clone looks for a
#                                `.git` entry under a scratch root (default 2)
#   STORAGE_VERBOSE=1            per-check explanatory lines on stderr
#
# Outputs
#   Query functions print one integer and nothing else on stdout.
#   storage_preflight prints a `key = value` report on stdout — the captured
#   evidence §11.4.6 requires — and diagnostics on stderr.
#
# Exit-code contract (stable; callers MAY rely on the numbers)
#   STORAGE_OK      = 0  the requirement is satisfied
#   STORAGE_FAIL    = 1  the requirement is VIOLATED (floor short, budget over,
#                        clone found in scratch)
#   STORAGE_USAGE   = 2  usage / configuration error (missing argument, no floor
#                        declared, non-integer or out-of-range value)
#   STORAGE_UNKNOWN = 3  cannot determine (no existing ancestor to measure, df/du
#                        failed, du saw only PART of the tree, or the clone scan
#                        could not complete). NEVER a pass: §11.4.201(4)
#                        conservative-safe default — a caller that cannot measure
#                        MUST refuse.
#   A caller MUST treat 2 and 3 as "not satisfied". Treating a non-zero as OK, or
#   folding 3 into 0, is the §11.4.201 FALSE-NULL bluff this contract prevents.
#
# Side-effects
#   None on the filesystem: no directory is created, nothing is written, nothing
#   is deleted. Only read-only `df` / `du` / `find` calls.
#
# Dependencies
#   bash >= 4, coreutils `df` + `du`; `find` for the clone scan.
#
# Cross-references
#   Constitution.md §12 / §12.6 / §12.9 / §12.11 / §12.12; §11.4.6, §11.4.35,
#   §11.4.201; scripts/lib/helix_work_dir.sh (where scratch SHOULD live);
#   scripts/codegraph/disk_tripwire.sh (the runtime pause-on-low-space watcher);
#   docs/scripts/storage_budget.md (the user guide);
#   tests/lib/test_storage_budget.sh (the behavioural test).

# The contract, as named values so callers and tests can cite them.
STORAGE_OK=0
STORAGE_FAIL=1
STORAGE_USAGE=2
STORAGE_UNKNOWN=3

_storage_diag() { printf 'storage_budget: %s\n' "$*" >&2; }
_storage_say()  { [ "${STORAGE_VERBOSE:-0}" = "1" ] && printf 'storage_budget: %s\n' "$*" >&2 || true; }

# _storage_norm VALUE -> the ONE validated parser for every number this library takes from outside (an environment value, a df or du
# field, a caller argument). Prints VALUE as a plain decimal integer with leading zeros stripped and returns 0; returns 1, printing
# nothing, for anything else: empty, a sign, whitespace, hex or any non-digit, and more than 18 significant digits (a value that does
# not fit in 2^63 wraps in $(( )) and errors in `[ ]`, which reads as false and fails open: review R3-3/R3-4/R3-7, section 11.4.201(4)).
# Leading zeros are accepted and read as DECIMAL (bash reads 050 as octal 40 in $(( )) and 08 as an error; review S2-1/S2-13), so every
# value is normalised here BEFORE any comparison or arithmetic; no caller does arithmetic on a raw value. The producers
# (_storage_df_field, storage_dir_bytes, storage_floor_bytes) print only values that are plain decimals below 2^63 (a 19-digit value
# that _storage_k_to_bytes can print, for example 9223372036854774784, is such a value although _storage_norm itself refuses more than
# 18 digits: review hdr_s4 F7), so every comparison below reads two plain decimals: a leading zero or an overlong raw number can reach a
# comparison only through _storage_norm.
_storage_norm() {
    case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac
    local s="${1#"${1%%[!0]*}"}"
    [ -n "$s" ] || s=0
    [ "${#s}" -le 18 ] || return 1
    printf '%s\n' "$s"
}
# _storage_is_uint VALUE -> 0 when VALUE passes _storage_norm
_storage_is_uint() { _storage_norm "${1:-}" >/dev/null; }
# _storage_k_to_bytes VALUE -> VALUE (1024-byte blocks) as bytes; 1 when VALUE is invalid or x1024 would exceed 2^63
_storage_k_to_bytes() {
    local n
    n="$( _storage_norm "${1:-}" )" || return 1
    [ "$n" -le 9007199254740991 ] || return 1
    printf '%s\n' "$(( n * 1024 ))"
}

# _storage_existing_ancestor PATH -> nearest existing directory, absolute and
# symlink-resolved. A relative PATH is anchored at the caller's cwd. Returns 1
# when nothing up the chain exists (including the root).
_storage_existing_ancestor() {
    local p="${1:-}"
    [ -n "$p" ] || return 1
    case "$p" in /*) : ;; *) p="$PWD/$p" ;; esac
    while :; do
        if [ -d "$p" ]; then ( cd "$p" 2>/dev/null && pwd -P ) && return 0; fi
        case "$p" in ''|/) return 1 ;; esac
        p="$( dirname -- "$p" 2>/dev/null )" || return 1
    done
}

# _storage_df_field avail|size PATH -> bytes as an integer.
# GNU coreutils `df -B1 --output=<field>` first (exact bytes); POSIX `df -Pk`
# (1024-byte blocks) as the fallback. Returns 1 when neither yields an integer.
_storage_df_field() {
    local what="${1:-}" path="${2:-}" col v n rc
    case "$what" in avail) col=4 ;; size) col=2 ;; *) return 1 ;; esac
    v="$( df -B1 --output="$what" -- "$path" 2>/dev/null | awk 'NR==2{print $1}' | tr -d '[:space:]' )"
    if n="$( _storage_norm "$v" )"; then printf '%s\n' "$n"; return 0; fi
    # an all-digit answer that the parser refuses (more than 18 digits) is a number this library cannot use: no second opinion is asked
    # from the POSIX form, which would turn an unusable measurement into a usable one (fail closed)
    case "$v" in ''|*[!0-9]*) : ;; *) return 1 ;; esac
    v="$( df -Pk -- "$path" 2>/dev/null | awk -v c="$col" 'NR==2{print $c}' | tr -d '[:space:]' )"
    if v="$( _storage_k_to_bytes "$v" )"; then printf '%s\n' "$v"; return 0; fi
    rc=1; return "$rc"
}

# storage_free_bytes PATH -> free bytes of the volume that holds PATH.
# A PATH that does not exist yet is the normal case for a build target, so the
# nearest existing ancestor is measured; rc 3 when no ancestor can be resolved.
storage_free_bytes() {
    local path="${1:-}" anc v
    [ -n "$path" ] || { _storage_diag "storage_free_bytes: path argument required"; return "$STORAGE_USAGE"; }
    if ! anc="$( _storage_existing_ancestor "$path" )"; then
        _storage_diag "storage_free_bytes: no existing ancestor for '$path' — cannot determine free space"
        return "$STORAGE_UNKNOWN"
    fi
    if ! v="$( _storage_df_field avail "$anc" )"; then
        _storage_diag "storage_free_bytes: df could not measure '$anc' — cannot determine free space"
        return "$STORAGE_UNKNOWN"
    fi
    _storage_say "free space on the volume holding '$path' (measured at '$anc') = $v bytes"
    printf '%s\n' "$v"
}

# storage_volume_total_bytes PATH -> total bytes of the volume that holds PATH.
storage_volume_total_bytes() {
    local path="${1:-}" anc v
    [ -n "$path" ] || { _storage_diag "storage_volume_total_bytes: path argument required"; return "$STORAGE_USAGE"; }
    if ! anc="$( _storage_existing_ancestor "$path" )"; then
        _storage_diag "storage_volume_total_bytes: no existing ancestor for '$path' — cannot determine the volume size"
        return "$STORAGE_UNKNOWN"
    fi
    if ! v="$( _storage_df_field size "$anc" )"; then
        _storage_diag "storage_volume_total_bytes: df could not measure '$anc' — cannot determine the volume size"
        return "$STORAGE_UNKNOWN"
    fi
    printf '%s\n' "$v"
}

# storage_dir_bytes DIR -> bytes used on disk by DIR (recursive), one integer.
# A DIR that does not exist holds 0 bytes — that is a fact, not a missing
# measurement, so it returns 0 rather than 3 (§11.4.201(1): a refusal on an
# absent scratch area would be a false positive).
#
# A PARTIAL du is not a measurement. `du` exits non-zero when it could not read
# part of the tree (a mode-000 subdirectory, a file that vanished mid-scan) and
# still prints an integer for what it did read. Taking only stdout therefore
# turns "could not measure 20 MiB of this scratch area" into "this scratch area
# is 2 MiB" — a FALSE-NULL that reads a 5.5x-over-budget tree as within budget
# (§11.4.201(6), §11.4.273). The `raw=...; rc=$?` form below is deliberate: a
# `du | awk | tr` pipeline reports the status of `tr`, never of `du`
# (§11.4.273(g)), so the exit status is captured from du itself on its own line.
storage_dir_bytes() {
    local dir="${1:-}" raw v rc
    [ -n "$dir" ] || { _storage_diag "storage_dir_bytes: directory argument required"; return "$STORAGE_USAGE"; }
    [ -e "$dir" ] || { printf '0\n'; return 0; }

    # GNU dialect: exact bytes.
    raw="$( du -s --block-size=1 -- "$dir" 2>/dev/null )"; rc=$?
    if [ "$rc" -ne 0 ] && [ -n "$raw" ]; then
        _storage_diag "storage_dir_bytes: du could not read all of '$dir' (du exit $rc) — a partial total is never a measurement"
        return "$STORAGE_UNKNOWN"
    fi
    if [ "$rc" -eq 0 ]; then
        v="$( printf '%s\n' "$raw" | awk 'NR==1{print $1}' | tr -d '[:space:]' )"
        if v="$( _storage_norm "$v" )"; then printf '%s\n' "$v"; return 0; fi
        _storage_diag "storage_dir_bytes: du produced no usable total for '$dir' — cannot determine its usage"
        return "$STORAGE_UNKNOWN"
    fi

    # Non-zero with NO output: this `du` does not support the GNU option form, so
    # fall back to POSIX 1024-byte blocks. Any non-zero status here is a failed or
    # partial measurement, and neither is a total.
    raw="$( du -sk -- "$dir" 2>/dev/null )"; rc=$?
    if [ "$rc" -ne 0 ]; then
        _storage_diag "storage_dir_bytes: du could not measure '$dir' (du exit $rc) — cannot determine its usage"
        return "$STORAGE_UNKNOWN"
    fi
    v="$( printf '%s\n' "$raw" | awk 'NR==1{print $1}' | tr -d '[:space:]' )"
    if v="$( _storage_k_to_bytes "$v" )"; then printf '%s\n' "$v"; return 0; fi
    _storage_diag "storage_dir_bytes: du produced no usable total for '$dir' — cannot determine its usage"
    return "$STORAGE_UNKNOWN"
}

# storage_floor_bytes PATH -> the floor the CONSUMER declared, in bytes.
# Nothing is invented here: with neither declaration the answer is a
# configuration error (2), never a house default (§11.4.6 / §12.9).
storage_floor_bytes() {
    local path="${1:-}" abs="${STORAGE_FLOOR_MIN_BYTES:-}" pct="${STORAGE_FLOOR_PCT:-}" total rc
    [ -n "$path" ] || { _storage_diag "storage_floor_bytes: path argument required"; return "$STORAGE_USAGE"; }
    if [ -n "$abs" ]; then
        abs="$( _storage_norm "$abs" )" || { _storage_diag "STORAGE_FLOOR_MIN_BYTES must be a plain non-negative decimal integer of at most 18 digits (got '$abs')"; return "$STORAGE_USAGE"; }
        printf '%s\n' "$abs"
        return 0
    fi
    if [ -n "$pct" ]; then
        pct="$( _storage_norm "$pct" )" || { _storage_diag "STORAGE_FLOOR_PCT must be a plain integer percentage (got '$pct')"; return "$STORAGE_USAGE"; }
        if [ "$pct" -lt 1 ] || [ "$pct" -gt 99 ]; then
            _storage_diag "STORAGE_FLOOR_PCT must be 1..99 (got '$pct'): 0 declares no floor and 100% free is unsatisfiable"
            return "$STORAGE_USAGE"
        fi
        total="$( storage_volume_total_bytes "$path" )"; rc=$?
        [ "$rc" -eq 0 ] || return "$rc"
        # total x pct must not wrap: above 2^63/pct the product is not a measurement (pct is 1..99 here, so the division is safe, and
        # the bound is exact for THIS percentage, not the worst case of 99: review hdr_s4 F6)
        [ "$total" -le $(( 9223372036854775807 / pct )) ] || { _storage_diag "storage_floor_bytes: volume total '$total' too large for a percentage floor"; return "$STORAGE_UNKNOWN"; }
        printf '%s\n' "$(( total * pct / 100 ))"
        return 0
    fi
    _storage_diag "no free-space floor declared: set STORAGE_FLOOR_MIN_BYTES or STORAGE_FLOOR_PCT (this library invents no threshold)"
    return "$STORAGE_USAGE"
}

# storage_check_floor PATH -> 0 when free >= the declared floor, 1 when short.
storage_check_floor() {
    local path="${1:-}" floor free rc
    floor="$( storage_floor_bytes "$path" )"; rc=$?
    [ "$rc" -eq 0 ] || return "$rc"
    free="$( storage_free_bytes "$path" )"; rc=$?
    [ "$rc" -eq 0 ] || return "$rc"
    if [ "$free" -lt "$floor" ]; then
        _storage_diag "free-space floor VIOLATED for '$path': free=$free bytes, floor=$floor bytes, short by $(( floor - free )) bytes"
        return "$STORAGE_FAIL"
    fi
    _storage_say "free-space floor satisfied for '$path': free=$free bytes, floor=$floor bytes"
    return "$STORAGE_OK"
}

# storage_check_budget DIR MAX_BYTES -> 0 when DIR uses <= MAX_BYTES, 1 when over.
# MAX_BYTES is the consumer's declared per-scratch-area budget (§11.4.35).
storage_check_budget() {
    local dir="${1:-}" cap="${2:-}" used rc
    [ -n "$dir" ] || { _storage_diag "storage_check_budget: directory argument required"; return "$STORAGE_USAGE"; }
    cap="$( _storage_norm "$cap" )" || { _storage_diag "storage_check_budget: budget must be a plain non-negative decimal integer of at most 18 digits (got '$cap')"; return "$STORAGE_USAGE"; }
    used="$( storage_dir_bytes "$dir" )"; rc=$?
    [ "$rc" -eq 0 ] || return "$rc"
    if [ "$used" -gt "$cap" ]; then
        _storage_diag "scratch byte budget EXCEEDED for '$dir': used=$used bytes, budget=$cap bytes, over by $(( used - cap )) bytes"
        return "$STORAGE_FAIL"
    fi
    _storage_say "scratch byte budget satisfied for '$dir': used=$used bytes, budget=$cap bytes"
    return "$STORAGE_OK"
}

# _storage_is_clone_root DIR -> 0 when DIR is a git clone or worktree root.
# A full clone carries a `.git` DIRECTORY; a `git worktree` carries a `.git`
# FILE. Both are a copy (or a share) of a whole repository and are what §12.9
# forbids inside a scratch area.
_storage_is_clone_root() {
    local d="${1:-}"
    [ -n "$d" ] && [ -d "$d" ] || return 1
    [ -d "$d/.git" ] && return 0
    [ -f "$d/.git" ] && return 0
    return 1
}

# storage_check_no_clone SCRATCH_ROOT [CANDIDATE...] -> 0 clean, 1 clone found.
# With no CANDIDATE the whole SCRATCH_ROOT is scanned (bounded by
# STORAGE_SCRATCH_SCAN_DEPTH); with CANDIDATEs only those paths are judged.
# Offending paths are printed on stdout so the refusal is actionable.
#
# "Could not look" is NOT "clean". A `find` that exits non-zero could not walk
# part of the tree (an unreadable subdirectory), so its silence about the part it
# never saw proves nothing: the answer is 3 (cannot determine), never 0. §12.9's
# own text forbids collapsing 3 into 0, so the scan status is captured and a
# non-zero status is a refusal-to-answer, not a pass (§11.4.201(4)).
storage_check_no_clone() {
    local root="${1:-}" depth="${STORAGE_SCRATCH_SCAN_DEPTH:-2}" p found=0 scan="" src=0
    [ -n "$root" ] || { _storage_diag "storage_check_no_clone: scratch root argument required"; return "$STORAGE_USAGE"; }
    depth="$( _storage_norm "$depth" )" || { _storage_diag "STORAGE_SCRATCH_SCAN_DEPTH must be a plain non-negative decimal integer of at most 18 digits (got '$depth')"; return "$STORAGE_USAGE"; }
    shift || true

    if [ "$#" -gt 0 ]; then
        for p in "$@"; do
            [ -n "$p" ] || continue
            if _storage_is_clone_root "$p"; then printf '%s\n' "$p"; found=1; continue; fi
            # _storage_is_clone_root answers "not a clone" both when the path is
            # genuinely clone-free AND when the path cannot be inspected. The
            # second case is unknown, never clean.
            if [ -d "$p" ] && { [ ! -r "$p" ] || [ ! -x "$p" ]; }; then
                _storage_diag "storage_check_no_clone: cannot inspect '$p' (not readable/searchable) — cannot determine whether it is a clone"
                return "$STORAGE_UNKNOWN"
            fi
        done
    else
        [ -d "$root" ] || { _storage_say "scratch root '$root' does not exist yet: it holds no clone"; return "$STORAGE_OK"; }
        scan="$( find "$root" -maxdepth "$depth" -name .git -print 2>/dev/null )"; src=$?
        if [ "$src" -ne 0 ]; then
            _storage_diag "storage_check_no_clone: find could not complete the scan of '$root' (find exit $src) — cannot determine whether a clone lives there"
            return "$STORAGE_UNKNOWN"
        fi
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            printf '%s\n' "$p"
            found=1
        done <<EOF
$( printf '%s\n' "$scan" | while IFS= read -r g; do [ -n "$g" ] || continue; dirname -- "$g"; done | sort -u )
EOF
    fi

    if [ "$found" -ne 0 ]; then
        _storage_diag "a full clone or a linked worktree lives in the scratch area '$root': a clone is a copy of a whole repository and does not belong in disposable scratch (§12.9)"
        return "$STORAGE_FAIL"
    fi
    _storage_say "no clone or worktree at the root of scratch area '$root'"
    return "$STORAGE_OK"
}

# storage_preflight VOLUME_PATH [SCRATCH_DIR [MAX_BYTES]] -> the single seam.
# Checks the floor on VOLUME_PATH, then (when given) the byte budget and the
# no-clone rule on SCRATCH_DIR. Prints a `key = value` report on stdout: the
# captured evidence that the check ran and what it measured (§11.4.6).
storage_preflight() {
    local vol="${1:-}" scratch="${2:-}" cap="${3:-}" rc=0
    local free floor used="" budget="" clones="" result="OK"
    [ -n "$vol" ] || { _storage_diag "storage_preflight: volume path argument required"; return "$STORAGE_USAGE"; }

    floor="$( storage_floor_bytes "$vol" )"; rc=$?
    [ "$rc" -eq 0 ] || { _storage_diag "storage_preflight: no usable free-space floor for '$vol'"; return "$rc"; }
    free="$( storage_free_bytes "$vol" )"; rc=$?
    [ "$rc" -eq 0 ] || { _storage_diag "storage_preflight: cannot measure free space for '$vol'"; return "$rc"; }

    if [ -n "$scratch" ]; then
        used="$( storage_dir_bytes "$scratch" )"; rc=$?
        [ "$rc" -eq 0 ] || { _storage_diag "storage_preflight: cannot measure scratch usage for '$scratch'"; return "$rc"; }
        budget="${cap:-${STORAGE_SCRATCH_MAX_BYTES:-}}"
        if [ -n "$budget" ]; then
            budget="$( _storage_norm "$budget" )" || { _storage_diag "storage_preflight: budget must be a plain non-negative decimal integer of at most 18 digits (got '$budget')"; return "$STORAGE_USAGE"; }
        fi
    fi

    printf 'volume        = %s\n' "$vol"
    printf 'free_bytes    = %s\n' "$free"
    printf 'floor_bytes   = %s\n' "$floor"
    if [ -n "$scratch" ]; then printf 'scratch       = %s\n' "$scratch"; fi
    if [ -n "$used" ];    then printf 'scratch_bytes = %s\n' "$used"; fi
    if [ -n "$budget" ];  then printf 'budget_bytes  = %s\n' "$budget"; fi

    if [ "$free" -lt "$floor" ]; then
        _storage_diag "free-space floor VIOLATED for '$vol': free=$free bytes, floor=$floor bytes"
        result="VIOLATED-FLOOR"
    fi

    if [ -n "$scratch" ] && [ -n "$budget" ] && [ "$used" -gt "$budget" ]; then
        _storage_diag "scratch byte budget EXCEEDED for '$scratch': used=$used bytes, budget=$budget bytes"
        result="VIOLATED-BUDGET"
    fi

    if [ -n "$scratch" ]; then
        # NOTE: capture the status in the same statement as the call. `if ! x; then rc=$?`
        # records the status of the negation (always 0), which silently turned a
        # clone-in-scratch refusal into a pass.
        clones="$( storage_check_no_clone "$scratch" )"; rc=$?
        if [ "$rc" -ne 0 ]; then
            case "$rc" in
                "$STORAGE_FAIL")    _storage_diag "clone/worktree found in the scratch area '$scratch'"; result="VIOLATED-CLONE" ;;
                *)                  return "$rc" ;;
            esac
        fi
        if [ -n "$clones" ]; then printf 'clone_paths   = %s\n' "$( printf '%s' "$clones" | tr '\n' ' ' )"; fi
    fi

    printf 'result        = %s\n' "$result"
    if [ "$result" = "OK" ]; then return "$STORAGE_OK"; fi
    return "$STORAGE_FAIL"
}
