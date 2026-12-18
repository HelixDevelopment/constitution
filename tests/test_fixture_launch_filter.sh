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
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
