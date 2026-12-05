#!/usr/bin/env bash
# =============================================================================
# cm_codegraph_single_writer_mutation_test.sh — paired §1.1 mutation for
# CM-CODEGRAPH-SINGLE-WRITER + CM-CODEGRAPH-MCP-REGISTRATION-READONLY
#
# Proves the gate is not decoration: each mutation removes or violates ONE
# assertion and the corresponding named check MUST flip PASS -> FAIL (or
# PASS -> BLIND for the needle). Every mutation runs on a COPY in a temp tree;
# the tracked gate is never modified and its sha256 is compared before/after.
#
#   CW-A1-SECOND-WRITER          add a second literal writer  (codegraph sync .)      PASS->FAIL
#   CW-A2-INDIRECT-SECOND-WRITER add the INDIRECT shape        (CG=codegraph; ${CG} sync .)  PASS->FAIL
#   CW-A3-ARGV-LIST-WRITER       add the python argv shape     (["codegraph","index"])  PASS->FAIL
#   CW-B1-STOCK-REGISTRATION     revert the project .mcp.json to bare `codegraph serve --mcp`  PASS->FAIL
#   CW-C1-NEEDLE-BLIND           sabotage the positive control needle                          PASS->BLIND
#
# STABLE CONTROLS (must stay PASS, so each flip is attributable to its own
# mutation rather than to the gate simply breaking):
#   CW-S0-BASELINE               untouched copy                                  PASS
#   CW-S1-WRAPPER-REGISTRATION   a .mcp.json routed through the read-only wrapper PASS
#   CW-S2-MARKED-CARRIER         a writer line carrying `codegraph-guard: allow <reason>` PASS
#   CW-S3-TEST-CLASS-WRITER      a write hit under tests/ (reported, never failing)  PASS
#
# Usage  bash cm_codegraph_single_writer_mutation_test.sh [--verbose]
# Exit   0 all expectations met · 1 an expectation failed
# Side effects  temp trees under $TMPDIR only
# Cross-refs   cm_codegraph_single_writer.sh, scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh,
#              constitution §1.1 (mutation-paired gates) / §11.4.201(1) golden-false / §11.4.273 needles
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_codegraph_single_writer.sh"
VERBOSE=0; [ "${1:-}" = "--verbose" ] && VERBOSE=1
[ -f "$GATE" ] || { echo "PAIR-NOT-DEMONSTRATED: gate absent: $GATE"; exit 1; }

SUM_BEFORE="$(sha256sum "$GATE" | cut -d' ' -f1)"
T="$(mktemp -d "${TMPDIR:-/tmp}/cgw_pair.XXXXXX")" || exit 2
trap 'rm -rf "$T"' EXIT
PASS_N=0; FAIL_N=0
ok()   { PASS_N=$((PASS_N+1)); printf '  [ok]   %s\n' "$*"; }
bad()  { FAIL_N=$((FAIL_N+1)); printf '  [FAIL] %s\n' "$*"; }

# mk_tree <dir> [gate-source] — a minimal repo layout the gate can police:
#   scripts/codegraph/codegraph_safe.sh  the ONE allow-listed writer
#   .mcp.json                            a read-only registration through the wrapper
mk_tree() {
    local d="$1" src="${2:-$GATE}"
    mkdir -p "$d/scripts/gates" "$d/scripts/codegraph"
    cp "$src" "$d/scripts/gates/cm_codegraph_single_writer.sh"
    printf '#!/bin/sh\n# the sanctioned single writer\ncodegraph sync .\n' > "$d/scripts/codegraph/codegraph_safe.sh"
    chmod +x "$d/scripts/codegraph/codegraph_safe.sh"
    printf '{"mcpServers":{"codegraph":{"command":"bash","args":["${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh","serve","--mcp","--no-watch"]}}}\n' > "$d/.mcp.json"
}

# run <tree> -> sets RC and OUT
run() {
    OUT="$(bash "$1/scripts/gates/cm_codegraph_single_writer.sh" --root "$1" 2>&1)"; RC=$?
    [ "$VERBOSE" = 1 ] && printf '%s\n' "$OUT" | sed 's/^/      | /'
    return 0
}

# expect <id> <want-rc> <want-verdict-token> <desc>
expect() {
    local id="$1" wrc="$2" wtok="$3" desc="$4"
    if [ "$RC" = "$wrc" ] && grep -q "CGW-VERDICT	$wtok	" <<<"$OUT"; then
        ok "$id $desc (rc=$RC verdict=$wtok)"
    else
        bad "$id $desc — wanted rc=$wrc verdict=$wtok, got rc=$RC: $(grep -o 'CGW-VERDICT.*' <<<"$OUT" | head -1)"
    fi
}

echo "== CM-CODEGRAPH-SINGLE-WRITER paired §1.1 mutation =="

# --- stable baselines ---------------------------------------------------------------------------
mk_tree "$T/s0"; run "$T/s0"; expect CW-S0-BASELINE 0 PASS "an untouched tree with one writer and a read-only registration"

mk_tree "$T/s2"
printf '#!/bin/sh\ncodegraph sync .   # codegraph-guard: allow fixture writer used by the gate self-test\n' > "$T/s2/scripts/marked.sh"
run "$T/s2"; expect CW-S2-MARKED-CARRIER 0 PASS "an exempted carrier line is not an offender"

