#!/usr/bin/env python3
"""d20_syscall_inventory.py - the path-syscall INVENTORY the D20 verifier's trace set is derived from (round 4, F-A).

Purpose: the verifier (scripts/testing/d20_verifier.py) may only judge what strace prints, and strace prints only the
  syscalls in its -e trace= set.  Round 3 found that set was chosen by hand (strace's %file class plus process calls)
  and missed the AF_UNIX socket syscalls (bind, connect, sendto, sendmsg, sendmmsg), which name a FILE SYSTEM path in
  their sockaddr.  This module re-derives the inventory from two independent sources and states, for EVERY syscall of
  the running kernel whose prototype carries a user string or a user socket address, which kind of argument it is:
  - the kernel's own syscall tables (arch/x86/include/generated/asm/syscalls_{64,32}.h with the uapi name maps
    unistd_{64,32}.h) and the prototypes in include/linux/syscalls.h and include/linux/compat.h;
  - strace's class tables, measured LIVE: a child installs a seccomp filter that makes every probed call fail with
    ENOSYS before the kernel runs it (ptrace reports the entry first, so strace prints the name and the decoded
    arguments) and calls every x86_64 and i386 syscall number, plus the i386 socketcall and ipc subcalls.
  CLASSIFY maps every candidate name (and the declared extras) to one kind:
    path      a FILE SYSTEM path argument the verifier resolves (d20_verifier.PATH_ARGS)
    sockaddr  a socket address that can carry an AF_UNIX path (d20_verifier.SOCKADDR_ARGS)
    indirect  a path reached through a structure or a ring the verifier cannot decode (d20_verifier.INDIRECT: success
              is BLIND unless the decoded form shows no path)
    out       a string the KERNEL writes (getcwd's buffer, readlink's buffer, a peer address): not a request
    data      bytes that are not a name (read/write buffers, socket options, message queues' payloads)
    name      a name in a namespace that is not the file system (keys, modules, hosts, mqueues, memfds, xattr names)
    noptr     no user string at all (an i386 entry the headers carry no prototype for, judged from the ABI)
  The tests (test_d20_verifier.py, "I*" rows) compare the sets in BOTH directions with control needles.
Usage (library): kernel_tables(), kernel_prototypes(), candidates(), strace_probe(expr) -> {name: {arg indexes}}
Usage (CLI): python3 -I scripts/testing/d20_syscall_inventory.py report      -> JSON on stdout, exit 0
             python3 -I scripts/testing/d20_syscall_inventory.py probe EXPR  -> JSON {name: [indexes]}
Inputs: the kernel headers of the running kernel (/usr/src/linux-headers-$(uname -r)), the strace binary on PATH.
Outputs: data structures; InventoryBlind when a source cannot be read (never an empty, "nothing to check" result).
Side-effects: strace_probe runs one child under strace in a scratch dir and deletes nothing it did not create.  The
  probed calls never execute (the seccomp filter returns ENOSYS on entry); uretprobe and uprobe are excluded because
  they are handled before seccomp (measured: SIGILL).
Dependencies: Python 3.10+, strace (>= 6.19 measured), kernel headers.  Linux x86_64 only.
Cross-references: scripts/testing/d20_verifier.py, scripts/testing/test_d20_verifier.py,
  docs/qa/claude_live/THREAT_BOUNDARY.md (rows I12..I14, R14..R18).
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


class InventoryBlind(RuntimeError):
    """A source of the inventory could not be read: the comparison cannot be made (never 'nothing to compare')."""


def headers_root(release: str | None = None) -> Path:
    rel = release or os.uname().release
    r = Path("/usr/src") / f"linux-headers-{rel}"
    if not (r / "arch/x86/include/generated/asm/syscalls_64.h").is_file():
        raise InventoryBlind(f"kernel headers for {rel} not found under {r}")
    return r


def _uapi(f: Path) -> dict[int, str]:
    return {int(m.group(2)): m.group(1)
            for m in re.finditer(r"^#define __NR_(\w+)\s+(\d+)\s*$", f.read_text(), re.M) if m.group(1) != "syscalls"}


def _entries(f: Path, compat: bool) -> dict[int, str]:
    out = {}
    for m in re.finditer(r"^__SYSCALL(?:_WITH_COMPAT)?\((\d+),\s*(\w+)(?:,\s*(\w+))?\)", f.read_text(), re.M):
        e = m.group(3) if (compat and m.group(3)) else m.group(2)
        if e != "sys_ni_syscall":
            out[int(m.group(1))] = e
    return out


def kernel_tables(root: Path | None = None) -> dict[str, dict[int, tuple[str, str]]]:
    """-> {"x86_64"|"i386": {nr: (name, entry point)}} for every implemented syscall (sys_ni_syscall skipped)."""
    root = root or headers_root()
    g = root / "arch/x86/include/generated"
    out = {}
    for arch, bits, compat in (("x86_64", "64", False), ("i386", "32", True)):
        u = _uapi(g / f"uapi/asm/unistd_{bits}.h")
        e = _entries(g / f"asm/syscalls_{bits}.h", compat)
        if len(u) < 300 or len(e) < 300:
            raise InventoryBlind(f"{arch} table too small (names {len(u)}, entries {len(e)}): not the kernel table")
        out[arch] = {nr: (u[nr], ent) for nr, ent in e.items() if nr in u}
        missing = sorted(set(e) - set(u))
        if missing:
            raise InventoryBlind(f"{arch}: entries without a uapi name: {missing[:10]}")
    return out


def kernel_prototypes(root: Path | None = None) -> dict[str, str]:
    root = root or headers_root()
    src = ""
    for f in ("include/linux/syscalls.h", "include/linux/compat.h", "arch/x86/include/asm/sys_ia32.h",
              "arch/x86/include/asm/syscalls.h", "arch/x86/include/asm/ia32.h"):
        p = root / f
        if p.exists():
            src += p.read_text()
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    protos: dict[str, str] = {}
    for m in re.finditer(r"asmlinkage\s+long\s+(\w+)\s*\(([^;]*?)\)\s*;", src, re.S):
        protos.setdefault(m.group(1), " ".join(m.group(2).split()))
    if "sys_openat" not in protos or "sys_bind" not in protos:
        raise InventoryBlind("prototype control needles sys_openat / sys_bind not found")
    return protos


# A prototype parameter that can carry a name the verifier must see: a user string, a socket address, a message
# header (whose msg_name is a socket address) or one of the two structures known to embed a path.
CARRIER_RE = re.compile(r"\bchar __user\b|\bsockaddr __user\b|msghdr __user|bpf_attr __user|perf_event_attr __user")


def candidates(tables=None, protos=None) -> dict[str, set[str]]:
    """-> {syscall name: {why}}: every name with a carrier parameter, or with NO prototype (fail closed: an entry
    the headers do not describe must be classified by hand)."""
    tables = tables or kernel_tables()
    protos = protos or kernel_prototypes()
    out: dict[str, set[str]] = {}
    for arch, t in tables.items():
        for _nr, (name, entry) in t.items():
            p = protos.get(entry)
            if p is None:
                out.setdefault(name, set()).add(f"{arch}:{entry}:no-prototype")
            elif CARRIER_RE.search(p):
                out.setdefault(name, set()).add(arch)
    return out


_P, _S, _I, _O, _D, _N, _Z = "path", "sockaddr", "indirect", "out", "data", "name", "noptr"
CLASSIFY: dict[str, tuple[str, str]] = {
    # ---- path: every one is a key of d20_verifier.PATH_ARGS
    **{n: (_P, "file system path argument") for n in (
        "access", "acct", "chdir", "chmod", "chown", "chown32", "chroot", "creat", "execve", "execveat", "faccessat",
        "faccessat2", "fanotify_mark", "fchmodat", "fchmodat2", "fchownat", "file_getattr", "file_setattr", "fspick",
        "fstatat64", "futimesat", "getxattr", "getxattrat", "inotify_add_watch", "lchown", "lchown32", "lgetxattr",
        "link", "linkat", "listxattr", "listxattrat", "llistxattr", "lremovexattr", "lsetxattr", "lstat", "lstat64",
        "mkdir", "mkdirat", "mknod", "mknodat", "mount", "mount_setattr", "move_mount", "name_to_handle_at",
        "newfstatat", "oldlstat", "oldstat", "open", "open_tree", "open_tree_attr", "openat", "openat2", "pivot_root",
        "quotactl", "readlink", "readlinkat", "removexattr", "removexattrat", "rename", "renameat", "renameat2",
        "rmdir", "setxattr", "setxattrat", "stat", "stat64", "statfs", "statfs64", "statx", "swapoff", "swapon",
        "symlink", "symlinkat", "truncate", "truncate64", "umount", "umount2", "unlink", "unlinkat", "uselib",
        "utime", "utimensat", "utimensat_time64", "utimes")},
    # ---- sockaddr: an AF_UNIX path (sun_path) is a file system name: d20_verifier.SOCKADDR_ARGS
    **{n: (_S, "socket address argument (AF_UNIX sun_path is a file system path)") for n in (
        "bind", "connect", "sendto", "sendmsg", "sendmmsg")},
    # ---- indirect: d20_verifier.INDIRECT
    "bpf": (_I, "BPF_OBJ_PIN / BPF_OBJ_GET carry a pathname inside bpf_attr"),
    "perf_event_open": (_I, "a uprobe / kprobe PMU takes a file path inside perf_event_attr (config1)"),
    "fsconfig": (_I, "FSCONFIG_SET_PATH / SET_PATH_EMPTY / SET_STRING carry a path or source as a value"),
    "io_uring_setup": (_I, "io_uring submits path operations through a shared ring strace does not decode"),
    "io_uring_enter": (_I, "io_uring submits path operations through a shared ring strace does not decode"),
    "io_uring_register": (_I, "io_uring registers files and buffers for ring operations"),
    # ---- out: strings the kernel writes back
    "getcwd": (_O, "the kernel writes the cwd into the buffer (judged as OUTPUT by the verifier)"),
    **{n: (_O, "peer or own socket address written by the kernel") for n in (
        "accept", "accept4", "getpeername", "getsockname", "recvfrom", "recvmsg", "recvmmsg", "recvmmsg_time64")},
    # ---- data
    **{n: (_D, "byte buffer, not a name") for n in (
        "read", "write", "pread64", "pwrite64", "preadv", "preadv2", "pwritev", "pwritev2", "getrandom", "syslog",
        "getsockopt", "setsockopt", "mincore", "shmat", "shmdt", "mq_timedsend", "mq_timedsend_time64",
        "mq_timedreceive", "mq_timedreceive_time64", "mmap")},
    # ---- name: names outside the file system namespace
    **{n: (_N, "name in a non file system namespace") for n in (
        "add_key", "request_key", "init_module", "finit_module", "delete_module", "kexec_file_load", "memfd_create",
        "mq_open", "mq_unlink", "sethostname", "setdomainname", "fsopen", "fgetxattr", "fsetxattr", "flistxattr",
        "fremovexattr")},
    # ---- noptr: i386 / arch entries the headers carry no prototype for, judged from their ABI
    **{n: (_Z, "no user string in the ABI (register or struct arguments only)") for n in (
        "arch_prctl", "clone", "fadvise64", "fadvise64_64", "fallocate", "fstat64", "ftruncate64", "get_thread_area",
        "set_thread_area", "getrlimit", "iopl", "modify_ldt", "readahead", "rt_sigreturn", "sigreturn",
        "sync_file_range")},
}
# Names CLASSIFY carries that the mechanical rule cannot find (their carrier is not a string parameter): declared.
DECLARED_EXTRAS = frozenset({"io_uring_setup", "io_uring_enter", "io_uring_register"})
# Excluded from the live probe: handled before seccomp (measured SIGILL), so the call would RUN.
PROBE_EXCLUDE = frozenset({"uretprobe", "uprobe"})

# ---- path-resolution STATE TRANSITIONS (round 5, R4-2; structural replacement after the round-5 review, F5-2): calls
#      that change how a LATER path string resolves (the cwd, the root, the mount table, a mount object, cwd sharing).
#      Derived mechanically as a LOWER BOUND from the kernel's own sources, never from name regexes:
#        - state_candidates: a clone / unshare / namespace flags parameter in the prototype, PLUS the mount API;
#        - mount_api_candidates: every syscall the uapi mount.h block comments name as `name()` (the header documents
#          the whole mount API there: sys_mount, open_tree, move_mount, fsopen, fspick, fsconfig, fsmount,
#          mount_setattr, statmount) and every syscall whose prototype takes a mount-API object (struct mount_attr,
#          struct mnt_id_req, an fs context fd `int fs_fd`).
#      Every candidate is then classified here; d20_verifier.STATE must equal the "transition" kind (test I4).
STATE_CLASSIFY: dict[str, tuple[str, str]] = {
    "chdir": ("transition", "moves the cwd (modelled)"),
    "fchdir": ("transition", "moves the cwd to an fd's dir (modelled through the -y decoration)"),
    "chroot": ("transition", "moves the root (BLIND outside the launcher)"),
    "pivot_root": ("transition", "moves the root and the old root (BLIND outside the launcher)"),
    "clone": ("transition", "CLONE_FS shares the cwd (modelled); flags outside the allowlist BLIND"),
    "clone3": ("transition", "as clone, flags inside clone_args"),
    "fork": ("transition", "a copy of the cwd (modelled)"),
    "vfork": ("transition", "a copy of the cwd (modelled)"),
    "unshare": ("transition", "CLONE_FS unshares the cwd (modelled); flags outside the allowlist BLIND"),
    "setns": ("transition", "a mount namespace moves the root and the cwd (BLIND unless one decoded safe ns)"),
    "mount": ("transition", "the mount table (BLIND outside the launcher)"),
    "umount": ("transition", "the mount table (BLIND outside the launcher)"),
    "umount2": ("transition", "the mount table (BLIND outside the launcher)"),
    "move_mount": ("transition", "attaches a mount (BLIND outside the launcher)"),
    "mount_setattr": ("transition", "changes mount attributes (BLIND outside the launcher)"),
    "fsmount": ("transition", "creates a mount object a later openat can resolve under (BLIND outside the launcher)"),
    "open_tree": ("transition", "OPEN_TREE_CLONE creates a detached mount a later *at call resolves under (BLIND)"),
    "open_tree_attr": ("transition", "as open_tree, and sets mount attributes (BLIND outside the launcher)"),
    "fsopen": ("transition", "creates a filesystem context that fsmount turns into a mount (BLIND outside the launcher)"),
    "fspick": ("transition", "opens a context to reconfigure an existing mount (BLIND outside the launcher)"),
    "fsconfig": ("transition", "configures or creates / reconfigures a superblock (BLIND outside the launcher)"),
    "statmount": ("query", "reads mount information, changes nothing"),
    "listmount": ("query", "reads mount information, changes nothing"),
}
STATE_TRANSITION = frozenset(n for n, (k, _w) in STATE_CLASSIFY.items() if k == "transition")
# classified transitions the mechanical rule cannot find, declared with the reason: fork and vfork have no parameter
# at all; clone's prototype is arch-specific and absent from the headers read here; chdir, fchdir, chroot and
# pivot_root change the cwd or the root and take only a path or an fd; umount and umount2 are documented in
# include/linux/fs.h, not in the uapi mount.h, and take only a path and flags.
STATE_DECLARED = frozenset({"fork", "vfork", "clone", "chdir", "fchdir", "chroot", "pivot_root", "umount", "umount2"})
STATE_PROTO_RE = re.compile(r"\b(clone_flags|unshare_flags|nstype)\b|clone_args __user")
MOUNT_API_PROTO_RE = re.compile(r"mount_attr __user|mnt_id_req __user|\bint fs_fd\b")
MOUNT_API_DOC = "include/uapi/linux/mount.h"
# F-5 (structural round 2): a second, NAME-based lower bound.  The declared list above is hand-kept; a future syscall
# that changes the cwd, the root or the mount table but takes no flags / mount-API object would slip past the
# prototype rule.  Every real syscall whose name carries one of these words becomes a candidate, so I4 fails until it
# is classified.  Deliberately not named STATE_NAME_RE (I4 asserts the old name-only rule is gone): this hint ADDS
# candidates, it never removes or classifies one.
STATE_NAME_HINT_RE = re.compile(r"mount|chdir|chroot|pivot_root")


def mount_api_candidates(root: Path | None = None, protos=None, tables=None) -> set[str]:
    """-> the syscalls of the mount API: named `name()` in a block-comment line of the uapi mount.h (a `* ...` line,
    not an inline comment on a #define - that is where execve() appears), plus every syscall whose prototype takes a
    mount-API object.  Only names of real syscalls (in the kernel tables) are kept; sys_mount is the syscall mount."""
    root = root or headers_root()
    tables = tables or kernel_tables(root)
    protos = protos or kernel_prototypes(root)
    real = {name for t in tables.values() for (name, _e) in t.values()}
    try:
        doc = (root / MOUNT_API_DOC).read_text()
    except OSError as e:
        raise InventoryBlind(f"{MOUNT_API_DOC} not readable: {e}") from e
    out: set[str] = set()
    for line in doc.splitlines():
        if re.match(r"\s*\*(?!/)", line):
            for m in re.finditer(r"\b(\w+)\(\)", line):
                n = m.group(1)
                n = n[4:] if n.startswith("sys_") else n
                if n in real:
                    out.add(n)
    for t in tables.values():
        for (name, entry) in t.values():
            if MOUNT_API_PROTO_RE.search(protos.get(entry, "")):
                out.add(name)
    # control needles: the doc must name the classic and the new API, and nothing that is plainly not a mount call
    if not {"mount", "open_tree", "fsopen", "move_mount"} <= out or out & {"execve", "openat", "getpid"}:
        raise InventoryBlind(f"mount API derivation failed its control needles: {sorted(out)}")
    return out


def state_candidates(tables=None, protos=None, root: Path | None = None) -> dict[str, set[str]]:
    """-> {name: {why}}: the mechanical lower bound of the state-transition class (every kernel syscall whose prototype
    has a clone / unshare / namespace flags parameter, the mount API of mount_api_candidates, and every syscall whose
    name matches STATE_NAME_HINT_RE)."""
    root = root or (None if tables and protos else headers_root())
    tables = tables or kernel_tables(root)
    protos = protos or kernel_prototypes(root)
    out: dict[str, set[str]] = {}
    for arch, t in tables.items():
        for _nr, (name, entry) in t.items():
            if STATE_PROTO_RE.search(protos.get(entry, "")):
                out.setdefault(name, set()).add(f"{arch}:prototype")
    for name in mount_api_candidates(root or headers_root(), protos, tables):
        out.setdefault(name, set()).add("mount-api")
    for t in tables.values():
        for (name, _entry) in t.values():
            if STATE_NAME_HINT_RE.search(name):
                out.setdefault(name, set()).add("name-hint")
    return out


_PROBE_CHILD = r'''
import ctypes, json, struct, sys
spec = json.loads(sys.argv[1])
libc = ctypes.CDLL(None, use_errno=True)
libc.syscall.restype = ctypes.c_long
libc.mmap.restype = ctypes.c_void_p
libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
page = libc.mmap(None, 8192, 7, 0x02 | 0x20 | 0x40, -1, 0)
assert page and page < (1 << 32), page
PS = []
for k in range(6):
    b = ("D20A%d" % k).encode() + b"\0"
    ctypes.memmove(page + 4096 + 32 * k, b, len(b)); PS.append(page + 4096 + 32 * k)
MAGIC = PS[5]          # a valid string pointer, so a 6th argument (i386 ebp) still decodes
ARGS = page + 4096 + 256
ctypes.memmove(ARGS, struct.pack("<6I", *PS), 24)
def ins(code, jt, jf, k): return struct.pack("HBBI", code, jt, jf, k)
prog = b"".join([ins(0x20, 0, 0, 56), ins(0x15, 0, 1, MAGIC), ins(0x06, 0, 0, 0x00050000 | 38),
                 ins(0x06, 0, 0, 0x7FFF0000)])
class FProg(ctypes.Structure): _fields_ = [("len", ctypes.c_ushort), ("filter", ctypes.c_void_p)]
buf = ctypes.create_string_buffer(prog)
fp = FProg(len(prog) // 8, ctypes.cast(buf, ctypes.c_void_p))
assert libc.prctl(38, 1, 0, 0, 0) == 0
assert libc.prctl(22, 2, ctypes.byref(fp), 0, 0) == 0, ctypes.get_errno()
def stub(nr, b, c):
    r = lambda x: x.to_bytes(4, "little")
    return (bytes([0x53, 0x55, 0xB8]) + r(nr) + bytes([0xBB]) + r(b) + bytes([0xB9]) + r(c) + bytes([0xBA]) + r(PS[2])
            + bytes([0xBE]) + r(PS[3]) + bytes([0xBF]) + r(PS[4]) + bytes([0xBD]) + r(MAGIC)
            + bytes([0xCD, 0x80, 0x5D, 0x5B, 0xC3]))
f = ctypes.CFUNCTYPE(ctypes.c_int)(page)
def i386(nr, b, c):
    s = stub(nr, b, c); ctypes.memmove(page, s, len(s)); return f()
bad = []
for nr in spec.get("x86_64", []):
    r = libc.syscall(ctypes.c_long(nr), *[ctypes.c_long(x) for x in PS[:5]], ctypes.c_long(MAGIC))
    if r != -1 or ctypes.get_errno() != 38: bad.append(["x86_64", nr, r])
for nr in spec.get("i386", []):
    r = i386(nr, PS[0], PS[1])
    if r != -38: bad.append(["i386", nr, r])
for sub in spec.get("socketcall", []):
    r = i386(102, sub, ARGS)
    if r != -38: bad.append(["socketcall", sub, r])
for sub in spec.get("ipc", []):
    r = i386(117, sub, PS[0])
    if r != -38: bad.append(["ipc", sub, r])
print(json.dumps({"bad": bad}))
'''
NEEDLE_RE = re.compile(r'"D20A([0-5])"')


def probe_spec(tables=None) -> dict:
    tables = tables or kernel_tables()
    return {"x86_64": sorted(nr for nr, (n, _e) in tables["x86_64"].items() if n not in PROBE_EXCLUDE),
            "i386": sorted(nr for nr, (n, _e) in tables["i386"].items()
                           if n not in PROBE_EXCLUDE and n not in ("socketcall", "ipc")),
            "socketcall": list(range(1, 21)), "ipc": [1, 2, 3, 4, 11, 12, 13, 14, 21, 22, 23, 24]}


def strace_probe(trace_expr: str, spec: dict | None = None, strace: str | None = None) -> dict[str, set[int]]:
    """Run the probe child under `strace -f -e trace=<expr>` and return {printed name: {top-level argument indexes
    holding a probe string}} for every line that ended in ENOSYS (the call never ran).  Raises InventoryBlind when the
    probe itself failed or a control is absent."""
    from d20_verifier import parse_call, TraceSyntaxError  # noqa: E402  (same directory; THE strace scanner)
    strace = strace or shutil.which("strace")
    if not strace:
        raise InventoryBlind("strace not on PATH")
    spec = spec or probe_spec()
    with tempfile.TemporaryDirectory(prefix="d20inv.") as td:
        out = Path(td, "t")
        r = subprocess.run([strace, "-f", "-qq", "-s", "64", "-o", str(out), "-e", "trace=" + trace_expr, "--",
                            sys.executable, "-I", "-c", _PROBE_CHILD, json.dumps(spec)],
                           capture_output=True, text=True, timeout=300)
        if r.returncode != 0:
            raise InventoryBlind(f"probe exited {r.returncode}: {r.stderr[-400:]}")
        res = json.loads(r.stdout.strip().splitlines()[-1])
        if res["bad"]:
            raise InventoryBlind(f"probe calls that did not fail with ENOSYS (they may have run): {res['bad'][:8]}")
        names: dict[str, set[int]] = {}
        for line in out.read_text(errors="replace").splitlines():
            # structural round 3: the line is read by the verifier's ONE strace scanner (parse_call), never by a
            # second regex; a line that names ENOSYS but has no single reading is a blind probe, not a skip
            rest = re.sub(r"^\d+\s+", "", line, count=1)
            if "ENOSYS" not in rest or rest.startswith(("+++", "---")):
                continue
            try:
                m = parse_call(rest)
            except TraceSyntaxError as exc:
                raise InventoryBlind(f"probe trace line has no single reading ({exc}): {line[:200]}") from None
            if m.ret != "-1" or not m.tail.startswith(" ENOSYS"):
                continue
            pos = names.setdefault(m.name, set())
            for i, tok in enumerate(m.scan.args):
                if re.fullmatch(r'"D20A[0-5]"(\.\.\.)?', tok.strip()):
                    pos.add(i)
        return names


def report() -> dict:
    t, p = kernel_tables(), kernel_prototypes()
    c = candidates(t, p)
    return {"kernel": os.uname().release, "candidates": {k: sorted(v) for k, v in sorted(c.items())},
            "unclassified": sorted(set(c) - set(CLASSIFY)),
            "classified_not_candidate": sorted(set(CLASSIFY) - set(c) - DECLARED_EXTRAS)}


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    if len(sys.argv) >= 2 and sys.argv[1] == "report":
        print(json.dumps(report(), indent=1)); sys.exit(0)
    if len(sys.argv) == 3 and sys.argv[1] == "probe":
        print(json.dumps({k: sorted(v) for k, v in sorted(strace_probe(sys.argv[2]).items())})); sys.exit(0)
    print(__doc__, file=sys.stderr); sys.exit(64)
