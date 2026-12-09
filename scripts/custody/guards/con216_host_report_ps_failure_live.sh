#!/usr/bin/env bash
# scripts/custody/guards/con216_host_report_ps_failure_live.sh
#
# Purpose : LIVE regression guard for CON-216 — `_read_ulimit_threads()` in
#           host_report.py took the live thread count from
#           `sh -c 'ps -L --no-headers -U "$(id -ru)" 2>/dev/null | wc -l'`.
#           The exit status of that pipeline is `wc`'s, never `ps`'s, so a `ps`
#           that FAILED still produced rc 0 with the output "0": the thread
#           count read as ZERO and `probe_thread_headroom()` went on with
#           `thread_headroom` equal to the WHOLE soft RLIMIT_NPROC — a measured
#           value wrung out of a failed instrument, which is the §11.4.201(6)
#           false null the item was filed for. A ps that cannot run must leave
#           the count UNKNOWN and the probe must say `reason=unmeasured`.
#
#           The defect is a property of a REAL process tree, not of the source
#           text: it needs a real `sh`, a real pipeline, and a real `ps` that
#           really fails. The pre-fix code reads as an ordinary "count the
#           lines" idiom; only a failing ps in a real pipeline shows that the
#           status belongs to `wc`. The guard therefore never greps the source:
#           it puts a failing `ps` FIRST on PATH and asks the DEPLOYED module
#           what it measured.
#
#           Three observations, and the two controls make the failure mean
#           something (§11.4.273):
#             E0  positive needle — with the host's REAL `ps` the same module
#                 must read a POSITIVE thread count, so the instrument can
#                 measure at all and a zero is never merely "ps is missing".
#             L1  the defect — with `ps` failing (rc 3) the count must be
#                 UNKNOWN, never 0.
#             L2  the harm — with `ps` failing the probe must report
#                 `reason=unmeasured`; reporting thread headroom equal to the
#                 whole soft limit is the false measurement the item names.
#             L3  shim control — with a `ps` that SUCCEEDS and prints three
#                 lines the count must be 3, so L1/L2 are about ps FAILING and
#                 not about ps having been replaced.
#
# Usage   : con216_host_report_ps_failure_live.sh [--artifact <path>]
#           --artifact   the host_report.py under test. Default: this
#                        repository's scripts/fastcycle/host/host_report.py. The
#                        CON-216 custody pair points this at the artifact the
#                        live deployment target installed, so the guard asks the
#                        DEPLOYED bytes.
#
# Inputs  : the artifact file; python3; a real `ps` on the inherited PATH; the
#           module's own support tree (`../lib` beside it, mirrored into the
#           deployment root by the live target so the deployed module imports
#           fc_common exactly as it does in place).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent or unreadable,
#           python3 is missing, the module cannot be imported (its support tree
#           did not travel with it), or this host has no working `ps`, in which
#           case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR holding the two `ps` shims,
#           removed on exit through `safe_rm_rf` (§11.4.287). Nothing is written
#           outside it; the deployed artifact is only read.
# Deps    : bash, python3 (3.9+), ps, mktemp, sha256sum.
# Cross-refs: CON-216 (parent CON-161; review finding m1); the subject
#           scripts/fastcycle/host/host_report.py; the item's own suite
#           scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.201(6),
#           §11.4.273, §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the ulimit value this repository declares as DATA.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/host/host_report.py}"
# The soft RLIMIT_NPROC the guard presents to the module. A fixed, declared
# value (not the host's) so the headroom arithmetic is comparable across hosts;
# it is DATA, never a behavioural knob of the artifact.
DECLARED_ULIMIT=50000
SHIM_LINES=3           # the lines the succeeding shim prints (L3)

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
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; it is the interpreter the module runs under"; exit 2; }
command -v ps >/dev/null 2>&1 || { echo "VERDICT: FAIL this host has no ps, so the positive needle E0 cannot be observed"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con216-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

SHIM_FAIL="${STATION}/shim-fail"
SHIM_OK="${STATION}/shim-ok"
mkdir -p "$SHIM_FAIL" "$SHIM_OK" || { echo "VERDICT: FAIL could not create the shim directories"; exit 2; }
printf '#!/bin/sh\n# a ps that cannot do its job\nexit 3\n' > "$SHIM_FAIL/ps"
: > "$SHIM_OK/ps"
{
    printf '#!/bin/sh\n# a ps that succeeds and reports %s lines\n' "$SHIM_LINES"
    printf 'i=1\nwhile [ "$i" -le %s ]; do echo "line $i"; i=$((i + 1)); done\n' "$SHIM_LINES"
    printf 'exit 0\n'
} > "$SHIM_OK/ps"
chmod +x "$SHIM_FAIL/ps" "$SHIM_OK/ps" || { echo "VERDICT: FAIL could not make the shims executable"; exit 2; }

# ask_the_module <mode> [<shim-dir>]
#   Runs ONE python3 process that imports the DEPLOYED artifact and prints the
#   facts the assertions below compare, as `key=value` lines. Nothing is
#   inferred from the source text and nothing is defaulted: a field the module
#   did not produce is printed `unreadable`.
ask_the_module() {
    local mode="$1" shim="${2:-}" out rc
    out="$(python3 -I - "$ARTIFACT" "$mode" "$shim" "$DECLARED_ULIMIT" <<'PY' 2>&1
import importlib.util, json, os, sys
path, mode, shim, ulimit = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
if shim:
    os.environ["PATH"] = shim + os.pathsep + os.environ.get("PATH", "")
os.environ.pop("FC_GUARD_THREADS", None)     # the ps path is only taken when it is unset
os.environ["FC_GUARD_ULIMIT_U"] = ulimit     # a declared soft limit, so headroom is comparable
try:
    spec = importlib.util.spec_from_file_location("host_report_probe", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
except Exception as exc:                     # noqa: BLE001 - the import IS the observation
    print("import_error=%s: %s" % (type(exc).__name__, exc))
    sys.exit(0)

try:
    ulim, threads, unlimited = module._read_ulimit_threads()
except Exception as exc:                     # noqa: BLE001
    print("read_error=%s: %s" % (type(exc).__name__, exc))
    sys.exit(0)
print("ulimit=%r" % (ulim,))
print("threads=%r" % (threads,))
print("unlimited=%r" % (unlimited,))

if mode != "real":                           # the probe is only meaningful when ps failed
    try:
        probe = module.probe_thread_headroom()
    except Exception as exc:                 # noqa: BLE001
        print("probe_error=%s: %s" % (type(exc).__name__, exc))
        sys.exit(0)
    print("probe_reason=%r" % (probe.get("reason"),))
    print("probe_enforced=%r" % (probe.get("enforced"),))
    print("probe_headroom=%r" % (probe.get("thread_headroom"),))
PY
)"; rc=$?
    printf '%s\n' "$out"
    return "$rc"
}

field() { # <probe-output-file> <key>
    sed -n "s/^$2=//p" "$1" | head -1
}

# ── E0 positive needle: the host's REAL ps must read a POSITIVE count ───────
REAL_OUT="${STATION}/real.out"
ask_the_module real > "$REAL_OUT" 2>&1
REAL_IMPORT="$(field "$REAL_OUT" import_error)"
REAL_THREADS="$(field "$REAL_OUT" threads)"
if [ -n "$REAL_IMPORT" ]; then
    echo "VERDICT: FAIL (the deployed module cannot be imported, so nothing is observed: ${REAL_IMPORT})"
    exit 2
fi
case "$REAL_THREADS" in
    None|unreadable|'')
        bad "E0: positive needle -- with the host's REAL ps the module read NO thread count (${REAL_THREADS:-unreadable})" ;;
    0)
        bad "E0: positive needle -- with the host's REAL ps the module read ZERO threads, so a zero is not evidence of a failed ps here" ;;
    *)
        ok "E0: positive needle -- with the host's REAL ps the module reads ${REAL_THREADS} threads, so a measured count is reachable" ;;
