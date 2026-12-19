#!/usr/bin/env bash
# gate_timing_report.sh — slowest N checks + totals per tier over the sweep timing store.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   gate_timing_report.sh [--store FILE] [--top N]
#     --store FILE  JSONL store (default: the per-user store the sweep writes for this repo,
#                   ${XDG_STATE_HOME:-$HOME/.local/state}/helix-constitution/gate_timing/<name>-<hash>.jsonl)
#     --top N       how many slowest checks to list (default 20)
# ── Outputs / Exit codes ─────────────────────────────────────────────────────
#   REPORT|SLOWEST|TIER|VERDICTS machine lines (see gate_timing_report.py). 0 ok, 2 BLIND
#   (store absent / empty / unreadable / ANY malformed record line), 4 usage.
# ── Side-effects / Dependencies ──────────────────────────────────────────────
#   Read-only. python3 (run isolated with -I). 
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/verify-all-constitution-rules.sh --timing-store, docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).
set -uo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
store=""; top=20
while [ $# -gt 0 ]; do
    case "$1" in
        --store) [ $# -ge 2 ] || { echo "gate_timing_report: --store needs a value" >&2; exit 4; }; store="$2"; shift 2 ;;
        --top)   [ $# -ge 2 ] || { echo "gate_timing_report: --top needs a value" >&2; exit 4; }; top="$2"; shift 2 ;;
        -h|--help) sed -n '2,16p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "gate_timing_report: unknown argument: $1" >&2; exit 4 ;;
    esac
done
if [ -z "$store" ]; then
    # shellcheck source=../lib/gate_timing_store.sh
    . "$ROOT/scripts/lib/gate_timing_store.sh"
    store="$(gts_default_store "$ROOT")" || { echo "BLIND gate_timing_report — no state directory for the default store; pass --store FILE"; exit 2; }
fi
exec python3 -I "$SELF_DIR/gate_timing_report.py" --store "$store" --top "$top"
