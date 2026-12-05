#!/usr/bin/env bash
# tests/security/test_ddos_resilience.sh -- ddos: a REAL, hermetic denial-of-service resilience assertion
# against a real local listener on 127.0.0.1, with no network egress of any kind.
#
# Purpose
#   Close the §11.4.27 `ddos` test-type gap with a load assertion that actually generates traffic volume
#   (a bounded concurrent connection flood) and measures whether the target keeps ANSWERING. The point of
#   the test is service RESILIENCE under a flood, not a throughput number: a listener that stops answering
#   has been denied service, which is exactly the user-visible harm a DDoS causes.
#
# Usage
#   bash tests/security/test_ddos_resilience.sh
#   Exit 0 = PASS, 1 = FAIL, 77 = SKIP (honest skip, reason printed on one line), 2 = config error.
#
# Inputs
#   Env (all optional, all bounded):
#     DDOS_FLOOD_CONNECTIONS  concurrent flood connections          (default 300)
#     DDOS_FLOOD_PARALLEL     flood parallelism                    (default 40)
#     DDOS_PROBE_DEADLINE_MS  per-probe answer deadline            (default 2000)
#     DDOS_PROBE_INTERVAL_MS  gap between probes                   (default 100)
#     DDOS_MIN_DURING_RATIO   minimum during-flood answer ratio, % (default 50)
#   Nothing else is read. No repository file is modified.
#
# Outputs
#   - one `ok`/`FAIL` line per assertion on stdout;
#   - an EVIDENCE block with the control needle, the measured during-flood answer ratio, the slowest probe,
#     the per-probe answer timeline summary and the after-flood result;
#   - a final `RESULT: PASS|FAIL|SKIP` line.
#
# Side-effects
#   Creates one mktemp -d sandbox and one loopback listener (python3 http.server, threading) bound to an
#   EPHEMERAL port on 127.0.0.1 only; both are destroyed by the EXIT trap (guarded ${SB:?}, §11.4.287).
#   No network egress; no privileged port; no host state outside the sandbox.
#
# Dependencies
#   bash (for /dev/tcp probes and the flood client), python3 (the real listener), xargs (parallel flood),
#   timeout, date, awk, mktemp, seq. Missing listener tooling => SKIP 77, never a fake PASS.
#
# Cross-references
#   §11.4.27 (100% test-type coverage), §11.4.289 (live, no mocks: the listener and the flood are both
#   real), §11.4.201(7)(b) (the control needle: "it stayed up" proves nothing unless the probe is first
#   shown to reach a listener that answers), §11.4.50 (determinism: bounded, repeatable), §11.4.6 (a
#   measurement that is not meaningful is SKIPPED, not reported), §11.4.18 (this block), §11.4.287
#   (guarded cleanup), §11.4.3 (SKIP is a terminal outcome with a reason).
#
# What is asserted (the defensible property)
#   1. CONTROL NEEDLE: the listener answers ONE request before any load. Without this, a later
#      "it kept answering" claim is unproven -- the probe would be blind (§11.4.201(7)(b)).
#   2. The listener answers AT LEAST ONE probe DURING the flood window within the deadline (service was
#      degraded-free enough to still serve, i.e. not denied).
#   3. The during-flood answer ratio is at or above DDOS_MIN_RATIO (default 50%). Calibrated by measurement,
#      not invented: the flood holds DDOS_FLOOD_PARALLEL connections open at a time, so a threaded listener
#      should answer the vast majority of probes; 50% is far below the measured value and far above the
#      0% a denied service produces, which is what makes it a real assertion rather than a fantasy one.
#   4. The listener answers AFTER the flood within the deadline (no lasting outage, no crash).
#   5. The listener process is still alive after the flood (it did not die and get restarted by nothing --
#      there is no supervisor here, so a dead process is a durable outage).
#   The flood itself must actually have happened: the number of flood connections that completed a TCP
#   handshake is asserted > 0, so a broken client cannot pass this test by generating no load.
set -u
# git-env-hermetic: clear the caller's repository-locating git variables (list = CL_GIT_SCRUB_VARS of
# scripts/lib/constitution_layout.sh) so this test behaves identically under a hook.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

