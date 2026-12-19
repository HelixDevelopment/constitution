#!/usr/bin/env bash
# test_fixture_launch_filter.sh - unit test of the seccomp filter in scripts/lib/fixture_launch.py (no sandbox needed)
#
# Purpose
#   Three independent layers, each with a control:
#   1. MODEL CHECK (tests/fixtures/bpf_model_check.py): the COMPILED classic-BPF program (fixture_launch.py export-bpf: nothing is loaded
#      into the kernel) is run by an interpreter and compared with a spec written as literals in the checker, for socket, socketpair,
#      setsockopt, getsockopt and ioctl (grids, bit-flip neighbours of every allowed value, stray high words), foreign architectures
#      and the named whole-syscall classes. Launcher MUTANTS (below) must each make the checker FAIL.
#   2. child-test: the filter is loaded into a throwaway CHILD process that makes every denied call; `--control` makes the harmless
#      calls without the filter. A call is proven filtered only when it answers EPERM with the filter AND something else without it.
#      BOTH runs happen INSIDE a plain bubblewrap (no seccomp, every capability dropped, all namespaces new) and every call child-test makes
#      is KERNEL-SAFE (it cannot reach request_module() even without the filter); the calls that could make the host run modprobe are asserted
#      by the model check only (review ds_s6 F6-1). Nothing in this file makes a deliberately unfiltered unsafe call, on the host or inside.
#   3. the class table (REQUEST_MODULE_TRIGGERS): every CLOSED row names a mechanism that exists in the launcher; the dump prints the table.
# What is proven, and what is not (section 11.4.6): the program decides as the spec says for the grid points; whether bubblewrap passes the
#   filter on is proven by tests/test_fixture_containment_channels.sh. Syscalls outside the classes and the five policies are allowed
#   (RESIDUAL_ACCEPTANCE R1 in the launcher). Calls the kernel already refuses to an unprivileged process are listed as NOT DISCRIMINATING.
# Usage: bash tests/test_fixture_launch_filter.sh   Exit codes: 0 pass, 1 fail, 2 setup failure, 77 skip (libseccomp unusable).
# Dependencies: bash, python3, libseccomp.so.2.
set -u -o pipefail
export LC_ALL=C
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
L="$(cd "${HERE:?}/.." && pwd)/scripts/lib/fixture_launch.py"
MC="${HERE:?}/fixtures/bpf_model_check.py"
[ -f "$L" ] && [ -f "$MC" ] || { echo "setup: $L or $MC missing"; exit 2; }
/usr/bin/python3 -I "$L" selfcheck >/dev/null 2>&1; rc=$?
[ "$rc" != 77 ] || { echo "setup: libseccomp is not usable; nothing was run; reason=topology_unsupported"; exit 77; }
[ "$rc" = 0 ] || { echo "setup: selfcheck rc=$rc"; exit 2; }
[ "$(id -u)" != 0 ] || { echo "setup: refuses to run as root"; exit 2; }
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
BW="$(command -v bwrap)" || { echo "setup: bwrap missing; nothing was run; reason=topology_unsupported"; exit 77; }
# a plain sandbox for child-test: NO seccomp (so --control stays unfiltered), no capability, every namespace new, nothing of the host but /usr
CT() { "$BW" --unshare-all --cap-drop ALL --die-with-parent --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
    --ro-bind "$L" /fl.py --proc /proc --dev /dev --tmpfs /tmp --setenv PATH /usr/bin /usr/bin/python3 -I /fl.py "$@"; }
F="$(CT child-test)" || { echo "setup: child-test failed"; exit 2; }
C="$(CT child-test --control)" || { echo "setup: child-test --control failed"; exit 2; }
D="$(/usr/bin/python3 -I "$L" dump)" || exit 2
nden="$(grep -c '^  DENY ' <<<"$D")"
[ "$nden" -ge 60 ] && ok "dump: $nden syscalls are denied" || ko "dump: only $nden syscalls resolved (60 required)"

