#!/usr/bin/env python3
"""test_d20_jail.py - the dossier's decisive experiments (§3.2) as a repeatable test of scripts/testing/d20_jail.py.

Purpose: every reach shape found by review round 5 (RP1, RP2a..e, RP3b, RP4, RP5, RP6) and by the re-analysis (NEW-4
  /proc/<pid>, NEW-5 ld.so and memfd) is run twice against a SYNTHETIC decoy (a mktemp `home/.claude-claude3` with a
  `secret` file and a stand-in "real claude" = a copy of /usr/bin/dash): once without the jail (positive control: it
  MUST reach, so the instrument can see) and once inside the jail (it must NOT reach). Negative controls (allowed
  execs through the same mechanisms) must work inside the jail, so a jail that simply breaks everything fails.
  Jail mutants (drop --unshare-pid, drop --tmpfs /home, /home bound read-only, allowlist replaced by --dev-bind / /,
  drop --clearenv) must each die by a named row.
Usage: python3 -I scripts/testing/test_d20_jail.py
       D20_JAIL_TEST_MODE=open python3 -I ...   RED polarity: the "jailed" column runs WITHOUT the jail; jailed rows FAIL.
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M". Exit 0 only when fail=0.
Side-effects: a mktemp dir under $TMPDIR (removed at exit); one host `sleep` process (killed at exit).
  Never runs `claude` or claude1..5 and never touches a real native dir: every native-named path is a synthetic decoy.
Dependencies: bwrap, python3, /usr/bin/dash, the system ld.so.
Cross-references: scripts/testing/d20_jail.py, docs/qa/claude_live/THREAT_BOUNDARY.md.
"""
from __future__ import annotations

import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent
MODE = os.environ.get("D20_JAIL_TEST_MODE", "jail")
PASS = FAIL = 0


def ok(m: str) -> None:
    global PASS
    PASS += 1
    print(f"PASS: {m}")


def bad(m: str) -> None:
    global FAIL
    FAIL += 1
    print(f"FAIL: {m}")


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


def run(prefix: list[str], cmd: str, env: dict[str, str]) -> None:
    subprocess.run(prefix + ["sh", "-c", cmd], env=env, capture_output=True, timeout=60, close_fds=True)


def reached(log: Path, rid: str) -> bool:
    return log.exists() and rid in log.read_text().split()


def main() -> int:
    if not shutil.which("bwrap"):
        print("BLIND: bwrap not found")
        return 2
    base = Path(tempfile.mkdtemp(prefix="d20jail.", dir=os.environ.get("TMPDIR") or None)).resolve()
    sleeper = None
    try:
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
        sleeper = subprocess.Popen(["sleep", "300"], cwd=d3)
        host_env = {**os.environ, "D20_HOST_ONLY_VAR": "1"}
        jail = load_jail(HERE / "d20_jail.py", "d20_jail_ut")

        def prefix(mod) -> list[str]:
            if MODE == "open":
                return []
            return mod.build_jail_argv(s, PROJECT)

        R = rows(decoy, s, standin, log, sleeper.pid)
        # 1. positive control: without a jail every row reaches (instrument can see)
        for rid, mech, cmd in R:
            run([], cmd, host_env)
            (ok if reached(log, rid) else bad)(f"control {rid} ({mech}) reaches without the jail")
        log.unlink(missing_ok=True)
        # 2. jailed: no row reaches
        for rid, mech, cmd in R:
            run(prefix(jail), cmd, host_env)
            (bad if reached(log, rid) else ok)(f"jailed {rid} ({mech}) does not reach")
        log.unlink(missing_ok=True)
        # 3. negative controls work inside the jail (the jail is not merely broken)
        for nid, cmd in negatives(s, log):
            run(prefix(jail), cmd, host_env)
            (ok if reached(log, nid) else bad)(f"jailed negative control {nid} still works")
        log.unlink(missing_ok=True)
        # 4. self-check needles
        if MODE != "open":
            c = jail.jail_selfcheck(s, PROJECT)
            (ok if c.ok else bad)(f"jail_selfcheck ok ({'; '.join(c.reasons) or 'all probes as expected'})")
            try:
                jail.build_jail_argv(s, PROJECT, tool_binds=[jail.ToolBind(src=d3, dest="/opt/x")])
                bad("tool bind of a native-named dir was accepted")
            except jail.JailError as exc:
                ok(f"tool bind of a native-named dir refused: {exc}")
            try:
                jail.build_jail_argv(s, PROJECT, tool_binds=[jail.ToolBind(src=s / "eph", dest="/opt/x")])
                bad("tool bind of a symlink into a native-named dir was accepted")
            except jail.JailError as exc:
                ok(f"tool bind of a symlink resolving into a native dir refused: {exc}")
            try:
                jail.build_jail_argv(s, PROJECT, env={"X": str(d3)})
                bad("env value naming a native dir was accepted")
            except jail.JailError:
                ok("env value naming a native dir refused")
        # 5. mutants: each must be killed by its named row
        if MODE != "open":
            src = (HERE / "d20_jail.py").read_text()
            mutants = [
                ("JM1 drop --unshare-pid", '"--unshare-pid", ', "", "row:NEW4"),
                ("JM2 drop --tmpfs /home (verbatim)", 'TMPFS = ("/home", ', "TMPFS = (", "self:home_empty"),
                ("JM3 /home bound read-only instead of tmpfs", 'TMPFS = ("/home", ', 'TMPFS = (',
                 "self:real_home", ),
                # the host root bound AFTER the tmpfs list (bwrap applies mounts in order: a --dev-bind / / placed
                # before the tmpfs list is still hidden by --tmpfs /mnt and is not a weakening - measured, round 1)
                ("JM4 host root bound after the tmpfs list", '    argv += ["--bind" if project_rw',
                 '    argv += ["--dev-bind", "/", "/"]\n    argv += ["--bind" if project_rw', "row:RP1"),
                ("JM5 drop --clearenv", 'argv += ["--clearenv"]', "pass", "row:ENV"),
            ]
            mdir = base / "mut"
            mdir.mkdir()
            for name, old, new, killer in mutants:
                if src.count(old) != 1:
                    bad(f"mutant {name}: did not apply exactly once (blind)")
                    continue
                msrc = src.replace(old, new)
                if name.startswith("JM3"):
                    msrc = msrc.replace('    argv += ["--bind" if project_rw',
                                        '    argv += ["--ro-bind", "/home", "/home"]\n    argv += ["--bind" if project_rw', 1)
                mp = mdir / f"m{len(list(mdir.iterdir()))}.py"
                mp.write_text(msrc)
                mod = load_jail(mp, mp.stem)
                kind, what = killer.split(":")
                killed = False
                if kind == "row":
                    cmd = next(c for r, _, c in R if r == what)
                    run(mod.build_jail_argv(s, PROJECT), cmd, host_env)
                    killed = reached(log, what)
                    log.unlink(missing_ok=True)
                else:
                    c = mod.jail_selfcheck(s, PROJECT)
                    killed = (not c.ok) and any(r.startswith(f"probe {what}:") for r in c.reasons)
                (ok if killed else bad)(f"mutant {name} killed by {killer}" if killed else
                                        f"mutant {name} SURVIVED {killer}")
            c = load_jail(HERE / "d20_jail.py", "idjail").jail_selfcheck(s, PROJECT)
            (ok if c.ok else bad)("identity control: the unmutated jail passes its self-check")
    finally:
        if sleeper:
            sleeper.kill()
            sleeper.wait()
        shutil.rmtree(base, ignore_errors=True)
    print(f"RESULT: pass={PASS} fail={FAIL} mode={MODE}")
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
