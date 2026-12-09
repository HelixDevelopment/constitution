# gate-logic instrument (§11.4.289(C)(2)), never evidence about opencode: an in-process I/O fence for the hermetic suite.
# install(): a sys.addaudithook that REFUSES (PermissionError) and LOGS, in THIS Python process only:
#   - an open / listdir / scandir of a path under the operator's OpenCode, Claude and Pi state
#     (~/.config/opencode, ~/.local/share/opencode, ~/.cache/opencode, ~/.local/state/opencode, ~/.opencode, ~/.claude*, ~/.pi),
#     judged by the RESOLVED path against both the named and the resolved form of each state dir (a symlinked parent included),
#   - a process start (subprocess.Popen, os.exec*, os.posix_spawn*) whose program resolves under ~/.opencode or is named
#     `opencode` / `claude*` / `pi`; when the program is a known wrapper (env, timeout, nice, ...) or a shell given a command
#     string (sh -c, bash -lc, `shell=True`), EVERY word of every following argument is checked the same way (over-approximation);
#     when a shell runs a SCRIPT FILE, only the script path is checked (its arguments are data for the script);
#   - an os.system call any of whose shell words is such a program;
#   - a connect / connect_ex / sendto / sendmsg of an AF_INET/AF_INET6 socket to an address that is not a loopback IP LITERAL
#     (127.0.0.0/8, ::1, ::ffff:127.x) or the name `localhost`, and a getaddrinfo / gethostbyname(_ex) / gethostbyaddr /
#     getnameinfo of anything else (a NAME other than localhost is refused, never string-matched: `127.evil.example` is refused),
#   - plus OCM_FENCE_NEEDLE (comma-separated extra paths): the positive control, a path the run legitimately opens.
# NOT covered (honest boundary, G9): commands a shell reads from a script file or from stdin, a path opened relative to a
# dir_fd (the audit event carries no dir_fd), file access through
# an already-open descriptor, native code / ctypes, and ANY process this one starts (a stub script, a shell): those run without
# the fence. A NAME passed to connect / sendto is resolved by the C socket layer BEFORE the audit event fires, so that lookup
# happens even though the call is then refused (socket.create_connection and urllib resolve through getaddrinfo, which is
# refused first). A ~/.claude* entry that is itself a symlink is matched by its resolved target only if that target lies under
# ~/.claude*. The external backstop is the review sandbox (no network, tmpfs home, canary binaries), not this file.
# The re-entrancy guard is per THREAD (a hook running in one thread never lets another thread's event through).
# ~ is the passwd home (never $HOME). Violations are appended to OCM_FENCE_LOG (one line: kind<TAB>detail) when set.
# usage as a wrapper: python3 -I fence.py DRIVER [ARGS...]   (runs DRIVER as __main__ under the fence)
import ipaddress, os, pwd, runpy, shlex, socket, sys, threading

_HOME = pwd.getpwuid(os.getuid()).pw_dir
_DIRS = [os.path.join(_HOME, p) for p in (".config/opencode", ".local/share/opencode", ".cache/opencode", ".local/state/opencode",
                                         ".opencode", ".pi")]
_DIRS += [r for r in map(os.path.realpath, list(_DIRS)) if r not in _DIRS]   # a state dir under a symlinked parent: its target too
_PREFIX_NAMES = [os.path.join(_HOME, ".claude")]          # ~/.claude, ~/.claude-*, ~/.claude.json ...
_PREFIX_NAMES += [x for x in [os.path.join(os.path.realpath(_HOME), ".claude")] if x not in _PREFIX_NAMES]   # a symlinked home
_PROGS = ("opencode", "pi")
_WRAPPERS = frozenset({"env", "timeout", "nice", "nohup", "stdbuf", "setsid", "ionice", "chrt", "taskset", "time", "xargs", "sudo",
                       "doas", "exec", "command", "flock", "unshare", "nsenter", "runuser", "su", "script", "watch", "strace", "ltrace"})
_SHELLS = frozenset({"sh", "bash", "dash", "zsh", "ksh", "mksh", "fish", "busybox"})
_state = threading.local()


def _needles():
    return [os.path.realpath(x) for x in os.environ.get("OCM_FENCE_NEEDLE", "").split(",") if x]


def forbidden_path(p) -> bool:
    if isinstance(p, int) or p is None:
        return False
    if isinstance(p, bytes):
        p = os.fsdecode(p)
    p = os.path.realpath(os.path.abspath(str(p)))
    for d in _DIRS + _needles():
        if p == d or p.startswith(d.rstrip("/") + "/"):
            return True
    return any(p.startswith(x) for x in _PREFIX_NAMES)


def forbidden_prog(prog) -> bool:
    if prog is None:
        return False
    prog = os.fsdecode(prog) if isinstance(prog, bytes) else str(prog)
    base = os.path.basename(prog)
    return forbidden_path(prog) or base in _PROGS or base.startswith("claude")


