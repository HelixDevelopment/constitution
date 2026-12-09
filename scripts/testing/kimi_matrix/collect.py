"""Collector: runs the kimi binary ONLY inside a bubblewrap sandbox. There is no networked plan (finding F2).

Threat boundary (structural round 3): the kimi binary is UNTRUSTED code. It may try the network, read what the
sandbox shows it, plant files or symlinks in its writable fixture home, and print misleading text. Invariants (each
pinned by tests/test_kimi_matrix_collect.py):
  * MINIMAL ROOT (F7): only /usr and /etc (plus the real lib dirs, when they are not symlinks into /usr) are bound,
    read-only; /run, /mnt, /home, /var, /sys, /opt and the host /tmp are absent. The account home path shows the
    fixture home (bind), so no real ~/.kimi*, ~/.pi, ~/.config, ~/.claude* is visible or writable;
  * the child environment is an exact allowlist (--clearenv); --unshare-net, --unshare-pid, --unshare-ipc,
    --new-session always;
  * SIDE CHANNELS (R2-05): --unshare-uts with a fixed hostname, --unshare-cgroup-try, --unshare-user with
    --disable-userns (no nested user namespace), a seccomp filter that denies keyctl/add_key/request_key and every
    non-native syscall ABI, and /proc/keys + /proc/key-users replaced by empty files. Each is control-needled by
    sandbox_probe. Residuals (time namespace, /etc/passwd names) are recorded, not claimed closed;
  * SEALED BINARY (F1): copied ONCE into a sealed memfd from a source opened O_NOFOLLOW; every call opens a fresh
    fd on the memfd, re-hashes it, refuses on a mismatch, and hands it to bwrap with --file;
  * HOST-SIDE READS OF SANDBOX-WRITTEN FILES (R2-01): only through read_beneath()/walk_wires(), which open every
    path component relative to the fixture with O_NOFOLLOW (directories with O_DIRECTORY) and refuse any symlink or
    non-regular file with Unsafe. Nothing the sandbox wrote is ever opened by path;
  * ALLOWLIST SNAPSHOT (R2-02): the snapshot of the kimi home copies only keys of a typed schema whose values match
    a closed shape; everything else is dropped. A post-write check on PARSED values refuses any dropped source value
    that survives inside a kept value. Credentials are never copied;
  * a timeout or a launch failure is a capture (rc None), never a crash and never a fallback to an unsandboxed run.
HOME is never reassigned: the child sees HOME = the account-home path, which the sandbox maps to the fixture.
"""
from __future__ import annotations

import dataclasses
import errno
import fcntl
import hashlib
import json
import math
import os
import pathlib
import platform
import pwd
import re
import shutil
import stat
import struct
import subprocess
import tomllib

BIN_VIEW = "/tmp/kimi_matrix_bin/kimi"
HOST_PATH = "/usr/local/bin:/usr/bin:/bin"
SANDBOX_HOSTNAME = "kmsandbox"
ALLOW_ENV = ("PATH", "HOME", "KIMI_CODE_HOME", "KIMI_CODE_NO_AUTO_UPDATE", "KIMI_DISABLE_TELEMETRY", "LANG", "TERM")
CANARY_MCP = "kmcanary"
CANARY_HOOK_LOG = "hook_canary.log"
SNAPSHOT_FILES = ("config.toml", "region", "mcp.json")
NEEDLE_DIR = ".km_needle"
NEEDLE_SOCK = "km_ctl.sock"
NEEDLE_CRED = "needle.json"
LIB_DIRS = ("bin", "sbin", "lib", "lib64", "lib32", "libx32")
EMPTIED_PROC = ("/proc/keys", "/proc/key-users")
MAX_READ = 8 << 20  # bytes; a larger sandbox-written file is refused, never read
MAX_DIR_ENTRIES = 256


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
        if not stat.S_ISREG(os.fstat(src).st_mode):
            raise OSError(errno.EINVAL, "kimi binary source is not a regular file")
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


