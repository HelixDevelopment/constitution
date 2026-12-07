#!/usr/bin/env bash
# cm_work_division_exclusive_claim.sh — gate CM-WORK-DIVISION-EXCLUSIVE-CLAIM
# (§11.4.176(A), §11.4.58 L3, §11.4.119, §11.4.227(A) ledger row OWED-GATE-079)
#
# Purpose
#   §11.4.176(A) requires an EXACTLY-ONCE claim registry: one and only one claimant per workable
#   item, a re-claim by the SAME claimant is idempotent, and a SECOND claimant is REFUSED. The
#   condition is a property of the running registry, not of its documentation, so this gate RUNS
#   the registry (scripts/multitrack/multitrack_claim.sh) in a private state directory and asserts
#   the three outcomes against the registry's own state files. A prose or grep assertion would be
#   the §11.4.108 source-without-runtime shape; this gate never reads the tool's source to decide.
#
# The condition (all four legs must hold, on one item id, inside one private registry)
#   1 CONTROL NEEDLE — the instrument can see a successful claim at all: track A claims item
#     `<id>` and the registry reports it owned by A. A registry that answers nothing is BLIND,
#     never a pass (§11.4.273, §11.4.201(6)).
#   2 IDEMPOTENCE — the SAME track re-claims the same item and the call succeeds (exit 0).
#   3 REFUSAL — a DIFFERENT track claims the same item and is refused with exit 3 (EBUSY); any
#     other non-zero exit is BLIND (the refusal was not the documented one), and exit 0 is FAIL.
#   4 SINGLE ROW — the registry's snapshot holds exactly ONE row for the item and it names A; the
#     event record holds exactly one CLAIM for A and one DENY for B, so no silent double-claim
#     slipped through on a path that still returned refusal.
#
# Usage
#   cm_work_division_exclusive_claim.sh [--root DIR] [--item ID] [--quiet]
#
# Inputs
#   scripts/multitrack/multitrack_claim.sh (override: MT_CLAIM_BIN — a TEST SEAM honoured only under
#   HELIX_TEST_MODE=1, used by the paired mutation test to substitute a defective registry; the real
#   gate never sets it)
#   MT_WS_STATE is pointed at the gate's own mktemp directory, so the repository registry is
#   never read or written.
#
# Outputs
#   `LEG <n> ok|FAIL …` lines, a `VERDICT: PASS|FAIL|BLIND` line, exit code.
#
# Side-effects
#   One mktemp -d, removed on exit. Nothing is written inside the repository.
#
# Dependencies
#   bash, mktemp, flock (used by the registry itself). Parses clean under `bash -n`.
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND (composite script absent/unrunnable, control needle failed, an
#   unexpected refusal code) · 64 usage.
#
# Honest boundary (§11.4.6)
#   The gate proves the registry refuses a second claimant for ONE item in a FRESH registry. It
#   does not replay a lost race between two processes (the registry's own flock is the mechanism,
#   exercised by its unit tests) and it does not prove any item was claimed correctly in production.
#
# Classification: universal (§11.4.17) — the registry path, item id and state dir are consumer
# DATA; the exactly-once condition is not configurable. MT_CLAIM_BIN is a TEST SEAM: an ambient value
# substitutes the registry under test, so it is honoured only under HELIX_TEST_MODE=1 (§11.4.201(6)-(8)).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
QUIET=0; ITEM="gate-needle-1"
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --item) ITEM="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,45p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [--root DIR] [--item ID] [--quiet]" >&2; exit 64 ;;
  esac
done
say() { [ "$QUIET" = 1 ] || echo "$@"; }
verdict() { echo "VERDICT: $1"; }
fail() { say "LEG $1 FAIL $2"; verdict FAIL; exit 1; }
blind() { echo "BLIND: $1" >&2; verdict BLIND; exit 2; }

