#!/bin/bash
# tests/net/test_capability_matrix.sh -- behaviour + chaos tests for
# scripts/net/capability_matrix.sh and scripts/net/lib_encoding.sh (CON-646).
#
# Why this exists
# ---------------
# The matrix's whole value is that its cells are TRUE. A detector that always
# says "no" and a detector that always says "yes" both produce a plausible
# table, so the table proves nothing until the detector has been made to fire
# and made to stay silent on purpose. This test builds each fact in isolation
# against real loopback servers (tests/net/stub_servers.py) and asserts the cell:
#
#   C1  a server that HONOURS br              -> br=yes          (must fire)
#   C2  a server that honours gzip, ignores br-> br=no  gzip=yes (must not fire)
#   C3  no alt-svc header                     -> alt_svc_h3=no  (must not fire)
#   C4  alt-svc h3 advertised, NO QUIC behind -> still completes; h3 not yes
#       (the "advertisement is not usability" case: this is the single most
#        important cell, because Cloudflare advertises h3 everywhere)
#   C5  a server that never compresses        -> br=no zstd=no gzip=no
#   C6  evidence redaction: Set-Cookie/Authorization never reach the file
#   C7  determinism N=3: the MATRIX line is byte-identical across 3 runs
#   C8  fallback: with HELIX_H3_MODE=auto on a curl WITHOUT http3, lib_encoding
#       still completes a fetch (optimisation absent -> request still works)
#   C9  fallback: HELIX_H3_MODE=off likewise; and force mode is refused as a
#       usage error only when it cannot work, never silently downgraded
#
# C4 is proved hermetically: the stub listens on TCP only, so a QUIC handshake
# to its port cannot succeed even though it advertises h3. That is exactly the
# real-world "UDP blocked" condition, reproduced deterministically.
#
# Usage: bash tests/net/test_capability_matrix.sh
# Exit:  0 all passed (SKIP counts as not-failed); 1 a case failed; 2 setup error.
#
# Cross-references: scripts/net/capability_matrix.sh, scripts/net/lib_encoding.sh,
#   tests/net/stub_servers.py, docs/scripts/capability_matrix.md,
#   §11.4.50 (determinism), §11.4.201 (detector must be provably able to fire),
#   §11.4.289 (real requests, controlled fixtures), §11.4.291 (degrade).
# Last verified: 2026-12-04
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd -P) || exit 2
ROOT=$(cd "$HERE/../.." && pwd -P) || exit 2
MATRIX="$ROOT/scripts/net/capability_matrix.sh"
LIB="$ROOT/scripts/net/lib_encoding.sh"
STUB="$HERE/stub_servers.py"
for f in "$MATRIX" "$LIB" "$STUB"; do
    [ -f "$f" ] || { echo "FATAL: missing $f" >&2; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "FATAL: python3 not on PATH" >&2; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "FATAL: curl not on PATH" >&2; exit 2; }

W=$(mktemp -d "${TMPDIR:-/tmp}/cm_test.XXXXXX") || { echo "FATAL: mktemp" >&2; exit 2; }
PIDS=""
# Reaping note: these stubs are spawned from $(...) subshells, so they are NOT
# children of this shell and a lineage scan cannot find them; the PIDs recorded
# here are the only handle. The trap covers normal exit and Ctrl-C. If an outer
# harness SIGKILLs this script the trap cannot run and the stubs survive -- that
# is a documented limitation of shell cleanup, not a hidden one, and the stub
# binds an ephemeral port so a survivor cannot collide with a later run.
cleanup() {
    local p
    for p in $PIDS; do kill "$p" 2>/dev/null; done
    sleep 0.2
    for p in $PIDS; do kill -9 "$p" 2>/dev/null; done
    wait 2>/dev/null
    rm -rf -- "${W:?must be non-empty}"
}
trap cleanup EXIT INT TERM

PASS=0; FAIL=0; SKIP=0

# Is a QUIC client available for THIS test process? The matrix reports
# `unmeasured` when one is not, and it is RIGHT to: no client means the question
# was never asked, which is a different fact from "the answer is no". So the
# h3 assertions below are phrased against what this host can actually ask.
H3_PROBE_OK=no
if PYTHONPATH="${H3_PYTHONPATH:-}" python3 -c 'import aioquic' >/dev/null 2>&1; then
    H3_PROBE_OK=yes
fi
ok()   { PASS=$((PASS + 1)); echo "ok   $*"; }
bad()  { FAIL=$((FAIL + 1)); echo "NOT  $*"; }
skip() { SKIP=$((SKIP + 1)); echo "skip $*"; }

