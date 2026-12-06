#!/usr/bin/env bash
# scripts/label-sync/adapters/tests/test_pretrap_window_live.sh
#
# Purpose : LIVE regression guard for CON-020 (review 2026-11-04 F-LS5) — a USR1
#           delivered BEFORE the wrapper takes its dispositions killed it with the
#           default action (rc 138 = 128 + USR1). The defect is a real signal
#           arriving at a real process, so this guard OBSERVES that: it starts the
#           wrapper as a live child, delivers a real USR1 while the pre-trap window
#           is still open, and reads the wrapper's own exit status. Nothing here is
#           inferred from the source text.
#
#           The window is held open DETERMINISTICALLY (§11.4.50) by a stub
#           adapter_lib.sh that sleeps before returning — the wrapper sources its
#           library before installing its dispositions, so a slow library is
#           exactly the pre-trap window. The stub is a FIXTURE, never a stand-in
#           for the artifact: the artifact itself is copied byte-identically
#           (sha256 verified below) into the station the guard runs.
#
# Usage   : test_pretrap_window_live.sh [--artifact <path>] [--iterations <n>]
#           --artifact   the wrapper under test. Default: the repository's own
#                        scripts/label-sync/adapters/generic/label-agent-run.sh.
#                        The CON-020 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes, not the working tree.
#           --iterations live signal scenarios to run (default 1). The custody
#                        harness supplies §11.4.50 determinism itself by invoking
#                        this guard three times with an identical verdict.
#
# Inputs  : the artifact file; bash >= 4.
# Outputs : one `PASS`/`FAIL` line per assertion plus a `VERDICT:` line.
#           Every verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable).
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete).
# Deps    : bash, sha256sum, mktemp, sleep, kill, coreutils.
# Cross-refs: CON-020 / review 2026-11-04 F-LS5; the same scenario lives inside
#           scripts/label-sync/adapters/tests/test_adapters.sh (section `run`);
#           §11.4.115(F) (machine-written verdicts), §11.4.50 (determinism),
#           §11.4.263 (never signal pid <= 1), §11.4.292 (reproduce live first).
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path this repository declares.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ARTIFACT="${DEFAULT_ARTIFACT:-$(cd "$HERE/.." && pwd)/generic/label-agent-run.sh}"
ITERATIONS=1
PRETRAP_WINDOW_SLEEP=0.6   # how long the stub library holds the pre-trap window
SIGNAL_AT=0.2              # when the USR1 is delivered, inside that window

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --iterations)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --iterations needs a value"; exit 2; }; ITERATIONS="$1" ;;
        --iterations=*) ITERATIONS="${1#--iterations=}" ;;
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

case "$ITERATIONS" in ''|*[!0-9]*) echo "VERDICT: FAIL --iterations must be a positive integer"; exit 2 ;; esac
[ "$ITERATIONS" -ge 1 ] || { echo "VERDICT: FAIL --iterations must be >= 1"; exit 2; }
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }

# §11.4.287: the station is removed through the sanctioned helper, never a bare
# recursive delete. The library refuses every call when its own file path is not
# resolvable, which is the fail-closed behaviour we want here.
SAFE_RM="$(cd "$HERE/../../.." && pwd)/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()   { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad()  { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con020-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── the station: the artifact BYTE-IDENTICALLY, beside the window-holding stub ─
mkdir -p "${STATION}/adapters/generic" "${STATION}/adapters/lib" || {
    echo "VERDICT: FAIL could not lay out the station"; exit 2; }
DEPLOYED="${STATION}/adapters/generic/label-agent-run.sh"
cp "$ARTIFACT" "$DEPLOYED" || { echo "VERDICT: FAIL could not place the artifact"; exit 2; }
chmod +x "$DEPLOYED"
# The copy must BE the artifact, or the guard is testing something else.
want_sha="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"
got_sha="$(sha256sum "$DEPLOYED" | cut -d' ' -f1)"
if [ "$want_sha" = "$got_sha" ]; then
    ok "G0 the station holds the artifact byte-identically (sha256 ${got_sha:0:16})"
else
    bad "G0 the station copy is not the artifact" "want ${want_sha:0:16} got ${got_sha:0:16}"
fi
# The fixture: holds the pre-trap window open so the signal provably lands before
# the real dispositions exist (no timing luck in either direction).
printf '#!/usr/bin/env bash\nsleep %s\nal_init() { return 1; }\n' "$PRETRAP_WINDOW_SLEEP" \
    >"${STATION}/adapters/lib/adapter_lib.sh" || {
    echo "VERDICT: FAIL could not write the window fixture"; exit 2; }

# ── G1 control (§11.4.201(7)(b)): with no signal the same artifact runs clean ──
# Without this, a rc 0 under USR1 could be produced by an artifact that never
# starts at all — the signal test would then be measuring nothing.
ctl_out="$(bash "$DEPLOYED" --agent codex -- true 2>&1)"; ctl_rc=$?
if [ "$ctl_rc" -eq 0 ]; then
    ok "G1 control: the artifact runs the agent to completion when no signal arrives (rc 0)"
else
    bad "G1 control: the artifact fails even without a signal, so the signal test proves nothing" \
        "rc ${ctl_rc}: $(printf '%s' "$ctl_out" | head -2 | tr '\n' ' ')"
fi

# ── G2 the reported defect: a REAL USR1 while the pre-trap window is open ─────
# Pre-fix the wrapper had no USR1 disposition at all, so the default action
# terminated it: rc 138. Post-fix the disposition is taken on the first lines.
for i in $(seq 1 "$ITERATIONS"); do
    bash "$DEPLOYED" --agent codex -- true >/dev/null 2>&1 &
    wp=$!
    # §11.4.263: never signal pid <= 1.
    case "$wp" in ''|*[!0-9]*) wp=0 ;; esac
    if [ "$wp" -gt 1 ]; then
        sleep "$SIGNAL_AT"
        kill -s USR1 "$wp" 2>/dev/null || true
    fi
    wait "$wp"; rc=$?
    if [ "$rc" -eq 0 ]; then
        ok "G2.${i} a USR1 in the pre-trap window leaves the wrapper alive and exiting 0 (CON-020)"
    else
        bad "G2.${i} a USR1 in the pre-trap window killed the wrapper (CON-020)" \
            "rc ${rc} (want 0; 138 = 128+USR1, the default action)"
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