def sha_path_nofollow(path):
    """sha256 of a regular file opened O_NOFOLLOW (R2-11: the source hash is taken the same way the seal reads it)."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise OSError(errno.EINVAL, "not a regular file")
        return _sha_fd(fd)[0]
    finally:
        os.close(fd)


def open_verified(binary):
    """A fresh read-only fd on the sealed memfd (offset 0) and the sha256 of the bytes behind it."""
    fd = os.open(f"/proc/self/fd/{binary.fd}", os.O_RDONLY | os.O_CLOEXEC)
    try:
        return fd, _sha_fd(fd)[0]
    except BaseException:
        os.close(fd)
        raise


# ------------------------------------------------------------------ seccomp (R2-05)
AUDIT_ARCH_X86_64 = 0xC000003E
X32_SYSCALL_BIT = 0x40000000
DENIED_SYSCALLS = {"add_key": 248, "request_key": 249, "keyctl": 250}  # x86_64 numbers
SECCOMP_RET_ALLOW, SECCOMP_RET_ERRNO, SECCOMP_RET_KILL_PROCESS = 0x7FFF0000, 0x00050000, 0x80000000


def seccomp_program():
    """Classic BPF for bwrap --seccomp: kill on a non-x86_64 arch, EPERM on the x32 ABI and on the keyring
    syscalls, allow everything else. Fails closed (ValueError) on any other host architecture."""
    if platform.machine() != "x86_64":
        raise ValueError(f"seccomp filter is defined for x86_64 only, host is {platform.machine()}")
    ins = lambda code, jt, jf, k: struct.pack("<HBBI", code, jt, jf, k)  # noqa: E731
    ld, jeq, jge, ret = 0x20, 0x15, 0x35, 0x06
    nrs = sorted(DENIED_SYSCALLS.values())
    prog = [ins(ld, 0, 0, 4), ins(jeq, 0, 4 + len(nrs), AUDIT_ARCH_X86_64), ins(ld, 0, 0, 0),
            ins(jge, 1 + len(nrs), 0, X32_SYSCALL_BIT)]
    for i, nr in enumerate(nrs):
        prog.append(ins(jeq, len(nrs) - i, 0, nr))
    prog += [ins(ret, 0, 0, SECCOMP_RET_ALLOW), ins(ret, 0, 0, SECCOMP_RET_ERRNO | errno.EPERM),
             ins(ret, 0, 0, SECCOMP_RET_KILL_PROCESS)]
    return b"".join(prog)


def _memfd_with(data, name):
    fd = os.memfd_create(name, os.MFD_CLOEXEC)
    try:
        if data:
            os.write(fd, data)
        os.lseek(fd, 0, os.SEEK_SET)
        return fd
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


def bwrap_argv(plan, args, command=None, *, bin_fd, seccomp_fd, empty_fds):
    _check(plan)
    if len(empty_fds) != len(EMPTIED_PROC):
        raise ValueError("one empty fd per emptied /proc file")
    a = ["bwrap"]
    for p in ROOT_RO_BINDS:
        a += ["--ro-bind", p, p]
    for target, link in ROOT_SYMLINKS:
        a += ["--symlink", target, link]
    a += ["--dev", "/dev", "--proc", "/proc"]
    for fd, dest in zip(empty_fds, EMPTIED_PROC):
        a += ["--ro-bind-data", str(fd), dest]
    a += ["--tmpfs", "/tmp", "--bind", plan.fixture_home, plan.account_home,
          "--perms", "0555", "--file", str(bin_fd), BIN_VIEW]
    a.append("--unshare-net")
    a += ["--unshare-pid", "--unshare-ipc", "--unshare-uts", "--hostname", SANDBOX_HOSTNAME, "--unshare-cgroup-try",
          "--unshare-user", "--disable-userns", "--die-with-parent", "--new-session", "--clearenv"]
    for k, v in child_env(plan.account_home).items():
        a += ["--setenv", k, v]
    a += ["--seccomp", str(seccomp_fd)]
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
    extra = []
    try:
        if sha != plan.binary.sha256:
            return Captured(None, "", "binary_sha_mismatch")
        try:
            extra.append(_memfd_with(seccomp_program(), "km_seccomp"))
            extra += [_memfd_with(b"", "km_empty") for _ in EMPTIED_PROC]
        except (OSError, ValueError) as e:
            return Captured(None, "", f"hardening_unavailable:{type(e).__name__}")
        argv = bwrap_argv(plan, args, command, bin_fd=fd, seccomp_fd=extra[0], empty_fds=tuple(extra[1:]))
        try:
            r = runner(argv, input=stdin if stdin is not None else "", capture_output=True, text=True,
                       timeout=timeout_s, check=False, env={"PATH": HOST_PATH}, pass_fds=(fd, *extra))
        except subprocess.TimeoutExpired:
            return Captured(None, "", "timeout", True)
        except OSError as e:
            return Captured(None, "", type(e).__name__)
        return Captured(r.returncode, r.stdout, r.stderr)
    finally:
        os.close(fd)
        for x in extra:
            os.close(x)


# ------------------------------------------------------------------ sandbox probe (control-needled)
_PROBE = ('printf "IFACES=%s\\n" "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " " | sort | tr "\\n" ,)"; '
          'printf "ENV=%s\\n" "$(env | cut -d= -f1 | sort | tr "\\n" ,)"; '
          'printf "SOCKS=%s\\n" "$(find / -path /proc -prune -o -type s -print 2>/dev/null | sort | tr "\\n" ,)"; '
          'printf "CREDS=%s\\n" "$(find / -path /proc -prune -o -path "*/credentials/*" -print 2>/dev/null | sort | tr "\\n" ,)"; '
          'printf "MOUNTS=%s\\n" "$(cut -d" " -f5 /proc/self/mountinfo | sort -u | tr "\\n" ,)"; '
          'printf "PIDS=%s\\n" "$(ls /proc | grep -c "^[0-9]")"; '
          'printf "SID=%s\\n" "$(cut -d" " -f6 /proc/self/stat)"')

# Side-channel stage (R2-05), run by the trusted /usr/bin/python3 in the same sandbox. Each line is a needle.
PY_PROBE = r'''
import ctypes, errno, os, socket
L = ctypes.CDLL(None, use_errno=True)
def en(v):
    return "OK" if v >= 0 else errno.errorcode.get(ctypes.get_errno(), "E?")
print("HOST=" + socket.gethostname())
print("GETPID=" + ("OK" if L.syscall(39) > 0 else "E"))
print("KEYCTL=" + en(L.syscall(250, 0, -3, 0)))
print("ADDKEY=" + en(L.syscall(248, b"user", b"km_needle", b"x", 1, -1)))
try:
    os.unshare(os.CLONE_NEWUSER)
    print("USERNS=created")
except OSError as e:
    print("USERNS=" + errno.errorcode.get(e.errno, "E?"))
print("CGROUP=" + open("/proc/self/cgroup").read().strip().replace("\n", ";"))
for n in ("keys", "key-users"):
    try:
        print("PROC_" + n.upper().replace("-", "_") + "=" + str(len(open("/proc/" + n).read())))
    except OSError as e:
        print("PROC_" + n.upper().replace("-", "_") + "=" + errno.errorcode.get(e.errno, "E?"))
try:
    print("ABSTRACT_UNIX=" + str(sum(1 for l in open("/proc/net/unix").read().splitlines()[1:] if " @" in l)))
except OSError as e:
    print("ABSTRACT_UNIX=" + errno.errorcode.get(e.errno, "E?"))
'''
PY_PROBE_MARK = "km_sidechannel_probe"
USERNS_DENIED = ("ENOSPC", "EPERM")  # D-1: only the errnos --disable-userns produces count as denied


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


def _kv(out):
    return dict(l.split("=", 1) for l in (out or "").splitlines() if "=" in l)


def _mount_allowed(m, acct):
    if m in ("/", "/tmp", acct):
        return True
    return any(m == p or m.startswith(p + "/") for p in ("/dev", "/proc") + ROOT_RO_BINDS)


def side_channel_verdict(kv):
    """Each side-channel needle on its own (R2-05). Returns {name: bool}."""
    return {
        "uts_hostname": kv.get("HOST") == SANDBOX_HOSTNAME,
        "syscall_path_control": kv.get("GETPID") == "OK",  # positive control: the syscall instrument works
        "keyring_keyctl_denied": kv.get("KEYCTL") == "EPERM",
        "keyring_add_key_denied": kv.get("ADDKEY") == "EPERM",
        "nested_userns_denied": kv.get("USERNS") in USERNS_DENIED,
        "cgroup_ns_private": kv.get("CGROUP") == "0::/",
        "proc_keys_empty": kv.get("PROC_KEYS") == "0" and kv.get("PROC_KEY_USERS") == "0",
        "abstract_unix_none": kv.get("ABSTRACT_UNIX") == "0",
    }


def sandbox_probe(plan, runner=subprocess.run):
    """Control-needled check of the sandbox itself, in exactly the plan's sandbox, before any kimi call.
    Stage 1 (/bin/sh): no network but lo; env equals the allowlist; the ONLY pathname socket and the ONLY
    credentials/ path are the planted needles (and both are seen); every mount point is one the plan made; a private
    pid namespace and a new session. Stage 2 (/usr/bin/python3 -I): hostname, keyring, nested user namespace,
    cgroup namespace, emptied /proc/keys, no abstract Unix sockets (R2-05)."""
    prepare_fixture(plan)
    plant_needles(plan.fixture_home)
    cap = run(plan, [], runner=runner, command=["/bin/sh", "-c", _PROBE], timeout_s=120)
    kv = _kv(cap.out)
    cap2 = run(plan, [], runner=runner, command=["/usr/bin/python3", "-I", "-c", PY_PROBE, PY_PROBE_MARK], timeout_s=120)
    kv2 = _kv(cap2.out)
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
    side = side_channel_verdict(kv2)
    ok = cap.rc == 0 and ifaces == ["lo"] and env == set(ALLOW_ENV) and kv.get("CRED") == "0"
    ok = ok and needles_seen and sockets_ok and mounts_ok and pid_ns_ok and session_ok
    ok = ok and cap2.rc == 0 and all(side.values())
    return {"ok": ok, "rc": cap.rc, "rc_side_channels": cap2.rc, "interfaces": ifaces, "env_names": sorted(env),
            "credentials_visible": kv.get("CRED"), "sockets": socks, "credential_paths": creds, "mounts": mounts,
            "pids": kv.get("PIDS"), "sid": kv.get("SID"), "needles_seen": needles_seen, "side_channels": side,
            "residuals": RESIDUALS,
            "err": (cap.err or "")[:300]}


# F-C (round 3) / F4-C (round 4): what the sandbox still lets kimi read, stated, not claimed safe. Each entry names
# its decision owner. The only path from a read to the host is the evidence the harness writes; every value kimi can
# influence there is a closed-set value (oracles.evidence_violations, F-B), so nothing is copied out VERBATIM. That
# is not "nothing leaves": WHICH closed value kimi produces is itself a channel (closed_value_channel below).
RESIDUALS = {
    "time_namespace": "shared (bwrap 0.11.1 has no time-namespace option): uptime and the monotonic/boot clocks are "
                      "the host's. Decision owner: operator (accept, or require a bwrap with --unshare-time).",
    "host_identifiers": "readable inside the sandbox and equal to the host's (the /etc and /proc binds): "
                        "/etc/hostname, /etc/machine-id, /proc/sys/kernel/random/boot_id, uptime, the root field of "
                        "/proc/self/mountinfo, the ssh host public keys /etc/ssh/ssh_host_ed25519_key.pub, "
                        "/etc/ssh/ssh_host_rsa_key.pub and /etc/ssh/ssh_host_ecdsa_key.pub (stable cryptographic host "
                        "identities), /etc/hosts, /etc/fstab and /proc/cmdline (on typical hosts these carry disk and "
                        "root-filesystem UUIDs; UNCONFIRMED for this host, contents not read), and /proc/self/cgroup "
                        "(per process; its path can name the user session). This list is what review round 4 measured; "
                        "it is not claimed complete. Not copied verbatim into evidence (closed-set values only); see "
                        "closed_value_channel. Decision owner: operator (accept, or require /etc reduced to the files "
                        "kimi needs and these masked before a live run).",
    "etc_passwd_names": "readable (the /etc bind); account names are not copied verbatim into evidence (closed-set "
                        "values only; see closed_value_channel). Decision owner: operator.",
    "closed_value_channel": "closed values still carry information through which value kimi chooses: measured lower "
                            "bound 3.46 bits per run for K8 alone (review round 4: 11 distinct schema-clean merged "
                            "records over N = 3 from five output shapes); with K1, K2, K6 and K7 also choosable, about "
                            "15 bits per run across checks (estimate, not measured), so a 128-bit identifier such as "
                            "/etc/machine-id would take on the order of ten runs to leave through the evidence. "
                            "Decision owner: operator (accept, or require the identifiers above masked before any run "
                            "whose evidence is published).",
}


# ------------------------------------------------------------------ in-sandbox resolution (R2-04)
_RESOLVE = r'''i=0
for t in "$@"; do
  case "$t" in
    /*) if [ -e "$t" ]; then r=lit; else r=no; fi ;;
    "~/"*|'$HOME/'*|'${HOME}/'*)
      case "$t" in "~/"*) e="$HOME/${t#??}";; '$HOME/'*) e="$HOME/${t#??????}";; *) e="$HOME/${t#????????}";; esac
      if [ -e "$e" ]; then r=exp; else r=no; fi ;;
    */*|*=*) r=rel ;;
    -*) if [ "$i" = 0 ]; then r=no; else r=flag; fi ;;
    *) if [ "$i" = 0 ]; then
         p=$(command -v -- "$t" 2>/dev/null) || p=
         case "$p" in /*) if [ -x "$p" ]; then r=lit; else r=no; fi ;; *) r=no ;; esac
       else r=bare; fi ;;
  esac
  echo "R$i=$r"; i=$((i+1))
done'''
RESOLVE_MARK = "km_resolve"
RESOLUTION_CLASSES = ("lit", "flag", "bare", "exp", "no", "rel")


def resolve_in_sandbox(plan, tokens, runner=subprocess.run):
    """Decide, INSIDE the same sandbox kimi runs in, whether a server command and its path arguments resolve.
    Classes: lit (an absolute token that exists there, first or not, executability NOT checked; or a slashless first
    token that `command -v` finds as an absolute executable on the child PATH; a shell builtin is not), flag (an argument starting with '-'), bare (any other argument without a '/': it may name a module or a
    file kimi resolves later, so it is NOT counted as resolved, F-A), exp (exists only after a ~/ or $HOME
    expansion), no (does not exist there), rel (relative or key=value path: not decidable).
    Returns the class list, or None when the instrument itself failed. Never enumerates hidden host roots."""
    if not tokens:
        return []
    cap = run(plan, [], runner=runner, command=["/bin/sh", "-c", _RESOLVE, RESOLVE_MARK, *tokens], timeout_s=60)
    kv = _kv(cap.out)
    out = [kv.get(f"R{i}") for i in range(len(tokens))]
    if cap.rc != 0 or any(c not in RESOLUTION_CLASSES for c in out):
        return None
    return out


# ------------------------------------------------------------------ host-side reads of sandbox-written files (R2-01)
class Unsafe(Exception):
    """A sandbox-written path is a symlink, a non-regular file, oversized, or otherwise refused."""


_DIR = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC


def _parts(rel):
    parts = rel.split("/")
    if not rel or rel.startswith("/") or any(p in ("", ".", "..") for p in parts):
        raise ValueError(f"not a plain relative path: {rel!r}")
    return parts


def _classify_failure(dfd, name, e):
    """Every failure to open a sandbox-written path is a refusal (F-D): never a raw OSError the caller may miss."""
    try:
        st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
    except OSError:
        return Unsafe(f"unreadable:{name}")
    if stat.S_ISLNK(st.st_mode):
        return Unsafe(f"symlink:{name}")
    if e.errno in (errno.ENOTDIR, errno.ELOOP):
        return Unsafe(f"not_a_directory_or_file:{name}")
    if not (stat.S_ISDIR(st.st_mode) or stat.S_ISREG(st.st_mode)):
        return Unsafe(f"not_a_regular_file:{name}")
    return Unsafe(f"unreadable:{name}")


def _refusing(fn):
    """Map any OSError a sandbox-written tree raises (EACCES on a mode-000 directory, EIO, ...) to Unsafe (F-D)."""
    def wrapped(root, *a, **k):
        try:
            return fn(root, *a, **k)
        except OSError as e:
            raise Unsafe(f"unreadable:{errno.errorcode.get(e.errno, 'EUNKNOWN')}") from None
    wrapped.__name__, wrapped.__doc__ = fn.__name__, fn.__doc__
    return wrapped


def _open_dir(root, parts):
    """fd of the directory root/parts..., every component opened O_NOFOLLOW|O_DIRECTORY relative to its parent.
    None when a component is absent."""
    dfd = os.open(root, _DIR)
    try:
        for p in parts:
            try:
                nd = os.open(p, _DIR, dir_fd=dfd)
            except FileNotFoundError:
                os.close(dfd)
                return None
            except OSError as e:
                raise _classify_failure(dfd, p, e) from None
            os.close(dfd)
            dfd = nd
        return dfd
    except BaseException:
        if dfd >= 0:
            try:
                os.close(dfd)
            except OSError:
                pass
        raise


@_refusing
def read_beneath(root, rel, limit=MAX_READ):
    """Text of root/rel, or None when absent. Equivalent to openat2(RESOLVE_BENEATH|RESOLVE_NO_SYMLINKS): every
    component is opened relative to its parent with O_NOFOLLOW, so no symlink anywhere on the path is followed.
    Raises Unsafe on a symlink, a non-regular file (fifo, socket, device) or a file larger than `limit`."""
    parts = _parts(rel)
    dfd = _open_dir(root, parts[:-1])
    if dfd is None:
        return None
    try:
        try:
            fd = os.open(parts[-1], os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)
        except FileNotFoundError:
            return None
        except OSError as e:
            raise _classify_failure(dfd, parts[-1], e) from None
    finally:
        os.close(dfd)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise Unsafe(f"not_a_regular_file:{parts[-1]}")
        if st.st_size > limit:
            raise Unsafe(f"oversized:{parts[-1]}")
        chunks, n = [], 0
        while True:
            b = os.read(fd, 1 << 16)
            if not b:
                break
            n += len(b)
            if n > limit:
                raise Unsafe(f"oversized:{parts[-1]}")
            chunks.append(b)
        return b"".join(chunks).decode("utf-8", errors="replace")
    finally:
        os.close(fd)


@_refusing
def _subdirs(root, parts):
    """Names of the real (non-symlink) subdirectories of root/parts; Unsafe on any symlink entry."""
    dfd = _open_dir(root, parts)
    if dfd is None:
        return []
    try:
        names = []
        with os.scandir(dfd) as it:
            for n, e in enumerate(it):
                if n >= MAX_DIR_ENTRIES:
                    raise Unsafe("too_many_entries:" + "/".join(parts))
                if e.is_symlink():
                    raise Unsafe(f"symlink:{e.name}")
                if e.is_dir(follow_symlinks=False):
                    names.append(e.name)
        return sorted(names)
    finally:
        os.close(dfd)


def walk_wires(fixture_home, kimi_rel=".kimi-code"):
    """[(relpath under KIMI_CODE_HOME, metadata created_at)] for every sessions/*/*/agents/main/wire.jsonl, read
    without following any symlink (R2-01). Raises Unsafe on any symlink along those paths."""
    base = _parts(kimi_rel) + ["sessions"]
    out = []
    for wd in _subdirs(fixture_home, base):
        for sess in _subdirs(fixture_home, base + [wd]):
            rel = f"sessions/{wd}/{sess}/agents/main/wire.jsonl"
            text = read_beneath(fixture_home, f"{kimi_rel}/{rel}")
            if text is None:
                continue
            created = None
            try:
                first = json.loads(text.splitlines()[0])
                if isinstance(first, dict) and first.get("type") == "metadata":
                    created = first.get("created_at")
            except (ValueError, IndexError):
                pass
            out.append((rel, created))
    return out


# ------------------------------------------------------------------ allowlist snapshot (R2-02)
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}")
_URL = r"https://[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?(/[A-Za-z0-9._~-]{1,64}){0,8}/?"
_PATHLIKE = r"(/|~/|\$HOME/|\$\{HOME\}/)?[A-Za-z0-9._+-]{1,64}(/[A-Za-z0-9._+-]{1,64}){0,15}"
CMD = re.compile(_PATHLIKE)
ARG_PATH = re.compile(r"(/|~/|\$HOME/|\$\{HOME\}/)[A-Za-z0-9._+-]{1,64}(/[A-Za-z0-9._+-]{1,64}){0,15}")
ARG_FLAG = re.compile(r"-{1,2}[A-Za-z0-9][A-Za-z0-9_-]{0,47}")
ARG_WORD = re.compile(r"[a-z][a-z0-9_.-]{0,31}")
HEXRUN = re.compile(r"[0-9a-f]{12,}")
SECRETISH_FLAG = re.compile(r"key|token|secret|pass|auth|cred|cookie|bearer", re.I)
SECRET_PREFIXED = re.compile(r"eyJ[A-Za-z0-9_-]{8,}|sk-[A-Za-z0-9_-]{8,}|gh[pousr]_[A-Za-z0-9]{8,}|github_pat_|"
                             r"AIza[A-Za-z0-9_-]{8,}|xox[abprs]-|[Bb]earer")


def secretish(v):
    """A token the allowlist never keeps, whatever field it is in: a known secret prefix, a 12+ hex run, or a
    20+ character segment mixing letters and digits (a likely random key)."""
    if SECRET_PREFIXED.search(v) or HEXRUN.search(v.lower()):
        return True
    return any(len(seg) >= 20 and re.search(r"[0-9]", seg) and re.search(r"[A-Za-z]", seg)
               for seg in re.split(r"[/.:=@]", v))

# Typed schema: dict = table (keys listed; "*" = any other key matching "*key" (default NAME) that is not
# secretish()); leaves: ("re", pattern), ("set", values), ("name", exact pattern: kept although secretish()),
# ("int", lo, hi), ("bool",), ("list", item pattern).
_MODEL_ID = r"[A-Za-z0-9][A-Za-z0-9_./:-]{0,95}"
CONFIG_SCHEMA = {
    "default_model": ("re", _MODEL_ID),
    "providers": {"managed:kimi-code": {
        "type": ("set", frozenset({"kimi"})),
        "base_url": ("re", _URL),
        # "name": a credential-file NAME, not a secret. Shape read from the kimi 2.9.1 bundle (KIMI_CODE_OAUTH_KEY =
        # "oauth/kimi-code"; KIMI_CODE_SCOPED_OAUTH_KEY_PREFIX + sha256(host, baseUrl)[:16]); its hex digest is why
        # secretish() must not veto it (round 3: the veto dropped the key and kimi rejected the whole config).
        "oauth": {"key": ("name", r"oauth/kimi-code(?:-env-[0-9a-f]{16})?"),
                  "oauth_host": ("set", frozenset({"https://auth.kimi.ai", "https://auth.kimi.com"})),
                  "storage": ("set", frozenset({"file", "keyring"}))}}},
    "mcp_servers": {"*": {}},  # names only: kimi doctor reports the key as ignored (K7 dead-key proof)
    # [models."<alias>"]: kimi refuses a run whose default_model names no entry here ("Model ... is not configured
    # in config.toml"; round 3 real-kimi run). Fields from the kimi 2.9.1 bundle's ModelAliasBaseSchema.
    "models": {"*key": _MODEL_ID, "*": {
        "provider": ("re", r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}"),
        "model": ("re", _MODEL_ID),
        "max_context_size": ("int", 1, 100_000_000),
        "max_input_size": ("int", 1, 100_000_000),
        "max_output_size": ("int", 1, 100_000_000),
        "capabilities": ("list", r"[a-z][a-z0-9_-]{0,31}"),
        "display_name": ("re", r"[A-Za-z0-9][A-Za-z0-9 _.()/:-]{0,63}"),
        "reasoning_key": ("re", r"[a-z][a-z0-9_]{0,31}"),
        "protocol": ("set", frozenset({"anthropic", "openai", "openai_responses"})),
        "adaptive_thinking": ("bool",),
        "support_efforts": ("list", r"[a-z][a-z0-9_-]{0,31}"),
        "default_effort": ("re", r"[a-z][a-z0-9_-]{0,31}"),
        "off_effort": ("re", r"[a-z][a-z0-9_-]{0,31}"),
    }},
}


def _name_paths(schema, path=()):
    for k, v in schema.items():
        if isinstance(v, dict):
            yield from _name_paths(v, path + (k,))
        elif isinstance(v, tuple) and v[0] == "name":
            yield path + (k,), v[1]


NAME_LEAVES = dict(_name_paths(CONFIG_SCHEMA))  # path -> exact pattern; the only leaves kept despite secretish()


class _Filter:
    def __init__(self):
        self.dropped = 0

    def leaf(self, v, spec):
        kind, x = spec[0], (spec[1] if len(spec) > 1 else None)
        if kind == "bool":
            return isinstance(v, bool)
        if kind == "int":
            return isinstance(v, int) and not isinstance(v, bool) and x <= v <= spec[2]
        if kind == "list":
            return (isinstance(v, list) and len(v) <= 32 and all(isinstance(e, str) and re.fullmatch(x, e)
                                                                    and not secretish(e) for e in v))
        if kind == "set":
            return isinstance(v, str) and v in x
        if kind == "name":
            return isinstance(v, str) and re.fullmatch(x, v) is not None
        return isinstance(v, str) and re.fullmatch(x, v) is not None and not secretish(v)

    def table(self, src, schema):
        out = {}
        for k, v in src.items():
            if not isinstance(k, str):
                self.dropped += 1
                continue
            spec = schema.get(k) if k not in ("*", "*key") else None
            if spec is None and "*" in schema and re.fullmatch(schema.get("*key", NAME.pattern), k) and not secretish(k):
                spec = schema["*"]
            if spec is None:
                self.dropped += 1
                continue
            if isinstance(spec, dict):
                if isinstance(v, dict):
                    out[k] = self.table(v, spec)
                else:
                    self.dropped += 1
            elif self.leaf(v, spec):
                out[k] = v
            else:
                self.dropped += 1
        return out


def mcp_server_spec(spec):
    """(copied spec, status) for one mcp.json server. status: 'complete' (every field copied unchanged), 'reduced'
    (some field or argument dropped: kimi sees a different server), 'dropped' (not copied at all)."""
    if not isinstance(spec, dict):
        return None, "dropped"
    cmd = spec.get("command")
    if not (isinstance(cmd, str) and CMD.fullmatch(cmd) and ".." not in cmd.split("/") and not secretish(cmd)):
        return None, "dropped"
    out, reduced = {"command": cmd}, False
    for k in spec:
        if k not in ("command", "args", "type"):
            reduced = True
    if "type" in spec:
        if spec["type"] == "stdio":
            out["type"] = "stdio"
        else:
            return None, "dropped"
    args = spec.get("args", [])
    if not isinstance(args, list):
        return None, "dropped"
    kept = []
    for i, a in enumerate(args):
        if not isinstance(a, str):
            reduced = True
            continue
        if i > 0 and isinstance(args[i - 1], str) and ARG_FLAG.fullmatch(args[i - 1]) and SECRETISH_FLAG.search(args[i - 1]):
            return None, "dropped"  # a value after a secret-named flag: never copied, the server is not copied at all
        if secretish(a):
            reduced = True
        elif ARG_FLAG.fullmatch(a) or (ARG_PATH.fullmatch(a) and ".." not in a.split("/")) or ARG_WORD.fullmatch(a):
            kept.append(a)
        else:
            reduced = True
    if "args" in spec:
        out["args"] = kept
    return out, ("reduced" if reduced else "complete")


def mcp_filter(src):
    """(copied mcp.json document, {server name: status}, dropped count)."""
    if not isinstance(src, dict) or not isinstance(src.get("mcpServers"), dict):
        return {}, {}, 1
    servers, status, dropped = {}, {}, sum(1 for k in src if k != "mcpServers")
    for name, spec in src["mcpServers"].items():
        if not (isinstance(name, str) and NAME.fullmatch(name)):
            dropped += 1
            continue
        out, st = mcp_server_spec(spec)
        status[name] = st
        if out is not None:
            servers[name] = out
        else:
            dropped += 1
    return {"mcpServers": servers}, status, dropped


# Second line only (the allowlist above is the guarantee): which SOURCE strings are secret-bearing.
SECRET_KEY_ANY = re.compile(r"api.?key|apikey|(^|[^a-z])key$|token|secret|passw|passphrase|(^|[^o])auth|private.?key|"
                            r"credential|cookie|bearer|session", re.I)
_USERINFO = re.compile(r"://([^/@\s]+)@")
_QUERYVAL = re.compile(r"[?&][^=&#\s]+=([^&#\s]+)")
_INLINE = (re.compile(r"(?:^|\s)--?[A-Za-z_-]*(?:key|token|secret|pass|auth)[A-Za-z_-]*[= ](\S+)", re.I),
           re.compile(r"[A-Za-z_]*(?:KEY|TOKEN|SECRET|PASS)[A-Za-z_]*=(\S+)"))


def kept_leaves(o, path=()):
    """(path, string) for every key and string value of a parsed document; list items share the list's path."""
    if isinstance(o, dict):
        for k, v in o.items():
            if isinstance(k, str):
                yield path + ("<key>",), k
                yield from kept_leaves(v, path + (k,))
    elif isinstance(o, list):
        for x in o:
            yield from kept_leaves(x, path)
    elif isinstance(o, str):
        yield path, o


