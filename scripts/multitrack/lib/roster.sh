# shellcheck shell=sh
# =============================================================================
# scripts/multitrack/lib/roster.sh - the ONE source of truth for the multitrack alias roster.
#
# Purpose: every consumer of the alias roster (multitrack_alias_orchestrator.sh, multitrack_resolve_worktree.sh,
#   multitrack_balance.sh) parses it through these functions, so one config means one roster everywhere (round-5
#   finding IR5-3: a second tolerant parser disagreed with the orchestrator in 12 of 15 configs).
# Usage (source it, POSIX sh):
#   . scripts/multitrack/lib/roster.sh
#   mt_roster_from_config <cfg>       -> stdout "name<TAB>kind" lines; rc 0 parsed, 1 unreadable/awk missing,
#                                        3 rejected (stderr names the line), 4 the config has no top-level aliases key
#   mt_roster_from_env <value>        -> same output; rc 0 parsed, 3 rejected (bare name, unknown kind, duplicate, blank)
#   mt_roster_d20_filter              -> stdin "name<TAB>kind" -> stdout without claude1..claude5 unless
#                                        MT_ALLOW_NATIVE_CLAUDE_ALIASES is exactly "1"; every drop is named on stderr
#   mt_roster_is_d20_name <name>      -> rc 0 when the name, with surrounding blanks trimmed, is one of claude1..claude5
#                                        (operator decision D20), or when it contains a '/' (a path, fail-closed)
# Inputs: MT_ALLOW_NATIVE_CLAUDE_ALIASES (only for the D20 filter); MT_ROSTER_AWK overrides the parser path (tests).
# Outputs: stdout records, stderr diagnostics.  awk runs with LC_ALL=C (byte semantics, so the UTF-8 BOM check sees 3 bytes).  Side-effects: none.  Dependencies: awk.
# D20 (operator decision 2026-12-03, verbatim): "Do not trigger or use any of Claude Toolkit claude native aliases
#   (claude1, claude2, claude3, claude4, claude5) since we are using them now heavily on different project(s) !!!".
#   The D20 filter is applied by the consumers that SELECT or SPAWN aliases (orchestrator, balance), for every roster
#   source.  The worktree resolver does not filter: it maps a session that is already running to its worktree.
#   Whether an explicit roster may name a native without the opt-in is operator decision OD-3; until it is recorded the
#   conservative reading (drop, named on stderr) applies.
# Cross-references: docs/qa/claude_live/THREAT_BOUNDARY.md; scripts/multitrack/test_multitrack_roster_module.sh;
#   scripts/multitrack/test_multitrack_roster_parity.sh; docs/manuals/multitrack_manual.md (roster section).
# =============================================================================

_mt_roster_awk() {
    if [ -n "${MT_ROSTER_AWK:-}" ]; then printf '%s' "$MT_ROSTER_AWK"; return 0; fi
    if [ -n "${MT_ROSTER_LIB_DIR:-}" ]; then printf '%s/roster_parse.awk' "$MT_ROSTER_LIB_DIR"; return 0; fi
    return 1
}

mt_roster_from_config() {
    _mr_cfg=${1:-}
    [ -n "$_mr_cfg" ] && [ -r "$_mr_cfg" ] || { echo "roster: config not readable: ${_mr_cfg:-<none>}" >&2; return 1; }
    _mr_awk=$(_mt_roster_awk) && [ -r "$_mr_awk" ] || { echo "roster: parser not found (MT_ROSTER_LIB_DIR unset?)" >&2; return 1; }
    command -v awk >/dev/null 2>&1 || { echo "roster: awk not found" >&2; return 1; }
    LC_ALL=C awk -v mode=config -f "$_mr_awk" "$_mr_cfg"
}

mt_roster_from_env() {
    _mr_awk=$(_mt_roster_awk) && [ -r "$_mr_awk" ] || { echo "roster: parser not found (MT_ROSTER_LIB_DIR unset?)" >&2; return 1; }
    command -v awk >/dev/null 2>&1 || { echo "roster: awk not found" >&2; return 1; }
    printf '%s' "${1:-}" | LC_ALL=C awk -v mode=env -f "$_mr_awk"
}

mt_roster_is_d20_name() {
    # Round-2 review F5: blanks around the name (space, tab, CR, LF) are trimmed first, so ' claude3' and 'claude3<CR>'
    # are still claude3; a '/' anywhere in a name position is fail-closed (rc 0), because a path such as './claude3' or
    # '/x/bin/claude3' runs the launcher it names.  Both rules live here so every caller (the D20 filter, the balancer)
    # gets them.  Blanks inside a name are not trimmed ('claude 3' is not claude3).
    _mr_d=${1:-}
    while :; do
        case "$_mr_d" in
            [[:space:]]*) _mr_d=${_mr_d#?} ;;
            *[[:space:]]) _mr_d=${_mr_d%?} ;;
            *) break ;;
        esac
    done
    case "$_mr_d" in */*) return 0 ;; esac
    case "$_mr_d" in claude1|claude2|claude3|claude4|claude5) return 0 ;; esac
    return 1
}

mt_roster_d20_filter() {
    while IFS='	' read -r _mr_n _mr_k || [ -n "$_mr_n" ]; do
        [ -n "$_mr_n" ] || continue
        if mt_roster_is_d20_name "$_mr_n" && [ "${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-}" != "1" ]; then
            echo "roster: D20: alias $_mr_n dropped (operator decision D20; set MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 to use it)" >&2
            continue
        fi
        printf '%s\t%s\n' "$_mr_n" "$_mr_k"
    done
}

# Set the parser location from this file's own path when sourced from bash (BASH_SOURCE); POSIX sh callers set
# MT_ROSTER_LIB_DIR themselves before sourcing.
if [ -z "${MT_ROSTER_LIB_DIR:-}" ] && [ -n "${BASH_SOURCE:-}" ]; then
    case "$BASH_SOURCE" in */*) MT_ROSTER_LIB_DIR=${BASH_SOURCE%/*} ;; *) MT_ROSTER_LIB_DIR=. ;; esac
fi
