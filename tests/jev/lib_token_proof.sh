#!/usr/bin/env bash
# lib_token_proof.sh — shared fixture helpers for the jev-token-proof tests (source, don't exec).
#
# Purpose: one definition of "start the stub, point the harness at it with fake keys, tear it down", so the chaos,
# security, determinism and e2e suites cannot drift apart in how they build the fixture environment.
#
# Usage (after sourcing tests/jev/lib_assert.sh and this file):
#     tp_start_stub ok             # -> sets TP_PORT; registers the pid for tp_stop
#     tp_fixture_env "$TP_PORT"    # -> detection record + chat chain + fake keys, all under $TP_TMP
#     tp_stop                      # -> kill every stub this process started
#
# Inputs: TP_TMP must be set to a directory the caller owns (and removes).
# Outputs: TP_PORT (the started stub's port); explicit exports for the harness. Nothing on stdout: a command
#   substitution would run the start function in a SUBSHELL, so its pid registration would be lost and tp_stop would
#   kill nothing (measured: 13 leaked stub servers before this was fixed). Call it, then read $TP_PORT.
# Side-effects: starts and kills local python3 stub servers on 127.0.0.1; writes only under $TP_TMP.
# Dependencies: python3, jq, curl, awk; tests/jev/fixtures/token_proof_stub.py.
# Cross-references: §11.4.283 / §11.4.10 / docs/scripts/jev-token-proof.md.
: "${TP_TMP:?lib_token_proof: TP_TMP must be set}"
TP_STUB_PIDS=""
TP_FAKE_JEV="fixture-jev-key-0123456789abcdef"
TP_FAKE_CHAT="fixture-chat-key-0123456789abcdef"

TP_PORT=""
tp_start_stub() { # tp_start_stub <mode> -> sets TP_PORT
  local mode="$1" out i p
  out="$TP_TMP/port.$mode"
  python3 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/fixtures/token_proof_stub.py" 0 "$mode" > "$out" 2>/dev/null &
  TP_STUB_PIDS="$TP_STUB_PIDS $!"
  for i in $(seq 1 200); do
    p="$(awk '/^PORT/{print $2}' "$out" 2>/dev/null)"
    [ -n "${p:-}" ] && { TP_PORT="$p"; return 0; }
    sleep 0.05
  done
  return 1
}

tp_stop() { # tp_stop — kill every stub started through tp_start_stub
  local p
  for p in $TP_STUB_PIDS; do kill "$p" 2>/dev/null; done
  TP_STUB_PIDS=""
}

tp_fixture_env() { # tp_fixture_env <port>
  local port="$1"
  printf 'export FIXTURE_JEV_KEY=%s\nexport FIXTURE_CHAT_KEY=%s\n' "$TP_FAKE_JEV" "$TP_FAKE_CHAT" > "$TP_TMP/api_keys.sh"
  chmod 600 "$TP_TMP/api_keys.sh"
  export JEV_API_KEYS_FILE="$TP_TMP/api_keys.sh"
  export JEV_PROOF_ALLOW_INSECURE_LOOPBACK=1
  export JEV_EVIDENCE_DIR="${JEV_EVIDENCE_DIR:-$TP_TMP/evidence}"
  jq -n --arg url "http://127.0.0.1:$port" \
    '{endpoints:[{id:"stub-systemone", kind:"stub", url:$url, model:"jev-stub",
                  key_var:"FIXTURE_JEV_KEY", probe_path:"/v1/systemone", reachable:true}]}' \
    > "$TP_TMP/detection.json"
  export JEV_DETECTION_FILE="$TP_TMP/detection.json"
  export JEV_PROOF_CHAT_CHAIN="FIXTURE_CHAT_KEY|http://127.0.0.1:$port/chat|chat-stub"
}

tp_wait_dead() { # tp_wait_dead <port> — block until nothing answers on the port (max ~3 s); rc 1 if it still does
  local port="$1" i
  for i in $(seq 1 60); do
    curl -sS --max-time 1 "http://127.0.0.1:$port/healthz" >/dev/null 2>&1 || return 0
    sleep 0.05
  done
  return 1
}

tp_stub_count() { # tp_stub_count <port> -> {"systemone":n,"chat":m}
  curl -sS --max-time 5 "http://127.0.0.1:$1/__count" 2>/dev/null
}
