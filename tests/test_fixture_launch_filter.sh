#!/usr/bin/env bash
# test_fixture_launch_filter.sh - unit test of the seccomp deny list in scripts/lib/fixture_launch.py (no sandbox needed)
#
# Purpose
#   `fixture_launch.py child-test` loads the filter into ITSELF and makes every denied call with zero arguments; `--control` makes the
#   same calls WITHOUT the filter for the calls that are harmless when unfiltered. A name is proven to be filtered only when it
#   answers EPERM with the filter AND something other than EPERM without it (otherwise the EPERM could come from the kernel).
#   Socket families (also with the upper 32 bits set, which the kernel ignores) and the terminal ioctls are checked the same way.
# What is proven, and what is not (section 11.4.6): the listed calls are denied in a process that loads this filter; whether bubblewrap
#   passes the filter on is proven by tests/test_fixture_containment_channels.sh. Calls not in CLASSES are allowed (a denylist).
# Calls the kernel already refuses to an unprivileged process on this host are listed as NOT DISCRIMINATING in a note and are not counted.
# Usage: bash tests/test_fixture_launch_filter.sh   Exit codes: 0 pass, 1 fail, 2 setup failure, 77 skip (libseccomp unusable).
# Dependencies: bash, python3, libseccomp.so.2.
set -u -o pipefail
export LC_ALL=C
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
L="$(cd "${HERE:?}/.." && pwd)/scripts/lib/fixture_launch.py"
[ -f "$L" ] || { echo "setup: $L missing"; exit 2; }
/usr/bin/python3 -I "$L" selfcheck >/dev/null 2>&1; rc=$?
[ "$rc" != 77 ] || { echo "setup: libseccomp is not usable; nothing was run; reason=topology_unsupported"; exit 77; }
[ "$rc" = 0 ] || { echo "setup: selfcheck rc=$rc"; exit 2; }
[ "$(id -u)" != 0 ] || { echo "setup: refuses to run as root"; exit 2; }
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
F="$(/usr/bin/python3 -I "$L" child-test)" || { echo "setup: child-test failed"; exit 2; }
C="$(/usr/bin/python3 -I "$L" child-test --control)" || { echo "setup: child-test --control failed"; exit 2; }
D="$(/usr/bin/python3 -I "$L" dump)" || exit 2
nden="$(grep -c '^  DENY ' <<<"$D")"
[ "$nden" -ge 60 ] && ok "dump: $nden syscalls are denied" || ko "dump: only $nden syscalls resolved (60 required)"
bad="$(awk 'NF==2 && $1 !~ /^(socket|ioctl)\(/ && $2 != "EPERM" {print $1"="$2}' <<<"$F" | tr '\n' ' ')"
[ -z "$bad" ] && ok "filtered: every denied syscall answers EPERM" || ko "filtered: not EPERM: $bad"
# discriminating subset: names that answer something else without the filter
disc=0; nodisc=""
while read -r n e; do
    [ "$e" != SKIPPED ] || continue
    case "$n" in socket* | ioctl*) continue ;; esac
    f="$(awk -v n="$n" '$1==n{print $2}' <<<"$F")"
    if [ "$f" = EPERM ] && [ "$e" != EPERM ]; then disc=$((disc + 1)); else nodisc="$nodisc $n($e)"; fi
done <<<"$C"
[ "$disc" -ge 25 ] && ok "control: $disc calls answer EPERM only because of the filter (the unfiltered answer differs)" || ko "control: only $disc discriminating"
[ -z "$nodisc" ] || echo "note: NOT DISCRIMINATING on this host (the unfiltered kernel already answers EPERM, so these names are defence in depth and are NOT counted as proven):$nodisc"
for fam in AF_NETLINK AF_VSOCK AF_PACKET AF_ALG "AF_NETLINK|hi32"; do
    grep -qx "socket($fam) EPERM" <<<"$F" && ok "socket($fam) is denied" || ko "socket($fam) is not denied: $(grep -F "socket($fam)" <<<"$F")"
    [ "$fam" = AF_NETLINK ] && { grep -qx "socket($fam) EPERM" <<<"$C" && ko "control: socket(AF_NETLINK) is EPERM without the filter (not discriminating)" || ok "control: socket(AF_NETLINK) is allowed without the filter"; }
done
for fam in AF_UNIX AF_INET; do grep -qx "socket($fam) OK" <<<"$F" && ok "socket($fam) is still allowed" || ko "socket($fam) is not allowed: $(grep -F "socket($fam)" <<<"$F")"; done
for io in TIOCSTI TIOCLINUX TIOCCONS "TIOCSTI|hi32"; do
    grep -qx "ioctl($io) EPERM" <<<"$F" && ok "ioctl($io) is denied" || ko "ioctl($io) is not denied: $(grep -F "ioctl($io)" <<<"$F")"
done
grep -qx "ioctl(TIOCSTI) ENOTTY" <<<"$C" && ok "control: TIOCSTI answers ENOTTY without the filter (discriminating)" || ko "control TIOCSTI: $(grep -F 'ioctl(TIOCSTI)' <<<"$C")"
grep -qx "ioctl(TIOCGWINSZ) ENOTTY" <<<"$F" && ok "ioctl(TIOCGWINSZ) is not denied (the filter is not a blanket ioctl deny)" || ko "TIOCGWINSZ: $(grep -F 'TIOCGWINSZ)' <<<"$F")"
grep -q '^KNOWN_UNCOVERED ' <<<"$D" && ok "dump prints the KNOWN_UNCOVERED list" || ko "dump has no KNOWN_UNCOVERED list"
# unknown protocol / type on an allowed family (review ds_s4 F4-3): EPERM in the filtered process; the control run skips them (unfiltered they run the host's modprobe)
for c in "AF_INET,STREAM,253" "AF_INET,STREAM,254" "AF_INET6,DGRAM,253" "AF_INET,type100,0" "AF_UNIX,STREAM,253"; do
    grep -qx "socket($c) EPERM" <<<"$F" && ok "socket($c) is denied (an unknown protocol or type would run the host's modprobe)" || ko "socket($c) is not denied: $(grep -F "socket($c)" <<<"$F")"
    grep -qx "socket($c) SKIPPED" <<<"$C" || [ "$c" = "AF_UNIX,STREAM,253" ] || ko "control: socket($c) was not skipped (it must never run unfiltered here)"
