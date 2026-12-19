#!/usr/bin/env bash
# scripts/lib/gate_timing_store.sh — append-only JSONL timing store for the sweep runner.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Gives scripts/verify-all-constitution-rules.sh one place to record, per executed
# check: wall time, exit status, verdict and tier. Read by scripts/gates/gate_timing_report.sh.
# Sourced, never executed. Function prefix gts_. (Roadmap-Item CON-PENDING-GATE-TIMING-STORE.)
#
# ── Functions ────────────────────────────────────────────────────────────────
#   gts_json_escape STR        print STR escaped for a JSON string body
#   gts_probe FILE             create the directory, prove FILE can be appended to; 0 or 1
#   gts_tier ROOT RUNNER PAIRED  print the manifest tier of RUNNER (else PAIRED), else `untiered`
#   gts_append FILE ID KIND RUNNER TIER VERDICT RC WALL_MS TIMEOUT_S HEAD   one line; 0 or 1
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   gts_probe/gts_append write to FILE only (one O_APPEND write per record, never rewritten).
#   The default location is the gitignored `.gate_timing/` of the swept root.
# ── Dependencies / Exit codes ────────────────────────────────────────────────
#   bash 4+, awk, sed, coreutils. A write failure RETURNS 1; callers must not swallow it.
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.201(6), §11.4.273, config/full_suite_manifest.tsv (tier column), docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).

gts_json_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr -d '\000-\037'; }

gts_probe() {
    local f="${1:?gts_probe needs a file}" d
    d="$(dirname -- "$f")"
    mkdir -p -- "$d" 2>/dev/null || return 1
    { : >> "$f"; } 2>/dev/null || return 1
    return 0
}

gts_tier() {
    local root="${1:?}" runner="${2:-}" paired="${3:-}" man t p
    man="$root/config/full_suite_manifest.tsv"
    [ -r "$man" ] || { printf 'untiered'; return 0; }
    for p in "${runner#"$root"/}" "$paired"; do
        [ -n "$p" ] && [ "$p" != "-" ] || continue
        t="$(awk -F'\t' -v p="$p" '$1==p && $1 !~ /^#/ {print $4; exit}' "$man")"
        if [ -n "$t" ]; then printf '%s' "$t"; return 0; fi
    done
    printf 'untiered'
}

gts_append() {
    local f="${1:?}" id="$2" kind="$3" runner="$4" tier="$5" verdict="$6" rc="$7" wall="$8" tmo="$9" head="${10:-unknown}" ts line
    ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    line="$(printf '{"ts":"%s","check_id":"%s","kind":"%s","runner":"%s","tier":"%s","verdict":"%s","rc":%d,"wall_ms":%d,"timeout_s":%d,"head":"%s"}' \
        "$ts" "$(gts_json_escape "$id")" "$(gts_json_escape "$kind")" "$(gts_json_escape "$runner")" \
        "$(gts_json_escape "$tier")" "$(gts_json_escape "$verdict")" "$rc" "$wall" "$tmo" "$(gts_json_escape "$head")")" || return 1
    { printf '%s\n' "$line" >> "$f"; } 2>/dev/null || return 1
    return 0
}
