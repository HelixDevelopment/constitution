# gate-logic instrument (§11.4.289(C)(2)), never evidence about opencode: an in-process I/O fence for the hermetic suite.
# install(): a sys.addaudithook that REFUSES (PermissionError) and LOGS, in THIS Python process only:
#   - an open / listdir / scandir (round 5: and every path-bearing file event in _PATH_EVENTS: walk, glob, chdir, xattr, remove,
#     rmdir, mkdir, chmod, chown, utime, truncate, chflags, rename, link, symlink, shutil copy/move/rmtree/archive) of a path under
#     the operator's OpenCode, Claude and Pi state
#     (~/.config/opencode, ~/.local/share/opencode, ~/.cache/opencode, ~/.local/state/opencode, ~/.opencode, ~/.claude*, ~/.pi),
#     judged by the RESOLVED path against both the named and the resolved form of each state dir (a symlinked parent included),
#   - a process start (subprocess.Popen, os.exec*, os.posix_spawn*) whose program resolves under ~/.opencode or is named
#     `opencode` / `claude*` / `pi`; when the program is a known wrapper (env, timeout, nice, ...) or a shell given a command
#     string (sh -c, bash -lc, `shell=True`), EVERY word of every following argument is checked the same way (over-approximation);
#     when a shell runs a SCRIPT FILE, only the script path is checked (its arguments are data for the script);
#   - (round 4) a process start through an interpreter / package LAUNCHER (_SCRIPT_LAUNCHERS node/nodejs/bun/deno/python/python3/
#     pythonN.M, _PKG_LAUNCHERS npx/bunx/pnpx, _SUBCMD_LAUNCHERS `bun x`, `npm exec|x`, `pnpm dlx|exec`, `yarn dlx`): the code
#     string after -c/-e/--eval/-p/--print (every name-like token, over-approximation), `-m MODULE`, the FIRST positional argument
#     of a script launcher as the script path, and EVERY positional argument of a package launcher as a package name, as
#     well as the value of its -p / --package / --package=X option (opencode, opencode-ai, pi, pi-coding-agent, claude*; scope
#     and @version stripped, case folded, `_` read as `-` so `-m opencode_ai` matches); the same check runs on the words after a
#     wrapper or inside a shell command string (`env npx opencode-ai`, `sh -c "bun x opencode-ai"`);
#   - an os.system call any of whose shell words is such a program, or a launcher word followed by one;
#   - a connect / connect_ex / sendto / sendmsg of an AF_INET/AF_INET6 socket to an address that is not a loopback IP LITERAL
#     (127.0.0.0/8, ::1, ::ffff:127.x) or the name `localhost`, and a getaddrinfo / gethostbyname(_ex) / gethostbyaddr /
#     getnameinfo of anything else (a NAME other than localhost is refused, never string-matched: `127.evil.example` is refused),
#   - plus OCM_FENCE_NEEDLE (comma-separated extra paths): the positive control, a path the run legitimately opens.
# NOT covered (honest boundary, G9; round 5 supersedes the round-4 launcher list above with the default-deny rule below, and models
# the value options of the parsed families): a RENAMED COPY of a forbidden binary (not a symlink; nothing ties the copy to the
# name), a program name built at run time inside launcher code, file state read by os.stat / os.access (no audit event), commands a shell reads from a script file or from stdin, a path opened relative to a
# dir_fd (the audit event carries no dir_fd), file access through
# an already-open descriptor, native code / ctypes, and ANY process this one starts (a stub script, a shell): those run without
# the fence. A NAME passed to connect / sendto is resolved by the C socket layer BEFORE the audit event fires, so that lookup
# happens even though the call is then refused (socket.create_connection and urllib resolve through getaddrinfo, which is
# refused first). A ~/.claude* entry that is itself a symlink is matched by its resolved target only if that target lies under
# ~/.claude*. The external backstop is the review sandbox (no network, tmpfs home, canary binaries), not this file.
# The re-entrancy guard is per THREAD (a hook running in one thread never lets another thread's event through).
# ~ is the passwd home (never $HOME). Violations are appended to OCM_FENCE_LOG (one line: kind<TAB>detail) when set.
# usage as a wrapper: python3 -I fence.py DRIVER [ARGS...]   (runs DRIVER as __main__ under the fence)
import ipaddress, os, pwd, re, runpy, shlex, shutil, socket, sys, threading

