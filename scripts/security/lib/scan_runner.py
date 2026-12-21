#!/usr/bin/env python3
"""Process runner of the secret-scanner engine (design rev 3, section 4.0 and 4.1, T6).

Every child the engine starts (git on the scanned source, gitleaks) goes through run(). The engine is a child
SUBREAPER (PR_SET_CHILD_SUBREAPER), so a descendant that detaches (setsid, double fork) is reparented to the
engine and stays visible; the runner tracks every descendant, enforces budgets, and kills by pid with a
start-time check (a pid that was reused is a different process and is never signalled).

  enable_subreaper()                      once, before any child; EngineInternal('subreaper-unavailable') on failure
  run(argv, cwd=, env=, timeout_s=, stdin_fd=None, stdout_path=, stderr_path=, max_stdout_bytes=, max_rss_mb=,
      free_space_watch=None) -> RunResult
  base_env(trusted_git, home, cwd) -> dict   the closed base environment of every child (built from an empty dict)
  dropped_names(environ) -> list[str]        caller GIT_* / GITLEAKS_* / XDG_* variable NAMES that are not inherited
  trusted_git() -> str                       absolute path of git, resolved once from the caller's PATH
  OV                                         leading `-c` override list for every git invocation against the source
  kill_if_same(pid, starttime)               SIGKILL pid only when its start time is the recorded one

A run that ends with a leftover process, a survivor, or a failed process-group guard sets RunResult.internal
(`leftover-process`, `survivor`, `pgid-guard`); the caller maps that to ERROR `internal`. Standard library only.
"""
import ctypes
import os
import shutil
import signal
import subprocess
import time
from dataclasses import dataclass
from typing import Optional

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
TICK_S = 0.25  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
POLL_S = 0.05  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
_ACTIVE = False


class EngineInternal(Exception):
    """ERROR `internal`; .detail names the cause."""

    def __init__(self, detail):
        super().__init__(detail)
        self.detail = detail


@dataclass
class RunResult:
    rc: Optional[int] = None
    timed_out: bool = False
    killed_reason: Optional[str] = None
    peak_rss_mb: int = 0
    stdout_bytes: int = 0
    stderr_bytes: int = 0
    wall_s: float = 0.0
    descendants_seen: int = 0
    leftovers_killed: int = 0
    internal: Optional[str] = None


# Override set OV: leading -c options of every git invocation against the source (design 4.1). No include.path
# entry (it makes every invocation fail rc 128); repository includes are bounded by the runner timeout only.
OV = [
    "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null/none",
    "-c", "core.alternateRefsCommand=", "-c", "core.alternateRefsPrefixes=",
    "-c", "core.sshCommand=false", "-c", "core.askPass=",
    "-c", "credential.helper=", "-c", "diff.external=",
    "-c", "core.pager=cat", "-c", "core.editor=false",
    "-c", "sequence.editor=false", "-c", "gpg.program=false",
    "-c", "gpg.ssh.program=false", "-c", "gpg.x509.program=false",
    "-c", "core.useReplaceRefs=false", "-c", "core.commitGraph=false",
    "-c", "protocol.allow=never", "-c", "protocol.file.allow=always",
    "-c", "safe.bareRepository=all",
]


def enable_subreaper():
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(36, 1, 0, 0, 0) != 0:     # PR_SET_CHILD_SUBREAPER
        raise EngineInternal("subreaper-unavailable")


def trusted_git():
    path = shutil.which("git")
    if not path or not os.path.isabs(path):
        raise EngineInternal("git-not-found")
    return path


def base_env(git, home, cwd):
    """The base environment of every child; nothing is inherited (design 4.1)."""
    return {
        "PATH": "%s:/usr/bin:/bin" % os.path.dirname(git),
        "HOME": home,
        "LC_ALL": "C",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_SYSTEM": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_TERMINAL_PROMPT": "0",
        "GIT_ADVICE": "0",
        "GIT_NO_LAZY_FETCH": "1",
        "GIT_NO_REPLACE_OBJECTS": "1",
        "GIT_ATTR_NOSYSTEM": "1",
        "GIT_OPTIONAL_LOCKS": "0",
        "GIT_CEILING_DIRECTORIES": os.path.dirname(os.path.abspath(cwd)),
    }


def dropped_names(environ):
    """Names (never values) of caller variables that the base environment does not inherit."""
    return sorted(n for n in environ if n.startswith(("GIT_", "GITLEAKS_", "XDG_")))


# ---- /proc helpers -------------------------------------------------------------------------------------------

def _stat(pid):
    """(state, ppid, pgrp, starttime) of pid, or None."""
    try:
        with open("/proc/%d/stat" % pid) as fh:
            raw = fh.read()
        f = raw[raw.rindex(")") + 2:].split()
        return f[0], int(f[1]), int(f[2]), int(f[19])
    except (OSError, ValueError, IndexError):
        return None


def _rss_mb(pid):
    try:
        with open("/proc/%d/status" % pid) as fh:
            for line in fh:
                if line.startswith("VmRSS:"):
                    return int(line.split()[1]) // 1024
    except (OSError, ValueError):
        pass
    return 0


def _snapshot():
    """{pid: (state, ppid, pgrp, starttime)} of every process."""
    snap = {}
    for name in os.listdir("/proc"):
        if name.isdigit():
            st = _stat(int(name))
            if st:
                snap[int(name)] = st
    return snap


