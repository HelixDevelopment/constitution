"""Collector: runs the kimi binary ONLY inside a bubblewrap sandbox. There is no networked plan (finding F2).

Invariants (each pinned by tests/test_kimi_matrix_collect.py):
  * MINIMAL ROOT (F7): only /usr and /etc (plus the real lib dirs, when they are not symlinks into /usr) are
    bound, read-only; /run, /mnt, /home, /var, /sys, /opt and the host /tmp are absent, so no host pathname
    socket (D-Bus, systemd, agent proxies, ssh agent) and no other home is reachable. The account home path
    shows the fixture home (bind), so no real ~/.kimi*, ~/.pi, ~/.config, ~/.claude* is visible or writable;
  * the child environment is an exact allowlist (--clearenv); ambient KIMI_*, NODE_*, proxy and TLS variables
    never reach kimi; --unshare-net, --unshare-pid, --unshare-ipc, --new-session always;
  * SEALED BINARY (F1): the binary is copied ONCE into a sealed memfd (no write, grow, shrink or re-seal) and
    hashed through that memfd; every call opens a fresh fd on the memfd, re-hashes it, refuses on a mismatch,
    and hands it to bwrap with --file, so the bytes that run are the bytes that were hashed, whatever happens
    to the source path afterwards;
  * the snapshot of the kimi home is written through a TOML/JSON parser that blanks every secret-named key at
    any depth, every secret-looking value, and every mcp.json env/headers value (F8); unparseable files are not
    copied; credentials are never copied;
  * a timeout or a launch failure is a capture (rc None), never a crash and never a fallback to an unsandboxed run.
HOME is never reassigned: the child sees HOME = the account-home path, which the sandbox maps to the fixture.
"""
from __future__ import annotations

import dataclasses
import fcntl
import hashlib
import json
import math
import os
import pathlib
import pwd
import re
import shutil
import stat
import subprocess
import tomllib

BIN_VIEW = "/tmp/kimi_matrix_bin/kimi"
HOST_PATH = "/usr/local/bin:/usr/bin:/bin"
ALLOW_ENV = ("PATH", "HOME", "KIMI_CODE_HOME", "KIMI_CODE_NO_AUTO_UPDATE", "KIMI_DISABLE_TELEMETRY", "LANG", "TERM")
CANARY_MCP = "kmcanary"
CANARY_HOOK_LOG = "hook_canary.log"
SNAPSHOT_FILES = ("config.toml", "tui.toml", "region", "mcp.json")
NEEDLE_DIR = ".km_needle"
NEEDLE_SOCK = "km_ctl.sock"
NEEDLE_CRED = "needle.json"
LIB_DIRS = ("bin", "sbin", "lib", "lib64", "lib32", "libx32")


def _root_layout():
    binds, links = ["/usr", "/etc"], []
    for n in LIB_DIRS:
        p = "/" + n
        if os.path.islink(p):
            links.append((os.readlink(p), p))
        elif os.path.isdir(p):
            binds.append(p)
    return tuple(binds), tuple(links)


ROOT_RO_BINDS, ROOT_SYMLINKS = _root_layout()


def account_home():
    return pwd.getpwuid(os.getuid()).pw_dir


@dataclasses.dataclass(frozen=True)
class SealedBinary:
    fd: int
    sha256: str
    size: int


@dataclasses.dataclass(frozen=True)
class Plan:
    binary: SealedBinary
    fixture_home: str
    account_home: str
    run_name: str


@dataclasses.dataclass
class Captured:
    rc: int | None
    out: str
    err: str
    timed_out: bool = False


def _sha_fd(fd):
    h, off = hashlib.sha256(), 0
    while True:
        b = os.pread(fd, 1 << 20, off)
        if not b:
            return h.hexdigest(), off
        h.update(b)
        off += len(b)


def seal_binary(path):
    """Copy `path` once into a sealed memfd and hash the COPY. The source is opened read-only, never executed."""
    src = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    mfd = os.memfd_create("kimi_matrix_bin", os.MFD_ALLOW_SEALING | os.MFD_CLOEXEC)
    try:
        off = 0
        while True:
            b = os.pread(src, 1 << 20, off)
            if not b:
                break
            os.pwrite(mfd, b, off)
            off += len(b)
        fcntl.fcntl(mfd, fcntl.F_ADD_SEALS, fcntl.F_SEAL_WRITE | fcntl.F_SEAL_GROW | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL)
        sha, size = _sha_fd(mfd)
    except BaseException:
        os.close(mfd)
        raise
    finally:
        os.close(src)
    return SealedBinary(fd=mfd, sha256=sha, size=size)


