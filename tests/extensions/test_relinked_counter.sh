#!/usr/bin/env bash
# shellcheck disable=SC2034  # counters are shared with the helpers below
# tests/extensions/test_relinked_counter.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves the installer's `relinked=` metric MOVES in the case it claims to
#   measure (audit SC-08, §11.4.201(8) invalid metric). Before this test the
#   counter was initialised, printed twice and incremented NOWHERE: `record()`
#   mapped a `relinked` result into N_INSTALLED, so a pull that rewrote eleven
#   links still printed `relinked=0`. A metric that cannot move is not evidence —
#   it is decoration on the one number an operator reads to decide whether a pull
#   mutated the tree.
#
#   This is the test-first artefact for the fix (§11.4.224(A)): it FAILS on the
#   pre-fix installer (`relinked=0 installed=1` where a relink just happened) and
#   passes only when the counter reports its own definition of done.
#
# ── Method (§11.4.289 live-class) ────────────────────────────────────────────
#   The REAL installer runs against a REAL fixture home. The relink is forced the
#   way a host-accented link produces one: a symlink that resolves to the WRONG
#   target (an absolute path from another checkout). No stub of the subject.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   * $HOME is never reassigned; the installer receives --home <sandbox>/home, so
#     the real ~/.pi and ~/.claude are never consulted.
#   * Every recursive delete goes through safe_rm_rf with SAFE_RM_ALLOWED_ROOTS
#     pinned to the sandbox.
#   * Jev off; no network; no LLM.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_relinked_counter.sh
#   INSTALLER_UNDER_TEST=/path/to/installer  run a MUTATED copy (paired §1.1
#                                            mutation test drives this)
#   Exit 0 = every assertion passed · 1 = at least one failed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/agent_extensions/install_agent_extensions.sh (the subject) ·
#   scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh is a
#   DIFFERENT gate's mutation; this counter's paired mutation lives in
#   tests/extensions/test_relinked_counter_mutation.sh · §11.4.201(8), §11.4.273,
#   §11.4.50 (determinism) · §1.1.
# Classification: universal (§11.4.17).
# Last verified: 2026-12-05
set -uo pipefail
export PI_REQUIRED_PACKAGES=off   # a fixture run never runs the real pi (no network install, no real install-root lock)
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
INSTALLER="${INSTALLER_UNDER_TEST:-$REPO/scripts/agent_extensions/install_agent_extensions.sh}"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
export CONSTITUTION_JEV_HOOK=off

T_PASS=0; T_FAIL=0
ok()  { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 500))" ;; esac; }

