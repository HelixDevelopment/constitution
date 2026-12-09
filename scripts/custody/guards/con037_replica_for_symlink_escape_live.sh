#!/usr/bin/env bash
# scripts/custody/guards/con037_replica_for_symlink_escape_live.sh
#
# Purpose : LIVE regression guard for CON-037 — `replica_for` (the R6 mutation
#           runner's synthetic-tree builder) wrote THROUGH a symlink at the
#           mutation target. The tests tree is replicated with `symlinks=True`,
#           so a link in the replica is a link, and the caller's mutation write
#           (`open(os.path.join(root, target), "w")`) followed it out of the
#           replica and edited the REAL tree, which the runner's own header
#           forbids.
#
#           The defect is a property of a REAL process writing a REAL
#           filesystem: nothing about loading the module or its exit code shows
#           it. The honest observation is to run the DEPLOYED runner's own
#           extracted `replica_for` against a replica carrying a real symlink and
#           then look at the file OUTSIDE the replica (§11.4.292).
#
#           Two-sided on purpose (§11.4.273): L3 proves on this filesystem that a
#           write through that very link really does change the outside file (so
#           L1's "unchanged" is a refusal and not a link that never resolved),
#           and L2 proves a regular-file target is still replicated and written
#           inside the replica (so the guard does not fire on valid work).
#
# Usage   : con037_replica_for_symlink_escape_live.sh [--artifact <path>]
#           --artifact   the R6 mutation runner under test. Default: this
#                        repository's
#                        scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh.
#                        The CON-037 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes.
#
# Inputs  : the artifact file; python3; a writable $TMPDIR. The synthetic FC
#           tree, the victim files and the replica are all created by this guard
#           inside its own station; nothing in the repository is touched.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent, the runner carries no
#           extractable `replica_for`, python3 missing), where a PASS would be a
#           bluff.
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287). No symlink is ever planted in the
#           repository.
# Deps    : bash, python3, mktemp, sha256sum, the repository's
#           scripts/lib/safe_rm.sh.
# Cross-refs: CON-037 (the defect; landed at eee625ce — the commit whose PARENT
#           is the pre-fix artifact the RED run deploys);
#           scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh
#           (`replica_for`, `_refuse_symlinked_target`) — whose extracted code is
#           what runs here, never a re-implementation;
#           scripts/fastcycle/tests/test_replica_for_symlink_guard.sh (the
#           repository's own regression suite, the source of the extraction
#           technique); docs/qa/con037_con038_con041_closure_2026_12_07/README.md
#           (the closure evidence and its §1.1 mutation);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.201(6),
#           §11.4.226(1)/(2), §11.4.273, §11.4.287, §11.4.289(D), §11.4.292.
# Classification: universal (§11.4.17) — the artifact path is the only project
#           literal, and it is a parameter.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh}"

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
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; the runner is a python program"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con037-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

OUT="$(python3 -I - "$ARTIFACT" "$STATION" <<'PY' 2>&1
import ast
import os
import shutil
import sys
import tempfile

ARTIFACT, WORK = sys.argv[1], sys.argv[2]
PASS = FAIL = 0


def ok(msg):
    global PASS
    PASS += 1
    print("PASS " + msg)


def bad(msg):
    global FAIL
    FAIL += 1
    print("FAIL " + msg)


def extract(name):
    """The source of `def <name>(` from the DEPLOYED runner's embedded python."""
    text = open(ARTIFACT, encoding="utf-8").read()
    head = "<<'PYEOF'\n"
    if head not in text:
        return None
    start = text.index(head) + len(head)
    end = text.index("\nPYEOF\n", start)
    body = text[start:end]
    for node in ast.parse(body).body:
        if isinstance(node, ast.FunctionDef) and node.name == name:
            return ast.get_source_segment(body, node) + "\n"
    return None


SRC_REPLICA = extract("replica_for")
SRC_HELPER = extract("_refuse_symlinked_target")
if SRC_REPLICA is None:
    print("LOAD-FAIL the deployed runner carries no extractable replica_for")
    raise SystemExit(2)


def make_fc(tag):
    fc = tempfile.mkdtemp(prefix=tag + "-fc.", dir=WORK)
    for d in ("cycle", "lib", "tests/fixtures"):
        os.makedirs(os.path.join(fc, d))
    open(os.path.join(fc, "cycle", "baseline_replay.sh"), "w").write("REAL CYCLE FILE\n")
    open(os.path.join(fc, "lib", "fc_common.sh"), "w").write("REAL LIB FILE\n")
    open(os.path.join(fc, "tests", "check_safepath_census.py"), "w").write("REAL CENSUS\n")
    open(os.path.join(fc, "tests", "test_a.sh"), "w").write("REAL TEST FILE\n")
    return fc


