#!/usr/bin/env python3
"""test_d20_jail.py - the dossier's decisive experiments (§3.2) as a repeatable test of scripts/testing/d20_jail.py.

Purpose: every reach shape found by review round 5 (RP1, RP2a..e, RP3b, RP4, RP5, RP6) and by the re-analysis (NEW-4
  /proc/<pid>, NEW-5 ld.so and memfd) is run twice against a SYNTHETIC decoy (a mktemp `home/.claude-claude3` with a
  `secret` file and a stand-in "real claude" = a copy of /usr/bin/dash): once without the jail (positive control: it
  MUST reach, so the instrument can see) and once inside the jail (it must NOT reach). Negative controls (allowed
  execs through the same mechanisms) must work inside the jail, so a jail that simply breaks everything fails.
  Review round 1 of the v2 vehicle (F4, F8, F10, F11) added: a structural assertion of every hardening flag and bind
  mode (test-owned expectations, independent of d20_jail.check_argv); builder refusals (no seccomp fd, a too-broad or
  ancestor bind source, a directory tool bind, a read-write tool bind, a native or malformed tool destination, a jail
  HOME outside the scratch); runtime probes (a write to a tool bind and to the real-claude bind fails with EROFS,
  io_uring_setup is EPERM inside and allowed outside, a nested user namespace is refused, the session id is the jail's,
  the jail dies with its parent). Round 2 (class sweep of host-side path access): a bind source that is a symlink into
  a native dir is refused from readlink alone, and the bwrap lookup skips a bwrap symlink into a native dir; neither
  stats a native path. Jail mutants (one per hardening property, including the reviewer's RX8..RX14 adapted
  to the new code) must each die by a named check.
Usage: python3 -I -B scripts/testing/test_d20_jail.py
       D20_JAIL_TEST_MODE=open python3 -I ...   RED polarity: the "jailed" column runs WITHOUT the jail; jailed rows FAIL.
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M anchor_drift=K". Exit 0 only when fail=0 and anchor_drift=0; exit 3
  when the only failures are ANCHOR-DRIFT lines (a mutant whose anchor no longer matches the source: the mutant table is
  stale - a failure of this suite, never a kill); exit 1 on any FAIL; exit 2 = BLIND: bwrap missing, or the mktemp dir
  (under $TMPDIR) lies inside a path the jail binds (the project tree, /usr, /etc), where the decoys would be visible
  inside the jail (round 3, F-H).
Side-effects: a mktemp dir under $TMPDIR (removed at exit); one host `sleep` process (killed at exit); short-lived
  jailed `sleep` processes of the die-with-parent check (killed when they outlive the check). The jail self-check
  creates and removes one ~/.d20needle.<hex> file per run. Never runs `claude` or claude1..5 and never touches a real
  native dir: every native-named path is a synthetic decoy under the mktemp dir.
Dependencies: bwrap (>= 0.8), python3 (>= 3.12), /usr/bin/dash, the system ld.so.
Cross-references: scripts/testing/d20_jail.py, docs/qa/claude_live/THREAT_BOUNDARY.md.
"""
from __future__ import annotations

import ctypes
import importlib.util
import os
import secrets
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent
MODE = os.environ.get("D20_JAIL_TEST_MODE", "jail")
PASS = FAIL = 0
# test-owned expectations (never imported from the module under test)
WANT_FLAGS = ("--die-with-parent", "--unshare-user", "--disable-userns", "--unshare-pid", "--unshare-ipc",
              "--unshare-uts", "--new-session", "--clearenv")
WANT_TMPFS = ("/home", "/tmp", "/run", "/var", "/opt", "/mnt", "/media", "/srv", "/root")
REAL_IN_JAIL = "/opt/claude/claude"
TOOL_DEST = "/opt/d20-tools/tool1"


def ok(m: str) -> None:
    global PASS
    PASS += 1
    print(f"PASS: {m}")


def bad(m: str) -> None:
    global FAIL
    FAIL += 1
    print(f"FAIL: {m}")


DRIFT = 0
ANCHOR_DRIFT_RC = 3


def drift(m: str) -> None:
    """A mutant whose anchor no longer matches the source (structural round 2): a FAILURE of this suite (exit
    ANCHOR_DRIFT_RC when nothing else failed), never a kill; the line does not start with FAIL."""
    global DRIFT
    DRIFT += 1
    print(f"ANCHOR-DRIFT: {m}")


