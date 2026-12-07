#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_device_lock_deadlock_free.sh — gate CM-DEVICE-LOCK-DEADLOCK-FREE
# (§11.4.176(B), §11.4.119, §11.4.58, §11.4.227(A) ledger row OWED-GATE-076)
#
# Purpose
#   §11.4.176(B) requires the capability-aware device lock to break ALL FOUR Coffman conditions, so
#   no two tracks can deadlock over a shared device: all-or-nothing acquisition (kills hold-and-wait),
#   a non-blocking claim (kills wait-for), and TTL reaping of a dead holder (kills no-preemption and
#   makes circular wait unreachable). Each of those is a property of the RUNNING lock, so this gate
#   drives the real lock (scripts/multitrack/multitrack_device_lock.sh) against a synthetic two-device
#   pool in a private state directory and asserts the observed behaviour. Grepping the tool's source
#   would be the §11.4.108 source-without-runtime shape and is never done here.
#
# The condition (one synthetic pool `d1`,`d2`; all legs must hold)
#   1 CONTROL NEEDLE — the instrument can see any lease at all: trackA acquires `d1` (exit 0) and
#     `status` shows `d1` leased to trackA. A lock that answers nothing is BLIND, never a pass.
#   2 ALL-OR-NOTHING — trackB asks for `{d1,d2}` while `d1` is held: the call is refused with EBUSY
#     (3) AND `d2` is left UNLEASED (the free member of a refused set is never taken), which is the
#     hold-and-wait break.
#   3 NON-BLOCKING — that refusal returns within a bounded wall clock (default 5 s), so a contended
#     claim can never wedge the caller (the wait-for break).
#   4 TTL REAP — a lease taken with `--ttl 1` is reclaimed after its expiry: `reap` succeeds and a
#     DIFFERENT track can then acquire the same device (the no-preemption/circular-wait break; a
#     crashed holder never holds a device hostage).
#
# Usage
#   cm_device_lock_deadlock_free.sh [--root DIR] [--timeout SEC] [--quiet]
#
# Inputs
#   scripts/multitrack/multitrack_device_lock.sh (+ scripts/multitrack/multitrack_config.sh)
#     override the lock path with MT_DEVICELOCK_BIN — the paired mutation test substitutes a
#     defective lock there; the real gate never sets it.
#   MT_CONFIG   pointed at the gate's own synthetic pool config (never the repository's)
#   MT_LOCK_DIR pointed at the gate's own mktemp directory
#
# Outputs
#   `LEG <n> ok|FAIL …` lines, a `VERDICT: PASS|FAIL|BLIND` line, exit code.
#
# Side-effects
#   One mktemp -d, removed on exit. Nothing is written inside the repository.
#
# Dependencies
#   bash, mktemp, flock, awk, date. Parses clean under `bash -n`.
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND (lock/config absent or unrunnable, control needle failed, an
#   unexpected exit code where the documented one was required) · 64 usage.
#
# Honest boundary (§11.4.6)
#   The gate proves the lock's refusal, non-blocking and TTL semantics on a SYNTHETIC pool with
#   sequential callers. It does not replay two processes racing into the same flock window (the
#   registry's own unit tests do that) and it does not prove any real board's capabilities.
#
# Classification: universal (§11.4.17) — the lock path, pool shape and timeout are consumer DATA;
# the four-Coffman-condition property is not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
# verdict-affecting ambient override is guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path) or when
# it resolves to the sanctioned production lock (--trusted); anything else is IGNORED and the real default used (fail closed) —
# pointing the gate at a lock that always succeeds would otherwise convert every four-condition assertion into a PASS.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
QUIET=0; TIMEOUT=5
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,48p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [--root DIR] [--timeout SEC] [--quiet]" >&2; exit 64 ;;
  esac
done
say() { [ "$QUIET" = 1 ] || echo "$@"; }
verdict() { echo "VERDICT: $1"; }
fail() { say "LEG $1 FAIL $2"; verdict FAIL; exit 1; }
blind() { echo "BLIND: $1" >&2; verdict BLIND; exit 2; }

cm_gate_env_set LOCK_BIN MT_DEVICELOCK_BIN "$ROOT/scripts/multitrack/multitrack_device_lock.sh" path --trusted "$ROOT/scripts/multitrack/multitrack_device_lock.sh"
[ -f "$LOCK_BIN" ] || blind "device lock not found at $LOCK_BIN"
CFG_LIB="$ROOT/scripts/multitrack/multitrack_config.sh"
[ -f "$CFG_LIB" ] || blind "multitrack config library not found at $CFG_LIB"
case "$TIMEOUT" in ''|*[!0-9]*) echo "usage: --timeout needs an integer number of seconds" >&2; exit 64 ;; esac

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_devlock.XXXXXX")" || blind "cannot mktemp"
trap 'rm -rf -- "${TMP:?}"' EXIT
export MT_LOCK_DIR="$TMP/devicelock"
export MT_CONFIG="$TMP/pool.yaml"
export MT_LOCK_WAIT=2
export MT_HOST="gate-fixture"
cat > "$MT_CONFIG" <<'YAML'
host: gate-fixture
device_pool:
  - id: d1
    adb_serial: GATE0001
    model: gate-model
    caps: ["audio", "video"]
  - id: d2
    adb_serial: GATE0002
    model: gate-model
    caps: ["video"]
