#!/usr/bin/env bash
# shellcheck disable=SC2034  # case/detail vars are shared with the helpers below
# tests/extensions/test_agent_extension_surface.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Functional + adversarial test for the operator invariant this repository now
#   enforces: EVERY entry in the host's Pi extension directory is EITHER a
#   registry row the installer manages OR explicitly declared external with a
#   reason — an UNEXPLAINED entry is a FAIL — and the same discipline covers the
#   registered packages and the capability × platform reachability matrix
#   (CM-AGENT-EXTENSION-SURFACE-COMPLETE, §11.4.228(A)(4), §11.4.280).
#
#   It is the gate's TEST-FIRST artefact (§11.4.224(A)): every case below fails
#   on the pre-change tree (no such surface declaration existed, so nothing could
#   be classified) and passes only when the gate refuses exactly what the
#   operator asked it to refuse.
#
# ── Method (§11.4.289 live-class) ────────────────────────────────────────────
#   A REAL gate script runs against a REAL fixture home: the extension directory
#   holds REAL symlinks to REAL canonical files in this repository, and REAL
#   regular files for the external cases. Nothing about the subject is stubbed.
#   The fixture is a `mktemp -d` sandbox; the operator's ~/.pi is never read for
#   a write and never written.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   * $HOME is never reassigned. The gate receives --home <sandbox>/home, so the
#     real ~/.pi is not consulted at all.
#   * Every recursive delete goes through safe_rm_rf with SAFE_RM_ALLOWED_ROOTS
#     pinned to the sandbox.
#   * Jev hooks off; no network; no LLM.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_agent_extension_surface.sh
#   GATE_UNDER_TEST=/path/to/gate   run a MUTATED copy instead of the shipped one
#                                   (this is what the paired §1.1 mutation test
#                                   drives — the suite must FAIL under a mutant)
#   Exit 0 = every case passed · 1 = at least one case failed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_agent_extension_surface_complete.sh (the subject) ·
#   scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh (paired
#   §1.1 mutation, a SEPARATE artefact) · §11.4.201 · §11.4.273 (every negative
#   assertion is control-needled by a positive one in the same fixture) ·
#   §11.4.50 (determinism: three identical runs) · §11.4.6 · §1.1.
# Classification: universal (§11.4.17).
# Last verified: 2026-12-05
set -uo pipefail
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
GATE="${GATE_UNDER_TEST:-$REPO/scripts/gates/cm_agent_extension_surface_complete.sh}"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
export CONSTITUTION_JEV_HOOK=off

T_PASS=0; T_FAIL=0
ok()  { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 400))" ;; esac; }
hasnt() { case "$3" in *"$2"*) nok "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }

