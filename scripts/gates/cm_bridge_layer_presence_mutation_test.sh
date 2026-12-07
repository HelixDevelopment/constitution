#!/usr/bin/env bash
# cm_bridge_layer_presence_mutation_test.sh — paired §1.1 mutation test for the
# CM-BRIDGE-LAYER-PRESENCE gate (HXC-159 T-B1.02.3).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# A gate that cannot FAIL is a bluff gate (§11.4 / §1.1). cm_bridge_layer_presence.sh
# CROSS-CHECKS a DATA declaration against a probe REPORT: it decides
# "every layer a phase declares is WIRED per this report", and it never observes
# a Bridge layer itself. This test therefore falsifies exactly that decision —
# the gate's own logic — and nothing more.
#
# IT DOES NOT PROVE ANY BRIDGE LAYER IS PRESENT (§11.4.289(C)(2)): every report
# used here is a LABELLED GATE-LOGIC FIXTURE, and the layer-presence measurement
# is probe_bridge_layers.sh's contract, not this gate's. A green run of this
# test means "the gate decides correctly given a report", never "the layers are
# wired".
#
# ── Why every fixture report is built, never borrowed (§11.4.201(1)) ─────────
# An earlier revision of this test took its GOLDEN-GOOD and NEGATIVE-CONTROL
# cases from the REAL latest probe report and assumed the declared layers were
# WIRED in it. L1 has measured PARTIAL in every probe run on this host, so those
# two cases were RED while proving nothing, AND — measured 2026-12-07 — a gate
# mutated to treat PARTIAL as WIRED turned the suite from RED to GREEN: the pair
# rewarded the broken gate. The fixtures below are built from the declared layer
# set with explicit verdicts, so no case depends on host state and no case can be
# satisfied by a gate that accepts a non-WIRED verdict.
#
# ── Cases ────────────────────────────────────────────────────────────────────
#   G1   golden-good: every declared layer WIRED                        → PASS
#   G2   real-pair agreement oracle: the gate's exit code equals the
#        exit code independently recomputed from the REAL latest report
#        (honest SKIP when no real report exists — never a silent pass)
#   M1   every non-WIRED verdict string — PARTIAL / DESIGNED-ONLY /
#        NONEXISTENT / `wired` (case) / `WIRED-ish` (garbage) on a
#        DECLARED layer → FAIL, naming phase + verdict   (5 sub-cases)
#   M2   an UNKNOWN layer id not present in the vocabulary/report       → FAIL
#   M3   a DECLARED layer absent from the report entirely               → FAIL
#   M4   per-entry discrimination: a PARTIAL-backed phase FAILs while a
#        WIRED-backed phase in the SAME run still PASSes                → FAIL
#   NC   negative control: all-WIRED report + an extra declared phase   → PASS
#   R1   deps-file missing               → refuse (rc != 0, never PASS)
#   R2   deps-file invalid JSON          → refuse
#   R3   deps-file 'phases' not an object → refuse
#   R4   report-file missing             → refuse (an absent measurement is
#                                           NOT evidence every layer is wired)
#
# Each mutation additionally asserts the gate NAMES the mutated phase id (and,
# for M1, the offending verdict string) in its output, so a gate failing for an
# unrelated reason cannot satisfy the case (§11.4.194(6)(d)).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash constitution/scripts/gates/cm_bridge_layer_presence_mutation_test.sh [--quiet]
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The real committed deps-file (read-only, copied into a sandbox). The real
#   latest probe report is read ONLY by G2, and only when it exists.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One PASS/FAIL/SKIP line per case + a verdict line.
#   Exit 0 — the gate is proven non-bluff. Exit 1 — a mutation did NOT make the
#   gate fail (the gate itself is defective), or a golden-good /
#   negative-control / refusal case did not behave as required. Exit 2 — the
#   harness could not run (a precondition such as the gate or deps-file is
#   missing), which is NOT the same finding as exit 1 (§11.4.273: never report
#   "the gate is defective" for "the harness could not start").
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   NONE on the repo. Every mutation happens inside a `mktemp -d` sandbox
#   removed by the EXIT trap (§11.4.14 / §11.4.84).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, cp. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 · §11.4.84 (sandbox-only mutation) · §11.4.201 (guard asserts the real
#   condition; conservative default on an unresolvable signal) · §11.4.289(C)(2)
#   (a gate-logic fixture proves the gate, never the guarded thing) · gate:
#   cm_bridge_layer_presence.sh · probe: probe_bridge_layers.sh
#
# Classification: project-specific (HXC-159 Bridge investigation).
# Last verified: 2026-12-07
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
SKIPS=0
say()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
ok()   { say "  PASS  [$NAME] $*"; }
skip() { SKIPS=$((SKIPS + 1)); say "  SKIP  [$NAME] $*"; }
bad()  { printf '  FAIL  [%s] %s\n' "$NAME" "$*" >&2; FAILS=$((FAILS + 1)); }

