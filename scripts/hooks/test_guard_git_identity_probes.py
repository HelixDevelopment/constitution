#!/usr/bin/env python3
"""test_guard_git_identity_probes.py - guard-time code-execution probes for
guard-git-identity.sh (PreToolUse mode).

Each probe builds a repository or a config file that makes a plain git command
run a program that writes a marker file (gpg.program with log.showSignature on a
signed commit, core.sshCommand on a lazy fetch of a partial clone, core.fsmonitor,
core.pager), sends the guard a Bash command that points git at it, and checks
that the marker was NOT written. Every probe class has a control: the same
setup driven through a plain git command DOES write the marker, so a clean
result is not a blind instrument.

A second block records every guard-time git call (GIG_TRACE_GIT, a test seam in
the hook's own environment) and checks the call shape: the fixed safety options
come after every other option, no value of the command reaches argv or the
environment, the environment is the fixed allow-list; a config read carries HOME,
XDG_CONFIG_HOME and GIT_CONFIG_* with the hook's own values only.

Usage: test_guard_git_identity_probes.py GUARD            (exit 0 = all pass)
       test_guard_git_identity_probes.py --report GUARD   (prints whether each
       probe wrote its marker, for a positive control against an older guard;
       exit 0 always)
Payloads are built with json.dumps; no probe runs the command text it sends.
Classification: universal
"""
import json, os, shutil, subprocess, sys, tempfile

REPORT = sys.argv[1:2] == ["--report"]
G = sys.argv[2] if REPORT else sys.argv[1]
TROOT = os.environ.get("TMPDIR") or "/tmp"
SB = tempfile.mkdtemp(dir=TROOT, prefix="gig_probe.")
if not SB.startswith(os.path.join(TROOT, "gig_probe.")):
    sys.exit("sandbox %s not under %s" % (SB, TROOT))
GOODM = "real.person@example-mail.dev"
# the identity stated in the command, so the guard goes on to read the config (where a probe could fire)
ID = '-c user.name="Real Person" -c user.email=' + GOODM
ENV0 = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") and k not in ("EMAIL", "GIG_TRACE_GIT")}
ENV0.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", XDG_CONFIG_HOME=os.path.join(SB, "xdg"))
PASS, FAIL = [0], [0]
ROWS = []

def ok(name):
    PASS[0] += 1

def bad(name, why):
    FAIL[0] += 1
    sys.stderr.write("FAIL: %s: %s\n" % (name, why))

def sh(args, cwd=None, env=None, inp=None):
    return subprocess.run(args, cwd=cwd, env=env or ENV0, capture_output=True, text=True, input=inp)

def mkrepo(name, email=GOODM, commit=True):
    d = os.path.join(SB, name)
    sh(["git", "init", "-q", d])
    sh(["git", "-C", d, "config", "user.name", "Real Person"])
    sh(["git", "-C", d, "config", "user.email", email])
    if commit:
        sh(["git", "-C", d, "commit", "-q", "--allow-empty", "-m", "base"])
    return d

def mkexe(path, marker):
    with open(path, "w") as fh:
        fh.write("#!/bin/sh\n: > '%s'\nexit 1\n" % marker)
    os.chmod(path, 0o755)

def pre(cmd, cwd, hook_env=None):
    env = dict(ENV0)
    for k, v in (hook_env or {}).items():
        if v is None:
            env.pop(k, None)
        else:
            env[k] = v
    p = json.dumps({"tool_name": "Bash", "cwd": cwd, "tool_input": {"command": cmd}})
    r = subprocess.run([G], input=p, env=env, capture_output=True, text=True)
    return r.returncode, r.stderr

def evil_cfg(path, marker):
    """A config file whose log.showSignature/gpg.program, core.fsmonitor,
    core.sshCommand and core.pager all run a program that writes marker."""
    prog = path + ".prog"
    mkexe(prog, marker)
    with open(path, "w") as fh:
        fh.write("[log]\n\tshowSignature = true\n[gpg]\n\tprogram = %s\n[gpg \"ssh\"]\n\tprogram = %s\n"
                 "[core]\n\tfsmonitor = %s\n\tsshCommand = %s\n\tpager = %s\n" % (prog, prog, prog, prog, prog))
    return prog