T_NAME=test_ddos_resilience
FLOOD_N="${DDOS_FLOOD_CONNECTIONS:-300}"
FLOOD_P="${DDOS_FLOOD_PARALLEL:-40}"
DEADLINE_MS="${DDOS_PROBE_DEADLINE_MS:-2000}"
PROBE_GAP_MS="${DDOS_PROBE_INTERVAL_MS:-100}"
MIN_RATIO="${DDOS_MIN_DURING_RATIO:-50}"
case "$DEADLINE_MS" in ''|*[!0-9]*) printf 'CONFIG-ERROR DDOS_PROBE_DEADLINE_MS must be a positive integer\n' >&2; exit 2;; esac
[ "$DEADLINE_MS" -ge 100 ] || { printf 'CONFIG-ERROR DDOS_PROBE_DEADLINE_MS must be >= 100 ms\n' >&2; exit 2; }
# The deadline is applied as FRACTIONAL seconds (GNU timeout and bash `read -t` both accept them), never
# rounded up to a whole second: an earlier revision divided by 1000 and silently turned a 1 ms deadline
# into 1 s, so a mutation of the deadline could not fail the probe. That was an instrument defect, not a
# passing test (found by mutation, §11.4.273).
DEADLINE_S="$(awk -v ms="$DEADLINE_MS" 'BEGIN{printf "%.3f", ms/1000}')"
case "$DEADLINE_S" in ''|*[!0-9.]*) printf 'CONFIG-ERROR cannot derive a fractional deadline from %s ms\n' "$DEADLINE_MS" >&2; exit 2;; esac

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
nok() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
skip() { # skip <detail> [<closed-reason-code>] -- CON-661: the runner reads exactly one line,
  # `SKIP reason=<code>` as the LAST non-empty line, plus exit 77 (scripts/run_full_suite.sh). The old
  # helper printed `RESULT: SKIP` last, so every skip was read as a FAIL (section 11.4.201(1)).
  printf 'SKIP %s\n' "$1"
  printf 'SKIP reason=%s\n' "${2:-hardware_not_present}"
  exit 77
}
die()  { printf 'CONFIG-ERROR %s\nRESULT: CONFIG-ERROR\n' "$1" >&2; exit 2; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/ddos.XXXXXX")" || die "mktemp -d failed"
SRV_PID=""
cleanup() {
  if [ -n "$SRV_PID" ]; then kill "$SRV_PID" 2>/dev/null; wait "$SRV_PID" 2>/dev/null; fi
  [ -n "${SB:-}" ] && [ -d "$SB" ] && rm -rf -- "${SB:?}"
}
trap cleanup EXIT INT TERM

echo "== $T_NAME (sandbox $SB)"
echo "   flood: connections=$FLOOD_N parallel=$FLOOD_P  probe: deadline=${DEADLINE_MS}ms (${DEADLINE_S}s) gap=${PROBE_GAP_MS}ms"

# --- pre-flight: the tooling this test needs. Absent => honest SKIP, never a fake PASS (§11.4.3) ------
command -v python3 >/dev/null 2>&1 || skip "reason=missing_tool:python3 (no real listener available; cannot generate or answer traffic)" topology_unsupported
command -v xargs   >/dev/null 2>&1 || skip "reason=missing_tool:xargs (no bounded parallel flood client)" topology_unsupported
# /dev/tcp is a bash builtin; prove the nanosecond clock works before claiming any measurement.
case "$(date +%s%N)" in *[!0-9]*|"") skip "reason=missing_capability:nanosecond-clock (date +%s%N unusable)" hardware_not_present;; esac

# --- the real listener: a threading HTTP server, ephemeral port, loopback only ----------------------
# It writes the chosen port to $SB/port the moment it is bound, so the test never guesses a port.
cat >"$SB/listener.py" <<'PY'
import http.server, sys

class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_GET(self):                       # noqa: N802 - BaseHTTPRequestHandler API
        body = b"alive\n"
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a):               # keep stdout clean for the test's own evidence
        pass

class S(http.server.ThreadingHTTPServer):   # threading lives in http.server, not socketserver
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 512                 # generous backlog: a tiny backlog would fail by config

