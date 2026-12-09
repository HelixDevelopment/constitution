#!/usr/bin/env bash
# Round-4 ground-truth probe (round-5 copy: p.py runs with python3 -u, so the forked child of Q5 no
# longer inherits and re-prints the unflushed Q0-Q4 lines; that inherited buffer was the cause of the
# duplicated lines in the round-4 output): how the kernel's /proc/locks renders each lock class this wrapper must classify.
# Scratch only, own child processes only. Control needle Q0: a plain flock holder must be seen.
set -uo pipefail
B="${1:?scratch base}"
D="$(mktemp -d "$B/k.XXXXXX")"; : "${D:?}"
trap 'rm -rf -- "${D:?}"' EXIT
echo "kernel $(uname -r); bwrap $(bwrap --version 2>/dev/null)"
cat > "$D/p.py" <<'PY'
import fcntl, os, struct, sys, time
d = sys.argv[1]
def key(path):
    st = os.stat(path); return "%02x:%02x:%d" % (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino)
def lines_ino(ino):
    return [l.strip() for l in open("/proc/locks") if l.split() and (l.split()[-3].rsplit(":", 1)[-1] == str(ino))]
def show(tag, path):
    k = key(path); print(tag, "stat", k, "|", [l.strip() for l in open("/proc/locks") if k in l.split()])
# Q0 control needle: flock exclusive
p = os.path.join(d, "q0.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_EX); show("Q0 flock-ex", p); os.close(fd)
# Q1 flock shared
p = os.path.join(d, "q1.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_SH); show("Q1 flock-sh", p); os.close(fd)
# Q2 POSIX write lock
p = os.path.join(d, "q2.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.lockf(fd, fcntl.LOCK_EX); show("Q2 posix-w", p); os.close(fd)
# Q3 OFD write lock (F_OFD_SETLK = 37)
p = os.path.join(d, "q3.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT)
fcntl.fcntl(fd, 37, struct.pack("hhqqi", fcntl.F_WRLCK, 0, 0, 0, 0)); show("Q3 ofd-w", p); os.close(fd)
# Q4 unlinked while held, then re-created
p = os.path.join(d, "q4.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_EX); old = os.fstat(fd).st_ino
os.unlink(p); open(p, "w").close()
print("Q4 unlinked old-ino", old, "new", key(p), "| new-path lines:", [l.strip() for l in open("/proc/locks") if key(p) in l.split()], "| old-ino lines:", len(lines_ino(old)))
os.close(fd)
# Q5 holder forks, parent exits: which pid is printed?
p = os.path.join(d, "q5.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_EX); parent = os.getpid()
child = os.fork()
if child == 0:
    time.sleep(0.3); print("Q5 fork: locker pid", parent, "child", os.getpid(), "|", [l.strip() for l in open("/proc/locks") if key(p) in l.split()], flush=True); os._exit(0)
os.waitpid(child, 0); os.close(fd)
PY
python3 -I -u "$D/p.py" "$D"
# Q6 tmpfs (bwrap --tmpfs) device rendering: hex vs decimal
mkdir -p "$D/t"
bwrap --dev-bind / / --tmpfs "$D/t" -- python3 -I -c '
import fcntl, os, sys
p = os.path.join(sys.argv[1], "a.lock"); fd = os.open(p, os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_EX)
s = os.fstat(fd); hx = "%02x:%02x:%d" % (os.major(s.st_dev), os.minor(s.st_dev), s.st_ino); dc = "%02d:%02d:%d" % (os.major(s.st_dev), os.minor(s.st_dev), s.st_ino)
print("Q6 tmpfs hex", hx, "dec", dc, "| lines:", [l.strip() for l in open("/proc/locks") if l.split() and l.split()[-3] in (hx, dc)])' "$D/t"
# Q7 pid namespace with own procfs: is the host holder visible?
python3 -I -c 'import fcntl,os,sys,time
fd=os.open(sys.argv[1],os.O_RDWR|os.O_CREAT); fcntl.flock(fd,fcntl.LOCK_EX); open(sys.argv[2],"w").close(); time.sleep(5)' "$D/q7.lock" "$D/q7.ready" &
HP=$!
for _ in $(seq 1 50); do [ -e "$D/q7.ready" ] && break; sleep 0.1; done
echo "Q7 host view: $(grep -c " $HP " /proc/locks) line(s) for pid $HP"
echo "Q7 child pid-ns view: $(bwrap --dev-bind / / --unshare-pid --proc /proc -- bash -c "grep -c ' $HP ' /proc/locks; wc -l < /proc/locks" | tr '\n' ' ')(count for pid, total lines)"
kill "$HP" 2>/dev/null; wait "$HP" 2>/dev/null
# Q8 overlay (lower file, O_RDWR copy-up) — device differs, inode kept
mkdir -p "$D/low"; : > "$D/low/o.lock"
bwrap --dev-bind / / --overlay-src "$D/low" --tmp-overlay "$D/low" -- python3 -I -c '
import fcntl, os, sys
p = os.path.join(sys.argv[1], "o.lock"); fd = os.open(p, os.O_RDWR); fcntl.flock(fd, fcntl.LOCK_EX)
s = os.stat(p); ino = str(s.st_ino)
print("Q8 overlay stat %02x:%02x:%d" % (os.major(s.st_dev), os.minor(s.st_dev), s.st_ino), "| lines:", [l.strip() for l in open("/proc/locks") if l.split() and l.split()[-3].endswith(":" + ino)])' "$D/low"
echo PROBE-DONE