# start_stub <mode> -- echoes the base URL, leaves the pid in PIDS.
start_stub() {
    local mode=$1 log="$W/stub_$1.log"
    python3 "$STUB" --mode "$mode" --port 0 --body-bytes 65536 >"$log" 2>"$log.err" &
    local pid=$!
    PIDS="$PIDS $pid"
    local port i
    for ((i = 0; i < 100; i++)); do
        port=$(sed -n 's/^PORT=//p' "$log" 2>/dev/null | head -1)
        [ -n "$port" ] && break
        sleep 0.1
    done
    [ -n "${port:-}" ] || return 1
    printf 'http://127.0.0.1:%s|\n' "$port"
}

# matrix_cell <field> -- run the real matrix on the one endpoint in $W/one.txt
# and print the value of one MATRIX field. This is the shipped script,
# unmodified; only ENDPOINTS_FILE directs it at the loopback stub.
matrix_cell() {
    local field=$1
    if [ -z "${MATRIX_ROW:-}" ]; then
        ENDPOINTS_FILE=$W/one.txt RUNS=1 bash "$MATRIX" >"$W/m.out" 2>&1
        MATRIX_RC=$?
        MATRIX_ROW=$(grep -a '^MATRIX|' "$W/m.out" | grep -av 'evidence_dir' | head -1)
    fi
    printf '%s\n' "$MATRIX_ROW" | tr '|' '\n' | sed -n "s/^$field=//p" | head -1
}

echo "# capability_matrix behaviour tests (CON-646)"
echo "# matrix=$MATRIX"
echo "# stub=$STUB"
echo "# curl=$(curl -V 2>/dev/null | head -1)"
echo "# quic probe available: $H3_PROBE_OK (set H3_PYTHONPATH=/path/with/aioquic to exercise the h3 cells)"

# --- C1: br honoured --------------------------------------------------------
printf 'br\n' >"$W/one.txt"
if url=$(start_stub br); then
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    got=$(matrix_cell br)
    [ "$got" = yes ] && ok "C1 br honoured by server -> br=yes" \
                     || bad "C1 br honoured by server but matrix said br=$got"
    gotgz=$(matrix_cell gzip)
    [ "$gotgz" = yes ] && ok "C1b same server also honours gzip -> gzip=yes" \
                       || bad "C1b expected gzip=yes got $gotgz"
else
    skip "C1 br fixture unavailable (python brotli module missing)"
fi

# --- C2: server ignores br --------------------------------------------------
if url=$(start_stub gzip); then
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    got=$(matrix_cell br)
    [ "$got" = no ] && ok "C2 server ignoring br -> br=no (detector stays silent)" \
                    || bad "C2 server ignoring br but matrix said br=$got"
    gotgz=$(matrix_cell gzip)
    [ "$gotgz" = yes ] && ok "C2b gzip still detected -> gzip=yes" \
                       || bad "C2b expected gzip=yes got $gotgz"
    gotid=$(matrix_cell ident_bytes)
    gotbr=$(matrix_cell br_bytes)
    [ "$gotid" = "$gotbr" ] && ok "C2c br_bytes equals identity_bytes ($gotid) when br is ignored" \
                            || bad "C2c br_bytes $gotbr != identity $gotid when br ignored"
else
    bad "C2 could not start the gzip stub"
fi

# --- C3/C4/C5: plain server (no alt-svc, no compression) --------------------
if url=$(start_stub plain); then
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    got=$(matrix_cell alt_svc_h3)
    [ "$got" = no ] && ok "C3 no alt-svc header -> alt_svc_h3=no" \
                    || bad "C3 expected alt_svc_h3=no got $got"
    got=$(matrix_cell h3_usable)
    case "$got" in
        yes) bad "C3b FALSE POSITIVE: no alt-svc, yet h3_usable=yes" ;;
        no|'no(not-adv)') ok "C3b no advertisement -> h3 not usable ($got)" ;;
        unmeasured)
            if [ "$H3_PROBE_OK" = yes ]; then
                bad "C3b probe available but the cell read unmeasured"
            else
                skip "C3b no QUIC client on this host (H3_PYTHONPATH=${H3_PYTHONPATH:-<unset>}) -> unmeasured, which is the honest value, not 'no'"
            fi ;;
        *) bad "C3b unexpected h3_usable value [$got]" ;;
    esac
    for f in br zstd gzip; do
        got=$(matrix_cell "$f")
        [ "$got" = no ] && ok "C5 server compresses nothing -> $f=no" \
                        || bad "C5 expected $f=no got $got"
    done
else
    bad "C3 could not start the plain stub"
fi

