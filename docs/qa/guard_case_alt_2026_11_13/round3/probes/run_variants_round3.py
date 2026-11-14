"""run_mut.py - run the case-alternation test against every mutant guard, 2 at a time, and summarise.

Usage: python3 -I run_mut.py TEST_FILE MUTANT_DIR OUT_DIR [ID ...]   (no ids: every *.py in MUTANT_DIR)
Each mutant: GUARD=<mutant> CASEALT_JOBS=1 python3 -I TEST_FILE, output OUT_DIR/<id>.txt.
Killed = exit status not 0; the first FAIL line is reported. Writes OUT_DIR/summary.tsv.
"""
import concurrent.futures
import os
import subprocess
import sys


def one(test, mdir, out, mid):
    env = dict(os.environ, GUARD=os.path.join(mdir, mid + ".py"), CASEALT_JOBS="1")
    p = subprocess.run(["nice", "-n", "10", sys.executable, "-I", test], env=env, capture_output=True, text=True,
                       timeout=3600)
    text = p.stdout + p.stderr
    with open(os.path.join(out, mid + ".txt"), "w", encoding="utf-8") as fh:
        fh.write(text + "\nexit=%d\n" % p.returncode)
    first = next((ln for ln in text.splitlines() if ln.startswith("FAIL")), "")
    last = next((ln for ln in reversed(text.splitlines()) if ln.startswith("case-alternation tests")), "")
    return mid, p.returncode, last, first[:220]


def main():
    test, mdir, out = sys.argv[1:4]
    ids = sys.argv[4:] or sorted(f[:-3] for f in os.listdir(mdir) if f.endswith(".py"))
    os.makedirs(out, exist_ok=True)
    rows = []
    with concurrent.futures.ThreadPoolExecutor(2) as ex:
        for r in ex.map(lambda m: one(test, mdir, out, m), ids):
            rows.append(r)
            print("%s\t%s\t%s\t%s" % (r[0], "killed" if r[1] else "SURVIVED", r[2], r[3]), flush=True)
    with open(os.path.join(out, "summary.tsv"), "w", encoding="utf-8") as fh:
        for r in rows:
            fh.write("%s\t%s\t%s\t%s\n" % (r[0], "killed" if r[1] else "SURVIVED", r[2], r[3]))


if __name__ == "__main__":
    main()
