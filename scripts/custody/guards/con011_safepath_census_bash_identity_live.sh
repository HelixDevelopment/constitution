#!/usr/bin/env bash
# scripts/custody/guards/con011_safepath_census_bash_identity_live.sh
#
# Purpose : LIVE regression guard for CON-011 — the Safepath census
#           (`scripts/fastcycle/tests/check_safepath_census.py`) exempted the
#           caller-side re-exec line `"$BASH" "${BASH_SOURCE[0]}" "$@"` (the
#           ATM-1220 `env --block-signal` re-exec) while TRUSTING `$BASH` as the
#           interpreter identity. A script that assigns, unsets or rebinds BASH
#           before that line therefore ran an arbitrary binary through an
#           EXEMPT row the census reported as sound.
#
#           The defect is a property of the census as a RUNNING PROGRAM on a REAL
#           input (a shell file), not of its source text: the pre-fix and the
#           post-fix census are both plausible Python and only an executed census
#           over a real program tells them apart. The guard therefore EXECUTES
#           the deployed artifact with python3 and reads the ROWS it emits.
#
#           Observation (P1), the load-bearing assertion:
#             over a fixture that assigns `BASH=/bin/false` and then re-execs
#             through `"$BASH"`, the deployed census emits a VIOLATION row naming
#             the BASH identity. Pre-fix (measured on `d717fc6c^`) it emits no
#             such row at all.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             C1 accept-direction needle: the SAME fixture WITHOUT the BASH
#                assignment emits NO BASH-identity row — so P1's row is caused by
#                the assignment, not by the fixture's shape.
#             C2 instrument needle: the clean fixture DOES carry the EXEMPT row
#                for the `"$BASH"` re-exec — so the census really censused this
#                file, and P1 is not a silent zero (§11.4.201(6)).
#             C3 determinism (§11.4.50): the P1 run is repeated and must emit a
#                byte-identical row set.
#
#           Verdict source: the census's ROWS, never its exit status — on this
#           host HEAD's census also raises in its own SUMMARY line (a separate,
#           reported defect), so depending on the status would make the guard
#           measure that crash instead of CON-011.
#
# Usage   : con011_safepath_census_bash_identity_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes. The census's
#           other input (the Python supervisor it censuses) is resolved from the
#           same deployed tree and passed explicitly with `--sup`.
#
# Inputs  : the artifact file; python3, sha256sum, mktemp, timeout;
#           scripts/lib/safe_rm.sh (§11.4.287).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact, supervisor or helper absent,
#           python3 missing): a PASS there would be a bluff (§11.4.3).
# Side-effects: one mktemp station under $TMPDIR holding the two fixture shell
#           files; removed on exit through `safe_rm_rf` (§11.4.287). The
#           artifact is never written.
# Deps    : bash, python3, sha256sum, mktemp, timeout.
# Cross-refs: CON-011 (fixed in d717fc6c, so `d717fc6c^` is the artifact this
#           guard never passed); scripts/fastcycle/tests/check_safepath_census.py
#           (SH_EXEMPT + the BASH-identity proof); the ATM-1220 follow-up batch
#           (CON-009, CON-013); scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.226, §11.4.289(D),
#           §11.4.292, §11.4.273, §11.4.201(1)/(6)/(7)(b), §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/fastcycle/tests/check_safepath_census.py"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,62p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in python3 sha256sum mktemp timeout; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "VERDICT: FAIL ${bin} is missing, so the census cannot be executed"; exit 2; }
done
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

# The Python supervisor the census must also read, resolved from the deployed
# tree that holds the artifact (the live target mirrors it beside the guard).
ART_DIR="$(cd "$(dirname "$ARTIFACT")" && pwd)"
SUP="${ART_DIR}/../cycle/fc_supervisor.py"
if [ ! -f "$SUP" ]; then
    echo "VERDICT: FAIL the census's Python supervisor is absent beside the deployed artifact: $SUP"
    exit 2
fi

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con011-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The defective shape: the census EXEMPTS the re-exec line, so the census is only
# sound if it also refuses every script-side change of the identity it trusts.
DIRTY="${STATION}/dirty.sh"
cat >"$DIRTY" <<'DIRTY_FIX'
#!/usr/bin/env bash
set -uo pipefail
helper() { printf '%s\n' "$1"; }
helper ok
BASH=/bin/false
"$BASH" "${BASH_SOURCE[0]}" "$@"
DIRTY_FIX
# The clean control: the same file with the BASH assignment removed.
CLEAN="${STATION}/clean.sh"
cat >"$CLEAN" <<'CLEAN_FIX'
#!/usr/bin/env bash
set -uo pipefail
helper() { printf '%s\n' "$1"; }
helper ok
"$BASH" "${BASH_SOURCE[0]}" "$@"
CLEAN_FIX
[ -s "$DIRTY" ] && [ -s "$CLEAN" ] || { echo "VERDICT: FAIL could not write the fixtures"; exit 2; }

census() { timeout 180 python3 -I "$ARTIFACT" --sup "$SUP" --br "$1" 2>&1; }

R1="$(census "$DIRTY")"
if [ -z "$R1" ]; then
    echo "VERDICT: FAIL the deployed census emitted nothing at all; a zero-row census is BLIND, not clean (§11.4.201(6))"
    exit 1
fi

# ── P1: a script-side BASH assignment is a VIOLATION ───────────────────────
if printf '%s\n' "$R1" | grep -qE '^VIOLATION .*BASH identity'; then
    ok "P1 the deployed census refuses a script-side BASH assignment (SH_EXEMPT's identity is proved)"
else
    bad "P1 the deployed census did NOT refuse a script-side BASH assignment" "the re-exec exemption trusts a value the script chose (CON-011)"
fi

# ── C2: the census really censused the fixture (instrument needle) ─────────
if printf '%s\n' "$R1" | grep -qE '^EXEMPT .*"\$BASH"'; then
    ok "C2 needle: the censused file carries the EXEMPT re-exec row (the file WAS censused)"
else
    bad "C2 needle: no EXEMPT row for the re-exec line" "the census did not reach this file, so P1 proves nothing"
fi

# ── C1: without the assignment there is no BASH-identity row ───────────────
RC="$(census "$CLEAN")"
if printf '%s\n' "$RC" | grep -qE '^VIOLATION .*BASH identity'; then
    bad "C1 accept-direction needle: the clean fixture (no BASH assignment) ALSO reports a BASH-identity violation" "the row is not caused by the assignment"
else
    ok "C1 accept-direction needle: the clean fixture reports no BASH-identity violation"
fi

# ── C3: determinism (§11.4.50) ────────────────────────────────────────────
R2="$(census "$DIRTY")"
H1="$(printf '%s' "$R1" | sha256sum | cut -d' ' -f1)"
H2="$(printf '%s' "$R2" | sha256sum | cut -d' ' -f1)"
if [ "$H1" = "$H2" ]; then
    ok "C3 determinism: two runs produced an identical row set (${H1:0:12})"
else
    bad "C3 determinism: two runs differ" "${H1:0:12} vs ${H2:0:12}"
fi

echo "SUMMARY pass=${pass} fail=${fail} artifact_sha256=$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"; exit 1
