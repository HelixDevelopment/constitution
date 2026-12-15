#!/usr/bin/env python3
"""test_precheck_mem_cap_host_adaptive.py - the shellcheck memory cap of precheck_pack_run is DERIVED from the host
(operator mandate 2026-12-09, §12.6): min(DEFAULT_MEM_CAP_MIB, 60% of min(MemTotal, the cgroup v2 limit over this
process's chain)). A fixed 8192 MiB cap is above the whole RAM of a small host (no protection at all), so the cap must
follow the host. The dispatch-readiness check of a BUILT pack uses the host-independent upper clamp instead (review r5:
a pack linted with 8192 on a large host was refused by a verifier running in a smaller scope - a false refusal).

Usage: python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py              run the checks (exit 0/1)
       python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py --mutations  run every paired mutation in
                                                                                           a child process; exit 0 only
                                                                                           when every one is KILLED
Paired mutations (HC_MUT=<id>, each MUST make the checks fail):
  1    cap ignores the host                    2    unreadable host -> upper clamp
  3    cgroup limit ignored                    4    cgroup ancestors not walked
  5    CLI ceiling back to the 8192 literal    P-1  chain limit: last level wins instead of the minimum (review r5)
  P-2  memory.high ignored (review r5)         P-3  readiness ceiling back to the VERIFIER host's cap (review r5 finding)
  P-4  60% -> 90% (own)                        P-5  CLI ceiling check accepts a raised cap (own)
Exit: 0 pass, 1 fail, 2 mutation anchor not unique.
"""
import builtins
import contextlib
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, "..", "review", "lib")
sys.path.insert(0, LIB)
import precheck_pack_run as g  # noqa: E402
import precheck_pack_build_run as br  # noqa: E402

SRC_PATH = os.path.join(LIB, "precheck_pack_run.py")
BR_PATH = os.path.join(LIB, "precheck_pack_build_run.py")
ORACLE_PATH = os.path.join(HERE, "..", "..", "lib", "test_host_capacity_oracle.py")
# source-level mutations (review r1 F14/F15): each edit is applied to the module SOURCE and re-executed in memory
_SRC_MUTS = {
    "2": (SRC_PATH, "            return FALLBACK_MEM_CAP_MIB\n", "            return DEFAULT_MEM_CAP_MIB\n"),
    "3": (SRC_PATH, "                mem_total_kb = min(mem_total_kb, cg)\n", "                pass\n"),
    "4": (SRC_PATH, "never loop)\n        d = os.path.dirname(d)\n", "never loop)\n        return lim\n"),
    "5": (SRC_PATH, '("shellcheck_memory_cap_mib", default_mem_cap_mib())', '("shellcheck_memory_cap_mib", DEFAULT_MEM_CAP_MIB)'),
    "P-1": (SRC_PATH, "lim = int(v) // 1024 if lim is None else min(lim, int(v) // 1024)", "lim = int(v) // 1024"),
    "P-2": (SRC_PATH, 'for f in ("memory.max", "memory.high"):', 'for f in ("memory.max",):'),
    "P-3": (BR_PATH, '"memory_cap_mib": gate.DEFAULT_MEM_CAP_MIB, "max_lines"',
            '"memory_cap_mib": gate.default_mem_cap_mib(), "max_lines"'),
    "P-4": (SRC_PATH, "int(mem_total_kb) * 60 // 100 // 1024", "int(mem_total_kb) * 90 // 100 // 1024"),
    "P-5": (SRC_PATH, '''        if v is not None and not 0 < v <= ceiling:
            print(f\'\'\'precheck_pack: --{name.replace("_", "-")} must be in 1..''',
            '''        if v is not None and not 0 < v:
            print(f\'\'\'precheck_pack: --{name.replace("_", "-")} must be in 1..'''),
}
MUT_IDS = ["1"] + list(_SRC_MUTS)