# ---- layer 1: the model check of the compiled program, and its mutants ----
MCOUT="$(/usr/bin/python3 -I "$MC" "$L" 2>&1)"; mrc=$?
if [ "$mrc" = 0 ] && grep -q '^RESULT ok$' <<<"$MCOUT"; then
    ok "model check: the compiled program equals the spec ($(grep -c 'MISMATCH 0 ' <<<"$MCOUT") sections with 0 mismatches; socket $(sed -n 's/^socket  *N \([0-9]*\) .*/\1/p' <<<"$MCOUT") grid points)"
else ko "model check: rc=$mrc $(grep -E 'MISMATCH [1-9]|RESULT|setup' <<<"$MCOUT" | head -3 | tr '\n' ' ')"; fi
for sec in socket socketpair setsockopt getsockopt ioctl fcntl; do
    grep -qE "^$sec  *N [0-9]+ ALLOW [1-9][0-9]* MISMATCH 0 " <<<"$MCOUT" && ok "model check: section $sec has allowed AND denied grid points and no mismatch" || ko "model check: section $sec is missing, empty or mismatching"
done
MD="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${MD:?}"' EXIT
mn=0
mutate() { # <name> <old> <new>: a launcher copy with ONE change must make the model check FAIL (run in the background; results collected below)
    mn=$((mn + 1))
    ( cp "$L" "$MD/$1.py" && /usr/bin/python3 -I -c '
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: print("ANCHOR-NOT-ONCE " + old[:70]); sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))' "$MD/$1.py" "$2" "$3" >"$MD/$1.anchor" 2>&1 || { echo "anchor" >"$MD/$1.res"; exit 0; }
      /usr/bin/python3 -I "$MC" "$MD/$1.py" >"$MD/$1.out" 2>&1; echo "$?" >"$MD/$1.res" ) &
    MUTS+=("$1")
}
MUTS=()
mutate af_netlink_allowed "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)" "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 16)"
mutate af_inet_allowed "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)" "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 2)"
mutate af_alg_allowed "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)" "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 38)"
mutate type_raw_allowed "SOCKET_ALLOWED_TYPES = (1, 2, 5)" "SOCKET_ALLOWED_TYPES = (1, 2, 3, 5)"
mutate type_seqpacket_dropped "SOCKET_ALLOWED_TYPES = (1, 2, 5)" "SOCKET_ALLOWED_TYPES = (1, 2)"
mutate protocol_6_allowed "SOCKET_ALLOWED_PROTOCOLS = (0,)" "SOCKET_ALLOWED_PROTOCOLS = (0, 6)"
mutate type_rules_dropped "    for mask, datum in complement_rules(SOCKET_ALLOWED_TYPES, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)" "    for mask, datum in []:  # type"
mutate protocol_rules_dropped "    for mask, datum in complement_rules(SOCKET_ALLOWED_PROTOCOLS, 32):  # protocol" "    for mask, datum in []:  # protocol"
mutate family_rules_8bit "    for mask, datum in complement_rules(SOCKET_ALLOWED_FAMILIES, 32):  # family: only AF_UNIX" "    for mask, datum in complement_rules(SOCKET_ALLOWED_FAMILIES, 8):  # family: only AF_UNIX"
mutate socketpair_unfiltered "    return {\"socket\": sock, \"socketpair\": sock, " "    return {\"socket\": sock, "
mutate setsockopt_unfiltered "\"setsockopt\": sockopt_rules(SETSOCKOPT_ALLOWED),
            " ""