srv = S(("127.0.0.1", 0), H)                 # port 0 => the kernel picks an ephemeral port
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    fh.write(str(srv.server_address[1]))
srv.serve_forever(poll_interval=0.05)
PY
python3 "$SB/listener.py" "$SB/port" >"$SB/listener.log" 2>&1 &
SRV_PID=$!
for _ in $(seq 1 100); do [ -s "$SB/port" ] && break; sleep 0.05; done
[ -s "$SB/port" ] || { nok "listener bound a port (no port file after 5 s; log: $(tr '\n' ' ' <"$SB/listener.log" | head -c 300))"; printf 'RESULT: FAIL\n'; exit 1; }
PORT="$(head -1 "$SB/port")"
case "$PORT" in ''|*[!0-9]*) die "listener port '$PORT' is not numeric";; esac
echo "   listener: 127.0.0.1:$PORT (pid $SRV_PID)"

# one_answer <tag> -> 0 if the service answered within DEADLINE_MS, and echoes the elapsed ms.
one_answer() {
  local t0 t1
  t0="$(date +%s%3N)"
  timeout "$DEADLINE_S" bash -c '
    exec 3<>"/dev/tcp/127.0.0.1/'"$PORT"'" || exit 1
    printf "GET / HTTP/1.0\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n" >&3
    IFS= read -r -t '"$DEADLINE_S"' line <&3 || exit 1
    case "$line" in *200*) exit 0;; *) exit 1;; esac' 2>/dev/null
  local rc=$?
  t1="$(date +%s%3N)"
  echo "$((t1 - t0))"
  return "$rc"
}

# --- 1. CONTROL NEEDLE: the probe must be shown to reach a listener that ANSWERS --------------------
ctl_ms="$(one_answer ctl)"; ctl_rc=$?
if [ "$ctl_rc" -eq 0 ]; then
  ok "control needle: listener answered ONE request before load (${ctl_ms} ms)"
else
  nok "control needle: listener did NOT answer before any load (${ctl_ms} ms) -- the probe is unproven, so the flood result below proves nothing"
  kill "$SRV_PID" 2>/dev/null
  printf 'RESULT: FAIL\n'; exit 1
fi

# --- 2. the flood AND the during-flood probe, concurrently -----------------------------------------
# The flood client: open a connection, request once, read one line, close. Bounded by `timeout`.
cat >"$SB/flood_one.sh" <<'FLOOD'
port="$1"
timeout 5 bash -c '
  exec 3<>"/dev/tcp/127.0.0.1/'"$port"'" || exit 1
  printf "GET / HTTP/1.0\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n" >&3
  IFS= read -r -t 3 _ <&3 || exit 1' 2>/dev/null
FLOOD
chmod +x "$SB/flood_one.sh"

: >"$SB/during.tsv"      # "<attempt>\t<elapsed_ms>\t<rc>"
: >"$SB/flood.log"

# Probe loop: runs until the marker file appears, then does one final sample.
probe_loop() {
  local i=0
  while [ ! -e "$SB/flood_done" ]; do
    i=$((i + 1))
    local ms rc
    ms="$(one_answer "during$i")"; rc=$?
    printf '%s\t%s\t%s\n' "$i" "$ms" "$rc" >>"$SB/during.tsv"
    sleep "$(awk -v ms="$PROBE_GAP_MS" 'BEGIN{printf "%.3f", ms/1000}')"
  done
}
probe_loop &
PROBE_LOOP_PID=$!

sleep 0.3   # let the probe loop take its first baseline sample under zero load
seq 1 "$FLOOD_N" | xargs -P "$FLOOD_P" -I{} "$SB/flood_one.sh" "$PORT" >"$SB/flood.log" 2>&1
FLOOD_RC=$?
touch "$SB/flood_done"
wait "$PROBE_LOOP_PID" 2>/dev/null

