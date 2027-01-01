#!/usr/bin/env bash
# scripts/custody/guards/con653_git_env_census_member_live.sh
#
# Purpose : LIVE regression guard for CON-653 — the git-env census
#           (`scripts/validation/git_env_class_census.py`) did not PASS on main: files that
#           run git carried no file-level scrub of the 14 repository-locating git variables
#           (171 measured at first, 18 at the last re-measure), so under an ambient GIT_DIR
#           or GIT_INDEX_FILE they could write into a foreign repository. The last closing
#           commit (5996ae61e) scrubbed the real git users one by one; one of them is
#           `scripts/release/lib/evidence_census.py`, which this guard grades.
#
#           The defect is the REAL census module's DECISION on a real file, so the guard
#           runs the DEPLOYED census as a real python3 process over a one-file closed
#           world that holds the artifact, and reads the census's own row for it. It never
#           greps for the scrub line: whether a scrub is EFFECTIVE (right form, right
#           position, the canonical list word for word) is exactly what the census judges.
#
#           Observation: a station is a git repository that holds the artifact at its
#           repository path, the repository's real `scripts/lib/constitution_layout.sh`
#           (the canonical list) and an EMPTY exemption list, so the only way the artifact
#           passes is its own file-level scrub. `git_env_class_census.py --root <station>
#           --tsv` prints one `STATUS<TAB>lang<TAB>file<TAB>line<TAB>detail` row per
#           member. Measured polarity (2026-12-22): the pre-fix blob
#           (`git:5996ae61e^:scripts/release/lib/evidence_census.py`) is `UNSCRUBBED`; the
#           current file is `HERMETIC`.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact is the evidence census (it names git, so it
#                 is a member of the class the census judges).
#             N0  positive needle: a second file that runs git with no scrub MUST be
#                 reported `UNSCRUBBED` in the same station, so a quiet artifact is a
#                 measurement and not a dead census.
#             N1  class needle: a second file that carries the canonical scrub MUST be
#                 reported `HERMETIC`, so the verdict A0 requires is a reachable class.
#             N2  determinism: the artifact observation runs twice and must agree
#                 (§11.4.50).
#
# Usage   : con653_git_env_census_member_live.sh [--artifact <path>]
#           --artifact  the file under test. Default: this repository's
#                       `scripts/release/lib/evidence_census.py`. The custody pair points
#                       this at the file the live deployment target installed, so the guard
#                       grades the DEPLOYED bytes.
#
# Inputs  : the artifact; the repository's `scripts/validation/git_env_class_census.py`
#           (the instrument) and `scripts/lib/constitution_layout.sh` (the canonical list);
#           python3 (3.9+), git, mktemp, sha256sum; scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Verdict-bearing
#           lines carry a case id and a fixed word, never a temporary path, so three
#           iterations are byte-identical apart from the one ARTIFACT_SHA256 line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 the artifact, the census or a prerequisite is unusable (a PASS there would be
#           a bluff, §11.4.3).
# Side-effects: one mktemp station under $TMPDIR (a throwaway git repository), removed on
#           exit through `safe_rm_rf` (§11.4.287). The real repository is never written.
# Deps    : bash, python3 (3.9+), git, mktemp, sha256sum.
# Cross-refs: CON-653 (the item), CON-402 (the class it closes), the subject
#           `scripts/release/lib/evidence_census.py`, its pre-fix revision `5996ae61e^`,
#           `scripts/validation/git_env_class_census.py` (the instrument),
#           `config/git_env_class_exemptions.tsv`, `tests/test_git_env_class.sh`,
#           `docs/qa/gitenv_census_drift_2026_12_06/README.md` (the reproduction),
#           `scripts/custody/probes/live_artifact_probe.sh` and `live_items.tsv`,
#           `docs/scripts/con653_git_env_census_member_live.md` (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273,
#           §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only repository-specific
#           value and it is a parameter (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/release/lib/evidence_census.py"
ART_REL="scripts/release/lib/evidence_census.py"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in python3 git sha256sum mktemp; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