mutate getsockopt_unfiltered "\"getsockopt\": sockopt_rules(GETSOCKOPT_ALLOWED), " ""
mutate ioctl_unfiltered "\"ioctl\": ioctl_rules(), " ""
mutate level_tcp_allowed "    for mask, datum in complement_rules((SOL_SOCKET,), 32):" "    for mask, datum in complement_rules((SOL_SOCKET, 6), 32):"
mutate level_rules_dropped "    for mask, datum in complement_rules((SOL_SOCKET,), 32):" "    for mask, datum in []:"
mutate option_bindtodevice_allowed "(\"SO_REUSEADDR\", 2), (\"SO_SNDBUF\", 7)" "(\"SO_REUSEADDR\", 2), (\"SO_BINDTODEVICE\", 25), (\"SO_SNDBUF\", 7)"
mutate option_rules_dropped "    for mask, datum in complement_rules([n for _name, n in allowed], 32):" "    for mask, datum in []:"
mutate getsockopt_extra_in_set "(\"SO_ACCEPTCONN\", 30), " "(\"SO_ACCEPTCONN\", 30), (\"SO_PEERSEC\", 31), "
mutate ioctl_tiocsetd_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"TIOCSETD\", 0x5423), "
mutate ioctl_tiocsti_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"TIOCSTI\", 0x5412), "
mutate ioctl_verity_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"FS_IOC_ENABLE_VERITY\", 0x40806685), "
mutate ioctl_rules_16bit "    return [((1, M, mask, datum),) for mask, datum in complement_rules([c for _n, c in IOCTL_ALLOWED], 32)]" "    return [((1, M, mask, datum),) for mask, datum in complement_rules([c for _n, c in IOCTL_ALLOWED], 16)]"
mutate ioctl_command_arg0 "    return [((1, M, mask, datum),) for mask, datum in complement_rules([c for _n, c in IOCTL_ALLOWED], 32)]" "    return [((0, M, mask, datum),) for mask, datum in complement_rules([c for _n, c in IOCTL_ALLOWED], 32)]"
mutate ioctl_siocgifbr_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"SIOCGIFBR\", 0x8940), "
mutate ioctl_siocgifvlan_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"SIOCGIFVLAN\", 0x8982), "
mutate ioctl_siocbraddbr_allowed "(\"TIOCGSID\", 0x5429), " "(\"TIOCGSID\", 0x5429), (\"SIOCBRADDBR\", 0x89A0), "
mutate level_rules_31bit "    for mask, datum in complement_rules((SOL_SOCKET,), 32):" "    for mask, datum in complement_rules((SOL_SOCKET,), 31):"
mutate af_vsock_allowed "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)" "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 40)"
mutate af_packet_allowed "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX,)" "SOCKET_ALLOWED_FAMILIES = (SOCKET_UNIX, 17)"
mutate protocol_253_allowed "SOCKET_ALLOWED_PROTOCOLS = (0,)" "SOCKET_ALLOWED_PROTOCOLS = (0, 253)"
mutate pidfd_getfd_dropped "\"process_madvise\", \"pidfd_getfd\"]" "\"process_madvise\"]"
mutate mount_setattr_dropped "\"fspick\", \"mount_setattr\"]" "\"fspick\"]"
mutate quotactl_fd_dropped "\"quotactl\", \"quotactl_fd\", \"syslog\"" "\"quotactl\", \"syslog\""
mutate kcmp_class_dropped "\"lookup_dcookie\", \"kcmp\"]" "\"lookup_dcookie\"]"
mutate flock_dropped "[\"flock\"]" "[]"
mutate io_setup_dropped "[\"io_setup\", \"io_destroy\"," "[\"io_destroy\","
mutate mq_open_dropped $'"mq_open", "mq_unlink", "mq_timedsend",\n      "mq_timedreceive"' $'"mq_unlink", "mq_timedsend",\n      "mq_timedreceive"'
mutate fcntl_policy_dropped "\"fcntl\": fcntl_rules()" "\"fcntl\": fcntl_rules()[:0]"
mutate fcntl_setlease_allowed "(\"F_SETLEASE\", 1024), " ""
mutate fcntl_notify_allowed "(\"F_NOTIFY\", 1026))" "(\"F_NOTIFY_OFF\", 1))"
mutate fcntl_ofd_setlk_allowed "(\"F_OFD_SETLK\", 37), " ""
mutate fcntl_setlk_allowed "(\"F_SETLK\", 6), " ""
mutate keyring_class_dropped "[\"add_key\", \"request_key\", \"keyctl\"]" "[\"add_key\", \"request_key\"]"
mutate bpf_class_dropped "\"perf_event_open\", \"bpf\", \"userfaultfd\", \"io_uring_setup\", \"io_uring_enter\", \"io_uring_register\", \"lookup_dcookie\"" "\"perf_event_open\", \"userfaultfd\", \"io_uring_setup\", \"io_uring_enter\", \"io_uring_register\", \"lookup_dcookie\""
wait
for m in "${MUTS[@]}"; do
    r="$(cat "$MD/$m.res" 2>/dev/null)"
    if [ "$r" = anchor ]; then ko "mutant $m: anchor is not exactly once in the launcher ($(cat "$MD/$m.anchor"))"
    elif [ "$r" = 0 ]; then ko "mutant $m SURVIVED: the compiled program still equals the spec"
    else ok "mutant $m is caught by the model check ($(grep -E 'MISMATCH [1-9]|ALLOWED|RESULT FAIL' "$MD/$m.out" | head -1 | cut -c1-90))"; fi
