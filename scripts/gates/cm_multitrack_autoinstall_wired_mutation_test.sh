#!/usr/bin/env bash
# cm_multitrack_autoinstall_wired_mutation_test.sh — §1.1 paired mutation test
# for cm_multitrack_autoinstall_wired.sh (§11.4.187(4) / CM-MULTITRACK-AUTOINSTALL-WIRED).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION it
# asserts — the WIRING of the auto-install into the pull seam — in a disposable
# scratch tree (never the real working tree, §11.4.84 quiescence). D43: the
# mutations change the condition (the live invocation, the consent switch, the
# installer's executability), never a file the gate merely reads for decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (installer + wired hook + consent switch) PASSES.
#   T2 mutate CONDITION: comment out the hook's invocation -> FAILs.
#   T3 restore -> PASSES again (re-evaluates live, not stuck FAIL).
#   T4 mutate CONDITION: drop the AGENT_LABEL_DEFS_AUTOWIRE consent switch -> FAILs.
#   T5 mutate CONDITION: remove the installer's execute bit -> FAILs.
#   T6 false-positive guard: the invocation present TWICE (idempotent re-assert)
#      still PASSES — a gate that rejects a compliant double-wiring is not a gate.
#   T7 BLIND path: the hook missing entirely -> exit 2 (never PASS on absence).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_autoinstall_wired_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)); nothing outside it.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp, chmod. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.187(4), cm_multitrack_autoinstall_wired.sh, §11.4.84.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_multitrack_autoinstall_wired.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_fixture() {
    mkdir -p "$scratch/scripts/multitrack" "$scratch/scripts"
    cat > "$scratch/scripts/multitrack/install_agent_label_defs.sh" << 'EOF'
#!/usr/bin/env bash
echo "installer ran"
EOF
    chmod +x "$scratch/scripts/multitrack/install_agent_label_defs.sh"
    cat > "$scratch/scripts/post_update_hook.sh" << 'EOF'
#!/usr/bin/env bash
# post_update hook — constitution pull seam
echo "post_update hook"
bash "$(dirname "$0")/multitrack/install_agent_label_defs.sh" --project "$PWD"
EOF
    # the consent switch lives in the same hook, as in the real tree
    printf '%s\n' 'AGENT_LABEL_DEFS_AUTOWIRE="${AGENT_LABEL_DEFS_AUTOWIRE:-dry-run}"' >> "$scratch/scripts/post_update_hook.sh"
}
mk_fixture

# ---- T1 golden-GOOD ----
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T1 golden-GOOD (wired + consent) PASSED as required" || { check 1 "T1 golden-GOOD did not PASS"; echo "$out"; }

# ---- T2 mutate the CONDITION: comment out the invocation ----
sed -i 's|^bash "\$(dirname "\$0")/multitrack/install_agent_label_defs.sh".*|# &|' "$scratch/scripts/post_update_hook.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T2 mutation (invocation commented out = not wired) correctly FAILED with exit 1" || { check 1 "T2 mutation (unwired installer) did NOT fail with exit 1 (rc=$rc)"; echo "$out"; }

# ---- T3 restore ----
mk_fixture
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T3 restore PASSED as required" || { check 1 "T3 restore did not PASS"; echo "$out"; }

# ---- T4 mutate the CONDITION: drop the consent switch ----
sed -i '/AGENT_LABEL_DEFS_AUTOWIRE/d' "$scratch/scripts/post_update_hook.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T4 mutation (consent switch removed) correctly FAILED" || { check 1 "T4 mutation (no consent switch) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T5 mutate the CONDITION: installer not executable ----
mk_fixture
chmod -x "$scratch/scripts/multitrack/install_agent_label_defs.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T5 mutation (installer not executable) correctly FAILED" || { check 1 "T5 mutation (no execute bit) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T6 false-positive guard: a compliant DOUBLE wiring still PASSES ----
mk_fixture
printf '%s\n' 'bash "$(dirname "$0")/multitrack/install_agent_label_defs.sh" --reassert' >> "$scratch/scripts/post_update_hook.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T6 false-positive guard (idempotent double invocation) PASSED as required" || { check 1 "T6 false-positive guard incorrectly FAILED"; echo "$out"; }

# ---- T7 BLIND: hook absent -> exit 2, never PASS ----
mk_fixture
rm -f "$scratch/scripts/post_update_hook.sh"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && check 0 "T7 BLIND path (hook absent) exited 2 as required" || { check 1 "T7 BLIND path did not exit 2 (rc=$rc)"; echo "$out"; }

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-MULTITRACK-AUTOINSTALL-WIRED is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=0"
exit 0