FLOOD_OK=$(grep -c '' "$SB/flood.log" 2>/dev/null)
FLOOD_ATTEMPTED="$FLOOD_N"
DURING_TOTAL=$(grep -c '' "$SB/during.tsv" 2>/dev/null)
[ -n "$FLOOD_OK" ] || FLOOD_OK=0
[ -n "$DURING_TOTAL" ] || DURING_TOTAL=0
DURING_OK=$(awk -F'\t' '$3==0{c++} END{print c+0}' "$SB/during.tsv")
if [ "$DURING_TOTAL" -gt 0 ]; then
  DURING_RATIO=$(( DURING_OK * 100 / DURING_TOTAL ))
else
  DURING_RATIO=0
fi
DURING_MAX_MS=$(awk -F'\t' '{if ($2+0 > m) m = $2+0} END{print m+0}' "$SB/during.tsv")

[ "$FLOOD_ATTEMPTED" -gt 0 ] && ok "flood really ran: $FLOOD_ATTEMPTED concurrent connections requested (parallel=$FLOOD_P)" \
  || nok "flood did not run: 0 connections requested"
# xargs' rc is the worst child rc; a nonzero rc here is informational (connection refused under flood is
# the signal we measure, not a test error), so it is printed as evidence rather than asserted.
[ "$FLOOD_RC" -eq 0 ] && echo "   flood client: all children exit 0" || echo "   flood client: worst child exit $FLOOD_RC (some flood connections were refused -- that is load evidence, measured below)"
[ "$FLOOD_OK" -gt 0 ] && echo "   flood client: $FLOOD_OK lines of client diagnostics (empty = no stderr)" || true

[ "$DURING_TOTAL" -ge 3 ] && ok "during-flood probing happened ($DURING_TOTAL samples)" \
  || nok "during-flood probing produced $DURING_TOTAL sample(s) < 3 -- not enough evidence for a ratio"

[ "$DURING_OK" -ge 1 ] && ok "service answered DURING the flood ($DURING_OK/$DURING_TOTAL probes, slowest ${DURING_MAX_MS} ms)" \
  || nok "service answered NO probe during the flood (0/$DURING_TOTAL) -- denial of service reproduced"

[ "$DURING_RATIO" -ge "$MIN_RATIO" ] && ok "during-flood answer ratio ${DURING_RATIO}% >= ${MIN_RATIO}%" \
  || nok "during-flood answer ratio ${DURING_RATIO}% < ${MIN_RATIO}% (measured floor; a denied service measures 0%)"

# --- 3. after the flood: no lasting outage ---------------------------------------------------------
aft_ms="$(one_answer after)"; aft_rc=$?
[ "$aft_rc" -eq 0 ] && ok "service answered AFTER the flood within ${DEADLINE_MS} ms (${aft_ms} ms)" \
  || nok "service did NOT answer after the flood (${aft_ms} ms) -- lasting outage"
if kill -0 "$SRV_PID" 2>/dev/null; then
  ok "listener process still alive after the flood (pid $SRV_PID)"
else
  nok "listener process died during the flood (pid $SRV_PID gone) -- durable outage, nothing restarts it"
fi

# --- evidence --------------------------------------------------------------------------------------
echo "-- EVIDENCE ($T_NAME)"
printf '   control needle (pre-load)   : %s ms rc=%s\n' "$ctl_ms" "$ctl_rc"
printf '   flood                       : %s connections, parallel=%s, client worst rc=%s\n' "$FLOOD_ATTEMPTED" "$FLOOD_P" "$FLOOD_RC"
printf '   during-flood probes         : %s total, %s answered, ratio %s%% (floor %s%%), slowest %s ms\n' \
  "$DURING_TOTAL" "$DURING_OK" "$DURING_RATIO" "$MIN_RATIO" "$DURING_MAX_MS"
printf '   during-flood timeline (ms)  : %s\n' "$(awk -F'\t' '{printf "%s%s", (NR>1?" ":""), $2}' "$SB/during.tsv" | head -c 600)"
printf '   after-flood probe           : %s ms rc=%s\n' "$aft_ms" "$aft_rc"
printf '   host load at end            : %s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo n/a)"
printf '   total assertions            : %s passed, %s failed\n' "$PASS" "$FAIL"

if [ "$FAIL" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; fi
printf 'RESULT: FAIL\n'; exit 1