lease_policy:
  default_ttl: 900
YAML
mkdir -p "$MT_LOCK_DIR" || blind "cannot create private lock dir"
SNAP="$MT_LOCK_DIR/leases.snapshot"

lock() { bash "$LOCK_BIN" "$@"; }

# LEG 1 — control needle: a lease can be taken and is visible.
lock pool >"$TMP/pool.out" 2>&1 || blind "the lock cannot even read its own pool (exit $?): $(head -3 "$TMP/pool.out")"
grep -q 'd1' "$TMP/pool.out" || blind "pool output does not name the configured device d1"
lock acquire --track trackA --device d1 >"$TMP/a.out" 2>&1 || blind "control needle: acquiring a free device failed: $(head -3 "$TMP/a.out")"
lock status >"$TMP/status1.out" 2>&1 || blind "status failed after a successful acquire"
grep -q 'd1.*trackA\|trackA.*d1' "$TMP/status1.out" || blind "status does not show d1 leased to trackA (the instrument cannot show a lease)"
say "LEG 1 ok control-needle: d1 leased to trackA and visible in status"

# LEG 2 — all-or-nothing: a refused multi-device set takes nothing.
start=$(date +%s)
lock acquire --track trackB --devices d1,d2 >"$TMP/b.out" 2>&1; rcb=$?
elapsed=$(( $(date +%s) - start ))
[ "$rcb" -ne 0 ] || fail 2 "trackB acquired {d1,d2} while trackA held d1 (exit 0) — hold-and-wait is reachable"
[ "$rcb" -eq 3 ] || blind "the contended set was refused with exit $rcb, not the documented EBUSY 3: $(head -3 "$TMP/b.out")"
[ -f "$SNAP" ] || blind "lease snapshot absent at $SNAP after a successful acquire"
d2_rows="$(grep -c '^d2|' "$SNAP" 2>/dev/null || true)"
[ "${d2_rows:-0}" = "0" ] || fail 2 "the refused set left d2 leased ($(grep '^d2|' "$SNAP" | head -1)) — acquisition is not all-or-nothing"
d1_rows="$(grep -c '^d1|' "$SNAP" 2>/dev/null || true)"
[ "${d1_rows:-0}" -ge 1 ] || blind "the still-held device d1 is absent from the snapshot after a refused acquire (state lost)" 
say "LEG 2 ok all-or-nothing: {d1,d2} refused EBUSY and d2 stayed free"

# LEG 3 — non-blocking: the refusal is bounded in wall clock.
[ "$elapsed" -le "$TIMEOUT" ] || fail 3 "the contended claim took ${elapsed}s (bound ${TIMEOUT}s) — the claim path can block a caller"
say "LEG 3 ok non-blocking: contention answered in ${elapsed}s (bound ${TIMEOUT}s)"

# LEG 4 — TTL reap: a dead holder's lease is reclaimable by another track.
# d1 is still held by trackA, so the TTL leg runs on the free device d2.
lock acquire --track trackD --device d2 --ttl 1 >"$TMP/d.out" 2>&1 || blind "could not take a TTL lease on the free device d2: $(head -3 "$TMP/d.out")"
sleep 2
lock acquire --track trackE --device d2 >"$TMP/e.out" 2>&1; rce=$?
[ "$rce" -eq 0 ] || fail 4 "a lease that expired was not reclaimable (trackE got exit $rce) — a crashed holder holds the device forever"
lock reap >"$TMP/reap.out" 2>&1 || fail 4 "reap failed: $(head -3 "$TMP/reap.out")"
say "LEG 4 ok TTL reap: an expired lease was reclaimed by another track"

lock release --track trackA >/dev/null 2>&1 || true
verdict PASS
exit 0
