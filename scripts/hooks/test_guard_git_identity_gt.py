#!/usr/bin/env python3
"""test_guard_git_identity_gt.py - the guard's PreToolUse decisions against the
ground truth of git_capability_table.py (round 6).

For every recorded case (one real git command and what it wrote):
  1. the command with no identity stated must be refused (exit 2) when the
     table row of its mode writes (roles, or "refuse") or is missing, and
     allowed (exit 0) when the row is () - so a case that wrote a commit or a
     tag object is never allowed unstated;
  2. the command with both roles stated (-c user.name / -c user.email) must be
     allowed, unless its row is "refuse";
  3. with python3 missing (the shell fallback), every payload the python guard
     refused in 1. or 2. must be refused too.
Usage: test_guard_git_identity_gt.py GUARD EVIDENCE.jsonl   (exit 0 = all pass)
Hermetic: the guard runs with an environment built here (no identity
variables, HOME in a temporary directory). Classification: universal.
"""
import concurrent.futures
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import git_capability_table as gct  # noqa: E402

GUARD, EVIDENCE = sys.argv[1], sys.argv[2]
NAME, MAIL = "Real Person", "real.person@example-mail.dev"
STATED = "-c user.name=%s -c user.email=%s" % (shlex.quote(NAME), MAIL)


def main():
    head, recs = gct.load(EVIDENCE)
    ms = gct.modes(GUARD, recs)
    table = gct.aggregate(recs, ms)
    tmp = tempfile.mkdtemp(prefix="gig_gt.")
    try:
        home = os.path.join(tmp, "home")
        os.makedirs(home)
        nopy = os.path.join(tmp, "nopy")
        os.makedirs(nopy)
        for t in ("sh", "bash", "cat", "dirname"):
            p = shutil.which(t)
            if p:
                os.symlink(p, os.path.join(nopy, t))
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "LC_ALL": "C", "LANG": "C",
               "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"}
        repos = {}

        def repo_for(fc):
            key = json.dumps(fc, sort_keys=True)
            if key not in repos:
                d = os.path.join(tmp, "r%d" % len(repos))
                subprocess.run(["git", "init", "-q", d], env=env, check=True)
                for k, v in fc.items():
                    subprocess.run(["git", "-C", d, "config", k, v], env=env, check=True)
                repos[key] = d
            return repos[key]

        jobs = []
        for r, m in zip(recs, ms):
            row = table.get(m["sub"], {}).get(m["mode"])
            writes = row is None or row != ()
            wrote = any(any(c in ("author", "committer", "content", "other") for _, c in o["idents"])
                        for o in r["objects"])
            prefix = "".join("%s=%s " % (k, shlex.quote(v)) for k, v in sorted(r["env"].items()))
            argv = " ".join(shlex.quote(a) for a in r["argv"])
            cwd = repo_for(r["filecfg"])
            jobs.append((r["id"], m, row, writes, wrote, prefix + "git " + argv, cwd, 2 if writes else 0))
            jobs.append((r["id"] + " stated", m, row, writes, wrote, prefix + "git " + STATED + " " + argv, cwd,
                         2 if row == "refuse" else 0))
        fails = []
        for cid, m, row, writes, wrote, cmd, cwd, want in jobs:
            if wrote and not writes:
                fails.append("%s: the case wrote an identity object but its row %s/%s is ()" % (cid, m["sub"], m["mode"]))

        def run(job):
            cid, m, row, writes, wrote, cmd, cwd, want = job
            payload = json.dumps({"tool_name": "Bash", "cwd": cwd, "tool_input": {"command": cmd}})
            p = subprocess.run([GUARD], input=payload, env=env, capture_output=True, text=True, timeout=120)
            fb = None
            if p.returncode == 2:
                q = subprocess.run([GUARD], input=payload, env=dict(env, PATH=nopy), capture_output=True,
                                   text=True, timeout=60)
                fb = q.returncode
            return job, p.returncode, p.stderr, fb

        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            results = list(ex.map(run, jobs))
        n_fb = 0
        for (cid, m, row, writes, wrote, cmd, cwd, want), rc, err, fb in results:
            if rc != want:
                fails.append("%s [%s/%s row %r]: guard exit %d, want %d: %s | %s" % (
                    cid, m["sub"], m["mode"], row, rc, want, cmd, err.strip()[:300]))
            if fb is not None:
                n_fb += 1
                if fb != 2:
                    fails.append("%s: the python3-missing fallback exits %d for a payload the guard refused: %s"
                                 % (cid, fb, cmd))
        for f in fails:
            print("FAIL: " + f)
        print("gt cases %d payloads %d fallback-checked %d failed %d (%s)" % (len(recs), len(jobs), n_fb, len(fails),
                                                                             head["git"]))
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
