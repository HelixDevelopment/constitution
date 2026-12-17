#!/usr/bin/env bash
# cm_no_byte_identical_fork_mutation_test.sh — §1.1 paired mutation test for
# CM-NO-BYTE-IDENTICAL-FORK.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) and, just as important, that it is not
# a blanket refuser. The mutations change the CONDITION the gate asserts (D43):
# a second byte-identical copy inside a scanned source root is the property, so
# that is what the mutation creates. The control needles are the false-positive
# guards this anchor needs most:
#   • identical copies under `tests/` are legitimate fixtures and MUST PASS;
#   • two files differing only in one configuration value are the NEAR-identical
#     case this text instrument cannot decide, and MUST NOT be flagged (flagging
#     them would REFUSE correct code — §11.4.201(1));
#   • an explicitly allowlisted pair MUST PASS.
# All work happens in a disposable `mktemp -d` scratch tree.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_no_byte_identical_fork_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `ok N — …` / `FAIL — …`, final summary
#   exit   : 0 all cases behaved · 1 a case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_no_byte_identical_fork.sh · §1.1 · §11.4.251 · §11.4.201(1)
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_no_byte_identical_fork.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }

scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT
# This harness drives the gate's scan-roots / allowlist / disabled-declaration cases through the environment
# (CM_FORK_SCAN_ROOTS, CM_FORK_ALLOWLIST): a guarded override (scripts/lib/gate_env_override.sh) is honoured
# only under the test switch, which is what this is.
export HELIX_TEST_MODE=1

# A file comfortably above the 200-byte content floor.
mk_src() { # mk_src <path> <flavour>
    local f="$1" flavour="$2"
    mkdir -p "$(dirname "$f")"
    {
        printf '#!/usr/bin/env bash\n# %s\nset -uo pipefail\n' "$flavour"
        for i in $(seq 1 8); do printf 'handle_%s_%s() { echo "step %s"; }\n' "$flavour" "$i" "$i"; done
        printf 'main() { handle_%s_1; }\nmain "$@"\n' "$flavour"
    } > "$f"
}

run() {
    local want="$1" label="$2" root="$3"; shift 3
    local out rc
    out=$(env "$@" "$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

run 3 "SKIP when CM_FORK_SCAN_ROOTS=- (scan explicitly disabled)" "$scratch" CM_FORK_SCAN_ROOTS=-

# 1. golden-good: two genuinely different files.
t1="$scratch/t1"; mk_src "$t1/scripts/alpha.sh" alpha; mk_src "$t1/scripts/beta.sh" beta
run 0 "golden-good — two distinct source files" "$t1"

# 2. CONTROL NEEDLE — the near-identical case this gate cannot decide: one
#    configuration value differs. Flagging it would refuse correct code.
t2="$scratch/t2"; mk_src "$t2/scripts/prod.sh" role; cp "$t2/scripts/prod.sh" "$t2/scripts/staging.sh"
sed -i 's|^# role$|# staging host|' "$t2/scripts/staging.sh"
run 0 "control needle — near-identical pair differing only in one config line is NOT flagged" "$t2"

# 3. MUTATION — the asserted condition: a second BYTE-IDENTICAL copy.
t3="$scratch/t3"; mk_src "$t3/scripts/prod.sh" role; cp "$t3/scripts/prod.sh" "$t3/scripts/staging.sh"
run 1 "mutation byte-identity — a byte-identical second copy is present" "$t3"

# 4. CONTROL NEEDLE — identical copies under tests/ are legitimate fixtures.
t4="$scratch/t4"; mk_src "$t4/scripts/thing.sh" thing
mkdir -p "$t4/scripts/tests/fixtures/a" "$t4/scripts/tests/fixtures/b"
cp "$t4/scripts/thing.sh" "$t4/scripts/tests/fixtures/a/thing.sh"
cp "$t4/scripts/thing.sh" "$t4/scripts/tests/fixtures/b/thing.sh"
run 0 "control needle — identical copies under tests/fixtures are excluded, not flagged" "$t4"

# 5. CONTROL — an allowlisted pair with a stated reason is honoured.
t5="$scratch/t5"; mk_src "$t5/scripts/a.sh" same; cp "$t5/scripts/a.sh" "$t5/scripts/b.sh"
mkdir -p "$t5/config"
printf '# path<TAB>reason\nscripts/b.sh\tgenerated mirror of a.sh pending extraction (ATM-1)\n' > "$t5/config/fork_allowlist.tsv"
run 0 "control — allowlisted byte-identical pair with a stated reason PASSes" "$t5" CM_FORK_ALLOWLIST=config/fork_allowlist.tsv

# 6. MUTATION — the same pair is reported again once the allowlist is withdrawn.
run 1 "mutation allowlist-withdrawn — the same pair is a fork again without the exemption" "$t5"

# 7. MUTATION — a declared scan root that does not exist is a FAIL, not a
#    silent clean PASS over nothing.
t6="$scratch/t6"; mk_src "$t6/scripts/a.sh" a
run 1 "mutation scan-root — declared scan root missing" "$t6" "CM_FORK_SCAN_ROOTS=scripts nosuchroot"

# 8. MUTATION — a scan that inspects zero files is BLIND, never PASS.
t7="$scratch/t7"; mkdir -p "$t7/scripts"
run 2 "mutation empty-corpus — zero candidate files yields BLIND, not PASS" "$t7"

run 0 "restore — distinct files, gate PASSes again" "$t1"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
