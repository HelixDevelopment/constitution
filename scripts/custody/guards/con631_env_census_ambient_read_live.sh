#!/usr/bin/env bash
# scripts/custody/guards/con631_env_census_ambient_read_live.sh
#
# Purpose : LIVE regression guard for CON-631 — `scripts/gates/cm_issues_sync_pipeline_proof.sh`
#           read `DOCS_CHAIN_BIN` as a plain ambient environment variable (line 17),
#           so the gate env census classified the read `ambient`, the read was not
#           routed through the sanctioned `cm_gate_env_set` path, and
#           CM-GATE-ENV-READS-ALLOWLISTED reported `verdict FAIL uncovered=2`. The
#           fix routed the read through `cm_gate_env_set … path` (line 23), which the
#           census classifies `guarded`.
#
#           The defect is the real census module's DECISION on a real file, so this
#           guard runs the DEPLOYED census as a real python3 process over the
#           artifact and reads its own verdict rows — never a grep of the source
#           text, because the pre-fix script looks like an ordinary environment read
#           and only the census's classification distinguishes the two artifacts.
#
#           Observation: the artifact is installed in a station beside three needle
#           fixtures and `scripts/gates/lib/gate_env_census.py` is run on each with
#           `--root <station> <file>`. Two assertions carry the item: the artifact
#           must emit NO row classed `ambient`, AND the `DOCS_CHAIN_BIN` read the
#           item names must still exist and be classed `guarded` (a fix that simply
#           deleted the read would otherwise pass the first assertion vacuously).
#           Measured polarity (2026-12-07): the pre-fix blob
#           (`git:e324a532^:scripts/gates/cm_issues_sync_pipeline_proof.sh`) yields
#           `DOCS_CHAIN_BIN  ambient  17`; the current file yields
#           `DOCS_CHAIN_BIN  guarded  23`.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact still declares DOCS_CHAIN_BIN, so the
#                 guard is grading the file the item names.
#             N0  positive needle: a fixture with a plain environment read MUST be
#                 reported `ambient`, so a quiet artifact later is a measurement and
#                 not a dead instrument.
#             N1  class needle: a fixture that routes its read through
#                 `cm_gate_env_set` MUST be reported `guarded`, so the `guarded`
#                 verdict A1 requires is a reachable class and not a guess.
#             N2  golden-FALSE carrier: a fixture that assigns before it reads MUST
#                 stay quiet, so an "arm everything" census cannot pass this guard
#                 either (§11.4.201(1)).
#             N3  determinism: the artifact observation runs twice and must agree
#                 (§11.4.50).
#
# Usage   : con631_env_census_ambient_read_live.sh [--artifact <path>]
#           --artifact  the gate under test. Default: this repository's
#                       `scripts/gates/cm_issues_sync_pipeline_proof.sh`. The custody
#                       pair points this at the file the live deployment target
#                       installed, so the guard grades the DEPLOYED bytes.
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
# Cross-refs: CON-631 (the item; the residual env reads left after CON-121),
#           CON-121 (the sibling census item), the subject
#           `scripts/gates/cm_issues_sync_pipeline_proof.sh`, its pre-fix revision
#           `e324a532^` (the commit that routed the read through cm_gate_env_set),
#           `scripts/gates/lib/gate_env_census.py` (the instrument),
#           `scripts/gates/cm_gate_env_reads_allowlisted.sh` (the reporting gate),
#           `scripts/lib/gate_env_override.sh` (the sanctioned read path), the
#           CON-631 evidence `docs/qa/env-read-census-2026-12-03/VERIFICATION.md`,
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (the live target driver and its
#           per-item DATA row), `docs/scripts/con631_env_census_ambient_read_live.md`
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
ARTIFACT="${REPO}/scripts/gates/cm_issues_sync_pipeline_proof.sh"

# The variable whose classification IS the item. Consumer DATA, named once.
SUBJECT_VAR="DOCS_CHAIN_BIN"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,85p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con631-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact still names the variable the item is about ─────────────
if grep -qF "$SUBJECT_VAR" "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact still names ${SUBJECT_VAR}, so it is the gate under test"
else
    bad "E0: the artifact does not name ${SUBJECT_VAR}" "refusing to grade a file that is not the CON-631 subject"
fi

# ── the observation: the DEPLOYED census, run as a real process ─────────────
# The census prints one TAB-separated row per read it classifies:
# <file>\t<variable>\t<class>\t<line>, with <class> in {ambient, guarded, ...}.
ART_NAME="$(basename "$ARTIFACT")"
cp -f "$ARTIFACT" "${STATION}/${ART_NAME}" || { echo "VERDICT: FAIL could not install the artifact into the station"; exit 2; }

census_rows() { # $1 = file to observe; prints the census rows
    python3 -I "$CENSUS" --root "$STATION" "$1" 2>&1
}

# N0: positive needle — a plain environment read is `ambient`.
cat >"${STATION}/needle_ambient.sh" <<'NEEDLE'
#!/bin/bash
printf '%s\n' "${AMB_NEEDLE_VAR:-}"
NEEDLE
rows="$(census_rows "${STATION}/needle_ambient.sh")" || {
    echo "VERDICT: FAIL the census could not classify the ambient needle"; exit 2; }
if printf '%s\n' "$rows" | grep -qP '\tAMB_NEEDLE_VAR\tambient\t'; then
    ok "N0: positive needle -- a plain environment read is classified ambient"
else
    bad "N0: the census did not classify the ambient needle as ambient" \
        "the instrument cannot see the class the item is about (§11.4.201(6))"
fi

# N1: class needle — a read routed through cm_gate_env_set is `guarded`.
cat >"${STATION}/needle_guarded.sh" <<'NEEDLE'
#!/bin/bash
cm_gate_env_set() { printf -v "$1" '%s' "$3"; }
cm_gate_env_set resolved SUBJ_NEEDLE_VAR "$(command -v true 2>/dev/null || true)" path
printf '%s\n' "$resolved"
NEEDLE
rows="$(census_rows "${STATION}/needle_guarded.sh")" || {
    echo "VERDICT: FAIL the census could not classify the guarded needle"; exit 2; }
if printf '%s\n' "$rows" | grep -qP '\tSUBJ_NEEDLE_VAR\tguarded\t'; then
    ok "N1: class needle -- a read routed through cm_gate_env_set is classified guarded, so the fix's class is reachable"
else
    bad "N1: the census did not classify a routed read as guarded" \
        "the class A1 requires could not be produced by any artifact"
fi

# N2: golden-FALSE carrier — assign first, then read: must stay quiet.
cat >"${STATION}/needle_ordered.sh" <<'NEEDLE'
#!/bin/bash
ORDERED_VAR="a literal"
printf '%s\n' "$ORDERED_VAR"
NEEDLE
rows="$(census_rows "${STATION}/needle_ordered.sh")" || {
    echo "VERDICT: FAIL the census could not classify the ordered needle"; exit 2; }
if [ -z "$(printf '%s\n' "$rows" | grep -P '\tORDERED_VAR\t')" ]; then
    ok "N2: golden-FALSE carrier -- a literal assignment then read is not reported, so the census does not arm everything"
else
    bad "N2: the census reported a literal assignment-then-read" "the classes would be decoration (§11.4.201(1))"
fi

# A0: the defect surface — the artifact must carry no `ambient` row at all.
art_rows="$(census_rows "${STATION}/${ART_NAME}")" || {
    echo "VERDICT: FAIL the census could not classify the artifact"; exit 2; }
ambient_rows="$(printf '%s\n' "$art_rows" | grep -P '\tambient\t' || true)"
if [ -z "$ambient_rows" ]; then
    ok "A0: the deployed census reports no ambient read for ${ART_NAME} (the CON-631 defect is absent)"
else
    bad "A0: the deployed census reports ambient read(s) for ${ART_NAME}: $(printf '%s\n' "$ambient_rows" | tr '\n' ';')" \
        "CM-GATE-ENV-READS-ALLOWLISTED reports them as uncovered (the CON-631 defect)"
fi

# A1: the read the item names must still exist AND be guarded (not deleted).
guarded_subject="$(printf '%s\n' "$art_rows" | grep -P "\t${SUBJECT_VAR}\tguarded\t" || true)"
if [ -n "$guarded_subject" ]; then
    ok "A1: ${SUBJECT_VAR} is still read in the artifact and is classified guarded: $(printf '%s' "$guarded_subject" | tr '\n' ';')"
else
    subject_any="$(printf '%s\n' "$art_rows" | grep -P "\t${SUBJECT_VAR}\t" || true)"
    if [ -z "$subject_any" ]; then
        bad "A1: the artifact no longer reads ${SUBJECT_VAR} at all" \
            "deleting the read would satisfy A0 vacuously and lose the docs_chain doctor step"
    else
        bad "A1: ${SUBJECT_VAR} is read but not classified guarded: $(printf '%s' "$subject_any" | tr '\n' ';')" \
            "the read is not routed through the sanctioned cm_gate_env_set path"
    fi
fi

# N3: determinism — the same observation twice must agree.
art_rows2="$(census_rows "${STATION}/${ART_NAME}")" || {
    bad "N3: the second artifact observation could not be completed" "a verdict that cannot be repeated is not a verdict (§11.4.50)"
    art_rows2="$art_rows"
}
if [ "$art_rows2" = "$art_rows" ]; then
    ok "N3: the live observation is repeatable (identical census rows both times)"
else
    bad "N3: the live observation is not repeatable" "the two runs classified the artifact differently"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed gate env census classified the deployed artifact through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
