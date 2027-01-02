#!/usr/bin/env bash
# scripts/custody/guards/con673_gate_env_reads_routed_live.sh
#
# Purpose : LIVE regression guard for CON-673 — route the verdict-steering ambient
#           environment reads of the verdict-bearing gates through `cm_gate_env_set`
#           (the gate CM-GATE-ENV-READS-ALLOWLISTED was BLIND 2026-12-05..07 and
#           reported `VERDICT: FAIL uncovered=136`). The fix (0c27ed16a) routed 136
#           reads; this guard grades ONE of the gates it routed, `cm_closure.sh`,
#           whose seven CM_CLOSURE_* reads were `ambient` before the fix.
#
#           The defect is the REAL gate's verdict on a REAL file, so this guard runs
#           `scripts/gates/cm_gate_env_reads_allowlisted.sh` as a real bash process with
#           `--root <station>`, the station holding the artifact as
#           `scripts/gates/cm_closure.sh` plus the repository's `scripts/lib` (the
#           sourced closure) and an allowlist holding ONLY the rows that govern the
#           sourced library `scripts/lib/gate_env_override.sh`. Nothing about
#           cm_closure.sh is allowlisted, so the verdict is decided by whether its reads
#           are routed through the sanctioned path. Never a grep of the source text: a
#           routed and an unrouted read look alike and only the census tells them apart.
#           Measured polarity (2026-12-07 worktree measurement): the blob
#           `git:0c27ed16a^:scripts/gates/cm_closure.sh` yields
#           `VERDICT: FAIL ... guarded=0 ... uncovered=7`; the blob at 0c27ed16a and at
#           HEAD yields `VERDICT: PASS ... guarded=7 ... uncovered=0 ... needle=ok`.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact still names CM_CLOSURE_ROOT.
#             N0  positive needle: a station holding a gate with a plain ambient read is
#                 reported FAIL with uncovered=1, so a PASS later is a measurement and
#                 not a blind gate (the very failure CON-673 names).
#             N1  golden-FALSE carrier: a station holding a gate whose read is routed
#                 through cm_gate_env_set is reported PASS, so an arm-everything gate
#                 cannot pass this guard either.
#             N2  determinism: the artifact observation runs twice and must agree (§11.4.50).
#           Two assertions carry the item: the verdict is PASS with uncovered=0, AND the
#           reads are still there and routed (guarded greater than 0) so deleting the
#           reads cannot satisfy the first assertion vacuously.
#
# Usage   : con673_gate_env_reads_routed_live.sh [--artifact <path>]
#           --artifact  the gate under test. Default: this repository's
#                       `scripts/gates/cm_closure.sh`. The custody pair points this at the
#                       file the live deployment target installed.
#
# Inputs  : the artifact file; the repository's `scripts/gates/cm_gate_env_reads_allowlisted.sh`,
#           `scripts/gates/lib/gate_env_census.py`, `scripts/lib`, `config/gate_env_allowlist.tsv`;
#           bash, python3 (3.9+), mktemp, sha256sum, scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Lines carry case
#           ids and counts only — never a temporary path — so three iterations are
#           byte-identical apart from the ARTIFACT_SHA256 line, which is evidence.
# Exit    : 0 every observation passed | 1 an observation failed |
#           2 the artifact or a prerequisite is unusable (a PASS there would be a bluff).
# Side-effects: one mktemp station under $TMPDIR, removed on exit through `safe_rm_rf`
#           (§11.4.287). Nothing in the repository or the deployment root is written.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-673 (the item), CON-631 / CON-144 (sibling census guards),
#           `scripts/gates/cm_closure.sh` (subject), its pre-fix revision `0c27ed16a^`,
#           `scripts/gates/cm_gate_env_reads_allowlisted.sh` (the reporting gate),
#           `scripts/lib/gate_env_override.sh` (the sanctioned read path),
#           `docs/qa/custody/CON-env-reads-blind-backlog/` (the item's evidence),
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (live target driver and row),
#           `docs/scripts/con673_gate_env_reads_routed_live.md` (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273,
#           §11.4.201(6)-(8), §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied line:
# $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel` of this guard,
# then the guard's own relative fallback. See guard_paths.sh.
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/gates/cm_closure.sh"
ITEM="673"
SUBJECT_VAR="CM_CLOSURE_ROOT"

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
for b in python3 bash sha256sum mktemp; do
    command -v "$b" >/dev/null 2>&1 || { echo "VERDICT: FAIL $b is missing"; exit 2; }
done
GATE="${REPO}/scripts/gates/cm_gate_env_reads_allowlisted.sh"
ALLOW="${REPO}/config/gate_env_allowlist.tsv"
[ -f "$GATE" ] && [ -f "$ALLOW" ] && [ -d "${REPO}/scripts/lib" ] || { echo "VERDICT: FAIL the env-read gate, its allowlist or scripts/lib is absent"; exit 2; }
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con673-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