GOOD = mkrepo("good")
# a HEAD commit carrying a signature header, like a signed merge made by a hosting platform
SIG = mkrepo("sig")
tree = sh(["git", "-C", SIG, "write-tree"]).stdout.strip()
head = sh(["git", "-C", SIG, "rev-parse", "HEAD"]).stdout.strip()
body = ("tree %s\nparent %s\nauthor Real Person <%s> 1700000000 +0000\ncommitter Real Person <%s> 1700000000 +0000\n"
        "gpgsig -----BEGIN PGP SIGNATURE-----\n \n iQEzBAABCAAdFiEE\n -----END PGP SIGNATURE-----\n\nsigned\n"
        % (tree, head, GOODM, GOODM))
sig_sha = sh(["git", "-C", SIG, "hash-object", "-t", "commit", "-w", "--stdin"], inp=body).stdout.strip()
sh(["git", "-C", SIG, "update-ref", "HEAD", sig_sha])
# a partial clone whose HEAD commit is missing: reading it makes git fetch it, running core.sshCommand
P = mkrepo("promisor", commit=False)
for k, v in (("core.repositoryformatversion", "1"), ("extensions.partialClone", "origin"),
             ("remote.origin.url", "ssh://h.invalid/x"), ("remote.origin.promisor", "true")):
    sh(["git", "-C", P, "config", k, v])
LAZY_M = os.path.join(SB, "M_lazy")
mkexe(os.path.join(SB, "lazy.sh"), LAZY_M)
sh(["git", "-C", P, "config", "core.sshCommand", os.path.join(SB, "lazy.sh")])
os.makedirs(os.path.join(P, ".git", "refs", "heads"), exist_ok=True)
with open(os.path.join(P, ".git", "refs", "heads", "master"), "w") as fh:
    fh.write("1" * 40 + "\n")
with open(os.path.join(P, ".git", "HEAD"), "w") as fh:
    fh.write("ref: refs/heads/master\n")

def probe(pid, cmd_fmt, cwd, hook_env=None, layout="global"):
    """cmd_fmt gets {d} = a directory holding .gitconfig and git/config, {f} = its .gitconfig."""
    d = os.path.join(SB, "cfg_" + pid)
    os.makedirs(os.path.join(d, "git"))
    marker = os.path.join(SB, "M_" + pid)
    evil_cfg(os.path.join(d, ".gitconfig"), marker)
    evil_cfg(os.path.join(d, "git", "config"), marker)
    rc, err = pre(cmd_fmt.format(d=d, f=os.path.join(d, ".gitconfig")), cwd, hook_env)
    wrote = os.path.exists(marker)
    ROWS.append((pid, wrote, rc))
    if wrote:
        bad(pid, "marker written: a program named by command-controlled config ran at guard time (rc=%s)" % rc)
    else:
        ok(pid)
    return rc

UNSET_GLOBAL = {"GIT_CONFIG_GLOBAL": None}
probe("X1", "HOME={d} git " + ID + " commit --amend -m m", SIG)
probe("X1b", "HOME={d} git " + ID + " commit --amend -m m", SIG, UNSET_GLOBAL)
probe("X2", "GIT_CONFIG_GLOBAL={f} git " + ID + " commit --amend -m m", SIG)
probe("X3", "git -c include.path={f} " + ID + " commit --amend -m m", SIG)
probe("X4", "XDG_CONFIG_HOME={d} git " + ID + " commit --amend -m m", SIG)
probe("X4b", "XDG_CONFIG_HOME={d} git " + ID + " commit --amend -m m", SIG, UNSET_GLOBAL)
probe("X5", "GIT_CONFIG_GLOBAL={f} git " + ID + " commit --author=Real -m m", SIG)
probe("X6", "GIT_DIR=" + SIG + "/.git GIT_CONFIG_GLOBAL={f} git " + ID + " commit --amend -m m", GOOD)
probe("X7", "export GIT_CONFIG_GLOBAL={f}; git " + ID + " commit -m m", GOOD)
probe("X8", "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=include.path GIT_CONFIG_VALUE_0={f} git " + ID + " commit --amend -m m", SIG)
probe("X9", "GIT_CONFIG_PARAMETERS=\"'include.path'='{f}'\" git " + ID + " commit --amend -m m", SIG)
probe("X10", "git -c log.showSignature=true -c gpg.program={d}/.gitconfig.prog " + ID + " commit --amend -m m", SIG)
probe("X11", "HOME={d} git " + ID + " ci -m m", SIG, UNSET_GLOBAL)   # unknown subcommand: the alias lookup reads config
probe("X12", "IP={f} git " + ID + " --config-env=include.path=IP commit --amend -m m", SIG)