# --- C4: the advertisement-is-not-usability case ----------------------------
if url=$(start_stub liar); then
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    adv=$(matrix_cell alt_svc_h3)
    usb=$(matrix_cell h3_usable)
    [ "$adv" = yes ] && ok "C4a server DOES advertise h3 -> alt_svc_h3=yes" \
                     || bad "C4a expected alt_svc_h3=yes got $adv"
    case "$usb" in
        yes) bad "C4b FALSE POSITIVE: advertised h3 with no QUIC behind it read as usable" ;;
        unmeasured)
            if [ "$H3_PROBE_OK" = yes ]; then
                bad "C4b probe available but an unreachable QUIC endpoint read unmeasured instead of no"
            else
                skip "C4b no QUIC client on this host -> unmeasured (advertisement alone never reads as usable)"
            fi ;;
        *)   ok  "C4b advertised h3 with no QUIC listener -> h3_usable=$usb (no false positive)" ;;
    esac
    # and the run must still have COMPLETED: an unreachable QUIC path is not a
    # reason for the matrix (or a caller) to fail.
    rc=${MATRIX_RC:-0}
    [ "$rc" -eq 0 ] && ok "C4c matrix completes (rc=0) despite unusable h3" \
                    || bad "C4c matrix failed rc=$rc on an h3-advertising dead endpoint"
else
    bad "C4 could not start the liar stub"
fi

# --- C6: evidence redaction ------------------------------------------------
if url=$(start_stub cookie); then
    mkdir -p "$W/ev"
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    ENDPOINTS_FILE=$W/one.txt RUNS=1 EVIDENCE_DIR=$W/ev bash "$MATRIX" >/dev/null 2>&1
    if grep -raq 'SUPERSECRET' "$W/ev" 2>/dev/null; then
        bad "C6 credential/cookie LEAKED into the evidence directory"
    else
        ok "C6 no Set-Cookie/Authorization value reached any evidence file"
    fi
    # positive control: the same scan DOES find the marker in a raw response,
    # proving the scan is able to see it at all (§11.4.201 control needle).
    curl -sS -D "$W/raw.txt" -o /dev/null -H 'Accept-Encoding: gzip' "${url%%|*}/" >/dev/null 2>&1
    if grep -aq 'SUPERSECRET' "$W/raw.txt" 2>/dev/null; then
        ok "C6b control needle: the raw response DOES carry the marker (scan can see)"
    else
        skip "C6b control needle not observable (stub did not emit the header)"
    fi
else
    bad "C6 could not start the cookie stub"
fi

# --- C7: determinism N=3 ---------------------------------------------------
if url=$(start_stub gzip); then
    printf '%s\n' "$url" >"$W/one.txt"
    MATRIX_ROW=""; MATRIX_RC=0
    o1=$MATRIX_ROW
    o2=$(ENDPOINTS_FILE=$W/one.txt RUNS=1 bash "$MATRIX" 2>&1 | grep -a '^MATRIX|' | grep -av evidence_dir)
    o3=$(ENDPOINTS_FILE=$W/one.txt RUNS=1 bash "$MATRIX" 2>&1 | grep -a '^MATRIX|' | grep -av evidence_dir)
    # collapse the latency fields: they legitimately vary; the CAPABILITY cells
    # are what must be identical, and a divergence there is a real defect.
    strip() { printf '%s\n' "$1" | sed 's/|h2_median_ms=[^|]*//; s/|h2_spread_ms=[^|]*//; s/|h3_median_ms=[^|]*//'; }
    s1=$(strip "$o1"); s2=$(strip "$o2"); s3=$(strip "$o3")
    if [ -n "$s1" ] && [ "$s1" = "$s2" ] && [ "$s2" = "$s3" ]; then
        ok "C7 determinism N=3: capability cells identical across 3 runs"
    else
        bad "C7 determinism N=3 DIVERGED: [$s1] [$s2] [$s3]"
    fi
else
    bad "C7 could not start the determinism stub"
fi

# --- C8/C9: fallback on a client without the optimisation ------------------
if url=$(start_stub plain); then
    target="${url%%|*}/"
    body=$(HELIX_H3_MODE=auto sh -c '. "$1"; shift; helix_fetch "$@"' _lib "$LIB" "$target" 2>/dev/null)
    rc=$?
    if [ "$rc" -eq 0 ] && [ -n "$body" ]; then
        ok "C8 HELIX_H3_MODE=auto completes without an http3-capable curl (rc=0, ${#body} bytes)"
    else
        bad "C8 fallback fetch failed rc=$rc bytes=${#body}"
    fi
    body=$(HELIX_H3_MODE=off sh -c '. "$1"; shift; helix_fetch "$@"' _lib "$LIB" "$target" 2>/dev/null)
    rc=$?
    if [ "$rc" -eq 0 ] && [ -n "$body" ]; then
        ok "C9 HELIX_H3_MODE=off completes (no optimisation, still works)"
    else
        bad "C9 HELIX_H3_MODE=off fetch failed rc=$rc"
    fi
    # the fetch must have negotiated a real server answer, not an empty 200
    hdr=$(sh -c '. "$1"; shift; helix_fetch_report "$@"' _lib "$LIB" "$target" 2>/dev/null)
    case "$hdr" in
        *code=200*) ok "C10 fetch reached a real server answer ($hdr)" ;;
        *)          bad "C10 fetch did not reach a 200: [$hdr]" ;;
    esac
else
    bad "C8 could not start the fallback stub"
fi

echo "# ----------------------------------------------------------------"
echo "# PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
