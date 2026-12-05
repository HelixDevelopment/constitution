#!/usr/bin/env bash
# =============================================================================
# cm_agent_stack_no_fail_open_mutation_test.sh — paired §1.1 mutation for
# CM-AGENT-STACK-NO-FAIL-OPEN (CON-656).
#
# ── The mutations are BEHAVIOURAL, not textual (§11.4.115(F)) ───────────────
# Deleting the literal strings the gate greps for would prove only that the gate
# can read its own source. Each mutation below instead RESTORES the real defect
# while leaving every string in place, and the test requires the NAMED assertion
# to move PASS -> FAIL and back:
#
#   M1  the DETECTOR was neutered: a row's `danger` cell is changed from its real
#       dangerous value to an impossible one, so the rule can no longer fire on
#       the artifact that genuinely holds the permissive setting. This is the
#       "a check whose paired mutation does not make it fail is decoration" case
#       (§1.1): with the detector blind, AS-2 must FAIL (the analyzer's own
#       golden-bad fixture stops firing) and AS-3 must FAIL.
#   M2  the REPOSITORY regressed: a repo-scope hook emitter loses its `timeout`
#       token (the exact pre-fix state of scripts/install_action_prefix.sh).
#       AS-3 must FAIL and name the emitter rule.
#   M3  the AUTHORITY regressed: the repo `.mcp.json` is removed, restoring the
#       SC-12 "the repository declares nothing" state. AS-3 must FAIL.
#   M4  the whole mechanism is missing: the analyzer is deleted. AS-1 must FAIL
#       (never BLIND-as-pass), and the gate must exit non-zero.
#
# ── Single-resource-owner (§11.4.84) ────────────────────────────────────────
# Every mutation is applied to an out-of-repo COPY of the gate + the module. The
# tracked files are never edited; their sha256 is captured before and after and
# compared, so "restored" is a measured fact rather than an assumption.
#
# Usage : bash cm_agent_stack_no_fail_open_mutation_test.sh
# Exit  : 0 the pair is VALID (each mutation flips the named assertion, restore
#         brings it back, tracked files untouched) · 1 the pair was NOT shown.
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_agent_stack_no_fail_open.sh"
MOD_DIR="$REPO/scripts/agent_stack"

fails=0
say() { printf '%s\n' "$*"; }
ok() { say "  [ok]   $*"; }
bad() {
    fails=$((fails + 1))
    say "  [FAIL] $*"
}

for f in "$GATE_SRC" "$MOD_DIR/agent_stack_lib.py" "$MOD_DIR/verify_agent_stack_policy.py" "$MOD_DIR/policy.tsv"; do
    [ -f "$f" ] || {
        say "PAIR-NOT-DEMONSTRATED: required file absent: $f"
        exit 1
    }
done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_agent_stack_mut.XXXXXX")" || exit 2
# shellcheck disable=SC2064
trap 'rm -rf -- "$TMP"' EXIT INT TERM

sha_before="$(sha256sum "$MOD_DIR/agent_stack_lib.py" "$MOD_DIR/verify_agent_stack_policy.py" "$MOD_DIR/policy.tsv" 2>/dev/null | sha256sum | cut -d' ' -f1)"

# Build a sandbox that looks like the repository for the gate's purposes:
#   <sandbox>/scripts/gates/cm_agent_stack_no_fail_open.sh
#   <sandbox>/scripts/agent_stack/{lib,verifier,applier,policy}
#   <sandbox>/.mcp.json
#   <sandbox>/scripts/install_action_prefix.sh         (the SC-14 emitter)
#   <sandbox>/scripts/label-sync/install_label_sync.sh (the SC-14 emitter)
make_sandbox() { # $1 = dir
    local d=$1
    mkdir -p "$d/scripts/gates" "$d/scripts/agent_stack" "$d/scripts/label-sync"
    cp "$GATE_SRC" "$d/scripts/gates/"
    cp "$MOD_DIR/agent_stack_lib.py" "$MOD_DIR/verify_agent_stack_policy.py" "$d/scripts/agent_stack/"
    cp "$MOD_DIR/apply_agent_stack_policy.py" "$d/scripts/agent_stack/" 2>/dev/null || :
    cp "$MOD_DIR/policy.tsv" "$d/scripts/agent_stack/"
    cp "$REPO/.mcp.json" "$d/.mcp.json" 2>/dev/null || printf '{\n  "mcpServers": {}\n}\n' >"$d/.mcp.json"
    cp "$REPO/scripts/install_action_prefix.sh" "$d/scripts/install_action_prefix.sh" 2>/dev/null ||
        printf '#!/bin/sh\n# timeout 10\n' >"$d/scripts/install_action_prefix.sh"
    cp "$REPO/scripts/label-sync/install_label_sync.sh" "$d/scripts/label-sync/install_label_sync.sh" 2>/dev/null ||
        printf '#!/bin/sh\n# timeout 5\n' >"$d/scripts/label-sync/install_label_sync.sh"
}

