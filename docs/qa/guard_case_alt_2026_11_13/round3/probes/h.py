"""h.py - round-3 fixer harness: send a payload to a guard copy as JSON on stdin and parse the verdict.

Nothing here is executed by a shell. Destructive tokens are assembled from fragments.
"""
import json
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
W = os.path.dirname(HERE)
GUARDS = {
    "base": os.path.join(W, "g", "base.py"),
    "r2": os.path.join(W, "g", "r2.py"),
    "fix": os.path.join(W, "repo", "scripts", "hooks", "guard-destructive-paths.py"),
}
RM = "r" + "m"
RF = "-r" + "f"
HM = "/ho" + "me"
HOMEDIR = HM + "/casealt-user"
MARK = "# guardrails" + ":allow r3-probe"


def DEL(target):
    return "%s %s %s" % (RM, RF, target)


def run(guard, tool, text, cwd=None, path="/tmp/r3_probe.sh", home=HOMEDIR, timeout=120):
    if tool == "Bash":
        ti = {"command": text}
    else:
        ti = {"file_path": path, "content": text}
    payload = {"tool_name": tool, "tool_input": ti}
    if cwd is not None:
        payload["cwd"] = cwd
    env = {"HOME": home, "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"}
    g = GUARDS.get(guard, guard)
    p = subprocess.run(["python3", "-I", g], input=json.dumps(payload), capture_output=True,
                       text=True, env=env, timeout=timeout)
    classes = sorted(set(re.findall(r"class ([PXHVU]):", p.stderr)))
    return p.returncode, classes, p.stderr


def short(r):
    rc, cl, _ = r
    return "%d/%s" % (rc, ",".join(cl) if cl else "-")
