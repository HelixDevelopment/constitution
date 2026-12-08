"""Collector: runs the kimi binary ONLY inside a bubblewrap sandbox.

Invariants (each pinned by tests/test_kimi_matrix_collect.py):
  * the account home is replaced by a fixture home (bind), so no real ~/.kimi*, ~/.pi, ~/.config, ~/.claude* is
    visible or writable, and kimi's $HOME/.cache writes land in the fixture;
  * the child environment is an exact allowlist (--clearenv); ambient KIMI_*, NODE_*, proxy and TLS variables
    never reach kimi;
  * --unshare-net unless the plan is explicitly live (only the armed live path in cli.py builds such a plan);
  * the kimi binary is bound read-only at a fixed path; the credential is never bound or copied in offline plans;
  * a timeout or a launch failure is a capture (rc None), never a crash and never a fallback to an unsandboxed run.
HOME is never reassigned: the child sees HOME = the real account-home path, which the sandbox maps to the fixture.
"""
from __future__ import annotations

import dataclasses
import json
import os
import pathlib
import pwd
import re
import shutil
import subprocess

BIN_VIEW = "/tmp/kimi_matrix_bin/kimi"
HOST_PATH = "/usr/local/bin:/usr/bin:/bin"
ALLOW_ENV = ("PATH", "HOME", "KIMI_CODE_HOME", "KIMI_CODE_NO_AUTO_UPDATE", "KIMI_DISABLE_TELEMETRY", "LANG", "TERM")
CANARY_MCP = "kmcanary"
CANARY_HOOK_LOG = "hook_canary.log"
SNAPSHOT_FILES = ("config.toml", "tui.toml", "region", "mcp.json")


def account_home():
    return pwd.getpwuid(os.getuid()).pw_dir


@dataclasses.dataclass(frozen=True)
class Plan:
    bin_path: str
    fixture_home: str
    account_home: str
    run_name: str
    net: bool = False
    ro_binds: tuple = ()  # ((host_path, view_path), ...)


@dataclasses.dataclass
class Captured:
    rc: int | None
    out: str
    err: str
    timed_out: bool = False


def child_env(home_view):
    return {"PATH": HOST_PATH, "HOME": home_view, "KIMI_CODE_HOME": home_view + "/.kimi-code",
            "KIMI_CODE_NO_AUTO_UPDATE": "1", "KIMI_DISABLE_TELEMETRY": "1", "LANG": "C.UTF-8", "TERM": "dumb"}


def _check(plan):
    fh, ah = os.path.normpath(plan.fixture_home or "/"), os.path.normpath(plan.account_home or "/")
    if not plan.bin_path or fh == "/" or ah == "/" or not os.path.isabs(fh) or not os.path.isabs(ah):
        raise ValueError("plan needs absolute, non-root fixture and account homes and a binary path")
    if fh == ah or fh.startswith(ah + "/"):
        raise ValueError("the fixture must not live inside the account home it replaces")
    for host, view in plan.ro_binds:
        h = os.path.normpath(host)
        if h == ah or h.startswith(ah + "/") or not os.path.isabs(view) or not view.startswith("/tmp/"):
            raise ValueError("extra binds must come from outside the account home and land under /tmp")
    if not re.fullmatch(r"[A-Za-z0-9_]+", plan.run_name or ""):
        raise ValueError("run_name must be [A-Za-z0-9_]+")


def bwrap_argv(plan, args, command=None):
    _check(plan)
    a = ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
         "--bind", plan.fixture_home, plan.account_home,
         "--ro-bind", plan.bin_path, BIN_VIEW]
    for host, view in plan.ro_binds:
        a += ["--ro-bind", host, view]
    if not plan.net:
        a.append("--unshare-net")
    a += ["--unshare-pid", "--unshare-ipc", "--die-with-parent", "--new-session", "--clearenv"]
    for k, v in child_env(plan.account_home).items():
        a += ["--setenv", k, v]
    a += ["--chdir", f"{plan.account_home}/work/{plan.run_name}"]
    return a + (list(command) if command else [BIN_VIEW]) + list(args)


def prepare_fixture(plan):
    pathlib.Path(plan.fixture_home, "work", plan.run_name).mkdir(parents=True, exist_ok=True)


def run(plan, args, stdin=None, timeout_s=60, runner=subprocess.run, command=None):
    argv = bwrap_argv(plan, args, command)
    try:
        r = runner(argv, input=stdin if stdin is not None else "", capture_output=True, text=True,
                   timeout=timeout_s, check=False, env={"PATH": HOST_PATH})
    except subprocess.TimeoutExpired:
        return Captured(None, "", "timeout", True)
    except OSError as e:
        return Captured(None, "", type(e).__name__)
    return Captured(r.returncode, r.stdout, r.stderr)