def open_verified(binary):
    """A fresh read-only fd on the sealed memfd (offset 0) and the sha256 of the bytes behind it."""
    fd = os.open(f"/proc/self/fd/{binary.fd}", os.O_RDONLY | os.O_CLOEXEC)
    try:
        return fd, _sha_fd(fd)[0]
    except BaseException:
        os.close(fd)
        raise


def child_env(home_view):
    return {"PATH": HOST_PATH, "HOME": home_view, "KIMI_CODE_HOME": home_view + "/.kimi-code",
            "KIMI_CODE_NO_AUTO_UPDATE": "1", "KIMI_DISABLE_TELEMETRY": "1", "LANG": "C.UTF-8", "TERM": "dumb"}


def _check(plan):
    fh, ah = os.path.normpath(plan.fixture_home or "/"), os.path.normpath(plan.account_home or "/")
    if not isinstance(plan.binary, SealedBinary) or fh == "/" or ah == "/" or not os.path.isabs(fh) or not os.path.isabs(ah):
        raise ValueError("plan needs a sealed binary and absolute, non-root fixture and account homes")
    if fh == ah or fh.startswith(ah + "/"):
        raise ValueError("the fixture must not live inside the account home it replaces")
    if not re.fullmatch(r"[A-Za-z0-9_]+", plan.run_name or ""):
        raise ValueError("run_name must be [A-Za-z0-9_]+")


def bwrap_argv(plan, args, command=None, bin_fd=None):
    _check(plan)
    a = ["bwrap"]
    for p in ROOT_RO_BINDS:
        a += ["--ro-bind", p, p]
    for target, link in ROOT_SYMLINKS:
        a += ["--symlink", target, link]
    a += ["--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
          "--bind", plan.fixture_home, plan.account_home,
          "--perms", "0555", "--file", str(plan.binary.fd if bin_fd is None else bin_fd), BIN_VIEW]
    a.append("--unshare-net")
    a += ["--unshare-pid", "--unshare-ipc", "--die-with-parent", "--new-session", "--clearenv"]
    for k, v in child_env(plan.account_home).items():
        a += ["--setenv", k, v]
    a += ["--chdir", f"{plan.account_home}/work/{plan.run_name}"]
    return a + (list(command) if command else [BIN_VIEW]) + list(args)


def prepare_fixture(plan):
    pathlib.Path(plan.fixture_home, "work", plan.run_name).mkdir(parents=True, exist_ok=True)


def run(plan, args, stdin=None, timeout_s=60, runner=subprocess.run, command=None):
    _check(plan)
    try:
        fd, sha = open_verified(plan.binary)
    except OSError as e:
        return Captured(None, "", f"binary_unreadable:{type(e).__name__}")
    try:
        if sha != plan.binary.sha256:
            return Captured(None, "", "binary_sha_mismatch")
        argv = bwrap_argv(plan, args, command, bin_fd=fd)
        try:
            r = runner(argv, input=stdin if stdin is not None else "", capture_output=True, text=True,
                       timeout=timeout_s, check=False, env={"PATH": HOST_PATH}, pass_fds=(fd,))
        except subprocess.TimeoutExpired:
            return Captured(None, "", "timeout", True)
        except OSError as e:
            return Captured(None, "", type(e).__name__)
        return Captured(r.returncode, r.stdout, r.stderr)
    finally:
        os.close(fd)


_PROBE = ('printf "IFACES=%s\\n" "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " " | sort | tr "\\n" ,)"; '
          'printf "ENV=%s\\n" "$(env | cut -d= -f1 | sort | tr "\\n" ,)"; '
          'printf "SOCKS=%s\\n" "$(find / -path /proc -prune -o -type s -print 2>/dev/null | sort | tr "\\n" ,)"; '
          'printf "CREDS=%s\\n" "$(find / -path /proc -prune -o -path "*/credentials/*" -print 2>/dev/null | sort | tr "\\n" ,)"; '
          'printf "MOUNTS=%s\\n" "$(cut -d" " -f5 /proc/self/mountinfo | sort -u | tr "\\n" ,)"; '
          'printf "PIDS=%s\\n" "$(ls /proc | grep -c "^[0-9]")"; '
          'printf "SID=%s\\n" "$(cut -d" " -f6 /proc/self/stat)"')