esac

# ── L1 the defect: a FAILING ps must leave the count UNKNOWN, never 0 ───────
FAIL_OUT="${STATION}/fail.out"
ask_the_module fail "$SHIM_FAIL" > "$FAIL_OUT" 2>&1
FAIL_THREADS="$(field "$FAIL_OUT" threads)"
case "$FAIL_THREADS" in
    0)
        bad "L1: a ps that exits 3 is read as ZERO threads -- the pipeline status belongs to wc, so a failed instrument becomes a measurement (the CON-216 defect)" ;;
    None)
        ok "L1: a ps that exits 3 leaves the thread count UNKNOWN (threads=None), not zero" ;;
    '')
        bad "L1: the module reported no thread count at all for a failing ps (unreadable instrument)" ;;
    *)
        bad "L1: a ps that exits 3 was read as ${FAIL_THREADS} threads -- a failed ps must never become a number" ;;
esac

# ── L2 the harm: the probe must say unmeasured, not invent the whole limit ──
FAIL_REASON="$(field "$FAIL_OUT" probe_reason)"
FAIL_HEADROOM="$(field "$FAIL_OUT" probe_headroom)"
FAIL_ENFORCED="$(field "$FAIL_OUT" probe_enforced)"
if [ "$FAIL_REASON" = "'unmeasured'" ] || [ "$FAIL_REASON" = "unmeasured" ]; then
    ok "L2: with a failing ps the probe reports reason=unmeasured (enforced=${FAIL_ENFORCED:-?}), so the headroom is honestly unknown"
else
    bad "L2: with a failing ps the probe reports reason=${FAIL_REASON:-unreadable} and thread_headroom=${FAIL_HEADROOM:-?} instead of reason=unmeasured -- headroom computed from a failed measurement is a false null (§11.4.201(6))"
fi

# ── L3 shim control: a ps that SUCCEEDS is measured from its own output ─────
OK_OUT="${STATION}/ok.out"
ask_the_module ok "$SHIM_OK" > "$OK_OUT" 2>&1
OK_THREADS="$(field "$OK_OUT" threads)"
if [ "$OK_THREADS" = "$SHIM_LINES" ]; then
    ok "L3: shim control -- a ps that SUCCEEDS with ${SHIM_LINES} lines is read as ${SHIM_LINES} threads, so L1/L2 are about ps FAILING and not about ps being replaced"
else
    bad "L3: a ps that SUCCEEDS with ${SHIM_LINES} lines was read as '${OK_THREADS:-unreadable}' -- the shim channel is not exercised, so L1/L2 prove nothing"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact sha256 $(sha256sum "$ARTIFACT" | cut -d' ' -f1), real-ps threads ${REAL_THREADS})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
