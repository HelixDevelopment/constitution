#!/usr/bin/env python3
"""tests/sync/test_exit0_s1_mutations.py -- paired mutations of CON-537 exit-0 slice S1 (the identity / class-map layer).

Each mutant is ONE textual change of the engine (its anchor must occur exactly once, else the harness fails: a mutant
that silently does not apply must never count as killed). The mutated engine is written to a scratch directory and
tests/sync/test_exit0_s1.py runs against it (SYNC_ENGINE_PY). KILLED = that suite exits non-zero. A survivor makes this
file exit 1 unless it is listed in EQUIVALENT with its proof. ME01-ME10 are the author's mutants; RMR1-RMR3 are
reviewer-style mutants (a reviewer's first moves: drop a boundary, swap a comparison, make a default permissive).
Usage: python3 -I tests/sync/test_exit0_s1_mutations.py [--only ME01,RMR2]      Classification: universal (section 11.4.17).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
SUITE = os.path.join(HERE, "test_exit0_s1.py")

MUTANTS = [
    ("ME01", "ctime put into the identity", "return (kind_of_mode(st.st_mode), st.st_ino, st.st_mtime_ns, st.st_size, st.st_mode)",
     "return (kind_of_mode(st.st_mode), st.st_ino, st.st_mtime_ns, st.st_size, st.st_mode, st.st_ctime_ns)"),
    ("ME02", "mtime dropped from the identity", "return (kind_of_mode(st.st_mode), st.st_ino, st.st_mtime_ns, st.st_size, st.st_mode)",
     "return (kind_of_mode(st.st_mode), st.st_ino, 0, st.st_size, st.st_mode)"),
    ("ME03", "size dropped from the identity", "return (kind_of_mode(st.st_mode), st.st_ino, st.st_mtime_ns, st.st_size, st.st_mode)",
     "return (kind_of_mode(st.st_mode), st.st_ino, st.st_mtime_ns, 0, st.st_mode)"),
    ("ME04", "the parent walk follows a symlink parent", '        if k != "dir":\n            return {"q": "symlink" if k == "symlink" else "nondir"',
     '        if k not in ("dir", "symlink"):\n            return {"q": "symlink" if k == "symlink" else "nondir"'),
    ("ME05", "the class map ignores core.fileMode", '    if c == "x" and not cmap[0]:', '    if c == "x" and False:'),
    ("ME06", "the class map ignores core.symlinks", '    if c == "l" and not cmap[1]:', '    if c == "l" and False:'),
    ("ME07", "gitlinks dropped from the affected set", 'elif gitlinks and len(bits) == 3 and bits[1] == b"commit" and path:',
     'elif False and len(bits) == 3 and bits[1] == b"commit" and path:'),
    ("ME08", "age from mtime only", "return now - max(mtime_ns, ctime_ns)", "return now - mtime_ns"),
    ("ME09", "a negative age is not young", "return age_ns < RACY_WINDOW_NS", "return 0 <= age_ns < RACY_WINDOW_NS"),
    ("ME10", "over the snapshot bound still available", "if len(present) > SNAPSHOT_MAX:", "if len(present) > SNAPSHOT_MAX * 10**6:"),
    ("ME11", "an unanswered class-map read defaults to true", "    if not res.answered:\n        return None\n    vals =",
     "    if not res.answered:\n        return (True, True)\n    vals ="),
    ("ME12", "mode-only difference never affects the path", "return None if ent is None else (entry_class(ent[0], cmap) or ent[0], ent[1])",
     "return None if ent is None else ent[1]"),
    ("ME13", "snapshot of absent-in-index paths too", "present = [p for p in affected if p in index_map]", "present = list(affected)"),
    ("ME14", "no re-check of unanswered calls before the write (F-A1)",
     "    if r.unresolved_for(p):  # a read made since step 0", "    if False:  # a read made since step 0"),
    ("RMR4", "RV1: first config value wins", '    for rec in res.out.split("\\0"):\n        k, _, v = rec.partition("\\n")',
     '    for rec in reversed(res.out.split("\\0")):\n        k, _, v = rec.partition("\\n")'),
    ("RMR5", "RV2: now_ns 1.5 s ahead", "return int(d.timestamp()) * 10**9 + d.microsecond * 1000",
     "return int(d.timestamp()) * 10**9 + d.microsecond * 1000 + 1500000000"),
    ("RMR6", "RV3: bound counts affected not present paths", "if len(present) > SNAPSHOT_MAX:", "if len(affected) > SNAPSHOT_MAX:"),
    ("R2M1", "the no-answer check moved to after begin_write (leaves the marker, R2-1)",
     '    if r.unresolved_for(p):  # a read made since step 0 (the snapshot\'s) did not answer: the repo is never written (CON-537 S1 review F-A1)\n        rec["actions"].append({"op": "none", "why": "unresolved:pre-write-read", "for": op})\n        return "no-answer"\n    tok, why = begin_write(r, gitdir, op, target, pre_hidden=pre_enc)\n',
     '    tok, why = begin_write(r, gitdir, op, target, pre_hidden=pre_enc)\n    if r.unresolved_for(p):\n        rec["actions"].append({"op": "none", "why": "unresolved:pre-write-read", "for": op})\n        return "no-answer"\n'),
    ("RMR1", "racy boundary off by one window (<=)", "return age_ns < RACY_WINDOW_NS", "return age_ns <= RACY_WINDOW_NS"),
    ("RMR2", "usable timestamps: zero allowed", "return mtime_ns > 0 and ctime_ns > 0", "return mtime_ns >= 0 and ctime_ns >= 0"),
    ("RMR3", "snapshot taken for stage-pin too (outside the work-tree branch)",
     "        pre_snap.append(snapshot_before_write(r, repo, pre_index[0] if pre_index else \"\", target))  # S1; S2b: read by the exit-0 verdict\n",
     "        pass\n    pre_snap.append(snapshot_before_write(r, repo, pre_index[0] if pre_index else \"\", target))  # S1; S2b: read by the exit-0 verdict\n"),
]
EQUIVALENT = {}


def main(argv):
    only = None
    if len(argv) > 1 and argv[1] == "--only":
        only = set(argv[2].split(","))
    src = open(ENGINE).read()
    scratch = tempfile.mkdtemp(prefix="con537s1m.")
    survivors, killed, bad = [], 0, []
    try:
        for mid, why, old, new in MUTANTS:
            if only and mid not in only:
                continue
            if src.count(old) != 1:
                bad.append((mid, src.count(old)))
                continue
            mp = os.path.join(scratch, mid + ".py")
            with open(mp, "w") as fh:
                fh.write(src.replace(old, new))
            env = dict(os.environ, SYNC_ENGINE_PY=mp)
            # host-limit: test-fixture per-command wall-clock cap of 600 s on this one fixture invocation so a hang fails the test, not the suite
            p = subprocess.run([sys.executable, "-I", SUITE], env=env, capture_output=True, timeout=600)
            if p.returncode != 0:
                killed += 1
                print("%s KILLED   %s" % (mid, why))
            elif mid in EQUIVALENT:
                print("%s EQUIVALENT %s (%s)" % (mid, why, EQUIVALENT[mid]))
            else:
                survivors.append(mid)
                print("%s SURVIVED %s" % (mid, why))
    finally:
        if os.path.basename(scratch).startswith("con537s1m."):
            shutil.rmtree(scratch, ignore_errors=True)
    for mid, n in bad:
        print("%s ANCHOR-ERROR: anchor occurs %d times" % (mid, n))
    print("mutants: %d killed, %d survived, %d anchor errors" % (killed, len(survivors), len(bad)))
    return 1 if survivors or bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
