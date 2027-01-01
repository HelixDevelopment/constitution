#!/usr/bin/env bash
# tests/wizard_ui/test_setup_integration.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Integration-level assertions about the WIZARD SCRIPTS themselves (CON-651):
#   that both entry points parse, that the new flags exist and validate, that the
#   machine-readable mode really produces a parseable stream, that no run can hang
#   waiting for input it cannot receive, that setup.sh CALLS the extension-wiring
#   seam instead of reimplementing it, and that the embedded copy of the output
#   convention still equals the canonical library.
#
#   Deliberately hermetic: it never clones, never touches the network, never writes
#   outside a mktemp sandbox and never needs a TTY (the one prompt test uses `script`
#   and SKIPs with a reason where no pty exists).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/test_setup_integration.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 all passed · 1 a real failure.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.4(b), §11.4.18, §11.4.227 (extend-don't-reimplement), §11.4.69.
#   Docs: docs/scripts/wizard_ui.md, docs/guides/setup_script.md
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
wu_root
wu_work

SETUP="$ROOT/scripts/setup.sh"
UPD="$ROOT/scripts/update.sh"
WIZ="$ROOT/scripts/lib/wizard_ui.sh"

echo "== every wizard script parses =="
for f in "$SETUP" "$UPD" "$WIZ" "$ROOT/scripts/lib/sync_wizard_ui_block.sh" \
         "$ROOT/scripts/lib/gen_logo_ascii.py"; do
  case "$f" in
    *.py) if python3 -m py_compile "$f" 2>/dev/null; then ok "compiles: ${f#$ROOT/}"; else nok "compiles: ${f#$ROOT/}"; fi ;;
    *)    if bash -n "$f" 2>/dev/null; then ok "parses: ${f#$ROOT/}"; else nok "parses: ${f#$ROOT/}"; fi ;;
  esac
done

echo "== the embedded convention equals the canonical library =="
if bash "$ROOT/scripts/lib/sync_wizard_ui_block.sh" --check >"$WORK/sync.out" 2>&1; then
  ok "setup.sh inline block is synchronised"
else
  nok "setup.sh inline block is synchronised ($(tr '\n' ' ' <"$WORK/sync.out"))"
fi

echo "== setup.sh CALLS the extension-wiring seam instead of reimplementing it =="
# The seam owner for per-platform wiring is scripts/agent_extensions/install_agent_extensions.sh;
# the wizard must delegate to it (one implementation, §11.4.227).
body=$(cat "$SETUP")
contains "setup.sh references the agent-extension installer" "agent_extensions/install_agent_extensions.sh" "$body"
contains "setup.sh passes --project-root to it" "--project-root" "$body"
contains "setup.sh runs it non-interactively" "--non-interactive" "$body"
# and it must NOT re-derive the platform table itself (that would be a fork)
lacks "setup.sh does not carry its own platforms.tsv" "platforms.tsv" "$body"

echo "== new flags are documented in --help =="
help_out=$(cd "$ROOT" && bash "$SETUP" --bootstrap --help 2>&1)
for flag in --no-banner --banner --json --log-file --interactive --scope \
            --agent-extensions --index --token-efficiency; do
  contains "--help documents $flag" "$flag" "$help_out"
done

echo "== flag validation refuses bad values (exit 2), never silently accepts =="
SB="$WORK/proj"; mkdir -p "$SB"; ( cd "$SB" && git init -q . )
for bad in "--banner=bogus" "--scope=bogus" "--agent-extensions=bogus" "--color=bogus"; do
  rc=0
  ( cd "$SB" && bash "$SETUP" --bootstrap --dir "$SB" "$bad" ) >"$WORK/b.out" 2>&1 || rc=$?
  eq "rejects $bad with exit 2" 2 "$rc"
done