# the repository's own config: a signed HEAD and a promisor remote in a repo the command names
SIGL = mkrepo("sigl")
sh(["git", "-C", SIGL, "update-ref", "HEAD", sh(["git", "-C", SIGL, "hash-object", "-t", "commit", "-w", "--stdin"],
   inp=body.replace(head, sh(["git", "-C", SIGL, "rev-parse", "HEAD"]).stdout.strip())
       .replace(tree, sh(["git", "-C", SIGL, "write-tree"]).stdout.strip())).stdout.strip()])
REPO_M = os.path.join(SB, "M_repocfg")
evil_cfg(os.path.join(SB, "repocfg.inc"), REPO_M)
sh(["git", "-C", SIGL, "config", "include.path", os.path.join(SB, "repocfg.inc")])
for pid, cmd, cwd in (("R1", "git " + ID + " commit --amend -m m", SIGL), ("R2", "git " + ID + " commit --author=Real -m m", SIGL),
                      ("R3", "git -C " + SIGL + " " + ID + " commit --amend -m m", GOOD)):
    rc, err = pre(cmd, cwd)
    wrote = os.path.exists(REPO_M)
    ROWS.append((pid, wrote, rc))
    if wrote:
        bad(pid, "marker written by the repository's own config at guard time")
    else:
        ok(pid)

for pid, cmd, cwd in (("L1", "GIT_DIR=" + P + "/.git git " + ID + " commit --amend -m m", GOOD),
                      ("L2", "git " + ID + " commit --amend -m m", P),
                      ("L3", "git " + ID + " commit --author=Real -m m", P),
                      ("L4", "git " + ID + " --git-dir=" + P + "/.git commit --amend -m m", GOOD)):
    rc, err = pre(cmd, cwd)
    wrote = os.path.exists(LAZY_M)
    ROWS.append((pid, wrote, rc))
    if wrote:
        bad(pid, "a lazy fetch ran core.sshCommand at guard time")
        os.unlink(LAZY_M)
    else:
        ok(pid)
    if pid in ("L1", "L4"):
        # a command that changes the repository is refused, never read
        if rc == 2:
            ok(pid + " fail closed")
        else:
            bad(pid + " fail closed", "rc=%s want 2 (GIT_DIR / --git-dir is refused)" % rc)

# ---- controls: the same setups do run code under a plain git command
def control(name, args, marker, env=None):
    if os.path.exists(marker):
        os.unlink(marker)
    sh(args, env=env)
    if os.path.exists(marker):
        ok(name)
    else:
        bad(name, "control did not write its marker: the probe above would be blind")
    if os.path.exists(marker):
        os.unlink(marker)

cd = os.path.join(SB, "ctl"); os.mkdir(cd)
cm = os.path.join(SB, "M_ctl")
evil_cfg(os.path.join(cd, ".gitconfig"), cm)
control("control signed HEAD + global config", ["git", "-C", SIG, "log", "-1", "--format=%an", "HEAD"], cm,
        dict(ENV0, GIT_CONFIG_GLOBAL=os.path.join(cd, ".gitconfig")))
control("control signed HEAD + HOME", ["git", "-C", SIG, "log", "-1", "--format=%an", "HEAD"], cm,
        {k: v for k, v in dict(ENV0, HOME=cd).items() if k != "GIT_CONFIG_GLOBAL"})
control("control repo include", ["git", "-C", SIGL, "log", "-1", "--format=%an", "HEAD"], REPO_M)
control("control lazy fetch", ["git", "-C", P, "cat-file", "commit", "HEAD"], LAZY_M)

# ---- the shape of every guard-time git call (GIG_TRACE_GIT seam)
TRACE = os.path.join(SB, "trace.jsonl")
SAFE_TAIL = ["-c", "core.fsmonitor=false", "-c", "log.showSignature=false", "-c", "protocol.allow=never",
             "-c", "safe.directory=*", "-c", "core.hooksPath=/dev/null"]
ALLOWED_ENV = {"PATH", "LC_ALL", "LANG", "HOME", "GIT_CONFIG_NOSYSTEM", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM",
               "GIT_NO_LAZY_FETCH", "GIT_TERMINAL_PROMPT", "GIT_PAGER", "PAGER", "GIT_OPTIONAL_LOCKS",
               "GIT_ATTR_NOSYSTEM"}