_HOME = pwd.getpwuid(os.getuid()).pw_dir
_DIRS = [os.path.join(_HOME, p) for p in (".config/opencode", ".local/share/opencode", ".cache/opencode", ".local/state/opencode",
                                         ".opencode", ".pi")]
_DIRS += [r for r in map(os.path.realpath, list(_DIRS)) if r not in _DIRS]   # a state dir under a symlinked parent: its target too
_PREFIX_NAMES = [os.path.join(_HOME, ".claude")]          # ~/.claude, ~/.claude-*, ~/.claude.json ...
_PREFIX_NAMES += [x for x in [os.path.join(os.path.realpath(_HOME), ".claude")] if x not in _PREFIX_NAMES]   # a symlinked home
_PROGS = ("opencode", "pi")
_PKG_NAMES = frozenset({"opencode", "opencode-ai", "pi", "pi-coding-agent"})
# Round 5 (structural): DEFAULT-DENY for process starts. A started program's arguments are checked IN FULL (every argument, every
# `=` part, every shell word, every name-like code token, ~ and $HOME read as the passwd home) unless the program is one of the
# few kinds whose later arguments are DATA and that are parsed per kind below: a shell running a SCRIPT FILE, an interpreter running
# a script / code / module (python*, node, nodejs, deno, bun), and a package manager subcommand that does not run anything
# (npm/pnpm/yarn/bun install ...). So every wrapper (env, timeout, bwrap, systemd-run, firejail, setpriv, prlimit, faketime,
# xvfb-run, dbus-run-session, tmux, valgrind, chroot, catchsegv, a renamed copy ...) and every unknown program is fully checked
# without being listed. The parse tables below are the ONLY lists; the units generate their controls from pinned copies of them.
_SHELLS = frozenset({"sh", "bash", "dash", "zsh", "ksh", "mksh", "fish"})          # busybox is NOT a shell here: it is fully checked
_SHELL_VALUE_OPTS = frozenset({"--rcfile", "--init-file"})   # -o/+o/-O/+O: any cluster holding o/O (rule below)
_PY_VALUE_CHARS = "WX"                    # python -W X / -X X (value attached or next); c and m end the options
_PY_VALUE_LONG = frozenset({"--check-hash-based-pycs"})
_NODE_CODE_OPTS = frozenset({"-e", "--eval", "-p", "--print"})
_NODE_VALUE_OPTS = frozenset({"-r", "--require", "--import", "--loader", "--experimental-loader", "-C", "--conditions", "--input-type",
                              "--title", "--env-file", "--inspect-port", "--redirect-warnings", "--report-dir", "--watch-path"})
_DENO_RUNNING = frozenset({"run", "x", "eval", "repl", "test", "serve", "task", "compile", "install", "bench", "jupyter"})
_PKGMGRS = frozenset({"npm", "pnpm", "yarn", "bun", "npx", "bunx", "pnpx"})
_PKG_INERT = frozenset({"install", "i", "add", "remove", "rm", "uninstall", "un", "ci", "update", "up", "upgrade", "ls", "list",
                        "outdated", "audit", "info", "view", "show", "pack", "publish", "config", "cache", "init", "login",
                        "logout", "whoami", "version", "help", "link", "unlink", "prune", "dedupe", "why"})
_state = threading.local()


def _needles():
    return [os.path.realpath(x) for x in os.environ.get("OCM_FENCE_NEEDLE", "").split(",") if x]


def _expand(p: str) -> str:
    """~ / ~/x / $HOME / ${HOME} read as the PASSWD home (the fence never trusts $HOME)."""
    if p == "~" or p.startswith("~/"):
        p = _HOME + p[1:]
    for v in ("${HOME}", "$HOME"):
        if p.startswith(v):
            p = _HOME + p[len(v):]
    return p


