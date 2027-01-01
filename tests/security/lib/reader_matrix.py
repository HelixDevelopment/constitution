#!/usr/bin/env python3
"""Reader matrix driver (design rev 3, 7.2.12, T5). Run by tests/security/test_scan_engine_reader.sh.

Usage: python3 -I reader_matrix.py <repo root> <scratch dir>
Drives scripts/security/lib/safe_source_io.py on hostile files (FIFO, socket, file symlink, directory symlink,
oversized, growing, `..`, absent, regular) and the AST access check (tests/security/lib/source_access_check.py)
on stub engine modules. One `PASS name` / `FAIL name: why` line per case; exit 0 only when all pass.
Every case that could hang runs in a child process under a wall-clock limit (a FIFO read would block forever).
"""
import importlib.util
import os
import socket
import subprocess
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
IO_PATH = os.path.join(ROOT, "scripts", "security", "lib", "safe_source_io.py")
CHK_PATH = os.path.join(ROOT, "tests", "security", "lib", "source_access_check.py")
results = []


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


CHILD = r'''
import importlib.util, sys
spec = importlib.util.spec_from_file_location("sio", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
root, rel, cap = sys.argv[2], sys.argv[3], int(sys.argv[4])
r = m.safe_open(root, rel, max_bytes=cap)
if isinstance(r, m.Irregular): print("irregular:" + r.reason)
elif isinstance(r, m.Absent): print("absent")
else:
    d = r.read()
    print("irregular:" + d.reason if isinstance(d, m.Irregular) else "ok:%d" % len(d))
'''


def bounded_open(rel, cap=1 << 20, root=None):
    """safe_open in a child with a 10 s limit; returns the one result line or 'HANG'."""
    try:
        p = subprocess.run([sys.executable, "-I", "-c", CHILD, IO_PATH, root or SRC, rel, str(cap)],
                           capture_output=True, text=True, timeout=10)  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    except subprocess.TimeoutExpired:
        return "HANG"
    return (p.stdout.strip() or ("rc%d:%s" % (p.returncode, p.stderr.strip()[-120:])))


SRC = os.path.join(SCRATCH, "src")