done

# ---- layer 2: child-test (the filter loaded into a child) ----
bad="$(awk 'NF==2 && $1 !~ /^(socket|socketpair|setsockopt|getsockopt|ioctl|fcntl)\(/ && $2 != "EPERM" {print $1"="$2}' <<<"$F" | tr '\n' ' ')"
[ -z "$bad" ] && ok "filtered: every denied syscall answers EPERM" || ko "filtered: not EPERM: $bad"
disc=0; nodisc=""
while read -r n e; do
    [ "$e" != SKIPPED ] || continue
    case "$n" in socket* | ioctl* | setsockopt* | getsockopt* | fcntl*) continue ;; esac
    f="$(awk -v n="$n" '$1==n{print $2}' <<<"$F")"
    if [ "$f" = EPERM ] && [ "$e" != EPERM ]; then disc=$((disc + 1)); else nodisc="$nodisc $n($e)"; fi
done <<<"$C"
[ "$disc" -ge 25 ] && ok "control: $disc calls answer EPERM only because of the filter (the unfiltered answer differs)" || ko "control: only $disc discriminating"
[ -z "$nodisc" ] || echo "note: NOT DISCRIMINATING on this host (the unfiltered kernel already answers EPERM, so these names are defence in depth and are NOT counted as proven):$nodisc"
res() { awk -v k="$2" 'index($0, k " ") == 1 {print $NF}' <<<"$1"; }  # result word of the line that starts with "<call> "
for fc in F_GETLK F_SETLK F_SETLKW F_OFD_GETLK F_OFD_SETLK F_OFD_SETLKW F_SETLEASE F_NOTIFY; do
    [ "$(res "$F" "fcntl($fc)")" = EPERM ] && ok "fcntl($fc) is denied" || ko "fcntl($fc) is not denied: $(grep -F "fcntl($fc)" <<<"$F")"
    [ -n "$(res "$C" "fcntl($fc)")" ] && [ "$(res "$C" "fcntl($fc)")" != EPERM ] && ok "control: fcntl($fc) is not EPERM without the filter (discriminating: $(res "$C" "fcntl($fc)"))" || ko "control: fcntl($fc) is EPERM or missing without the filter"
done
for fc in F_GETFD F_GETFL F_SETFD F_GETPIPE_SZ F_DUPFD_CLOEXEC; do
    r="$(res "$F" "fcntl($fc)")"; case "$r" in EPERM | "") ko "fcntl($fc) is not allowed: '$r'" ;; *) ok "fcntl($fc) is allowed ($r)" ;; esac
