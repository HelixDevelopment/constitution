#!/usr/bin/env bash
# shellcheck disable=SC2034  # T_PASS/T_FAIL are shared with the helpers below
# tests/extensions/test_update_agent_extensions.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves step 8 of scripts/update.sh — the cross-agent extension wiring
#   (§11.4.228(D)) — is real: it runs the installer, it is idempotent, it honours
#   its OFF and DRY-RUN modes, it reports a FAILED write as failed rather than as
#   success, and AGENT_EXTENSIONS_STRICT makes a failure fatal.
#
#   Why this suite exists: post_update_hook.sh STEP 4g only runs when the
#   constitution HEAD MOVED, and never under --no-hook. Without step 8 an agent
#   platform installed since the last pull is never wired — the source-present /
#   runtime-absent gap (§11.4.108) this whole seam exists to close.
#
# ── Method (live-class, §11.4.289) ───────────────────────────────────────────
#   Every case builds a REAL git repository and runs the REAL scripts/update.sh
#   against it. No stubs of the system under test, no mocks of git. The fixture
#   carries a trimmed extension declaration (one row) and the real installer, so
#   the run is fast but the code under test is the shipped code, byte for byte.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   * $HOME is NEVER reassigned and never written; the real ~/.pi and ~/.claude
#     are never touched. Detection finds `pi` on PATH, but every write lands under
#     the sandbox project root (<fixture>/.pi/extensions).
#   * GIT_CONFIG_GLOBAL, XDG_STATE_HOME and UPDATE_STATE_DIR all point inside the
#     sandbox.
#   * Every recursive delete goes through safe_rm_rf with SAFE_RM_ALLOWED_ROOTS
#     restricted to the sandbox.
#   * CONSTITUTION_JEV_HOOK=off; no network; no LLM.
#
# ── Output ───────────────────────────────────────────────────────────────────
#   "ok"/"FAIL" per assertion, then a one-line PASS/FAIL summary.
#   Exit 0 all assertions passed · 1 at least one failed.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.228(D), §11.4.108, §11.4.201 (a failed write is never a pass),
#   §11.4.289 (no stubs), §11.4.50 (determinism), §1.1 paired mutation.
#   scripts/update.sh (step 8), scripts/agent_extensions/install_agent_extensions.sh,
#   tests/extensions/test_update_agent_extensions_mutation.sh (paired §1.1 mutants),
#   docs/scripts/update.md, docs/extensions/EXTENSIONS_CATALOG.md
# Classification: universal (§11.4.17).
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
UPDATE_SH="${UPDATE_SH:-$REPO/scripts/update.sh}"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"

export GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 CONSTITUTION_JEV_HOOK=off
export GIT_AUTHOR_NAME=upd-ae GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=upd-ae GIT_COMMITTER_EMAIL=t@example.invalid
unset ANTHROPIC_API_KEY NO_COLOR AGENT_EXTENSIONS AGENT_EXTENSIONS_STRICT 2>/dev/null || true

