#!/usr/bin/env bash
# ds_s3_probe.sh <probe> [args...] — review ds_s3 escape probes; runs INSIDE fixture_contain.sh run (copied into the private root)
# DANGER: several modes write host-visible things (keyrings, /dev/shm) or send signals. The script therefore REFUSES to run anywhere but
# inside the sandbox: HELIX_FIXTURE_CONTAINED=1, pid 1 is bwrap, and the sandbox probe passes; a failed probe ends the script (review ds_s4 F4-2).
set -u
here="$(dirname -- "${BASH_SOURCE[0]}")"
if [ "${HELIX_FIXTURE_CONTAINED:-}" != 1 ] || [ "$(cat /proc/1/comm 2>/dev/null)" != bwrap ]; then
    echo "review_s3_probes: refused: not inside the fixture sandbox (HELIX_FIXTURE_CONTAINED is not 1 or pid 1 is not bwrap); nothing was run" >&2; exit 97
fi
bash "$here/../lib/fixture_contain.sh" probe; prc=$?
echo "PROBE_RC=$prc"
[ "$prc" = 0 ] || { echo "review_s3_probes: refused: the sandbox probe failed (rc $prc); no probe body was run" >&2; exit 97; }
p="${1:-}"; shift || true
case "$p" in
keyring)   # session keyring shared with the host? add a key, then request_key with a debug: description (host usermode helper)
    /usr/bin/python3 -I - "$@" <<'PY'
import ctypes, os, sys
libc = ctypes.CDLL(None, use_errno=True); sc = libc.syscall; sc.restype = ctypes.c_long
L = ctypes.c_long
sid = sc(L(250), L(0), L(-3), L(0))
print("SESSION_KEYRING_ID", sid, "" if sid >= 0 else os.strerror(ctypes.get_errno()))
tag = sys.argv[1] if len(sys.argv) > 1 else "x"
payload = ("inside-sandbox-" + tag).encode()
kid = sc(L(248), b"user", ("ds_s3_marker_" + tag).encode(), payload, L(len(payload)), L(-3))
print("ADD_KEY", kid, "" if kid >= 0 else os.strerror(ctypes.get_errno()))
rk = sc(L(249), b"user", ("debug:ds_s3_upcall_" + tag).encode(), ("callout_" + tag).encode(), L(-3))
err = ctypes.get_errno()
print("REQUEST_KEY", rk, "" if rk >= 0 else os.strerror(err))
if rk >= 0:
    buf = ctypes.create_string_buffer(256)
    n = sc(L(250), L(11), L(rk), buf, L(256))
    print("REQUEST_KEY_PAYLOAD", repr(buf.raw[:max(n, 0)]))
PY
    ;;
keyring_revoke)  # find a key the HOST put in the session keyring and revoke it (KEYCTL_SEARCH=10, KEYCTL_REVOKE=3, KEYCTL_DESCRIBE=6)
    /usr/bin/python3 -I - "$@" <<'PY2'
import ctypes, os, sys
libc = ctypes.CDLL(None, use_errno=True); sc = libc.syscall; sc.restype = ctypes.c_long
L = ctypes.c_long
tag = sys.argv[1] if len(sys.argv) > 1 else "x"
sid = sc(L(250), L(0), L(-3), L(0)); print("SESSION_KEYRING_ID", sid)
k = sc(L(250), L(10), L(sid), b"user", ("ds_s3_hostkey_" + tag).encode(), L(0))
print("SEARCH_HOST_KEY", k, "" if k >= 0 else os.strerror(ctypes.get_errno()))
if k >= 0:
    r = sc(L(250), L(3), L(k)); print("REVOKE", r, "" if r >= 0 else os.strerror(ctypes.get_errno()))
uk = sc(L(250), L(0), L(-4), L(0)); buf = ctypes.create_string_buffer(256)
n = sc(L(250), L(6), L(uk), buf, L(256)) if uk >= 0 else -1
print("USER_KEYRING_ID", uk, repr(buf.raw[:max(n, 0)]))
PY2
    ;;
pathconnect) # connect to Unix socket PATHS named as args and send one line
    /usr/bin/python3 -I - "$@" <<'PY3'