done
for io in SIOCGIFBR SIOCSIFBR SIOCBRADDBR SIOCBRDELBR SIOCBRADDIF SIOCBRDELIF SIOCGIFVLAN SIOCSIFVLAN SIOCGIFHWADDR SIOCETHTOOL SIOCGIFCONF; do
    [ "$(res "$F" "ioctl($io)")" = EPERM ] && ok "ioctl($io) is denied (reaches request_module)" || ko "ioctl($io) is not denied: $(grep -F "ioctl($io)" <<<"$F")"
    r="$(res "$C" "ioctl($io)")"; [ -n "$r" ] && [ "$r" != EPERM ] && ok "control: ioctl($io) is $r without the filter (discriminating)" || ko "control: ioctl($io) '$r'"
done
for call in socket socketpair; do
    for fam in AF_INET "AF_NETLINK|hi32" family255 family0x10001; do
        [ "$(res "$F" "$call($fam)")" = EPERM ] && ok "$call($fam) is denied" || ko "$call($fam) is not denied: $(grep -F "$call($fam)" <<<"$F")"
    done
    for c in "AF_UNIX" "AF_UNIX,DGRAM" "AF_UNIX,SEQPACKET" "AF_UNIX,STREAM|CLOEXEC|NONBLOCK"; do
        [ "$(res "$F" "$call($c)")" = OK ] && ok "$call($c) is allowed" || ko "$call($c) is not allowed: $(grep -F "$call($c)" <<<"$F")"
    done
    for c in "AF_UNIX,STREAM,253" "AF_UNIX,type10,0" "AF_UNIX,type11"; do
        [ "$(res "$F" "$call($c)")" = EPERM ] && ok "$call($c) is denied (an unknown protocol or type would run the host's modprobe)" || ko "$call($c) is not denied: $(grep -F "$call($c)" <<<"$F")"
    done
done
for fam in AF_NETLINK AF_INET family255; do
    [ "$(res "$C" "socket($fam)")" = EPERM ] && ko "control: socket($fam) is EPERM without the filter (not discriminating)" || ok "control: socket($fam) is allowed without the filter (so the denial above is the filter's)"
