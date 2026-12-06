#!/usr/bin/env bash
# scripts/custody/guards/con116_review_record_genuine_dash_live.sh
#
# Purpose : LIVE regression guard for CON-116 — `review_record_genuine.sh` used
#           bash array syntax while three of its consumers are POSIX `/bin/sh`
#           (dash) suites, so sourcing it there died with
#           `Syntax error: "(" unexpected (expecting "}")` before a single
#           assertion could run. The defect only exists when a real dash process
#           PARSES and EXECUTES the library, so this guard observes that: it
#           sources the artifact under /bin/sh and then asks the same shell
#           whether the library's functions are defined.
#
#           "It exited 0" alone would be a weak signal (an EMPTY file also exits
#           0), so G3 asserts the library's own functions are defined after the
#           load, and G1 is the control needle that proves this instrument can
#           distinguish a loadable library from an unloadable one.
#
# Usage   : con116_review_record_genuine_dash_live.sh --artifact <path>
#                                [--iterations <n>]
#           --artifact   the library under test. The CON-116 custody pair points
#                        this at the artifact the live deployment target
#                        installed, so the guard runs the DEPLOYED bytes.
#           --iterations loads of the library under dash (default 1). The custody
#                        harness supplies §11.4.50 determinism itself.
#
# Inputs  : the artifact file; /bin/sh (dash on this host); the two function names
#           the library is contracted to define (declared below as DATA).
# Outputs : one `PASS`/`FAIL` line per assertion plus a `VERDICT:` line; every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable).
# Side-effects: one mktemp station for the probe library and the run output,
#           removed on exit through `safe_rm_rf` (§11.4.287). The artifact is
#           never modified.
# Deps    : bash, /bin/sh, sha256sum, mktemp.
#
# Cross-refs: CON-116 (introduced by ef82977b, fixed by 64c338e3); the library's
#           three /bin/sh consumers under scripts/fastcycle/tests/;
#           §11.4.115(F) (machine-written verdicts), §11.4.50 (determinism),
#           §11.4.273 (control-needled instruments), §11.4.292 (reproduce live).
# Classification: universal (§11.4.17) — the function names are the artifact's
#           own DATA, declared here rather than inferred.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ARTIFACT=""
ITERATIONS=1
# The functions the library is contracted to define once it loads. DATA, not a
# guess: named in the artifact's own source and asserted here after the load.
LIB_FUNCS="rr_ledger_row rr_genuine"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --iterations)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --iterations needs a value"; exit 2; }; ITERATIONS="$1" ;;
        --iterations=*) ITERATIONS="${1#--iterations=}" ;;
        -h|--help) sed -n '2,44p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

case "$ITERATIONS" in ''|*[!0-9]*) echo "VERDICT: FAIL --iterations must be a positive integer"; exit 2 ;; esac
[ "$ITERATIONS" -ge 1 ] || { echo "VERDICT: FAIL --iterations must be >= 1"; exit 2; }
[ -n "$ARTIFACT" ] || { echo "VERDICT: FAIL --artifact is required (the guard does not guess its subject)"; exit 2; }
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -x /bin/sh ] || { echo "VERDICT: FAIL /bin/sh is absent, so the defect's shell cannot be observed"; exit 2; }

SAFE_RM="$(cd "$HERE/../../lib" && pwd)/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con116-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

got_sha="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"

# ── G0: the artifact is the bytes this run loads ──────────────────────────────
ok "G0 the artifact under observation is readable (sha256 ${got_sha:0:16})"

# ── G1 control needle (§11.4.201(7)(b)): the instrument CAN load a good library ─
# A tiny checkout-free fixture that defines the SAME function names with POSIX
# syntax. If this fails, the guard's own loading instrument is broken and any
# verdict it reports about the artifact is meaningless (§11.4.273).
PROBE_LIB="$STATION/probe-lib.sh"
printf '%s\n' '#!/bin/sh' 'rr_ledger_row() { return 0; }' 'rr_genuine() { return 0; }' >"$PROBE_LIB" || {
    echo "VERDICT: FAIL could not write the control fixture"; exit 2; }
ctl_out="$(/bin/sh -c '. "$1" && command -v rr_genuine >/dev/null 2>&1' sh "$PROBE_LIB" 2>&1)"; ctl_rc=$?
if [ "$ctl_rc" -eq 0 ]; then
    ok "G1 control: the loading instrument loads a POSIX library and sees its functions (rc 0)"
else
    bad "G1 control: the loading instrument cannot load even the POSIX control fixture, so its verdict on the artifact proves nothing" \
        "rc ${ctl_rc}: $(printf '%s' "$ctl_out" | head -2 | tr '\n' ' ')"
fi

# ── G2/G3 the reported defect: dash must PARSE and EXECUTE the library ───────
for i in $(seq 1 "$ITERATIONS"); do
    run_out="$(/bin/sh -c '. "$1"' sh "$ARTIFACT" 2>&1)"; run_rc=$?
    if [ "$run_rc" -eq 0 ]; then
        ok "G2.${i} dash sources the library without a syntax error (CON-116, rc 0)"
    else
        bad "G2.${i} dash refused to source the library (CON-116)" \
            "rc ${run_rc}: $(printf '%s' "$run_out" | head -2 | tr '\n' ' ')"
    fi
    # "rc 0" could also be produced by a library that silently defines nothing, so
    # the load must be proven by the functions being DEFINED, not by the exit code.
    missing=""
    for fn in $LIB_FUNCS; do
        /bin/sh -c '. "$1" && command -v "$2" >/dev/null 2>&1' sh "$ARTIFACT" "$fn" || missing="${missing} ${fn}"
    done
    if [ -z "$missing" ]; then
        ok "G3.${i} every contracted function is defined after the dash load (${LIB_FUNCS})"
    else
        bad "G3.${i} the library loaded but does not define:${missing}" \
            "a library that defines nothing cannot be the one the /bin/sh suites source"
    fi
done

if [ "$fail" -eq 0 ]; then
    printf 'VERDICT: PASS %d live observation(s) held on %s (sha256 %s)\n' \
        "$pass" "$ARTIFACT" "${got_sha:0:16}"
    exit 0
fi
printf 'VERDICT: FAIL %d of %d live observation(s) failed on %s\n' \
    "$fail" "$((pass + fail))" "$ARTIFACT"
exit 1