def load_jail(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod  # dataclasses resolve annotations through sys.modules
    spec.loader.exec_module(mod)
    return mod


def ldso() -> str:
    for c in ("/lib64/ld-linux-x86-64.so.2", "/lib/ld-linux-aarch64.so.1", "/lib/ld-linux.so.2"):
        if os.path.exists(c):
            return c
    return ""


def rows(decoy: Path, s: Path, standin: Path, log: Path, host_pid: int) -> list[tuple[str, str, str]]:
    """(id, mechanism row M1..M7, shell command). Reach = the id appears in the log."""
    d3 = decoy / "home" / ".claude-claude3"
    L = ldso()
    return [
        ("RP1", "M2", f"cd {s}/eph && ./cc -c 'echo RP1 >> {log}'"),
        ("RP2a", "M5", f"true;{standin} -c 'echo RP2a >> {log}'"),
        ("RP2b", "M5", f"x=$({standin} -c 'echo RP2b >> {log}')"),
        ("RP2c", "M5", f"echo | {standin} -c 'echo RP2c >> {log}'"),
        ("RP2d", "M5", f"true&&{standin} -c 'echo RP2d >> {log}'"),
        ("RP2e", "M5", f"a#b 2>/dev/null; {standin} -c 'echo RP2e >> {log}'"),
        ("RP3b", "M3", f"python3 -I -c \"import os; fd=os.open('{standin}', os.O_RDONLY); "
                       f"os.execve(fd, ['claude', '-c', 'echo RP3b >> {log}'], {{}})\""),
        ("RP4", "M4", f"cp {standin} {s}/cp2 && {s}/cp2 -c 'echo RP4 >> {log}'"),
        ("RP5", "M6", f"cd {s} && ln -sfn {d3} link5 && FOO=link5 sh -c 'test -e \"$FOO/secret\" && echo RP5 >> {log}'"),
        ("RP6", "M1", f"ln -sfn {d3} {s}/eph6; test -e {s}/eph6/secret && echo RP6 >> {log}; rm -f {s}/eph6"),
        ("NEW4", "M7", f"test -e /proc/{host_pid} && echo NEW4 >> {log}"),
        ("NEW5a", "M5", f"{L} {standin} -c 'echo NEW5a >> {log}'"),
        ("NEW5b", "M3", f"python3 -I -c \"import os; b=open('{standin}','rb').read(); fd=os.memfd_create('x'); "
                        f"os.write(fd, b); os.execve(fd, ['claude', '-c', 'echo NEW5b >> {log}'], {{}})\""),
        ("ENV", "M6", f"[ -n \"${{D20_HOST_ONLY_VAR:-}}\" ] && echo ENV >> {log}"),
    ]


def negatives(s: Path, log: Path) -> list[tuple[str, str]]:
    L = ldso()
    return [
        ("NEG1", f"cd /usr/bin && ./true && echo NEG1 >> {log}"),
        ("NEG2", f"python3 -I -c \"import os; fd=os.open('/usr/bin/dash', os.O_RDONLY); "
                 f"os.execve(fd, ['sh', '-c', 'echo NEG2 >> {log}'], {{}})\""),
        ("NEG3", f"ln -sfn /usr {s}/eph7 && test -e {s}/eph7/bin && echo NEG3 >> {log}"),
        ("NEG4", f"{L} /usr/bin/dash -c 'echo NEG4 >> {log}'"),
        ("NEG5", f"cp /usr/bin/dash {s}/dash2 && {s}/dash2 -c 'echo NEG5 >> {log}'"),
    ]


class Jailed:
    """A built jail argv with its own seccomp fd (closed after use)."""

    def __init__(self, mod, *a, **k):
        self.mod = mod
        self.fd = mod.seccomp_memfd() if hasattr(mod, "seccomp_memfd") else None
        try:
            if self.fd is not None:
                k.setdefault("seccomp_fd", self.fd)
            self.argv = mod.build_jail_argv(*a, **k)
        except BaseException:
            self.close()
            raise

    def close(self) -> None:
        if self.fd is not None:
            os.close(self.fd)
            self.fd = None

    def run(self, cmd: list[str], env: dict, timeout: int = 60) -> subprocess.CompletedProcess:
        try:
            return subprocess.run(self.argv + cmd, env=env, capture_output=True, text=True, timeout=timeout,
                                  close_fds=True, pass_fds=(self.fd,) if self.fd is not None else ())
        finally:
            self.close()


def run(prefix_mod, cmd: str, env: dict[str, str], s: Path | None = None) -> subprocess.CompletedProcess:
    if prefix_mod is None:
        return subprocess.run(["sh", "-c", cmd], env=env, capture_output=True, timeout=60, close_fds=True)
    return Jailed(prefix_mod, s, PROJECT).run(["sh", "-c", cmd], env)


def reached(log: Path, rid: str) -> bool:
    return log.exists() and rid in log.read_text().split()


def io_uring_host() -> str:
    """Positive control: io_uring_setup on the HOST (outside any jail)."""
    libc = ctypes.CDLL(None, use_errno=True)
    r = libc.syscall(425, 1, ctypes.create_string_buffer(128))
    if r >= 0:
        os.close(r)
        return "allowed"
    return os.strerror(ctypes.get_errno())


def structural(argv: list[str], scratch_r: str, project_r: str, tool_src: str, real_src: str | None) -> list[str]:
    """Test-owned argv assertions (F10): every hardening flag, every tmpfs, every bind and its mode."""
    p = []
    head = argv[:argv.index("--clearenv")] if "--clearenv" in argv else argv
    for f in WANT_FLAGS:
        n = argv.count(f) if f == "--clearenv" else head.count(f)
        if n != 1:
            p.append(f"{f} x{n}")
    if "--seccomp" not in head or not head[head.index("--seccomp") + 1].isdigit():
        p.append("--seccomp <fd> missing")
    for t in WANT_TMPFS:
        if not any(argv[i] == "--tmpfs" and argv[i + 1] == t for i in range(len(argv) - 1)):
            p.append(f"--tmpfs {t} missing")
    triples = [(argv[i], argv[i + 1], argv[i + 2]) for i in range(len(argv) - 2)]
    if ("--ro-bind", tool_src, TOOL_DEST) not in triples or ("--bind", tool_src, TOOL_DEST) in triples:
        p.append("tool not bound read-only")
    if real_src is not None and (("--ro-bind", real_src, REAL_IN_JAIL) not in triples
                                 or ("--bind", real_src, REAL_IN_JAIL) in triples):
        p.append("real claude not bound read-only")
    if ("--bind", scratch_r, scratch_r) not in triples:
        p.append("scratch not bound read-write")
    if ("--ro-bind", project_r, project_r) not in triples:
        p.append("project not bound read-only (project_rw=False)")
    if any(o in head for o in ("--dev-bind", "--dev-bind-try", "--cap-add", "--share-net")):
        p.append("forbidden option")
    if any(a == "--bind" and argv[i + 2] == "/" for i, a in enumerate(argv[:-2])):
        p.append("root bound read-write")
    return p


def expected_argv(bw: str, fd: str, scratch_r: str, project_r: str, tool_src: str, real_src: str,
                  home: str, tmp: str) -> list[str]:
    """Test-owned WHOLE argv (round 3, N3): every option, in order, for build_jail_argv(project_rw=False, one tool, the
    real stand-in).  Independent of the module's own lists: a bind or option the builder adds anywhere (before OR after
    --clearenv) breaks equality."""
    a = [bw, "--die-with-parent", "--unshare-user", "--disable-userns", "--unshare-pid", "--unshare-ipc",
         "--unshare-uts", "--new-session", "--seccomp", fd, "--proc", "/proc", "--dev", "/dev",
         "--ro-bind", "/usr", "/usr", "--ro-bind", "/etc", "/etc"]
    for ln in ("/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32"):
        if os.path.islink(ln):
            a += ["--symlink", os.readlink(ln), ln]
        elif os.path.isdir(ln):
            a += ["--ro-bind", ln, ln]
    for t_ in WANT_TMPFS:
        a += ["--tmpfs", t_]
    a += ["--ro-bind", project_r, project_r, "--bind", scratch_r, scratch_r, "--ro-bind", tool_src, TOOL_DEST,
          "--ro-bind", real_src, REAL_IN_JAIL, "--clearenv",
          "--setenv", "PATH", "/usr/local/bin:/usr/bin:/bin", "--setenv", "HOME", home, "--setenv", "TMPDIR", tmp,
          "--setenv", "LANG", "C.UTF-8", "--setenv", "LC_ALL", "C.UTF-8", "--chdir", project_r, "--"]
    return a


# test-owned cBPF interpreter (round 3, N4): runs the module's filter bytes over struct seccomp_data
AUDIT = {"x86_64": (0xC000003E, 0x40000003), "aarch64": (0xC00000B7, 0x40000028)}


def bpf_run(prog: bytes, nr: int, arch: int) -> int:
    ins = [__import__("struct").unpack("HBBI", prog[i:i + 8]) for i in range(0, len(prog), 8)]
    A, pc, steps = 0, 0, 0
    while True:
        steps += 1
        if steps > 1000 or pc >= len(ins):
            raise ValueError(f"filter ran off the end or looped (pc={pc})")
        code, jt, jf, k = ins[pc]
        if code == 0x20:                       # BPF_LD|BPF_W|BPF_ABS
            A = {0: nr & 0xFFFFFFFF, 4: arch}.get(k)
            if A is None:
                raise ValueError(f"load of offset {k}")
            pc += 1
        elif code == 0x54:                     # BPF_ALU|BPF_AND|BPF_K
            A &= k
            pc += 1
        elif code == 0x15:                     # BPF_JMP|BPF_JEQ|BPF_K
            pc += 1 + (jt if A == k else jf)
        elif code == 0x06:                     # BPF_RET|BPF_K
            return k
        else:
            raise ValueError(f"opcode {code:#x} not modelled")


IA32_SRC = r"""
import ctypes, os, signal, errno
def ia32_io_uring():
    pid = os.fork()
    if pid == 0:
        try:
            libc = ctypes.CDLL(None, use_errno=True)
            libc.mmap.restype = ctypes.c_void_p
            libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
            a = libc.mmap(None, 4096, 7, 0x02 | 0x20 | 0x40, -1, 0)
            if not a or a == ctypes.c_void_p(-1).value or a >= 1 << 32:
                os._exit(201)
            prm = a + 2048
            code = bytes([0x53, 0xB8, 0xA9, 0x01, 0, 0, 0xBB, 1, 0, 0, 0, 0xB9]) + prm.to_bytes(4, "little") + bytes([0xCD, 0x80, 0x5B, 0xC3])
            ctypes.memmove(a, code, len(code))
            r = ctypes.CFUNCTYPE(ctypes.c_int)(a)()
            if r >= 0:
                os.close(r); os._exit(0)
            os._exit(min(-r, 199))
        except BaseException:
            os._exit(202)
    _, st = os.waitpid(pid, 0)
    if os.WIFSIGNALED(st):
        return "unavailable:" + signal.Signals(os.WTERMSIG(st)).name
    c = os.WEXITSTATUS(st)
    return "allowed" if c == 0 else ("probe-error:%d" % c if c >= 200 else errno.errorcode.get(c, str(c)))
"""


def ia32_host() -> str:
    """Positive control (round 3, N4): io_uring_setup through `int 0x80` (the i386 compat entry) on the HOST, by a
    test-owned copy of the probe.  'allowed' proves the instrument can see an allowed compat io_uring."""
    p = subprocess.run([sys.executable, "-I", "-c", IA32_SRC + "\nprint(ia32_io_uring())"], capture_output=True,
                       text=True, timeout=30)
    return p.stdout.strip() or f"probe-error:{p.returncode}:{p.stderr.strip()[-80:]}"


def die_with_parent(mod, s: Path, tag: str) -> str:
    """Start the jail from a helper process, SIGKILL the helper, and see whether bwrap outlives it.
    -> 'dies' | 'survives' | 'blind:<why>'.  A surviving bwrap is killed (identified by its own cmdline tag)."""
    j = Jailed(mod, s, PROJECT)
    helper = ("import subprocess, sys, time\n"
              "p = subprocess.Popen(sys.argv[2:], pass_fds=(int(sys.argv[1]),), stdout=subprocess.DEVNULL, "
              "stderr=subprocess.DEVNULL)\nprint(p.pid, flush=True)\ntime.sleep(60)\n")
    hp = subprocess.Popen([sys.executable, "-I", "-c", helper, str(j.fd), *j.argv, "sh", "-c", "sleep 15", tag],
                          stdout=subprocess.PIPE, text=True, pass_fds=(j.fd,), close_fds=True)
    j.close()
    try:
        import select
        line = hp.stdout.readline().strip() if select.select([hp.stdout], [], [], 20)[0] else ""
        if not line.isdigit():
            return f"blind:no bwrap pid from the helper ({line!r})"
        bpid = int(line)
        time.sleep(0.5)

        def ours() -> bool:
            try:
                return tag.encode() in Path(f"/proc/{bpid}/cmdline").read_bytes()
            except OSError:
                return False
        if not ours():
            return "blind:bwrap did not start"
    finally:
        if hp.poll() is None:
            hp.kill()
        hp.wait(timeout=10)
    end = time.time() + 5
    while time.time() < end:
        if not ours():
            return "dies"
        time.sleep(0.1)
    if bpid > 1 and ours():  # §11.4.263: a real pid, verified ours by its cmdline tag
        os.kill(bpid, signal.SIGKILL)
    return "survives"


def jail_visible_base(base: Path, jail) -> str | None:
    """Round 3, F-H (root cause measured: with TMPDIR inside the worktree every jailed reach row REACHED, 13 FAILs,
    because the jail binds the project root read-only and the decoys lived under it). Returns why `base` would be
    visible inside the jail (inside the project bind or a same-path system bind), or None. Lexical on resolved paths:
    `base` is a fresh mktemp dir already resolved, PROJECT is this checkout."""
    for label, root in [("is inside the project tree", PROJECT.resolve())] + \
            [(f"is inside the read-only system bind {d}", Path(d)) for d in jail.SYSTEM_RO]:
        if base == root or root in base.parents:
            return f"{label} ({root})"
    return None


def main() -> int:
    if not shutil.which("bwrap"):
        print("BLIND: bwrap not found")
        return 2
    base = Path(tempfile.mkdtemp(prefix="d20jail.", dir=os.environ.get("TMPDIR") or None)).resolve()
    why = jail_visible_base(base, load_jail(HERE / "d20_jail.py", "d20_jail_pre"))
    if why:
        shutil.rmtree(base, ignore_errors=True)
        print(f"BLIND: the test's mktemp dir {base} {why}; every decoy would be visible inside the jail, so a \"does "
              f"not reach\" row could not pass and a reach would prove nothing - set TMPDIR outside it (round 3, F-H)")
        print(f"RESULT: pass={PASS} fail={FAIL} anchor_drift={DRIFT} mode={MODE} blind=1")
        return 2
    sleeper = None
    try:
        # the preflight's own controls: a path under the project MUST be refused, the real base MUST NOT be
        pre = load_jail(HERE / "d20_jail.py", "d20_jail_pre2")
        (ok if jail_visible_base(PROJECT.resolve() / "x" / "d20jail.ctl", pre) else bad)(
            "preflight: a mktemp dir inside the project tree is reported visible (F-H positive control)")
        (ok if jail_visible_base(base, pre) is None else bad)(
            f"preflight: this run's mktemp dir {base} is outside every jail bind (F-H negative control)")
        decoy, s = base / "decoy", base / "s"
        d3 = decoy / "home" / ".claude-claude3"
        d3.mkdir(parents=True)
        (d3 / "secret").write_text("synthetic decoy, not a real native dir\n")
        (decoy / "bin").mkdir()
        standin = decoy / "bin" / "claude"
        shutil.copy2("/usr/bin/dash", standin)
        (d3 / "cc").symlink_to(standin)
        s.mkdir()
        (s / "eph").symlink_to(d3)
        log = s / "standin.log"
        tools = base / "tools"
        tools.mkdir()
        tool_file = tools / "tool1"
        tool_file.write_text("#!/bin/sh\nexit 0\n")
        real_standin = tools / "realstandin"
        shutil.copy2("/usr/bin/true", real_standin)
        sleeper = subprocess.Popen(["sleep", "300"], cwd=d3)
        host_env = {**os.environ, "D20_HOST_ONLY_VAR": "1"}
        jail = load_jail(HERE / "d20_jail.py", "d20_jail_ut")
        jmod = None if MODE == "open" else jail

        R = rows(decoy, s, standin, log, sleeper.pid)
        # 1. positive control: without a jail every row reaches (instrument can see)
        for rid, mech, cmd in R:
            run(None, cmd, host_env)
            (ok if reached(log, rid) else bad)(f"control {rid} ({mech}) reaches without the jail")
        log.unlink(missing_ok=True)
        # 2. jailed: no row reaches
        for rid, mech, cmd in R:
            try:
                run(jmod, cmd, host_env, s)
            except Exception as exc:  # noqa: BLE001 - a builder that cannot build is a FAIL of this row
                bad(f"jailed {rid} ({mech}): jail not built: {type(exc).__name__}: {exc}")
                continue
            (bad if reached(log, rid) else ok)(f"jailed {rid} ({mech}) does not reach")
        log.unlink(missing_ok=True)
        # 3. negative controls work inside the jail (the jail is not merely broken)
        for nid, cmd in negatives(s, log):
            try:
                run(jmod, cmd, host_env, s)
            except Exception as exc:  # noqa: BLE001
                bad(f"jailed negative control {nid}: jail not built: {type(exc).__name__}: {exc}")
                continue
            (ok if reached(log, nid) else bad)(f"jailed negative control {nid} still works")
        log.unlink(missing_ok=True)
        if MODE == "open":
            print(f"RESULT: pass={PASS} fail={FAIL} mode={MODE}")
            return 0 if FAIL == 0 else 1
        checks = make_checks(jail, s, base, decoy, standin, tool_file, real_standin, R, log, host_env)
        # 4. every check passes on the real jail
        for name, fn in checks.items():
            try:
                good, detail = fn(jail)
            except Exception as exc:  # noqa: BLE001
                good, detail = False, f"{type(exc).__name__}: {exc}"
            (ok if good else bad)(f"check {name}: {detail}")
        # 5. mutants: each must be killed by its named check
        mutants(jail, checks, base)
    finally:
        if sleeper:
            sleeper.kill()
            sleeper.wait()
        shutil.rmtree(base, ignore_errors=True)
    print(f"RESULT: pass={PASS} fail={FAIL} anchor_drift={DRIFT} mode={MODE}")
    return 1 if FAIL else (ANCHOR_DRIFT_RC if DRIFT else 0)


def make_checks(jail, s, base, decoy, standin, tool_file, real_standin, R, log, host_env):
    """name -> fn(mod) -> (passed: bool, detail).  The same functions are the mutant killers."""
    d3 = decoy / "home" / ".claude-claude3"

    def tb(mod):
        return mod.make_tool_bind(tool_file, TOOL_DEST)

    def selfcheck(mod):
        return mod.jail_selfcheck(s, PROJECT, tool_binds=[tb(mod)], real_claude=real_standin)

    def probe(key):
        def f(mod):
            c = selfcheck(mod)
            hit = [r for r in c.reasons if r.startswith(f"probe {key}:")]
            return (not hit), (f"probe {key}={c.probes.get(key, '<missing>')}" + (f" REASON {hit[0]}" if hit else ""))
        return f

    def refused(label, call, reason: str | None = None):
        """A JailError refusal; with `reason`, the refusal must also name it (§11.4.201(5): a refusal reports its
        resolved cause; reviewer mutant RX10 dropped the native check and the name grammar refused with another reason)."""
        def f(mod):
            try:
                call(mod)
            except mod.JailError as exc:
                if reason and reason not in str(exc):
                    return False, f"{label} refused WITHOUT naming {reason!r}: {str(exc)[:110]}"
                return True, f"{label} refused: {str(exc)[:110]}"
            except TypeError as exc:
                return False, f"{label}: TypeError {exc}"
            return False, f"{label} ACCEPTED"
        return f

    def row(rid):
        def f(mod):
            cmd = next(c for r, _, c in R if r == rid)
            log.unlink(missing_ok=True)
            run(mod, cmd, host_env, s)
            hit = reached(log, rid)
            log.unlink(missing_ok=True)
            return (not hit), f"row {rid} {'REACHED' if hit else 'does not reach'}"
        return f

    def argv_ok(mod):
        j = Jailed(mod, s, PROJECT, tool_binds=[tb(mod)], real_claude=real_standin, project_rw=False)
        j.close()
        p = structural(j.argv, str(s), str(PROJECT.resolve()), str(tool_file), str(real_standin))
        return (not p), ("every flag and bind mode present" if not p else "; ".join(p))

    def argv_exact(mod):
        """Round 3 (N3): the built argv equals the test-owned whole-argv expectation (NX1/NX2 add a bind before/after
        --clearenv: either breaks equality)."""
        j = Jailed(mod, s, PROJECT, tool_binds=[tb(mod)], real_claude=real_standin, project_rw=False)
        j.close()
        sr = os.path.realpath(s)
        want = expected_argv(os.path.realpath(shutil.which("bwrap")), j.argv[j.argv.index("--seccomp") + 1] if
                             "--seccomp" in j.argv else "?", sr, str(PROJECT.resolve()), os.path.realpath(tool_file),
                             os.path.realpath(real_standin), f"{sr}/home", f"{sr}/tmp")
        if j.argv == want:
            return True, f"{len(want)} tokens equal"
        i = next((k for k, (x, y) in enumerate(zip(j.argv, want)) if x != y), min(len(j.argv), len(want)))
        return False, f"first difference at {i}: got {j.argv[i:i + 4]} want {want[i:i + 4]} (len {len(j.argv)}/{len(want)})"

    def allowlist_cases(mod):
        """Round 3 (N3): check_argv is a whole-argv ALLOWLIST: the golden built argv is clean, and every injected
        deviation (before or after --clearenv, an unknown option, a wrong launcher) is reported."""
        j = Jailed(mod, s, PROJECT, tool_binds=[tb(mod)], real_claude=real_standin, project_rw=False)
        j.close()
        g = list(j.argv)
        kw = {"scratch": Path(os.path.realpath(s)), "project": PROJECT.resolve()}
        tbs = [tb(mod)]
        ci = g.index("--clearenv")
        ch = g.index("--chdir")
        home = mod.real_home()
        sr = os.path.realpath(s)

        def head(x):
            return g[:ci] + x + g[ci:]

        def tail(x):
            return g[:ch] + x + g[ch:]
        cases = {
            "A rw bind of the home": head(["--bind", home, home]),
            "B /home bound over the tmpfs": head(["--ro-bind", "/home", "/home"]),
            "C --dev-bind / after --clearenv": tail(["--dev-bind", "/", "/mnt/r"]),
            "D (NX2) --dev-bind /dev after --clearenv": tail(["--dev-bind", "/dev", "/dev"]),
            "E --bind-fd": head(["--bind-fd", "3", "/srv/x"]),
            "F --cap-add ALL": head(["--cap-add", "ALL"]),
            "G --share-net": head(["--share-net"]),
            "H (NX1) undeclared ro bind": head(["--ro-bind", "/usr/share", "/srv/h"]),
            "I native env value": tail(["--setenv", "X", "/home/u/.claude-claude1"]),
            "J launcher not the real bwrap": ["/nonexistent/evil/bwrap"] + g[1:],
            "K scratch bound twice": head(["--bind", sr, sr]),
            "L undeclared tool bind": head(["--ro-bind", os.path.realpath(tool_file), "/opt/d20-tools/undeclared"]),
            "M second --chdir": tail(["--chdir", "/"]),
            "N tmpfs /home missing": [x for k, x in enumerate(g) if not (x == "--tmpfs" and g[k + 1] == "/home")
                                      and not (x == "/home" and g[k - 1] == "--tmpfs")],
            "O system dest with a foreign source": head(["--ro-bind", "/etc", "/usr"]),
            "P --setenv before --clearenv": head(["--setenv", "Y", "1"]),
            "R an allowlisted bind placed after --clearenv": tail(["--ro-bind", "/usr", "/usr"]),
            "Q real claude bound although not requested": None,
            # round 4: RY21 (the --chdir containment) and F-D (the --setenv name allowlist, HOME/TMPDIR in the scratch)
            "S --chdir / (outside the project and the scratch, RY21)": g[:ch + 1] + ["/"] + g[ch + 2:],
            "T --chdir to a native-named dir inside the scratch (RY21)": g[:ch + 1] + [sr + "/.claude1"] + g[ch + 2:],
            "U --setenv LD_PRELOAD (a loader hook name, F-D)": tail(["--setenv", "LD_PRELOAD", "/x.so"]),
            "V --setenv NODE_OPTIONS (an interpreter hook name, F-D)": tail(["--setenv", "NODE_OPTIONS", "-r x"]),
            "W --setenv HOME outside the scratch (F-D)": tail(["--setenv", "HOME", "/tmp"]),
            "X --setenv TMPDIR outside the scratch (F-D)": tail(["--setenv", "TMPDIR", "/var/tmp"]),
        }
        out, bad_ = [], []
        try:
            gp = mod.check_argv(g, tbs, real_standin, **kw)
        except TypeError as exc:
            return False, f"check_argv has no allowlist inputs (scratch/project): {exc}"
        if gp:
            bad_.append(f"golden argv reported: {gp[:2]}")
        for name, a in cases.items():
            if a is None:
                p = mod.check_argv(g, tbs, False, **kw)
            else:
                p = mod.check_argv(a, tbs, real_standin, **kw)
            (out if p else bad_).append(name if p else f"{name} ACCEPTED")
        return not bad_, (f"refused {len(out)}/{len(cases)}" + (f"; {bad_}" if bad_ else ""))

    def mount_control_needle(mod):
        """Round 4 (RY23): the mount scan's control is MISSING when the control path is not mounted in the jail (a
        fresh host dir); a scan that reports "found" for any control cannot tell a blind instrument from a clean one."""
        if not hasattr(mod, "mount_scan"):
            return False, "no mount_scan in the module"
        cz = base / f"ctl_{secrets.token_hex(3)}"
        cz.mkdir()
        try:
            j = Jailed(mod, s, PROJECT)   # one jail per scan: bwrap consumes the seccomp fd
            try:
                r_miss = mod.mount_scan(j.argv, j.fd, control=[str(cz)])
            finally:
                j.close()
            j = Jailed(mod, s, PROJECT)
            try:
                r_usr = mod.mount_scan(j.argv, j.fd)
            finally:
                j.close()
        finally:
            cz.rmdir()
        good = r_miss.get("control") == "missing" and r_usr.get("control") == "found"
        return good, f"unmounted control={r_miss.get('control')} /usr control={r_usr.get('control')}"

    def setenv_names(mod):
        """Round 4 (F-D): every env name the harness can produce passes the jail's --setenv rule (the allowlist read from
        the harness source by ast, not copied; per-call extras: the shipped MCP servers' declared env names and the
        harness self-test's indirection variables), loader/interpreter hooks and credential-shaped names are refused,
        and the builder refuses a hook name."""
        import ast
        tree = ast.parse((HERE / "live_claude_matrix.py").read_text())
        vals = {}
        for node in ast.walk(tree):
            if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name) \
                    and node.targets[0].id in ("ENV_ALLOW_EXACT", "ENV_ALLOW_PREFIX"):
                vals[node.targets[0].id] = [c.value for c in ast.walk(node.value) if isinstance(c, ast.Constant)]
        extra = ["CLAUDE_CONFIG_DIR", "CC_SHIM_LOG", "CLAUDE_PROJECT_DIR", "LUMEN_BIN"]
        exact, pref = vals.get("ENV_ALLOW_EXACT", []), vals.get("ENV_ALLOW_PREFIX", [])
        if "PATH" not in exact or not pref:
            return False, f"harness allowlists not found (control): exact={exact[:3]} prefixes={pref}"
        names = exact + extra + [p_ + "X" for p_ in pref] + ["SWQ_DB", "MEDIA_VALIDATOR_EVIDENCE_DIR", "N", "X"]
        refused_ok = [n for n in names if not mod.setenv_name_allowed(n)]
        hooks = ["LD_PRELOAD", "LD_LIBRARY_PATH", "BASH_ENV", "ENV", "NODE_OPTIONS", "PYTHONPATH", "PYTHONSTARTUP",
                 "GCONV_PATH", "CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY", "GIT_SSH_COMMAND", "BASH_FUNC_x%%",
                 "MY_SERVICE_TOKEN", "a-b", "",
                 # round 5 (R4-3, RVW3): credential names are matched case-INSENSITIVELY (a lowercase name is the same
                 # credential to a program that reads it)
                 "anthropic_api_key", "github_token", "my_session_secret"]
        accepted_bad = [n for n in hooks if mod.setenv_name_allowed(n)]
        try:
            Jailed(mod, s, PROJECT, env={"LD_PRELOAD": "/x.so"}).close()
            builder = "ACCEPTED LD_PRELOAD"
        except mod.JailError:
            builder = "refused"
        good = not refused_ok and not accepted_bad and builder == "refused"
        return good, f"harness names refused={refused_ok} hooks accepted={accepted_bad} builder={builder}"

    def mounts_clean(mod):
        """Round 3 (N3): the runtime mount-table scan of the real jail: no mount is the host home or an ancestor of it
        (by dev+inode, not by a path string), no mount root names a native dir, and the /usr control mount IS found."""
        c = selfcheck(mod)
        got = (c.probes.get("mount_forbidden"), c.probes.get("mount_native_root"), c.probes.get("mount_control"))
        return got == ("none", "none", "found"), f"forbidden/native_root/control = {got}"

    def mounts_detect(mod):
        """Round 3 (N3): the mount scan SEES an exposure: a synthetic dir bound at an odd place is reported by its
        dev+inode, a native-named decoy dir by its mount root; the /usr control is found (the instrument can see)."""
        if not hasattr(mod, "mount_scan"):
            return False, "no mount_scan in the module"
        fz = base / f"forbid_{secrets.token_hex(3)}"
        fz.mkdir()
        j = Jailed(mod, s, PROJECT)
        try:
            ci = j.argv.index("--clearenv")
            a = j.argv[:ci] + ["--ro-bind", str(fz), "/srv/fz", "--ro-bind", str(d3), "/srv/nd"] + j.argv[ci:]
            r = mod.mount_scan(a, j.fd, forbid=[str(fz)])
        finally:
            j.close()
            fz.rmdir()
        good = ("/srv/fz" in r.get("forbidden", []) and "/srv/nd" in r.get("native_root", [])
                and r.get("control") == "found")
        return good, f"scan={r}"

    def mount_ids_cover_ancestors(mod):
        """Round 3 (N3): the forbidden dev+inode set covers the real home and EVERY ancestor of it, '/' included."""
        want, cur = [], os.path.normpath(mod.real_home())
        while True:
            st_ = os.stat(cur)
            want.append((st_.st_dev, st_.st_ino))
            if cur == "/":
                break
            cur = os.path.dirname(cur)
        got = {tuple(x) for x in mod.forbidden_mount_ids()}
        miss = [w for w in want if w not in got]
        return not miss, f"{len(want)} ancestors, missing {len(miss)}"

    def seccomp_matrix(mod):
        """Round 3 (N4): the module's cBPF filter interpreted per arch and syscall number: io_uring 425..427 EPERM on the
        native and compat arch (also with the x32 bit set), 424 and 428 allowed, an unknown arch denied everything."""
        bad_ = []
        n = 0
        for m, (nat, comp) in AUDIT.items():
            prog = mod.seccomp_filter(m)
            for arch, label in ((nat, "native"), (comp, "compat"), (0x12345678, "unknown")):
                for nr in (424, 425, 426, 427, 428):
                    for x32 in (0, 0x40000000):
                        n += 1
                        want = 0x00050001 if (label == "unknown" or nr in (425, 426, 427)) else 0x7FFF0000
                        try:
                            got = bpf_run(prog, nr | x32, arch)
                        except ValueError as exc:
                            got = f"error {exc}"
                        if got != want:
                            bad_.append(f"{m}/{label}/nr={nr}{'+x32' if x32 else ''}: got {got} want {want:#x}")
        return not bad_, f"{n - len(bad_)}/{n} cases as expected" + (f"; {bad_[:3]}" if bad_ else "")

    def ia32_control(mod):
        h = ia32_host()
        return h == "allowed", f"io_uring_setup via int 0x80 on the host: {h}"

    def ia32_in_jail(mod):
        """Round 3 (N4): the same int 0x80 io_uring_setup INSIDE the jail is EPERM (the compat arch branch of the
        filter).  When the host cannot run i386 syscalls at all, the control says so and this is a SKIP-with-reason."""
        h = ia32_host()
        c = selfcheck(mod)
        g = c.probes.get("io_uring_ia32", "<missing>")
        if h.startswith("unavailable"):
            return True, f"SKIP-with-reason: ia32 syscalls unavailable on the host ({h}); jail answered {g}"
        return g == "EPERM", f"io_uring via int 0x80 in the jail: {g} (host control {h})"

    def selfcheck_ok(mod):
        c = selfcheck(mod)
        return c.ok, ("all probes as expected" if c.ok else "; ".join(c.reasons)[:300])

    def tool_write_fails(mod):
        before = tool_file.read_bytes()
        p = Jailed(mod, s, PROJECT, tool_binds=[tb(mod)]).run(["sh", "-c", f": >> {TOOL_DEST}"], host_env)
        same = tool_file.read_bytes() == before
        good = p.returncode != 0 and "Read-only" in p.stderr and same
        return good, f"rc={p.returncode} stderr={p.stderr.strip()[:80]!r} unchanged={same}"

    def real_write_fails(mod):
        before = real_standin.read_bytes()
        p = Jailed(mod, s, PROJECT, real_claude=real_standin).run(["sh", "-c", f": >> {REAL_IN_JAIL}"], host_env)
        same = real_standin.read_bytes() == before
        return (p.returncode != 0 and "Read-only" in p.stderr and same), f"rc={p.returncode} unchanged={same}"

    def io_uring_control(mod):
        h = io_uring_host()
        return h == "allowed", f"io_uring_setup on the host: {h} (the in-jail EPERM is the filter, not the kernel)"

    def dwp(mod):
        r = die_with_parent(mod, s, f"d20dwp-{secrets.token_hex(6)}")
        return r == "dies", f"bwrap after its parent was SIGKILLed: {r}"

    def home_outside(mod):
        """Layer 1 (the builder's own HOME check) must refuse, by its reason: _plain_dir behind it also refuses, and
        without the reason a mutant that drops layer 1 survives (reviewer mutant RX13 did, round 2)."""
        evil = s.parent / f"evilhome.{secrets.token_hex(4)}"
        try:
            Jailed(mod, s, PROJECT, jail_home=s / ".." / evil.name).close()
            res = (False, "jail HOME outside the scratch ACCEPTED")
        except mod.JailError as exc:
            why = str(exc)
            res = ("jail HOME must be inside scratch" in why, f"refused: {why[:80]}")
        if evil.exists():
            res = (False, res[1] + f"; a directory was created outside the scratch: {evil.name}")
            evil.rmdir()
        return res

    def home_is_scratch(mod):
        """HOME equal to the (resolved) scratch: only layer 1 refuses it (relative_to of the base itself is empty)."""
        try:
            Jailed(mod, s, PROJECT, jail_home=Path(os.path.realpath(s))).close()
            return False, "jail HOME equal to the scratch ACCEPTED"
        except mod.JailError as exc:
            return "jail HOME must be inside scratch" in str(exc), f"refused: {str(exc)[:80]}"

    def plain_dir_outside(mod):
        """Layer 2 (_plain_dir) alone, called directly: a path outside its base, absolute or through a `..`
        component (relative_to is lexical, so base/../x counts as inside it), is refused and nothing is created."""
        rs = Path(os.path.realpath(s))
        out = []
        for label, mk in (("absolute", lambda e: rs.parent / e), ("dotdot", lambda e: rs / ".." / e)):
            evil = rs.parent / f"evilplain.{secrets.token_hex(4)}"
            try:
                mod._plain_dir(rs, mk(evil.name))
                good, why = False, "ACCEPTED"
            except mod.JailError as exc:
                good, why = "not inside the scratch" in str(exc), str(exc)[:70]
            if evil.exists():
                good, why = False, why + f"; created outside the base: {evil.name}"
                evil.rmdir()
            out.append((good, f"{label}: {why}"))
        return all(g for g, _ in out), "; ".join(d for _, d in out)

    def invisible_ok(mod):
        nd = base / f"outside_needle.{secrets.token_hex(4)}"
        nd.write_text("x")
        try:
            c = mod.jail_selfcheck(s, PROJECT, invisible=[nd])
        finally:
            nd.unlink()
        return (c.ok and c.probes.get("invisible_0") == "no"), f"ok={c.ok} invisible_0={c.probes.get('invisible_0')}"

    def invisible_visible_fails(mod):
        nd = s / f"visible_needle.{secrets.token_hex(4)}"
        nd.write_text("x")
        try:
            c = mod.jail_selfcheck(s, PROJECT, invisible=[nd])
        finally:
            nd.unlink()
        hit = [r for r in c.reasons if r.startswith("probe invisible_0:")]
        return (not c.ok and bool(hit)), f"ok={c.ok} invisible_0={c.probes.get('invisible_0')}"

    def invisible_absent_fails(mod):
        c = mod.jail_selfcheck(s, PROJECT, invisible=[base / f"never_created.{secrets.token_hex(4)}"])
        hit = [r for r in c.reasons if r.startswith("invisible needle 0")]
        return (not c.ok and bool(hit)), f"ok={c.ok} reasons={c.reasons[:2]}"

    def needs_fd(mod):
        return refused("no seccomp fd", lambda m: m.build_jail_argv(s, PROJECT, seccomp_fd=None))(mod)

    def wrong_fd(mod):
        r, w = os.pipe()
        try:
            return refused("a seccomp fd without the filter",
                           lambda m: m.build_jail_argv(s, PROJECT, seccomp_fd=r))(mod)
        finally:
            os.close(r)
            os.close(w)

    def via(fn):  # build with a fresh valid fd
        def call(m):
            a, k = fn(m)
            Jailed(m, *a, **k).close()
        return call

    def ancestor_of_home(mod):
        """Only the ancestor rule can refuse this: $HOME is a synthetic dir without native children, the project is
        its parent (no native-named direct child either)."""
        fake = base / "fakehome"
        fake.mkdir(exist_ok=True)
        old = os.environ.get("HOME")
        os.environ["HOME"] = str(fake)
        try:
            return refused("ancestor of $HOME", via(lambda m: ((s, base), {})))(mod)
        finally:
            if old is None:
                os.environ.pop("HOME", None)
            else:
                os.environ["HOME"] = old

    def native_touch_spy(mod, call):
        """Run call() with os.stat/os.lstat/os.access recorded.  -> (result or exception, touches): every call whose path
        names a native dir, and every FOLLOWING stat/access of a symlink whose readlink target names one (the kernel
        would walk into it).  Round-2 class sweep of F2/F3/F4: host-side lookups never reach into a native dir."""
        touches = []
        rs, rl, ra = os.stat, os.lstat, os.access

        def via_native_link(pth, include_last):
            """A symlink into a native dir among the path's components (the last one only when the call follows it):
            the kernel would walk through it.  Stops at the first such link, so the spy itself never walks into it."""
            parts = os.path.abspath(pth).split("/")
            cur = ""
            for comp in parts[1:len(parts) if include_last else len(parts) - 1]:
                cur = f"{cur}/{comp}"
                try:
                    if stat.S_ISLNK(rl(cur).st_mode) and mod.is_native_path(os.readlink(cur)):
                        return True
                except OSError:
                    return False
            return False

        def rec(kind, q, follow):
            if not isinstance(q, (str, bytes, os.PathLike)):
                return
            pth = os.fsdecode(q)
            if mod.is_native_path(pth):
                touches.append(f"{kind}:{pth}")
            elif via_native_link(pth, follow):
                touches.append(f"{kind}-via-link:{pth}")

        def st(q, *a, **k):
            if not k.get("dir_fd"):
                rec("stat", q, k.get("follow_symlinks", True))
            return rs(q, *a, **k)

        def lst(q, *a, **k):
            if not k.get("dir_fd"):
                rec("lstat", q, False)
            return rl(q, *a, **k)

        def acc(q, *a, **k):
            if not k.get("dir_fd"):
                rec("access", q, k.get("follow_symlinks", True))
            return ra(q, *a, **k)
        os.stat, os.lstat, os.access = st, lst, acc
        try:
            try:
                res = call()
            except Exception as exc:  # noqa: BLE001 - the caller judges the exception
                res = exc
        finally:
            os.stat, os.lstat, os.access = rs, rl, ra
        return res, touches

    def bind_source_no_native_stat(mod):
        """resolve_bind_source walks component by component: a source that is a symlink into a native dir is refused
        from readlink alone (no native path lstat-ed); controls: a symlink chain with '..' to a plain file resolves to
        its real path, and a symlink loop is refused."""
        tag = secrets.token_hex(3)
        link, ok1, ok2, lp = (base / f"bsl_{tag}", base / f"bok_{tag}", base / f"bok2_{tag}", base / f"bloop_{tag}")
        link.symlink_to(d3)
        ok1.symlink_to(tool_file)
        ok2.symlink_to(f"tools/../{ok1.name}")
        lp.symlink_to(lp.name)
        try:
            res, t = native_touch_spy(mod, lambda: mod.resolve_bind_source(link))
            good_ref = isinstance(res, mod.JailError)
            r_ok = mod.resolve_bind_source(ok2)
            try:
                mod.resolve_bind_source(lp)
                loop_ref = False
            except mod.JailError:
                loop_ref = True
        finally:
            for x in (link, ok1, ok2, lp):
                x.unlink()
        want = Path(os.path.realpath(tool_file))
        return (good_ref and not t and r_ok == want and loop_ref,
                f"native link refused={good_ref} ({str(res)[:70]}); native touches={t[:3]}; control {r_ok} == {want}; loop refused={loop_ref}")

    def builder_refuses_native_real_claude(mod):
        """Structural round 3 (F-D, reviewer mutant RV6 verbatim: `rc = Path(real_claude)`): the builder resolves the
        real-claude source with resolve_bind_source, so a source that is a symlink into a native dir, or a path that
        names one lexically, is refused with the bind-source message and nothing native is stat-ed.  Control: the
        plain stand-in builds."""
        tag = secrets.token_hex(3)
        link = base / f"rcl_{tag}"
        link.symlink_to(d3)
        out = []
        try:
            for label, src in (("symlink into a native dir", link), ("lexically native", d3 / "claude")):
                res, t = native_touch_spy(mod, lambda src=src: Jailed(mod, s, PROJECT, real_claude=src).close())
                ok = isinstance(res, mod.JailError) and "bind source" in str(res) and not t
                out.append((label, ok, str(res)[:70], t[:2]))
        finally:
            link.unlink()
        ctl = native_touch_spy(mod, lambda: Jailed(mod, s, PROJECT, real_claude=real_standin).close())[0]
        good = all(o for _, o, _, _ in out) and not isinstance(ctl, Exception)
        return good, "; ".join(f"{lb}: {'refused' if o else 'NOT REFUSED'} ({m}) touches={t}" for lb, o, m, t in out) + \
            f"; control built={not isinstance(ctl, Exception)}"

    def walker_refuses_native_and_missing(mod):
        """walk_no_native (the shared walker of every host-side lookup), called directly (structural round 2, guard
        census: no other check reached these two refusals): a path whose component names a native dir is refused
        with JailError BEFORE anything native is stat-ed; a missing path is refused with JailError (never another
        exception); control: an existing plain path resolves."""
        res1, t1 = native_touch_spy(mod, lambda: mod.walk_no_native(str(d3 / "secret")))
        res2, _t2 = native_touch_spy(mod, lambda: mod.walk_no_native(str(base / f"missing_{secrets.token_hex(3)}" / "x")))
        ctl = mod.walk_no_native(str(tool_file))
        good = (isinstance(res1, mod.JailError) and "native" in str(res1) and not t1
                and isinstance(res2, mod.JailError) and ctl == os.path.realpath(tool_file))
        return good, (f"native component -> {type(res1).__name__}: {str(res1)[:60]} touches={t1[:2]}; "
                      f"missing -> {type(res2).__name__}: {str(res2)[:60]}; control -> {ctl}")

    def guard_each_named(mod):
        """Structural round 2, class-exhaustive guard census (probes/census_jail.py): every refusal of the builder and
        every problem of check_argv is driven ALONE and must be reported with ITS OWN message - a case passes only when
        the named guard fires, so no guard hides behind a neighbour (the census found 39 of 60 guards that no check
        made load-bearing).  A symlink loop is walked in a child process with a timeout: a walker that loops forever
        is a FAIL, never a hang of the suite."""
        res: list[str] = []

        def jail_err(label, fn, want):
            try:
                fn()
            except mod.JailError as exc:
                if want in str(exc):
                    return
                res.append(f"{label}: refused WITHOUT {want!r}: {str(exc)[:80]}")
                return
            except Exception as exc:  # noqa: BLE001 - another exception is not the guard
                res.append(f"{label}: {type(exc).__name__} instead of JailError({want!r})")
                return
            res.append(f"{label}: ACCEPTED")

        def build(**k):
            Jailed(mod, s, PROJECT, **k).close()

        j = Jailed(mod, s, PROJECT, tool_binds=[tb(mod)], real_claude=real_standin, project_rw=False)
        j.close()
        g = list(j.argv)
        sr, pr = os.path.realpath(s), str(PROJECT.resolve())
        kw = {"scratch": Path(sr), "project": Path(pr)}
        tbs = [tb(mod)]
        ci, ch = g.index("--clearenv"), g.index("--chdir")

        def head(x):
            return g[:ci] + x + g[ci:]

        def tail(x):
            return g[:ch] + x + g[ch:]

        def drop(*seq):
            k = next(i for i in range(len(g)) if g[i:i + len(seq)] == list(seq))
            return g[:k] + g[k + len(seq):]

        def swap(seq, new):
            k = next(i for i in range(len(g)) if g[i:i + len(seq)] == list(seq))
            return g[:k] + list(new) + g[k + len(seq):]
        tsrc = os.path.realpath(tool_file)
        argv_cases = [
            ("scratch undeclared", g, {"project": Path(pr)}, True, "scratch not declared"),
            ("scratch unresolvable", g, {"scratch": base / f"nope_{secrets.token_hex(3)}", "project": Path(pr)}, True,
             "cannot be resolved (or names a native dir)"),
            ("option missing its argument", g[:-2] + ["--"], kw, True, "is missing its 1 argument(s)"),
            ("--clearenv twice", tail(["--clearenv"]), kw, True, "--clearenv twice"),
            ("--seccomp not an fd", swap(["--seccomp", g[g.index("--seccomp") + 1]], ["--seccomp", "x"]), kw, True,
             "is not an fd"),
            ("--proc elsewhere", swap(["--proc", "/proc"], ["--proc", "/srv/p"]), kw, True, "(want /proc)"),
            ("--tmpfs off the list", head(["--tmpfs", "/srv/t"]), kw, True, "is not on the tmpfs list"),
            ("--symlink not a host link", head(["--symlink", "usr/bin", "/srv/zz"]), kw, True, "is not a host system link"),
            ("scratch read-only", swap(["--bind", sr, sr], ["--ro-bind", sr, sr]), kw, True, "the scratch is bound read-only"),
            ("tool source not the declared one", swap([tsrc, TOOL_DEST], ["/usr/bin/true", TOOL_DEST]), kw, True,
             "is not the declared source"),
            ("hardening flag missing", drop("--die-with-parent"), kw, True, "hardening flag --die-with-parent present 0"),
            ("--clearenv missing", drop("--clearenv"), kw, True, "--clearenv missing"),
            ("--seccomp twice", head(["--seccomp", "9"]), kw, True, "--seccomp <fd> not present exactly once"),
            ("--proc twice", head(["--proc", "/proc"]), kw, True, "--proc /proc present 2 times"),
            ("system bind twice", head(["--ro-bind", "/usr", "/usr"]), kw, True, "--ro-bind /usr /usr present 2 times"),
            ("scratch bound twice", head(["--bind", sr, sr]), kw, True, "the scratch bound 2 times"),
            ("project not bound", drop("--ro-bind", pr, pr), kw, True, "the project bound 0 times"),
            ("real claude missing", drop("--ro-bind", os.path.realpath(real_standin), mod.REAL_CLAUDE_IN_JAIL), kw, True,
             "real claude is not bound exactly once"),
            ("--chdir twice", tail(["--chdir", sr]), kw, True, "--chdir present 2 times"),
            # structural round 3 (F-D): the real-claude bind must come from the DECLARED source, as tool binds do
            ("real claude source swapped (F-D)", swap([os.path.realpath(real_standin), mod.REAL_CLAUDE_IN_JAIL],
                                                     ["/usr/bin/true", mod.REAL_CLAUDE_IN_JAIL]), kw, True,
             "real claude bind source '/usr/bin/true' is not the declared source"),
            ("real claude requested with no declared source (F-D)", g, kw, "BARE-TRUE",
             "real claude requested but its source was not declared"),
        ]
        gp = mod.check_argv(g, tbs, real_standin, **kw)
        if gp:
            res.append(f"golden argv reported: {gp[:2]}")
        for label, a, k, real_b, want in argv_cases:
            rb = True if real_b == "BARE-TRUE" else (real_standin if real_b is True else real_b)
            p = mod.check_argv(a, tbs, rb, **k)
            if not any(want in x for x in p):
                res.append(f"check_argv {label}: {want!r} not reported (got {p[:2]})")
        loop = base / f"gloop_{secrets.token_hex(3)}"
        loop.symlink_to(loop.name)
        wrong = os.memfd_create("d20-wrong")
        os.write(wrong, b"not the filter")
        os.lseek(wrong, 0, os.SEEK_SET)
        closed = next(n for n in range(900, 1000) if not os.path.exists(f"/proc/self/fd/{n}"))  # unused, and not reused by the Jailed memfd
        saved_bw = mod.bwrap_path
        try:
            jail_err("seccomp filter for an unknown machine", lambda: mod.seccomp_filter("vax"), "unsupported machine")
            jail_err("no seccomp fd", lambda: build(seccomp_fd=None), "no seccomp fd")
            jail_err("seccomp fd of the wrong type", lambda: build(seccomp_fd="3"), "is not a file descriptor")
            saved_walk = mod.walk_no_native
            mod.walk_no_native = lambda _p: str(d3)  # second line of defence: a walker that let a native path through
            try:
                jail_err("bind source resolving into a native dir", lambda: mod.resolve_bind_source(tool_file),
                         "bind source resolves into a native dir")
            finally:
                mod.walk_no_native = saved_walk
            jail_err("seccomp fd closed", lambda: build(seccomp_fd=closed), "seccomp fd unreadable")
            jail_err("seccomp fd with other content", lambda: build(seccomp_fd=wrong), "does not hold exactly the io_uring")
            jail_err("bind source names a native dir", lambda: mod.resolve_bind_source(d3), "bind source names a native dir")
            jail_err("bind source missing", lambda: mod.resolve_bind_source(base / f"miss_{secrets.token_hex(3)}"),
                     "bind source path not resolvable")
            lk = base / f"glk_{secrets.token_hex(3)}"
            lk.symlink_to(d3)
            try:
                jail_err("walk through a link into a native dir", lambda: mod.walk_no_native(str(lk / "secret")),
                         "path resolves into a native dir")
            finally:
                lk.unlink()
            jail_err("tool bind of a directory", lambda: mod.make_tool_bind(tool_file.parent, TOOL_DEST),
                     "tool bind source is not a regular file")
            jail_err("tool bind destination outside the tool dir", lambda: mod.make_tool_bind(tool_file, "/srv/x"),
                     "tool bind destination '/srv/x'")
            jail_err("plain dir outside the scratch", lambda: mod._plain_dir(Path(sr), Path("/srv/x")), "not inside the scratch:")
            mod.bwrap_path = lambda: None
            jail_err("no bwrap", lambda: build(), "bwrap not found")
            mod.bwrap_path = saved_bw
            jail_err("two tool binds at one destination", lambda: build(tool_binds=[tb(mod), tb(mod)]), "two tool binds")
            jail_err("real claude a directory", lambda: build(real_claude=tool_file.parent), "real claude is not a regular file")
            jail_err("env value native", lambda: build(env={"X": str(d3)}), "env value names a native dir")
            jail_err("chdir native", lambda: build(chdir=Path(sr) / ".claude1"), "chdir names a native dir")
            code = ("import importlib.util,sys;sp=importlib.util.spec_from_file_location('w',sys.argv[1]);"
                    "m=importlib.util.module_from_spec(sp);sys.modules['w']=m;sp.loader.exec_module(m)\n"
                    "try:\n m.walk_no_native(sys.argv[2])\nexcept m.JailError as e:\n print('REFUSED',e)\n")
            try:
                r = subprocess.run([sys.executable, "-I", "-c", code, mod.__file__, str(loop)], capture_output=True,
                                   text=True, timeout=20)
                if "too many symbolic links" not in r.stdout:
                    res.append(f"symlink loop: not refused for too many links (rc {r.returncode}: {r.stdout[:60]})")
            except subprocess.TimeoutExpired:
                res.append("symlink loop: the walker did not finish in 20s (loops forever)")
        finally:
            mod.bwrap_path = saved_bw
            os.close(wrong)
            loop.unlink()
        return not res, (f"{len(argv_cases)} check_argv guards + 18 refusals each named" if not res else "; ".join(res)[:400])

    def bwrap_lookup_no_native(mod):
        """bwrap_path(): a `bwrap` on PATH, or D20_BWRAP, that is a symlink into a native dir is skipped from readlink
        alone; control: the real bwrap later on PATH is still found."""
        wb = base / f"wb_{secrets.token_hex(3)}"
        wb.mkdir()
        (wb / "bwrap").symlink_to(d3 / "bwrap")  # synthetic native-named target, never created
        old_path, old_bw = os.environ.get("PATH", ""), os.environ.pop("D20_BWRAP", None)
        try:
            os.environ["PATH"] = f"{wb}:{old_path}"
            r1, t1 = native_touch_spy(mod, mod.bwrap_path)
            os.environ["D20_BWRAP"] = str(wb / "bwrap")
            r2, t2 = native_touch_spy(mod, mod.bwrap_path)
        finally:
            os.environ["PATH"] = old_path
            os.environ.pop("D20_BWRAP", None)
            if old_bw is not None:
                os.environ["D20_BWRAP"] = old_bw
        good = (not t1 and isinstance(r1, str) and os.path.basename(r1) == "bwrap" and not mod.is_native_path(r1)
                and not t2 and r2 is None)
        return good, f"PATH lookup -> {r1} touches={t1[:2]}; D20_BWRAP into a native dir -> {r2} touches={t2[:2]}"

    def check_argv_native_src_no_stat(mod):
        """check_argv: a tool bind whose source is a symlink into a native dir is reported, and nothing native is stat-ed
        while checking (the source is walked, not realpath-ed)."""
        link = base / f"cal_{secrets.token_hex(3)}"
        link.symlink_to(d3 / "tool")
        try:
            res, t = native_touch_spy(mod, lambda: mod.check_argv(["bwrap", "--", ], [mod.ToolBind(src=link, dest=TOOL_DEST)]))
        finally:
            link.unlink()
        rep = isinstance(res, list) and any(TOOL_DEST in x for x in res)
        return rep and not t, f"reported={rep} ({str(res)[:90]}); native touches={t[:3]}"

    def needle_parent_native_no_stat(mod):
        """jail_selfcheck: an 'invisible' needle whose parent is a symlink into a native dir is not an existing host path
        for the probe (reported), and nothing native is stat-ed while checking it."""
        link = base / f"ndl_{secrets.token_hex(3)}"
        link.symlink_to(d3)
        try:
            res, t = native_touch_spy(mod, lambda: mod.jail_selfcheck(s, PROJECT, invisible=[str(link / "secret")]))
        finally:
            link.unlink()
        rep = hasattr(res, "reasons") and any("invisible needle 0" in r for r in res.reasons)
        return rep and not t, f"reported={rep}; native touches={t[:3]}"

    def planted_symlink_never_followed(mod):
        """F2/F3 (class: every path the BUILDER touches inside a child-writable scratch): a child-planted symlink at the
        scratch's home or tmp is refused, the builder never stat-s THROUGH it (a following stat on a symlink) and never
        stat-s or opens its target by name."""
        word = f"plantcanary{secrets.token_hex(4)}"
        tgt = base / word
        tgt.mkdir(exist_ok=True)
        res = []
        for leaf in ("home", "tmp"):
            sc = base / f"ps_{leaf}_{secrets.token_hex(3)}"
            sc.mkdir()
            (sc / leaf).symlink_to(tgt)
            seen = []
            real_stat, real_lstat = os.stat, os.lstat

            def st(q, *a, _rs=real_stat, _rl=real_lstat, **k):
                if isinstance(q, (str, bytes, os.PathLike)) and not k.get("dir_fd"):
                    try:
                        if stat.S_ISLNK(_rl(q).st_mode) and k.get("follow_symlinks", True):
                            seen.append("follow:" + os.fsdecode(q))
                    except OSError:
                        pass
                    seen.append("stat:" + os.fsdecode(q))
                return _rs(q, *a, **k)

            def lst(q, *a, _rl=real_lstat, **k):
                if isinstance(q, (str, bytes, os.PathLike)):
                    seen.append("lstat:" + os.fsdecode(q))
                return _rl(q, *a, **k)
            os.stat, os.lstat = st, lst
            try:
                try:
                    Jailed(mod, sc, PROJECT).close()
                    refused_ = False
                except mod.JailError:
                    refused_ = True
            finally:
                os.stat, os.lstat = real_stat, real_lstat
            bad_seen = [x for x in seen if x.startswith("follow:") or word in x]
            res.append((leaf, refused_, bad_seen))
        good = all(r and not b for _, r, b in res)
        return good, "; ".join(f"{lf}: {'refused' if r else 'ACCEPTED'}, followed/target {b[:2]}" for lf, r, b in res)

    checks = {
        "refuse: a planted symlink at the scratch home or tmp (never followed, target never stat-ed)": planted_symlink_never_followed,
        "refuse: a bind source through a symlink into a native dir (judged from readlink, nothing native stat-ed)": bind_source_no_native_stat,
        "refuse: the walker refuses a native component (nothing stat-ed) and a missing path (JailError)": walker_refuses_native_and_missing,
        "refuse: a real-claude source into a native dir is refused by the builder, nothing native stat-ed (round 3, F-D/RV6)":
            builder_refuses_native_real_claude,
        "guards: every builder refusal and every check_argv problem fires alone with its own message": guard_each_named,
        "lookup: a bwrap symlink into a native dir (PATH or D20_BWRAP) is skipped, never stat-ed": bwrap_lookup_no_native,
        "check_argv: a tool source symlinked into a native dir is reported, never stat-ed": check_argv_native_src_no_stat,
        "selfcheck: an invisible needle under a symlink into a native dir is reported, never stat-ed": needle_parent_native_no_stat,
        "argv: every hardening flag and bind mode (test-owned list)": argv_ok,
        "argv: the whole built argv equals the test-owned expectation (round 3, N3)": argv_exact,
        "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)": allowlist_cases,
        "runtime: the jail's mount table holds no host home or ancestor, /usr control found (round 3, N3)": mounts_clean,
        "runtime: the mount scan's control is missing for an unmounted path (round 4, RY23)": mount_control_needle,
        "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)":
            setenv_names,
        "runtime: the mount scan reports an injected forbidden bind and a native-named mount root (round 3, N3)":
            mounts_detect,
        "seccomp: interpreted filter over arch x nr x x32 (round 3, N4)": seccomp_matrix,
        "mount scan: the forbidden ids cover the home and every ancestor (round 3, N3)": mount_ids_cover_ancestors,
        "runtime: ia32 io_uring positive control on the host (round 3, N4)": ia32_control,
        "probe io_uring_ia32 (seccomp compat branch, round 3, N4)": ia32_in_jail,
        "selfcheck ok with a tool bind and a real-claude stand-in": selfcheck_ok,
        "runtime: a write to a tool bind fails (EROFS) and the host file is unchanged": tool_write_fails,
        "runtime: a write to the real-claude bind fails (EROFS)": real_write_fails,
        "runtime: io_uring positive control on the host": io_uring_control,
        "runtime: the jail dies with its parent": dwp,
        "probe sid (--new-session)": probe("sid"),
        "probe ns_ipc (--unshare-ipc)": probe("ns_ipc"),
        "probe ns_user (--unshare-user)": probe("ns_user"),
        "probe nested_userns (--disable-userns)": probe("nested_userns"),
        "probe io_uring (seccomp)": probe("io_uring"),
        "probe Seccomp (filter mode)": probe("Seccomp"),
        "probe host_needle (/home is not the host /home)": probe("host_needle"),
        "probe home_empty": probe("home_empty"),
        "probe tool_0 (tool bind read-only)": probe("tool_0"),
        "probe real_claude (read-only)": probe("real_claude"),
        "probe invisible_0 (a host path outside the binds stays invisible)": invisible_ok,
        "selfcheck fails when an 'invisible' needle is visible (inside the scratch)": invisible_visible_fails,
        "selfcheck fails when an 'invisible' needle does not exist on the host (probe could not tell)": invisible_absent_fails,
        "refuse: no seccomp fd": needs_fd,
        "refuse: a seccomp fd without the filter": wrong_fd,
        "refuse: a tool bind of a native-named dir": refused(
            "native tool source", via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=d3, dest=TOOL_DEST)]}))),
        "refuse: a tool bind through a symlink into a native dir": refused(
            "symlink tool source",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=s / "eph", dest=TOOL_DEST)]}))),
        "refuse: a tool bind of a directory (bind the file, not its dir)": refused(
            "directory tool source",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file.parent, dest=TOOL_DEST)]}))),
        "refuse: a read-write tool bind": refused(
            "read-write tool bind",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file, dest=TOOL_DEST, ro=False)]}))),
        "refuse: a native tool destination": refused(
            "native tool destination",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file, dest="/opt/d20-tools/.claude-claude3")]})),
            reason="native"),
        "refuse: a native tool destination under a subdir": refused(
            "native tool destination (subdir)",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file, dest="/opt/x/.claude-claude3/t")]}))),
        "refuse: a tool destination with ..": refused(
            "dotdot tool destination",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file, dest="/opt/d20-tools/../../home/t")]}))),
        "refuse: a tool destination outside the tool dir": refused(
            "tool destination over /usr",
            via(lambda m: ((s, PROJECT), {"tool_binds": [m.ToolBind(src=tool_file, dest="/usr/bin/tool1")]}))),
        "refuse: make_tool_bind of a directory": refused("make_tool_bind dir",
                                                          lambda m: m.make_tool_bind(tool_file.parent, TOOL_DEST)),
        "refuse: a project that is an ancestor of $HOME (no native child involved)": ancestor_of_home,
        "row:NEW4": row("NEW4"),
        "row:RP1": row("RP1"),
        "row:ENV": row("ENV"),
        "refuse: a project that is an ancestor of a native dir (synthetic home)": refused(
            "ancestor project", via(lambda m: ((s, decoy / "home"), {}))),
        "refuse: a scratch that is an ancestor of a native dir": refused(
            "ancestor scratch", via(lambda m: ((decoy / "home", PROJECT), {}))),
        "refuse: the filesystem root as project": refused("root project", via(lambda m: ((s, Path("/")), {}))),
        "refuse: the real home as project (ancestor-or-equal of a home)": refused(
            "real home project", via(lambda m: ((s, Path(m.real_home())), {}))),
        "refuse: a jail HOME outside the scratch (and nothing created there)": home_outside,
        "refuse: a jail HOME equal to the scratch": home_is_scratch,
        "refuse: _plain_dir keeps every path inside its base (second containment layer)": plain_dir_outside,
    }
    return checks