if grep -qF "$SUBJECT_VAR" "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact still names ${SUBJECT_VAR}, so it is the gate under test"
else
    bad "E0: the artifact does not name ${SUBJECT_VAR}" "refusing to grade a file that is not the CON-673 subject"
fi

# The allowlist the station uses: comments plus ONLY the rows governing the sourced
# library; nothing about the artifact is allowlisted, so its reads must be routed.
station_allow="${STATION}/allow.tsv"
grep -E '^(#|scripts/lib/gate_env_override\.sh[[:space:]])' "$ALLOW" >"$station_allow" || { echo "VERDICT: FAIL could not derive the station allowlist"; exit 2; }

mkroot() { # $1 = root dir name; installs scripts/lib
    mkdir -p "${STATION}/$1/scripts/gates" "${STATION}/$1/scripts/lib" || return 1
    cp -r "${REPO}/scripts/lib/." "${STATION}/$1/scripts/lib/" || return 1
}
gate_verdict() { # $1 = root dir name; prints the VERDICT line
    ( cd / && nice -n 15 bash "$GATE" --root "${STATION}/$1" --allowlist "$station_allow" 2>/dev/null ) | grep '^VERDICT:' | tail -1
}

# N0: positive needle -- a gate with a plain ambient read must make the gate FAIL.
mkroot needle_amb || { echo "VERDICT: FAIL could not build the ambient needle station"; exit 2; }
cat >"${STATION}/needle_amb/scripts/gates/cm_needle_amb.sh" <<'NEEDLE'
#!/usr/bin/env bash
printf '%s\n' "${AMB_NEEDLE_VAR:-}"
NEEDLE
v0="$(gate_verdict needle_amb)"
case "$v0" in
    *"VERDICT: FAIL"*"uncovered=1 "*) ok "N0: positive needle -- a plain ambient read in a gate makes the env-read gate FAIL with uncovered=1" ;;
    *) bad "N0: the env-read gate did not flag the ambient needle ('$(printf '%s' "$v0" | cut -c1-120)')" "the gate would be blind to the class the item names (§11.4.201(6))" ;;
esac

# N1: golden-FALSE carrier -- a read routed through cm_gate_env_set must PASS.
mkroot needle_ok || { echo "VERDICT: FAIL could not build the routed needle station"; exit 2; }
cat >"${STATION}/needle_ok/scripts/gates/cm_needle_ok.sh" <<'NEEDLE'
#!/usr/bin/env bash
HERE="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$HERE/../lib/gate_env_override.sh"
cm_gate_env_set resolved OK_NEEDLE_VAR "$HERE" path
printf '%s\n' "$resolved"
NEEDLE
v1="$(gate_verdict needle_ok)"
case "$v1" in
    *"VERDICT: PASS"*"uncovered=0 "*) ok "N1: golden-FALSE carrier -- a read routed through cm_gate_env_set keeps the env-read gate at PASS" ;;
    *) bad "N1: the env-read gate did not pass a routed read ('$(printf '%s' "$v1" | cut -c1-120)')" "an arm-everything gate would pass the guard wrongly (§11.4.201(1))" ;;
esac

# The artifact: installed as scripts/gates/cm_closure.sh in its own station.
mkroot art || { echo "VERDICT: FAIL could not build the artifact station"; exit 2; }
cp -f "$ARTIFACT" "${STATION}/art/scripts/gates/cm_closure.sh" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
va="$(gate_verdict art)"
unc="$(printf '%s' "$va" | sed -n 's/.*uncovered=\([0-9][0-9]*\).*/\1/p')"
grd="$(printf '%s' "$va" | sed -n 's/.* guarded=\([0-9][0-9]*\).*/\1/p')"
if [ -n "$unc" ] && [ "$unc" = "0" ] && case "$va" in *"VERDICT: PASS"*"needle=ok"*) true ;; *) false ;; esac; then
    ok "A0: the env-read gate reports PASS with uncovered=0 and a live control needle for cm_closure.sh (the CON-673 defect is absent)"
else
    bad "A0: the env-read gate reports '$(printf '%s' "$va" | cut -c1-160)' for cm_closure.sh" "an ambient verdict-steering read is not routed through cm_gate_env_set (the CON-673 defect)"
fi
if [ -n "$grd" ] && [ "$grd" -gt 0 ] 2>/dev/null; then
    ok "A1: the artifact's reads still exist and are routed (guarded count is positive), so A0 is not satisfied by deleting them"
else
    bad "A1: the guarded count is '${grd:-none}'" "deleting the reads would satisfy A0 vacuously and lose the override seam"
fi

va2="$(gate_verdict art)"
if [ "$va2" = "$va" ]; then
    ok "N2: the live observation is repeatable (identical verdict both times)"
else
    bad "N2: the live observation is not repeatable" "the two runs disagreed (§11.4.50)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed env-read gate judged the deployed gate through a real bash process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
