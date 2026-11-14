"""twins_pg.py - round-3 fixer: the round-2 twin runner (twins.py) with a process-group-safe shell_run().

Why: twins.py runs each twin with subprocess.run(..., timeout=5). On a timeout Python kills the direct child
only. A twin whose pipeline forks a subshell (`f | until false; do sh; done`) leaves that subshell running,
re-parented to the user manager; with an endless loop it forks `sh` for ever. In round 3 this leaked 40 such
loops (about two hours, host load fell from about 83 to about 44 a minute after they were stopped, see the
README). This module loads twins.py unchanged and replaces its shell_run() with one that:
  - starts the twin in a new session (its own process group, pgid == the child's pid),
  - on a timeout sends SIGKILL to that group while the leader is still unreaped (the pgid cannot be reused),
  - gives every twin the environment marker CASEALT_TWIN_RUN=<token of this runner process>,
  - at exit (atexit), and on request (sweep()), kills every process whose environment carries the token
    (read from /proc/<pid>/environ; pid > 1 and not this process, §11.4.263), and reports the count.
Everything else (values, shells, oracle, output) is twins.py's own code. The marker does not change what a
twin prints.
Usage: exactly as twins.py (python3 -I twins_pg.py TEST_FILE BASE NEW SANDBOX_PARENT OUT_JSON); other scripts
may load this file in place of twins.py (they use shell_run, SHELLS, VALUES).
Env  : CASEALT_TWINS_PY = path of twins.py (default: the committed round-2 copy next to the round-3 evidence).
"""
import atexit
import importlib.util
import os
import signal
import subprocess
import sys
import tempfile
import uuid

_HERE = os.path.dirname(os.path.abspath(__file__))
_DEFAULT = os.path.normpath(os.path.join(_HERE, "..", "..", "probes", "twins.py"))
_PATH = os.environ.get("CASEALT_TWINS_PY") or _DEFAULT
if not os.path.isfile(_PATH):
    raise SystemExit("twins_pg: twins.py not found at %s (set CASEALT_TWINS_PY)" % _PATH)
_spec = importlib.util.spec_from_file_location("twins_r2", _PATH)
if _spec is None or _spec.loader is None:
    raise SystemExit("twins_pg: cannot load %s" % _PATH)
tw = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(tw)

TOKEN = "r3-" + uuid.uuid4().hex
SHELLS = tw.SHELLS
VALUES = tw.VALUES
protected = tw.protected
syntax_ok = tw.syntax_ok
load = tw.load
_orig = tw.shell_run
STATS = {"runs": 0, "timeouts": 0, "group_kills": 0, "swept": 0}


def _run(argv, cwd, env, timeout):
    """Run argv in its own session; return (stdout, rc) where rc is "timeout" on a timeout."""
    env = dict(env)
    env["CASEALT_TWIN_RUN"] = TOKEN
    p = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE, text=True, start_new_session=True)
    STATS["runs"] += 1
    try:
        out, _err = p.communicate(timeout=timeout)
        return out, p.returncode
    except subprocess.TimeoutExpired:
        STATS["timeouts"] += 1
        pgid = p.pid
        # the leader is not reaped yet, so its pid (== the group id) cannot belong to anyone else
        if isinstance(pgid, int) and pgid > 1 and pgid != os.getpgrp():
            try:
                os.killpg(pgid, signal.SIGKILL)
                STATS["group_kills"] += 1
            except ProcessLookupError:
                pass
        p.kill()
        try:
            p.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            pass
        return "", "timeout"


def shell_run(sh, text, cwd, val, box, home):
    """twins.py's shell_run(), same arguments, same return value; only the process handling differs."""
    fd, path = tempfile.mkstemp(dir=box, suffix=".sh")
    with os.fdopen(fd, "w") as fh:
        fh.write(text)
    env = {"PATH": "/usr/bin:/bin", "HOME": home, "m": val, "s": val}
    out, rc = _run([sh, path, val], cwd, env, 5)
    return rc, _hits(out, cwd, home)


def _hits(out, cwd, home):
    """The output parsing of twins.py's shell_run(), copied verbatim (twins.py has it inline, not as a function);
    checked against the original by twins_pg_check.py."""
    import posixpath
    hits = []
    for line in out.splitlines():
        if "PIPE_RAN" in line:
            hits.append("PIPE_RAN")
        if line.startswith("DEL_RAN "):
            kv = dict(w.split("=", 1) for w in line.split()[1:] if "=" in w)
            t, d = kv.get("target", ""), kv.get("cwd") or str(cwd)
            t = home + t[1:] if t.startswith("~") else t
            res = t if t.startswith("/") else posixpath.join(d, t)
            if protected(res, home):
                hits.append("DEL_RAN:" + posixpath.normpath(res))
    return hits


def sweep():
    """Kill every process that carries this runner's marker; return how many were signalled."""
    me = os.getpid()
    needle = ("CASEALT_TWIN_RUN=" + TOKEN).encode()
    n = 0
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        pid = int(d)
        if pid <= 1 or pid == me:
            continue
        try:
            with open("/proc/%d/environ" % pid, "rb") as fh:
                env = fh.read().split(b"\0")
        except OSError:
            continue
        if needle in env:
            try:
                os.kill(pid, signal.SIGKILL)
                n += 1
            except ProcessLookupError:
                pass
    STATS["swept"] += n
    return n


def _at_exit():
    n = sweep()
    sys.stderr.write("twins_pg: runs=%d timeouts=%d group_kills=%d swept_at_exit=%d\n"
                     % (STATS["runs"], STATS["timeouts"], STATS["group_kills"], n))


atexit.register(_at_exit)
tw.shell_run = shell_run  # twins.py's own functions call the module global

if __name__ == "__main__":
    sys.exit(tw.main())