def forbidden_path(p) -> bool:
    if isinstance(p, int) or p is None:
        return False
    if isinstance(p, bytes):
        p = os.fsdecode(p)
    p = os.path.realpath(os.path.abspath(_expand(str(p))))
    for d in _DIRS + _needles():
        if p == d or p.startswith(d.rstrip("/") + "/"):
            return True
    return any(p.startswith(x) for x in _PREFIX_NAMES)


def _which(name, path_env):
    """F5: a BARE program name resolved through PATH (the started process's PATH when known), never against the cwd."""
    if not name or "/" in name:
        return None
    try:
        return shutil.which(name, path=path_env if path_env is not None else os.environ.get("PATH", os.defpath))
    except (OSError, ValueError):
        return None


def forbidden_prog(prog, path_env=None) -> bool:
    if prog is None:
        return False
    prog = os.fsdecode(prog) if isinstance(prog, bytes) else str(prog)
    base = os.path.basename(prog)
    if forbidden_path(prog) or base in _PROGS or base.startswith("claude"):
        return True
    w = _which(prog, path_env)
    if w:
        r = os.path.realpath(w)
        return forbidden_path(r) or os.path.basename(r) in _PROGS or os.path.basename(r).startswith("claude")
    return False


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


def _pkg_forbidden(w, path_env=None) -> bool:
    """A package spec naming opencode / pi / claude* (`opencode-ai@1@x`, `npm:opencode-ai`, `@anthropic-ai/claude-code`), or a
    forbidden program. The registry scheme (npm:, jsr:) and the scope are stripped, the version is cut at the FIRST `@` after the
    name, case is folded, `_` reads as `-` (`-m opencode_ai`)."""
    n = _s(w)
    if re.match(r"[a-z]+:(?!/)", n):
        n = n.split(":", 1)[1]
    if n.startswith("@") and "/" in n:
        n = n.split("/", 1)[1]
    n = n.split("@", 1)[0].lower().replace("_", "-")
    return forbidden_prog(w, path_env) or n in _PKG_NAMES or n.startswith("claude")


_TOKEN = re.compile(r"[A-Za-z0-9_.@/~+$:{}-]+")


def _word_forbidden(w, path_env=None) -> bool:
    """One argument, checked IN FULL: itself, each `=` part, each shell word, each name-like token (over-approximation)."""
    w = _s(w)
    parts = {w, *w.split("="), *w.split(":")}
    for x in list(parts):
        parts.update(_words(x))
    for x in list(parts):
        parts.update(_TOKEN.findall(x))
    return any(p and (forbidden_prog(p, path_env) or _pkg_forbidden(p, path_env)) for p in parts)


def _words_forbidden(words, path_env=None) -> bool:
    return any(_word_forbidden(w, path_env) for w in words)


def _shell_command_mode(rest) -> bool:
    """A shell given a command string: any single-dash option cluster holding `c` (-c, -lc, -ec ...), at any position."""
    return any(a.startswith("-") and not a.startswith("--") and "c" in a[1:] for a in map(_s, rest))


def _shell_script_forbidden(rest, path_env=None) -> bool:
    """A shell with no command string: its options, option VALUES (checked too) and the SCRIPT (first plain argument); the
    script's own arguments are data. A cluster holding o/O (`-eo pipefail`) takes the next argument as its value."""
    it = iter(map(_s, rest))
    for a in it:
        if a in _SHELL_VALUE_OPTS or (a[:1] in ("-", "+") and not a.startswith("--") and ("o" in a[1:] or "O" in a[1:])):
            v = next(it, None)
            if v is not None and _word_forbidden(v, path_env):
                return True
        elif a.startswith(("-", "+")):
            if _word_forbidden(a, path_env):
                return True
        else:
            return _word_forbidden(a, path_env)
    return False


