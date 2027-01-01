#!/usr/bin/env python3
"""Runner matrix driver (design rev 3, 7.2.11, T6). Run by tests/security/test_scan_engine_runner.sh.

Usage: python3 -I runner_matrix.py <repo root> <scratch dir> [runner module path]
This process IS the engine of the test: it enables the child-subreaper flag on itself (the shell wrapper that
started it never becomes a subreaper). Children are fake programs (sleep, sh, python) and one real git command.
One `PASS name` / `FAIL name: why` line per case; exit 0 only when every case passes.
All pids that are killed are pids of children this process started; pgid is never <= 1 (section 11.4.263).
"""
import ctypes
import importlib.util
import os
import subprocess
import sys
import threading
import time

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
RUNNER = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_runner.py")
MIB = 1024 * 1024
results = []


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def alive(pid, starttime=None):
    """True when pid is a live (non-zombie) process; with starttime, only that very process."""
    try:
        with open("/proc/%d/stat" % pid) as fh:
            raw = fh.read()
    except OSError:
        return False
    f = raw[raw.rindex(")") + 2:].split()
    if f[0] == "Z":
        return False
    return starttime is None or int(f[19]) == starttime


def starttime_of(pid):
    with open("/proc/%d/stat" % pid) as fh:
        raw = fh.read()
    return int(raw[raw.rindex(")") + 2:].split()[19])


