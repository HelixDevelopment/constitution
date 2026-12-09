#!/usr/bin/env python3
"""Reviewer-authored fabrication check for a TP-NN third-party candidate register.

For every `| TP-NN |` table row it checks:
  * every evidence token that looks like a file path resolves to a file tracked at
    HEAD of the given repository (exact path, or a unique basename match);
  * every `github.com/<owner>/<repo>` upstream answers `git ls-remote` (read-only,
    anonymous, bounded by a timeout).
It runs its own controls first (a known-present path and repo must be found, a
fabricated path and repo must not be) and refuses to report if a control fails.

Exit: 0 every row resolved, 1 at least one unresolved token, 2 the instrument is
blind (a control failed or the register cannot be parsed). 2 is never a pass.
Usage: check_tp_register.py <repo_root> <register_md>
"""
import os
import re
import subprocess
import sys

PATH_TOKEN = re.compile(r"[A-Za-z0-9_./*~-]+\.(?:md|tsv|py|err|json|sh)(?::~?[0-9]+(?:-[0-9]+)?)?")
GH_TOKEN = re.compile(r"github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)")


def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True, check=True)
    return [p for p in out.stdout.decode("utf-8", "replace").split("\0") if p]


def resolve_path(token, files, fileset):
    path = re.sub(r":~?[0-9]+(?:-[0-9]+)?$", "", token)
    if "*" in path:
        prefix = path.split("*", 1)[0]
        return any(f.startswith(prefix) for f in files)
    if path in fileset:
        return True
    base = os.path.basename(path)
    if "/" in path:
        return False
    return sum(1 for f in files if os.path.basename(f) == base) == 1


def repo_exists(owner, name):
    url = "https://github.com/%s/%s" % (owner, name.rstrip(".,);"))
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false")
    try:
        r = subprocess.run(["git", "ls-remote", "--heads", url], capture_output=True,
                           timeout=30, env=env)
    except subprocess.TimeoutExpired:
        return None
    return r.returncode == 0 and bool(r.stdout.strip())


def main():
    if len(sys.argv) != 3:
        print("usage: check_tp_register.py <repo_root> <register_md>", file=sys.stderr)
        return 2
    repo, register = sys.argv[1], sys.argv[2]
    files = tracked_files(repo)
    fileset = set(files)

    # Controls: the instrument must see a present thing and must not see a fabricated one.
    controls = [
        ("path-positive", resolve_path("docs/jev/troubleshooting.md:151-170", files, fileset), True),
        ("path-negative", resolve_path("docs/findings/zz-fabricated-needle-q9.md", files, fileset), False),
        ("repo-positive", repo_exists("Sarrius", "pi-multi-account"), True),
        ("repo-negative", repo_exists("Sarrius", "zz-fabricated-needle-q9"), False),
    ]
    blind = False
    for name, got, want in controls:
        ok = got is want
        print("CONTROL %-14s got=%s want=%s %s" % (name, got, want, "ok" if ok else "FAILED"))
        blind = blind or not ok
    if blind:
        print("VERDICT: BLIND (a control failed; no finding is reported)")
        return 2

    rows = [l for l in open(register, encoding="utf-8") if re.match(r"^\| TP-[0-9]+ \|", l)]
    if not rows:
        print("VERDICT: BLIND (no TP rows parsed)")
        return 2
    unresolved = 0
    for row in rows:
        cells = [c.strip() for c in row.strip().strip("|").split("|")]
        tp, upstream, evidence = cells[0], cells[2], cells[4]
        for tok in PATH_TOKEN.findall(evidence):
            ok = resolve_path(tok, files, fileset)
            if not ok:
                unresolved += 1
            print("%s evidence %-60s %s" % (tp, tok, "RESOLVED" if ok else "UNRESOLVED"))
        for owner, name in GH_TOKEN.findall(upstream):
            ok = repo_exists(owner, name)
            if ok is not True:
                unresolved += 1
            print("%s upstream github.com/%s/%s %s" % (tp, owner, name,
                  {True: "EXISTS", False: "NOT-FOUND", None: "TIMEOUT"}[ok]))
    print("VERDICT: %s (%d rows, %d unresolved tokens)" % (
        "FAIL" if unresolved else "PASS", len(rows), unresolved))
    return 1 if unresolved else 0


if __name__ == "__main__":
    sys.exit(main())
