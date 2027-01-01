#!/usr/bin/env bash
# scripts/custody/guards/con450_safepath_census_summary_live.sh
#
# Purpose : LIVE regression guard for CON-450 -- the fastcycle safepath census
#           (`scripts/fastcycle/tests/check_safepath_census.py`) could never PASS:
#           b28a6afb rewrote its accepted `%`-form procfs paths into f-strings the
#           rule did not accept (six tagged operations reported as VIOLATION) and
#           transcribed `len(bad)` as `int(bad)`, so the SUMMARY line raised a
#           TypeError on every run. The fix (7464676bc) accepts a literal `/proc/`
#           prefix in the f-string spelling and restores `len(bad)`.
#
#           The defect is the census process's OWN behaviour, so the guard runs the
#           DEPLOYED census as a real python3 process over the repository's real
#           supervisor and replay script and reads its exit status, its SUMMARY row
#           and its violations count -- never a grep of the census source.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  positive needle: a supervisor fixture carrying a raw `os.listdir`
#                 MUST be reported as a VIOLATION row, so a quiet artifact later is a
#                 measurement and not a dead instrument.
#             N1  golden-FALSE carrier: a fixture line `open(f"/proc/{int(pid)}/stat")
#                 # safepath:procfs` MUST produce no VIOLATION row for that line.
#             N2  a substitution-led f-string `f"{p}/stat"` tagged procfs MUST still be
#                 a VIOLATION (the rule was not widened).
#             N3  determinism: the real-tree observation runs twice and must agree.
#
# Usage   : con450_safepath_census_summary_live.sh [--artifact <census.py>]
#           --artifact  the census under test. Default: this repository's
#                       `scripts/fastcycle/tests/check_safepath_census.py`.
# Inputs  : the artifact; the repository's `scripts/fastcycle/cycle/fc_supervisor.py`
#           and `baseline_replay.sh`; python3; scripts/lib/safe_rm.sh.
# Outputs : PASS/FAIL line per assertion and a final VERDICT: line; no temporary path.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable (a PASS there would be a bluff, §11.4.3).
# Side-effects: one mktemp station, removed on exit through `safe_rm_rf` (§11.4.287).
# Deps    : bash, python3, mktemp, sha256sum.
# Cross-refs: CON-450 (the item), `docs/qa/con450_census_fstring_fix/README.md`,
#           `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh` (the item's own test),
#           `scripts/custody/probes/live_artifact_probe.sh` / `live_items.tsv`,
#           `docs/scripts/con450_safepath_census_summary_live.md`; §11.4.115(F),
#           §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273, §11.4.287.
# Classification: universal (§11.4.17) -- the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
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
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }
SUP="${REPO}/scripts/fastcycle/cycle/fc_supervisor.py"
BR="${REPO}/scripts/fastcycle/cycle/baseline_replay.sh"
[ -f "$SUP" ] && [ -f "$BR" ] || { echo "VERDICT: FAIL the files the census reads are absent: $SUP / $BR"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con450-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

census() { # $1 = supervisor file, $2 = out file; prints the exit status
    FC_SUP_UNDER_TEST="$1" FC_BR_UNDER_TEST="$BR" python3 -I "$ARTIFACT" >"$2" 2>&1
    echo $?
}

# ── A0: the real tree ────────────────────────────────────────────────────────
rc="$(census "$SUP" "${STATION}/real1.txt")"
if [ "$rc" -eq 0 ] && grep -q '^SUMMARY .* violations=0 ' "${STATION}/real1.txt" && ! grep -q 'Traceback' "${STATION}/real1.txt"; then
    ok "A0: the census passes on the real supervisor and replay script (exit 0, SUMMARY violations=0, no traceback)"
else
    bad "A0: the census did not pass on the real tree (exit ${rc}; $(grep -c '^VIOLATION' "${STATION}/real1.txt") VIOLATION row(s); traceback: $(grep -c Traceback "${STATION}/real1.txt"))" \
        "the CON-450 defect: tagged f-string procfs rows rejected and/or SUMMARY raises TypeError"
fi

# ── A1: the f-string procfs spelling is accepted ──────────────────────────────
{ cat "$SUP"; printf '\ndef _con450_fixture(pid):\n    return open(f"/proc/{int(pid)}/stat")  # safepath:procfs\n'; } >"${STATION}/sup_ok.py"
rc="$(census "${STATION}/sup_ok.py" "${STATION}/ok.txt")"
if ! grep -q '^VIOLATION .*_con450_fixture' "${STATION}/ok.txt"; then
    ok "A1: a tagged f-string /proc/ path in the supervisor is not a violation"
else
    bad "A1: a tagged f-string /proc/ path was reported as a violation" "$(grep -m1 '^VIOLATION .*_con450_fixture' "${STATION}/ok.txt" | cut -c1-160)"
fi

# ── N0: positive needle ───────────────────────────────────────────────────────
{ cat "$SUP"; printf '\ndef _con450_raw(p):\n    import os\n    return os.listdir(p)\n'; } >"${STATION}/sup_raw.py"
census "${STATION}/sup_raw.py" "${STATION}/raw.txt" >/dev/null
if grep -q '^VIOLATION .*_con450_raw' "${STATION}/raw.txt"; then
    ok "N0: positive needle -- a raw os.listdir in the supervisor is reported as a VIOLATION"
else
    bad "N0: the census did not flag a raw os.listdir" "the instrument cannot see violations, so a quiet artifact means nothing (§11.4.201(6))"
fi

# ── N2: the rule was not widened ──────────────────────────────────────────────
{ cat "$SUP"; printf '\ndef _con450_wide(p):\n    return open(f"{p}/stat")  # safepath:procfs\n'; } >"${STATION}/sup_wide.py"
census "${STATION}/sup_wide.py" "${STATION}/wide.txt" >/dev/null
if grep -q '^VIOLATION .*_con450_wide' "${STATION}/wide.txt"; then
    ok "N2: golden-FALSE carrier -- a substitution-led f-string tagged procfs is still a VIOLATION"
else
    bad "N2: a substitution-led f-string tagged procfs was accepted" "the procfs rule is wider than a literal /proc/ prefix (§11.4.201(1))"
fi

# ── N3: determinism ───────────────────────────────────────────────────────────
census "$SUP" "${STATION}/real2.txt" >/dev/null
first_sum="$(grep -m1 '^SUMMARY' "${STATION}/real1.txt" | cut -c1-200)"
second_sum="$(grep -m1 '^SUMMARY' "${STATION}/real2.txt" | cut -c1-200)"
if [ -n "$first_sum" ] && [ "$first_sum" = "$second_sum" ]; then
    ok "N3: the real-tree observation is repeatable (identical SUMMARY twice)"
elif [ -z "$first_sum" ] && [ -z "$second_sum" ] && cmp -s "${STATION}/real1.txt" "${STATION}/real2.txt"; then
    ok "N3: the real-tree observation is repeatable (identical output twice, no SUMMARY either time)"
else
    bad "N3: the real-tree observation is not repeatable" "first=[${first_sum}] second=[${second_sum}]"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed safepath census ran as a real python3 process over the real tree)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
