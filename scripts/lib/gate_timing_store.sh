#!/usr/bin/env bash
# scripts/lib/gate_timing_store.sh — append-only JSONL timing store for the sweep runner.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Gives scripts/verify-all-constitution-rules.sh one place to record, per executed
# check: wall time, exit status, verdict and tier. Read by scripts/gates/gate_timing_report.sh.
# Sourced, never executed. Function prefix gts_. (Roadmap-Item CON-PENDING-GATE-TIMING-STORE.)
#
# ── Functions ────────────────────────────────────────────────────────────────
#   gts_json_escape STR        print STR escaped for a JSON string body (control chars -> \u00XX,
#                              invalid UTF-8 dropped, length capped at 200)
#   gts_uint STR [MAX]         0 when STR is a plain unsigned decimal (no sign, no leading zero, <= MAX)
#   gts_default_store ROOT     print the per-user default store path for ROOT; 1 when no state dir exists
#   gts_probe FILE             create the directory, prove FILE can be appended to; 0 or 1
#   gts_tier ROOT RUNNER       print the tier of RUNNER's OWN `entry` row in config/full_suite_manifest.tsv
#                              (`default`|`heavy`), else `untiered`; never a paired test's tier, never `-`
#   gts_append FILE ID KIND RUNNER TIER VERDICT RC WALL_MS TIMEOUT_S HEAD   one line; 0 or 1
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   gts_probe/gts_append write to FILE only (one record = one write under flock when flock exists,
#   O_APPEND, never rewritten). The default location is OUTSIDE the swept tree:
#   ${XDG_STATE_HOME:-$HOME/.local/state}/helix-constitution/gate_timing/<name>-<hash of root>.jsonl
# ── Dependencies / Exit codes ────────────────────────────────────────────────
#   bash 4+, awk, coreutils (sha256sum), flock optional, iconv optional. A write failure or a non-numeric
#   numeric argument RETURNS 1; callers must not swallow it.
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.201(6), §11.4.273, config/full_suite_manifest.tsv (tier column), docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).

# gts_uint STR [MAX] — plain unsigned decimal, no leading zero (0 itself allowed), at most MAX (default 9999999999)
gts_uint() {
    local s="${1-}" max="${2:-9999999999}"
    case "$s" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#s}" -le 10 ] || return 1
    case "$s" in 0) return 0 ;; 0*) return 1 ;; esac
    [ "$s" -le "$max" ]
}

gts_json_escape() {
    local s="${1-}" c ch
    s="${s:0:200}"
    s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
    if [[ "$s" == *[[:cntrl:]]* ]]; then
        for c in $(seq 1 31) 127; do
            printf -v ch "\\x$(printf '%02x' "$c")"
            s="${s//"$ch"/$(printf '\\u%04x' "$c")}"
        done
    fi
    local t=""
    if command -v iconv >/dev/null 2>&1; then
        t="$(printf '%s' "$s" | iconv -f UTF-8 -t UTF-8 -c 2>/dev/null; true)"   # -c drops invalid bytes (and exits 1)
    fi
    if [ -z "$t" ] && [ -n "$s" ]; then t="$(printf '%s' "$s" | LC_ALL=C tr -cd '\040-\176')"; fi
    s="$t"
    printf '%s' "$s"
}

gts_default_store() {
    local root="${1:?gts_default_store needs a root}" state h name
    state="${XDG_STATE_HOME:-}"
    if [ -z "$state" ]; then
        [ -n "${HOME:-}" ] || return 1
        state="$HOME/.local/state"
    fi
    case "$state" in /*) ;; *) return 1 ;; esac
    h="$(printf '%s' "$root" | sha256sum 2>/dev/null | cut -c1-12)"
    [ -n "$h" ] || return 1
    name="$(basename -- "$root")"; name="$(printf '%s' "$name" | tr -c 'A-Za-z0-9._-' '_')"
    printf '%s/helix-constitution/gate_timing/%s-%s.jsonl' "$state" "${name:-root}" "$h"
}

gts_probe() {
    local f="${1:?gts_probe needs a file}" d
    d="$(dirname -- "$f")"
    mkdir -p -- "$d" 2>/dev/null || return 1
    { : >> "$f"; } 2>/dev/null || return 1
    return 0
}

gts_tier() {
    local root="${1:?}" runner="${2:-}" man t
    man="$root/config/full_suite_manifest.tsv"
    [ -r "$man" ] || { printf 'untiered'; return 0; }
    t="$(awk -F'\t' -v p="${runner#"$root"/}" '$1==p && $1 !~ /^#/ && $3=="entry" {print $4; exit}' "$man")"
    case "$t" in default|heavy) printf '%s' "$t" ;; *) printf 'untiered' ;; esac
}

gts_append() {
    local f="${1:?}" id="$2" kind="$3" runner="$4" tier="$5" verdict="$6" rc="$7" wall="$8" tmo="$9" head="${10:-unknown}" ts line
    gts_uint "$rc" 255 && gts_uint "$wall" && gts_uint "$tmo" || return 1
    ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    line="$(printf '{"ts":"%s","check_id":"%s","kind":"%s","runner":"%s","tier":"%s","verdict":"%s","rc":%s,"wall_ms":%s,"timeout_s":%s,"head":"%s"}' \
        "$ts" "$(gts_json_escape "$id")" "$(gts_json_escape "$kind")" "$(gts_json_escape "$runner")" \
        "$(gts_json_escape "$tier")" "$(gts_json_escape "$verdict")" "$rc" "$wall" "$tmo" "$(gts_json_escape "$head")")" || return 1
    if command -v flock >/dev/null 2>&1; then
        { flock -w 10 9 && printf '%s\n' "$line" >&9; } 2>/dev/null 9>>"$f" || return 1
    else
        { printf '%s\n' "$line" >> "$f"; } 2>/dev/null || return 1
    fi
    return 0
}
