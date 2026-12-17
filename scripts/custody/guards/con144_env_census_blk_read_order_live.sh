#!/usr/bin/env bash
# scripts/custody/guards/con144_env_census_blk_read_order_live.sh
#
# Purpose : LIVE regression guard for CON-144 — `scripts/gates/cm_release_gate_anchor_wired.sh`
#           (and its sibling `cm_pr_delivery_anchor_wired.sh`) read `$BLK` inside
#           `names_cm_gate_in_block()`, a helper DEFINED above the top-level `BLK=`
#           assignment, so the gate env census classified the read as
#           `BLK  read-before-assign` and CM-GATE-ENV-READS-ALLOWLISTED reported
#           `verdict FAIL uncovered=2` on main. The fix gave the helper the canon
#           block file as an ARGUMENT, so the census sees an ordered read.
#
#           The defect is the real census module's DECISION on a real file, so this
#           guard runs the DEPLOYED census as a real python3 process over the
#           artifact and reads its own verdict row — never a grep of the source
#           text, because the pre-fix helper reads perfectly reasonable and only the
#           census's order analysis distinguishes the two artifacts.
#
#           Observation: the artifact is installed in a station beside two needle
#           fixtures and `scripts/gates/lib/gate_env_census.py` is run on each with
#           `--root <station> <file>`. The verdict is the census's `read-before-assign`
#           row count for the artifact: ZERO passes, one or more fails with the line
#           number named. Measured polarity (2026-12-07): the pre-fix blob
#           (`git:77553d02^:scripts/gates/cm_release_gate_anchor_wired.sh`) yields
#           `BLK  read-before-assign  118`; the current file yields no row at all.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact still carries the
#                 `names_cm_gate_in_block` helper the item names, so the guard is
#                 grading the right file and not a rename that removed the helper.
#             N0  positive needle: a fixture whose function reads a variable above
#                 its assignment MUST be reported as `read-before-assign`, so a
#                 quiet artifact later is a measurement and not a dead instrument.
#             N1  golden-FALSE carrier: a fixture that assigns before it reads MUST
#                 STAY quiet, so an "arm everything" census cannot pass this guard
#                 either (§11.4.201(1)).
#             N2  determinism: the artifact observation runs twice and must agree
#                 (§11.4.50).
#
# Usage   : con144_env_census_blk_read_order_live.sh [--artifact <path>]
#           --artifact  the anchor-wired gate under test. Default: this
#                       repository's `scripts/gates/cm_release_gate_anchor_wired.sh`.
#                       The custody pair points this at the file the live deployment
#                       target installed, so the guard grades the DEPLOYED bytes.
#
# Inputs  : the artifact file; the repository's `scripts/gates/lib/gate_env_census.py`
#           instrument; python3 (3.9+), mktemp, sha256sum; scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Every
#           verdict-bearing line carries its own case id and a count — never a
#           temporary path — so three iterations are byte-identical apart from the
#           one ARTIFACT_SHA256 line, which is evidence, not verdict.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 the artifact, the census module or a prerequisite binary is unusable
#           (a PASS in that state would be a bluff, §11.4.3).
# Side-effects: one mktemp station under $TMPDIR holding the artifact copy and the
#           needles, removed on exit through `safe_rm_rf` (§11.4.287). Nothing in
#           the repository or in the deployment root is written.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-144 (the item), the subject
#           `scripts/gates/cm_release_gate_anchor_wired.sh`, its pre-fix revision
#           `77553d02^` (the commit that made the helper take the block file as an
#           argument), `scripts/gates/lib/gate_env_census.py` (the instrument) and
#           `scripts/gates/cm_gate_env_reads_allowlisted.sh` (the reporting gate),
#           `tests/gates/test_con144_blk_read_order.sh` (the item's own regression
#           test), the CON-144 reproduction evidence
#           `docs/qa/con144_reproduction_2026_11_11.txt`,
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (the live target driver and its
#           per-item DATA row), `docs/scripts/con144_env_census_blk_read_order_live.md`
#           (the §11.4.18 guide); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.226(1) (evidence class at the defect's layer),
#           §11.4.289(D) (live target identity), §11.4.292 (reproduce live first),
#           §11.4.273 / §11.4.201(6)(7) (control-needled instruments), §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter; the instrument is
#           resolved from the repository the guard belongs to (§11.4.35).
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
ARTIFACT="${REPO}/scripts/gates/cm_release_gate_anchor_wired.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }

CENSUS="${REPO}/scripts/gates/lib/gate_env_census.py"
[ -f "$CENSUS" ] || { echo "VERDICT: FAIL the gate env census module is absent: $CENSUS"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con144-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact still carries the helper the item names ────────────────
if grep -q 'names_cm_gate_in_block' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact still declares names_cm_gate_in_block, so it is the gate under test"
else
    bad "E0: the artifact declares no names_cm_gate_in_block" "refusing to grade a file that is not the CON-144 subject"
fi

# ── the observation: the DEPLOYED census, run as a real process ─────────────
# `--root` is the station the observed file lives in; the census prints one
# TAB-separated row per read it classifies: <file>\t<variable>\t<class>\t<line>.
# The class of interest is `read-before-assign` (CON-144's signature).
#
# Copy the artifact under its OWN basename so the row names the same file in the
# RED and the GREEN, and no temporary path ever reaches the verdict.
ART_NAME="$(basename "$ARTIFACT")"
cp -f "$ARTIFACT" "${STATION}/${ART_NAME}" || { echo "VERDICT: FAIL could not install the artifact into the station"; exit 2; }

census_rows() { # $1 = file to observe; prints the census rows, exits its status
    python3 -I "$CENSUS" --root "$STATION" "$1" 2>&1
}

rb_rows() { # stdin = census rows; prints how many are classed read-before-assign
    grep -cP '\tread-before-assign\t' || true
}

# N0: positive needle — a function that reads a variable above its assignment.
cat >"${STATION}/needle_read_before_assign.sh" <<'NEEDLE'
#!/bin/bash
helper() { local seen="$LATE_VAR"; printf '%s\n' "$seen"; }
LATE_VAR=assigned
helper
NEEDLE
rows="$(census_rows "${STATION}/needle_read_before_assign.sh")" || {
    echo "VERDICT: FAIL the census could not classify the positive needle"; exit 2; }
if printf '%s\n' "$rows" | grep -qP '\tread-before-assign\t'; then
    ok "N0: positive needle -- the census reports a function that reads a variable above its assignment as read-before-assign"
else
    bad "N0: the census did not report the read-before-assign needle" \
        "the instrument cannot see CON-144's class, so a quiet artifact would mean nothing (§11.4.201(6))"
fi

# N1: golden-FALSE carrier — assign first, then read: must stay quiet.
cat >"${STATION}/needle_ordered.sh" <<'NEEDLE'
#!/bin/bash
EARLY_VAR=assigned
helper() { printf '%s\n' "$EARLY_VAR"; }
helper
NEEDLE
rows="$(census_rows "${STATION}/needle_ordered.sh")" || {
    echo "VERDICT: FAIL the census could not classify the ordered needle"; exit 2; }
if [ "$(printf '%s\n' "$rows" | rb_rows)" -eq 0 ]; then
    ok "N1: golden-FALSE carrier -- an ordered read is NOT reported as read-before-assign, so the census does not arm everything"
else
    bad "N1: the census reported an ordered read as read-before-assign" "the class would be decoration (§11.4.201(1))"
fi

# A0: the defect surface — the artifact must carry no read-before-assign row.
art_rows="$(census_rows "${STATION}/${ART_NAME}")" || {
    echo "VERDICT: FAIL the census could not classify the artifact (rc ${?})"; exit 2; }
art_rb="$(printf '%s\n' "$art_rows" | rb_rows)"
if [ "$art_rb" -eq 0 ]; then
    ok "A0: the deployed census reports no read-before-assign row for ${ART_NAME} (the CON-144 defect is absent)"
else
    bad "A0: the deployed census reports ${art_rb} read-before-assign row(s) for ${ART_NAME}: $(printf '%s\n' "$art_rows" | grep -P '\tread-before-assign\t' | tr '\n' ';')" \
        "CM-GATE-ENV-READS-ALLOWLISTED fails on this file (the CON-144 defect)"
fi

# N2: determinism — the same observation twice must agree.
art_rows2="$(census_rows "${STATION}/${ART_NAME}")" || {
    bad "N2: the second artifact observation could not be completed" "a verdict that cannot be repeated is not a verdict (§11.4.50)"
    art_rows2="$art_rows"
}
art_rb2="$(printf '%s\n' "$art_rows2" | rb_rows)"
if [ "$art_rb2" -eq "$art_rb" ]; then
    ok "N2: the live observation is repeatable (${art_rb2} read-before-assign row(s) both times)"
else
    bad "N2: the live observation is not repeatable" "first ${art_rb}, second ${art_rb2}"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed gate env census classified the deployed artifact through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
