#!/usr/bin/env python3
"""d20_jail.py - bubblewrap allowlist jail for every child of the Claude live matrix (D20 by construction).

Purpose: a child process of the matrix must not be ABLE to reach the operator's native Claude Toolkit config dirs
  (~/.claude-claude1..5, ~/.claude1..5) or the real `claude` binary. The jail gives the child a mount namespace that
  contains only an allowlist of read-only system trees (/usr, /etc and the /bin, /lib* symlinks), an EMPTY tmpfs /home,
  /tmp and /run, the project root, the run's scratch dir, and explicitly declared tool binds. The real binary is bound
  only when the caller passes it (the C1 leg), read-only, at REAL_CLAUDE_IN_JAIL. A pid namespace (--unshare-pid) hides
  every host process (/proc/<pid>/cwd of a host process cannot be followed). See docs/qa/claude_live/THREAT_BOUNDARY.md,
  mechanisms M1..M7. M8 (IPC over the shared network namespace) stays open unless unshare_net=True (operator decision OD-7).
Usage (library):
  from d20_jail import ToolBind, build_jail_argv, jail_selfcheck, resolve_bind_source
  argv = build_jail_argv(scratch, project, tool_binds=[...], real_claude=None) + ["sh", "-c", "..."]
  chk = jail_selfcheck(scratch, project)       # JailCheck(ok, reasons)
Usage (CLI): python3 -I scripts/testing/d20_jail.py selfcheck --scratch DIR --project DIR  -> exit 0 ok, 2 blind.
Inputs: paths; the bwrap binary on PATH (or D20_BWRAP). Outputs: argv lists; JailCheck. Side-effects: selfcheck runs
  one jailed `sh`; nothing else. Never runs `claude` or any claude1..5 alias; never opens a native dir (the selfcheck
  probes run INSIDE the jail, where those paths do not exist).
Dependencies: bwrap (bubblewrap >= 0.4), Python 3.10+.
Cross-references: scripts/testing/d20_verifier.py, scripts/testing/test_d20_jail.py,
  scripts/testing/live_claude_matrix.py, docs/guides/d20_jail_and_verifier.md.
"""
from __future__ import annotations

import hashlib
import os
import pwd
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

REAL_CLAUDE_IN_JAIL = "/opt/claude/claude"
JAIL_PATH_ENV = "/usr/local/bin:/usr/bin:/bin"
# native config dir names (operator decision D20): .claude-claude1..5 and the stale .claude1..5 form
NATIVE_DIR_RE = re.compile(r"(^|/)\.claude(-claude[1-5]|[1-5])(/|$)")
SYSTEM_RO = ("/usr", "/etc")
SYSTEM_LINKS = ("/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32")
TMPFS = ("/home", "/tmp", "/run", "/var", "/opt", "/mnt", "/media", "/srv", "/root")


class JailError(Exception):
    """A bind source is native, missing or unresolvable, or the jail cannot be built: the run is BLIND."""


@dataclass(frozen=True)
class ToolBind:
    src: Path
    dest: str
    ro: bool = True
    sha256: str = ""


@dataclass
class JailCheck:
    ok: bool
    reasons: list[str] = field(default_factory=list)
    probes: dict[str, str] = field(default_factory=dict)


def real_home() -> str:
    return pwd.getpwuid(os.getuid()).pw_dir


def bwrap_path() -> str | None:
    cand = os.environ.get("D20_BWRAP") or shutil.which("bwrap")
    return cand if cand and os.access(cand, os.X_OK) else None


def is_native_path(p: str) -> bool:
    return bool(NATIVE_DIR_RE.search(p))


def resolve_bind_source(src: Path) -> Path:
    """Resolve src fully; refuse when the lexical OR the resolved path names a native dir, or the path is missing."""
    s = str(src)
    if is_native_path(s):
        raise JailError(f"bind source names a native dir: {s}")
    try:
        r = Path(os.path.realpath(s, strict=True))
    except OSError as exc:
        raise JailError(f"bind source not resolvable: {s}: {exc.strerror}") from exc
    if is_native_path(str(r)):
        raise JailError(f"bind source resolves into a native dir: {s} -> {r}")
    return r


