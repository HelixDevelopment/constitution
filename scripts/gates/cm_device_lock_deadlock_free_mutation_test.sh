#!/usr/bin/env bash
# cm_device_lock_deadlock_free_mutation_test.sh — paired §1.1 meta-test for
# cm_device_lock_deadlock_free.sh (CM-DEVICE-LOCK-DEADLOCK-FREE, §11.4.176(B)).
#
# Mutation class (§1.1)
#   The condition is the RUNNING lock's four-Coffman-condition behaviour, so each mutant SUBSTITUTES
#   a defective lock (MT_DEVICELOCK_BIN) that really exhibits the defect: partial acquisition
#   (hold-and-wait), a blocking claim (wait-for), or leases that never expire (no preemption). The
#   gate must catch each. No line of the gate is edited.
#
# Cases
#   G1 real lock                                              -> gate exit 0
#   M1 lock that takes the free member of a refused set        -> gate exit 1 (all-or-nothing)
#   M2 lock that blocks before refusing contention             -> gate exit 1 (non-blocking)
#   M3 lock whose leases never expire                          -> gate exit 1 (TTL reap)
#   M4 lock that cannot take any lease                         -> gate exit 2 (control needle, BLIND)
#
# Usage / Outputs / Side-effects / Dependencies: as the sibling meta-tests (mktemp scratch, stubs).
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.176(B), §11.4.119, §11.4.201(1), docs/scripts/cm_device_lock_deadlock_free.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_DEVICELOCK_GATE_UNDER_TEST:-$HERE/cm_device_lock_deadlock_free.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_devlock_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }

mkstub(){ # mkstub <path> <mode>
  local p=$1 mode=$2
  cat > "$p" <<STUB
#!/usr/bin/env bash
# defective device-lock stub — mode=$mode (test fixture only)
SNAP="\${MT_LOCK_DIR:?}/leases.snapshot"; mkdir -p "\${MT_LOCK_DIR:?}"; : >> "\$SNAP"
op=\${1:-}; shift || true
track=""; dev=""; devices=""; ttl=900
while [ \$# -gt 0 ]; do
  case "\$1" in
    --track) track=\$2; shift 2 ;;
    --device) dev=\$2; shift 2 ;;
    --devices) devices=\$2; shift 2 ;;
    --ttl) ttl=\$2; shift 2 ;;
    *) shift ;;
  esac
done
now=\$(date -u +%s)
case "\$op" in
  pool) echo "device d1 (GATE0001) caps=[audio video]"; echo "device d2 (GATE0002) caps=[video]"; exit 0 ;;
  status) cat "\$SNAP"; exit 0 ;;
  reap) exit 0 ;;
  release) exit 0 ;;
  acquire)
    case "$mode" in
      partial)  # takes the free member of a multi-device request, then refuses
        if [ -n "\$devices" ]; then
          for d in \$(printf '%s' "\$devices" | tr ',' ' '); do
            if ! grep -q "^\$d|" "\$SNAP"; then printf '%s|%s|0|%s|%s\n' "\$d" "\$track" "\$now" "\$((now+ttl))" >> "\$SNAP"; fi
          done
          echo "EBUSY" >&2; exit 3
        fi
        printf '%s|%s|0|%s|%s\n' "\${dev:-d1}" "\$track" "\$now" "\$((now+ttl))" >> "\$SNAP"; exit 0 ;;
      blocking)  # normal when uncontended; blocks forever when contended
        if [ -n "\$devices" ]; then sleep 6; echo "EBUSY" >&2; exit 3; fi
        if grep -q "^\${dev:-d1}|" "\$SNAP"; then sleep 6; echo "EBUSY" >&2; exit 3; fi
        printf '%s|%s|0|%s|%s\n' "\${dev:-d1}" "\$track" "\$now" "\$((now+ttl))" >> "\$SNAP"; exit 0 ;;
      eternal)  # leases never expire: ttl ignored
        if [ -n "\$devices" ]; then echo EBUSY >&2; exit 3; fi
        if grep -q "^\${dev:-d1}|" "\$SNAP"; then echo EBUSY >&2; exit 3; fi
        printf '%s|%s|0|%s|99999999999\n' "\${dev:-d1}" "\$track" "\$now" >> "\$SNAP"; exit 0 ;;
      dead) echo "internal error" >&2; exit 1 ;;
    esac ;;
esac
exit 0
STUB
  chmod +x "$p"
}
# HELIX_TEST_MODE=1 is the documented test seam of the gate's verdict-affecting override MT_DEVICELOCK_BIN
# (scripts/lib/gate_env_override.sh): a stub path under the temp root is honoured only through that switch.
run(){ MT_DEVICELOCK_BIN="$1" HELIX_TEST_MODE=1 bash "$GATE" --root "$(cd "$HERE/../.." && pwd)" --quiet --timeout "${2:-5}" >"$TMP/out" 2>&1; echo $?; }

rc=$(run "$HERE/../multitrack/multitrack_device_lock.sh" 5)
[ "$rc" = 0 ] && ok "G1 real lock: gate PASS" || { bad "G1 real lock: gate exited $rc"; sed -n '1,6p' "$TMP/out"; }
mkstub "$TMP/stub-partial" partial
rc=$(run "$TMP/stub-partial" 5); if [ "$rc" = 1 ]; then ok "M1 partial acquisition: gate FAIL"; else bad "M1 partial acquisition: gate exited $rc (expected 1)"; fi
mkstub "$TMP/stub-blocking" blocking
rc=$(run "$TMP/stub-blocking" 1); if [ "$rc" = 1 ]; then ok "M2 blocking contention: gate FAIL"; else bad "M2 blocking contention: gate exited $rc (expected 1)"; fi
mkstub "$TMP/stub-eternal" eternal
rc=$(run "$TMP/stub-eternal" 5); if [ "$rc" = 1 ]; then ok "M3 leases never expire: gate FAIL"; else bad "M3 leases never expire: gate exited $rc (expected 1)"; fi
mkstub "$TMP/stub-dead" dead
rc=$(run "$TMP/stub-dead" 5); if [ "$rc" = 2 ]; then ok "M4 no lease possible: gate BLIND"; else bad "M4 no lease possible: gate exited $rc (expected 2)"; fi
echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