run_gate() { # $1 = sandbox -> prints "<rc>|<output>"
    local rc=0 out
    out="$(HELIX_AGENT_STACK_HOME="$TMP/emptyhome" bash "$1/scripts/gates/cm_agent_stack_no_fail_open.sh" --root "$1" 2>&1)" || rc=$?
    printf '%s|%s' "$rc" "$out"
}

verdict_of() { # $1 = gate output, $2 = assertion id -> PASS|FAIL|BLIND|SKIP|NONE
    printf '%s' "$1" | grep -F "$2" | head -1 | cut -f3
}

mkdir -p "$TMP/emptyhome"

# ── direction 0: baseline on an unmutated copy ─────────────────────────────
say '=== CON-656 paired §1.1 mutation for CM-AGENT-STACK-NO-FAIL-OPEN ==='
BASE="$TMP/base"
make_sandbox "$BASE"
base="$(run_gate "$BASE")"
base_rc=${base%%|*}
base_out=${base#*|}
for id in AS-1-MECHANISM-PRESENT AS-2-ANALYZER-SELFTEST-PASSES AS-3-REPO-SCOPE-SAFE; do
    v="$(verdict_of "$base_out" "$id")"
    if [ "$v" = PASS ]; then ok "baseline $id = PASS"; else bad "baseline $id = ${v:-absent} (the mutation cannot be shown to flip an assertion that is not passing)"; fi
done
if [ "$base_rc" -eq 0 ]; then ok "baseline gate exit 0"; else bad "baseline gate exit $base_rc (expected 0)"; fi

# ── M1: the DETECTOR is neutered (danger cell no longer matches reality) ────
say '--- M1: a fail_open rule can no longer fire (danger cell changed) ---'
M1="$TMP/m1"
make_sandbox "$M1"
python3 - "$M1/scripts/agent_stack/policy.tsv" <<'PY'
import sys
p = sys.argv[1]
out = []
changed = 0
for line in open(p, encoding="utf-8").read().split("\n"):
    cells = line.split("\t")
    if len(cells) == 9 and cells[0] == "fail_open" and cells[1] == "claude" and "enableAllProjectMcpServers" in cells[3]:
        cells[5] = "false"      # the real dangerous value is `true`; now the rule can never fire
        line = "\t".join(cells)
        changed += 1
    out.append(line)
open(p, "w", encoding="utf-8").write("\n".join(out))
print(f"mutated {changed} row(s)")
PY
m1="$(run_gate "$M1")"
m1_rc=${m1%%|*}
m1_out=${m1#*|}
v2="$(verdict_of "$m1_out" AS-2-ANALYZER-SELFTEST-PASSES)"
if [ "$v2" = FAIL ]; then
    ok "M1 flipped AS-2 PASS -> FAIL: with the dangerous value unmatched, the analyzer's own golden-bad fixture stops firing (the detector was load-bearing)"
else
    bad "M1 left AS-2 = ${v2:-absent} (expected FAIL) — AS-2 does not actually depend on the rule firing"
fi
if [ "$m1_rc" -ne 0 ]; then ok "M1 made the gate exit non-zero ($m1_rc)"; else bad "M1 left the gate exit 0 — a neutered detector would ship"; fi

# ── M2: a repository hook EMITTER loses its budget token (SC-14 regressed) ─
say '--- M2: install_action_prefix.sh emits hooks with no timeout again ---'
M2="$TMP/m2"
make_sandbox "$M2"
python3 - "$M2/scripts/install_action_prefix.sh" <<'PY'
import sys
p = sys.argv[1]
text = open(p, encoding="utf-8").read()
# Remove the budget token entirely, keeping the shebang (so the needle still sees
# the file and the zero is a REAL absence rather than a blind one).
open(p, "w", encoding="utf-8").write(text.replace("timeout", "to""ken_removed"))
PY
m2="$(run_gate "$M2")"
m2_rc=${m2%%|*}
m2_out=${m2#*|}
v3="$(verdict_of "$m2_out" AS-3-REPO-SCOPE-SAFE)"
if [ "$v3" = FAIL ]; then
    ok "M2 flipped AS-3 PASS -> FAIL: the emitter rule fails when a repository file that writes hooks has no budget token"
else
    bad "M2 left AS-3 = ${v3:-absent} (expected FAIL)"
fi
if printf '%s' "$m2_out" | grep -q 'EMITTER-CLAUDE-TIMEOUT'; then
    ok "M2's AS-3 message names the emitter rule (the finding is attributable, not a bare failure)"
else
    bad "M2's AS-3 message does not name EMITTER-CLAUDE-TIMEOUT — an unattributable failure cannot be acted on"
fi

# ── M3: the repo's project-scope authority disappears (SC-12 regressed) ────
say '--- M3: the repository declares no project MCP authority again ---'
M3="$TMP/m3"
make_sandbox "$M3"
rm -f "$M3/.mcp.json"
m3="$(run_gate "$M3")"
m3_rc=${m3%%|*}
m3_out=${m3#*|}
v4="$(verdict_of "$m3_out" AS-3-REPO-SCOPE-SAFE)"
if [ "$v4" = FAIL ]; then
    ok "M3 flipped AS-3 PASS -> FAIL: an absent project-scope authority is a defect, not an honest absence"
else
    bad "M3 left AS-3 = ${v4:-absent} (expected FAIL)"
fi

# ── M4: the mechanism is gone (must be FAIL/BLIND, never PASS) ─────────────
say '--- M4: the analyzer is deleted ---'
M4="$TMP/m4"
make_sandbox "$M4"
rm -f "$M4/scripts/agent_stack/agent_stack_lib.py"
m4="$(run_gate "$M4")"
m4_rc=${m4%%|*}
m4_out=${m4#*|}
v5="$(verdict_of "$m4_out" AS-1-MECHANISM-PRESENT)"
if [ "$v5" = FAIL ]; then ok "M4 flipped AS-1 PASS -> FAIL: a missing mechanism is reported, never skipped"; else bad "M4 left AS-1 = ${v5:-absent} (expected FAIL)"; fi
if [ "$m4_rc" -ne 0 ]; then ok "M4 made the gate exit non-zero ($m4_rc)"; else bad "M4 left the gate exit 0 with no analyzer at all"; fi

# ── direction N: restore (a fresh sandbox) brings every assertion back ─────
say '--- restore: a fresh unmutated copy must be PASS again ---'
REST="$TMP/restore"
make_sandbox "$REST"
rest="$(run_gate "$REST")"
rest_rc=${rest%%|*}
rest_out=${rest#*|}
for id in AS-1-MECHANISM-PRESENT AS-2-ANALYZER-SELFTEST-PASSES AS-3-REPO-SCOPE-SAFE; do
    v="$(verdict_of "$rest_out" "$id")"
    if [ "$v" = PASS ]; then ok "$id restored to PASS"; else bad "$id = ${v:-absent} after restore — a one-way flip does not demonstrate a pair"; fi
done
if [ "$rest_rc" -eq 0 ]; then ok "restored gate exit 0"; else bad "restored gate exit $rest_rc"; fi

# ── the tracked files were never touched ──────────────────────────────────
sha_after="$(sha256sum "$MOD_DIR/agent_stack_lib.py" "$MOD_DIR/verify_agent_stack_policy.py" "$MOD_DIR/policy.tsv" 2>/dev/null | sha256sum | cut -d' ' -f1)"
if [ "$sha_before" = "$sha_after" ]; then
    ok "tracked module files unchanged (sha256 $sha_before) — single-resource-owner respected (§11.4.84)"
else
    bad "the TRACKED module changed during this run ($sha_before -> $sha_after); that is a working-tree violation, not a test result"
fi

say ''
if [ "$fails" -eq 0 ]; then
    say '=== MUTATION PAIR VALID — the detector, the emitter rule, the authority rule and the mechanism assertion are all load-bearing ==='
    exit 0
fi
say "=== PAIR NOT DEMONSTRATED ($fails failed) ==="
exit 1
