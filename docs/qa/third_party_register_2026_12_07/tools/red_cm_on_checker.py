#!/usr/bin/env python3
"""red_cm_on_checker.py -- shows which test cases kill each reviewer round-4 code mutant CM1-CM15 on a given checker.

Purpose
  The round-4 reviewer's code mutants CM1-CM15 (copied verbatim below from the reviewer harness
  r4_mutants.py, part "code") are text replacements in the ROUND-4 checker. This tool runs the given
  hermetic test against the unmutated checker (baseline: the set F0 of failing cases) and against
  each mutant (set F). A mutant is KILLED-BY-CASE when F - F0 is not empty: at least one case that
  passes on the unmutated checker fails on the mutant. The tool prints those cases, so the case that
  pins each mutant is named, not inferred. Used for the round-5 RED: the round-5 test against the
  round-4 checker (where the new structural cases already fail, so a bare exit code would prove
  nothing).
Usage
  red_cm_on_checker.py <checker.py> <test.sh>
  The test is copied next to a copy of the checker (CHECKER_UNDER_TEST points at the copy); all
  copies live in one temporary directory that is removed on exit.
Outputs
  sha256 of the checker and the test, the baseline summary, one line per mutant, a RESULT line.
Exit
  0 every mutant is KILLED-BY-CASE or reported STALE with its reason; 1 a mutant survives; 64 usage.
Evidence class
  gate-logic only (section 11.4.289(C)(2)): the test's online cases use a git double.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile

for _v in ("GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY "
           "GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE").split():
    os.environ.pop(_v, None)

# verbatim from the reviewer harness r4_mutants.py (CODE), round 4, 2026-12-08
CODE = [
    ("CM1 glob may carry a line range", [('            if lo:\n                return [], "a glob cannot carry a line range"',
                                          '            if False:\n                return [], "a glob cannot carry a line range"')]),
    ("CM2 prose dedupe ignores the range", [("or word in seen:", "or RANGE_SUFFIX.sub(\"\", word) in seen:"),
                                            ("        seen.add(word)", "        seen.add(RANGE_SUFFIX.sub(\"\", word))")]),
    ("CM3 SUMS line matched by basename", [("                    if name == rel:",
                                            "                    if posixpath.basename(name) == posixpath.basename(rel):")]),
    ("CM4 range-only cited files skip SUMS", [("    for path in sorted({p for p, _, _ in cited.values()}):",
                                              "    for path in sorted({p for p, lo, _ in cited.values() if lo is None}):")]),
    ("CM5 TP rows dropped from the prose scan", [('            line = " | ".join(cells)\n', "            continue\n")]),
    ("CM6 duplicate register columns accepted", [('report(len(set(cols)) == len(cols), "register header columns',
                                                  'report(True, "register header columns')]),
    ("CM7 link with a fragment skipped", [('or link.startswith("#"):', 'or "#" in link:')]),
    ("CM8 only the first Evidence item checked", [('for item_text in cells[idx["Evidence"]].split(";"):',
                                                   'for item_text in cells[idx["Evidence"]].split(";")[:1]:')]),
    ("CM9 a range hashed as the whole file", [("        if lo is None:\n            return sha256_bytes(data)",
                                               "        if True:\n            return sha256_bytes(data)")]),
    ("CM10 prose ranges stripped before the check", [('words = [w.rstrip(".:") for w in PROSE_SPLIT.split(text) if w]',
                                                      'words = [RANGE_SUFFIX.sub("", w.rstrip(".:")) for w in PROSE_SPLIT.split(text) if w]')]),
    ("CM11 TSV evidence may carry a range", [("ok = bool(units) and units[0][2] is None and len(units) == 1",
                                              "ok = bool(units) and len(units) == 1")]),
    ("CM12 online mode never probes and reports PASS", [("    if args.offline:\n        for tp, owner, name in gh:",
                                                         "    if True:\n        for tp, owner, name in gh:")]),
    ("CM13 probe timeouts ignored (online)", [("    if timeouts:", "    if False:")]),
    ("CM14 prose input always 'tracked'", [('ok = RANGE_SUFFIX.sub("", word) in tree.fileset', "ok = True")]),
    ("CM15 repo_exists ignores empty ls-remote output", [("return r.returncode == 0 and bool(r.stdout.strip())",
                                                          "return r.returncode == 0")]),
]


def failing(tdir, env):
    r = subprocess.run(["bash", os.path.join(tdir, "test.sh")], capture_output=True, text=True,
                       env=dict(env, CHECKER_UNDER_TEST=os.path.join(tdir, "checker.py")))
    fails = {l[8:].split(" (exit")[0] for l in r.stdout.splitlines() if l.startswith("FAIL    ")}
    summary = (r.stdout.strip().splitlines() or [""])[-1]
    return fails, summary


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 64
    checker, test = sys.argv[1], sys.argv[2]
    src = open(checker).read()
    print("checker sha256=%s" % hashlib.sha256(src.encode()).hexdigest())
    print("test    sha256=%s" % hashlib.sha256(open(test, "rb").read()).hexdigest())
    ok_all = True
    with tempfile.TemporaryDirectory(prefix="red_cm_") as parent:
        env = dict(os.environ, TMPDIR=parent)

        def setup(text):
            t = tempfile.mkdtemp(dir=parent)
            open(os.path.join(t, "checker.py"), "w").write(text)
            shutil.copy(test, os.path.join(t, "test.sh"))
            return t

        f0, s0 = failing(setup(src), env)
        print("baseline (unmutated): %s; %d failing cases" % (s0, len(f0)))
        for name, reps in CODE:
            stale = [o[:40] for o, _ in reps if src.count(o) != 1]
            if stale:
                print("%-50s STALE (text not found once: %s)" % (name, stale))
                continue
            text = src
            for o, n in reps:
                text = text.replace(o, n)
            f, s = failing(setup(text), env)
            new = sorted(f - f0)
            killed = bool(new)
            ok_all = ok_all and killed
            print("%-50s %-15s %s | killed by: %s" % (name, "KILLED-BY-CASE" if killed else "SURVIVED", s,
                                                     "; ".join(new) or "none"))
    print("RESULT: %s" % ("every mutant killed by a named case" if ok_all else "a mutant SURVIVED"))
    return 0 if ok_all else 1


if __name__ == "__main__":
    sys.exit(main())