def secret_candidates(o, path=(), secret=False):
    """(path, string) of a PARSED source document that may carry a secret: values under a secret-named key (at any
    depth, including inside env/headers tables), the value after a secret-named flag, URL userinfo and query values,
    inline KEY=value / --token value, and any secretish() string."""
    if isinstance(o, dict):
        for k, v in o.items():
            ks = k if isinstance(k, str) else ""
            yield from secret_candidates(v, path + (ks,), secret or bool(SECRET_KEY_ANY.search(ks)))
    elif isinstance(o, list):
        for i, x in enumerate(o):
            prev = o[i - 1] if i else None
            after_flag = isinstance(prev, str) and prev.startswith("-") and bool(SECRET_KEY_ANY.search(prev))
            yield from secret_candidates(x, path, secret or after_flag)
    elif isinstance(o, str):
        if secret or secretish(o):
            yield path, o
        for rx in (_USERINFO, _QUERYVAL) + _INLINE:
            yield from ((path, m.group(1)) for m in rx.finditer(o))
    elif isinstance(o, (int, float)) and not isinstance(o, bool) and secret:
        yield path, str(o)


def leak_check(sources, outputs, min_len=8):
    """Secret-bearing source strings that survive in the output. A candidate survives when it appears inside a
    DIFFERENT kept string, or is kept whole at a path other than its own, or is kept whole while secretish(). The
    one legal whole match is an allowlisted leaf kept at its own path (e.g. providers...oauth.key, the credential
    file NAME). Compares PARSED values, so quotes, backslashes and non-ASCII never hide a survivor (R2-02)."""
    kept = set()
    for o in outputs:
        kept.update(kept_leaves(o))
    kept_vals = {v for _, v in kept}
    out = set()
    for src in sources:
        for path, c in secret_candidates(src):
            if len(c) < min_len:
                continue
            whole_elsewhere = any(v == c and kp != path for kp, v in kept)
            inside = any(c in v and c != v for v in kept_vals)
            own_name = path in NAME_LEAVES and re.fullmatch(NAME_LEAVES[path], c) is not None
            if inside or whole_elsewhere or (c in kept_vals and secretish(c) and not own_name):
                out.add(c)
    return sorted(out)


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
    """Copy only allowlisted configuration into the fixture (R2-02): a typed schema for config.toml, command/args/type
    for each mcp.json server, a bare word for region. Everything else is dropped; credentials are never copied. A
    file that cannot be parsed is not copied. After writing, the files are re-parsed and must equal what was
    filtered, and no dropped source string may survive inside a kept one (leak_check)."""
    src, dst = pathlib.Path(src), pathlib.Path(dst)
    dst.mkdir(parents=True, exist_ok=True)
    copied, skipped, dropped, mcp_status = [], [], 0, {}
    sources, outputs, written = [], [], {}
    for name in SNAPSHOT_FILES:
        p = src / name
        if not p.is_file():
            continue
        try:
            text = p.read_text()
            if name == "config.toml":
                doc = tomllib.loads(text)
                f = _Filter()
                out_doc = f.table(doc, CONFIG_SCHEMA)
                dropped += f.dropped
                out = toml_dumps(out_doc)
            elif name == "mcp.json":
                doc = json.loads(text)
                out_doc, mcp_status, n = mcp_filter(doc)
                dropped += n
                out = json.dumps(out_doc)
            else:  # region: a bare marker word only
                if not re.fullmatch(r"[A-Za-z-]{1,32}\s*", text):
                    raise ValueError("region marker is not a bare word")
                doc, out_doc, out = text, text.strip(), text
        except (ValueError, UnicodeDecodeError, tomllib.TOMLDecodeError):
            skipped.append(name)
            continue
        sources.append(doc)
        outputs.append(out_doc)
        written[name] = (out, out_doc)
        (dst / name).write_text(out)
        copied.append(name)
    reparsed_ok = True
    for name, (_, out_doc) in written.items():
        t = (dst / name).read_text()
        back = tomllib.loads(t) if name == "config.toml" else json.loads(t) if name == "mcp.json" else t.strip()
        reparsed_ok = reparsed_ok and back == out_doc
    leaks = leak_check(sources, outputs)
    if leaks or not reparsed_ok:
        for n in copied:
            (dst / n).unlink()
        raise ValueError("snapshot leak check failed: a dropped value is still present" if leaks
                         else "snapshot re-parse mismatch")
    mcp_doc = written["mcp.json"][1] if "mcp.json" in written else {"mcpServers": {}}
    return {"copied": copied, "dropped": dropped, "skipped_unparseable": skipped, "mcp_servers": mcp_status,
            "config_present": "config.toml" in copied, "mcp_doc": mcp_doc}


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


