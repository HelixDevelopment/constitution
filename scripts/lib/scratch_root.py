"""scratch_root.py -- Python front end of scripts/lib/scratch_root.sh (the one implementation of the location rule).

make_base(prefix, need_bytes) returns a fresh private scratch directory; make_copy_base(prefix, need_bytes) returns a fresh
directory for an isolated checkout copy (a clone, a worktree) which never lies in TMPDIR (section 12.9 rule 3). Both are chosen
by the shell library after the location check, the declared free-space floor and the byte budget. ScratchBlind (exit 2 of the
library: nothing could be measured) and ScratchRefused (exit 1: floor or budget) both derive from RuntimeError;
make_or_exit() maps them to the exit codes of the runners (2 = BLIND, 1 = refused, 77 = SKIP when asked and nothing is declared).
Every directory made here is removed at normal exit and on SIGTERM/SIGINT/SIGHUP, after the process's descendants were stopped
(a descendant in its own session would otherwise recreate files); a SIGKILL leaves it in the work-data area, never in the checkout.
"""
import atexit, os, pathlib, shutil, signal, subprocess, sys

_LIB = pathlib.Path(__file__).resolve().with_name("scratch_root.sh")
_made = []
_owner = None  # pid of the process that installed the cleanup; only that process removes the bases (a forked child must not)


class ScratchBlind(RuntimeError):
    pass


class ScratchRefused(RuntimeError):
    pass


class ScratchSkip(RuntimeError):
    """Exit 77 of the library (only with skip_undeclared): no work-data location is declared; an honest SKIP, not a failure."""


def _rm(path):
    r = os.path.realpath(path)
    if os.path.islink(path) or not os.path.isdir(r) or r not in _made:
        return
    try:
        os.chmod(r, 0o700)  # the base itself may have been made unreadable by the code under test
    except OSError:
        pass
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o700)
    shutil.rmtree(r, ignore_errors=True)


def remove(path):
    """Remove a directory made here now (not only at exit); anything else is refused."""
    _rm(path)
    r = os.path.realpath(path)
    if r in _made:
        _made.remove(r)


def _descendants(root_pid):
    """Pids whose parent chain leads to root_pid, from /proc. Only real pids above 1 owned by this uid are returned."""
    kids = {}
    me = os.getuid()
    for n in os.listdir("/proc"):
        if not n.isdigit():
            continue
        try:
            with open("/proc/%s/stat" % n) as f:
                s = f.read()
            rest = s[s.rindex(")") + 2:].split()
            ppid = int(rest[1])
            if rest[0] == "Z":  # a zombie is dead: it only waits for its parent to reap it
                continue
            if os.stat("/proc/%s" % n).st_uid != me:
                continue
        except (OSError, ValueError):
            continue
        kids.setdefault(ppid, []).append(int(n))
    out, todo = [], [root_pid]
    while todo:
        for k in kids.get(todo.pop(), []):
            if k > 1 and k != os.getpid() and k not in out:
                out.append(k)
                todo.append(k)
    return out


def _stop_descendants():
    """SIGTERM then SIGKILL every descendant of this process (single pids only, never a process group: section 11.4.263)."""
    import time
    for sig in (signal.SIGTERM, signal.SIGKILL):
        pids = _descendants(os.getpid())
        for p in pids:
            try:
                os.kill(p, sig)
            except OSError:
                pass
        if sig == signal.SIGTERM and pids:
            end = time.monotonic() + 15  # a child that cleans up after itself needs time to remove its own base
            while time.monotonic() < end and _descendants(os.getpid()):
                time.sleep(0.05)


def _cleanup_all():
    if _owner != os.getpid():  # a forked child inherits the handlers and the list: those belong to the parent
        return
    _stop_descendants()
    for m in list(_made):
        _rm(m)


def _on_signal(n, f):
    _cleanup_all()  # a no-op in a forked child
    os._exit(128 + n)


def _make(args, prefix, need_bytes):
    global _owner
    p = subprocess.run(["bash", str(_LIB), *args, prefix, str(int(need_bytes))], capture_output=True, text=True)
    if p.returncode != 0 or not p.stdout.strip():
        cls = ScratchRefused if p.returncode == 1 else ScratchSkip if p.returncode == 77 else ScratchBlind
        raise cls("scratch_root refused (rc=%d): %s" % (p.returncode, p.stderr.strip()))
    base = os.path.realpath(p.stdout.strip())
    if _owner != os.getpid():
        first = _owner is None
        _owner = os.getpid()
        if first:
            atexit.register(_cleanup_all)
            for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
                signal.signal(s, _on_signal)
        else:
            del _made[:]  # forked child that makes its own base: the inherited entries are the parent's, never this process's
    _made.append(base)
    return base


def make_base(prefix, need_bytes, skip_undeclared=False):
    return _make(["--skip-undeclared"] if skip_undeclared else [], prefix, need_bytes)


def make_copy_base(prefix, need_bytes, skip_undeclared=False):
    return _make(["--copy"] + (["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)


def make_or_exit(prefix, need_bytes, copy=False, skip_undeclared=False):
    """make_base / make_copy_base, but a refusal prints its reason and exits 2 (BLIND), 1 (refused) or, with skip_undeclared and no
    declared work-data location, 77 (SKIP reason=work_dir_undeclared; the full-suite runner records it as SKIP) instead of raising."""
    try:
        return (make_copy_base if copy else make_base)(prefix, need_bytes, skip_undeclared)
    except ScratchSkip as e:
        print("SKIP reason=work_dir_undeclared " + str(e), flush=True)
        sys.exit(77)
    except ScratchBlind as e:
        print("BLIND " + str(e), file=sys.stderr)
        sys.exit(2)
    except ScratchRefused as e:
        print("REFUSED " + str(e), file=sys.stderr)
        sys.exit(1)