def main():
    if not os.path.isfile(RUNNER):
        case("T0 runner present", False, "missing %s" % RUNNER)
        return
    spec = importlib.util.spec_from_file_location("scan_runner", RUNNER)
    sr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sr)
    sr.enable_subreaper()
    libc = ctypes.CDLL(None, use_errno=True)
    val = ctypes.c_int(0)
    libc.prctl(37, ctypes.byref(val), 0, 0, 0)   # PR_GET_CHILD_SUBREAPER
    case("T1 enable_subreaper() sets the child-subreaper flag on this process", val.value == 1, "flag=%d" % val.value)
    os.makedirs(os.path.join(SCRATCH, "w"), exist_ok=True)
    W = os.path.join(SCRATCH, "w")
    env = {"PATH": "/usr/bin:/bin", "HOME": W, "LC_ALL": "C"}

    def go(argv, timeout_s=10, tag="x", **kw):  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
        kw.setdefault("max_stdout_bytes", MIB)
        kw.setdefault("max_rss_mb", 4096)
        return sr.run(argv, cwd=W, env=env, timeout_s=timeout_s, stdout_path=os.path.join(W, tag + ".out"),
                      stderr_path=os.path.join(W, tag + ".err"), **kw)

    r = go(["/bin/sh", "-c", "echo out; echo err >&2; exit 3"], tag="n1")
    case("T2 normal exit: rc, output sizes, no kill, no leftover",
         r.rc == 3 and r.stdout_bytes == 4 and r.stderr_bytes == 4 and not r.timed_out and r.killed_reason is None
         and r.leftovers_killed == 0 and r.internal is None, repr(r))
    case("T2b output files are 0600", oct(os.stat(os.path.join(W, "n1.out")).st_mode & 0o777) == "0o600")
    t0 = time.time()
    r = go(["/bin/sleep", "30"], timeout_s=1.5, tag="n2")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T3 sleep past the timeout is killed (reason timeout) within a few seconds",
         r.timed_out and r.killed_reason == "timeout" and time.time() - t0 < 6 and r.rc == -9, "%r %.1fs" % (r, time.time() - t0))
    # setsid grandchild: a process-group kill alone would miss it
    pidfile = os.path.join(W, "gc.pid")
    if os.path.exists(pidfile):
        os.unlink(pidfile)
    prog = "setsid sh -c 'echo $$ > %s; exec sleep 30' & sleep 30" % pidfile  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    r = go(["/bin/sh", "-c", prog], timeout_s=2, tag="n3")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    gpid = int(open(pidfile).read().strip()) if os.path.exists(pidfile) else 0
    case("T4 a setsid grandchild is killed with the child (descendant walk, not process group)",
         r.timed_out and gpid > 1 and not alive(gpid) and r.descendants_seen >= 1, "gpid=%s %r" % (gpid, r))
    # double fork: the child exits at once leaving a session-leader grandchild
    pidfile2 = os.path.join(W, "gc2.pid")
    if os.path.exists(pidfile2):
        os.unlink(pidfile2)
    r = go(["/bin/sh", "-c", "setsid sh -c 'echo $$ > %s; exec sleep 30' >/dev/null 2>&1 &" % pidfile2], timeout_s=5, tag="n4")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    time.sleep(0.3)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    g2 = int(open(pidfile2).read().strip()) if os.path.exists(pidfile2) else 0
    case("T5 a leftover after a normal exit is killed, counted, and reported as internal leftover-process",
         r.internal == "leftover-process" and r.leftovers_killed >= 1 and g2 > 1 and not alive(g2), "g2=%s %r" % (g2, r))
    hog = "python3 -I -c \"b=b'x'*(300*1024*1024); import time; time.sleep(30)\" & wait"  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    r = go(["/bin/sh", "-c", hog], timeout_s=20, max_rss_mb=100, tag="n5")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T6 memory hog in a grandchild is killed (RSS summed over descendants, reason rss)",
         r.killed_reason == "rss" and r.peak_rss_mb >= 100, repr(r))
    r = go(["/usr/bin/yes"], timeout_s=20, max_stdout_bytes=1000, tag="n6")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T7 stdout above the cap is killed (reason stdout)", r.killed_reason == "stdout", repr(r))
    r = go(["/bin/sh", "-c", "yes >&2"], timeout_s=20, max_stdout_bytes=1000, tag="n7")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T7b stderr spammer is killed too", r.killed_reason == "stdout", repr(r))
    r = go(["/bin/sleep", "30"], timeout_s=20, tag="n8", free_space_watch=(W, 1 << 60))  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T8 free space below the floor is killed (reason disk)", r.killed_reason == "disk", repr(r))
    # pgid guard with an explicit int (section 11.4.263): getpgid forced to 1; killpg must never be called
    calls = []
    real_getpgid, real_killpg = sr.os.getpgid, sr.os.killpg
    sr.os.getpgid = lambda pid: 1
    sr.os.killpg = lambda pg, sig: calls.append(pg)
    try:
        r = go(["/bin/sleep", "30"], timeout_s=1, tag="n9")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    finally:
        sr.os.getpgid, sr.os.killpg = real_getpgid, real_killpg
    case("T9 pgid guard: pgid 1 is never signalled, only the child pid is killed, result is internal pgid-guard",
         r.internal == "pgid-guard" and not [c for c in calls if c <= 1] and r.rc == -9, "calls=%r %r" % (calls, r))
    # one child at a time
    out = []
    th = threading.Thread(target=lambda: out.append(go(["/bin/sleep", "2"], tag="n10a")))
    th.start()
    time.sleep(0.5)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    try:
        go(["/bin/sleep", "1"], tag="n10b")
        case("T10 a second run while one is live is refused", False, "no refusal")
    except sr.EngineInternal:
        case("T10 a second run while one is live is refused", True)
    th.join()
    # start-time check: a wrong start time never signals the pid
    p = subprocess.Popen(["/bin/sleep", "20"])
    try:
        st = starttime_of(p.pid)
        sr.kill_if_same(p.pid, st + 12345)
        survived = alive(p.pid)
        sr.kill_if_same(p.pid, st)
        time.sleep(0.2)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
        p.wait(timeout=5)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
        case("T11 kill_if_same signals only the process with the recorded start time", survived and p.returncode == -9)
    finally:
        if p.poll() is None:
            p.kill()
            p.wait()
    try:
        sr.kill_if_same(1, 0)
        case("T11b kill_if_same refuses pid <= 1", False, "no refusal")
    except sr.EngineInternal:
        case("T11b kill_if_same refuses pid <= 1", True)
    # real git with a FIFO include: bounded by the timeout
    repo = os.path.join(W, "fifo.git")
    subprocess.run(["git", "init", "-q", "--bare", repo], check=True, env=env)
    fifo = os.path.join(W, "include.fifo")
    os.mkfifo(fifo)
    with open(os.path.join(repo, "config"), "a") as fh:
        fh.write("[include]\n\tpath = %s\n" % fifo)
    git = sr.trusted_git()
    t0 = time.time()
    r = go([git, "--git-dir=" + repo, "for-each-ref"], timeout_s=2, tag="n11")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    case("T12 real git with a FIFO include in the repository config is bounded by the timeout",
         r.timed_out and time.time() - t0 < 8, "%r %.1fs" % (r, time.time() - t0))
    # environment
    e = sr.base_env(git, os.path.join(W, "home"), os.path.join(W, "cwd", "deep"))
    names = set(e)
    want = {"PATH", "HOME", "LC_ALL", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM", "GIT_TERMINAL_PROMPT",
            "GIT_ADVICE", "GIT_NO_LAZY_FETCH", "GIT_NO_REPLACE_OBJECTS", "GIT_ATTR_NOSYSTEM", "GIT_OPTIONAL_LOCKS",
            "GIT_CEILING_DIRECTORIES"}
    case("T13 base_env has exactly the closed key set, built from an empty dict", names == want, repr(names ^ want))
    case("T13b base_env PATH starts with the trusted git dir; ceiling is the parent of the cwd",
         e["PATH"].startswith(os.path.dirname(git) + ":") and e["GIT_CEILING_DIRECTORIES"] == os.path.join(W, "cwd")
         and e["GIT_NO_REPLACE_OBJECTS"] == "1" and e["GIT_ADVICE"] == "0", repr(e))
    os.environ["GIT_DIR"] = "/nonexistent"
    os.environ["GITLEAKS_CONFIG"] = "x"
    e2 = sr.base_env(git, W, W)
    dropped = sr.dropped_names(os.environ)
    case("T14 caller GIT_* / GITLEAKS_* variables are not inherited and their NAMES are reported",
         "GIT_DIR" not in e2 and "GITLEAKS_CONFIG" not in e2 and "GIT_DIR" in dropped and "GITLEAKS_CONFIG" in dropped, repr(dropped))
    case("T15 trusted_git() is absolute and executable", os.path.isabs(git) and os.access(git, os.X_OK), git)
    ov = " ".join(sr.OV)
    case("T16 OV carries the exec-key overrides and never include.path=",
         "core.fsmonitor=false" in ov and "core.hooksPath=/dev/null/none" in ov and "protocol.allow=never" in ov
         and "core.commitGraph=false" in ov and "include.path" not in ov, ov[:120])


main()
sys.exit(0 if results and all(results) else 1)
