#!/usr/bin/env bash
# cm_request_capture_hook_wired_mutation_test.sh — §1.1 paired mutation test for
# cm_request_capture_hook_wired.sh (§11.4.210 / CM-REQUEST-CAPTURE-HOOK-WIRED).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# the intake wiring — in a disposable scratch tree (§11.4.84). D43: the mutations
# remove the event, the resolving script or its ledger-append, never a decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (UserPromptSubmit -> executable script that appends the
#      ledger) PASSES.
#   T2 mutate CONDITION: the UserPromptSubmit event is removed -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: the wired script no longer appends the ledger -> FAILs.
#   T5 mutate CONDITION: the wired script does not exist -> FAILs.
#   T6 false-positive guard: another hook event coexists (PreToolUse) and the
#      capture hook is still wired -> PASSES (no over-fire).
#   T7 BLIND path: settings without a "hooks" key -> exit 2.
#   T8 SKIP path: no settings file at all -> exit 3 (never PASS).
#   T9 only the tracked context-hook registration on UserPromptSubmit -> exit 3 (SKIP); T10 plus a capture hook in
#      settings.local.json -> PASSES; T11 that capture hook missing -> FAILs.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_request_capture_hook_wired_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.210, §11.4.208, §11.4.196(F), cm_request_capture_hook_wired.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_request_capture_hook_wired.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_fixture() {
    mkdir -p "$scratch/.claude" "$scratch/scripts/hooks"
    cat > "$scratch/scripts/hooks/capture-prompt.sh" << 'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/request_history_append.sh"
echo captured
EOF
    chmod +x "$scratch/scripts/hooks/capture-prompt.sh"
    cat > "$scratch/.claude/settings.json" << 'EOF'
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/hooks/capture-prompt.sh\"",
            "timeout": 15
          }
        ]
      }
    ]
  }
}
EOF
}
mk_fixture

out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T1 golden-GOOD (wired capture hook appending the ledger) PASSED as required" || { check 1 "T1 golden-GOOD did not PASS"; echo "$out"; }

# ---- T2 mutate the CONDITION: the UserPromptSubmit event is gone ----
printf '%s\n' '{"hooks": {"PreToolUse": []}}' > "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T2 mutation (UserPromptSubmit event removed) correctly FAILED" || { check 1 "T2 mutation (event removed) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T3 restore ----
mk_fixture
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T3 restore PASSED as required" || { check 1 "T3 restore did not PASS"; echo "$out"; }

# ---- T4 mutate the CONDITION: the wired script stops appending the ledger ----
mk_fixture
printf '%s\n' '#!/usr/bin/env bash' 'echo "unrelated prompt hook"' > "$scratch/scripts/hooks/capture-prompt.sh"
chmod +x "$scratch/scripts/hooks/capture-prompt.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T4 mutation (hook does not append the request-history ledger) correctly FAILED" || { check 1 "T4 mutation (no ledger append) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T5 mutate the CONDITION: the wired script does not resolve ----
mk_fixture
rm -f "$scratch/scripts/hooks/capture-prompt.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T5 mutation (wired script missing = un-wired) correctly FAILED" || { check 1 "T5 mutation (script missing) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T6 false-positive guard: a coexisting hook event does not break the PASS ----
mk_fixture
printf '%s\n' '{"hooks": {"PreToolUse": [{"hooks": [{"type": "command", "command": "bash scripts/hooks/other.sh"}]}], "UserPromptSubmit": [{"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/hooks/capture-prompt.sh\""}]}]}}' > "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T6 false-positive guard (coexisting PreToolUse event) PASSED as required" || { check 1 "T6 false-positive guard incorrectly FAILED"; echo "$out"; }

# ---- T7 BLIND path: no "hooks" key -> exit 2 ----
printf '%s\n' '{"permissions": {}}' > "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && check 0 "T7 BLIND path (no hooks key) exited 2 as required" || { check 1 "T7 BLIND path did not exit 2 (rc=$rc)"; echo "$out"; }

# ---- T8 SKIP path: no settings file -> exit 3 ----
rm -f "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 3 ] && check 0 "T8 SKIP path (no settings file) exited 3 as required (never PASS)" || { check 1 "T8 SKIP path did not exit 3 (rc=$rc)"; echo "$out"; }

# ---- T9/T10/T11 (PR 166 round 1): the tracked context-hook registration occupies UserPromptSubmit but is not a capture hook ----
mk_fixture
printf '%s\n' '{"hooks": {"UserPromptSubmit": [{"hooks": [{"type": "command", "command": "export M=dual; bash \"$CLAUDE_PROJECT_DIR/scripts/context/context_hook.sh\" UserPromptSubmit; rc=$?; exit $rc"}]}]}}' > "$scratch/.claude/settings.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 3 ] && check 0 "T9 only the context-hook registration on UserPromptSubmit: SKIP (exit 3), never PASS, never FAIL" || { check 1 "T9 did not SKIP (rc=$rc)"; echo "$out"; }
printf '%s\n' '{"hooks": {"UserPromptSubmit": [{"hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/scripts/hooks/capture-prompt.sh\""}]}]}}' > "$scratch/.claude/settings.local.json"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T10 context-hook registration tracked + capture hook in settings.local.json: PASS" || { check 1 "T10 did not PASS (rc=$rc)"; echo "$out"; }
rm -f "$scratch/scripts/hooks/capture-prompt.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T11 the capture hook in settings.local.json is missing: FAIL (the context hook does not hide a broken capture hook)" || { check 1 "T11 did not FAIL (rc=$rc)"; echo "$out"; }

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-REQUEST-CAPTURE-HOOK-WIRED is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=0"
exit 0