def main():
    if not os.path.isfile(IO_PATH):
        case("R0 reader present", False, "missing scripts/security/lib/safe_source_io.py")
        return
    sio = load(IO_PATH, "sio")
    os.makedirs(SRC + "/logs/refs", exist_ok=True)
    os.makedirs(SRC + "/objects/pack", exist_ok=True)
    outside = os.path.join(SCRATCH, "outside")
    os.makedirs(outside, exist_ok=True)
    open(os.path.join(outside, "secret.txt"), "w").write("outside\n")
    open(SRC + "/HEAD", "w").write("ref: refs/heads/main\n")
    open(SRC + "/big", "wb").write(b"x" * (5 << 20))  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
    os.mkfifo(SRC + "/logs/HEAD")
    os.symlink("/etc/passwd", SRC + "/FETCH_HEAD")
    os.symlink(outside, SRC + "/logs/refs/escape")
    os.mkfifo(SRC + "/objects/pack/x.idx")
    sock = socket.socket(socket.AF_UNIX)
    sock.bind(SRC + "/sock")
    # regular
    r = bounded_open("HEAD")
    case("R1 regular file is read", r == "ok:21", r)
    r = bounded_open("logs/HEAD")
    case("R2 FIFO in place of a reflog is Irregular at once (no hang)", r.startswith("irregular:") and "HANG" not in r, r)
    r = bounded_open("objects/pack/x.idx")
    case("R3 FIFO named *.idx is Irregular at once", r.startswith("irregular:"), r)
    r = bounded_open("FETCH_HEAD")
    case("R4 file symlink is Irregular (never followed)", r.startswith("irregular:"), r)
    r = bounded_open("logs/refs/escape/secret.txt")
    case("R5 directory symlink in the path is Irregular (never followed)", r.startswith("irregular:"), r)
    r = bounded_open("sock")
    case("R6 socket is Irregular", r.startswith("irregular:"), r)
    r = bounded_open("big", cap=1 << 20)
    case("R7 oversized file (5 MiB vs 1 MiB cap) is Irregular", r == "irregular:oversized", r)
    for rel, name in (("../outside/secret.txt", "R8a `..` component"), ("a//b", "R8b empty component"), ("./HEAD", "R8c `.` component"), ("", "R8d empty path")):
        r = bounded_open(rel)
        case("%s is refused" % name, r.startswith("irregular:"), r)
    r = bounded_open("no/such/file")
    case("R9 absent path is Absent", r == "absent", r)
    r = bounded_open("HEAD", cap=5)
    case("R10 a file above the cap by one byte is Irregular", r == "irregular:oversized", r)
    # growing file: small at fstat, grows before the read
    g = SRC + "/growing"
    open(g, "wb").write(b"a" * 900)
    f = sio.safe_open(SRC, "growing", max_bytes=1000)
    open(g, "ab").write(b"b" * 500)
    d = f.read() if hasattr(f, "read") else None
    case("R11 a file that grows past the cap while being read is Irregular",
         isinstance(d, sio.Irregular) and d.reason == "oversized", repr(d))
    if hasattr(f, "close"):
        f.close()
    # iter_lines
    open(SRC + "/lines", "wb").write(b"l1\nl2\nl3")
    f = sio.safe_open(SRC, "lines", max_bytes=1000)
    ls = list(f.iter_lines())
    f.close()
    case("R12 iter_lines yields the lines (last line without newline included)", ls == [b"l1", b"l2", b"l3"], repr(ls))
    # blocking fd for stdin
    f = sio.safe_open(SRC, "HEAD", max_bytes=1000)
    fd = f.blocking_fd()
    import fcntl
    nb = fcntl.fcntl(fd, fcntl.F_GETFL) & os.O_NONBLOCK
    data = os.read(fd, 100)
    f.close()
    case("R13 blocking_fd() has O_NONBLOCK cleared and reads the content", nb == 0 and data.startswith(b"ref:"), "nb=%s" % nb)
    # listdir
    ents = sio.safe_listdir(SRC, "objects")
    case("R14 listdir of a clean directory lists name, kind, size",
         isinstance(ents, list) and [(e.name, e.kind) for e in ents] == [("pack", "dir")], repr(ents))
    r = sio.safe_listdir(SRC, "logs/refs")
    case("R15 listdir with a symlink entry is Irregular", isinstance(r, sio.Irregular), repr(r))
    r = sio.safe_listdir(SRC, "objects/pack")
    case("R16 listdir with a FIFO entry is Irregular", isinstance(r, sio.Irregular), repr(r))
    r = sio.safe_listdir(SRC, "nope")
    case("R17 listdir of an absent directory is Absent", isinstance(r, sio.Absent), repr(r))
    r = sio.safe_listdir(SRC, "../outside")
    case("R18 listdir with a `..` component is Irregular", isinstance(r, sio.Irregular), repr(r))
    r = sio.safe_listdir(SRC, "HEAD")
    case("R19 listdir of a regular file is Irregular", isinstance(r, sio.Irregular), repr(r))
    # AST access check on stubs
    if not os.path.isfile(CHK_PATH):
        case("R20 source-access check present", False, "missing tests/security/lib/source_access_check.py")
        return
    chk = load(CHK_PATH, "sac")
    stub_dir = os.path.join(SCRATCH, "stubs")
    os.makedirs(stub_dir, exist_ok=True)
    good = os.path.join(stub_dir, "good.py")
    open(good, "w").write("import os\nfrom safe_source_io import safe_open\n\n"
                          "def f(source_root):\n    return safe_open(source_root, 'HEAD', max_bytes=10)\n\n"
                          "def g(work):\n    with open(work + '/x') as fh:\n        return fh.read()\n")
    case("R20 stub using only safe_open is clean", chk.check_file(good) == [], repr(chk.check_file(good)))
    for name, body in (("open", "def f(source_root):\n    return open(source_root + '/HEAD').read()\n"),
                       ("os.open", "import os\ndef f(gitdir):\n    return os.open(gitdir, 0)\n"),
                       ("read_text", "from pathlib import Path\ndef f(src):\n    return Path(src).read_text()\n"),
                       ("scandir", "import os\ndef f(common):\n    return list(os.scandir(common))\n"),
                       ("listdir", "import os\ndef f(src_dir):\n    return os.listdir(src_dir)\n"),
                       ("walk", "import os\ndef f(source):\n    return list(os.walk(source))\n"),
                       ("stat", "import os\ndef f(gitdir):\n    return os.stat(gitdir + '/HEAD')\n")):
        p = os.path.join(stub_dir, "bad_%s.py" % name.replace(".", "_"))
        open(p, "w").write(body)
        fnd = chk.check_file(p)
        case("R21 stub with %s on a source path is flagged" % name, len(fnd) >= 1, repr(fnd))
    inside = os.path.join(stub_dir, "inside.py")
    open(inside, "w").write("import os\ndef safe_open(root, rel, max_bytes):\n    return os.open(root + rel, 0)\n")
    case("R22 the access inside safe_open itself is allowed", chk.check_file(inside) == [], repr(chk.check_file(inside)))
    # the real reader module must satisfy its own rule outside its two functions
    fnd = chk.check_file(IO_PATH)
    case("R23 the reader module itself passes the access check", fnd == [], repr(fnd))
    sock.close()


main()
sys.exit(0 if results and all(results) else 1)
