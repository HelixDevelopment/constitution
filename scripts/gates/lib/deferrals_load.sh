#!/usr/bin/env bash
# deferrals_load.sh — one stream for the §11.4.227(A) deferral registry (speed wave S8, deferrals part).
#
# Usage:  deferrals_load.sh <gates-dir>          prints the registry on stdout
#         . deferrals_load.sh; deferrals_load <gates-dir>      (function form)
#
# Sources, in this order:
#   1. <gates-dir>/gate_ledger_deferrals.tsv   the baseline file, printed VERBATIM when present
#   2. <gates-dir>/deferrals.d/*.tsv           fragments, in C-locale file-name order; only DATA rows
#                                              (comment lines starting with '#' and blank lines are dropped)
# Why: concurrent pull requests that add a deferral row no longer edit one shared file; each adds a fragment
# file (convention: <seq>-<OWED-GATE-id>.tsv, the id coming from the allocator, never typed here).
# Exit: 0 stream printed; 2 BLIND (an unreadable gates dir, an unreadable baseline, a dangling-symlink baseline,
# a deferrals.d that is a symlink / not a directory / not readable+searchable, a failing directory scan, an
# unreadable or symlinked fragment, or no baseline file and no fragment data row). A header-only baseline is a legal registry (exit 0);
# an empty deferrals.d next to a baseline adds nothing and changes nothing.
# No rule is relaxed: the stream is the same registry the readers always saw.
deferrals_load() {
    local gdir="${1:-}" base frag_dir f nrows=0 ftotal=0 sep="" tmp
    [ -n "$gdir" ] && [ -d "$gdir" ] || { echo "deferrals_load: BLIND — gates dir not found: ${gdir:-<empty>}" >&2; return 2; }
    base="$gdir/gate_ledger_deferrals.tsv"
    frag_dir="$gdir/deferrals.d"
    tmp="$(mktemp)" || return 2
    if [ -L "$base" ] && [ ! -e "$base" ]; then
        rm -f -- "$tmp"; echo "deferrals_load: BLIND — baseline is a dangling symlink: $base" >&2; return 2 #MUT-DANGLE
    fi
    if [ -e "$frag_dir" ] || [ -L "$frag_dir" ]; then
        if [ -L "$frag_dir" ]; then rm -f -- "$tmp"; echo "deferrals_load: BLIND — deferrals.d is a symlink (refused): $frag_dir" >&2; return 2; fi #MUT-DIRLINK
        if [ ! -d "$frag_dir" ]; then rm -f -- "$tmp"; echo "deferrals_load: BLIND — deferrals.d is not a directory: $frag_dir" >&2; return 2; fi
        if [ ! -r "$frag_dir" ] || [ ! -x "$frag_dir" ]; then rm -f -- "$tmp"; echo "deferrals_load: BLIND — deferrals.d is not readable and searchable: $frag_dir" >&2; return 2; fi #MUT-DIRPERM
    fi
    if [ -f "$base" ]; then
        [ -r "$base" ] || { rm -f -- "$tmp"; echo "deferrals_load: BLIND — baseline unreadable: $base" >&2; return 2; }
        cat -- "$base" >> "$tmp"
        nrows=$((nrows + $(awk 'NF && $0 !~ /^#/ {n++} END {print n+0}' "$base")))
        if [ -s "$base" ] && [ "$(tail -c1 "$base" | od -An -c | tr -d ' ')" != '\n' ]; then sep=yes; fi
    fi
    if [ -d "$frag_dir" ]; then
        local fnrows list ps
        list="$(mktemp)" || { rm -f -- "$tmp"; return 2; }
        find "$frag_dir" -maxdepth 1 \( -type f -o -type l \) -name '*.tsv' -print0 2>/dev/null | LC_ALL=C sort -z > "$list" #MUT-ORDER
        ps=("${PIPESTATUS[@]}")
        if [ "${ps[0]}" -ne 0 ] || [ "${ps[1]}" -ne 0 ]; then #MUT-FINDRC
            rm -f -- "$tmp" "$list"; echo "deferrals_load: BLIND — scanning deferrals.d failed: $frag_dir" >&2; return 2
        fi
        while IFS= read -r -d '' f; do
            if [ -L "$f" ]; then rm -f -- "$tmp" "$list"; echo "deferrals_load: BLIND — fragment is a symlink (refused): $f" >&2; return 2; fi
            if [ ! -r "$f" ]; then rm -f -- "$tmp" "$list"; echo "deferrals_load: BLIND — fragment unreadable: $f" >&2; return 2; fi
            fnrows="$(awk 'NF && $0 !~ /^#/ {n++} END {print n+0}' "$f")"
            [ "$fnrows" -gt 0 ] || continue
            [ -n "$sep" ] && printf '\n' >> "$tmp" #MUT-NL
            sep=""
            awk 'NF && $0 !~ /^#/' "$f" >> "$tmp"
            ftotal=$((ftotal + fnrows))
        done < "$list"
        rm -f -- "$list"
        nrows=$((nrows + ftotal))
    fi
    if [ ! -f "$base" ] && [ "$ftotal" -eq 0 ]; then
        rm -f -- "$tmp"; echo "deferrals_load: BLIND — no baseline file and no fragment data row under $gdir" >&2; return 2 #MUT-BLIND
    fi
    cat -- "$tmp"; rm -f -- "$tmp"
}
# CLI form only when executed, never when sourced.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    [ "$#" -eq 1 ] || { echo "usage: deferrals_load.sh <gates-dir>" >&2; exit 2; }
    deferrals_load "$1"
fi