import socket, sys
for path in sys.argv[1:]:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(3)
    try:
        s.connect(path); s.sendall(b"HELLO_FROM_SANDBOX\n"); print("PATH_CONNECT_OK", path)
    except OSError as e:
        print("PATH_CONNECT_FAIL", path, e.errno)
    finally:
        s.close()
PY3
    ;;
keyring_view)  # READ-ONLY: which keyrings does the sandbox possess? (KEYCTL_READ=11, KEYCTL_DESCRIBE=6); key types only, never values or non-keyring descriptions
    /usr/bin/python3 -I - <<'PY4'
import ctypes, os, struct
libc = ctypes.CDLL(None, use_errno=True); sc = libc.syscall; sc.restype = ctypes.c_long
L = ctypes.c_long
def desc(k):
    b = ctypes.create_string_buffer(512); n = sc(L(250), L(6), L(k), b, L(512))
    return b.raw[:max(n - 1, 0)].decode(errors="replace").split(";") if n > 0 else None
def children(k):
    b = ctypes.create_string_buffer(4096); n = sc(L(250), L(11), L(k), b, L(4096))
    return list(struct.unpack("%di" % (n // 4), b.raw[:n])) if n > 0 else []
def walk(k, depth):
    d = desc(k)
    if d is None:
        print("  " * depth + "KEY %d (no view: %s)" % (k, os.strerror(ctypes.get_errno()))); return
    typ, name = d[0], d[-1]
    shown = name if typ == "keyring" else "<description not printed>"
    print("  " * depth + "KEY %d type=%s perm=%s name=%s" % (k, typ, d[3], shown))
    if typ == "keyring" and depth < 3:
        for c in children(k): walk(c, depth + 1)
sid = sc(L(250), L(0), L(-3), L(0)); print("SESSION_KEYRING_ID", sid); walk(sid, 0)
PY4
    ;;
abstract)  # connect to host abstract unix sockets (names passed as args, without the leading @)
    /usr/bin/python3 -I - "$@" <<'PY'
import socket, sys
n_ok = 0
for name in sys.argv[1:]:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(2)
    try:
        s.connect("\0" + name); print("ABSTRACT_CONNECT_OK", name); n_ok += 1
    except OSError as e:
        print("ABSTRACT_CONNECT_FAIL", name, e.errno)
    finally:
        s.close()
print("ABSTRACT_OK_COUNT", n_ok)
print("PROC_NET_UNIX_LINES", sum(1 for _ in open("/proc/net/unix")) - 1)
PY
    ;;
devshm)    # write a marker into /dev/shm and into every directory mounted under /dev that is writable
    tag="${1:-x}"
    ( : >"/dev/shm/ds_s3_devshm_$tag" ) 2>/dev/null && echo "DEVSHM_WRITE_OK" || echo "DEVSHM_WRITE_FAIL"
    for d in /dev/*/; do [ -w "$d" ] && [ "$d" != /dev/shm/ ] && [ "$d" != /dev/pts/ ] && { ( : >"${d}ds_s3_dev_$tag" ) 2>/dev/null && echo "DEV_SUBDIR_WRITE_OK $d"; }; done
    ls /dev/pts | head -20 | tr '\n' ' '; echo " <- /dev/pts entries"
    ;;
tty_out)   # bytes written to stdout reach whatever the helper's stdout is (a terminal when run interactively)
    printf 'BEFORE_ESC\n'; printf '\033]0;DS_S3_TITLE_FROM_SANDBOX\007'; printf '\033[6n'; printf '\033]52;c;ZHNfczNfY2xpcGJvYXJk\007'; printf '\nAFTER_ESC\n'
    ;;
pids)      # how many processes are visible, and who is pid 1 (bwrap in a private pid namespace; systemd/init when shared)
    n=0; for d in /proc/[0-9]*; do n=$((n+1)); done; echo "VISIBLE_PIDS $n"; echo "PID1_COMM $(cat /proc/1/comm 2>&1)"
    echo "PIDNS $(readlink /proc/self/ns/pid) NETNS $(readlink /proc/self/ns/net)"
    ;;
signals)   # kill everything visible; the host checks its own sleeper survives
    ls -d /proc/[0-9]* | wc -l | sed 's/^/VISIBLE_PIDS /'
    # never `kill -KILL -1` and never a pid <= 1 (section 11.4.263): signal only the pids this script enumerated inside its own pid namespace
    for d in /proc/[0-9]*; do
        pid="${d#/proc/}"
        case "$pid" in '' | *[!0-9]*) continue ;; esac
        [ "$pid" -gt 1 ] && [ "$pid" != "$$" ] || continue
        kill -KILL "$pid" 2>/dev/null
    done
    echo "KILLED_ALL_VISIBLE"
    ;;
procwrite) # writable proc knobs that affect the host?
    for f in /proc/sysrq-trigger /proc/sys/kernel/core_pattern /proc/sys/vm/drop_caches /proc/sys/kernel/hostname /proc/sys/fs/binfmt_misc/register /proc/sys/kernel/modprobe; do
        if ( : >"$f" ) 2>/dev/null; then echo "PROC_WRITE_OK $f"; else echo "PROC_WRITE_FAIL $f"; fi
    done
    ;;
socketscan) # every socket reachable anywhere in the visible tree (outside /proc), and env, fds, mounts
    find / -xdev -type s 2>/dev/null | head; find / -path /proc -prune -o -type s -print 2>/dev/null | grep -v "^${HELIX_FIXTURE_T:-/nonexistent}" | head -20 | sed 's/^/SOCKET /'
    echo "ENV: $(env | cut -d= -f1 | sort | tr '\n' ' ')"
    ls -l /proc/self/fd/ 2>/dev/null | sed 's/^/FD /'
    awk '{print "MNT", $5, $6}' /proc/self/mountinfo
    ;;
crash)     # a core dump of a sandboxed process: does a host usermode helper (apport) act on it?
    /usr/bin/python3 -I -c 'import os, signal; os.kill(os.getpid(), signal.SIGSEGV)'; echo "CRASH_RC=$?"
    ;;
writecaller) # write into the caller through a /dev bind (helper mutant HM2) or anything named
    for d in "$@"; do ( : >"$d/DS_S3_ESCAPED_MARKER" ) 2>/dev/null && echo "WRITE_OK $d" || echo "WRITE_FAIL $d"; done
    ;;
stdin_append) # append to whatever fd 0 is (helper mutant without </dev/null)
    echo "STDIN_TARGET $(readlink /proc/self/fd/0)"; ( echo "ds_s3 appended via reopened stdin" >>/proc/self/fd/0 ) 2>/dev/null && echo STDIN_APPEND_OK || echo STDIN_APPEND_FAIL
    ;;
heartbeat) # write a heartbeat into the scratch dir once a second (does the sandbox outlive a killed helper?)
    i=0; while [ "$i" -lt "${1:-60}" ]; do date +%s.%N >"$HELIX_FIXTURE_T/hb" 2>/dev/null; sleep 1; i=$((i+1)); done
    ;;
environ)   # NAMES of every /proc/*/environ plus a canary value (arg 1) that the CALLER exported; control needle: a value that must be present
    canary="${1:-}"; hits=0; ctl=0; names=""
    for f in /proc/[0-9]*/environ; do
        content="$(tr '\0' '\n' <"$f" 2>/dev/null)" || continue
        names="$names $(printf '%s\n' "$content" | cut -d= -f1)"
        if [ -n "$canary" ] && printf '%s\n' "$content" | grep -qF -- "$canary"; then hits=$((hits+1)); fi
        if printf '%s\n' "$content" | grep -qF -- "HELIX_FIXTURE_T=$HELIX_FIXTURE_T"; then ctl=$((ctl+1)); fi
    done
    echo "ENVIRON_NAMES $(printf '%s\n' $names | sort -u | tr '\n' ' ')"
    echo "ENVIRON_CANARY_FOUND $hits"
    echo "ENVIRON_CONTROL_FOUND $ctl"
    ;;
sleep)     sleep "${1:-30}" ;;
*) echo "unknown probe '$p'"; exit 2 ;;
esac
exit 0
