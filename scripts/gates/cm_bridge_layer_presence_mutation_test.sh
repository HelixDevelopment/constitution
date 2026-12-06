#!/usr/bin/env bash
# cm_bridge_layer_presence_mutation_test.sh — paired §1.1 mutation test for the
# CM-BRIDGE-LAYER-PRESENCE gate (HXC-159 T-B1.02.3).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# A gate that cannot FAIL is a bluff gate (§11.4 / §1.1). This test PROVES
# cm_bridge_layer_presence.sh genuinely refuses a phase that declares a
# dependency on a non-WIRED Bridge layer, by pointing it at SANDBOXED
# (mktemp -d, never the real tree — §11.4.84) copies of the deps-file and the
# probe report:
#
#   GOLDEN-GOOD  the real, committed deps-file + the real, latest probe
#                report                                          → gate MUST PASS
#   M1           inject a phase declaring a dependency on L5
#                (measured NONEXISTENT)                          → gate MUST FAIL
#   M2           inject a phase declaring a dependency on an
#                UNKNOWN layer id not present in the report      → gate MUST FAIL
#   NEGATIVE     a phase whose declared layers are ALL genuinely
#   CONTROL      WIRED per the report (mirrors the real B2/B3
#                entries) must still PASS even inside the mutated
#                sandbox — proves the gate discriminates per-entry,
#                not "any mutation in the file" → FAIL-everything
#
# Each mutation additionally asserts the gate names the mutated phase id in its
# FAIL line, so a gate failing for an unrelated reason cannot pass this test.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash constitution/scripts/gates/cm_bridge_layer_presence_mutation_test.sh [--quiet]
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The real deps-file + the latest real probe report.json (read-only, copied
#   into a sandbox before any mutation).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One PASS/FAIL line per case + a verdict. Exit 0 — the gate is proven
#   non-bluff. Exit 1 — a mutation did NOT make the gate fail (the gate itself
#   is defective) or a golden-good/negative-control case did not pass.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   NONE on the repo. Every mutation happens inside a `mktemp -d` sandbox
#   removed by the EXIT trap (§11.4.14 / §11.4.84).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, cp. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 · §11.4.84 (sandbox-only mutation) · gate: cm_bridge_layer_presence.sh
#   · probe: probe_bridge_layers.sh
#
# Classification: project-specific (HXC-159 Bridge investigation).
# Last verified: 2026-09-22
set -u

NAME="CM-BRIDGE-LAYER-PRESENCE mutation"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
SELF_DIR=$(cd "$(dirname "$0")" >/dev/null 2>&1 && pwd)
# shellcheck disable=SC1091
. "$SELF_DIR/../lib/default_scan_root.sh" 2>/dev/null && ROOT=$(cm_default_scan_root "$SELF_DIR") || ROOT=""
[ -n "$ROOT" ] || { echo "cannot resolve a default root from the test location" >&2; exit 2; }
GATE="$SELF_DIR/cm_bridge_layer_presence.sh"
REAL_DEPS="$SELF_DIR/../extensions/bridge_phase_layer_deps.json"   # constitution-owned, resolved from the test location (vendored or standalone)
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

FAILS=0
say()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
ok()   { say "  PASS  [$NAME] $*"; }
bad()  { printf '  FAIL  [%s] %s\n' "$NAME" "$*" >&2; FAILS=$((FAILS + 1)); }

TMP=""
cleanup() { [ -z "$TMP" ] || rm -rf "${TMP:?}"; }
trap cleanup EXIT INT TERM

if [ ! -f "$GATE" ]; then
	bad "gate script missing: $GATE"
	echo "== $NAME: FAIL ==" >&2
	exit 1
fi
if [ ! -f "$REAL_DEPS" ]; then
	bad "real deps-file missing: $REAL_DEPS"
	echo "== $NAME: FAIL ==" >&2
	exit 1
fi

LAYERS_DIR="$ROOT/qa-results/hxc159/bridge_layers"
LATEST_RUN=$(ls -1 "$LAYERS_DIR" 2>/dev/null | sort | tail -1)
REAL_REPORT="$LAYERS_DIR/$LATEST_RUN/report.json"
TMP=$(mktemp -d) || { bad "mktemp -d failed"; echo "== $NAME: FAIL ==" >&2; exit 1; }
SANDBOX_DEPS="$TMP/deps.json"
SANDBOX_REPORT="$TMP/report.json"
cp "$REAL_DEPS" "$SANDBOX_DEPS"
if [ -n "$LATEST_RUN" ] && [ -f "$REAL_REPORT" ]; then
	cp "$REAL_REPORT" "$SANDBOX_REPORT"
else
	# No consumer probe report exists (standalone canon). This test is about the GATE'S OWN LOGIC (it proves the gate
	# refuses a bad dependency), so a labelled gate-logic fixture report is legitimate here (§11.4.289(C)(2)): every layer
	# the real deps-file names is WIRED, and L5 is absent (the "measured NONEXISTENT" layer the M1 mutation depends on).
	# It proves the gate decides correctly on a given report, never that any Bridge layer is actually wired.
	say "  NOTE  [$NAME] no consumer probe report under $LAYERS_DIR - using a labelled GATE-LOGIC fixture report (unit class, proves nothing about real layers)"
	python3 - "$REAL_DEPS" "$SANDBOX_REPORT" <<'PYEOF'
import json, sys
deps = json.load(open(sys.argv[1], encoding="utf-8"))
ids = sorted({l for ph in deps.get("phases", {}).values() for l in ph.get("layers", [])} | {"L1", "L2"})
ids = [i for i in ids if i != "L5"]
json.dump({"fixture": "gate-logic-class (not a probe result)", "layers": [{"id": i, "verdict": "WIRED"} for i in ids]},
          open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PYEOF
fi

run_gate() {
	# runs the gate against the sandbox files, quiet, returns its exit code
	bash "$GATE" --deps-file "$SANDBOX_DEPS" --report-file "$SANDBOX_REPORT" --quiet >"$TMP/last_gate.out" 2>&1
	echo $?
}

# ── GOLDEN-GOOD — pristine sandbox copy of the real, committed files ─────────
rc=$(run_gate)
if [ "$rc" -eq 0 ]; then
	ok "golden-good: pristine deps-file + latest report → gate PASSes (rc=0)"
else
	bad "golden-good: pristine deps-file + latest report → gate FAILed (rc=$rc) — the gate itself, or the checked-in dependency data, is broken; see $TMP/last_gate.out"
fi

# ── M1 — inject a phase declaring a dependency on L5 (measured NONEXISTENT) ──
python3 - "$SANDBOX_DEPS" <<'PYEOF'
import json, sys
p = sys.argv[1]
with open(p, encoding="utf-8") as fh:
    doc = json.load(fh)
doc["phases"]["MUTATION-M1-L5-DEPENDENCY"] = {
    "title": "paired-mutation fixture — MUST fail the gate",
    "layers": ["L5"],
}
with open(p, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
PYEOF
rc=$(run_gate)
if [ "$rc" -ne 0 ] && grep -q "MUTATION-M1-L5-DEPENDENCY" "$TMP/last_gate.out" && grep -q "\bL5\b" "$TMP/last_gate.out"; then
	ok "M1: phase declaring an L5 dependency → gate FAILs (rc=$rc), naming the mutated phase + layer"
else
	bad "M1: phase declaring an L5 dependency did NOT make the gate fail correctly (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi
# revert M1 for the next case
cp "$REAL_DEPS" "$SANDBOX_DEPS"

# ── M2 — inject a phase declaring a dependency on an UNKNOWN layer id ────────
python3 - "$SANDBOX_DEPS" <<'PYEOF'
import json, sys
p = sys.argv[1]
with open(p, encoding="utf-8") as fh:
    doc = json.load(fh)
doc["phases"]["MUTATION-M2-UNKNOWN-LAYER"] = {
    "title": "paired-mutation fixture — MUST fail the gate",
    "layers": ["L99-DOES-NOT-EXIST"],
}
with open(p, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
PYEOF
rc=$(run_gate)
if [ "$rc" -ne 0 ] && grep -q "MUTATION-M2-UNKNOWN-LAYER" "$TMP/last_gate.out"; then
	ok "M2: phase declaring a dependency on an unknown layer id → gate FAILs (rc=$rc), naming the mutated phase"
else
	bad "M2: phase declaring a dependency on an unknown layer id did NOT make the gate fail correctly (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi
# revert M2
cp "$REAL_DEPS" "$SANDBOX_DEPS"

# ── NEGATIVE CONTROL — a phase whose layers are ALL genuinely WIRED per the
#    report must still PASS inside the (otherwise pristine) sandbox — proves
#    the gate discriminates per-entry rather than failing on ANY file edit. ───
python3 - "$SANDBOX_DEPS" <<'PYEOF'
import json, sys
p = sys.argv[1]
with open(p, encoding="utf-8") as fh:
    doc = json.load(fh)
doc["phases"]["NEGATIVE-CONTROL-ALL-WIRED"] = {
    "title": "must PASS — mirrors a real, satisfiable dependency",
    "layers": ["L1", "L2"],
}
with open(p, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2)
PYEOF
rc=$(run_gate)
if [ "$rc" -eq 0 ] && grep -q "NEGATIVE-CONTROL-ALL-WIRED" "$TMP/last_gate.out"; then
	ok "negative control: a phase declaring only genuinely-WIRED layers still PASSes inside a mutated-elsewhere sandbox (rc=$rc)"
else
	bad "negative control: a phase declaring only genuinely-WIRED layers did NOT pass (rc=$rc) — the gate is failing on ANY edit, not on the specific bad dependency (a false-positive refusal, §11.4.201(1)); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

# ── verdict ──────────────────────────────────────────────────────────────────
if [ "$FAILS" -eq 0 ]; then
	say "== $NAME: PASS (4/4 cases) =="
	exit 0
fi
printf '== %s: FAIL (%s failing case(s)) ==\n' "$NAME" "$FAILS" >&2
exit 1
