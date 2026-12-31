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
# Exit: 0 stream printed; 2 BLIND (no baseline and no fragment data row, an unreadable gates dir, or a
# deferrals.d directory that yields no data row — an empty fragment directory is never a clean registry).
# No rule is relaxed: the stream is the same registry the readers always saw.
deferrals_load() {
    local gdir="${1:-}" base frag_dir f nrows=0 sep="" tmp
    [ -n "$gdir" ] && [ -d "$gdir" ] || { echo "deferrals_load: BLIND — gates dir not found: ${gdir:-<empty>}" >&2; return 2; }
    base="$gdir/gate_ledger_deferrals.tsv"
    frag_dir="$gdir/deferrals.d"
    tmp="$(mktemp)" || return 2
    if [ -f "$base" ]; then
        [ -r "$base" ] || { rm -f -- "$tmp"; echo "deferrals_load: BLIND — baseline unreadable: $base" >&2; return 2; }
        cat -- "$base" >> "$tmp"
        nrows=$((nrows + $(awk 'NF && $0 !~ /^#/ {n++} END {print n+0}' "$base")))
        if [ -s "$base" ] && [ "$(tail -c1 "$base" | od -An -c | tr -d ' ')" != '\n' ]; then sep=yes; fi
    fi
    if [ -d "$frag_dir" ]; then
        local ftotal=0 fnrows
        while IFS= read -r -d '' f; do
            fnrows="$(awk 'NF && $0 !~ /^#/ {n++} END {print n+0}' "$f")"
            [ "$fnrows" -gt 0 ] || continue
            [ -n "$sep" ] && printf '\n' >> "$tmp" #MUT-NL
            sep=""
            awk 'NF && $0 !~ /^#/' "$f" >> "$tmp"
            ftotal=$((ftotal + fnrows))
        done < <(find "$frag_dir" -maxdepth 1 -type f -name '*.tsv' -print0 | LC_ALL=C sort -z) #MUT-ORDER
        nrows=$((nrows + ftotal))
        # A deferrals.d that exists but contributes no data row is BLIND, whatever the baseline holds.
        if [ "$ftotal" -eq 0 ]; then
            rm -f -- "$tmp"; echo "deferrals_load: BLIND — $frag_dir holds no fragment data row (an empty fragment directory is not a clean registry)" >&2; return 2 #MUT-BLIND
        fi
    fi
    if [ "$nrows" -eq 0 ]; then
        rm -f -- "$tmp"; echo "deferrals_load: BLIND — no baseline and no fragment data row under $gdir" >&2; return 2
    fi
    cat -- "$tmp"; rm -f -- "$tmp"
}
# CLI form only when executed, never when sourced.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    [ "$#" -eq 1 ] || { echo "usage: deferrals_load.sh <gates-dir>" >&2; exit 2; }
    deferrals_load "$1"
fi
