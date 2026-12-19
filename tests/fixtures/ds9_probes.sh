#!/usr/bin/env bash
# ds9_probes.sh <mode> - probes of the tmpfs-class memory channels and the scratch file system (review ds_s8 F8-1 / F8-2, round 4).
# THIS FILE MUST ONLY RUN INSIDE fixture_contain.sh run (the test copies it to <root>/scripts/gates). Guard: HELIX_FIXTURE_CONTAINED=1, pid 1 is
# bwrap, and the helper's own probe passes; otherwise nothing is run (exit 97). No mode signals a process, no mode writes outside the sandbox's
# scratch dir or its own tmpfs, no mode prints a secret. Sizes are small by construction: `closed` and `facts` allocate nothing worth naming
# (4 KiB at most, and only when the filter is missing); `fill` writes at most 64 MiB to the sandbox's own /tmp tmpfs (capped at 256 MiB), which
# vanishes with the sandbox; with the memory scope in force the write is cut short.
set -u
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ] || [ "$(cat /proc/1/comm 2>/dev/null)" != bwrap ]; then
    echo "ds9_probes: refused: not inside the fixture sandbox; nothing was run" >&2; exit 97
fi
here="$(dirname -- "${BASH_SOURCE[0]}")"
bash "$here/../lib/fixture_contain.sh" probe; prc=$?
echo "PROBE_RC=$prc"
[ "$prc" = 0 ] || { echo "ds9_probes: refused: the sandbox probe failed (rc $prc); no probe body was run" >&2; exit 97; }
exec /usr/bin/python3 -I - "${1:-}" <<'PY'
import ctypes, errno, os, resource, sys
m = sys.argv[1]
libc = ctypes.CDLL(None, use_errno=True); libc.syscall.restype = ctypes.c_long
def L(x): return ctypes.c_long(x)
def call(nr, *a):
    r = libc.syscall(L(nr), *[x if isinstance(x, (bytes, ctypes.c_void_p)) else L(x) for x in a]); return r, (ctypes.get_errno() if r < 0 else 0)
def en(e): return errno.errorcode.get(e, str(e)) if e else "OK"
if m == "closed":
    # each call is a release / invalid-argument form where it can be: unfiltered the kernel answers a different errno (or creates a 4 KiB object
    # that dies with the sandbox's ipc namespace and fd table), so EPERM is the filter's
    for nm, nr, a in (("memfd_create", 319, (b"ds9", 0)), ("memfd_secret", 447, (0,)), ("shmget", 29, (0, 1, 0o1600)),
                      ("shmat", 30, (0, 0, 0)), ("shmctl", 31, (0, 0, 0)), ("shmdt", 67, (0,))):
        r, e = call(nr, *a)
        if r >= 0 and nm in ("memfd_create", "memfd_secret"): os.close(r)
        print("CLOSED %s %s" % (nm, en(e)))
    # control: POSIX shared memory is a plain file in /dev/shm and still works (the class is not a blanket deny)
    try:
        fd = os.open("/dev/shm/ds9_posix", os.O_CREAT | os.O_WRONLY, 0o600); os.write(fd, b"x"); os.close(fd); os.unlink("/dev/shm/ds9_posix"); print("POSIXSHM OK")
    except OSError as e: print("POSIXSHM %s" % en(e.errno))
    # hugetlb (OPEN-HOST, observed not asserted): the call is made with a 2 MiB length; on a host with nr_hugepages 0 it answers ENOMEM
    import mmap
    try:
        mm = mmap.mmap(-1, 2 << 20, flags=mmap.MAP_PRIVATE | mmap.MAP_ANONYMOUS | 0x40000); mm.close(); print("HUGETLB mmap OK (host has a huge-page pool)")
    except OSError as e: print("HUGETLB mmap %s" % en(e.errno))
    try: print("HUGEPAGES nr_hugepages=%s" % open("/proc/sys/vm/nr_hugepages").read().strip())
    except OSError as e: print("HUGEPAGES unreadable %s" % en(e.errno))
elif m == "facts":
    # the measured rows of CLOSED_SHARED (ds_s8 F8-6): each line is what THIS leg observed inside the sandbox
    buf = ctypes.create_string_buffer(4096)
    libc.mlock.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    r = libc.mlock(ctypes.addressof(buf), 4096); print("FACT mlock(4096) rc=%d errno=%s" % (r, en(ctypes.get_errno() if r else 0)))
    r, e = call(272, 0x80); print("FACT unshare(CLONE_NEWTIME) rc=%d errno=%s" % (r, en(e)))
    import struct
    for nm, flag in (("CLONE_NEWTIME", 0x80), ("CLONE_NEWUSER", 0x10000000)):
        args = ctypes.create_string_buffer(struct.pack("QQQQQQQQQQQ", flag, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0), 88)
        r, e = call(435, ctypes.cast(args, ctypes.c_void_p), 88); 
        if r == 0: os._exit(0)
        if r > 0: os.waitpid(r, 0)
        print("FACT clone3(%s) rc=%d errno=%s" % (nm, r, en(e)))
    print("FACT RLIMIT_NPROC=%s" % (resource.getrlimit(resource.RLIMIT_NPROC),))
    print("FACT RLIMIT_MEMLOCK=%s" % (resource.getrlimit(resource.RLIMIT_MEMLOCK),))
elif m == "scratchfs":
    t = os.environ["HELIX_FIXTURE_T"]
    for line in open("/proc/self/mountinfo", encoding="utf-8"):
        pre, _, post = line.rstrip("\n").partition(" - ")
        a, b = pre.split(), post.split()
        if a[4] == t:
            sv = os.statvfs(t)
            print("SCRATCH mount=%s fstype=%s size_mib=%d" % (t, b[0], sv.f_blocks * sv.f_frsize >> 20))
elif m == "fill":
    # write 64 MiB into the sandbox's own /tmp tmpfs (cap 256 MiB); a memory scope smaller than that cuts it short (the process is killed)
    fd = os.open("/tmp/ds9_fill", os.O_CREAT | os.O_WRONLY, 0o600); n = 0; chunk = b"\1" * (1 << 20)
    while n < 64:
        os.write(fd, chunk); n += 1
    print("WROTE_DONE %d" % n)
else:
    print("ds9_probes: unknown mode %r" % m); sys.exit(2)
PY