def _python_forbidden(rest, path_env=None) -> bool:
    """python[N[.M]]: clusters (-Ic, -IcCODE, -Im MOD, -mMOD), -W/-X values, --x=y; -c CODE / -m MOD / the SCRIPT end the
    interpreter's options (what follows is data). Every option value and the code / module / script are checked in full."""
    it = iter(map(_s, rest))
    for a in it:
        if a == "--":
            return _word_forbidden(next(it, ""), path_env)
        if a.startswith("--"):
            k, eq, v = a.partition("=")
            if not eq and k in _PY_VALUE_LONG:
                v = next(it, "")
            if _word_forbidden(a, path_env) or (v and _word_forbidden(v, path_env)):
                return True
            continue
        if a.startswith("-") and len(a) > 1:
            for i, ch in enumerate(a[1:], 1):
                if ch in "cm" or ch in _PY_VALUE_CHARS:
                    v = a[i + 1:] or next(it, "")
                    if _word_forbidden(v, path_env):
                        return True
                    if ch in "cm":
                        return False
                    break
            continue
        return _word_forbidden(a, path_env)                # the script; its own arguments are data
    return False


def _node_forbidden(rest, path_env=None, deno=False) -> bool:
    """node/nodejs (and deno after its subcommand): -e/-p/--eval/--print CODE (clusters such as -pe, `=` forms), value options
    (-r MOD, --import MOD ...) checked; an UNKNOWN long option without `=` may take a value, so the next plain argument is checked
    as well and does not count as the script; the script ends the options."""
    it, maybe_value = iter(map(_s, rest)), False
    for a in it:
        if a == "--":
            return _word_forbidden(next(it, ""), path_env)
        if a.startswith("-") and len(a) > 1:
            k, eq, v = a.partition("=")
            if _word_forbidden(a, path_env):
                return True
            if eq:
                if k in _NODE_CODE_OPTS:
                    return False
                continue
            code = k in _NODE_CODE_OPTS or (not k.startswith("--") and len(k) > 2 and ("e" in k[1:] or "p" in k[1:]))
            if code or k in _NODE_VALUE_OPTS:
                if _word_forbidden(next(it, ""), path_env):
                    return True
                if code:
                    return False
            elif k.startswith("--"):
                maybe_value = True
            continue
        if _word_forbidden(a, path_env):
            return True
        if maybe_value:
            maybe_value = False
            continue
        return False                                         # the script; its own arguments are data
    return False


def _deno_forbidden(rest, path_env=None) -> bool:
    rest = [_s(a) for a in rest]
    i = next((k for k, a in enumerate(rest) if not a.startswith("-")), None)
    if i is None:
        return _words_forbidden(rest, path_env)
    if _words_forbidden(rest[:i + 1], path_env):
        return True
    if rest[i] in _DENO_RUNNING:
        return _node_forbidden(rest[i + 1:], path_env, deno=True) or (rest[i] in ("eval", "x", "task") and _words_forbidden(rest[i + 1:], path_env))
    return False                                             # `deno SCRIPT`: the script was checked; its arguments are data


def _pkgmgr_forbidden(base, rest, path_env=None) -> bool:
    """npx/bunx/pnpx: every argument in full. npm/pnpm/yarn/bun: the first plain argument is the subcommand; an INERT subcommand
    (install, add, ls ...) runs nothing and its arguments are data; ANY other subcommand (exec, x, dlx, run, start, a bin name for
    yarn/bun ...) is checked in full with its arguments."""
    rest = [_s(a) for a in rest]
    if base in ("npx", "bunx", "pnpx"):
        return _words_forbidden(rest, path_env)
    i = next((k for k, a in enumerate(rest) if not a.startswith("-")), None)
    if i is None:
        return _words_forbidden(rest, path_env)
    if rest[i] in _PKG_INERT:
        return _words_forbidden(rest[:i], path_env)
    if base == "bun" and rest[i] not in ("run", "x", "exec") and ("/" in rest[i] or rest[i].endswith((".js", ".ts", ".mjs", ".cjs", ".tsx"))):
        return _word_forbidden(rest[i], path_env) or _words_forbidden(rest[:i], path_env)   # `bun SCRIPT args`: args are data
    return _words_forbidden(rest, path_env)