_PROBE = ('printf "IFACES=%s\\n" "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " " | sort | tr "\\n" ,)"; '
          'printf "ENV=%s\\n" "$(env | cut -d= -f1 | sort | tr "\\n" ,)"; '
          'printf "CRED=%s\\n" "$(ls -A "$KIMI_CODE_HOME/credentials" 2>/dev/null | wc -l)"')


def sandbox_probe(plan, runner=subprocess.run):
    """Control needle for the sandbox itself: run a shell in exactly the plan's sandbox and read what it sees."""
    prepare_fixture(plan)
    cap = run(plan, [], runner=runner, command=["/bin/sh", "-c", _PROBE], timeout_s=30)
    kv = dict(l.split("=", 1) for l in cap.out.splitlines() if "=" in l)
    ifaces = [i for i in kv.get("IFACES", "").split(",") if i]
    env = {e for e in kv.get("ENV", "").split(",") if e} - {"PWD", "SHLVL", "OLDPWD", "_"}
    ok = cap.rc == 0 and ifaces == ["lo"] and env == set(ALLOW_ENV) and kv.get("CRED") == "0"
    return {"ok": ok, "rc": cap.rc, "interfaces": ifaces, "env_names": sorted(env), "credentials_visible": kv.get("CRED")}


def snapshot_kimi_home(src, dst):
    """Copy only the configuration files kimi needs to start (never credentials); blank every api_key value."""
    src, dst = pathlib.Path(src), pathlib.Path(dst)
    dst.mkdir(parents=True, exist_ok=True)
    copied, blanked = [], 0
    for name in SNAPSHOT_FILES:
        p = src / name
        if not p.is_file():
            continue
        text = p.read_text()
        if name == "config.toml":
            text, blanked = re.subn(r'(?m)^(\s*api_key\s*=\s*).*$', r'\1""', text)
        (dst / name).write_text(text)
        copied.append(name)
    return {"copied": copied, "api_keys_blanked": blanked}


def add_canaries(kimi_home_dir, home_view, canary_script_view):
    """Plant a SessionStart hook canary and a stdio MCP canary in a SNAPSHOT (never the real home)."""
    k = pathlib.Path(kimi_home_dir)
    cfg = k / "config.toml"
    text = cfg.read_text() if cfg.exists() else ""
    text += ('\n[[hooks]]\nevent = "SessionStart"\n'
             f'command = "echo CANARY_SessionStart >> {home_view}/{CANARY_HOOK_LOG}"\n')
    cfg.write_text(text)
    mj = k / "mcp.json"
    data = json.loads(mj.read_text()) if mj.exists() else {}
    if not isinstance(data, dict) or not isinstance(data.setdefault("mcpServers", {}), dict):
        raise ValueError("mcp.json is not an object with an mcpServers object")
    data["mcpServers"][CANARY_MCP] = {"command": "/usr/bin/python3", "args": ["-I", canary_script_view]}
    mj.write_text(json.dumps(data))


def stat_sig(p):
    s = os.stat(p)
    return (s.st_size, s.st_mtime_ns, s.st_ino)


def read_json_readonly(path):
    """(parsed, stat signature) of a file opened O_RDONLY; (None, None) when absent. Never writes."""
    try:
        fd = os.open(path, os.O_RDONLY)
    except OSError:
        return None, None
    try:
        sig = (os.fstat(fd).st_size, os.fstat(fd).st_mtime_ns, os.fstat(fd).st_ino)
        with os.fdopen(fd, "r") as f:
            fd = -1
            try:
                return json.load(f), sig
            except ValueError:
                return None, sig
    finally:
        if fd != -1:
            os.close(fd)


def list_wires(kimi_home_dir):
    """[(relpath, metadata created_at)] for every main-agent wire under a FIXTURE kimi home."""
    k = pathlib.Path(kimi_home_dir)
    out = []
    for f in sorted(k.glob("sessions/*/*/agents/main/wire.jsonl")):
        created = None
        try:
            first = json.loads(f.read_text().splitlines()[0])
            if isinstance(first, dict) and first.get("type") == "metadata":
                created = first.get("created_at")
        except (OSError, ValueError, IndexError):
            pass
        out.append((str(f.relative_to(k)), created))
    return out


def remove_tree(path, under):
    """Delete a scratch tree only when it is strictly inside `under` (a mktemp root)."""
    p, u = os.path.realpath(path), os.path.realpath(under)
    if not u or u == "/" or not p.startswith(u + os.sep):
        raise ValueError("refusing to delete outside the scratch root")
    shutil.rmtree(p)