T_PASS=0; T_FAIL=0
ok()  { T_PASS=$((T_PASS+1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL+1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 400))" ;; esac; }
hasnt() { case "$3" in *"$2"*) nok "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }

SB=""
cleanup() { [ -n "$SB" ] && [ -d "$SB" ] && SAFE_RM_ALLOWED_ROOTS="${SB%/*}" SAFE_RM_MIN_DEPTH=2 safe_rm_rf "$SB" >/dev/null 2>&1; }
trap cleanup EXIT

new_sandbox() {
  SB="$(mktemp -d "${TMPDIR:-/tmp}/upd-ae.XXXXXX")" || { echo "mktemp failed" >&2; exit 2; }
  SB="$(realpath -e "$SB")" || { echo "realpath failed" >&2; exit 2; }
  export GIT_CONFIG_GLOBAL="$SB/gitconfig"
  export XDG_STATE_HOME="$SB/state"
  export UPDATE_STATE_DIR="$SB/state/constitution-update"
  mkdir -p "$UPDATE_STATE_DIR"
  printf '[init]\n\tdefaultBranch = main\n[protocol "file"]\n\tallow = always\n[advice]\n\tdetachedHead = false\n' >"$GIT_CONFIG_GLOBAL"
}

# make_fixture — a REAL constitution-shaped project holding every file step 8 needs.
# The declaration is trimmed to ONE row (pi-context-pruner) so the run stays fast
# while the installer, the platform table and the extension source are the shipped
# ones, unmodified.
make_fixture() {
  local w="$SB/proj"
  mkdir -p "$w/scripts/agent_extensions" "$w/plugins"
  cp "$REPO/scripts/agent_extensions/install_agent_extensions.sh" \
     "$REPO/scripts/agent_extensions/platforms.tsv" \
     "$w/scripts/agent_extensions/"
  # The ONE relative-link mechanism (CON-655). The authority REQUIRES it and exits 2
  # without it rather than falling back to `ln -s` — so a fixture that omitted it
  # would be testing a state that cannot exist in a real checkout.
  cp "$REPO/scripts/portable_symlink_lib.sh" "$w/scripts/"
  # one-row declaration (header comments kept, so the file still documents itself)
  grep '^#' "$REPO/scripts/agent_extensions/extensions.tsv" >"$w/scripts/agent_extensions/extensions.tsv"
  grep '^pi-context-pruner' "$REPO/scripts/agent_extensions/extensions.tsv" >>"$w/scripts/agent_extensions/extensions.tsv"
  mkdir -p "$w/plugins/pi-context-pruner"
  cp "$REPO/plugins/pi-context-pruner/pi-context-pruner.ts" "$w/plugins/pi-context-pruner/"
  # the constitution-shaped hook: step 7 runs it, step 8 must still run afterwards
  printf '#!/usr/bin/env bash\nexit 0\n' >"$w/scripts/post_update_hook.sh"
  chmod +x "$w/scripts/post_update_hook.sh"
  git -C "$w" init -q
  git -C "$w" add -A
  git -C "$w" commit -q -m "fixture: constitution-shaped project"
  printf '%s' "$w"
}

run_update() { # [extra args...] → OUT + RC ; never inherits the caller's AGENT_EXTENSIONS
  local w="$1"; shift
  OUT=$(env -u AGENT_EXTENSIONS -u AGENT_EXTENSIONS_STRICT \
        bash "$UPDATE_SH" --root "$w" --no-fetch "$@" 2>&1)
  RC=$?
}

echo "test_update_agent_extensions.sh"
new_sandbox
W=$(make_fixture)
LINK="$W/.pi/extensions/pi-context-pruner.ts"

# ── U1: step 8 runs and wires the extension ─────────────────────────────────
run_update "$W"
eq   "U1 update.sh exits 0 on a clean fixture" 0 "$RC"
has  "U1 step 8 announces itself" "wiring constitution extensions into the detected agents" "$OUT"
has  "U1 step 8 ran the installer in apply mode" "mode: apply" "$OUT"
if [ -L "$LINK" ]; then ok "U1 the extension was wired as a symlink"; else nok "U1 no symlink at $LINK"; fi
# The STORED text is the PORTABLE one (CON-655 SC-10): assert that it RESOLVES to the
# canonical source and that it is not the host-baked absolute spelling this assertion
# used to pin.
eq   "U1 the link resolves to the fixture's canonical source" \
     "$(realpath -e "$W/plugins/pi-context-pruner/pi-context-pruner.ts" 2>/dev/null)" \
     "$(realpath -e "$LINK" 2>/dev/null)"
case "$(readlink -- "$LINK" 2>/dev/null)" in
  /*) nok "U1 the stored link text is ABSOLUTE (host-baked): $(readlink -- "$LINK" 2>/dev/null)" ;;
  *)  ok  "U1 the stored link text is relative: $(readlink -- "$LINK" 2>/dev/null)" ;;
esac
has  "U1 the per-platform RESULT line is surfaced" "RESULT" "$OUT"
has  "U1 the wired extension is reported installed" "pi-context-pruner" "$OUT"
has  "U1 the summary is printed" "install_agent_extensions: detected=" "$OUT"

# ── U2: idempotent — a second run reports already-present and writes nothing ──
before_target=$(readlink -- "$LINK" 2>/dev/null)
before_hash=$(sha256sum "$LINK" 2>/dev/null | cut -d' ' -f1)
run_update "$W"
eq   "U2 a second run still exits 0" 0 "$RC"
has  "U2 the second run reports the link already present" "already-present" "$OUT"
eq   "U2 the link target is unchanged" "$before_target" "$(readlink -- "$LINK" 2>/dev/null)"
eq   "U2 the link bytes are unchanged" "$before_hash" "$(sha256sum "$LINK" 2>/dev/null | cut -d' ' -f1)"

# ── U3: AGENT_EXTENSIONS=off skips the step and writes nothing ───────────────
# Reuse the same fixture but remove the link first, so a stray write would be visible.
unlink "$LINK" 2>/dev/null || true
OUT=$(AGENT_EXTENSIONS=off bash "$UPDATE_SH" --root "$W" --no-fetch 2>&1); RC=$?
eq   "U3 AGENT_EXTENSIONS=off exits 0" 0 "$RC"
has  "U3 the step reports that it was skipped" "AGENT_EXTENSIONS=off" "$OUT"
if [ -e "$LINK" ]; then nok "U3 AGENT_EXTENSIONS=off still created $LINK"; else ok "U3 AGENT_EXTENSIONS=off wrote nothing"; fi

# ── U4: --dry-run plans only and writes nothing ─────────────────────────────
run_update "$W" --dry-run
eq   "U4 --dry-run exits 0" 0 "$RC"
if [ -e "$LINK" ]; then nok "U4 --dry-run created $LINK"; else ok "U4 --dry-run wrote nothing"; fi
has  "U4 the dry run says it planned rather than installed" "would-install" "$OUT"

# ── U5 (negative): a FAILED platform write is reported failed, never success ──
# Force the precondition explicitly: remove any link a previous case left behind.
# (Writing with > through a leftover symlink would land in the SOURCE file — a test
# that corrupts its own fixture. rm -f first makes the state deterministic.)
rm -f "$LINK"
mkdir -p "$(dirname "$LINK")"
printf 'real file this installer did not create\n' >"$LINK"
run_update "$W"
eq   "U5 a refused write does not fail the update by default" 0 "$RC"
has  "U5 the conflict is reported as failed" "failed" "$OUT"
has  "U5 the failure names the conflict" "CONFLICT" "$OUT"
case "$OUT" in
  *"pi:CONFIG-ONLY"*) nok "U5 a refused write was reported as a success status" ;;
  *) ok "U5 no success status was claimed for the refused write" ;;
esac
eq   "U5 the pre-existing file was NOT clobbered" \
     "real file this installer did not create" "$(cat "$LINK" 2>/dev/null)"

# ── U6: AGENT_EXTENSIONS_STRICT=1 turns that failure into a failed update ────
OUT=$(AGENT_EXTENSIONS_STRICT=1 bash "$UPDATE_SH" --root "$W" --no-fetch 2>&1); RC=$?
eq   "U6 AGENT_EXTENSIONS_STRICT=1 fails the update on a wiring failure" 1 "$RC"
has  "U6 the strict failure is explained" "AGENT_EXTENSIONS_STRICT=1" "$OUT"

# ── U7: determinism — three apply runs over the same fixture agree ───────────
rm -f "$LINK"
d=()
for i in 1 2 3; do
  run_update "$W" >/dev/null 2>&1
  d+=("$(readlink -- "$LINK" 2>/dev/null)|$(sha256sum "$LINK" 2>/dev/null | cut -d' ' -f1)")
done
eq "U7 three runs produce an identical link (§11.4.50 run 1=2)" "${d[0]}" "${d[1]}"
eq "U7 three runs produce an identical link (§11.4.50 run 2=3)" "${d[1]}" "${d[2]}"

# ── U8: --no-hook still wires (the hook is not the only path) ────────────────
rm -f "$LINK"
run_update "$W" --no-hook
eq   "U8 --no-hook exits 0" 0 "$RC"
if [ -L "$LINK" ]; then
  ok "U8 --no-hook STILL wired the extension (step 8 does not depend on the hook)"
else
  nok "U8 --no-hook left the extension unwired — step 8 depends on the hook"
fi

printf 'test_update_agent_extensions.sh: PASS %d FAIL %d\n' "$T_PASS" "$T_FAIL"
[ "$T_FAIL" -eq 0 ]