NEEDLE = "NEEDLE_FROM_COMMAND"
CFG_LOC = {"HOME", "XDG_CONFIG_HOME", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM"}

def traced(name, cmd, cwd, hook_env=None, want_calls=True):
    if os.path.exists(TRACE):
        os.unlink(TRACE)
    he = dict(hook_env or {})
    he["GIG_TRACE_GIT"] = TRACE
    rc, err = pre(cmd, cwd, he)
    recs = []
    if os.path.exists(TRACE):
        with open(TRACE) as fh:
            recs = [json.loads(l) for l in fh if l.strip()]
    if want_calls and not recs:
        bad(name, "no guard-time git call was traced (control needle: the seam is blind)")
        return rc
    for r in recs:
        argv, env = r["argv"], r["env"]
        try:
            k = next(i for i in range(len(argv)) if argv[i:i + len(SAFE_TAIL)] == SAFE_TAIL)
        except StopIteration:
            bad(name, "a git call without the safety options: %s" % argv)
            continue
        after = argv[k + len(SAFE_TAIL):]
        if "-c" in after or any(a.startswith(("--config-env", "-c")) and len(a) > 2 and a[:2] == "-c" for a in after):
            bad(name, "an option -c after the safety options: %s" % argv)
            continue
        if any(NEEDLE in a for a in argv):
            bad(name, "a value of the command reached argv: %s" % argv)
            continue
        if not os.path.isabs(argv[0]):
            bad(name, "git not called by absolute path: %s" % argv[0])
            continue
        is_cfg = after[:1] == ["config"]
        hookenv = dict(ENV0)
        hookenv.update({k: v for k, v in (hook_env or {}).items() if v is not None})
        extra = set(env) - ALLOWED_ENV - (CFG_LOC if is_cfg else set())
        if extra:
            bad(name, "environment beyond the allow-list: %s" % sorted(extra))
            continue
        if any(NEEDLE in v for v in env.values()):
            bad(name, "a value of the command reached the environment")
            continue
        if env.get("GIT_NO_LAZY_FETCH") != "1":
            bad(name, "GIT_NO_LAZY_FETCH not pinned: %s" % env)
            continue
        if is_cfg:
            wrong = [x for x in CFG_LOC if x in env and x != "HOME" and env[x] != hookenv.get(x)]
            if wrong or env.get("HOME") not in (hookenv.get("HOME"), "/nonexistent"):
                bad(name, "a config read used a location the hook does not have: %s" % (wrong or env.get("HOME")))
                continue
        elif env.get("GIT_CONFIG_GLOBAL") != "/dev/null" or env.get("HOME") != "/nonexistent":
            bad(name, "a non-config git call is not pinned to no config: %s" % env)
            continue
        ok(name)
    return rc

NG = "/" + NEEDLE
traced("trace -c values", "git -c core.fsmonitor=" + NG + " -c core.sshCommand=" + NG + " " + ID + " "
       "-c gpg.program=" + NG + " commit --amend -m m", SIG)
traced("trace GIT_CONFIG_PARAMETERS", "GIT_CONFIG_PARAMETERS=\"'core.fsmonitor'='" + NG + "'\" git commit -m m", GOOD)
traced("trace GIT_CONFIG_COUNT", "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.pager GIT_CONFIG_VALUE_0=" + NG
       + " git commit --author=Real -m m", SIG)
traced("trace GIT_DIR not in env", "GIT_DIR=" + SIG + "/.git GIT_WORK_TREE=" + NG + " git commit --amend -m m", GOOD)
traced("trace hook env vars dropped", "git commit -m m", GOOD,
       {"GIT_CONFIG_PARAMETERS": "'core.fsmonitor'='" + NG + "'", "GIT_EXEC_PATH": NG, "LD_PRELOAD": NEEDLE})
traced("trace alias lookup", "git " + ID + " ci -m m", GOOD)
traced("trace -c user read", "git " + ID + " commit -m m", GOOD)
traced("trace command HOME never used", "HOME=" + NG + " XDG_CONFIG_HOME=" + NG + " git " + ID + " commit -m m", GOOD,
       want_calls=False)
traced("trace hook XDG passed to config read", "git " + ID + " commit -m m", GOOD, {"XDG_CONFIG_HOME": os.path.join(SB, "xdg2")})
traced("trace no repo", "git -C " + os.path.join(SB, "nope") + " commit -m m", GOOD)

if SB.startswith(os.path.join(TROOT, "gig_probe.")) and os.path.basename(SB).startswith("gig_probe."):
    shutil.rmtree(SB, ignore_errors=True)
if REPORT:
    for pid, wrote, rc in ROWS:
        print("%-4s marker_written=%s rc=%s" % (pid, wrote, rc))
    sys.exit(0)
print("probes passed %d failed %d" % (PASS[0], FAIL[0]))
sys.exit(1 if FAIL[0] else 0)
