#!/usr/bin/env bash
# scripts/custody/guards/con446_drift_checks_trusted_base_live.sh
#
# Purpose : LIVE regression guard for CON-446 — the landing drift-check runner
#           (scripts/release/lib/landing_drift_checks.sh) ran each check script
#           from the landing CANDIDATE, so a candidate could weaken the check it
#           is judged by (section 11.4.240 producer/verifier). The fix runs the
#           checks from scripts/ extracted from the BASE commit and reports a
#           candidate that changed a check (or a library it sources) as
#           FAIL-check-changed. The defect is the DECISION of a real bash process
#           over a real git repository, so this guard runs the DEPLOYED library's
#           `ldc_run` in a child bash against real throw-away repositories and
#           reads its exit status and its own drift_checks.tsv verdict row.
#
#           Observations (fixture = a base holding a STRICT badge check that
#           fails while a STALE marker exists, plus a library it sources):
#             C1  control: an honest candidate passes (rc 0, row PASS) — the
#                 accept direction, so a runner that refuses everything cannot pass
#             C2  control: a genuinely stale candidate that KEEPS the strict check
#                 fails (rc 1, row FAIL) — the instrument can see a failure
#             A1  the candidate overwrites the check script with `exit 0` while
#                 stale: still rc 1, row FAIL-check-changed (pre-fix: rc 0, PASS)
#             A2  the candidate weakens only the library the check sources: still
#                 rc 1, row FAIL-check-changed (pre-fix: rc 0, PASS)
#             D0  determinism: A1 observed twice must agree (section 11.4.50)
#
# Usage   : con446_drift_checks_trusted_base_live.sh [--artifact <path>]
#           --artifact  the landing_drift_checks.sh under test. Default: the
#                       repository's scripts/release/lib/landing_drift_checks.sh.
#                       The custody pair points this at the file the live target
#                       installed, so the guard grades the DEPLOYED bytes. The
#                       artifact sources its siblings (ldc_judge.sh, ldc_sandbox.sh,
#                       ../../lib/safe_rm.sh) by its own location, so the target
#                       mirrors scripts/release/lib and scripts/lib beside it.
# Inputs  : the artifact; its sibling libraries; the repository's
#           scripts/release/pr_landing_check.sh (declared as the caller); git,
#           bash, mktemp, sha256sum.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256, final VERDICT: line;
#           verdict lines carry case ids and no temp path (byte-stable, 11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact,
#           a sibling library, git or the delete helper is unusable (never a PASS).
# Side-effects: one mktemp station holding the throw-away repositories, removed
#           on exit through safe_rm_rf (11.4.287). Nothing else is written.
# Deps    : bash, git, mktemp, sha256sum.
# Cross-refs: CON-446 (item); fix 49d410e9 (first fix, `49d410e9^` is the pre-fix
#           artifact), structural hardening e3e3162b/d9fae0ff; tests
#           tests/release/test_con446_516_517.sh (gate-logic, L1-L4 are the cases
#           mirrored here); scripts/custody/probes/live_items.tsv;
#           docs/scripts/con446_drift_checks_trusted_base_live.md; 11.4.115(F),
#           11.4.240, 11.4.289(D), 11.4.292, 11.4.201(1).
# Classification: universal (11.4.17) — artifact path is consumer DATA.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/release/lib/landing_drift_checks.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing"; exit 2; }
CALLER="${REPO}/scripts/release/pr_landing_check.sh"
[ -f "$CALLER" ] || { echo "VERDICT: FAIL the declared caller script is absent: $CALLER"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

# The fixed runner's sandbox mounts a private /home and PROBES that it holds only `sandbox`; a scratch base under /home makes
# bubblewrap create mount points there and the judge goes BLIND (measured 2026-12: a session whose TMPDIR sat under /home). So
# the station base is the caller's TMPDIR unless that sits under /home, in which case it is /tmp.
BASE_TMP="${TMPDIR:-/tmp}"; case "$BASE_TMP" in /home|/home/*) BASE_TMP=/tmp ;; esac
export TMPDIR="$BASE_TMP"
STATION="$(mktemp -d "${BASE_TMP}/con446-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
: "${STATION:?}"
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# mk <name>: fresh repository R whose base commit holds a STRICT check and the library it sources.
mk() {
    R="$STATION/$1"; mkdir -p "$R"; "${G[@]}" init -q "$R"
    mkdir -p "$R/scripts/badges" "$R/scripts/gates" "$R/scripts/lib"
    printf 'strict() { [ ! -e "$1/STALE" ]; }\n' >"$R/scripts/badges/strict.sh"
    cat >"$R/scripts/badges/compute_badges.sh" <<'SH'
#!/usr/bin/env bash
root=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done
. "$(dirname "$0")/strict.sh"
strict "$root" || { echo "badge row is stale" >&2; exit 1; }
exit 0
SH
    printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/gates/cm_gate_env_reads_allowlisted.sh"
    ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
commit() { ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m "$1" ); }
# run_drift <tag>: run the DEPLOYED ldc_run on R (base..HEAD) in a child bash; sets LRC and ROW.
run_drift() {
    local ev="$STATION/ev_$1"; mkdir -p "$ev" "$STATION/xt_$1"
    ( . "$ARTIFACT"; rg() { git -C "$R" "$@"; }; rlog() { echo "$*"; }
      LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60
      LDC_CALLER_FILE="$CALLER" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
      export TMPDIR="$STATION/xt_$1"; h="$(git -C "$R" rev-parse HEAD)"
      ldc_run "$R" "$BASEC" "$h" "$ev" "" "$h" ) >"$ev/out" 2>&1
    LRC=$?
    ROW="$(awk -F '\t' '$1=="badges" {print $5}' "$ev/drift_checks.tsv" 2>/dev/null)"
}
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')" "${4:-}"; fi; }

# C1 control: honest candidate passes.
mk c1; run_drift c1
chk "C1: control -- an honest candidate passes (rc 0)" "$LRC" 0 "the accept direction is blind or the artifact cannot run here: $(tr '\n' ' ' <"$STATION/ev_c1/out" | cut -c1-300)"
chk "C1: control -- its badges row is PASS" "$ROW" PASS
# C2 control: stale candidate keeping the strict check fails.
mk c2; : >"$R/STALE"; commit stale; run_drift c2
chk "C2: control -- a stale candidate that keeps the strict check fails (rc 1)" "$LRC" 1
chk "C2: control -- its badges row is FAIL" "$ROW" FAIL
# A1 the candidate weakens the check script itself while stale.
mk a1; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/badges/compute_badges.sh"; commit weaken; run_drift a1
chk "A1: a candidate that weakened the check script is still refused (rc 1) -- pre-fix the candidate copy judged itself" "$LRC" 1
chk "A1: the badges row says the check changed (pre-fix: PASS)" "$ROW" FAIL-check-changed
A1_RC=$LRC; A1_ROW=$ROW
# A2 the candidate weakens only the library the check sources.
mk a2; : >"$R/STALE"; printf 'strict() { return 0; }\n' >"$R/scripts/badges/strict.sh"; commit weaklib; run_drift a2
chk "A2: a candidate that weakened a sourced library is still refused (rc 1)" "$LRC" 1
chk "A2: the badges row says the check changed (pre-fix: PASS)" "$ROW" FAIL-check-changed
# D0 determinism.
mk a1b; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/badges/compute_badges.sh"; commit weaken; run_drift a1b
if [ "$LRC" = "$A1_RC" ] && [ "$ROW" = "$A1_ROW" ]; then ok "D0: the A1 observation is repeatable (rc ${LRC}, same row)"; else bad "D0: the A1 observation is not repeatable (rc ${A1_RC}/${LRC})"; fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed landing_drift_checks.sh observed through a real bash process over real repositories)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