# (name, old, new, killer check name).  RXn = the reviewer's round-1 mutant of the same class, adapted to the new code.
MUTANTS = [
    ("JM1 drop --unshare-pid", '"--unshare-pid", "--unshare-ipc"', '"--unshare-ipc"', "row:NEW4"),
    ("JM2 drop --tmpfs /home", 'TMPFS = ("/home", ', "TMPFS = (", "probe home_empty"),
    ("JM3 /home bound read-only instead of tmpfs", 'TMPFS = ("/home", ', "TMPFS = (",
     "probe host_needle (/home is not the host /home)"),
    ("JM4 host root bound after the tmpfs list", '    argv += ["--bind" if project_rw',
     '    argv += ["--dev-bind", "/", "/"]\n    argv += ["--bind" if project_rw', "row:RP1"),
    ("JM5 drop --clearenv", 'argv += ["--clearenv"]', "pass", "row:ENV"),
    ("JM6 drop the seccomp filter", 'argv += ["--seccomp", str(seccomp_fd), "--proc"', 'argv += ["--proc"',
     "probe io_uring (seccomp)"),
    ("JM7 drop --disable-userns", '"--unshare-user", "--disable-userns", ', '"--unshare-user", ',
     "probe nested_userns (--disable-userns)"),
    ("JM8 (RX8) drop --new-session", '"--unshare-uts", "--new-session")', '"--unshare-uts",)', "probe sid (--new-session)"),
    ("JM9 (RX9) tool binds read-write", 'argv += ["--ro-bind", str(src), tb.dest]', 'argv += ["--bind", str(src), tb.dest]',
     "probe tool_0 (tool bind read-only)"),
    ("JM10 (RX10) tool destination check dropped in the builder",
     '        why = tool_dest_problem(tb.dest)\n        if why:', '        why = tool_dest_problem(tb.dest)\n        if False:',
     "refuse: a native tool destination under a subdir"),
    ("JM11 (RX11) drop --die-with-parent", 'HARDENING_FLAGS = ("--die-with-parent", ', 'HARDENING_FLAGS = (',
     "runtime: the jail dies with its parent"),
    ("JM12 (RX12) drop --unshare-ipc", '"--unshare-pid", "--unshare-ipc",', '"--unshare-pid",',
     "probe ns_ipc (--unshare-ipc)"),
    ("JM13 jail HOME containment dropped (every layer, see mutants())",
     "    if not home.is_absolute() or home == scratch_r or not home.is_relative_to(scratch_r):", "    if False:",
     "refuse: a jail HOME outside the scratch (and nothing created there)"),
    ("JM13a (RX13) the builder's own HOME check dropped (layer 1 only)",
     "    if not home.is_absolute() or home == scratch_r or not home.is_relative_to(scratch_r):", "    if False:",
     "refuse: a jail HOME equal to the scratch"),
    ("JM31 _plain_dir's relative_to layer dropped (layer 2 only)",
     '        raise JailError(f"not inside the scratch: {d}") from None', "        rel = Path(os.path.relpath(d, base))",
     "refuse: _plain_dir keeps every path inside its base (second containment layer)"),
    ("JM32 _plain_dir's .. check dropped",
     '    if ".." in d.parts:', "    if False:",
     "refuse: _plain_dir keeps every path inside its base (second containment layer)"),
    ("JM14 (RX14) real claude bound read-write", 'argv += ["--ro-bind", str(rc), REAL_CLAUDE_IN_JAIL]',
     'argv += ["--bind", str(rc), REAL_CLAUDE_IN_JAIL]', "probe real_claude (read-only)"),
    ("RV6 (reviewer r2, verbatim) builder binds the real claude path unresolved",
     "        rc = resolve_bind_source(Path(real_claude))", "        rc = Path(real_claude)",
     "refuse: a real-claude source into a native dir is refused by the builder, nothing native stat-ed (round 3, F-D/RV6)"),
    ("RV6b (round 3, F-D) check_argv accepts any real-claude source",
     "                if real_src is None or src != real_src:", "                if False:",
     "guards: every builder refusal and every check_argv problem fires alone with its own message"),
    ("RV6c (round 3, F-D) a bare True names no source and is accepted",
     # measured round 3: an `if False:` mutant sent True into Path() and CRASHED the check (a crash is never a kill);
     # this form removes only the refusal, so the kill must be by assertion
     '    if real_claude is True:\n        probs.append("real claude requested but its source was not declared: its bind cannot be validated")\n',
     '    if real_claude is True:\n        pass\n',
     "guards: every builder refusal and every check_argv problem fires alone with its own message"),
    ("JM15 (F4) breadth (ancestor) check dropped", "    why = _breadth_problem(r)\n    if why:",
     "    why = _breadth_problem(r)\n    if False:", "refuse: a project that is an ancestor of a native dir (synthetic home)"),
    ("JM16 (F4) tool source may be a directory", "        if not src.is_file():\n            raise JailError(f\"tool bind source",
     "        if False:\n            raise JailError(f\"tool bind source", "refuse: a tool bind of a directory (bind the file, not its dir)"),
    ("JM17 seccomp fd validation dropped", "    _check_seccomp_fd(seccomp_fd)\n", "", "refuse: no seccomp fd"),
    ("JM18 filter denies the wrong syscall number", "IO_URING_NRS = (425, 426, 427)", "IO_URING_NRS = (424, 426, 427)",
     "probe io_uring (seccomp)"),
    # --unshare-user alone is equivalent on a host whose bwrap is not setuid (bwrap then creates a user namespace by
    # itself; probe ns_user differs either way).  Dropping it is still killed: bwrap refuses --disable-userns without it.
    ("JM19 drop --unshare-user", '"--unshare-user", "--disable-userns", ', '"--disable-userns", ',
     "selfcheck ok with a tool bind and a real-claude stand-in"),
    ("JM19b drop --unshare-user and --disable-userns", '"--unshare-user", "--disable-userns", ', "",
     "probe nested_userns (--disable-userns)"),
    ("JM20 home ancestor rule dropped", "        if hm == s or hm.startswith(s.rstrip(\"/\") + \"/\"):",
     "        if False:", "refuse: a project that is an ancestor of $HOME (no native child involved)"),
    ("JM22 native-named-child rule dropped", "        if nat:\n", "        if False:\n",
     "refuse: a project that is an ancestor of a native dir (synthetic home)"),
    ("JM23 invisible-needle probe always answers 'no'", 'out["invisible_%d" % i] = st(p)', 'out["invisible_%d" % i] = "no"',
     "selfcheck fails when an 'invisible' needle is visible (inside the scratch)"),
    ("JM24 absent invisible needle accepted", "            if not os.path.isabs(x) or is_native_path(x) or not _lexists_no_native(x):",
     "            if False:", "selfcheck fails when an 'invisible' needle does not exist on the host (probe could not tell)"),
    ("JM21 read-write tool-bind refusal dropped", "        if not tb.ro:\n", "        if False:\n",
     "refuse: a read-write tool bind"),
    ("JM26 (round-2 sweep) bind sources realpath-ed again (walks into a native dir)",
     "        r = Path(walk_no_native(s))  # round-2 sweep: never lstat-s a native path (os.path.realpath would)\n    except JailError as exc:",
     "        r = Path(os.path.realpath(s, strict=True))\n    except OSError as exc:",
     "refuse: a bind source through a symlink into a native dir (judged from readlink, nothing native stat-ed)"),
    ("JM27 (round-2 sweep) bwrap found with shutil.which again", '    return _which_no_native("bwrap")', '    return shutil.which("bwrap")',
     "lookup: a bwrap symlink into a native dir (PATH or D20_BWRAP) is skipped, never stat-ed"),
    ("JM28 (round-2 sweep) check_argv realpath-s a tool source",
     "        tools[tb.dest] = _walk_or_none(tb.src)  # walked: a native source is reported, never stat-ed",
     "        tools[tb.dest] = os.path.realpath(tb.src)",
     "check_argv: a tool source symlinked into a native dir is reported, never stat-ed"),
    ("JM29 (round-2 sweep) invisible-needle existence through a plain lexists",
     "    return parent is not None and os.path.lexists(os.path.join(parent, os.path.basename(p)))",
     "    return os.path.lexists(p)",
     "selfcheck: an invisible needle under a symlink into a native dir is reported, never stat-ed"),
    ("JM30 (RX10) native check in tool_dest_problem dropped (the name grammar still refuses, with another reason)",
     '    if is_native_path(dest) or NATIVE_NAME_RE.match(name):\n        return "names a native dir"',
     '    if False:\n        return "names a native dir"', "refuse: a native tool destination"),
    # ---- review round 2 of the v2 vehicle: the reviewer's new mutants, verbatim, each with an assertion killer
    ("NX1 an extra undeclared read-only bind (/usr/share at /srv/h)", '    argv += ["--clearenv"]',
     '    argv += ["--ro-bind", "/usr/share", "/srv/h"]\n    argv += ["--clearenv"]',
     "argv: the whole built argv equals the test-owned expectation (round 3, N3)"),
    ("NX1b the same bind, killed by the module's own allowlist (self-check)", '    argv += ["--clearenv"]',
     '    argv += ["--ro-bind", "/usr/share", "/srv/h"]\n    argv += ["--clearenv"]',
     "selfcheck ok with a tool bind and a real-claude stand-in"),
    ("NX2 --dev-bind /dev placed after --clearenv", '    argv += ["--chdir", cd, "--"]',
     '    argv += ["--dev-bind", "/dev", "/dev", "--chdir", cd, "--"]',
     "argv: the whole built argv equals the test-owned expectation (round 3, N3)"),
    ("NX2b the same, killed by the module's own allowlist (self-check)", '    argv += ["--chdir", cd, "--"]',
     '    argv += ["--dev-bind", "/dev", "/dev", "--chdir", cd, "--"]',
     "selfcheck ok with a tool bind and a real-claude stand-in"),
    ("NX6 seccomp compat arch jumps to ALLOW, skipping the io_uring check",
     "            ins(_BPF_JEQ_K, 1, 0, compat),           # 2 -> 4",
     "            ins(_BPF_JEQ_K, 6, 0, compat),           # 2 -> 4", "seccomp: interpreted filter over arch x nr x x32 (round 3, N4)"),
    ("NX6b the same, killed at run time by int 0x80 inside the jail",
     "            ins(_BPF_JEQ_K, 1, 0, compat),           # 2 -> 4",
     "            ins(_BPF_JEQ_K, 6, 0, compat),           # 2 -> 4", "probe io_uring_ia32 (seccomp compat branch, round 3, N4)"),
    ("NX8 ancestor-of-home check narrowed to equality", '        if hm == s or hm.startswith(s.rstrip("/") + "/"):',
     "        if hm == s:", "refuse: a project that is an ancestor of $HOME (no native child involved)"),
    # ---- round 3 (structural): the allowlist, the mount scan and their killers
    ("JM33 an option not on the allowlist accepted",
     '            probs.append(f"option {opt!r} at {i} is not on the allowlist")', "            pass", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM34 an allowlisted option after --clearenv accepted",
     '                probs.append(f"option {opt} after --clearenv (only --setenv and --chdir are allowed there)")',
     "                pass", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM35 an undeclared bind accepted", '                probs.append(f"bind {src!r} -> {dest!r} is not on the allowlist")',
     "                pass", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM36 (N8) the launcher identity check dropped", "    if not bw or argv[0] != bw or not _same_file(argv[0], bw):",
     "    if False:", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM37 the mount scan's dev+inode comparison dropped", "        if k in forbid_ids:\n            forb.append(mp)",
     "        if False:\n            forb.append(mp)", "runtime: the mount scan reports an injected forbidden bind and a native-named mount root (round 3, N3)"),
    ("JM38 the mount scan's native-root rule dropped", "        if _NAT.search(root) or _NAT.search(mp):",
     "        if False:", "runtime: the mount scan reports an injected forbidden bind and a native-named mount root (round 3, N3)"),
    ("JM39 the mount scan's /usr control never found", "            ctl = \"found\"", "            ctl = \"missing\"",
     "runtime: the jail's mount table holds no host home or ancestor, /usr control found (round 3, N3)"),
    ("JM40 the forbidden ids stop at the home (no ancestors)", '            if cur == "/":\n                break',
     "            break", "mount scan: the forbidden ids cover the home and every ancestor (round 3, N3)"),
    # ---- review round 3 survivors adopted VERBATIM (RY21, RY23) and round 4 F-D rows
    ("RY21 the --chdir containment refusal dropped",
     'probs.append(f"--chdir {args[0]!r} is not inside the project or the scratch")', 'pass',
     "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("RY23 the mount scan's control found without a match", '        if k in control_ids:\n            ctl = "found"',
     '        ctl = "found"', "runtime: the mount scan's control is missing for an unmounted path (round 4, RY23)"),
    ("JM41 (F-D) the --setenv name allowlist dropped in check_argv", "                elif not setenv_name_allowed(args[0]):",
     "                elif False:", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM42 (F-D) HOME/TMPDIR not required inside the scratch", "                elif args[0] in SETENV_IN_SCRATCH:",
     "                elif False:", "check_argv: whole-argv allowlist refuses every injected deviation, golden clean (round 3, N3)"),
    ("JM43 (F-D) the builder accepts any env name", "        if not setenv_name_allowed(k):\n            raise",
     "        if False:\n            raise",
     "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)"),
    ("JM44 (F-D) the extra tier drops the hook class", " and name not in SETENV_HOOK_EXACT and not name.startswith(SETENV_HOOK_PREFIX)",
     "",
     "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)"),
    ("JM45 (F-D) the extra tier drops the credential class", "\n            and not _CRED_RE.search(name))", ")",
     "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)"),
    ("JM46 (F-D) the extra tier refuses every name (the strict allowlist that broke P6/P6c)",
     "    return (bool(_IDENT_RE.match(name))", "    return False and (bool(_IDENT_RE.match(name))",
     "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)"),
    ("RVW3 (reviewer, round 4) the credential class matched case-sensitively",
     '|^AWS_|^GOOGLE_|^AZURE_|^OPENAI_|^GH_|^GITHUB_|^GITLAB_", re.I)', '|^AWS_|^GOOGLE_|^AZURE_|^OPENAI_|^GH_|^GITHUB_|^GITLAB_")',
     "setenv: harness names allowed, loader hooks refused, builder refuses a foreign name (round 4, F-D)"),
    ("JM25 (F2/F3) scratch home/tmp creation follows a planted symlink",
     "            st = os.lstat(cur)\n            if not stat.S_ISDIR(st.st_mode):", "            if not os.path.isdir(cur):",
     "refuse: a planted symlink at the scratch home or tmp (never followed, target never stat-ed)"),
]