def remove_tree(path, under):
    """Delete a scratch tree only when it is strictly inside `under` (a mktemp root). rmtree must be the
    fd-based implementation that never follows a symlink the sandbox planted (R2-01 class: host-side deletes)."""
    p, u = os.path.realpath(path), os.path.realpath(under)
    if not u or u == "/" or not p.startswith(u + os.sep):
        raise ValueError("refusing to delete outside the scratch root")
    if not shutil.rmtree.avoids_symlink_attacks:
        raise ValueError("refusing to delete: this platform's rmtree may follow symlinks")
    _unlock_tree(p)
    shutil.rmtree(p)


def _unlock_tree(top):
    """F-D: give the owner rwx on every real directory of a sandbox-written tree before it is deleted, so a mode-000
    directory cannot make cleanup fail. Directories are opened O_PATH|O_NOFOLLOW and chmod-ed through their fd, so
    no symlink the sandbox planted is ever followed; only directories are touched."""
    stack = [None]
    root_fd = os.open(top, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        if not stat.S_ISDIR(os.fstat(root_fd).st_mode):
            return
        stack = [root_fd]
        root_fd = -1
        while stack:
            fd = stack.pop()
            try:
                os.chmod(f"/proc/self/fd/{fd}", 0o700)
                dfd = os.open(f"/proc/self/fd/{fd}", os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
                try:
                    for name in os.listdir(dfd):
                        try:
                            cfd = os.open(name, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=dfd)
                        except OSError:
                            continue
                        if stat.S_ISDIR(os.fstat(cfd).st_mode):
                            stack.append(cfd)
                        else:
                            os.close(cfd)
                finally:
                    os.close(dfd)
            finally:
                os.close(fd)
    finally:
        if root_fd >= 0:
            os.close(root_fd)
        for fd in stack:
            if isinstance(fd, int) and fd >= 0:
                try:
                    os.close(fd)
                except OSError:
                    pass
