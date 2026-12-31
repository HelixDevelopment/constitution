#!/usr/bin/env python3
"""WP-S2 risk-tier router (UNWIRED): changed paths -> tier T0..T3 from a tracked map.

Prints `<tier>\t<path count>\t<deciding path>\t<reason>` and exits 0, or `BLIND\t<reason>` and exits 2.
Nothing imports or calls this tool; it relaxes no review or landing rule.
Input: EXACTLY ONE of `-` (stdin, one path per line), `--paths-file F`, or `--diff A B` (both refs resolved with
git rev-parse --verify to commits, then git diff --name-only -z --no-renames A B --).
Map: `--map F` or `--map-from-git REF` (the base map, `git cat-file blob REF:config/review_risk_tiers.tsv`; the two are
mutually exclusive), else env RISK_TIER_MAP, else config/review_risk_tiers.tsv next to this tree. An explicit flag always
beats the env var. An empty flag value is a usage error. Exit: 0 tier, 2 BLIND, 64 usage error. See docs/scripts/risk_tier.md.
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
        rx = glob_re(f[0])
        # T3 (protected) rows also match case-insensitively, so `Gates/` or `Safe_rm` spellings cannot lower a path.
        rci = re.compile(rx.pattern, re.IGNORECASE) if f[1] == "T3" else None
        rules.append((rx, rci, f[1], f[2]))
    if not rules:
        raise Blind("map has no rules")
    return rules


def norm(p):
    if not p or "\0" in p or "\n" in p or "\r" in p or "\\" in p or p.startswith("/"):
        raise Blind("unusable path %r" % p)
    if p != p.strip():
        raise Blind("unusable path %r" % p)
    if any(seg in ("", ".", "..") for seg in p.split("/")):
        raise Blind("unusable path %r" % p)
    return p


def classify(paths, rules):
    """-> (tier, deciding path, reason). Highest tier wins; no matching rule is T3 (unknown)."""
    paths = sorted({norm(p) for p in paths if p != ""})
    if not paths:
        raise Blind("empty diff")
    best = (-1, "", "")
    for p in paths:
        t, why = 3, "unknown path"
        hits = [(TIERS.index(tt), r) for rx, rci, tt, r in rules if rx.match(p) or (rci is not None and rci.match(p))]
        if hits:
            t, why = max(hits, key=lambda h: h[0])
        if t > best[0]:
            best = (t, p, why)
    return TIERS[best[0]], best[1], best[2], len(paths)


def read_text(path, errors="strict"):
    try:
        with open(path, encoding="utf-8", errors=errors) as fh:
            return fh.read()
    except (OSError, UnicodeDecodeError) as e:
        raise Blind("cannot read %s: %s" % (path, e.__class__.__name__))


def resolve_commit(ref):
    if ref == "" or ref.startswith("-") or "\n" in ref or "\0" in ref:
        raise Blind("unusable ref %r" % ref)
    sha = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").strip()
    if not re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", sha):
        raise Blind("ref %r is not a commit" % ref)
    return sha


def git(*a):
    # Ambient git state must not change what is listed: drop every GIT_* variable (GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE,
    # GIT_CONFIG_COUNT/KEY_n/VALUE_n ...) and ignore the system and global config files.
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    env["GIT_CONFIG_GLOBAL"] = os.devnull
    r = subprocess.run(("git",) + a, capture_output=True, env=env)
    if r.returncode != 0:
        raise Blind("git %s failed" % a[0])
    return r.stdout.decode("utf-8", "surrogateescape")


class Parser(argparse.ArgumentParser):
    def error(self, message):
        sys.stderr.write("usage error: %s\n" % message)
        sys.exit(64)


def main(argv):
    try:
        sys.stdout.reconfigure(errors="backslashreplace")
    except (AttributeError, ValueError):
        pass
    ap = Parser(description=__doc__.splitlines()[0])
    ap.add_argument("src", nargs="?", help="'-' = read paths from stdin")
    ap.add_argument("--paths-file")
    ap.add_argument("--diff", nargs=2, metavar=("A", "B"))
    ap.add_argument("--map")
    ap.add_argument("--map-from-git", metavar="REF")
    a = ap.parse_args(argv)
    for name in ("paths_file", "map", "map_from_git"):
        if getattr(a, name) is not None and getattr(a, name) == "":
            ap.error("--%s needs a non-empty value" % name.replace("_", "-"))
    if a.diff is not None and "" in a.diff:
        ap.error("--diff needs two non-empty refs")
    if a.src is not None and a.src != "-":
        ap.error("the only positional argument is '-'")
    if (a.map is not None) and (a.map_from_git is not None):
        ap.error("--map and --map-from-git are mutually exclusive")
    nsrc = sum(x is not None for x in (a.src, a.paths_file, a.diff))
    if nsrc != 1:
        ap.error("give exactly one input source (-, --paths-file or --diff), got %d" % nsrc)
    try:
        if a.map_from_git is not None:
            if a.map_from_git.startswith("-"):
                raise Blind("unusable ref %r" % a.map_from_git)
            mtext = git("cat-file", "blob", "%s:%s" % (a.map_from_git, MAP_REL))
        else:
            mpath = a.map
            if mpath is None:
                mpath = os.environ.get("RISK_TIER_MAP")
            if mpath is None:
                mpath = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", MAP_REL)
            mtext = read_text(mpath)
        rules = parse_map(mtext)
        sep = "\n"
        if a.diff is not None:
            shas = [resolve_commit(ref) for ref in a.diff]
            raw = git("diff", "--name-only", "-z", "--no-renames", "--no-relative", "--ignore-submodules=none",
                      shas[0], shas[1], "--")
            sep = "\0"
        elif a.paths_file is not None:
            raw = read_text(a.paths_file, "surrogateescape")
        else:
            raw = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
        tier, path, why, n = classify(raw.split(sep), rules)
    except Blind as e:
        print("BLIND\t%s" % e)
        return 2
    except Exception as e:  # fail closed: any unexpected failure is BLIND, never a crash or a tier
        print("BLIND\tinternal error %s" % e.__class__.__name__)
        return 2
    print("%s\t%d\t%s\t%s" % (tier, n, path, why))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