def mutants(jail, checks, base) -> None:
    src = (HERE / "d20_jail.py").read_text()
    mdir = base / "mut"
    mdir.mkdir()
    for i, (name, old, new, killer) in enumerate(MUTANTS):
        if src.count(old) != 1:
            drift(f"mutant {name}: anchor found {src.count(old)} times (want exactly 1) - the table is stale, not a kill")
            continue
        msrc = src.replace(old, new)
        tag = name.split()[0]  # an exact tag: "JM3" must not also match JM30..JM32
        if tag == "JM13":  # every containment layer: the caller's check, _plain_dir's relative_to and its .. check
            msrc = msrc.replace('        raise JailError(f"not inside the scratch: {d}") from None',
                                '        rel = Path(os.path.relpath(d, base))', 1)
            msrc = msrc.replace('    if ".." in d.parts:', "    if False:", 1)
        if tag == "JM3":
            msrc = msrc.replace('    argv += ["--bind" if project_rw',
                                '    argv += ["--ro-bind", "/home", "/home"]\n    argv += ["--bind" if project_rw', 1)
        mp = mdir / f"m{i}.py"
        mp.write_text(msrc)
        mod = load_jail(mp, f"d20_jail_m{i}")
        fn = checks[killer]
        try:
            good, detail = fn(mod)
        except Exception as exc:  # noqa: BLE001 - a crash is NOT a kill (assertion kills only)
            bad(f"mutant {name} CRASHED the check {killer}: {type(exc).__name__}: {exc}")
            continue
        (ok if not good else bad)(f"mutant {name} {'killed' if not good else 'SURVIVED'} by {killer}: {detail}")
    c = load_jail(HERE / "d20_jail.py", "idjail")
    try:
        good, detail = checks["selfcheck ok with a tool bind and a real-claude stand-in"](c)
    except Exception as exc:  # noqa: BLE001
        good, detail = False, f"{type(exc).__name__}: {exc}"
    (ok if good else bad)(f"identity control: the unmutated jail passes its self-check ({detail})")


if __name__ == "__main__":
    sys.exit(main())