if len(sys.argv) == 2 and sys.argv[1] == "--mutations":
    survived = 0
    for mid in MUT_IDS:
        r = subprocess.run([sys.executable, os.path.abspath(__file__)], env=dict(os.environ, HC_MUT=mid),
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600)  # host-limit: test-fixture bound of one mutant re-run of this test
        state = {0: "SURVIVED", 1: "KILLED  ", 2: "BROKEN  "}.get(r.returncode, "BROKEN  ")
        survived += state != "KILLED  "
        print(f"{state} HC_MUT={mid}")
    c = subprocess.run([sys.executable, os.path.abspath(__file__)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("CONTROL unmutated passes" if c.returncode == 0 else "CONTROL FAILED")
    print(f"mutations: {len(MUT_IDS) - survived} killed, {survived} survived or broken")
    sys.exit(0 if survived == 0 and c.returncode == 0 else 1)

_mut = os.environ.get("HC_MUT", "")
if _mut == "1":
    g.default_mem_cap_mib = lambda mem_total_kb=None: g.DEFAULT_MEM_CAP_MIB  # mutation: host ignored
elif _mut in _SRC_MUTS:
    _path, _a, _b = _SRC_MUTS[_mut]
    with open(_path, encoding="utf-8") as _fh:
        _src = _fh.read()
    if _src.count(_a) != 1:
        print(f"MUTATION ANCHOR not unique ({_src.count(_a)}x): {_a!r}")
        sys.exit(2)
    exec(compile(_src.replace(_a, _b), _path, "exec"), (g if _path == SRC_PATH else br).__dict__)
elif _mut:
    print(f"unknown HC_MUT {_mut!r}")
    sys.exit(2)

fails = 0
_real_open = builtins.open


def check(name, got, want):
    global fails
    if got != want:
        fails += 1
        print(f"FAIL {name}: got {got!r} want {want!r}")
    else:
        print(f"ok   {name}")


def _w(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with _real_open(path, "w") as fh:
        fh.write(text)


GIB_KB = 1048576
GIB = GIB_KB * 1024
fn = getattr(g, "default_mem_cap_mib", None)
if fn is None:
    print("FAIL default_mem_cap_mib missing (cap is a literal)")
    sys.exit(1)
check("weak 4 GiB host -> 60% = 2457 MiB", fn(4 * GIB_KB), 2457)
check("30 GiB host -> capped at 8192", fn(30 * GIB_KB), 8192)
check("1 TiB host -> capped at 8192", fn(1024 * GIB_KB), 8192)
check("12 GiB host -> 7372", fn(12 * GIB_KB), 7372)
live = fn()
check("live host value in range", isinstance(live, int) and 1 <= live <= g.DEFAULT_MEM_CAP_MIB, True)
with open("/proc/meminfo") as fh:
    tot = int([ln.split()[1] for ln in fh if ln.startswith("MemTotal:")][0])
check("live value never above 60% of live MemTotal", live * 1024 <= tot * 60 // 100 + 1024, True)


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

with tempfile.TemporaryDirectory() as td:
    cg, proc = os.path.join(td, "cg"), os.path.join(td, "proc")
    _w(proc, "0::/app.slice/s.scope\n")
    _w(os.path.join(cg, "app.slice", "memory.max"), str(4 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit
    _w(os.path.join(cg, "app.slice", "s.scope", "memory.high"), "max\n")
    check("cgroup ancestor limit read (4 GiB)", g._cgroup_mem_limit_kb(cg, proc), 4 * GIB_KB)
    _w(os.path.join(cg, "app.slice", "memory.max"), "garbage\n")
    try:
        g._cgroup_mem_limit_kb(cg, proc)
        check("malformed cgroup limit raises", False, True)
    except ValueError:
        check("malformed cgroup limit raises", True, True)
    # review r5 (P-1 / P-2): THREE limited levels, the DEEPEST smallest, and memory.high below memory.max on that
    # level. A walk where the last level read wins returns the outermost value (16 GiB); one that ignores memory.high
    # returns the deepest memory.max (6 GiB); the right answer is the deepest memory.high (2 GiB).
    cg2 = os.path.join(td, "cg2")
    _w(os.path.join(cg2, "user.slice", "memory.max"), str(16 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit
    _w(os.path.join(cg2, "user.slice", "app.slice", "memory.max"), str(8 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit
    _w(os.path.join(cg2, "user.slice", "app.slice", "memory.high"), "max\n")
    _w(os.path.join(cg2, "user.slice", "app.slice", "s.scope", "memory.max"), str(6 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit
    _w(os.path.join(cg2, "user.slice", "app.slice", "s.scope", "memory.high"), str(2 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit
    _w(proc, "0::/user.slice/app.slice/s.scope\n")
    check("P-1/P-2 deepest memory.high below its memory.max binds over three limited levels",
          g._cgroup_mem_limit_kb(cg2, proc), 2 * GIB_KB)
    # cross-implementation property: on every generated chain the shell library's oracle accepts, the gate's own walk
    # gives the same memory limit (one contract, two implementations, review r5 class-wide closure)
    spec = importlib.util.spec_from_file_location("hc_oracle", ORACLE_PATH)
    oracle = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(oracle)
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        oracle.gen(20261215, os.path.join(td, "prop"), 40)  # host-limit: test-fixture seed and case count
    compared = mismatched = 0
    for line in buf.getvalue().splitlines():
        root, rel = line.split("\t")
        want = oracle.walk(root, rel, "memory")
        if want is None:
            continue   # the oracle refuses (malformed / unreadable): out of this comparison's scope
        want_lim = None if want.split()[0] == "max" else int(want.split()[0])
        _w(proc, "0::" + rel + "\n")
        try:
            got = g._cgroup_mem_limit_kb(root, proc)
        except (OSError, ValueError) as exc:
            got = f"raised {type(exc).__name__}"
        compared += 1
        if got != want_lim:
            mismatched += 1
            print(f"  mismatch {root}{rel}: gate {got!r} oracle {want_lim!r}")
    check("property: the gate's chain walk equals the oracle's memory limit on every accepted chain", mismatched, 0)
    check("property: at least 30 chains compared (the comparison ran)", compared >= 30, True)


# the CLI ceiling (B1: a cap may be lowered, never raised) is the host-derived cap: DRIVEN through main(), never a grep.
# The run is stopped right after B1 by the bound-run exceptions check, so "accepted at B1" is observable as that
# later refusal; a refusal AT B1 names the derived ceiling.
def _drive(cap_arg, derived):
    with tempfile.TemporaryDirectory() as td:
        batch = os.path.join(td, "batch.json")
        _w(batch, json.dumps({"binding": {}}))
        argv = ["--batch", batch, "--clean-checkout", td, "--out", os.path.join(td, "out"),
                "--baseline-repo", td, "--baseline-ref", "HEAD", "--shellcheck-exceptions", "not/the/canonical.tsv",
                "--shellcheck-memory-cap-mib", str(cap_arg)]
        real = g.default_mem_cap_mib
        g.default_mem_cap_mib = lambda mem_total_kb=None: derived
        err = io.StringIO()
        try:
            with contextlib.redirect_stderr(err):
                rc = g.main(argv)
        finally:
            g.default_mem_cap_mib = real
        msg = err.getvalue()
        if "a cap can be lowered, never raised" in msg:
            return rc, "refused-at-B1:" + msg.split("must be in ")[1].split(" ")[0]
        if "may only name the canonical" in msg:
            return rc, "passed-B1"
        return rc, "other:" + msg.strip()[:200]


check("CLI: a cap above the derived ceiling (100 -> 101) is refused at B1", _drive(101, 100), (2, "refused-at-B1:1..100"))
check("CLI: the derived ceiling itself is accepted at B1", _drive(100, 100), (2, "passed-B1"))
check("CLI: a lowered cap is accepted at B1", _drive(1, 100), (2, "passed-B1"))
check("CLI: 0 is refused at B1", _drive(0, 100), (2, "refused-at-B1:1..100"))

# review r5 finding: dispatch readiness of a BUILT pack checks the cap against the host-independent upper clamp. A pack
# linted with 8192 MiB on a large host is ready on a verifier whose own derived cap is smaller (it used to be refused).
sp = {"timeout_s": g.DEFAULT_SC_TIMEOUT, "exception_timeout_s": g.DEFAULT_EXCEPTION_TIMEOUT,
      "memory_cap_mib": g.DEFAULT_MEM_CAP_MIB, "max_lines": g.DEFAULT_MAX_LINES}
_real_fn = g.default_mem_cap_mib
g.default_mem_cap_mib = lambda mem_total_kb=None: 2457   # the verifier runs in a 4 GiB scope
try:
    check("readiness: an 8192 MiB pack is ready on a smaller verifier (no cross-host false refusal)",
          br._params_readiness({"shellcheck_params": dict(sp)}, dict(sp)), [])
    big = dict(sp, memory_cap_mib=g.DEFAULT_MEM_CAP_MIB + 1)
    r = br._params_readiness({"shellcheck_params": dict(big)}, dict(big))
    check("readiness: a cap above the upper clamp is still refused", len(r) == 1 and "memory_cap_mib" in r[0], True)
    zero = dict(sp, memory_cap_mib=0)  # host-limit: test-fixture zero cap is the refused case
    r = br._params_readiness({"shellcheck_params": dict(zero)}, dict(zero))
    check("readiness: a zero cap is refused", len(r) == 1 and "memory_cap_mib" in r[0], True)
finally:
    g.default_mem_cap_mib = _real_fn
print(f"precheck mem cap: {fails} failed")
sys.exit(1 if fails else 0)
