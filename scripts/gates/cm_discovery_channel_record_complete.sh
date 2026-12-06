#!/usr/bin/env bash
# cm_discovery_channel_record_complete.sh — gate CM-DISCOVERY-CHANNEL-RECORD-COMPLETE
# (§11.4.238(C)/(E) extension, §11.4.240 producer≠verifier, §11.4.227(A) ledger row)
#
# Purpose
#   §11.4.238 makes the automated QA system the DISCOVERER; every recorded defect must therefore say
#   WHICH channel found it and WHERE it should have been caught, so the escape can be routed to a
#   new check. Its (E) extension fixes the record schema: a channel from the closed set
#   {automated_seam, manual_qa, operator, end_user, agent_inspection}, a `should_have_been_caught_by`
#   naming a specific seam or the literal `none` WITH a written justification, and a record written
#   by the verifier seam rather than by the producer of the fix. This gate asserts that schema over
#   the record store, so an escape cannot be logged anonymously and forgotten.
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the store parses and yields at least one `event":"defect"` record; an empty or
#     unparsable store is BLIND, never PASS (§11.4.273, §11.4.201(6)).
#   2 CLOSED CHANNEL — every record's `channel` is one of the five of §11.4.238(E)(1).
#   3 CAUGHT-BY PRESENT — `should_have_been_caught_by` is non-empty; when it is exactly `none`, a
#     non-empty justification is required (read from `justification`, `caught_by_none_reason`,
#     `why_none` or `none_justification`; the shipped store uses `justification`), and such records are counted and reported SEPARATELY so
#     narrowing the definition of an escape stays visible.
#   4 PRODUCER ≠ RECORDER — `authored_by` and `produced_by` are both non-empty and differ, so the
#     record of an escape is never written by the producer of the defect's fix (§11.4.240).
#
# Usage
#   cm_discovery_channel_record_complete.sh [--root DIR] [--records FILE] [--quiet]
#
# Outputs
#   `CHECK <n> ok|FAIL …` lines, a `VERDICT: PASS|FAIL|BLIND` line, exit code.
#
# Side-effects
#   None: read-only.
#
# Dependencies
#   bash, python3 (strict JSON parsing; a line that is not JSON is a defect, never skipped).
#   Parses clean under `bash -n`.
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Honest boundary (§11.4.6)
#   The gate proves every RECORDED defect carries the schema. It does not prove that every defect
#   was recorded (a missing record is invisible to any schema check) and it does not verify the
#   truth of the named `should_have_been_caught_by` seam.
#
# Classification: universal (§11.4.17) — the record path and the store's field names are consumer
# DATA; the closed channel vocabulary and the producer≠recorder rule are not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
RECORDS=""; QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --records) RECORDS="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,45p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [--root DIR] [--records FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say() { [ "$QUIET" = 1 ] || echo "$@"; }
verdict() { echo "VERDICT: $1"; }
[ -n "$RECORDS" ] || RECORDS="$ROOT/docs/requests/discovery_channel.jsonl"
[ -f "$RECORDS" ] || { echo "BLIND: discovery-channel store not found at $RECORDS" >&2; verdict BLIND; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for strict JSON parsing" >&2; verdict BLIND; exit 2; }

python3 - "$RECORDS" "$QUIET" <<'PY'
import json, sys
path, quiet = sys.argv[1], sys.argv[2] == "1"
CHANNELS = {"automated_seam", "manual_qa", "operator", "end_user", "agent_inspection"}
say = (lambda *a: None) if quiet else print
bad = []
n = 0; none_rows = 0
for lineno, raw in enumerate(open(path, encoding="utf-8", errors="replace"), 1):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    try:
        rec = json.loads(line)
    except Exception as exc:
        bad.append("line %d is not valid JSON (%s)" % (lineno, exc)); continue
    if rec.get("event") != "defect":
        continue
    n += 1
    tag = rec.get("defect_id") or ("line %d" % lineno)
    ch = rec.get("channel")
    if ch not in CHANNELS:
        bad.append("%s: channel %r outside the §11.4.238(E)(1) closed set" % (tag, ch))
    cb = rec.get("should_have_been_caught_by")
    if not isinstance(cb, str) or not cb.strip():
        bad.append("%s: no should_have_been_caught_by" % tag)
    elif cb.strip() == "none":
        none_rows += 1
        reason = next((rec.get(k) for k in ("justification", "caught_by_none_reason", "why_none", "none_justification") if isinstance(rec.get(k), str) and rec.get(k).strip()), None)
        if not isinstance(reason, str) or not reason.strip():
            bad.append("%s: 'should_have_been_caught_by: none' without a written justification" % tag)
    ab, pb = rec.get("authored_by"), rec.get("produced_by")
    if not isinstance(ab, str) or not ab.strip():
        bad.append("%s: no authored_by (the record of an escape must name its recorder)" % tag)
    if not isinstance(pb, str) or not pb.strip():
        bad.append("%s: no produced_by (producer≠recorder cannot be checked without it)" % tag)
    if isinstance(ab, str) and isinstance(pb, str) and ab.strip() and ab.strip() == pb.strip():
        bad.append("%s: authored_by equals produced_by (%s) — §11.4.240 forbids a producer recording its own escape" % (tag, ab.strip()))
if n == 0:
    print("BLIND: the store holds no event=defect record — nothing to check the schema against"); print("VERDICT: BLIND"); sys.exit(2)
say("CHECK 1 ok control-needle: %d defect record(s) parsed" % n)
if bad:
    for b in bad:
        say("  " + b)
    print("VERDICT: FAIL"); sys.exit(1)
say("CHECK 2 ok closed channel vocabulary")
say("CHECK 3 ok should_have_been_caught_by present; %d record(s) declare 'none' (counted separately, never hidden)" % none_rows)
say("CHECK 4 ok producer≠recorder on every record")
print("VERDICT: PASS")
PY
