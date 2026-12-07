#!/usr/bin/env bash
# cm_work_division_exclusive_claim_mutation_test.sh — paired §1.1 meta-test for
# cm_work_division_exclusive_claim.sh (CM-WORK-DIVISION-EXCLUSIVE-CLAIM, §11.4.176(A)).
#
# Mutation class (§1.1, docs/research/root_cause_mistake_pattern.md §3.2)
#   The condition of §11.4.176(A) is the RUNNING registry's exactly-once behaviour, so each mutant
#   SUBSTITUTES a defective registry (MT_CLAIM_BIN) and the gate must catch the behaviour it now
#   exhibits. The mutant changes the CONDITION, not an artefact the gate merely reads: no line of the
#   gate is edited and nothing in the repository is touched.
#
# Cases
#   G1 real registry                                          -> gate exit 0
#   M1 registry that lets a DIFFERENT claimant in (exit 0)     -> gate exit 1  (leg 3)
#   M2 registry that refuses the SAME track's re-claim         -> gate exit 1  (leg 2)
#   M3 registry that writes two snapshot rows for one item     -> gate exit 1  (leg 4)
#   M4 registry that refuses the very first claim              -> gate exit 2  (control needle, BLIND)
#
# Usage: cm_work_division_exclusive_claim_mutation_test.sh
# Inputs: CM_EXCL_GATE_UNDER_TEST overrides the gate path (mutants); nothing else.
# Outputs: `PASS:`/`FAIL:` lines then `SUMMARY pass=N fail=M`.
# Side-effects: one mktemp -d (stub registries), removed on exit.
# Dependencies: bash, mktemp, flock. Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.176(A), §11.4.201(1), §11.4.6, docs/scripts/cm_work_division_exclusive_claim.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_EXCL_GATE_UNDER_TEST:-$HERE/cm_work_division_exclusive_claim.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_excl_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }
# MT_CLAIM_BIN is a guarded test seam (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1, so the stub
# substitution the mutation needs must carry the switch (the gate's real run never sets either).
run(){ HELIX_TEST_MODE=1 MT_CLAIM_BIN="$1" bash "$GATE" --quiet >"$TMP/out" 2>&1; echo $?; }
# and the same substitution WITHOUT the switch must be ignored: the real registry is used and the stub's
# defective behaviour is never observed (fail closed)
run_guarded(){ MT_CLAIM_BIN="$1" bash "$GATE" --quiet >"$TMP/out" 2>&1; echo $?; }

mkstub(){ # mkstub <path> <mode>
  local p=$1 mode=$2
  cat > "$p" <<STUB
#!/usr/bin/env bash
# defective claim registry stub — mode=$mode (test fixture only)
S="\${MT_WS_STATE:?}"
mkdir -p "\$S" || exit 1
SNAP="\$S/claims.snapshot"; EV="\$S/claims.jsonl"; LOCK="\$S/claims.lock"
: >> "\$SNAP"; : >> "\$EV"; : >> "\$LOCK"
op=\${1:-}; item=\${2:-}; track=\${3:-}
rows(){ grep -c "^\$item|" "\$SNAP" 2>/dev/null || true; }
if [ "\$op" = owner ]; then
  awk -F'|' -v i="\$item" '\$1==i{print \$2; exit}' "\$SNAP" 2>/dev/null
  exit 0
fi
if [ "\$op" != claim ]; then exit 0; fi
case "$mode" in
  allow-second)  # exactly-once broken: any track may claim
    printf '%s|%s|0|1|9999999999\n' "\$item" "\$track" >> "\$SNAP"
    printf '{"event":"CLAIM","track":"%s"}\n' "\$track" >> "\$EV"
    echo "CLAIMED"; exit 0 ;;
  refuse-reclaim) # idempotence broken: same track refused
    ( flock 9
      if [ "\$(rows)" -ge 1 ]; then printf '{"event":"DENY","track":"%s"}\n' "\$track" >> "\$EV"; echo EBUSY >&2; exit 3; fi
      printf '%s|%s|0|1|9999999999\n' "\$item" "\$track" >> "\$SNAP"
      printf '{"event":"CLAIM","track":"%s"}\n' "\$track" >> "\$EV"; echo CLAIMED ) 9>"\$LOCK"
    exit 0 ;;
  double-row) # refuses the second track but records the holder row twice
    ( flock 9
      n=\$(rows)
      if [ "\${n:-0}" -ge 1 ]; then
        if grep -q "^\$item|\$track|" "\$SNAP" 2>/dev/null; then
          printf '%s|%s|0|1|9999999999\n%s|%s|0|1|9999999999\n' "\$item" "\$track" "\$item" "\$track" >> "\$SNAP"
          printf '{"event":"CLAIM","track":"%s"}\n' "\$track" >> "\$EV"; exit 0
        fi
        printf '{"event":"DENY","track":"%s"}\n' "\$track" >> "\$EV"; echo EBUSY >&2; exit 3
      fi
      printf '%s|%s|0|1|9999999999\n%s|%s|0|1|9999999999\n' "\$item" "\$track" "\$item" "\$track" >> "\$SNAP"
      printf '{"event":"CLAIM","track":"%s"}\n' "\$track" >> "\$EV"; exit 0 ) 9>"\$LOCK" ;;
  refuse-all) echo EBUSY >&2; exit 3 ;;
esac
exit 0
STUB
  chmod +x "$p"
}

rc=$(run "$HERE/../multitrack/multitrack_claim.sh")
[ "$rc" = 0 ] && ok "G1 real registry: gate PASS" || { bad "G1 real registry: gate exited $rc"; sed -n '1,6p' "$TMP/out"; }

mkstub "$TMP/stub-allow" allow-second
rc=$(run "$TMP/stub-allow" "$TMP/s1")
if [ "$rc" = 1 ]; then ok "M1 second claimant allowed: gate FAIL"; else bad "M1 second claimant allowed: gate exited $rc (expected 1)"; fi

mkstub "$TMP/stub-reclaim" refuse-reclaim
rc=$(run "$TMP/stub-reclaim" "$TMP/s2")
if [ "$rc" = 1 ]; then ok "M2 same-track re-claim refused: gate FAIL"; else bad "M2 same-track re-claim refused: gate exited $rc (expected 1)"; fi

mkstub "$TMP/stub-double" double-row
rc=$(run "$TMP/stub-double" "$TMP/s3")
if [ "$rc" = 1 ]; then ok "M3 duplicate snapshot row: gate FAIL"; else bad "M3 duplicate snapshot row: gate exited $rc (expected 1)"; fi

mkstub "$TMP/stub-refuse-all" refuse-all
rc=$(run "$TMP/stub-refuse-all" "$TMP/s4")
if [ "$rc" = 2 ]; then ok "M4 no claim ever succeeds: gate BLIND"; else bad "M4 no claim ever succeeds: gate exited $rc (expected 2)"; fi

# G2 — the guard itself: the SAME defective stub with HELIX_TEST_MODE unset must be IGNORED, so the gate falls back to
# the real registry and PASSes. A gate that observed the stub without the switch would be steered by a stray value.
rc=$(run_guarded "$TMP/stub-refuse-all")
if [ "$rc" = 0 ]; then ok "G2 guard: an ambient MT_CLAIM_BIN without HELIX_TEST_MODE=1 is IGNORED (real registry used, gate PASS)";
else bad "G2 guard: an ambient MT_CLAIM_BIN steered the verdict without the test switch (gate exited $rc, expected 0)"; fi

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
