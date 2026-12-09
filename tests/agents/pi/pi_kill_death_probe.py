#!/usr/bin/env python3
"""Measurement probe for the Pi live matrix's process-lifecycle bounds (REAP_WAIT_S, DEATH_WAIT_S in pi_live_matrix.py).

For each of N runs it starts a bwrap sandbox shaped like the harness's (read-only root, private /dev, /proc and /tmp, a new pid
namespace with the command as pid 1, and a copy-on-write overlay on the home directory whose upper and work dirs are made under
the given temp root), lets the sandboxed shell write one file through the overlay, SIGKILLs the sandboxed pid 1 through a pidfd,
and records how long until (a) that pidfd polls readable (the process is gone) and (b) bwrap is reaped. Each wait is cut at 120 s.
One JSON line per run: temp root, 1-minute load, CPU count, the two durations, and whether each happened within the cut.
The home directory is never written (the write lands in the overlay's upper dir); each run's dir is removed by a guarded remover.
UNIT-CLASS measurement of this host, never evidence about pi.
usage: pi_kill_death_probe.py <temp root> <N> <out.jsonl>     Exit: 0 measured | 2 setup failed (no bwrap, bad temp root).
"""
import json, os, pwd, select, shutil, signal, subprocess, sys, tempfile, time

CUT = 120.0
PREFIX = "pi_kd_probe_"


def readable(fd, t):
    po = select.poll()
    po.register(fd, select.POLLIN)
    return bool(po.poll(int(t * 1000)))


def rm_run_dir(base, root):
    # guarded recursive delete (§11.4.287): only a mkdtemp dir of ours (prefix pi_kd_probe_) directly under the temp root
    r = os.path.realpath(base)
    if os.path.dirname(r) != os.path.realpath(root) or not os.path.basename(r).startswith(PREFIX) or os.path.islink(base):
        raise RuntimeError("refusing to remove %r" % base)
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(r)


def one(bw, root, home):
    base = tempfile.mkdtemp(prefix=PREFIX, dir=root)
    p = None
    try:
        u, w = os.path.join(base, "u"), os.path.join(base, "w")
        os.mkdir(u); os.mkdir(w)
        ir, iw = os.pipe()
        cmd = [bw, "--info-fd", str(iw), "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
               "--overlay-src", home, "--overlay", u, w, home, "--unshare-pid", "--as-pid-1", "--die-with-parent", "--",
               "/bin/sh", "-c", "echo x > %s/.pi_kd_probe_write; exec sleep 600" % home]
        p = subprocess.Popen(cmd, pass_fds=(iw,), stdin=subprocess.DEVNULL)
        os.close(iw)
        buf, info, end = b"", None, time.monotonic() + 60
        while info is None and time.monotonic() < end and readable(ir, 1):
            ch = os.read(ir, 65536)
            if not ch:
                break
            buf += ch
            try:
                info = json.loads(buf)
            except ValueError:
                pass
        os.close(ir)
        child = (info or {}).get("child-pid")
        if not isinstance(child, int) or child <= 1:
            return {"root": root, "error": "bwrap reported no child-pid"}
        time.sleep(0.5)  # the write through the overlay has happened
        cfd = os.pidfd_open(child)
        load = os.getloadavg()[0]
        t0 = time.monotonic()
        signal.pidfd_send_signal(cfd, signal.SIGKILL)
        dead = readable(cfd, CUT)
        t1 = time.monotonic()
        try:
            p.wait(timeout=CUT); reaped = True
        except subprocess.TimeoutExpired:
            reaped = False
        t2 = time.monotonic()
        os.close(cfd)
        return {"root": root, "load1": round(load, 2), "ncpu": os.cpu_count(), "dead": dead, "death_s": round(t1 - t0, 3),
                "reaped": reaped, "reap_s": round(t2 - t0, 3)}
    finally:
        # every wait is bounded (F11): a process that cannot be reaped keeps its run dir in place and is reported, never waited for
        gone = True
        if p is not None and p.poll() is None:
            p.kill()
            try:
                p.wait(timeout=CUT)
            except subprocess.TimeoutExpired:
                gone = False
                print("not reaped within %ss after SIGKILL; run dir %s kept" % (CUT, base), file=sys.stderr)
        if gone:
            rm_run_dir(base, root)


def main():
    if len(sys.argv) != 4:
        print(__doc__.strip().splitlines()[-1]); return 2
    root, n, outp = os.path.realpath(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
    bw = shutil.which("bwrap")
    home = os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir)
    if not bw or not os.path.isdir(root) or root == home or root.startswith(home + os.sep):
        print("setup: bwrap missing, or the temp root is not a dir outside the home directory"); return 2
    with open(outp, "a") as out:
        for _ in range(n):
            out.write(json.dumps(one(bw, root, home)) + "\n"); out.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
