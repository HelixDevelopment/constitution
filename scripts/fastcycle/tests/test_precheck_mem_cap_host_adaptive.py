#!/usr/bin/env python3
"""test_precheck_mem_cap_host_adaptive.py - the shellcheck memory cap of precheck_pack_run is DERIVED from the host
(operator mandate 2026-12-09, §12.6): min(DEFAULT_MEM_CAP_MIB, 60% of MemTotal). A fixed 8192 MiB cap is above the
whole RAM of a small host (no protection at all) and so the cap must follow the host.
Usage: python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py   Exit 0 pass / 1 fail.
Paired mutations: HC_MUT=1 (cap ignores the host), 2 (unreadable host -> upper clamp), 3 (cgroup limit ignored),
4 (cgroup ancestors not walked), 5 (CLI ceiling back to the literal) - each MUST make the test fail."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "review", "lib"))
import precheck_pack_run as g  # noqa: E402

SRC_PATH = os.path.join(HERE, "..", "review", "lib", "precheck_pack_run.py")
with open(SRC_PATH, encoding="utf-8") as _fh:
    SRC = _fh.read()
# source-level mutations (review r1 F14/F15): each edit is applied to the module SOURCE and re-executed in memory
_SRC_MUTS = {
    "2": ("            return FALLBACK_MEM_CAP_MIB\n", "            return DEFAULT_MEM_CAP_MIB\n"),   # unreadable host -> upper clamp
    "3": ("                mem_total_kb = min(mem_total_kb, cg)\n", "                pass\n"),       # cgroup limit ignored
    "4": ("never loop)\n        d = os.path.dirname(d)\n", "never loop)\n        return lim\n"),                              # ancestors not walked
    "5": ('("shellcheck_memory_cap_mib", default_mem_cap_mib())', '("shellcheck_memory_cap_mib", DEFAULT_MEM_CAP_MIB)'),
}
_mut = os.environ.get("HC_MUT", "")
if _mut == "1":
    g.default_mem_cap_mib = lambda mem_total_kb=None: g.DEFAULT_MEM_CAP_MIB  # mutation: host ignored
elif _mut in _SRC_MUTS:
    _a, _b = _SRC_MUTS[_mut]
    if SRC.count(_a) != 1:
        print(f"MUTATION ANCHOR not unique ({SRC.count(_a)}x): {_a!r}")
        sys.exit(2)
    SRC = SRC.replace(_a, _b)
    exec(compile(SRC, SRC_PATH, "exec"), g.__dict__)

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
# review F14: an unmeasurable host gets the small conservative cap, never the 8192 upper clamp
import builtins  # noqa: E402
_real_open = builtins.open


def _no_meminfo(path, *a, **k):
    if str(path) == "/proc/meminfo":
        raise OSError("simulated unreadable meminfo")
    return _real_open(path, *a, **k)


# the live (no-argument) call applies the cgroup chain limit: with a 4 GiB ancestor limit the cap is 60% of 4 GiB
_real_cg = g._cgroup_mem_limit_kb
g._cgroup_mem_limit_kb = lambda *a, **k: 4 * GIB_KB
try:
    check("live call capped by the cgroup chain limit (4 GiB -> 2457)", fn() if tot >= 4 * GIB_KB else 2457, 2457)
finally:
    g._cgroup_mem_limit_kb = _real_cg
builtins.open = _no_meminfo
try:
    check("unreadable MemTotal -> conservative fallback, never the upper clamp", fn(), g.FALLBACK_MEM_CAP_MIB)
finally:
    builtins.open = _real_open
check("fallback is below the upper clamp", g.FALLBACK_MEM_CAP_MIB < g.DEFAULT_MEM_CAP_MIB, True)
# cgroup v2 chain: the limit on an ANCESTOR wins; a malformed limit file raises (never guessed)
import tempfile  # noqa: E402
with tempfile.TemporaryDirectory() as td:
    os.makedirs(os.path.join(td, "cg", "app.slice", "s.scope"))
    with _real_open(os.path.join(td, "proc"), "w") as fh:
        fh.write("0::/app.slice/s.scope\n")
    with _real_open(os.path.join(td, "cg", "app.slice", "memory.max"), "w") as fh:
        fh.write(str(4 * GIB_KB * 1024) + "\n")
    with _real_open(os.path.join(td, "cg", "app.slice", "s.scope", "memory.high"), "w") as fh:
        fh.write("max\n")
    check("cgroup ancestor limit read (4 GiB)", g._cgroup_mem_limit_kb(os.path.join(td, "cg"), os.path.join(td, "proc")), 4 * GIB_KB)
    with _real_open(os.path.join(td, "cg", "app.slice", "memory.max"), "w") as fh:
        fh.write("garbage\n")
    try:
        g._cgroup_mem_limit_kb(os.path.join(td, "cg"), os.path.join(td, "proc"))
        check("malformed cgroup limit raises", False, True)
    except ValueError:
        check("malformed cgroup limit raises", True, True)
# the CLI ceiling (B1: a cap may be lowered, never raised) is the host-derived cap, not the 8192 literal
# source check (honest: grep-shaped, the CLI path itself is not driven here) on the same text the mutations edit
check("CLI ceiling uses default_mem_cap_mib()", '("shellcheck_memory_cap_mib", default_mem_cap_mib())' in SRC, True)
print(f"precheck mem cap: {fails} failed")
sys.exit(1 if fails else 0)