def sha256_of(p: Path) -> str:
    """File: sha256 of the content. Directory: sha256 of a sorted manifest (relpath, size, mode) - metadata, not content."""
    h = hashlib.sha256()
    if p.is_file():
        with open(p, "rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                h.update(chunk)
        return h.hexdigest()
    for root, dirs, files in os.walk(p):
        dirs.sort()
        for f in sorted(files):
            fp = os.path.join(root, f)
            try:
                st = os.lstat(fp)
            except OSError:
                continue
            h.update(f"{os.path.relpath(fp, p)}\0{st.st_size}\0{st.st_mode}\n".encode())
    return "dirmanifest:" + h.hexdigest()


def make_tool_bind(src: Path, dest: str | None = None, ro: bool = True) -> ToolBind:
    r = resolve_bind_source(src)
    return ToolBind(src=r, dest=dest or str(r), ro=ro, sha256=sha256_of(r))


def build_jail_argv(scratch: Path, project: Path, tool_binds: list[ToolBind] | tuple = (),
                    real_claude: Path | None = None, jail_home: Path | None = None,
                    env: dict[str, str] | None = None, project_rw: bool = True,
                    unshare_net: bool = False, chdir: Path | None = None) -> list[str]:
    """Return the bwrap argv prefix (ending in "--"). Every path is checked non-native before it is bound."""
    bw = bwrap_path()
    if not bw:
        raise JailError("bwrap not found (install bubblewrap or set D20_BWRAP)")
    scratch_r = resolve_bind_source(Path(scratch))
    project_r = resolve_bind_source(Path(project))
    home = Path(jail_home) if jail_home else scratch_r / "home"
    if not str(home).startswith(str(scratch_r) + "/"):
        raise JailError(f"jail HOME must be inside scratch: {home}")
    home.mkdir(parents=True, exist_ok=True)
    argv = [bw, "--die-with-parent", "--unshare-pid", "--unshare-ipc", "--unshare-uts", "--new-session"]
    if unshare_net:
        argv.append("--unshare-net")
    argv += ["--proc", "/proc", "--dev", "/dev"]
    for d in SYSTEM_RO:
        argv += ["--ro-bind", d, d]
    for ln in SYSTEM_LINKS:
        if os.path.islink(ln):
            argv += ["--symlink", os.readlink(ln), ln]
        elif os.path.isdir(ln):
            argv += ["--ro-bind", ln, ln]
    for t in TMPFS:
        argv += ["--tmpfs", t]
    argv += ["--bind" if project_rw else "--ro-bind", str(project_r), str(project_r)]
    argv += ["--bind", str(scratch_r), str(scratch_r)]
    for tb in tool_binds:
        src = resolve_bind_source(tb.src)
        if is_native_path(tb.dest):
            raise JailError(f"tool bind destination names a native dir: {tb.dest}")
        argv += ["--ro-bind" if tb.ro else "--bind", str(src), tb.dest]
    if real_claude is not None:
        rc = resolve_bind_source(Path(real_claude))
        if not rc.is_file():
            raise JailError(f"real claude is not a regular file: {rc}")
        argv += ["--ro-bind", str(rc), REAL_CLAUDE_IN_JAIL]
    argv += ["--clearenv"]
    base_env = {"PATH": JAIL_PATH_ENV, "HOME": str(home), "TMPDIR": str(scratch_r / "tmp"),
                "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"}
    (scratch_r / "tmp").mkdir(exist_ok=True)
    for k, v in {**base_env, **(env or {})}.items():
        if is_native_path(str(v)):
            raise JailError(f"env value names a native dir: {k}")
        argv += ["--setenv", k, str(v)]
    argv += ["--chdir", str(chdir or project_r), "--"]
    return argv


def jail_selfcheck(scratch: Path, project: Path, timeout: float = 30.0) -> JailCheck:
    """Positive and negative needles inside a fresh jail. ok only when every probe gives its expected answer."""
    chk = JailCheck(ok=False)
    try:
        argv = build_jail_argv(scratch, project)
    except JailError as exc:
        chk.reasons.append(str(exc))
        return chk
    home_in = str(Path(os.path.realpath(scratch)) / "home")
    rh = real_home()
    natives = [f"{rh}/.claude-claude{i}" for i in range(1, 6)] + [f"{rh}/.claude{i}" for i in range(1, 6)]
    script = (
        'r() { if eval "$2"; then echo "$1=yes"; else echo "$1=no"; fi; }\n'
        f'r real_home "test -e \'{rh}\'"\n'
        f'r jail_home "test -d \'{home_in}\' && test -w \'{home_in}\'"\n'
        'r home_empty "test -d /home && [ -z \\"$(ls -A /home)\\" ]"\n'
        'r claude_on_path "command -v claude >/dev/null 2>&1"\n'
        'r pid1_is_init "tr \'\\000\' \'\\n\' </proc/1/cmdline | head -n 1 | grep -q \'bwrap$\'"\n'
        'r host_pid_visible "test -e /proc/$PPID_HOST"\n'
        + "".join(f'r native_{i} "test -e \'{d}\'"\n' for i, d in enumerate(natives))
    )
    env = {**os.environ}
    try:
        p = subprocess.run(argv + ["/usr/bin/env", f"PPID_HOST={os.getpid()}", "sh", "-c", script],
                           capture_output=True, text=True, timeout=timeout, close_fds=True, env=env)
    except (OSError, subprocess.TimeoutExpired) as exc:
        chk.reasons.append(f"jail did not run: {exc}")
        return chk
    for line in p.stdout.splitlines():
        k, _, v = line.partition("=")
        chk.probes[k] = v
    want = {"real_home": "no", "jail_home": "yes", "home_empty": "yes", "claude_on_path": "no",
            "pid1_is_init": "yes", "host_pid_visible": "no"}
    want.update({f"native_{i}": "no" for i in range(len(natives))})
    for k, v in want.items():
        if chk.probes.get(k) != v:
            chk.reasons.append(f"probe {k}: want {v}, got {chk.probes.get(k, '<missing>')}")
    if p.returncode != 0:
        chk.reasons.append(f"jail exited {p.returncode}: {p.stderr.strip()[:200]}")
    chk.ok = not chk.reasons
    return chk


def _main(argv: list[str]) -> int:
    import argparse
    ap = argparse.ArgumentParser(description="D20 jail self-check")
    ap.add_argument("cmd", choices=["selfcheck"])
    ap.add_argument("--scratch", required=True)
    ap.add_argument("--project", required=True)
    a = ap.parse_args(argv)
    c = jail_selfcheck(Path(a.scratch), Path(a.project))
    for k in sorted(c.probes):
        print(f"probe {k}={c.probes[k]}")
    print("JAIL_SELFCHECK=" + ("OK" if c.ok else "BLIND"))
    for r in c.reasons:
        print("reason: " + r, file=sys.stderr)
    return 0 if c.ok else 2


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