CENSUS="${REPO}/scripts/validation/git_env_class_census.py"
LAYOUT="${REPO}/scripts/lib/constitution_layout.sh"
[ -f "$CENSUS" ] || { echo "VERDICT: FAIL the git-env census is absent: $CENSUS"; exit 2; }
[ -f "$LAYOUT" ] || { echo "VERDICT: FAIL the canonical scrub list is absent: $LAYOUT"; exit 2; }
CANON="$(sed -n 's/^CL_GIT_SCRUB_VARS="\([^"]*\)".*/\1/p' "$LAYOUT" | head -n 1)"
[ -n "$CANON" ] || { echo "VERDICT: FAIL no CL_GIT_SCRUB_VARS list in $LAYOUT"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con653-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact names git, so it is a member of the class ───────────────
if grep -qiE '(^|[^A-Za-z])git' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact names git, so it is a member of the class the census judges"
else
    bad "E0: the artifact never names git" "refusing to grade a file that is not a member of the CON-653 class"
fi

# ── the station: a closed world of exactly the artifact plus two needles ─────
mkdir -p "${STATION}/$(dirname "$ART_REL")" "${STATION}/scripts/lib" "${STATION}/config" "${STATION}/needles"
cp -f "$ARTIFACT" "${STATION}/${ART_REL}" || { echo "VERDICT: FAIL could not install the artifact into the station"; exit 2; }
cp -f "$LAYOUT" "${STATION}/scripts/lib/constitution_layout.sh" || { echo "VERDICT: FAIL could not install the canonical list"; exit 2; }
printf '# empty on purpose: the only way the artifact passes is its own file-level scrub\n' > "${STATION}/config/git_env_class_exemptions.tsv"
# N0 needle: runs git, no scrub.
printf 'import subprocess\nsubprocess.run(["git", "init"], check=False)\n' > "${STATION}/needles/unscrubbed_needle.py"
# N1 needle: the canonical python scrub form, then git.
{
    printf 'import os as _ge_os\n'
    printf 'for _ge_v in "%s".split():\n    _ge_os.environ.pop(_ge_v, None)\n' "$CANON"
    printf 'import subprocess\nsubprocess.run(["git", "init"], check=False)\n'
} > "${STATION}/needles/scrubbed_needle.py"
git -c init.defaultBranch=main init --quiet "$STATION" >/dev/null 2>&1 \
    && git -C "$STATION" add -A >/dev/null 2>&1 \
    && git -C "$STATION" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit --quiet -m station >/dev/null 2>&1 \
    || { echo "VERDICT: FAIL could not build the station repository"; exit 2; }

census_rows() { python3 -I "$CENSUS" --root "$STATION" --tsv 2>&1; }
status_of() { # $1 = repository-relative file; prints the census STATUS for it, or NONE
    printf '%s\n' "$2" | awk -F'\t' -v f="$1" '$3 == f { print $1; found = 1; exit } END { if (!found) print "NONE" }'
}

rows1="$(census_rows)"; rc1=$?
case "$rc1" in
    0|1) : ;;
    *) echo "VERDICT: FAIL the census could not complete in the station (rc ${rc1}; BLIND or usage)"; exit 2 ;;
esac
st_unscrubbed="$(status_of needles/unscrubbed_needle.py "$rows1")"
st_scrubbed="$(status_of needles/scrubbed_needle.py "$rows1")"
st_art="$(status_of "$ART_REL" "$rows1")"

# N0 / N1: the census must see both polarities.
if [ "$st_unscrubbed" = "UNSCRUBBED" ]; then
    ok "N0: positive needle -- a file that runs git with no scrub is reported UNSCRUBBED"
else
    bad "N0: the census reported the unscrubbed needle as ${st_unscrubbed}" "the instrument cannot see the class, so a quiet artifact would mean nothing (§11.4.201(6))"
fi
if [ "$st_scrubbed" = "HERMETIC" ]; then
    ok "N1: class needle -- a file carrying the canonical scrub is reported HERMETIC, so that verdict is a reachable class"
else
    bad "N1: the census reported the scrubbed needle as ${st_scrubbed}" "the HERMETIC verdict A0 requires is unreachable in this station (§11.4.201(1))"
fi

# A0: the defect surface — the artifact must not be UNSCRUBBED.
case "$st_art" in
    HERMETIC|EXEMPT)
        ok "A0: the deployed census reports the artifact ${st_art} (the CON-653 defect is absent)" ;;
    UNSCRUBBED)
        bad "A0: the deployed census reports the artifact UNSCRUBBED" "it runs git with no effective file-level scrub (the CON-653 defect)" ;;
    *)
        bad "A0: the deployed census reports the artifact as ${st_art}" "the artifact is not a judged member, so the verdict is not a measurement" ;;
esac

# N2: determinism — the same observation twice must agree.
rows2="$(census_rows)" || true
st_art2="$(status_of "$ART_REL" "$rows2")"
if [ "$st_art2" = "$st_art" ]; then
    ok "N2: the live observation is repeatable"
else
    bad "N2: the live observation is not repeatable" "first ${st_art}, second ${st_art2} (§11.4.50)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed git-env census judged the deployed artifact through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
