#!/bin/bash
# CON-046 independent reproduction driver (2026-12-06).
#
# Purpose : reproduce the CON-046 incident MECHANISM end to end in a throwaway
#           repository and show the shipped guard's full polarity on it:
#             R1  a snapshot-style `git add -A` over a STALE submodule checkout
#                 stages an ANCESTOR pin  -> gate FAIL (refuses)
#             R2  the same command with the checkout AT the pin (negative
#                 control: no downgrade) -> gate PASS (no false positive)
#             R3  the same downgrade carrying an explicit, valid waiver row
#                 -> gate WAIVED / PASS (a pin may only change with an explicit,
#                 bounded, tracked opt-in)
#             R3a waiver expiry beyond the gate's max_waiver_days -> FAIL
#             R3b waiver naming a non-CON item id -> FAIL
# Inputs  : none (creates everything under a mktemp dir; touches no checkout)
# Outputs : one line per assertion on stdout, "RESULT <label> rc=<code> <verdict>"
# Side-effects: creates and removes a temporary scratch tree under /tmp.
# Dependencies: git (2.x), the gate at constitution/scripts/gates/.
# Cross-references: CON-046, docs/qa/con046_repro_2026_12_06/README.md,
#           scripts/gates/cm_submodule_pin_not_downgraded.sh (its header states
#           the threat model and the residuals), section 11.4.115(G), 11.4.201,
#           11.4.288(D), 11.4.289(C)(2) (gate-logic evidence class).
# Last verified: 2026-12-06.
set -u
GATE_REL="scripts/gates/cm_submodule_pin_not_downgraded.sh"
SELF_DIR=$(cd "$(dirname "$0")" && pwd)
# Resolve the gate: same checkout when run from docs/qa/..., otherwise $CONSTITUTION_ROOT.
CAND="$SELF_DIR/../../../$GATE_REL"
if [ -f "$CAND" ]; then GATE=$(cd "$(dirname "$CAND")" && pwd)/$(basename "$CAND")
elif [ -n "${CONSTITUTION_ROOT:-}" ] && [ -f "$CONSTITUTION_ROOT/$GATE_REL" ]; then GATE="$CONSTITUTION_ROOT/$GATE_REL"
else echo "repro: cannot locate $GATE_REL (set CONSTITUTION_ROOT)" >&2; exit 2; fi

SB=$(mktemp -d "${TMPDIR:-/tmp}/con046_repro.XXXXXXXX") || exit 2
cleanup() { [ -n "${SB:-}" ] && rm -rf -- "${SB:?}"; }
trap cleanup EXIT

g() { git -c user.email=repro@example.invalid -c user.name=repro -c advice.graftFileDeprecated=false "$@"; }

# --- the submodule ("containers"): C1 (ancestor) -> C2 (the pin the tooling recorded)
g init -q "$SB/sub" || exit 2
( cd "$SB/sub" || exit 2
  echo one > a && g add a && g commit -qm C1
  echo two > b && g add b && g commit -qm C2 ) || exit 2
C1=$(g -C "$SB/sub" rev-parse HEAD~1)
C2=$(g -C "$SB/sub" rev-parse HEAD)

# --- the superproject pins C2
g init -q "$SB/super" || exit 2
( cd "$SB/super" || exit 2
  g -c protocol.file.allow=always submodule add -q "$SB/sub" submodules/containers >/dev/null 2>&1
  g -C submodules/containers checkout -q "$C2"
  g add -A && g commit -qm "pin containers at C2" ) || exit 2
BASE_PIN=$(g -C "$SB/super" ls-tree HEAD submodules/containers | awk '{print $3}')

verdict() { # verdict <label> <expected-rc> <rc> <gate-output-file>
  local label="$1" want="$2" rc="$3" out="$4" got
  got=$(grep -oE 'FAIL|PASS|WAIVED|WARN|BLIND' "$out" | tail -2 | tr '\n' '/')
  if [ "$rc" = "$want" ]; then echo "RESULT $label rc=$rc (expected $want) OK verdict=$got"
  else echo "RESULT $label rc=$rc (expected $want) MISMATCH verdict=$got"; fi
}

# R1: THE INCIDENT -- worktree stale at C1 while the recorded pin is C2, then a snapshot commit.
g -C "$SB/super/submodules/containers" checkout -q "$C1"
g -C "$SB/super" add -A
STAGED=$(g -C "$SB/super" ls-files -s submodules/containers | awk '{print $2}')
echo "SETUP base_pin=$BASE_PIN staged_pin=$STAGED c1=$C1 c2=$C2"
bash "$GATE" --root "$SB/super" >"$SB/r1.out" 2>&1; verdict R1-downgrade-no-waiver 1 "$?" "$SB/r1.out"

# R2: negative control -- the checkout is AT the pin, nothing moves.
g -C "$SB/super/submodules/containers" checkout -q "$C2"
g -C "$SB/super" add -A
bash "$GATE" --root "$SB/super" >"$SB/r2.out" 2>&1; verdict R2-no-change-control 0 "$?" "$SB/r2.out"

# R3: the downgrade WITH an explicit, valid waiver row (the only way a pin may move backward).
g -C "$SB/super/submodules/containers" checkout -q "$C1"
g -C "$SB/super" add -A
BASE_SHA=$(g -C "$SB/super" rev-parse HEAD)
SOON=$(date -u -d "+7 days" +%F)
printf 'submodules/containers\t%s\t%s\toperator\t%s\tCON-046\t%s\n' "$C2" "$C1" "$SOON" "$BASE_SHA" \
  > "$SB/super/.submodule_pin_waivers"
g -C "$SB/super" add .submodule_pin_waivers
bash "$GATE" --root "$SB/super" >"$SB/r3.out" 2>&1; verdict R3-downgrade-with-valid-waiver 0 "$?" "$SB/r3.out"

# R3a: the same waiver with an expiry beyond the gate's max_waiver_days is refused.
FAR=$(date -u -d "+400 days" +%F)
printf 'submodules/containers\t%s\t%s\toperator\t%s\tCON-046\t%s\n' "$C2" "$C1" "$FAR" "$BASE_SHA" \
  > "$SB/super/.submodule_pin_waivers"
g -C "$SB/super" add .submodule_pin_waivers
bash "$GATE" --root "$SB/super" >"$SB/r3a.out" 2>&1; verdict R3a-waiver-expiry-beyond-horizon 1 "$?" "$SB/r3a.out"

# R3b: the same waiver naming a non-CON tracked item is refused.
printf 'submodules/containers\t%s\t%s\toperator\t%s\ttest-item\t%s\n' "$C2" "$C1" "$SOON" "$BASE_SHA" \
  > "$SB/super/.submodule_pin_waivers"
g -C "$SB/super" add .submodule_pin_waivers
bash "$GATE" --root "$SB/super" >"$SB/r3b.out" 2>&1; verdict R3b-waiver-untracked-item 1 "$?" "$SB/r3b.out"

for f in r1 r2 r3 r3a r3b; do echo "--- $f"; grep -vE '^(hint:|warning:)' "$SB/$f.out" | tail -2; done
