#!/usr/bin/env python3
"""sanitise_copy.py <src dir> <dst dir> <manifest> <check log>

Review r7 evidence copy. Copies every path the manifest lists (one relative path or glob per line, `#` comments) from
<src dir> to <dst dir>, rewriting the local home directory to /home/<U> and any other occurrence of the local user
name to <U>. The home directory and the user name are read at run time (never written in this file).

Controls (§11.4.273), all written to <check log>:
  positive  the sources contain the user name at least once (the rewrite has something to do);
  needle    a planted file holding the user name, scanned by the same scan function, is reported (the scan can see);
  negative  after the copy, the scan of <dst dir> finds the user name 0 times.
Exit 0 clean, 1 the user name is left in the copy, 2 blind (a control failed, a file is not UTF-8 text, or the
manifest names nothing).
"""
import getpass
import glob
import os
import shutil
import sys
import tempfile


def scan(root, needle):
    hits = []
    for d, _dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            with open(p, "rb") as fh:
                data = fh.read()
            n = data.count(needle.encode())
            if n:
                hits.append((os.path.relpath(p, root), n))
    return hits


def main():
    if len(sys.argv) != 5:
        print("usage: sanitise_copy.py <src> <dst> <manifest> <check log>", file=sys.stderr)
        return 2
    src, dst, manifest, logp = sys.argv[1:]
    user = getpass.getuser()
    home = os.path.realpath(os.path.expanduser("~"))
    out = []
    if not user or not home or home == "/" or user not in home:
        print("BLIND: user name or home directory not resolved", file=sys.stderr)
        return 2
    paths = []
    with open(manifest, encoding="utf-8") as fh:
        for ln in fh:
            ln = ln.strip()
            if not ln or ln.startswith("#"):
                continue
            got = sorted(glob.glob(os.path.join(src, ln), recursive=True))
            got = [g for g in got if os.path.isfile(g) and "__pycache__" not in g]
            if not got:
                print(f"BLIND: manifest line matches nothing: {ln}", file=sys.stderr)
                return 2
            paths.extend(got)
    paths = sorted(set(paths))
    pos = 0
    for p in paths:
        rel = os.path.relpath(p, src)
        with open(p, "rb") as fh:
            raw = fh.read()
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            print(f"BLIND: not UTF-8 text: {rel}", file=sys.stderr)
            return 2
        pos += text.count(user)
        text = text.replace(home, "/home/<U>").replace(user, "<U>")
        q = os.path.join(dst, rel)
        os.makedirs(os.path.dirname(q), exist_ok=True)
        with open(q, "w", encoding="utf-8", newline="") as fh:
            fh.write(text)
        shutil.copymode(p, q)
    out.append(f"files copied: {len(paths)}")
    out.append(f"positive: the user name occurs {pos} times in the copied sources")
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(logp))) as t:
        with open(os.path.join(t, "needle.txt"), "w", encoding="utf-8") as fh:
            fh.write(f"planted {home}/x\n")
        needle_hits = scan(t, user)
    out.append(f"needle: planted file reported by the scan: {len(needle_hits)} file(s)")
    left = scan(dst, user)
    out.append(f"negative: the user name left in the copy: {sum(n for _f, n in left)} occurrence(s) in {len(left)} file(s)")
    for f, n in left:
        out.append(f"LEFT {f} {n}")
    rc = 0
    if pos == 0 or len(needle_hits) != 1:
        out.append("VERDICT: BLIND (a control did not see what it must)")
        rc = 2
    elif left:
        out.append("VERDICT: FAIL (user name left in the copy)")
        rc = 1
    else:
        out.append("VERDICT: CLEAN")
    with open(logp, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out).replace(user, "<U>") + "\n")
    print("\n".join(out).replace(user, "<U>"))
    return rc


sys.exit(main())