done
for c in "AF_INET,STREAM,TCP" "AF_INET,DGRAM,UDP" "AF_INET6,STREAM,0"; do grep -qx "socket($c) OK" <<<"$F" && ok "socket($c) is still allowed" || ko "socket($c) is not allowed: $(grep -F "socket($c)" <<<"$F")"; done
# the WHOLE rule set, by property (review ds_s4 F4-5): a pure model of the rules (no system call) against an independent spec written here.
# Spec: allowed iff (family 1 and protocol 0) or (family 2/10 and ((type&15)==1 and protocol in {0,6} or (type&15)==2 and protocol in {0,17})).
# Every family 0..255 (plus large ones and stray high bits), type 0..40 and a protocol grid is compared; one mismatch is a FAIL.
SPEC_PY='import importlib.util, sys
sp = importlib.util.spec_from_file_location("fl", sys.argv[1]); fl = importlib.util.module_from_spec(sp); sp.loader.exec_module(fl)
rules = fl.socket_rules()
def i32(x):
    x &= 0xFFFFFFFF
    return x - (1 << 32) if x & 0x80000000 else x
def spec_allowed(f, t, p):
    f, t, p = i32(f), i32(t), i32(p)
    if f == 1: return p == 0
    if f in (2, 10): return ((t & 15) == 1 and p in (0, 6)) or ((t & 15) == 2 and p in (0, 17))
    return False
fams = list(range(256)) + [256, 1 << 16, 1 << 31, 0xFFFFFFFF, (1 << 32) | 1, (1 << 32) | 2, (1 << 32) | 10, (1 << 32) | 16, (1 << 32) | 29]
types = list(range(41)) + [0x800 | 1, 0x80000 | 2, 0x80800 | 2, 0xFFFFFFFF]
protos = list(range(300)) + [65535, 1 << 31, 0xFFFFFFFF, (1 << 32) | 6, (1 << 32) | 253]
bad, n, nallow = [], 0, 0
for f in fams:
    for t in types:
        for p in protos:
            d = fl.model_denied(rules, (f, t, p)); a = spec_allowed(f, t, p); n += 1; nallow += a
            if d == a and len(bad) < 5: bad.append((f, t, p, "denied" if d else "allowed"))
print("N %d ALLOW %d MISMATCH %d %s" % (n, nallow, len(bad), bad))'
sweep() { /usr/bin/python3 -I -c "$SPEC_PY" "$1" 2>&1 || echo "error"; }
SW="$(sweep "$L")"
case "$SW" in "N "*" MISMATCH 0 []") ok "socket policy (whole rule set): the model equals the independent spec on ${SW#N } grid points; every family 0..255, type and protocol not named is denied" ;; *) ko "socket policy model vs spec: $SW" ;; esac
# property-derived mutants of the rule set (copies of the launcher in a scratch dir; each must make the model DIFFER from the spec)
MD="$(mktemp -d)" || exit 2
mutate() { # <name> <old> <new>
    cp "$L" "$MD/m.py" && /usr/bin/python3 -I -c '
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: print("anchor not exactly once: " + old[:60]); sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))' "$MD/m.py" "$2" "$3" || { ko "mutant $1: anchor"; return; }
    r="$(sweep "$MD/m.py")"
    case "$r" in "N "*" MISMATCH 0 []") ko "socket-policy mutant $1 SURVIVED: the model still equals the spec" ;; *) ok "socket-policy mutant $1 is caught ($(cut -c1-90 <<<"$r"))" ;; esac
}
mutate af_can_allowed "SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES" "SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES + (29,)"
mutate af_netlink_allowed "SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES" "SOCKET_ALLOWED = (SOCKET_UNIX,) + SOCKET_IP_FAMILIES + (16,)"
mutate sctp_proto_allowed "SOCKET_IP_PAIRS = ((1, (0, 6)), (2, (0, 17)))" "SOCKET_IP_PAIRS = ((1, (0, 6, 132)), (2, (0, 17)))"
mutate raw_type_allowed "SOCKET_IP_PAIRS = ((1, (0, 6)), (2, (0, 17)))" "SOCKET_IP_PAIRS = ((1, (0, 6)), (2, (0, 17)), (3, (0,)))"
mutate protocol_rules_dropped "        for mask, datum in complement_rules(ip_protos, 32):  # protocol" "        for mask, datum in []:  # protocol"
mutate type_rules_dropped "        for mask, datum in complement_rules(ip_types, 4):  # type, on its low 4 bits (SOCK_TYPE_MASK)" "        for mask, datum in []:  # type"
mutate pair_rules_dropped "                if p not in ps:" "                if False:"
mutate unix_protocol_open "    for mask, datum in complement_rules((0,), 32):  # AF_UNIX: protocol 0 only" "    for mask, datum in []:  # AF_UNIX"
mutate family_high_bits_open "    for mask, datum in complement_rules(SOCKET_ALLOWED, 32):  # family" "    for mask, datum in complement_rules(SOCKET_ALLOWED, 6):  # family"
rm -rf -- "${MD:?}"
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
