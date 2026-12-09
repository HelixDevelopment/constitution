#!/usr/bin/env python3
"""test_precheck_mem_cap_host_adaptive.py - the shellcheck memory cap of precheck_pack_run is DERIVED from the host
(operator mandate 2026-12-09, §12.6): min(DEFAULT_MEM_CAP_MIB, 60% of MemTotal). A fixed 8192 MiB cap is above the
whole RAM of a small host (no protection at all) and so the cap must follow the host.
Usage: python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py   Exit 0 pass / 1 fail.
Paired mutation: run with HC_MUT=1 to apply an in-memory mutation (cap ignores the host) - the test MUST fail."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "review", "lib"))
import precheck_pack_run as g  # noqa: E402

if os.environ.get("HC_MUT") == "1":
    g.default_mem_cap_mib = lambda mem_total_kb=None: g.DEFAULT_MEM_CAP_MIB  # mutation: host ignored

fails = 0


def check(name, got, want):
    global fails
    if got != want:
        fails += 1
        print(f"FAIL {name}: got {got} want {want}")
    else:
        print(f"ok   {name}")


GIB_KB = 1048576
fn = getattr(g, "default_mem_cap_mib", None)
if fn is None:
    print("FAIL default_mem_cap_mib missing (cap is a literal)")
    sys.exit(1)
check("weak 4 GiB host -> 60% = 2457 MiB", fn(4 * GIB_KB), 2457)
check("30 GiB host -> capped at 8192", fn(30 * GIB_KB), 8192)
check("1 TiB host -> capped at 8192", fn(1024 * GIB_KB), 8192)
check("12 GiB host -> 7372", fn(12 * GIB_KB), 7372)
live = fn()
ok = isinstance(live, int) and 1 <= live <= g.DEFAULT_MEM_CAP_MIB
check("live host value in range", ok, True)
with open("/proc/meminfo") as fh:
    tot = int([ln.split()[1] for ln in fh if ln.startswith("MemTotal:")][0])
check("live value never above 60% of live MemTotal", live * 1024 <= tot * 60 // 100 + 1024, True)
print(f"precheck mem cap: {fails} failed")
sys.exit(1 if fails else 0)