[ -f "$INSTALLER" ] || { printf 'installer not found: %s\n' "$INSTALLER" >&2; exit 2; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/relink-test.XXXXXX")" || exit 2
SB="$(realpath -e "$SB")" || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
# shellcheck source=../lib/hermetic_home.sh
. "$REPO/tests/lib/hermetic_home.sh" || exit 2
hh_init "$SB" --no-path-stubs   # sandbox HOME/agent dir/XDG/npm; PATH untouched (platform detection is the subject)
# F-R4-7: a sandbox left in TMPDIR (hh_release dropped, so safe_rm_rf refuses an ancestor of $HOME) is a FAILURE.
cleanup() { hh_release; [ -d "$SB" ] && { chmod -R u+w "$SB" 2>/dev/null || true; safe_rm_rf "$SB"; }
            if [ -d "$SB" ]; then printf 'FAIL sandbox left behind in TMPDIR: %s\n' "$SB" >&2; exit 1; fi; }
trap cleanup EXIT

H="$SB/home"
EXT="$H/.pi/agent/extensions"
mkdir -p "$EXT" "$SB/data"

# A one-row registry: the smallest declaration that still exercises the
# pi-extension wiring pass (its canonical source is a real file in this repo).
cat >"$SB/data/extensions.tsv" <<'EOF'
pi-constitution	pi-extension	plugins/pi-constitution/pi-constitution.ts	plugins/pi-constitution/detect.test.mjs	pi:CONFIG-ONLY
EOF
# A one-row platform table: pi, detected by directory existence in fixture mode.
cat >"$SB/data/platforms.tsv" <<'EOF'
pi	-	~/.pi/agent	skills-dir	.pi/skills	.pi/agent/skills	.pi/extensions	.pi/agent/extensions	fixture
EOF

run_installer() {
    OUT="$(HELIX_AGENT_EXTENSIONS_FILE="$SB/data/extensions.tsv" \
           HELIX_AGENT_PLATFORMS_FILE="$SB/data/platforms.tsv" \
           bash "$INSTALLER" --home "$H" --scope user --platforms pi --non-interactive 2>&1)"
    RC=$?
}
summary() { printf '%s\n' "$OUT" | grep '^SUMMARY' | head -1; }

# ── C1 a WRONG-target link is RELINKED, and the counter says so ────────────
# The link resolves to a foreign absolute path — exactly the shape SC-01's
# absolute re-linking left behind on every pull. Everything else is wired FIRST
# so the relink run is a pure relink: one link rewritten, eleven already present
# (the installer also wires the skills it discovers, hence 12 links times).
mkdir -p "$SB/elsewhere"; : >"$SB/elsewhere/pi-constitution.ts"
run_installer
echo "C1 setup: $(summary)" >/dev/null
ln -sfn "$SB/elsewhere/pi-constitution.ts" "$EXT/pi-constitution.ts"
run_installer
echo "C1 relink: $(summary)" >/dev/null
eq "C1 relink run exits 0" 0 "$RC"
has "C1 reports the relink RESULT" "relinked" "$OUT"
has "C1 the relinked counter MOVED (relinked=1)" "relinked=1" "$(summary)"
has "C1 a relink is not double-counted as an install (installed=0)" "installed=0" "$(summary)"
has "C1 the link now resolves to the canonical source" \
    "-> $REPO/plugins/pi-constitution/pi-constitution.ts" "$OUT"
eq "C1 the link really resolves" \
    "$(readlink -f "$REPO/plugins/pi-constitution/pi-constitution.ts")" "$(readlink -f "$EXT/pi-constitution.ts")"

# ── C2 the second run is a no-op: relinked returns to 0 ────────────────────
run_installer
eq "C2 idempotent second run exits 0" 0 "$RC"
has "C2 already-present is counted" "already=1" "$(summary)"
has "C2 relinked is 0 on a no-op run" "relinked=0" "$(summary)"
has "C2 nothing counted as installed" "installed=0" "$(summary)"

# ── C3 a FRESH install counts as installed, not as relinked ───────────────
rm -f "$EXT/pi-constitution.ts"
mkdir -p "$SB/freshhome"
H_FRESH="$SB/freshhome"; H_SAVE=$H; H="$H_FRESH"
mkdir -p "$H/.pi/agent/extensions"
run_installer
eq "C3 fresh install run exits 0" 0 "$RC"
has "C3 installed counts the fresh links" "installed=12" "$(summary)"
has "C3 relinked=0 on a fresh install" "relinked=0" "$(summary)"
H=$H_SAVE

# ── C4 determinism: three identical relink runs report identically ─────────
ln -sfn "$SB/elsewhere/pi-constitution.ts" "$EXT/pi-constitution.ts"
s1=""; s2=""; s3=""
for i in 1 2 3; do
    ln -sfn "$SB/elsewhere/pi-constitution.ts" "$EXT/pi-constitution.ts"
    run_installer
    case $i in 1) s1=$(summary) ;; 2) s2=$(summary) ;; 3) s3=$(summary) ;; esac
done
if [ "$s1" = "$s2" ] && [ "$s2" = "$s3" ]; then ok "C4 three relink summaries are identical"; else nok "C4 relink summary is non-deterministic"; fi
has "C4 the deterministic summary counts the relink" "relinked=1" "$s1"

if [ -n "${HH_SB:-}" ] && [ "$HH_SB" = "$SB" ] && [ "$(readlink -m "$HOME")" = "$SB/callerhome" ]; then ok "C0 the hermetic sandbox (hh_init) is in force for this run"; else nok "C0 hh_init sandbox NOT in force (HH_SB=[${HH_SB:-}] HOME=[$HOME])"; fi
printf 'test_relinked_counter: PASS %d FAIL %d\n' "$T_PASS" "$T_FAIL"
[ "$T_FAIL" -eq 0 ]
