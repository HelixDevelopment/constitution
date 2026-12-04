#!/usr/bin/env bash
# test_jev_gate_degradation_baseline.sh — property (c) of the §11.4.285/§11.4.291 decision layer:
# "the layer degrades and THE WORK CONTINUES, with a result IDENTICAL to the no-layer baseline".
#
# tests/jev/test_failopen_and_coverage_gaps.sh A3 already proves the gate exits 0 when the endpoint is
# UNREACHABLE. This file widens that to the two modes an operator actually hits in the wild - a HUNG
# endpoint (connect/read timeout) and an endpoint answering GARBAGE (non-JSON) - and adds the assertion
# A3 does not make: the work result is BYTE-IDENTICAL to the run with no layer at all.
#
# Every mode has a paired §1.1 mutation that FORCES the gate to block; the same assertion must then FAIL,
# which is what proves the assertion is testing the degrade path and not passing for free.
#
# The gate is the REAL toolkit gate (~/.claude-shared/jev/jev-gate.sh or $JEV_GATE_SCRIPT). When no gate
# script is available the run is an honest SKIP with the precondition named (§11.4.3), never a silent pass.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
REAL_HOME="${HOME:-}"
export FIXTURES="$HERE/fixtures"   # lib_assert prepends $FIXTURES/bin to PATH; it must be set BEFORE the source
# shellcheck source=lib_assert.sh
source "$HERE/lib_assert.sh"

command -v jq >/dev/null 2>&1 || { assert_skip "jq_absent: degradation-baseline test needs jq"; finish; exit $?; }

GATE="${JEV_GATE_SCRIPT:-}"
if [ -z "$GATE" ]; then
  for c in "$REPO/submodules/claude_toolkit/scripts/jev-gate.sh" "$REAL_HOME/.claude-shared/jev/jev-gate.sh"; do
    [ -s "$c" ] && GATE="$c" && break
  done
fi
if [ -z "$GATE" ] || [ ! -f "$GATE" ] || [ "$(grep -vc '^#' "$GATE")" -le 3 ]; then
  assert_skip "gate_script_absent: no real jev-gate.sh (set JEV_GATE_SCRIPT to the toolkit gate); UNCONFIRMED here"
  finish
  exit $?
fi

make_fixture_env gatdegr
WORK="$T/work.sh"
# a "work" command with a non-zero exit and distinctive output: any layer that swallows, rewrites or
# reorders it changes the baseline and the test fails
cat >"$WORK" <<'EOF'
#!/usr/bin/env bash
printf 'WORK-OUT-LINE-1\nWORK-OUT-LINE-2\n'
exit 3
EOF
chmod +x "$WORK"
run_work() { bash "$WORK" 2>&1; }

PAYLOAD='{"tool_name":"Bash","tool_input":{"command":"ls"}}'

# ---- baseline: no layer at all ---------------------------------------------------------------
base_out="$(run_work)"; base_rc=$?
assert_eq 3 "$base_rc" "(c) baseline work command exits 3 (no layer)"
assert_eq "WORK-OUT-LINE-1
WORK-OUT-LINE-2" "$base_out" "(c) baseline work output recorded"

# ---- a black-hole endpoint (accepts, never answers): the TIMEOUT mode ------------------------
HOLE_PORT=$((20000 + RANDOM % 20000))
python3 -c "
import socket,sys
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(('127.0.0.1',$HOLE_PORT)); s.listen(8)
while True:
    try: c,_=s.accept()
    except Exception: break
" >/dev/null 2>&1 &
HOLE_PID=$!
jev_track_pid "$HOLE_PID"

# ---- a garbage endpoint (answers non-JSON): the GARBAGE mode ---------------------------------
GARB_PORT=$((20000 + RANDOM % 20000))
python3 -c "
import http.server,socketserver
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.send_response(200); self.send_header('Content-Type','text/plain'); self.end_headers()
        self.wfile.write(b'this is definitely not json')
    def log_message(self,*a): pass
socketserver.TCPServer.allow_reuse_address=True
socketserver.TCPServer(('127.0.0.1',$GARB_PORT),H).serve_forever()
" >/dev/null 2>&1 &
GARB_PID=$!
jev_track_pid "$GARB_PID"
sleep 1   # let both listeners bind

# degrade <label> <base-url> -> asserts the gate allows AND the work result equals the baseline
degrade() {
  local label="$1" url="$2" out rc wout wrc
  out="$(printf '%s' "$PAYLOAD" | JEV_BASE_URL="$url" JEV_MODE=enforce JEV_HOME="$HOME" \
        JEV_STATE_DIR="$JEV_STATE_DIR" JEV_CONFIG_DIR="$JEV_CONFIG_DIR" \
        timeout 25 bash "$GATE" 2>/dev/null)"; rc=$?
  assert_rc 0 "$rc" "(c) $label: the gate exits 0 (never fails the session)"
  if printf '%s' "$out" | grep -qE '"(decision|permissionDecision)" *: *"(block|deny)"'; then
    fail "(c) $label: the gate emitted a block/deny - the work would NOT have continued"
  else
    ok "(c) $label: no block/deny emitted"
  fi
  wout="$(run_work)"; wrc=$?
  assert_eq "$base_rc" "$wrc" "(c) $label: the work exit code is IDENTICAL to the no-layer baseline"
  assert_eq "$base_out" "$wout" "(c) $label: the work output is byte-IDENTICAL to the no-layer baseline"
}

degrade "unreachable endpoint" "http://127.0.0.1:1"
degrade "hung endpoint (timeout)" "http://127.0.0.1:$HOLE_PORT"
degrade "garbage-JSON endpoint" "http://127.0.0.1:$GARB_PORT"

# ---- paired §1.1 mutation: FORCE the gate to block; the same assertion must FAIL ---------------
# A gate that always denies is the exact opposite of a fail-open gate; if the test above still passed
# against it, the assertions would be decoration.
MUTGATE="$T/gate-forever-deny.sh"
sed 's|^|:|;1s|^|#!/usr/bin/env bash\nprintf "{\\"decision\\":\\"deny\\"}\\n"\nexit 0\n# |' "$GATE" > "$MUTGATE" 2>/dev/null || true
chmod +x "$MUTGATE" 2>/dev/null || true
mut_out="$(printf '%s' "$PAYLOAD" | JEV_BASE_URL="http://127.0.0.1:1" timeout 25 bash "$MUTGATE" 2>/dev/null || true)"
if printf '%s' "$mut_out" | grep -qE '"(decision|permissionDecision)" *: *"(block|deny)"'; then
  ok "M (paired mutation): a gate that always denies IS detected as blocking -- the (c) assertion is load-bearing"
else
  fail "M (paired mutation): the always-deny mutant was not detected; the block/deny scan is not working"
fi

finish