echo "== --interactive without a terminal is an ERROR, never a hang =="
rc=0
( cd "$SB" && timeout 30 bash "$SETUP" --bootstrap --dir "$SB" --interactive ) >"$WORK/i.out" 2>&1 || rc=$?
eq "non-TTY --interactive exits 2" 2 "$rc"
contains "and says why" "needs a terminal" "$(cat "$WORK/i.out")"

echo "== a plain run never reads stdin (no hang in automation) =="
# stdin is /dev/null here; if the script tried to read, read would return EOF and it
# would either hang (no) or fail. We assert it completes and produces a title banner.
rc=0
( cd "$SB" && timeout 60 bash "$SETUP" --bootstrap --dir "$SB" --dry-run --no-index < /dev/null ) >"$WORK/d.out" 2>&1 || rc=$?
eq "dry run with stdin=/dev/null completes" 0 "$rc"
if wu_has_esc "$(cat "$WORK/d.out")"; then nok "dry run off-TTY has no ESC"; else ok "dry run off-TTY has no ESC"; fi

echo "== --json makes stdout a pure JSON Lines stream =="
( cd "$SB" && bash "$SETUP" --bootstrap --dir "$SB" --json --dry-run --no-index ) >"$WORK/j.out" 2>/dev/null || true
if python3 - "$WORK/j.out" <<'PY'
import json,sys
n=0
for i,line in enumerate(open(sys.argv[1]),1):
    if not line.strip(): continue
    n+=1
    try: json.loads(line)
    except Exception as e: raise SystemExit(f"line {i} is not JSON: {line[:60]!r} ({e})")
assert n>0, "no output at all"
PY
then ok "every stdout line is valid JSON ($(grep -c '' "$WORK/j.out") lines)"; else nok "every stdout line is valid JSON"; fi

echo "== --no-banner really suppresses the banner =="
( cd "$SB" && bash "$SETUP" --bootstrap --dir "$SB" --no-banner --dry-run --no-index ) >"$WORK/nb.out" 2>&1 || true
lacks "no banner line without colour" "install / update wizard" "$(cat "$WORK/nb.out")"
( cd "$SB" && bash "$SETUP" --bootstrap --dir "$SB" --dry-run --no-index ) >"$WORK/wb.out" 2>&1 || true
contains "banner present by default" "install / update wizard" "$(cat "$WORK/wb.out")"

echo "== a genuinely failed step surfaces as FAILED in the summary =="
# Drive the convention exactly as setup.sh does, with one failing level.
bash -c '. "$1"; WU_COLOR=never; ui_init; ui_ok ok-step; ui_err "real failure"; ui_summary setup' _ "$WIZ" >"$WORK/s.out" 2>"$WORK/s.err" || true
contains "summary states the overall result as failed" "RESULT: FAILED" "$(cat "$WORK/s.out" "$WORK/s.err")"
contains "summary counts one broken step" "failed:    1" "$(cat "$WORK/s.out")"
# and setup.sh must feed its own failure counter into that tally
contains "setup.sh syncs FAILS into the tally" 'WU_FAILED+=("verification failed' "$(cat "$SETUP")"

echo "== update.sh uses the same convention =="
contains "update.sh sources the shared library" "wizard_ui.sh" "$(cat "$UPD")"

echo "== prompts take the stated default when the operator presses Enter =="
if wu_have_pty; then
  printf '\n\n\n\n' | timeout 60 script -qec \
    "bash '$SETUP' --bootstrap --interactive --dir '$SB' --no-color --dry-run --no-index" /dev/null \
    >"$WORK/p.out" 2>&1 || true
  p=$(cat "$WORK/p.out")
  contains "scope question shown with its default" "1) project (default)" "$p"
  contains "agent-extension question shown with its default" "1) apply (default)" "$p"
  contains "token-efficiency question shown" "Wire the token-efficiency stack" "$p"
  contains "indexing question shown" "Index CodeGraph / Lumen now?" "$p"
  contains "each prompt states Enter=<default>" "Enter=project" "$p"
else
  skip "prompt default test: this platform has no 'script' command (§11.4.69)"
fi

finish