TMP=""
cleanup() { [ -z "$TMP" ] || rm -rf "${TMP:?}"; }
trap cleanup EXIT INT TERM

harness_abort() { printf '  ABORT [%s] %s\n' "$NAME" "$*" >&2; printf '== %s: ABORTED (harness precondition, not a gate finding) ==\n' "$NAME" >&2; exit 2; }

[ -f "$GATE" ]      || harness_abort "gate script missing: $GATE"
[ -f "$REAL_DEPS" ] || harness_abort "real deps-file missing: $REAL_DEPS"

LAYERS_DIR="$ROOT/qa-results/hxc159/bridge_layers"
LATEST_RUN=$(ls -1 "$LAYERS_DIR" 2>/dev/null | sort | tail -1)
REAL_REPORT=""
[ -n "$LATEST_RUN" ] && [ -f "$LAYERS_DIR/$LATEST_RUN/report.json" ] && REAL_REPORT="$LAYERS_DIR/$LATEST_RUN/report.json"

TMP=$(mktemp -d) || harness_abort "mktemp -d failed"
DEPS="$TMP/deps.json"
REPORT="$TMP/report.json"
cp "$REAL_DEPS" "$DEPS"

say "  NOTE  [$NAME] every report below is a LABELLED GATE-LOGIC FIXTURE (§11.4.289(C)(2)): this proves the GATE decides"
say "  NOTE  [$NAME] correctly given a report; it proves nothing about whether any real Bridge layer is wired."

# ── helpers ──────────────────────────────────────────────────────────────────
# run_gate <deps> <report> → prints the gate's exit code. `$?` is captured on
# its own line immediately after the command, before any other expansion can
# overwrite it (§11.4.273(g)).
run_gate() {
	bash "$GATE" --deps-file "$1" --report-file "$2" >"$TMP/last_gate.out" 2>&1
	local rc=$?
	printf '%s\n' "$rc"
}

# write_report <deps-file> <out> [override]... — builds a fixture report in
# which every layer the deps-file declares is WIRED, then applies each
# `LID=VERDICT` override (an override for a layer the deps-file does not declare
# ADDS that layer). One entry per id: never a duplicate that a reader could
# resolve two ways.
write_report() {
	local deps="$1" out="$2"; shift 2
	python3 - "$deps" "$out" "$@" <<'PYEOF'
import json, sys
deps_path, out_path, overrides = sys.argv[1], sys.argv[2], sys.argv[3:]
doc = json.load(open(deps_path, encoding="utf-8"))
order, verdicts = [], {}
for body in doc.get("phases", {}).values():
    for lid in body.get("layers", []):
        if lid not in verdicts:
            order.append(lid)
            verdicts[lid] = "WIRED"
for ov in overrides:
    lid, _, verdict = ov.partition("=")
    if lid not in verdicts:
        order.append(lid)
    verdicts[lid] = verdict
json.dump({"schema_version": "1.0",
           "fixture": "gate-logic-class (not a probe result)",
           "layers": [{"id": i, "verdict": verdicts[i],
                       "fixture": "gate-logic-class (not a probe result)"} for i in order]},
          open(out_path, "w", encoding="utf-8"), indent=2)
PYEOF
}

# write_report_without <deps-file> <out> <excluded-lid> — same, minus one layer.
write_report_without() {
	python3 - "$1" "$2" "$3" <<'PYEOF'
import json, sys
deps_path, out_path, exclude = sys.argv[1], sys.argv[2], sys.argv[3]
doc = json.load(open(deps_path, encoding="utf-8"))
ids = []
for body in doc.get("phases", {}).values():
    for lid in body.get("layers", []):
        if lid not in ids and lid != exclude:
            ids.append(lid)
if not ids:
    print("test-harness: the deps-file declares only the excluded layer", file=sys.stderr)
    sys.exit(1)
json.dump({"schema_version": "1.0",
           "fixture": "gate-logic-class (not a probe result)",
           "layers": [{"id": i, "verdict": "WIRED",
                       "fixture": "gate-logic-class (not a probe result)"} for i in ids]},
          open(out_path, "w", encoding="utf-8"), indent=2)
PYEOF
}