def plant_needles(fixture_home):
    """Control needles the probe MUST see: a pathname socket and a credentials/ path, both inside the fixture."""
    nd = pathlib.Path(fixture_home, NEEDLE_DIR)
    (nd / "credentials").mkdir(parents=True, exist_ok=True)
    (nd / "credentials" / NEEDLE_CRED).write_text('{"needle": true}\n')
    sock = nd / NEEDLE_SOCK
    if not sock.exists():
        os.mknod(sock, stat.S_IFSOCK | 0o600)  # a socket inode; no length limit, nothing listens on it


def _csv(s):
    return [x for x in (s or "").split(",") if x]


def _mount_allowed(m, acct):
    if m in ("/", "/tmp", acct):
        return True
    return any(m == p or m.startswith(p + "/") for p in ("/dev", "/proc") + ROOT_RO_BINDS)


def sandbox_probe(plan, runner=subprocess.run):
    """Control-needled check of the sandbox itself: run /bin/sh in exactly the plan's sandbox and read what it sees.
    ok only when: no network but lo; env equals the allowlist; the ONLY pathname socket and the ONLY credentials/
    path are the planted needles (and both are seen); every mount point is one the plan made; a private pid
    namespace and a new session (needles for --unshare-pid and --new-session)."""
    prepare_fixture(plan)
    plant_needles(plan.fixture_home)
    cap = run(plan, [], runner=runner, command=["/bin/sh", "-c", _PROBE], timeout_s=120)
    kv = dict(l.split("=", 1) for l in (cap.out or "").splitlines() if "=" in l)
    acct = os.path.normpath(plan.account_home)
    needle_sock = f"{acct}/{NEEDLE_DIR}/{NEEDLE_SOCK}"
    needle_cred = f"{acct}/{NEEDLE_DIR}/credentials/{NEEDLE_CRED}"
    ifaces = _csv(kv.get("IFACES"))
    env = set(_csv(kv.get("ENV"))) - {"PWD", "SHLVL", "OLDPWD", "_"}
    socks, creds, mounts = _csv(kv.get("SOCKS")), _csv(kv.get("CREDS")), _csv(kv.get("MOUNTS"))
    kv["CRED"] = str(len([c for c in creds if c != needle_cred])) if "CREDS" in kv else "missing"
    needles_seen = needle_sock in socks and needle_cred in creds
    sockets_ok = socks == [needle_sock]
    mounts_ok = bool(mounts) and all(_mount_allowed(m, acct) for m in mounts)
    pid_ns_ok = kv.get("PIDS", "").isdigit() and int(kv["PIDS"]) <= 8
    session_ok = kv.get("SID", "0").strip().isdigit() and kv.get("SID", "0").strip() != "0"
    ok = cap.rc == 0 and ifaces == ["lo"] and env == set(ALLOW_ENV) and kv.get("CRED") == "0"
    ok = ok and needles_seen and sockets_ok and mounts_ok and pid_ns_ok and session_ok
    return {"ok": ok, "rc": cap.rc, "interfaces": ifaces, "env_names": sorted(env), "credentials_visible": kv.get("CRED"),
            "sockets": socks, "credential_paths": creds, "mounts": mounts, "pids": kv.get("PIDS"), "sid": kv.get("SID"),
            "needles_seen": needles_seen, "err": (cap.err or "")[:300]}


# ------------------------------------------------------------------ snapshot with parser-based redaction (F8)
SECRET_KEY = re.compile(r"(^|[_.-])(api_?key|apikey|access_?token|refresh_?token|id_?token|auth_?token|token|secret|"
                        r"client_?secret|password|passwd|authorization|bearer|cookie|private_?key|credentials?)($|[_.-])", re.I)
SECRET_VALUE = re.compile(r"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+|\bsk-[A-Za-z0-9_-]{12,}|\bBearer\s+\S{8,}", re.I)


class Redactor:
    def __init__(self):
        self.count = 0
        self.removed = []

    def _blank(self, v):
        self.count += 1
        if isinstance(v, str) and v:
            self.removed.append(v)
        return {} if isinstance(v, dict) else [] if isinstance(v, list) else ""

    def walk(self, o, blank_all_children=False):
        if isinstance(o, dict):
            out = {}
            for k, v in o.items():
                if blank_all_children or (isinstance(k, str) and SECRET_KEY.search(k)):
                    out[k] = self._blank(v)
                elif isinstance(k, str) and k.lower() in ("env", "headers") and isinstance(v, dict):
                    out[k] = self.walk(v, blank_all_children=True)
                else:
                    out[k] = self.walk(v)
            return out
        if isinstance(o, list):
            return [self.walk(x) for x in o]
        if isinstance(o, str) and SECRET_VALUE.search(o):
            return self._blank(o)
        return o