[ -f "$GATE" ] || { printf 'test_agent_extension_surface: gate not found: %s\n' "$GATE" >&2; exit 2; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/surface-test.XXXXXX")" || exit 2
SB="$(realpath -e "$SB")" || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() { [ -d "$SB" ] && { chmod -R u+w "$SB" 2>/dev/null || true; safe_rm_rf "$SB"; }; }
trap cleanup EXIT

H="$SB/home"
EXT="$H/.pi/agent/extensions"
SET="$H/.pi/agent/settings.json"
D="$SB/data"

# ── fixture builders ────────────────────────────────────────────────────────
# reset_fixture — a CLEAN surface: two managed symlinks to real canonical files,
# one declared external file, one declared external config file, one registered
# and declared package, one REACHABLE capability whose checks resolve.
reset_fixture() {
    rm -rf "${SB:?}/home" "${D:?}"
    mkdir -p "$EXT" "$D" "$(dirname "$SET")"
    ln -s "$REPO/plugins/pi-constitution/pi-constitution.ts" "$EXT/pi-constitution.ts"
    ln -s "$REPO/plugins/pi-jev-gate/pi-jev-gate.ts" "$EXT/pi-jev-gate.ts"
    printf '// fixture external extension\n' >"$EXT/third-party.ts"
    printf '{"version":1}\n' >"$EXT/ext-config.json"
    printf '{"servers":{"lumen":{"url":"http://127.0.0.1:1"}}}\n' >"$H/.pi/agent/mcp.json"
    cat >"$SET" <<'EOF'
{"packages":["npm:pi-subagents","npm:pi-mcp-adapter"]}
EOF
    # registry: the two managed rows
    cat >"$D/extensions.tsv" <<'EOF'
pi-constitution	pi-extension	plugins/pi-constitution/pi-constitution.ts	plugins/pi-constitution/detect.test.mjs	pi:CONFIG-ONLY
pi-jev-gate	pi-extension	plugins/pi-jev-gate/pi-jev-gate.ts	plugins/pi-jev-gate/decision.test.mjs	pi:SUPPORTED
lib-only	skill	skills/constitution	tests/test_cli_agent_plugins.sh	pi:CONFIG-ONLY
EOF
    # host entry classification
    cat >"$D/host_pi_extensions.tsv" <<'EOF'
pi-constitution.ts	managed-symlink	pi-constitution	ours: registry row pi-constitution
pi-jev-gate.ts	managed-symlink	pi-jev-gate	ours: registry row pi-jev-gate
third-party.ts	external-file	acme-cli	fixture third-party extension, not ours
ext-config.json	external-config-data	acme-config	fixture config data, not an extension module
EOF
    # package inventory
    cat >"$D/host_pi_packages.tsv" <<'EOF'
npm:pi-subagents	delegation	authoritative	-	authoritative delegation implementation
npm:@tintinweb/pi-subagents	delegation	superseded-by:npm:pi-subagents	CON-657	superseded; removal owed
npm:pi-mcp-adapter	mcp	external	-	the active MCP loader
EOF
    # capability matrix: one REACHABLE cell whose checks resolve in this fixture
    cat >"$D/capabilities.tsv" <<'EOF'
lumen	pi	REACHABLE	json-key:~/.pi/agent/mcp.json:servers.lumen,pkg:npm:pi-mcp-adapter	fixture: declared server + registered loader
lumen	claude	UNREACHABLE	-	fixture: measured absent
EOF
}

run_gate() { OUT="$(bash "$GATE" --root "$REPO" --home "$H" \
    --extensions-file "$D/extensions.tsv" \
    --host-extensions-file "$D/host_pi_extensions.tsv" \
    --host-packages-file "$D/host_pi_packages.tsv" \
    --capabilities-file "$D/capabilities.tsv" 2>&1)"; RC=$?; }

# ── C1 CLEAN fixture PASSes ─────────────────────────────────────────────────
reset_fixture; run_gate
eq "C1 clean fixture exits 0" 0 "$RC"
has "C1 verdict is PASS" "VERDICT:PASS" "$OUT"
has "C1 both managed entries verified" "A2/A3 4/4" "$OUT"

# ── C2 the operator's invariant: an UNEXPLAINED entry FAILs ─────────────────
printf '// rogue\n' >"$EXT/rogue.ts"; run_gate
eq "C2 unexplained entry exits 1" 1 "$RC"
has "C2 names the unexplained entry" "unexplained entry 'rogue.ts'" "$OUT"
has "C2 verdict is FAIL" "VERDICT:FAIL" "$OUT"

# ── C3 declaring it external turns the FAIL into a PASS ────────────────────
printf 'rogue.ts\texternal-file\trogue-cli\tfixture: a third-party file, now declared\n' >>"$D/host_pi_extensions.tsv"
run_gate
eq "C3 declared external exits 0" 0 "$RC"
has "C3 verdict is PASS" "VERDICT:PASS" "$OUT"

# ── C4 copy-vs-symlink DRIFT on a managed entry FAILs ──────────────────────
reset_fixture
rm -f "$EXT/pi-constitution.ts"
printf '// a copy, not a link\n' >"$EXT/pi-constitution.ts"
run_gate
eq "C4 managed entry as a regular file exits 1" 1 "$RC"
has "C4 reports copy-vs-symlink DRIFT" "copy-vs-symlink DRIFT" "$OUT"

# ── C5 a managed link pointing at the WRONG source FAILs ───────────────────
reset_fixture
ln -sfn "$REPO/plugins/pi-context-pruner/pi-context-pruner.ts" "$EXT/pi-constitution.ts"
run_gate
eq "C5 hijacked managed link exits 1" 1 "$RC"
has "C5 names the canonical source" "canonical source is" "$OUT"

# ── C6 a DECLARED managed entry that is absent is a WARN, not a FAIL ───────
# (§11.4.201(1): an unwired-but-declared row is the installer's job, and a false
# refusal would block a host that simply has not run the installer yet.)
reset_fixture
rm -f "$EXT/pi-jev-gate.ts"
run_gate
eq "C6 absent-but-declared managed entry exits 0" 0 "$RC"
has "C6 warns instead of failing" "WARN A2 pi-jev-gate.ts declared managed-symlink but absent" "$OUT"

# ── C7 an EXTERNAL entry that is a symlink is a mis-classification FAIL ────
reset_fixture
rm -f "$EXT/third-party.ts"
ln -s "$REPO/plugins/pi-constitution/pi-constitution.ts" "$EXT/third-party.ts"
run_gate
eq "C7 external-declared entry that is a symlink exits 1" 1 "$RC"
has "C7 reports the shape mismatch" "but is a SYMLINK" "$OUT"

# ── C8 an UNDECLARED registered package FAILs ──────────────────────────────
reset_fixture
cat >"$SET" <<'EOF'
{"packages":["npm:pi-subagents","npm:pi-mcp-adapter","npm:rogue-pkg"]}
EOF
run_gate
eq "C8 undeclared package exits 1" 1 "$RC"
has "C8 names the undeclared package" "undeclared package 'npm:rogue-pkg'" "$OUT"

# ── C9 TWO authoritative implementations of one capability FAIL ────────────
reset_fixture
cat >"$SET" <<'EOF'
{"packages":["npm:pi-subagents","npm:@tintinweb/pi-subagents","npm:pi-mcp-adapter"]}
EOF
sed -i 's|^npm:@tintinweb/pi-subagents\tdelegation\tsuperseded-by:npm:pi-subagents\tCON-657|npm:@tintinweb/pi-subagents\tdelegation\tauthoritative\t-|' "$D/host_pi_packages.tsv"
run_gate
eq "C9 two authoritative implementations exit 1" 1 "$RC"
has "C9 reports the double authority" "TWO authoritative implementations live" "$OUT"

# ── C10 a RECORDED superseded package that is still live is PENDING (5) ────
reset_fixture
cat >"$SET" <<'EOF'
{"packages":["npm:pi-subagents","npm:@tintinweb/pi-subagents","npm:pi-mcp-adapter"]}
EOF
run_gate
eq "C10 recorded duplicate exits 5 (PENDING)" 5 "$RC"
has "C10 names the authoritative choice" "authoritative is 'npm:pi-subagents'" "$OUT"
has "C10 names the owed ticket" "ticket CON-657" "$OUT"
hasnt "C10 never reports PASS" "VERDICT:PASS" "$OUT"

# ── C11 a superseded package with NO ticket is an UNRECORDED debt FAIL ─────
reset_fixture
cat >"$SET" <<'EOF'
{"packages":["npm:pi-subagents","npm:@tintinweb/pi-subagents","npm:pi-mcp-adapter"]}
EOF
sed -i 's|\tCON-657\t|\t-\t|' "$D/host_pi_packages.tsv"
run_gate
eq "C11 superseded without ticket exits 1" 1 "$RC"
has "C11 reports the unrecorded debt" "no removal ticket" "$OUT"

# ── C12 a REACHABLE cell whose mechanism does not resolve FAILs (over-claim)
reset_fixture
cat >"$H/.pi/agent/mcp.json" <<'EOF'
{"servers":{}}
EOF
run_gate
eq "C12 over-claimed REACHABLE cell exits 1" 1 "$RC"
has "C12 reports the over-claim" "claims REACHABLE" "$OUT"
has "C12 names the absent check" "absent" "$OUT"

# ── C13 an UNKNOWN/UNREACHABLE cell is an enumerated GAP, never a failure ──
reset_fixture
run_gate
has "C13 honest gap is enumerated" "GAP lumen/claude (UNREACHABLE)" "$OUT"
eq "C13 a gap does not fail the gate" 0 "$RC"

# ── C14 a status outside the closed set FAILs ─────────────────────────────
reset_fixture
sed -i 's|^lumen\tclaude\tUNREACHABLE|lumen\tclaude\tMAYBE|' "$D/capabilities.tsv"
run_gate
eq "C14 out-of-set capability status exits 1" 1 "$RC"
has "C14 reports the closed-set violation" "outside the closed set" "$OUT"

# ── C15 no Pi surface at all is BLIND (4), never a silent PASS ────────────
mkdir -p "$SB/emptyhome" "$SB/emptydata"
printf '# no capability rows on a host with no agent\n' >"$SB/emptydata/capabilities.tsv"
H_SAVE=$H; H="$SB/emptyhome"
OUT="$(bash "$GATE" --root "$REPO" --home "$H" \
    --extensions-file "$D/extensions.tsv" \
    --host-extensions-file "$D/host_pi_extensions.tsv" \
    --host-packages-file "$D/host_pi_packages.tsv" \
    --capabilities-file "$SB/emptydata/capabilities.tsv" 2>&1)"; RC=$?
H=$H_SAVE
eq "C15 absent Pi surface exits 4 (BLIND)" 4 "$RC"
has "C15 says it inspected nothing" "VERDICT:BLIND" "$OUT"
hasnt "C15 does not claim PASS" "VERDICT:PASS" "$OUT"

# ── C16 a malformed declaration row is a config error (2), never skipped ──
reset_fixture
printf 'three\tfields\tonly\n' >>"$D/host_pi_extensions.tsv"
run_gate
eq "C16 malformed row exits 2" 2 "$RC"
has "C16 names the malformed file" "MALFORMED" "$OUT"

# ── C17 an out-of-set management class FAILs (no silent acceptance) ───────
reset_fixture
printf 'pi-constitution.ts\tmanaged-symlink\tpi-constitution\tours\npi-jev-gate.ts\tmanaged-symlink\tpi-jev-gate\tours\nthird-party.ts\texternal-file\tacme-cli\tfixture\next-config.json\tmaybe-mine\t-\tfixture\n' >"$D/host_pi_extensions.tsv"
run_gate
eq "C17 out-of-set class exits 1" 1 "$RC"
has "C17 names the closed-set violation" "outside the closed set" "$OUT"

# ── C18 determinism: three identical runs of the clean fixture (§11.4.50) ─
reset_fixture
h1=""; h2=""; h3=""
for i in 1 2 3; do
    run_gate
    case $i in 1) h1=$OUT ;; 2) h2=$OUT ;; 3) h3=$OUT ;; esac
done
if [ "$h1" = "$h2" ] && [ "$h2" = "$h3" ]; then ok "C18 three runs are byte-identical"; else nok "C18 runs differ (non-deterministic verdict)"; fi
eq "C18 every run exits 0" 0 "$RC"

printf 'test_agent_extension_surface: PASS %d FAIL %d\n' "$T_PASS" "$T_FAIL"
[ "$T_FAIL" -eq 0 ]