DECLARED=$(python3 - "$REAL_DEPS" <<'PYEOF'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
for phase, body in sorted(doc.get("phases", {}).items()):
    for lid in body.get("layers", []):
        print(f"{phase}:{lid}")
PYEOF
) || harness_abort "cannot read declared layers from $REAL_DEPS"
[ -n "$DECLARED" ] || harness_abort "the real deps-file declares no layer dependency — this test needs at least one to falsify"
FIRST_PAIR=${DECLARED%%$'\n'*}
FIRST_PHASE=${FIRST_PAIR%%:*}
FIRST_LID=${FIRST_PAIR#*:}

say "  NOTE  [$NAME] declared dependency under test: phase $FIRST_PHASE -> layer $FIRST_LID"

# ── G1 — GOLDEN-GOOD: every declared layer WIRED in the fixture report ───────
write_report "$DEPS" "$REPORT"
rc=$(run_gate "$DEPS" "$REPORT")
if [ "$rc" -eq 0 ] && grep -q "phase $FIRST_PHASE → layer $FIRST_LID: WIRED" "$TMP/last_gate.out"; then
	ok "G1 golden-good: every declared layer WIRED → gate PASSes (rc=$rc) and reports the declared pair as WIRED"
else
	bad "G1 golden-good: every declared layer WIRED but the gate did not PASS (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

# ── G2 — REAL-PAIR AGREEMENT ORACLE: the gate's verdict on the REAL report must
#    equal the verdict independently recomputed from that report. This is the
#    honest form of the old "golden-good on the real pair": it asserts
#    AGREE-WITH-ITS-INPUT instead of assuming the input happens to be all-WIRED,
#    so it holds whatever the host measures. ──────────────────────────────────
if [ -n "$REAL_REPORT" ]; then
	expected=$(python3 - "$REAL_DEPS" "$REAL_REPORT" <<'PYEOF'
import json, sys
deps = json.load(open(sys.argv[1], encoding="utf-8"))
rep = json.load(open(sys.argv[2], encoding="utf-8"))
verdicts = {l.get("id"): l.get("verdict") for l in rep.get("layers", [])}
bad = sum(1 for body in deps.get("phases", {}).values()
          for lid in body.get("layers", []) if verdicts.get(lid) != "WIRED")
print(0 if bad == 0 else 1)
PYEOF
)
	rc=$(run_gate "$DEPS" "$REAL_REPORT")
	if [ "$rc" -eq "$expected" ]; then
		ok "G2 real-pair agreement: gate rc=$rc equals the independently recomputed expectation (rc=$expected) for $(basename "$(dirname "$REAL_REPORT")")"
		if [ "$rc" -ne 0 ] && ! grep -q "not WIRED" "$TMP/last_gate.out"; then
			bad "G2 real-pair agreement: the gate agreed on the exit code but named no non-WIRED layer; output:"
			sed 's/^/         /' "$TMP/last_gate.out" >&2
		fi
	else
		bad "G2 real-pair agreement: gate rc=$rc but the report independently implies rc=$expected — the gate disagrees with the input it is given; output:"
		sed 's/^/         /' "$TMP/last_gate.out" >&2
	fi
else
	skip "G2 real-pair agreement: no consumer probe report under $LAYERS_DIR — nothing to agree WITH (honest SKIP, never a pass)"
fi

# ── M1 — EVERY non-WIRED verdict string on a DECLARED layer MUST fail. This is
#    the load-bearing case: without it a gate that treats PARTIAL or
#    DESIGNED-ONLY as WIRED (or that normalises case, or substring-matches
#    "WIRED") passes the whole suite. ────────────────────────────────────────
for verdict in "PARTIAL" "DESIGNED-ONLY" "NONEXISTENT" "wired" "WIRED-ish"; do
	write_report "$DEPS" "$REPORT" "$FIRST_LID=$verdict"
	rc=$(run_gate "$DEPS" "$REPORT")
	if [ "$rc" -ne 0 ] \
	   && grep -qF "phase $FIRST_PHASE declares dependency on layer $FIRST_LID, whose measured verdict is '$verdict'" "$TMP/last_gate.out" \
	   && grep -q "not WIRED" "$TMP/last_gate.out"; then
		ok "M1[$verdict]: declared layer measured $verdict → gate FAILs (rc=$rc), naming the phase, the layer and the verdict"
	else
		bad "M1[$verdict]: declared layer measured $verdict did NOT make the gate fail correctly (rc=$rc) — the gate accepts a non-WIRED verdict as if it were WIRED; output:"
		sed 's/^/         /' "$TMP/last_gate.out" >&2
	fi
done

# ── M2 — an id that is not a layer at all (syntactically outside the L1..L7
#    vocabulary) and appears nowhere in the report. NOTE the gate's contract is
#    declaration-vs-REPORT, not declaration-vs-vocabulary: it has no L1..L7
#    constant and never claims one, so this case asserts only that an id the
#    report cannot resolve is refused. Asserting more would be inventing a
#    requirement the gate does not have (see the registry evidence column). ───
write_report "$DEPS" "$REPORT"   # built from the PRISTINE deps-file, so it cannot carry the unknown id
python3 - "$DEPS" <<'PYEOF'
import json, sys
p = sys.argv[1]
doc = json.load(open(p, encoding="utf-8"))
doc["phases"]["MUTATION-M2-UNKNOWN-LAYER"] = {
    "title": "paired-mutation fixture — MUST fail the gate",
    "layers": ["L99-DOES-NOT-EXIST"],
}
json.dump(doc, open(p, "w", encoding="utf-8"), indent=2)
PYEOF
rc=$(run_gate "$DEPS" "$REPORT")
if [ "$rc" -ne 0 ] \
   && grep -q "MUTATION-M2-UNKNOWN-LAYER" "$TMP/last_gate.out" \
   && grep -qF "declares dependency on unknown layer 'L99-DOES-NOT-EXIST'" "$TMP/last_gate.out"; then
	ok "M2: phase declaring a non-vocabulary layer id absent from the report → gate FAILs (rc=$rc), naming the mutated phase and the id"
else
	bad "M2: phase declaring a non-vocabulary layer id absent from the report did not fail correctly (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi
cp "$REAL_DEPS" "$DEPS"

# ── M3 — a DECLARED layer ABSENT from the report entirely (a real vocabulary id
#    that the report simply does not carry). Distinct input shape from M2: the
#    id IS legitimate, the report is SILENT about it, and silence must not be
#    read as WIRED (§11.4.201(6) false-null). ───────────────────────────────
if write_report_without "$DEPS" "$REPORT" "$FIRST_LID" 2>/dev/null; then
	rc=$(run_gate "$DEPS" "$REPORT")
	if [ "$rc" -ne 0 ] && grep -qF "phase $FIRST_PHASE declares dependency on unknown layer '$FIRST_LID'" "$TMP/last_gate.out"; then
		ok "M3: a declared layer absent from the report → gate FAILs (rc=$rc) instead of reading silence as WIRED"
	else
		bad "M3: a declared layer absent from the report did NOT make the gate fail correctly (rc=$rc) — an absent measurement is being read as WIRED; output:"
		sed 's/^/         /' "$TMP/last_gate.out" >&2
	fi
else
	skip "M3 declared layer absent from report: the deps-file declares exactly one layer, so an 'absent' report cannot be built without emptying it (R4 covers the empty case)"
fi

# ── M4 — PER-ENTRY DISCRIMINATION: a PARTIAL-backed phase FAILs while a
#    WIRED-backed phase in the SAME run still PASSes. This is the anti-"fail
#    everything" guard, done on a built fixture so it cannot be satisfied by a
#    gate that reddens on any edit. ──────────────────────────────────────────
M4_PARTIAL_LID=$([ "$FIRST_LID" = "L4" ] && printf 'L7' || printf 'L4')
python3 - "$DEPS" "$M4_PARTIAL_LID" <<'PYEOF'
import json, sys
p, lid = sys.argv[1], sys.argv[2]
doc = json.load(open(p, encoding="utf-8"))
doc["phases"]["MUTATION-M4-PARTIAL-BACKED"] = {"title": "backed by a non-WIRED layer — MUST fail", "layers": [lid]}
json.dump(doc, open(p, "w", encoding="utf-8"), indent=2)
PYEOF
write_report "$DEPS" "$REPORT" "$M4_PARTIAL_LID=PARTIAL"
rc=$(run_gate "$DEPS" "$REPORT")
if [ "$rc" -ne 0 ] \
   && grep -qF "MUTATION-M4-PARTIAL-BACKED declares dependency on layer $M4_PARTIAL_LID, whose measured verdict is 'PARTIAL'" "$TMP/last_gate.out" \
   && grep -q "phase $FIRST_PHASE → layer $FIRST_LID: WIRED" "$TMP/last_gate.out"; then
	ok "M4: the PARTIAL-backed phase FAILs while the WIRED-backed phase in the same run still PASSes (rc=$rc) — per-entry, not per-file"
else
	bad "M4: per-entry discrimination failed (rc=$rc) — either the PARTIAL-backed phase was accepted, or the WIRED-backed phase was collateral-failed (a false-positive refusal, §11.4.201(1)); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi
cp "$REAL_DEPS" "$DEPS"

# ── NC — NEGATIVE CONTROL: an all-WIRED report plus an EXTRA declared phase
#    still PASSes, so the gate is not failing merely because the deps-file was
#    edited. ──────────────────────────────────────────────────────────────────
python3 - "$DEPS" <<'PYEOF'
import json, sys
p = sys.argv[1]
doc = json.load(open(p, encoding="utf-8"))
doc["phases"]["NEGATIVE-CONTROL-ALL-WIRED"] = {"title": "must PASS", "layers": ["L1", "L2"]}
json.dump(doc, open(p, "w", encoding="utf-8"), indent=2)
PYEOF
write_report "$DEPS" "$REPORT"
rc=$(run_gate "$DEPS" "$REPORT")
if [ "$rc" -eq 0 ] && grep -q "phase NEGATIVE-CONTROL-ALL-WIRED → layer L2: WIRED" "$TMP/last_gate.out"; then
	ok "NC negative control: all-WIRED report + an extra declared phase → gate PASSes (rc=$rc)"
else
	bad "NC negative control: all-WIRED report + an extra declared phase did NOT pass (rc=$rc) — the gate is failing on ANY edit, not on the specific bad dependency (a false-positive refusal, §11.4.201(1)); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi
cp "$REAL_DEPS" "$DEPS"

# ── R1..R4 — CONSERVATIVE-DEFAULT REFUSALS (§11.4.201(4)). An unresolvable
#    precondition must REFUSE; a PASS here would assert every layer is wired
#    from no evidence at all. ────────────────────────────────────────────────
write_report "$DEPS" "$REPORT"

rc=$(run_gate "$TMP/no-such-deps.json" "$REPORT")
if [ "$rc" -ne 0 ] && grep -q "deps-file MISSING" "$TMP/last_gate.out"; then
	ok "R1: deps-file missing → gate REFUSES (rc=$rc), it does not PASS on an absent declaration"
else
	bad "R1: deps-file missing did not refuse (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

printf '{ this is not json\n' >"$TMP/bad-deps.json"
rc=$(run_gate "$TMP/bad-deps.json" "$REPORT")
if [ "$rc" -ne 0 ] && grep -q "deps-file is not valid JSON" "$TMP/last_gate.out"; then
	ok "R2: deps-file invalid JSON → gate REFUSES (rc=$rc)"
else
	bad "R2: deps-file invalid JSON did not refuse (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

python3 -c 'import json,sys; json.dump({"phases": ["not", "an", "object"]}, open(sys.argv[1], "w"))' "$TMP/bad-phases.json"
rc=$(run_gate "$TMP/bad-phases.json" "$REPORT")
if [ "$rc" -ne 0 ] && grep -q "deps-file 'phases' key is not an object" "$TMP/last_gate.out"; then
	ok "R3: deps-file 'phases' not an object → gate REFUSES (rc=$rc)"
else
	bad "R3: deps-file 'phases' not an object did not refuse (rc=$rc); output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

rc=$(run_gate "$DEPS" "$TMP/no-such-report.json")
if [ "$rc" -ne 0 ] && grep -q "no probe report.json found" "$TMP/last_gate.out"; then
	ok "R4: probe report missing → gate REFUSES (rc=$rc); an absent measurement is never evidence every layer is wired"
else
	bad "R4: probe report missing did not refuse (rc=$rc) — the gate PASSes with no measurement at all; output:"
	sed 's/^/         /' "$TMP/last_gate.out" >&2
fi

# ── verdict ──────────────────────────────────────────────────────────────────
if [ "$FAILS" -eq 0 ]; then
	say "== $NAME: PASS (15/15 cases, ${SKIPS} honest SKIP(s)) =="
	exit 0
fi
printf '== %s: FAIL (%s failing case(s)) ==\n' "$NAME" "$FAILS" >&2
exit 1