def _toml_key(k):
    if not isinstance(k, str):
        raise ValueError("TOML key must be a string")
    return _toml_str(k)


def _toml_str(s):
    out = json.dumps(s, ensure_ascii=False).replace("\x7f", "\\u007F")
    return out


def _toml_val(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        if math.isnan(v):
            return "nan"
        if math.isinf(v):
            return "inf" if v > 0 else "-inf"
        return repr(v)
    if isinstance(v, str):
        return _toml_str(v)
    if isinstance(v, list):
        return "[" + ", ".join(_toml_val(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{_toml_key(k)} = {_toml_val(x)}" for k, x in v.items()) + " }"
    raise ValueError(f"unsupported TOML value type: {type(v).__name__}")


def _aot(v):
    return isinstance(v, list) and len(v) > 0 and all(isinstance(x, dict) for x in v)


def _toml_table(d, path, lines):
    for k, v in d.items():
        if not isinstance(v, dict) and not _aot(v):
            lines.append(f"{_toml_key(k)} = {_toml_val(v)}")
    for k, v in d.items():
        p = path + [k]
        if isinstance(v, dict):
            lines += ["", "[" + ".".join(_toml_key(x) for x in p) + "]"]
            _toml_table(v, p, lines)
        elif _aot(v):
            for item in v:
                lines += ["", "[[" + ".".join(_toml_key(x) for x in p) + "]]"]
                _toml_table(item, p, lines)


def toml_dumps(d):
    """Minimal TOML writer (every key quoted). Fails closed: unsupported types raise; output must re-parse equal."""
    lines = []
    _toml_table(d, [], lines)
    text = "\n".join(lines) + "\n"
    if tomllib.loads(text) != d:
        raise ValueError("TOML writer round-trip mismatch")
    return text


def snapshot_kimi_home(src, dst):
    """Copy only the configuration files kimi needs to start, through a parser that blanks secrets (never credentials).
    A file that cannot be parsed is NOT copied. After writing, no removed value may appear in any snapshot byte."""
    src, dst = pathlib.Path(src), pathlib.Path(dst)
    dst.mkdir(parents=True, exist_ok=True)
    red = Redactor()
    copied, skipped = [], []
    for name in SNAPSHOT_FILES:
        p = src / name
        if not p.is_file():
            continue
        try:
            text = p.read_text()
            if name.endswith(".toml"):
                out = toml_dumps(red.walk(tomllib.loads(text)))
            elif name == "mcp.json":
                out = json.dumps(red.walk(json.loads(text)))
            else:  # region: a bare marker word only
                if not re.fullmatch(r"[A-Za-z-]{1,32}\s*", text):
                    raise ValueError("region marker is not a bare word")
                out = text
        except (ValueError, UnicodeDecodeError, tomllib.TOMLDecodeError):
            skipped.append(name)
            continue
        (dst / name).write_text(out)
        copied.append(name)
    blob = "".join((dst / n).read_text() for n in copied)
    if any(v in blob for v in red.removed if len(v) >= 8):  # shorter values collide with ordinary text; never a secret
        for n in copied:
            (dst / n).unlink()
        raise ValueError("redaction leak check failed: a removed value is still present")
    return {"copied": copied, "redacted": red.count, "skipped_unparseable": skipped}


def add_canaries(kimi_home_dir, home_view, canary_script_view):
    """Plant a SessionStart hook canary and a stdio MCP canary in a SNAPSHOT (never the real home)."""
    k = pathlib.Path(kimi_home_dir)
    cfg = k / "config.toml"
    data = tomllib.loads(cfg.read_text()) if cfg.exists() else {}
    hooks = data.setdefault("hooks", [])
    if not isinstance(hooks, list):
        raise ValueError("config.toml hooks is not an array")
    hooks.append({"event": "SessionStart", "command": f"echo CANARY_SessionStart >> {home_view}/{CANARY_HOOK_LOG}"})
    cfg.write_text(toml_dumps(data))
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
    """(parsed, stat signature) of a file opened O_RDONLY; (None, None) when absent. Never writes.
    Used for the harness's own evidence records only; never for a credential."""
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
