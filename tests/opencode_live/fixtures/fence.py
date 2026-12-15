# gate-logic instrument (§11.4.289(C)(2)), never evidence about opencode: an in-process I/O fence for the hermetic suite.
# install(): a sys.addaudithook that REFUSES (PermissionError) and LOGS
#   - any open / listdir / scandir under the operator's OpenCode, Claude and Pi state
#     (~/.config/opencode, ~/.local/share/opencode, ~/.cache/opencode, ~/.local/state/opencode, ~/.opencode, ~/.claude*, ~/.pi),
#   - any process start whose program resolves under ~/.opencode, or is named `opencode` / `claude*` / `pi` on PATH,
#   - any connect to a non-loopback address and any name resolution of a non-loopback host,
#   - plus OCM_FENCE_NEEDLE (comma-separated extra paths): the positive control, a path the run legitimately opens.
# ~ is the passwd home (never $HOME). Violations are appended to OCM_FENCE_LOG (one line: kind<TAB>detail) when set.
# usage as a wrapper: python3 -I fence.py DRIVER [ARGS...]   (runs DRIVER as __main__ under the fence)
import os, pwd, runpy, socket, sys

_HOME = pwd.getpwuid(os.getuid()).pw_dir
_DIRS = [os.path.join(_HOME, p) for p in (".config/opencode", ".local/share/opencode", ".cache/opencode", ".local/state/opencode",
                                         ".opencode", ".pi")]
_PREFIX_NAMES = [os.path.join(_HOME, ".claude")]          # ~/.claude, ~/.claude-*, ~/.claude.json ...
_PROGS = ("opencode", "pi")
_busy = [False]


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


def _loopback(host) -> bool:
    if isinstance(host, (bytes, bytearray)):
        host = bytes(host).decode(errors="replace")
    h = str(host or "").lower()
    return h in ("localhost", "::1", "") or h.startswith("127.") or h.startswith("::ffff:127.")


def _log(kind, detail):
    f = os.environ.get("OCM_FENCE_LOG")
    if f:
        with open(f, "a") as fh:
            fh.write(f"{kind}\t{detail}\n")


def _hook(event, args):
    if _busy[0]:
        return
    _busy[0] = True
    try:
        bad = None
        if event in ("open", "os.listdir", "os.scandir") and args and forbidden_path(args[0]):
            bad = (event, args[0])
        elif event == "subprocess.Popen":
            exe, argv = args[0], args[1]
            prog = exe if exe else (argv[0] if isinstance(argv, (list, tuple)) and argv else argv)
            if forbidden_prog(prog):
                bad = (event, prog)
        elif event in ("os.exec", "os.posix_spawn") and args and forbidden_prog(args[0]):
            bad = (event, args[0])
        elif event == "socket.connect" and len(args) >= 2:
            sock, addr = args[0], args[1]
            if getattr(sock, "family", None) in (socket.AF_INET, socket.AF_INET6) and not _loopback(addr[0] if isinstance(addr, tuple) else addr):
                bad = (event, "non-loopback")
        elif event == "socket.getaddrinfo" and args and not _loopback(args[0]):
            bad = (event, "non-loopback-name")
        if bad:
            _log(bad[0], bad[1])
            raise PermissionError(f"fence: {bad[0]} refused")
    finally:
        _busy[0] = False


def install():
    sys.addaudithook(_hook)


if __name__ == "__main__":
    drv = sys.argv[1]
    install()
    sys.argv = [drv] + sys.argv[2:]
    runpy.run_path(drv, run_name="__main__")