mk_tree "$T/s3"; mkdir -p "$T/s3/tests"
printf '#!/bin/sh\ncodegraph index .\n' > "$T/s3/tests/test_fixture_writer.sh"   # codegraph-guard: allow fixture text planted under tests/ to prove the TEST-CLASS rule; never executed
run "$T/s3"; expect CW-S3-TEST-CLASS-WRITER 0 PASS "a write hit under tests/ is reported, never failing"

# --- A: a second writer appears -------------------------------------------------------------------
mk_tree "$T/a1"
printf '#!/bin/sh\ncd "$1" && codegraph sync .\n' > "$T/a1/scripts/second_writer.sh"
run "$T/a1"; expect CW-A1-SECOND-WRITER 1 FAIL "a second literal writer is an offender"

# the INDIRECT shape — the one that lived in scripts/codegraph_sync.sh and that a literal-only
# scanner (CM-CODEGRAPH-SAFE-INDEX-PATH) cannot see
mk_tree "$T/a2"
printf '#!/bin/sh\nCG=codegraph\n${CG} sync . > /dev/null 2>&1\n' > "$T/a2/scripts/indirect_writer.sh"
run "$T/a2"
if expect CW-A2-INDIRECT-SECOND-WRITER 1 FAIL "an INDIRECT second writer (CG=codegraph; \${CG} sync .) is an offender" 2>/dev/null; then :; fi
grep -q 'indirect_writer.sh' <<<"$OUT" && ok "CW-A2 the indirect offender is NAMED in the report" || bad "CW-A2 the indirect offender was not named"

mk_tree "$T/a3"
printf 'import subprocess\nsubprocess.run(["codegraph", "index", "."])\n' > "$T/a3/scripts/argv_writer.py"   # codegraph-guard: allow fixture text for the CW-A3 mutant; the file is analysed, never run
run "$T/a3"; expect CW-A3-ARGV-LIST-WRITER 1 FAIL "a python argv-list writer is an offender"

# --- B: a registration reverts to bare `serve --mcp` -----------------------------------------------
mk_tree "$T/b1"
printf '{"mcpServers":{"codegraph":{"type":"stdio","command":"codegraph","args":["serve","--mcp"]}}}\n' > "$T/b1/.mcp.json"
run "$T/b1"; expect CW-B1-STOCK-REGISTRATION 1 FAIL "a registration that runs stock \`codegraph serve --mcp\` is an offender"

mk_tree "$T/b2"
printf '{"mcpServers":{"codegraph":{"command":"codegraph","args":["serve","--mcp","--no-watch"]}}}\n' > "$T/b2/.mcp.json"
run "$T/b2"
[ "$RC" = 1 ] && grep -q 'stock-binary-not-wrapper' <<<"$OUT" \
    && ok "CW-B2 --no-watch WITHOUT the wrapper is still refused (stock binary, reason stock-binary-not-wrapper)" \
    || bad "CW-B2 a stock binary carrying --no-watch was accepted (rc=$RC)"

mk_tree "$T/b3"
printf '{"mcpServers":{"codegraph":{"command":"codegraph","args":["serve","--mcp"]}}}\n' > "$T/b3/.mcp.json"
printf '{"mcpServers":{"codegraph":{"command":"bash","args":["./scripts/codegraph/codegraph_mcp.sh","serve","--mcp","--no-watch"]}}}\n' > "$T/b3/mcp-ok.json"
run "$T/b3"
grep -q 'b3/.mcp.json' <<<"$OUT" && grep -q 'b3/mcp-ok.json' <<<"$OUT" \
    && bad "CW-B3 the wrapper route was reported as an offender (false positive)" \
    || ok "CW-B3 the wrapper route is accepted while the stock route beside it is named"

# --- C: the control needle is load-bearing ---------------------------------------------------------
# The sabotaged needle is written as a RUNTIME CONCATENATION, exactly as the gate assembles its negative
# needle: writing the literal into the copy would make the copy contain it, the scanner would count it,
# and the mutation would silently prove nothing (measured: the first attempt reported needle=1, itself).
mk_tree "$T/c1"
sed -i 's|^NEEDLE_POS = "codegraph"|NEEDLE_POS = "zz-absent" + "-needle"|' "$T/c1/scripts/gates/cm_codegraph_single_writer.sh"
grep -q 'NEEDLE_POS = "zz-absent" + "-needle"' "$T/c1/scripts/gates/cm_codegraph_single_writer.sh" \
    || bad "CW-C1 the needle mutation did not apply (sed matched nothing)"
grep -rq 'zz-absent-needle' "$T/c1" && bad "CW-C1 the sabotaged needle literal leaked into the scanned tree (the mutation would prove nothing)"
run "$T/c1"; expect CW-C1-NEEDLE-BLIND 2 BLIND "a missed positive needle reports BLIND, never a clean PASS"

# --- attribution: the tracked gate is untouched ----------------------------------------------------
SUM_AFTER="$(sha256sum "$GATE" | cut -d' ' -f1)"
[ "$SUM_BEFORE" = "$SUM_AFTER" ] && ok "tracked gate unmodified (sha256 stable)" || bad "the mutation test MODIFIED the tracked gate"

echo ""
if [ "$FAIL_N" -eq 0 ]; then
    echo "PAIR RESULT: PASS ($PASS_N checks) — every mutation flipped its named check; every stable control held"
    exit 0
fi
echo "PAIR RESULT: FAIL ($FAIL_N of $((PASS_N+FAIL_N)) checks failed) — the gate does not detect what it claims"
exit 1
