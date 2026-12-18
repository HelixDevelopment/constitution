#!/usr/bin/env bash
# scripts/custody/guards/con066_census_jq_env_dump_live.sh
#
# Purpose : LIVE regression guard for CON-066 — `gate_env_census.py` did not
#           report a jq program that dumps the whole environment when the
#           program was passed as a DOUBLE-QUOTED argument (`jq -n "env | keys"`,
#           `jq -n "$ENV"`). Those two shapes read every ambient variable at
#           once, so a census that misses them under-reports the very thing it
#           exists to count, and a gate built on it can pass a script that
#           dumps the whole environment.
#
#           The defect is a property of a REAL interpreter run on a REAL input
#           file: the census is a static analyser, so "the defect" IS its
#           decision on an input, and the only honest observation is to execute
#           the artifact and read the rows it prints (the same reasoning the
#           CON-513/CON-514 release-tooling pairs recorded at runtime class).
#           Nothing here is inferred from the source text: both revisions
#           contain the same jq vocabulary; only the decision on the
#           double-quoted shapes differs.
#
#           The observation is two-sided on purpose. L2 holds a plain shell
#           env read that BOTH revisions must report (so a census that reported
#           nothing at all cannot pass L1 by accident), and L3 holds a carrier
#           whose only mention of `env`/`$ENV` is inside a comment and a single
#           quoted literal, which NEITHER revision may report (so a census that
#           reported everything cannot pass L1 either).
#
# Usage   : con066_census_jq_env_dump_live.sh [--artifact <path>]
#           --artifact   the gate_env_census.py under test. Default: this
#                        repository's scripts/gates/lib/gate_env_census.py.
#                        The CON-066 custody pair points this at the artifact
#                        the live deployment target has installed, so the guard
#                        executes the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3; a writable $TMPDIR. The four fixture
#           scripts this guard writes are FIXTURE INPUTS (§11.4.289(C)(3)) fed
#           to the real analyser — the thing answering is still the artifact.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, python3 is
#           missing, or the census does not run on this host, in which case a
#           PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287). Nothing outside the station is written.
# Deps    : bash, python3, mktemp, sha256sum, the repository's
#           scripts/lib/safe_rm.sh.
# Cross-refs: CON-066 (the defect); the subject
#           scripts/gates/lib/gate_env_census.py; its own suites
#           tests/gates/test_gate_env_census_jq_regions.sh and
#           tests/gates/test_gate_env_census_shell_child.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273
#           (control-needled instruments), §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path; every fixture is written by this guard.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/gates/lib/gate_env_census.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,52p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; the census is a python program"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con066-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ROOT="${STATION}/proj"
mkdir -p "$ROOT" || { echo "VERDICT: FAIL could not build the fixture root"; exit 2; }

# The two shapes CON-066 names, each in its own file so one cannot mask the
# other, plus one plain shell read and one carrier that mentions env only as
# documentation.
cat >"${ROOT}/jq_dump_keys.sh" <<'EOF'
#!/usr/bin/env bash
jq -n "env | keys"
EOF
cat >"${ROOT}/jq_dump_env.sh" <<'EOF'
#!/usr/bin/env bash
jq -n "\$ENV"
EOF
cat >"${ROOT}/plain_read.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$SECRET_PLAIN_READ"
EOF
cat >"${ROOT}/carrier_text.sh" <<'EOF'
#!/usr/bin/env bash
# the jq program `jq -n 'env'` is documented here; it is never run
printf '%s\n' '$ENV is a literal, not a read'
EOF

FILES=(jq_dump_keys.sh jq_dump_env.sh plain_read.sh carrier_text.sh)
ROWS="${STATION}/rows.tsv"
python3 -I "$ARTIFACT" --root "$ROOT" "${FILES[@]/#/${ROOT}/}" >"$ROWS" 2>"${STATION}/census.err"
CENSUS_RC=$?

# ── E0 control needle: the census really ran here and its rows parse ────────
if [ "$CENSUS_RC" -ne 0 ]; then
    echo "FAIL E0: the census exited ${CENSUS_RC} on the fixture root, so no observation is possible | $(head -2 "${STATION}/census.err" | tr '\n' ' ')"
    echo ""
    echo "VERDICT: FAIL (control needle blind: the census does not run on this host)"
    exit 2
fi
if [ "$(awk -F'\t' 'NF==4' "$ROWS" | wc -l)" -ge 1 ]; then
    ok "E0: control needle -- the census exited 0 and emitted $(wc -l <"$ROWS") parsable rows (file, variable, class, line) for the fixture set"
    NEEDLE_OK=1
else
    bad "E0: the census exited 0 but emitted no parsable row at all -- the instrument is blind here, refusing rather than passing"
    NEEDLE_OK=0
fi

# rows_for <file> -> the census rows naming that file, one per line
rows_for() { awk -F'\t' -v f="$1" '$1==f' "$ROWS"; }

# ── L1 the defect: a double-quoted jq env dump must be reported ────────────
L1_MISSED=""
rows_for "jq_dump_keys.sh" | grep -q 'jq-env' || L1_MISSED="${L1_MISSED} jq_dump_keys.sh"
rows_for "jq_dump_env.sh"  | grep -q 'jq-env' || L1_MISSED="${L1_MISSED} jq_dump_env.sh"
if [ -z "$L1_MISSED" ]; then
    ok "L1: both double-quoted jq env dumps are reported as jq-env (\"env | keys\" and \"\$ENV\"), so the census counts what the program reads"
else
    bad "L1: a double-quoted jq env dump is NOT reported (missed:${L1_MISSED}) -- the census under-reports exactly the construct that reads every ambient variable (the CON-066 defect)"
fi

# ── L2 positive control: a plain shell read is reported by BOTH revisions ──
if rows_for "plain_read.sh" | grep -q 'SECRET_PLAIN_READ'; then
    ok "L2: positive control -- the same run reports the plain shell read SECRET_PLAIN_READ, so the census is not blind to env reads in this fixture root"
else
    bad "L2: the plain shell read is not reported either -- the census cannot see an ordinary read here, so L1 proves nothing on this host"
fi

# ── L3 negative control: a carrier that only MENTIONS env is not reported ──
if [ -z "$(rows_for "carrier_text.sh")" ]; then
    ok "L3: negative control -- a comment and a single-quoted literal mentioning env produce no row, so the census is not blanket-reporting the word"
else
    bad "L3: the carrier file produced a row -- the census credits documentation as a read, so a L1 row alone would not mean the program reads the environment" "$(rows_for "carrier_text.sh" | tr '\n' ' ')"
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: the census produced no observation to interpret)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
