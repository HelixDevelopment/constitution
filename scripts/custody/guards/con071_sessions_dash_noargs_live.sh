#!/usr/bin/env bash
# scripts/custody/guards/con071_sessions_dash_noargs_live.sh
#
# Purpose : LIVE regression guard for CON-071 — `multitrack_sessions.sh` dispatched
#           its command with `shift 2>/dev/null || true`. On dash (the artifact's
#           own `#!/bin/sh`) `shift` is a POSIX SPECIAL BUILTIN: on an empty
#           argument list its error is FATAL and `|| true` never runs, so the
#           no-argument call died before reaching `usage()` and printed NOTHING at
#           all — no usage, no error, no exit hint.
#
#           The defect only exists when the shell actually EXECUTES the file, so
#           this guard observes execution: it runs the artifact through its own
#           shebang with no arguments and reads what the process wrote. Nothing is
#           inferred from the source text.
#
# Usage   : con071_sessions_dash_noargs_live.sh --artifact <path>
#                                [--iterations <n>]
#           --artifact   the script under test. The CON-071 custody pair points
#                        this at the artifact the live deployment target
#                        installed, so the guard runs the DEPLOYED bytes.
#           --iterations live runs of the no-argument call (default 1). The
#                        custody harness supplies §11.4.50 determinism itself.
#
# Inputs  : the artifact file and the shell its shebang names (/bin/sh here).
# Outputs : one `PASS`/`FAIL` line per assertion plus a `VERDICT:` line; every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable).
# Side-effects: one mktemp station for the run's environment, removed on exit
#           through `safe_rm_rf` (§11.4.287). The artifact is never modified.
# Deps    : bash, sha256sum, mktemp, timeout, grep.
#
# Cross-refs: CON-071; the CON-071 comment block inside the artifact itself;
#           §11.4.115(F) (machine-written verdicts), §11.4.50 (determinism),
#           §11.4.273 (an empty result needs a control needle — G2's needle is
#           G1), §11.4.292 (reproduce live first).
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path this repository declares.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ARTIFACT=""
ITERATIONS=1

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --iterations)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --iterations needs a value"; exit 2; }; ITERATIONS="$1" ;;
        --iterations=*) ITERATIONS="${1#--iterations=}" ;;
        -h|--help) sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

case "$ITERATIONS" in ''|*[!0-9]*) echo "VERDICT: FAIL --iterations must be a positive integer"; exit 2 ;; esac
[ "$ITERATIONS" -ge 1 ] || { echo "VERDICT: FAIL --iterations must be >= 1"; exit 2; }
[ -n "$ARTIFACT" ] || { echo "VERDICT: FAIL --artifact is required (the guard does not guess its subject)"; exit 2; }
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }

SAFE_RM="$(cd "$HERE/../../lib" && pwd)/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con071-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

got_sha="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"

# ── G0: the artifact is the runnable bytes this run observes ──────────────────
if [ -x "$ARTIFACT" ]; then
    ok "G0 the artifact under observation is executable (sha256 ${got_sha:0:16})"
else
    bad "G0 the artifact is not executable, so running it through its shebang would prove nothing" "$ARTIFACT"
fi

# ── G1 control needle (§11.4.201(7)(b)): WITH an argument it prints usage ─────
# Two things are proven here: the artifact starts at all under its own shebang,
# and the "usage:" matcher used by G2 can SEE a usage line when one is printed.
# Without it, G2's empty output could be the matcher's blindness rather than the
# defect (§11.4.273).
ctl_out="$(cd "$STATION" && timeout 60 "$ARTIFACT" --help 2>&1)"; ctl_rc=$?
if [ "$ctl_rc" -eq 0 ] && printf '%s' "$ctl_out" | grep -q '^usage:'; then
    ok "G1 control: the artifact starts under its shebang and prints a usage line when asked (rc 0)"
else
    bad "G1 control: the artifact does not start or prints no usage line even with --help, so the no-argument test proves nothing" \
        "rc ${ctl_rc}: $(printf '%s' "$ctl_out" | head -2 | tr '\n' ' ')"
fi

# ── G2 the reported defect: the no-argument call must print the usage text ────
# The empty result is the symptom, so the assertion is on the PRESENCE of the
# usage line, not on the exit status (pre-fix and post-fix both exit 2).
for i in $(seq 1 "$ITERATIONS"); do
    run_out="$(cd "$STATION" && timeout 60 "$ARTIFACT" 2>&1)"; run_rc=$?
    bytes=${#run_out}
    if printf '%s' "$run_out" | grep -q '^usage:'; then
        ok "G2.${i} the no-argument call prints the usage text instead of dying on a bare shift (CON-071, rc ${run_rc}, ${bytes} bytes)"
    else
        bad "G2.${i} the no-argument call printed no usage text (CON-071)" \
            "rc ${run_rc}, ${bytes} bytes: $(printf '%s' "$run_out" | head -2 | tr '\n' ' ')"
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
