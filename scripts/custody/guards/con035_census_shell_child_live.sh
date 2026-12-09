#!/usr/bin/env bash
# scripts/custody/guards/con035_census_shell_child_live.sh
#
# Purpose : LIVE regression guard for CON-035 — the §11.4.201 ambient-environment
#           census (`scripts/gates/lib/gate_env_census.py`) never scanned the
#           PROGRAM of a `(ba|z|da|k)?sh -c` command word as code, so every
#           `$NAME` read made by a child shell was invisible to the census while
#           its own docstring claimed the form was covered. Three shapes make the
#           miss sharp: a plain `bash -c '...'`, a `builtin \` + newline
#           continuation, and a quote-spliced command word (`ba""sh -c`).
#
#           The defect is a property of the census as a RUNNING PROGRAM on a REAL
#           input (a shell file), not of its source text: pre-fix and post-fix
#           bytes are both plausible Python and only an executed census over a
#           real program distinguishes them. The guard therefore EXECUTES the
#           deployed artifact with python3 and reads the ROWS it emits.
#
#           Observation (P1), the load-bearing assertion:
#             the deployed census, run over a fixture holding the three shapes,
#             reports a read row for EVERY child-program variable
#             (CHILD_ONE, AFTER_BUILTIN, SPLICED). Pre-fix it reported none of
#             them (measured: `d4e3c783^` prints only the top-level row).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             C1 accept-direction needle: the same fixture's ordinary top-level
#                read (PLAIN_TOP) IS reported — so a zero child-row count is a
#                property of the child-program scan, not of a census that cannot
#                see reads at all.
#             C2 negative needle: a `bash -c '...'` that appears only inside a
#                double-quoted string (IN_STRING) is NOT reported — so the guard
#                is not satisfied by a census that reports every expanded name.
#             C3 determinism (§11.4.50): the P1 run is repeated and must emit a
#                byte-identical row set.
#
# Usage   : con035_census_shell_child_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3, sha256sum, mktemp, timeout;
#           scripts/lib/safe_rm.sh (the sanctioned delete helper, §11.4.287).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact or helper absent, python3
#           missing): a PASS there would be a bluff (§11.4.3).
# Side-effects: one mktemp station under $TMPDIR holding the fixture shell file;
#           removed on exit through `safe_rm_rf` (§11.4.287). The artifact is
#           never written.
# Deps    : bash, python3, sha256sum, mktemp, timeout.
# Cross-refs: CON-035 (fixed in d4e3c783, so `d4e3c783^` is the artifact this
#           guard never passed); docs/qa/con035_census_shell_child/REPORT.md;
#           tests/gates/test_gate_env_census_shell_child.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.226, §11.4.289(D),
#           §11.4.292, §11.4.273, §11.4.201(1)/(7)(b), §11.4.287.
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
ARTIFACT="${REPO}/scripts/gates/lib/gate_env_census.py"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con035-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The fixture: the three CON-035 shapes, one ordinary top-level read (C1) and one
# literal mention inside a double-quoted string (C2).
FIXTURE="${STATION}/c.sh"
cat >"$FIXTURE" <<'FIX'
#!/usr/bin/env bash
echo "$PLAIN_TOP"
bash -c 'echo $CHILD_ONE'
builtin \
  bash -c 'echo $AFTER_BUILTIN'
ba""sh -c 'echo $SPLICED'
echo "docs: bash -c 'echo \$IN_STRING'"
FIX
[ -s "$FIXTURE" ] || { echo "VERDICT: FAIL could not write the fixture"; exit 2; }

rows() { timeout 120 python3 -I "$ARTIFACT" "$1" 2>&1; }

R1="$(rows "$FIXTURE")"; rc1=$?
if [ -z "$R1" ]; then
    echo "VERDICT: FAIL the deployed census emitted nothing at all (rc=${rc1}); a zero-row fixture is BLIND, not clean (§11.4.201(6))"
    exit 1
fi

# ── P1: every child-program read is reported ────────────────────────────────
for v in CHILD_ONE AFTER_BUILTIN SPLICED; do
    if printf '%s\n' "$R1" | grep -qE "^[^	]*	${v}	"; then
        ok "P1 child-program read reported: ${v}"
    else
        bad "P1 child-program read NOT reported: ${v}" "the deployed census did not scan the sh -c program (CON-035)"
    fi
done

# ── C1: the instrument can see an ordinary read in the same fixture ─────────
if printf '%s\n' "$R1" | grep -qE "^[^	]*	PLAIN_TOP	"; then
    ok "C1 needle: the top-level read PLAIN_TOP IS reported (the census can see reads here)"
else
    bad "C1 needle: the top-level read PLAIN_TOP is NOT reported" "the census cannot see reads in this fixture at all, so P1 proves nothing"
fi

# ── C2: a literal mention inside a string is not a read ────────────────────
if printf '%s\n' "$R1" | grep -qE "^[^	]*	IN_STRING	"; then
    bad "C2 negative needle: IN_STRING (inside a double-quoted string) IS reported" "a census that reports every expanded name does not prove the child-program scan"
else
    ok "C2 negative needle: the literal mention IN_STRING is not reported"
fi

# ── C3: determinism (§11.4.50) ────────────────────────────────────────────
R2="$(rows "$FIXTURE")"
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