def _family(base):
    if base in _SHELLS:
        return "shell"
    if re.fullmatch(r"python[0-9]*(?:\.[0-9]+)*", base):
        return "python"
    if base in ("node", "nodejs"):
        return "node"
    if base == "deno":
        return "deno"
    if base in _PKGMGRS:
        return "pkg"
    return None


def wrapped_forbidden(prog, argv, path_env=None) -> bool:
    """DEFAULT-DENY: the program's arguments are checked in full unless its kind (above) says which of them are data."""
    base = os.path.basename(_s(prog or ""))
    rest = list(argv[1:]) if isinstance(argv, (list, tuple)) else ([argv] if isinstance(argv, (str, bytes)) else [])
    fam = _family(base)
    if fam == "shell":
        return _words_forbidden(rest, path_env) if _shell_command_mode(rest) else _shell_script_forbidden(rest, path_env)
    if fam == "python":
        return _python_forbidden(rest, path_env)
    if fam == "node":
        return _node_forbidden(rest, path_env)
    if fam == "deno":
        return _deno_forbidden(rest, path_env)
    if fam == "pkg":
        return _pkgmgr_forbidden(base, rest, path_env)
    return _words_forbidden(rest, path_env)


def _launcher_forbidden(prog, args) -> bool:
    """Kept for the round-4 call sites: the per-kind parse of `prog args` (== wrapped_forbidden on [prog] + args)."""
    return wrapped_forbidden(prog, [prog] + list(args))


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


# Path-bearing audit events: (argument positions that are paths). Reads AND mutations of the operator's state are refused:
# open/listdir/scandir/walk/glob/chdir/getxattr/listxattr and remove/rmdir/mkdir/rename/link/symlink/chmod/chown/utime/truncate/
# chflags/setxattr/removexattr and the shutil tree/copy/move/archive events. os.stat has no audit event (existence only, a gap).
_PATH_EVENTS = {"open": (0,), "os.listdir": (0,), "os.scandir": (0,), "os.walk": (0,), "glob.glob": (0,), "os.chdir": (0,),
                "os.getxattr": (0,), "os.listxattr": (0,), "os.remove": (0,), "os.rmdir": (0,), "os.mkdir": (0,), "os.rename": (0, 1),
                "os.link": (0, 1), "os.symlink": (0, 1), "os.chmod": (0,), "os.chown": (0,), "os.utime": (0,), "os.truncate": (0,),
                "os.chflags": (0,), "os.setxattr": (0,), "os.removexattr": (0,), "shutil.rmtree": (0,), "shutil.copyfile": (0, 1),
                "shutil.copymode": (0, 1), "shutil.copystat": (0, 1), "shutil.copytree": (0, 1), "shutil.move": (0, 1),
                "shutil.make_archive": (0, 2), "shutil.unpack_archive": (0, 1)}


def _env_path(env):
    if isinstance(env, dict):
        v = env.get("PATH", env.get(b"PATH"))
        return _s(v) if v is not None else ""
    return None


def _hook(event, args):
    if getattr(_state, "busy", False):
        return
    _state.busy = True
    try:
        bad = None
        if event in _PATH_EVENTS and args:
            for i in _PATH_EVENTS[event]:
                if i < len(args) and forbidden_path(args[i]):
                    bad = (event, args[i]); break
        elif event == "subprocess.Popen":
            exe, argv = args[0], args[1]
            pe = _env_path(args[3]) if len(args) > 3 else None
            prog = exe if exe else (argv[0] if isinstance(argv, (list, tuple)) and argv else argv)
            if forbidden_prog(prog, pe) or wrapped_forbidden(prog, argv, pe):
                bad = (event, prog)
        elif event in ("os.exec", "os.posix_spawn") and args:
            pe = _env_path(args[2]) if len(args) > 2 else None
            if forbidden_prog(args[0], pe):
                bad = (event, args[0])
            elif len(args) >= 2 and wrapped_forbidden(args[0], args[1], pe):
                bad = (event, f"{args[0]} (wrapped)")
        elif event == "os.system" and args and _words_forbidden(_words(args[0])):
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
