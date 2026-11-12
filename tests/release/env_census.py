#!/usr/bin/env python3
"""tests/release/env_census.py — runtime environment census of the children of the release scripts (round 7,
L1 and L2 of the round-6 review).

Class (§11.4.289(C)): test instrument. The recorders are real child processes: each one is a small sh script on
PATH in front of a real command; it appends to a log the start environment of ITS OWN process, read from
/proc/$$/environ (the environment the release script gave it, every entry, also entries whose names are not shell
identifiers: dash and bash keep those in /proc but do not list them with `env`, which is why the round-6 recorders
were blind to L2), the command line of its parent, and whether its file descriptor 9 is open (the state pipe of
rc_env_clean must be closed before any child runs), and then execs the real command.

Usage:
  env_census.py mk DIR LOG CMD...          write one recorder per CMD into DIR (CMD not on PATH: skipped)
  env_census.py check LOG [options]        check the log; exit 0 clean, 1 findings, 2 blind
     --allow NAME ...         names every checked child may have
     --allow-prefix P ...     name prefixes every checked child may have (LC_)
     --extra CMD=NAME ...     one more name CMD may have (bash=M3W_GITEA_TOKEN: the publisher call)
     --marker M ...           values no checked entry may contain, except an --extra entry
     --parent S ...           a record is checked when the first or second word of its parent's command line
                              (base name) is S (default: the three release scripts and "rc-clean-env": the script
                              itself and its subshells); a child of timeout(1) is checked as well
     --min N                  at least N records must be checked (control needle; default 1)
Output: "ENVCENSUS records=R checked=C findings=F", then one "FINDING cmd: name ..." per finding. A value is never
printed; a finding names the variable and says whether it holds a marker.
"""
import os
import shutil
import sys

REC = """#!/bin/sh
{ printf '== %%s\\n' '%(cmd)s'; printf 'P '; "%(tr)s" '\\000' ' ' </proc/$PPID/cmdline; printf '\\n'
  "%(awk)s" 'BEGIN { RS = "\\000" } { gsub(/\\n/, "\\\\n"); print "E " $0 }' /proc/$$/environ
  [ -e /proc/$$/fd/9 ] && printf 'F 9\\n'; } >>'%(log)s'
exec '%(real)s' "$@"
"""


def mk(d, log, cmds):
    tr, awk = shutil.which("tr"), shutil.which("awk")
    if not tr or not awk:
        print("BLIND: tr or awk not found")
        return 2
    n = 0
    for c in cmds:
        real = shutil.which(c)
        if not real:
            continue
        p = os.path.join(d, c)
        with open(p, "w") as f:
            f.write(REC % {"cmd": c, "tr": tr, "awk": awk, "log": log, "real": real})
        os.chmod(p, 0o755)
        n += 1
    print("RECORDERS %d" % n)
    return 0 if n else 2


def records(log):
    out, cur = [], None
    for l in open(log, errors="replace").read().split("\n"):
        if l.startswith("== "):
            cur = {"cmd": l[3:], "parent": "", "env": [], "fd9": False}
            out.append(cur)
        elif cur is not None and l.startswith("P "):
            cur["parent"] = l[2:]
        elif cur is not None and l == "F 9":
            cur["fd9"] = True
        elif cur is not None and l.startswith("E "):
            cur["env"].append(l[2:])
    return out


def check(log, a):
    opts = {"--allow": [], "--allow-prefix": [], "--extra": [], "--marker": [], "--parent": [], "--min": ["1"]}
    k = None
    for x in a:
        if x in opts:
            k = x
            if k == "--min":
                opts[k] = []
            continue
        if k is None:
            print("BLIND: bad arguments")
            return 2
        opts[k].append(x)
    parents = opts["--parent"] or ["tag_and_release.sh", "release_publish_gitea.sh", "derive_release_facts.sh",
                                   "rc-clean-env"]
    allow = set(opts["--allow"])
    extra = {}
    for e in opts["--extra"]:
        c, _, n = e.partition("=")
        extra.setdefault(c, set()).add(n)
    recs = records(log) if os.path.exists(log) else []
    findings, checked = [], 0
    for r in recs:
        par = r["parent"]
        w = [x.rsplit("/", 1)[-1] for x in par.split(" ")[:2]]
        if not (any(p in w for p in parents) or w[:1] == ["timeout"]):
            continue
        checked += 1
        if r["fd9"]:
            findings.append("%s: file descriptor 9 (the state pipe of rc_env_clean) is open" % r["cmd"])
        for e in r["env"]:
            name, eq, val = e.partition("=")
            if not eq:
                findings.append("%s: an entry with no '=' (%d bytes)" % (r["cmd"], len(e)))
                continue
            ok_name = (name in allow or any(name.startswith(p) for p in opts["--allow-prefix"])
                       or name in extra.get(r["cmd"], ()))
            has_marker = any(m in e for m in opts["--marker"])
            if not ok_name:
                findings.append("%s: %r is not on the allow-list%s" % (r["cmd"], name[:60],
                                                                         " (and holds a marker)" if has_marker else ""))
            elif has_marker and name not in extra.get(r["cmd"], ()):
                findings.append("%s: %r holds a marker" % (r["cmd"], name[:60]))
    for f in findings:
        print("FINDING " + f)
    print("ENVCENSUS records=%d checked=%d findings=%d" % (len(recs), checked, len(findings)))
    if checked < int((opts["--min"] or ["1"])[0]):
        print("BLIND: fewer checked records than --min")
        return 2
    return 1 if findings else 0


def main():
    a = sys.argv[1:]
    if a[:1] == ["mk"] and len(a) >= 4:
        return mk(a[1], a[2], a[3:])
    if a[:1] == ["check"] and len(a) >= 2:
        return check(a[1], a[2:])
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