def _words(cmd) -> list:
    """Shell words of a command string (quotes removed, operators split off); a string shlex cannot parse is split on blanks."""
    cmd = os.fsdecode(cmd) if isinstance(cmd, bytes) else str(cmd)
    try:
        lx = shlex.shlex(cmd, posix=True, punctuation_chars=True)
        lx.whitespace_split = True
        return list(lx)
    except ValueError:
        return cmd.split()


def _s(x) -> str:
    return os.fsdecode(x) if isinstance(x, bytes) else str(x)


def _shell_command_mode(rest) -> bool:
    """A shell given a command string: any single-dash option cluster holding `c` (-c, -lc, -ec ...), at any position."""
    return any(a.startswith("-") and not a.startswith("--") and "c" in a[1:] for a in map(_s, rest))


def _shell_script(rest):
    """The script a shell runs when it has no command string: the first argument that is not an option (-o/-O/+o/+O take a value)."""
    it = iter(map(_s, rest))
    for a in it:
        if a in ("-o", "+o", "-O", "+O"):
            next(it, None)
        elif not a.startswith(("-", "+")):
            return a
    return None


def wrapped_forbidden(prog, argv) -> bool:
    """A known wrapper, or a shell given a command string (-c, shell=True): EVERY word of every following argument may name the
    program it starts (over-approximation). A shell running a SCRIPT FILE starts that script: only the script path is checked,
    because the script's own arguments are data (`bash engine.sh --agent opencode` is allowed; the script runs unfenced)."""
    base = os.path.basename(_s(prog or ""))
    rest = list(argv[1:]) if isinstance(argv, (list, tuple)) else []
    if base in _WRAPPERS or (base in _SHELLS and _shell_command_mode(rest)):
        return any(forbidden_prog(w) for a in rest for w in _words(a))
    if base in _SHELLS:
        return forbidden_prog(_shell_script(rest))
    return False


def _loopback(host) -> bool:
    if isinstance(host, (bytes, bytearray)):
        host = bytes(host).decode(errors="replace")
    h = str(host or "").strip().lower()
    if h in ("", "localhost"):
        return True
    try:
        ip = ipaddress.ip_address(h.strip("[]").split("%", 1)[0])
    except ValueError:
        return False                                     # a name is never trusted by its spelling (127.evil.example)
    return ip.is_loopback or bool(getattr(ip, "ipv4_mapped", None) and ip.ipv4_mapped.is_loopback)


def _addr_host(addr):
    return addr[0] if isinstance(addr, tuple) and addr else addr


def _inet(sock) -> bool:
    return getattr(sock, "family", None) in (socket.AF_INET, socket.AF_INET6)


def _log(kind, detail):
    f = os.environ.get("OCM_FENCE_LOG")
    if f:
        with open(f, "a") as fh:
            fh.write(f"{kind}\t{detail}\n")


def _hook(event, args):
    if getattr(_state, "busy", False):
        return
    _state.busy = True
    try:
        bad = None
        if event in ("open", "os.listdir", "os.scandir") and args and forbidden_path(args[0]):
            bad = (event, args[0])
        elif event == "subprocess.Popen":
            exe, argv = args[0], args[1]
            prog = exe if exe else (argv[0] if isinstance(argv, (list, tuple)) and argv else argv)
            if forbidden_prog(prog) or wrapped_forbidden(prog, argv):
                bad = (event, prog)
        elif event in ("os.exec", "os.posix_spawn") and args and forbidden_prog(args[0]):
            bad = (event, args[0])
        elif event in ("os.exec", "os.posix_spawn") and len(args) >= 2 and wrapped_forbidden(args[0], args[1]):
            bad = (event, f"{args[0]} (wrapped)")
        elif event == "os.system" and args and any(forbidden_prog(w) for w in _words(args[0])):
            bad = (event, "forbidden-program")
        elif event == "socket.connect" and len(args) >= 2:
            sock, addr = args[0], args[1]
            if _inet(sock) and not _loopback(_addr_host(addr)):
                bad = (event, "non-loopback")
        elif event == "socket.getaddrinfo" and args and not _loopback(args[0]):
            bad = (event, "non-loopback-name")
        elif event in ("socket.gethostbyname", "socket.gethostbyaddr") and args and not _loopback(args[0]):
            bad = (event, "non-loopback-name")
        elif event == "socket.getnameinfo" and args and not _loopback(_addr_host(args[0])):
            bad = (event, "non-loopback-name")
        elif event in ("socket.sendto", "socket.sendmsg") and len(args) >= 2 and args[1] is not None and _inet(args[0]) \
                and not _loopback(_addr_host(args[1])):
            bad = (event, "non-loopback")
        if bad:
            _log(bad[0], bad[1])
            raise PermissionError(f"fence: {bad[0]} refused")
    finally:
        _state.busy = False


def install():
    sys.addaudithook(_hook)


if __name__ == "__main__":
    drv = sys.argv[1]
    install()
    sys.argv = [drv] + sys.argv[2:]
    runpy.run_path(drv, run_name="__main__")
