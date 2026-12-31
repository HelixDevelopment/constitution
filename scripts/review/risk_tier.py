#!/usr/bin/env python3
"""WP-S2 risk-tier router (UNWIRED): changed paths -> tier T0..T3 from a tracked map.

Prints `<tier>\t<path count>\t<deciding path>\t<reason>` and exits 0, or `BLIND\t<reason>` and exits 2.
Nothing imports or calls this tool; it relaxes no review or landing rule.
Input: `-` (stdin, one path per line), `--paths-file F`, or `--diff A B` (git diff --name-only --no-renames A B).
Map: env RISK_TIER_MAP, else `--map F`, else `--map-from-git REF` (the base map, `git show REF:config/review_risk_tiers.tsv`),
else config/review_risk_tiers.tsv next to this tree. See docs/scripts/risk_tier.md.
"""
import argparse
import os
import re
import subprocess
import sys

TIERS = ("T0", "T1", "T2", "T3")
MAP_REL = "config/review_risk_tiers.tsv"


class Blind(Exception):
    pass


def glob_re(g):
    out, i = [], 0
    while i < len(g):
        if g.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif g.startswith("**", i):
            out.append(".*")
            i += 2
        elif g[i] == "*":
            out.append("[^/]*")
            i += 1
        else:
            out.append(re.escape(g[i]))
            i += 1
    return re.compile("^" + "".join(out) + "$")


def parse_map(text):
    rules = []
    for n, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        f = line.split("\t")
        if len(f) != 3 or f[1] not in TIERS or not f[0] or not f[2].strip():
            raise Blind("malformed map line %d" % n)
        rules.append((glob_re(f[0]), f[1], f[2]))
    if not rules:
        raise Blind("map has no rules")
    return rules


def norm(p):
    if not p or "\0" in p or "\\" in p or p.startswith("/"):
        raise Blind("unusable path %r" % p)
    if p.startswith("./"):
        p = p[2:]
    if any(seg in ("", "..") for seg in p.split("/")):
        raise Blind("unusable path %r" % p)
    return p


def classify(paths, rules):
    """-> (tier, deciding path, reason). Highest tier wins; no matching rule is T3 (unknown)."""
    paths = sorted({norm(p.strip()) for p in paths if p.strip()})
    if not paths:
        raise Blind("empty diff")
    best = (-1, "", "")
    for p in paths:
        t, why = 3, "unknown path"
        hits = [(TIERS.index(tt), r) for rx, tt, r in rules if rx.match(p)]
        if hits:
            t, why = max(hits, key=lambda h: h[0])
        if t > best[0]:
            best = (t, p, why)
    return TIERS[best[0]], best[1], best[2], len(paths)


def read_text(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except (OSError, UnicodeDecodeError) as e:
        raise Blind("cannot read %s: %s" % (path, e.__class__.__name__))


def git(*a):
    r = subprocess.run(("git",) + a, capture_output=True, text=True)
    if r.returncode != 0:
        raise Blind("git %s failed" % a[0])
    return r.stdout


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("src", nargs="?", help="'-' = read paths from stdin")
    ap.add_argument("--paths-file")
    ap.add_argument("--diff", nargs=2, metavar=("A", "B"))
    ap.add_argument("--map")
    ap.add_argument("--map-from-git", metavar="REF")
    a = ap.parse_args(argv)
    try:
        if a.map_from_git:
            mtext = git("show", "%s:%s" % (a.map_from_git, MAP_REL))
        else:
            mpath = os.environ.get("RISK_TIER_MAP") or a.map or os.path.join(
                os.path.dirname(os.path.abspath(__file__)), "..", "..", MAP_REL)
            mtext = read_text(mpath)
        rules = parse_map(mtext)
        if a.diff:
            raw = git("diff", "--name-only", "--no-renames", a.diff[0], a.diff[1])
        elif a.paths_file:
            raw = read_text(a.paths_file)
        elif a.src == "-":
            raw = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
        else:
            raise Blind("no input given")
        tier, path, why, n = classify(raw.split("\n"), rules)
    except Blind as e:
        print("BLIND\t%s" % e)
        return 2
    print("%s\t%d\t%s\t%s" % (tier, n, path, why))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