def make_victim(tag):
    d = tempfile.mkdtemp(prefix=tag + "-outside.", dir=WORK)
    victim = os.path.join(d, "victim.py")
    open(victim, "w").write("ORIGINAL OUTSIDE CONTENT\n")
    return victim


def build(fc):
    """Bind the globals replica_for reads and exec the EXTRACTED definitions."""
    ns = {"os": os, "shutil": shutil, "tempfile": tempfile, "FC": fc,
          "TESTS": os.path.join(fc, "tests"), "CEN": "tests/check_safepath_census.py"}
    if SRC_HELPER:
        exec(compile(SRC_HELPER, ARTIFACT, "exec"), ns)
    exec(compile(SRC_REPLICA, ARTIFACT, "exec"), ns)
    return ns["replica_for"]


def drive(replica_for, target):
    """Run replica_for, then the runner's OWN mutation write. Returns (kind, detail)."""
    try:
        root = replica_for(target)
    except SystemExit as exc:
        return "REFUSED", str(exc)
    except Exception as exc:
        return "ERROR", "%s: %s" % (type(exc).__name__, exc)
    # the mutation write the runner performs after building the replica
    try:
        with open(os.path.join(root, target), "w") as handle:
            handle.write("MUTANT CONTENT\n")
    except OSError as exc:
        return "WRITE-FAILED", str(exc)
    return "WROTE", root


# ── L3 / control needle: the planted link really does let a write escape ───
victim_needle = make_victim("needle")
fc_needle = make_fc("needle")
needle_link = os.path.join(fc_needle, "tests", "victim_link.py")
os.symlink(victim_needle, needle_link)
if not os.path.islink(needle_link):
    print("LOAD-FAIL the planted symlink is not a symlink")
    raise SystemExit(2)
open(needle_link, "w").write("NEEDLE WRITE\n")
escaped = open(victim_needle).read() == "NEEDLE WRITE\n"
open(victim_needle, "w").write("ORIGINAL OUTSIDE CONTENT\n")
if escaped:
    ok("L3: control needle -- a write through the planted link DOES change the file outside the tree, so the escape L1 tests is real on this filesystem")
else:
    bad("L3: a write through the planted link did not reach the outside file, so this station cannot test the escape (the needle is blind)")

# ── L1 the defect: a symlinked mutation target must not write outside ──────
victim = make_victim("escape")
fc = make_fc("escape")
os.symlink(victim, os.path.join(fc, "tests", "victim_link.py"))
kind, detail = drive(build(fc), "tests/victim_link.py")
outside = open(victim).read()
if outside == "ORIGINAL OUTSIDE CONTENT\n":
    ok("L1: driving a SYMLINKED mutation target leaves the file outside the tree untouched (%s: %s), so the runner can never edit the real tree from a replica" % (kind, str(detail)[:110]))
else:
    bad("L1: the mutation write followed the symlink and changed the file OUTSIDE the replica (%s: %s) -- replica_for built a replica whose target is a link, so the mutation edits the real tree (the CON-037 defect)" % (kind, str(detail)[:110]))

# ── L2 positive control: a regular target is still replicated and written ──
fc_ok = make_fc("plain")
kind_ok, detail_ok = drive(build(fc_ok), "tests/test_a.sh")
if kind_ok == "WROTE":
    replica_copy = os.path.join(detail_ok, "tests", "test_a.sh")
    if os.path.isfile(replica_copy) and open(replica_copy).read() == "MUTANT CONTENT\n":
        ok("L2: positive control -- a REGULAR mutation target is replicated and the mutation write lands inside the replica, so L1's refusal is a symlink check and not a replica_for that never builds")
    else:
        bad("L2: the replica copy of a regular target does not carry the mutation write, so the runner cannot mutate at all and L1 proves nothing")
else:
    bad("L2: a regular mutation target was not written (%s: %s) -- this artifact cannot build a replica, so L1 proves nothing" % (kind_ok, str(detail_ok)[:110]))

print("SUMMARY pass=%d fail=%d" % (PASS, FAIL))
raise SystemExit(0 if FAIL == 0 else 1)
PY
)"; RC=$?

printf '%s\n' "$OUT"

if [ "$RC" -eq 2 ]; then
    echo "VERDICT: FAIL the deployed runner could not be driven (rc 2): $(printf '%s' "$OUT" | grep -m1 'LOAD-FAIL' || printf '%s' "$OUT" | head -1)"
    exit 2
fi
if [ "$RC" -eq 0 ]; then
    echo ""
    echo "VERDICT: PASS ($(printf '%s' "$OUT" | grep -c '^PASS ') assertions; python3 $(python3 -I -c 'import sys;print("%d.%d"%sys.version_info[:2])'), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo ""
echo "VERDICT: FAIL ($(printf '%s' "$OUT" | grep -c '^FAIL ') assertions failed)"
exit 1
