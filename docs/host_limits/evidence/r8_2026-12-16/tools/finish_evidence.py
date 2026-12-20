#!/usr/bin/env python3
"""finish_evidence.py <evidence dir> <check log>

Review r7 evidence, second step after sanitise_copy.py. Every copied script (*.sh, *.bash, *.py) gets a `.txt` suffix
so that the repository's script gates (which select tracked files by extension) do not treat an evidence copy as a
shipped script; the old and new names are written to RENAMED.tsv. Then the user name is scanned for again over the
final tree, with controls (§11.4.273):
  needle    a planted file holding the user name, scanned by the same function, is reported (the scan can see);
  negative  the user name occurs 0 times in the final tree.
Exit 0 clean, 1 the user name is left, 2 blind (a control failed or the directory is missing).
The user name is read at run time and never written in this file or in its output.
"""
import getpass
import os
import sys
import tempfile

SUFFIXES = (".sh", ".bash", ".py")


def scan(root, needle):
    hits = []
    for d, _dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            with open(p, "rb") as fh:
                n = fh.read().count(needle.encode())
            if n:
                hits.append((os.path.relpath(p, root), n))
    return hits


def main():
    if len(sys.argv) != 3:
        print("usage: finish_evidence.py <evidence dir> <check log>", file=sys.stderr)
        return 2
    root, logp = sys.argv[1:]
    user = getpass.getuser()
    if not user or not os.path.isdir(root):
        print("BLIND: no user name or no evidence directory", file=sys.stderr)
        return 2
    renamed = []
    for d, _dirs, files in os.walk(root):
        for f in sorted(files):
            if f.endswith(SUFFIXES):
                old = os.path.join(d, f)
                new = old + ".txt"
                if os.path.exists(new):
                    print(f"BLIND: target exists: {os.path.relpath(new, root)}", file=sys.stderr)
                    return 2
                os.rename(old, new)
                renamed.append((os.path.relpath(old, root), os.path.relpath(new, root)))
    renamed.sort()
    with open(os.path.join(root, "RENAMED.tsv"), "w", encoding="utf-8") as fh:
        fh.write("copied as\tstored as\n")
        for a, b in renamed:
            fh.write(f"{a}\t{b}\n")
    out = [f"renamed: {len(renamed)} script copies got a .txt suffix (RENAMED.tsv)"]
    left_scripts = [os.path.relpath(os.path.join(d, f), root) for d, _x, fs in os.walk(root) for f in fs
                    if f.endswith(SUFFIXES)]
    out.append(f"scripts left with a script suffix: {len(left_scripts)}")
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(logp))) as t:
        with open(os.path.join(t, "needle.txt"), "w", encoding="utf-8") as fh:
            fh.write(f"planted {user}\n")
        needle_hits = scan(t, user)
    out.append(f"needle: planted file reported by the scan: {len(needle_hits)} file(s)")
    left = scan(root, user)
    out.append(f"negative: the user name left in the final tree: {sum(n for _f, n in left)} occurrence(s) in "
               f"{len(left)} file(s)")
    for f, n in left:
        out.append(f"LEFT {f} {n}")
    if len(needle_hits) != 1:
        out.append("VERDICT: BLIND (the needle was not seen)")
        rc = 2
    elif left or left_scripts:
        out.append("VERDICT: FAIL")
        rc = 1
    else:
        out.append("VERDICT: CLEAN")
        rc = 0
    text = "\n".join(out).replace(user, "<U>") + "\n"
    with open(logp, "w", encoding="utf-8") as fh:
        fh.write(text)
    print(text, end="")
    return rc


sys.exit(main())
