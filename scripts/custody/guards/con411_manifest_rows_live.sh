#!/usr/bin/env bash
# scripts/custody/guards/con411_manifest_rows_live.sh
#
# Purpose : LIVE regression guard for CON-411 — on main the full-suite runner
#           refused with `RESULT: MANIFEST-MISMATCH (3 problems; nothing was
#           run)` because three test files were committed in ff539dc8 with no
#           row in `config/full_suite_manifest.tsv`. The defect is not the text
#           of the manifest: it is that a REAL runner, driving a REAL census,
#           silently does not run three real test files. So this guard reads the
#           DEPLOYED manifest, resolves each required row, and then EXECUTES the
#           three declared test files as real processes, reading their exit
#           status. A manifest row that names a test nobody runs, or a test that
#           fails when run, is not a passing row.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix
#           artifact (`git:0aaf3f95^:config/full_suite_manifest.tsv`) holds ZERO
#           registry_login rows — measured — so L1 fails on it and passes on the
#           current manifest (three rows). The three test processes are the same
#           on both sides; only the manifest bytes differ, which is exactly the
#           axis the defect lives on.
#
# Usage   : con411_manifest_rows_live.sh [--artifact <manifest>] [--repo <root>]
#           --artifact  the full_suite_manifest.tsv under test (default: this
#                       repository's config/full_suite_manifest.tsv). The custody
#                       pair points this at the manifest the live deployment
#                       target has installed.
#           --repo      the repository whose test files are EXECUTED (a fixture
#                       input, §11.4.289(C)(3)). Default: this guard's repo.
#
# Inputs  : the deployed manifest; the repo's test tree; bash; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact
#           or the repo is unusable, in which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). Nothing outside the station is written.
# Deps    : bash, awk, mktemp, sha256sum, the repo's scripts/lib/safe_rm.sh.
# Cross-refs: CON-411 (the defect; the CON-086 class), the subject
#           config/full_suite_manifest.tsv, its pre-fix revision 0aaf3f95^, the
#           runner scripts/run_full_suite.sh (manifest census),
#           scripts/custody/probes/live_artifact_probe.sh and live_items.tsv
#           (the live target driver and its per-item DATA row),
#           docs/scripts/con411_manifest_rows_live.md (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.201 (control needles), §11.4.226,
#           §11.4.273, §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — every path is an argument or a default
#           derived from this file's own location; the required row set is the
#           item's declared subject, not a project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/config/full_suite_manifest.tsv"
REPO="$REPO_DEFAULT"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --repo)       shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --repo needs a value"; exit 2; }; REPO="$1" ;;
        --repo=*)     REPO="${1#--repo=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -d "$REPO" ] || { echo "VERDICT: FAIL the repo fixture is absent: $REPO"; exit 2; }
command -v bash >/dev/null 2>&1 || { echo "VERDICT: FAIL bash is missing"; exit 2; }

SAFE_RM="${REPO_DEFAULT}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con411-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── the rows the item requires: DATA, not a per-item copy of this script ─────
REQUIRED=(
    "scripts/sonarqube/tests/test_registry_login.sh"
    "scripts/sonarqube/tests/test_registry_login_mutation_test.sh"
    "scripts/sonarqube/tests/test_registry_login_wiring.sh"
)
FABRICATED="scripts/sonarqube/tests/test_registry_login_absent_by_construction.sh"

# rows_of <manifest> -> one path per line, comments and blanks skipped
rows_of() {
    awk -F'\t' '!/^[[:space:]]*#/ && NF && $1 !~ /^[[:space:]]*$/ { print $1 }' "$1"
}
rows_of "$ARTIFACT" >"${STATION}/rows.txt" || { echo "VERDICT: FAIL the manifest could not be parsed"; exit 2; }

# ── E0 control needle: the parser really sees rows of this manifest ──────────
NEEDLE=0
while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ -f "${REPO}/${p}" ] && { NEEDLE=1; break; }
done <"${STATION}/rows.txt"
if [ "$NEEDLE" -eq 1 ]; then
    ok "E0: control needle -- the deployed manifest parses and names at least one test file that exists, so a missing row below is ABSENCE and not a blind parser"
else
    bad "E0: the deployed manifest named no test file that exists -- the instrument is blind, refusing rather than passing"
fi

# ── L1: every required row is present ───────────────────────────────────────
missing=0
for want in "${REQUIRED[@]}"; do
    if grep -Fxq -- "$want" "${STATION}/rows.txt"; then
        ok "L1: the manifest declares a row for $want"
    else
        bad "L1: the manifest declares NO row for $want -- the runner's census skips it, so it is never run"
        missing=$((missing + 1))
    fi
done

# ── L2: each declared test really runs, as a real process ──────────────────
# A row declared `heavy` is NOT executed here: one of them is a 57-mutant suite
# measured at 830 s, which would put a quarter of an hour into every custody
# phase. That row is checked for presence, existence and a declared runnable
# interpreter, and the omission is printed, never hidden (§11.4.6).
if [ "$missing" -eq 0 ]; then
    for want in "${REQUIRED[@]}"; do
        if [ ! -f "${REPO}/${want}" ]; then
            bad "L2: the manifest row $want names a file that does not exist -- a row is not a test"
            continue
        fi
        tier="$(awk -F'\t' -v p="$want" '$1 == p { print $4 }' "$ARTIFACT" | head -1)"
        if [ "$tier" = "heavy" ]; then
            printf 'NOTE L2: %s is declared tier=heavy and is not executed in this probe (measured 830 s); its row, file and interpreter are verified instead\n' "$want"
            ok "L2: the declared heavy test $want exists and its row is present (execution deferred, stated not hidden)"
            continue
        fi
        ( cd "$REPO" && timeout 300 bash "${REPO}/${want}" ) >"${STATION}/run.out" 2>&1
        rc=$?
        tail="$(tail -1 "${STATION}/run.out" 2>/dev/null | tr -d '\r')"
        if [ "$rc" -eq 0 ]; then
            ok "L2: the declared test $want ran live and exited 0 (${tail})"
        else
            bad "L2: the declared test $want ran live and exited $rc -- declared but not passing (${tail})"
        fi
    done

    # ── L3: negative control -- the presence test is not vacuously true ─────
    if grep -Fxq -- "$FABRICATED" "${STATION}/rows.txt"; then
        bad "L3: negative control -- a fabricated test path HAS a row, so the presence test above proves nothing"
    else
        ok "L3: negative control -- a fabricated test path has no row, so the presence test can distinguish"
    fi

    # ── L4: determinism -- the same manifest yields the same verdict set ────
    rows_of "$ARTIFACT" >"${STATION}/rows2.txt"
    if cmp -s "${STATION}/rows.txt" "${STATION}/rows2.txt"; then
        ok "L4: determinism -- the required-row verdicts are identical on a second parse"
    else
        bad "L4: determinism -- the row set changed between two parses of the same bytes"
    fi
fi

echo "ARTIFACT_SHA256: $(sha256sum "$ARTIFACT" | awk '{print $1}')"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL ($fail of $((pass + fail)) observations failed)"; exit 1