def _tracked(snap, root_pid):
    """Descendants of root_pid plus orphans reparented to this engine (ppid == our pid), never root_pid itself."""
    me = os.getpid()
    children = {}
    for pid, (_, ppid, _, _) in snap.items():
        children.setdefault(ppid, []).append(pid)
    found, stack = set(), [root_pid]
    while stack:
        cur = stack.pop()
        for ch in children.get(cur, ()):
            if ch not in found:
                found.add(ch)
                stack.append(ch)
    for pid, (_, ppid, _, _) in snap.items():
        if ppid == me and pid != root_pid:
            found.add(pid)
            stack.append(pid)
    # orphans may have their own descendants
    while stack:
        cur = stack.pop()
        for ch in children.get(cur, ()):
            if ch not in found:
                found.add(ch)
                stack.append(ch)
    found.discard(root_pid)
    found.discard(me)
    return found


def kill_if_same(pid, starttime):
    """SIGKILL pid only when it is the process with that start time (pid reuse guard)."""
    if not isinstance(pid, int) or pid <= 1 or pid == os.getpid():
        raise EngineInternal("pid-guard")
    st = _stat(pid)
    if st is None or st[3] != starttime:
        return False
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        return False
    return True


def _reap(pid):
    """Reap a killed orphan by pid (never waitpid(-1): that could steal the Popen child's status)."""
    try:
        os.waitpid(pid, os.WNOHANG)
    except ChildProcessError:
        pass


def run(argv, *, cwd, env, timeout_s, stdin_fd=None, stdout_path, stderr_path, max_stdout_bytes, max_rss_mb,
        free_space_watch=None):
    global _ACTIVE
    if _ACTIVE:
        raise EngineInternal("concurrent-run")
    if not argv or not os.path.isabs(argv[0]):
        raise EngineInternal("argv0-not-absolute")
    _ACTIVE = True
    try:
        return _run(argv, cwd, env, timeout_s, stdin_fd, stdout_path, stderr_path, max_stdout_bytes, max_rss_mb,
                    free_space_watch)
    finally:
        _ACTIVE = False


def _open_out(path):
    return os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_CLOEXEC, 0o600)


def _size(path):
    try:
        return os.stat(path).st_size
    except OSError:
        return 0


def _run(argv, cwd, env, timeout_s, stdin_fd, stdout_path, stderr_path, max_stdout_bytes, max_rss_mb, watch):
    res = RunResult()
    out_fd, err_fd = _open_out(stdout_path), _open_out(stderr_path)
    started = time.monotonic()
    try:
        p = subprocess.Popen(argv, cwd=cwd, env=env, stdin=stdin_fd if stdin_fd is not None else subprocess.DEVNULL,
                             stdout=out_fd, stderr=err_fd, close_fds=True, start_new_session=True)
    finally:
        os.close(out_fd)
        os.close(err_fd)
    seen = {}          # pid -> starttime of every tracked descendant ever seen
    pgid = None
    guard_ok = True
    try:
        pgid = os.getpgid(p.pid)
    except OSError:
        pgid = None
    if not (isinstance(pgid, int) and pgid > 1 and pgid != os.getpgrp()):
        guard_ok = False
        res.internal = "pgid-guard"
    peak = 0
    reason = None
    last_tick = 0.0
    while p.poll() is None:
        now = time.monotonic()
        if now - started >= timeout_s:
            reason = "timeout"
            break
        if now - last_tick >= TICK_S:
            last_tick = now
            snap = _snapshot()
            tracked = _tracked(snap, p.pid)
            rss = _rss_mb(p.pid) + sum(_rss_mb(t) for t in tracked if snap.get(t, ("Z",))[0] != "Z")
            peak = max(peak, rss)
            for t in tracked:
                seen.setdefault(t, snap[t][3])
            if _size(stdout_path) > max_stdout_bytes or _size(stderr_path) > max_stdout_bytes:
                reason = "stdout"
                break
            if rss > max_rss_mb:
                reason = "rss"
                break
            if watch is not None:
                try:
                    vfs = os.statvfs(watch[0])
                    if vfs.f_bavail * vfs.f_frsize < watch[1]:
                        reason = "disk"
                        break
                except OSError:
                    pass
        time.sleep(POLL_S)
    normal_exit = reason is None
    # ---- kill phase (after a budget overrun, or to find leftovers after a normal exit) --------------------
    killed_leftovers = 0
    if not normal_exit:
        if guard_ok:
            os.killpg(pgid, signal.SIGKILL)
        else:
            try:
                os.kill(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
    for round_no in range(3 if not normal_exit else 2):
        snap = _snapshot()
        tracked = _tracked(snap, p.pid) if p.poll() is None else _tracked(snap, -1)
        for t in tracked:
            st = snap.get(t)
            if st is None:
                continue
            seen.setdefault(t, st[3])
            if st[0] == "Z":
                _reap(t)
                continue
            if kill_if_same(t, st[3]):
                if normal_exit:
                    killed_leftovers += 1
        if not tracked:
            break
        time.sleep(0.1)  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
        for t in list(tracked):
            _reap(t)
    p.wait()
    res.rc = p.returncode
    # survivors
    snap = _snapshot()
    survivors = [t for t, stt in seen.items() if snap.get(t) and snap[t][3] == stt and snap[t][0] != "Z"]
    if survivors and res.internal is None:
        res.internal = "survivor"
    if killed_leftovers and res.internal is None:
        res.internal = "leftover-process"
    res.timed_out = reason == "timeout"
    res.killed_reason = reason
    res.peak_rss_mb = peak
    res.stdout_bytes, res.stderr_bytes = _size(stdout_path), _size(stderr_path)
    res.wall_s = time.monotonic() - started
    res.descendants_seen = len(seen)
    res.leftovers_killed = killed_leftovers
    return res
