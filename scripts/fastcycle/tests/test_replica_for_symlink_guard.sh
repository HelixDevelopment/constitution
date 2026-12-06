#!/usr/bin/env bash
# =============================================================================
# test_replica_for_symlink_guard.sh -- CON-037: replica_for must REFUSE a mutation target that is a SYMLINK in
# the replica, because the runner's mutation write (`open(os.path.join(root, target), "w")`) follows the link and
# edits the real tree, which the runner's own header forbids ("the real tree is never written").
#
# The `replica_for` body (and, once landed, its `_refuse_symlinked_target` helper) is EXTRACTED from the shipped
# runner scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh and driven against a SYNTHETIC FC tree, so no
# symlink is ever planted in the real repository and the shipped code is what runs (no re-implementation).
#
# [RF-plain]         a regular-file target is replicated and written normally (no false positive).
# [RF-inside-link]   a symlink whose resolved target stays INSIDE the replica is still refused (the lexical half):
#                    the write would land on a different replica file than the one the mutant names.
# [RF-followed]      a symlink in cycle/ is FOLLOWED by copytree (symlinks=False), so the replica copy is a regular
#                    file: allowed, and the real tree is untouched (a guard must not fire on the copytree branch).
# [RF-escape-abs]    an ABSOLUTE symlink leaving the replica is refused (the reproduction of the defect).
# [RF-escape-rel]    a RELATIVE symlink leaving the replica is refused.
# [RF-dangling]      a dangling symlink is refused (the lexical check sees it; os.path.realpath cannot).
# [RF-dir-ancestor]  a symlinked DIRECTORY in the replica is refused when the target passes through it (the
#                    resolved check catches a path that is not itself a link).
# [RF-mutation]      paired §1.1 mutation: the extracted replica_for with its guard call removed lets every escape
#                    case through, so the cases above FAIL -- the mutation is killed.
# Exit: 0 every case held; 1 otherwise.
# fastcycle-timeout-s: 120
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FC="$(cd "$HERE/.." && pwd)"
RUNNER="$FC/tests/test_fastcycle_r6_mutations.sh"
[ -f "$RUNNER" ] || { echo "NOT ok [RF-setup] runner not found: $RUNNER"; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT

python3 -I - "$RUNNER" "$WORK" <<'PYEOF'
import ast
import os
import re
import shutil
import sys
import tempfile

RUNNER, WORK = sys.argv[1], sys.argv[2]
PASS = FAIL = 0


def ok(msg):
    global PASS
    PASS += 1
    print("ok " + msg)


def bad(msg):
    global FAIL
    FAIL += 1
    print("NOT ok " + msg)


def extract(name):
    """The source of `def <name>(` from the SHIPPED runner, via ast over the runner's embedded python heredoc."""
    text = open(RUNNER, encoding="utf-8").read()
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
    bad("[RF-setup] replica_for is not in the shipped runner")
    print("SUMMARY pass=%d fail=%d" % (PASS, FAIL))
    sys.exit(1)


def make_fc():
    """A synthetic FC tree: cycle/, lib/, tests/ (the three trees replica_for copies)."""
    fc = tempfile.mkdtemp(prefix="rffc.", dir=WORK)
    for d in ("cycle", "lib", "tests/fixtures"):
        os.makedirs(os.path.join(fc, d))
    open(os.path.join(fc, "cycle", "baseline_replay.sh"), "w").write("REAL CYCLE FILE\n")
    open(os.path.join(fc, "lib", "fc_common.sh"), "w").write("REAL LIB FILE\n")
    open(os.path.join(fc, "tests", "check_safepath_census.py"), "w").write("REAL CENSUS\n")
    open(os.path.join(fc, "tests", "test_a.sh"), "w").write("REAL TEST FILE\n")
    return fc


def make_outside():
    d = tempfile.mkdtemp(prefix="rfout.", dir=WORK)
    open(os.path.join(d, "victim.py"), "w").write("ORIGINAL OUTSIDE CONTENT\n")
    return d


def build(fc, mutate=None):
    """Bind the module globals replica_for reads and exec the EXTRACTED definitions."""
    ns = {"os": os, "shutil": shutil, "tempfile": tempfile, "FC": fc,
          "TESTS": os.path.join(fc, "tests"), "CEN": "tests/check_safepath_census.py"}
    if SRC_HELPER:
        exec(compile(SRC_HELPER, RUNNER, "exec"), ns)
    src = SRC_REPLICA
    if mutate:
        old, new = mutate
        if src.count(old) != 1:
            return None, "the mutation anchor matched %d times: %r" % (src.count(old), old[:60])
        src = src.replace(old, new, 1)
    exec(compile(src, RUNNER, "exec"), ns)
    return ns, None


def drive(cid, fc, target, expect_refusal):
    """Run replica_for(TARGET) and report whether it refused, and whether a write left the replica."""
    ns, why = build(fc)
    if ns is None:
        bad("%s %s" % (cid, why))
        return
    try:
        root = ns["replica_for"](target)
    except SystemExit as ex:
        if expect_refusal:
            ok("%s refused: %s" % (cid, str(ex)[:150]))
        else:
            bad("%s refused a legitimate target: %s" % (cid, str(ex)[:150]))
        return
    except Exception as ex:                                    # noqa: BLE001 - any exception is a defect here
        bad("%s replica_for raised %s: %s" % (cid, type(ex).__name__, ex))
        return
    if expect_refusal:
        copy = os.path.join(root, target)
        leaked = ""
        try:
            open(copy, "w").write("MUTATED BY THE RUNNER\n")
            victim = os.path.join(fc, "..")                  # only used for the diagnostic below
            leaked = "write-through possible: %s -> %s" % (target, os.path.realpath(copy))
        except OSError:
            pass
        bad("%s NOT refused: the replica carries %s (%s)" % (cid, target, leaked))
    else:
        ok("%s replicated without refusal" % cid)


def real_tree(fc):
    return {rel: open(os.path.join(fc, rel)).read() for rel in
            ("cycle/baseline_replay.sh", "lib/fc_common.sh", "tests/test_a.sh")}


# ── [RF-plain] a regular file target ─────────────────────────────────────────────────────────────────────
fc = make_fc()
before = real_tree(fc)
drive("[RF-plain]", fc, "tests/test_a.sh", False)
ns, _ = build(fc)
root = ns["replica_for"]("tests/test_a.sh")
open(os.path.join(root, "tests", "test_a.sh"), "w").write("MUTATED\n")
if real_tree(fc) == before:
    ok("[RF-plain] the write stayed in the replica (real tree unchanged)")
else:
    bad("[RF-plain] the real tree changed on a regular-file target")
shutil.rmtree(root, ignore_errors=True)
shutil.rmtree(fc, ignore_errors=True)

# ── [RF-inside-link] a symlink that resolves INSIDE the replica is still refused (the lexical half): the write
#    would land on a different replica file than the one the mutant names, so the mutation verdict would be
#    meaningless. ────────────────────────────────────────────────
fc = make_fc()
before = real_tree(fc)
os.symlink("test_a.sh", os.path.join(fc, "tests", "link_inside"))
drive("[RF-inside-link]", fc, "tests/link_inside", True)
if real_tree(fc) == before:
    ok("[RF-inside-link] the real tree is unchanged after the refusal")
else:
    bad("[RF-inside-link] the real tree changed")
shutil.rmtree(fc, ignore_errors=True)

# ── [RF-followed] a symlink in cycle/ is FOLLOWED by copytree ────────────────────────────────────────────
fc = make_fc()
outside = make_outside()
before = real_tree(fc)
os.symlink(os.path.join(outside, "victim.py"), os.path.join(fc, "cycle", "linked.sh"))
ns, _ = build(fc)
root = ns["replica_for"]("cycle/linked.sh")
copy = os.path.join(root, "cycle", "linked.sh")
if os.path.islink(copy):
    bad("[RF-followed] the cycle/ copy is a symlink (copytree followed nothing)")
elif open(copy).read() != "ORIGINAL OUTSIDE CONTENT\n":
    bad("[RF-followed] the cycle/ copy does not hold the followed content")
else:
    open(copy, "w").write("MUTATED\n")
    if open(os.path.join(outside, "victim.py")).read() == "ORIGINAL OUTSIDE CONTENT\n" and real_tree(fc) == before:
        ok("[RF-followed] the replica copy is a real file; the write did not reach the outside file")
    else:
        bad("[RF-followed] the write reached the outside file through the followed link")
shutil.rmtree(root, ignore_errors=True)
shutil.rmtree(fc, ignore_errors=True)
shutil.rmtree(outside, ignore_errors=True)

# ── the escape cases ─────────────────────────────────────────────────────────────────────────────────────
def escape_case(cid, plant, target):
    fc = make_fc()
    outside = make_outside()
    plant(fc, outside)
    drive(cid, fc, target, True)
    shutil.rmtree(fc, ignore_errors=True)
    shutil.rmtree(outside, ignore_errors=True)


escape_case("[RF-escape-abs]", lambda fc, out: os.symlink(os.path.join(out, "victim.py"),
                                                        os.path.join(fc, "tests", "zz_probe")), "tests/zz_probe")
escape_case("[RF-escape-rel]", lambda fc, out: os.symlink(os.path.relpath(os.path.join(out, "victim.py"),
                                                                        os.path.join(fc, "tests")),
                                                        os.path.join(fc, "tests", "zz_probe")), "tests/zz_probe")
escape_case("[RF-dangling]", lambda fc, out: os.symlink("/nonexistent/target/does/not/exist",
                                                       os.path.join(fc, "tests", "zz_probe")), "tests/zz_probe")
escape_case("[RF-dir-ancestor]", lambda fc, out: os.symlink(out, os.path.join(fc, "tests", "subd")),
            "tests/subd/victim.py")

# ── [RF-mutation] paired §1.1 mutation: the guard call removed ───────────────────────────────────────────
fc = make_fc()
outside = make_outside()
os.symlink(os.path.join(outside, "victim.py"), os.path.join(fc, "tests", "zz_probe"))
anchor = "        _refuse_symlinked_target(root, target)\n"
ns, why = build(fc, (anchor, "        pass  # CON-037 mutant: the guard call removed\n")) if SRC_HELPER else (None, "no guard in the shipped replica_for")
if ns is None:
    bad("[RF-mutation] %s" % why)
else:
    try:
        root = ns["replica_for"]("tests/zz_probe")
        copy = os.path.join(root, "tests", "zz_probe")
        open(copy, "w").write("MUTATED BY THE MUTANT\n")
        if open(os.path.join(outside, "victim.py")).read() != "ORIGINAL OUTSIDE CONTENT\n":
            ok("[RF-mutation] the guard-less replica_for writes out of the replica: the mutation is killed by the "
               "escape cases above")
        else:
            bad("[RF-mutation] the guard-less replica_for still does not write through: the escape cases cannot be "
                "killed by this mutation (they may be passing vacuously)")
        shutil.rmtree(root, ignore_errors=True)
    except SystemExit as ex:
        bad("[RF-mutation] the mutant refused: %s" % str(ex)[:120])
shutil.rmtree(fc, ignore_errors=True)
shutil.rmtree(outside, ignore_errors=True)

print("SUMMARY pass=%d fail=%d" % (PASS, FAIL))
sys.exit(0 if FAIL == 0 else 1)
PYEOF