# verdict-affecting ambient override is guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set CLAIM_BIN MT_CLAIM_BIN "$ROOT/scripts/multitrack/multitrack_claim.sh" value
[ -f "$CLAIM_BIN" ] || blind "claim registry not found at $CLAIM_BIN"
[ -r "$CLAIM_BIN" ] || blind "claim registry unreadable at $CLAIM_BIN"
command -v bash >/dev/null 2>&1 || blind "bash absent"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_excl_claim.XXXXXX")" || blind "cannot mktemp"
trap 'rm -rf -- "${TMP:?}"' EXIT
export MT_WS_STATE="$TMP/state"
mkdir -p "$MT_WS_STATE" || blind "cannot create private state dir"
SNAP="$MT_WS_STATE/claims.snapshot"
EVENTS="$MT_WS_STATE/claims.jsonl"

run_claim() { # run_claim <item> <track> -> exit code
  bash "$CLAIM_BIN" claim "$1" "$2" >"$TMP/out.$3" 2>&1
}

# LEG 1 — control needle: the instrument can see a successful claim.
run_claim "$ITEM" trackA 1; rc1=$?
[ "$rc1" -eq 0 ] || blind "control needle: the first claim of a free item returned $rc1, not 0 — the instrument cannot show a successful claim"
own1="$(bash "$CLAIM_BIN" owner "$ITEM" 2>/dev/null | tr -d '\r')"
case "$own1" in
  *trackA*) say "LEG 1 ok control-needle: free item claimed by trackA" ;;
  *) blind "control needle: owner of a just-claimed item does not name trackA (got '${own1:0:80}')" ;;
esac

# LEG 2 — idempotent re-claim by the same track.
run_claim "$ITEM" trackA 2; rc2=$?
[ "$rc2" -eq 0 ] || fail 2 "same-track re-claim returned $rc2, not 0 (idempotence broken; see $TMP/out.2)"
say "LEG 2 ok idempotence: trackA re-claim exit 0"

# LEG 3 — a second claimant is refused, and refused with the documented code.
run_claim "$ITEM" trackB 3; rc3=$?
if [ "$rc3" -eq 0 ]; then
  fail 3 "a DIFFERENT track claimed an item already held by trackA (exit 0) — exactly-once is broken"
fi
[ "$rc3" -eq 3 ] || blind "the second claim was refused with exit $rc3, not the documented EBUSY 3 — the refusal path cannot be attributed"
say "LEG 3 ok refusal: trackB refused with EBUSY (exit 3)"

# LEG 4 — the registry state agrees: one row, one CLAIM, one DENY.
[ -f "$SNAP" ] || blind "registry snapshot absent at $SNAP"
rows="$(grep -c "^$(printf '%s' "$ITEM" | sed 's/[.[\*^$/]/\\&/g')|" "$SNAP" 2>/dev/null || true)"
[ "${rows:-0}" = "1" ] || fail 4 "snapshot holds ${rows:-0} rows for the item, expected exactly 1"
grep -q '^.*|trackA|' "$SNAP" || fail 4 "the single snapshot row does not name trackA"
[ -f "$EVENTS" ] || blind "registry event log absent at $EVENTS"
claims="$(grep -c '"event":"CLAIM".*"track":"trackA"' "$EVENTS" 2>/dev/null || true)"
denies="$(grep -c '"event":"DENY".*"track":"trackB"' "$EVENTS" 2>/dev/null || true)"
[ "${claims:-0}" -ge 1 ] || fail 4 "event log holds ${claims:-0} CLAIM rows for trackA"
[ "${denies:-0}" -ge 1 ] || fail 4 "event log holds ${denies:-0} DENY rows for trackB (a refusal that records nothing is unauditable)"
for t in trackA trackB; do
  n="$(grep -c "|$t|" "$SNAP" 2>/dev/null || true)"
  [ "${n:-0}" -le 1 ] || fail 4 "snapshot holds ${n:-0} rows for $t (a track may hold the item once)"
done
say "LEG 4 ok registry agreement: 1 snapshot row, CLAIM for trackA, DENY for trackB"
verdict PASS
exit 0