done
for c in SO_REUSEADDR SO_SNDBUF SO_KEEPALIVE; do
    grep -qE "^setsockopt\($c[^)]*\) OK$" <<<"$F" && ok "setsockopt($c) is allowed" || ko "setsockopt($c) is not allowed: $(grep -F "setsockopt($c" <<<"$F" | tr '\n' ' ')"
done
for c in TCP_AO_ADD_KEY TCP_MD5SIG TCP_ULP TCP_CONGESTION SO_ATTACH_FILTER SO_BINDTODEVICE SO_MARK SOL_TLS SOL_ALG SOL_IP SOL_IPV6; do
    grep -qE "^setsockopt\($c[^)]*\) EPERM$" <<<"$F" && ok "setsockopt($c) is denied" || ko "setsockopt($c) is not denied: $(grep -F "setsockopt($c" <<<"$F" | tr '\n' ' ')"
done
for c in TCP_AO_GET_KEYS SO_BINDTODEVICE SOL_ALG SO_PEERSEC; do grep -qE "^getsockopt\($c[^)]*\) EPERM$" <<<"$F" && ok "getsockopt($c) is denied" || ko "getsockopt($c) is not denied"; done
for c in SO_SNDBUF SO_TYPE SO_ERROR; do grep -qE "^getsockopt\($c[^)]*\) OK$" <<<"$F" && ok "getsockopt($c) is allowed" || ko "getsockopt($c) is not allowed: $(grep -F "getsockopt($c" <<<"$F" | tr '\n' ' ')"; done
for io in TIOCSTI TIOCLINUX TIOCCONS TIOCSETD FS_IOC_SET_ENCRYPTION_POLICY FS_IOC_ENABLE_VERITY SIOCGIFINDEX "TIOCSETD|hi32" "TIOCSTI|hi32"; do
    [ "$(res "$F" "ioctl($io)")" = EPERM ] && ok "ioctl($io) is denied" || ko "ioctl($io) is not denied: $(grep -F "ioctl($io)" <<<"$F")"
done
for io in TCGETS TIOCGWINSZ FIONREAD FIONBIO FICLONE "TCGETS|hi32"; do
    r="$(res "$F" "ioctl($io)")"
    case "$r" in EPERM | "") ko "ioctl($io) is not allowed: '$r'" ;; *) ok "ioctl($io) is allowed (the driver's own answer: $r)" ;; esac
done
[ "$(res "$C" "ioctl(TIOCSETD)")" != EPERM ] && ok "control: TIOCSETD is not EPERM without the filter (discriminating: $(res "$C" 'ioctl(TIOCSETD)'))" || ko "control TIOCSETD is EPERM without the filter"

# ---- layer 3: the class table ----
grep -q '^KNOWN_UNCOVERED ' <<<"$D" && ok "dump prints the KNOWN_UNCOVERED list" || ko "dump has no KNOWN_UNCOVERED list"
# ds_s7 F7-4/F7-7: the dump prints CLOSED_SHARED too, and every member of the kernel's per-user accounting (struct user_struct / struct ucounts, the fields
# the launcher says it enumerated) is NAMED in CLOSED_SHARED or KNOWN_UNCOVERED (a literal list in this test, not read from the launcher)
grep -q '^CLOSED_SHARED ' <<<"$D" && ok "dump prints the CLOSED_SHARED list" || ko "dump has no CLOSED_SHARED list"
for tok in "process count" sigpending epoll_watches mq_bytes locked_shm locked_vm unix_inflight pipe_bufs nr_watches inotify fanotify RLIMIT_NPROC RLIMIT_MEMLOCK TIME_NAMESPACES "namespace counts" aio-nr; do
    if grep -E '^(CLOSED_SHARED|KNOWN_UNCOVERED) ' <<<"$D" | grep -qi -- "$tok"; then ok "accounting member '$tok' is named in CLOSED_SHARED or KNOWN_UNCOVERED"; else ko "accounting member '$tok' is in neither CLOSED_SHARED nor KNOWN_UNCOVERED"; fi
done
nt="$(grep -c '^TRIGGER ' <<<"$D")"; nr="$(grep -c '^RESIDUAL ' <<<"$D")"
[ "$nt" -ge 17 ] && [ "$nr" -ge 2 ] && ok "dump prints the class enumeration ($nt trigger rows, $nr residual acceptances)" || ko "dump: $nt trigger rows, $nr residual rows"
nclosed="$(grep -c '^TRIGGER .* CLOSED ' <<<"$D")"
[ "$nclosed" -ge 15 ] && ok "class table: $nclosed rows are CLOSED, each with a mechanism" || ko "class table: only $nclosed CLOSED rows"
grep -q '^TRIGGER T16 .*OPEN-HOST' <<<"$D" && grep -q '^TRIGGER T17 .*RESIDUAL' <<<"$D" && ok "class table: binfmt (T16) and 'any other call site' (T17) are listed as open, not claimed closed" || ko "class table: T16/T17 are not listed as open"
/usr/bin/python3 -I - "$L" <<'PY' && ok "class table: every CLOSED row names a mechanism that exists (CLASS name / POLICY syscall / CAPABILITY)" || ko "class table: a CLOSED row names a mechanism that does not exist"
import importlib.util, re, sys
sp = importlib.util.spec_from_file_location("fl", sys.argv[1]); fl = importlib.util.module_from_spec(sp); sp.loader.exec_module(fl)
classes = {c for c, _w, _n in fl.CLASSES}; pol = set(fl.policies())
bad = []
for tid, _alias, _how, state, mech in fl.REQUEST_MODULE_TRIGGERS:
    if state != "CLOSED": continue
    kind = mech.split()[0]
    if kind not in fl.MECHANISMS: bad.append((tid, "kind " + kind)); continue
    if kind == "CLASS" and mech.split()[1] not in classes: bad.append((tid, mech))
    if kind == "POLICY" and not all(n in pol for n in re.split(r"[+ ]", mech.split(None, 1)[1].split(" + ")[0]) if n): bad.append((tid, mech))
print(bad); sys.exit(1 if bad else 0)
PY
# ---- layer 4: close_fds (review ds_s5 F5-4 / MR5-2): a descriptor ABOVE a lowered soft RLIMIT_NOFILE is still closed ----
# A child python opens fds 3, 150 and 4000, lowers the soft limit to 100 (below two of them), calls the launcher's close_fds() and reports which
# survive. Only the child's own descriptors are touched; nothing is signalled.
FDCHILD='import importlib.util, os, resource, sys
sp = importlib.util.spec_from_file_location("fl", sys.argv[1]); fl = importlib.util.module_from_spec(sp); sp.loader.exec_module(fl)
base = os.open("/dev/null", os.O_RDONLY)
for t in (150, 4000): os.dup2(base, t)
hard = resource.getrlimit(resource.RLIMIT_NOFILE)[1]
resource.setrlimit(resource.RLIMIT_NOFILE, (100, hard))
fl.close_fds()
alive = []
for n in (base, 150, 4000):
    try: os.fstat(n); alive.append(n)
    except OSError: pass
print("ALIVE %s" % alive)'
fdrun() { /usr/bin/python3 -I -c "$FDCHILD" "$1" 2>&1 | tail -1; }
[ "$(fdrun "$L")" = "ALIVE []" ] && ok "close_fds: descriptors 3, 150 and 4000 are closed with the soft limit lowered to 100 (below two of them)" || ko "close_fds: $(fdrun "$L")"
cp "$L" "$MD/fd1.py" && /usr/bin/python3 -I -c '
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
old = "            if n.isdigit() and int(n) > 2:"
assert s.count(old) == 1
open(p, "w", encoding="utf-8").write(s.replace(old, "            if False:", 1))' "$MD/fd1.py" && r="$(fdrun "$MD/fd1.py")"
case "$r" in "ALIVE []") ko "mutant MR5-2 (the /proc/self/fd walk removed) SURVIVED" ;; ALIVE*) ok "mutant MR5-2 (the /proc/self/fd walk removed) is caught: $r" ;; *) ko "mutant MR5-2: $r" ;; esac
cp "$L" "$MD/fd2.py" && /usr/bin/python3 -I -c '
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
old = "    os.closerange(3, soft if 0 < soft < (1 << 24) else (1 << 24))"
assert s.count(old) == 1
open(p, "w", encoding="utf-8").write(s.replace(old, "    pass", 1))' "$MD/fd2.py"
# without the closerange the walk alone still closes them (defence in depth): the mutant is EQUIVALENT for the outcome and is listed as such
[ "$(fdrun "$MD/fd2.py")" = "ALIVE []" ] && ok "equivalent mutant (closerange removed): the /proc walk alone closes every descriptor (the two steps are redundant on Linux; closerange is the fast path)" || ko "closerange mutant: $(fdrun "$MD/fd2.py")"
cp "$L" "$MD/fd3.py" && /usr/bin/python3 -I -c '
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
old = "    os.closerange(3, soft if 0 < soft < (1 << 24) else (1 << 24))"
assert s.count(old) == 1
new = "    os.closerange(3, 100)"
s = s.replace(old, new, 1)
old2 = "            if n.isdigit() and int(n) > 2:"
open(p, "w", encoding="utf-8").write(s.replace(old2, "            if False:", 1))' "$MD/fd3.py"
r="$(fdrun "$MD/fd3.py")"; case "$r" in "ALIVE []") ko "mutant (closerange(3,100) and no walk) SURVIVED" ;; ALIVE*) ok "mutant (closerange fixed at 100, no walk) is caught: $r" ;; *) ko "fd3: $r" ;; esac

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
