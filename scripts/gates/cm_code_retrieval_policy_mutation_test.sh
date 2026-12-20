#!/usr/bin/env bash
# cm_code_retrieval_policy_mutation_test.sh — paired §1.1 mutation for CM-CODE-RETRIEVAL-POLICY
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove the gate is not decoration: plant ONE defect at a time in a throwaway copy of the audited
# surface and require the gate to FAIL. A gate that stays green while a platform registration, the
# sanctioned-wrapper pointer, a policy marker or a live server is broken is a §11.4 PASS-bluff.
#
#   M1 remove the `lumen` server from the Pi config            → C1-C3-C8 must FAIL
#   M2 point Claude's `codegraph` at the stock binary instead of the wrapper → C1-C3-C8 must FAIL
#   M3 remove the `TIER 2` marker from the policy document     → C4 must FAIL
#   M4 remove the `TIER 1` marker from the skill               → C5 must FAIL
#   M5 replace the codegraph wrapper with one that prints nothing → C6/C6b must FAIL (BLIND is a
#      failure here: an MCP server that answers nothing is not a server)
#   M0 CONTROL: the unmutated copy must PASS (a gate that fails everything proves nothing)
#
# ── Usage ───────────────────────────────────────────────────────────────
#   cm_code_retrieval_policy_mutation_test.sh [--project DIR] [--keep]
#     --project DIR  source repository to copy the surface from (default: the gate's own repo)
#     --keep         keep the scratch directory for inspection
#
# ── Outputs / exit ──────────────────────────────────────────────────────
#   One MUTATION line per case; exit 0 iff the control PASSed and EVERY mutation FAILed.
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed unless --keep).
# ── Dependencies ── bash, python3, the gate under test.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
GATE="$HERE/cm_code_retrieval_policy.sh"
REPO="$(cd -- "$HERE/../.." && pwd -P)"; KEEP=0
while [ $# -gt 0 ]; do
    case "$1" in
        --project) REPO="$2"; shift 2 ;;
        --keep) KEEP=1; shift ;;
        *) echo "usage: $0 [--project DIR] [--keep]" >&2; exit 2 ;;
    esac
done
[ -x "$GATE" ] || { echo "gate not executable: $GATE" >&2; exit 2; }
SCRATCH="$(mktemp -d)"; trap '[ "$KEEP" = 1 ] && echo "kept: $SCRATCH" || rm -rf "${SCRATCH:?must be non-empty}"' EXIT
BAD=0; N=0

fixture() { # build a fresh, KNOWN-GOOD copy of the audited surface
    local d="$SCRATCH/case$1"; rm -rf "${d:?}"; mkdir -p "$d/.pi" "$d/scripts/codegraph" "$d/scripts/lumen" "$d/docs/guides" "$d/skills/tiered-code-retrieval"
    cp "$REPO/.mcp.json" "$d/.mcp.json"
    cp "$REPO/.pi/mcp.json" "$d/.pi/mcp.json"
    cp "$REPO/opencode.json" "$d/opencode.json"
    cp "$REPO/docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md" "$d/docs/guides/"
    cp "$REPO/skills/tiered-code-retrieval/SKILL.md" "$d/skills/tiered-code-retrieval/"
    cp "$REPO/scripts/codegraph/codegraph_mcp.sh" "$d/scripts/codegraph/"
    cp "$REPO/scripts/lumen/lumen_mcp.sh" "$d/scripts/lumen/"
    chmod +x "$d/scripts/codegraph/codegraph_mcp.sh" "$d/scripts/lumen/lumen_mcp.sh"
    printf '%s' "$d"
}

expect() { # expect <name> <want: PASS|FAIL> <gate-args...>
    local name="$1" want="$2"; shift 2
    local out rc
    out="$(bash "$GATE" "$@" 2>&1)"; rc=$?
    N=$((N + 1))
    if [ "$want" = PASS ] && [ "$rc" -eq 0 ]; then echo "MUTATION $name OK control-passes"
    elif [ "$want" = FAIL ] && [ "$rc" -ne 0 ]; then echo "MUTATION $name OK gate-refused rc=$rc"
    else echo "MUTATION $name BROKEN wanted=$want rc=$rc :: $(printf '%s' "$out" | grep -E 'VERDICT|CHECK' | tail -2 | tr '\n' ' ')"; BAD=$((BAD + 1)); fi
}

# M0 control
D="$(fixture 0)"; expect M0-control PASS --project "$D" --config-only

# M1: Pi config loses `lumen`
D="$(fixture 1)"
python3 - "$D/.pi/mcp.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["mcpServers"].pop("lumen", None)
json.dump(d, open(p, "w"), indent=2)
PY
expect M1-pi-lumen-removed FAIL --project "$D" --config-only

# M2: Claude config points `codegraph` at the stock binary instead of the wrapper
D="$(fixture 2)"
python3 - "$D/.mcp.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["mcpServers"]["codegraph"] = {"command": "codegraph", "args": ["serve", "--mcp"]}
json.dump(d, open(p, "w"), indent=2)
PY
expect M2-stock-binary-substituted FAIL --project "$D" --config-only

# M3: policy document loses the TIER 2 marker
D="$(fixture 3)"
sed -i 's/TIER 2/TIER-TWO/g' "$D/docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md"
expect M3-policy-marker-removed FAIL --project "$D" --config-only

# M4: skill loses the TIER 1 marker
D="$(fixture 4)"
sed -i 's/TIER 1/TIER-ONE/g' "$D/skills/tiered-code-retrieval/SKILL.md"
expect M4-skill-marker-removed FAIL --project "$D" --config-only

# M5: codegraph wrapper answers nothing (a registered server that is not a server)
D="$(fixture 5)"
printf '#!/usr/bin/env bash\nexit 0\n' > "$D/scripts/codegraph/codegraph_mcp.sh"
chmod +x "$D/scripts/codegraph/codegraph_mcp.sh"
expect M5-silent-server FAIL --project "$D" --timeout 20
# M5b (round 7, review r6 N12): a silent server is BLIND: exit 2, a `CHECK C6 BLIND` line, never a `PASS BLIND` line
out5="$(bash "$GATE" --project "$D" --timeout 20 2>&1)"; rc5=$?; N=$((N + 1))
if [ "$rc5" -eq 2 ] && grep -q '^CHECK C6 BLIND ' <<<"$out5" && ! grep -q 'PASS BLIND' <<<"$out5" && grep -q '^VERDICT: BLIND ' <<<"$out5"; then echo "MUTATION M5b-silent-server-is-BLIND OK rc=2"
else echo "MUTATION M5b-silent-server-is-BLIND BROKEN rc=$rc5 :: $(printf '%s' "$out5" | grep -E 'VERDICT|CHECK' | tail -3 | tr '\n' ' ')"; BAD=$((BAD + 1)); fi

echo "TOTAL mutations=$N broken=$BAD"
[ "$BAD" -eq 0 ] && { echo "MUTATION RESULT: PASS (every planted defect was caught)"; exit 0; }
echo "MUTATION RESULT: FAIL ($BAD case(s) did not behave)"; exit 1
