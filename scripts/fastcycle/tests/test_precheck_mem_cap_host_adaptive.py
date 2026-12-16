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
  RP-A the cgroup limit REPLACES MemTotal instead of min() (review r6 reviewer mutant, verbatim)
  RP-B a malformed cgroup value escapes the fallback (ValueError dropped from the except, reviewer mutant, verbatim)
  RP-C memory.high skipped while walking (reviewer mutant RP-C; its definition was not in the review artefacts, so it is
       reconstructed from its log, which shows the P-1/P-2 case returning 6291456 for 2097152, and disclosed as such)
  R7-P1..R7-P5 (own, review r7): StopIteration / IndexError / OSError dropped from the except, the cgroup cap applied
       only when it is SMALLER than 4 GiB, the upper clamp dropped
  R7-P6..R7-P8 (own, review r7 branch sweep): the walk's "no chain" exits return 0 instead of None, or the OSError
       of an unreadable /proc/self/cgroup escapes
  R8-P1 .. R8-P9 (review r8 F1/F9: every call site of the derived cap observed as MemoryMax=<n>M at the launcher boundary, the 19-digit
  refusal), R7-P9, R7-P10 (own, review r7 fallback table): a malformed limit value is skipped instead of raised, the floor of
       the derived cap is 0 instead of 1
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
    "RP-A": (SRC_PATH, "                mem_total_kb = min(mem_total_kb, cg)\n", "                mem_total_kb = cg\n"),
    "RP-B": (SRC_PATH, "        except (OSError, ValueError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n",
             "        except (OSError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n"),
    "RP-C": (SRC_PATH, "            if os.path.exists(fp):\n", '            if os.path.exists(fp) and f != "memory.high":\n'),
    "R7-P1": (SRC_PATH, "        except (OSError, ValueError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n",
              "        except (OSError, ValueError, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n"),
    "R7-P2": (SRC_PATH, "        except (OSError, ValueError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n",
              "        except (OSError, ValueError, StopIteration):\n            return FALLBACK_MEM_CAP_MIB\n"),
    "R7-P3": (SRC_PATH, "        except (OSError, ValueError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n",
              "        except (ValueError, StopIteration, IndexError):\n            return FALLBACK_MEM_CAP_MIB\n"),
    "R7-P4": (SRC_PATH, "            if cg is not None:\n", "            if cg is not None and cg < 4 * 1048576:\n"),  # host-limit: test-fixture R7-P4 mutant text (a 4 GiB cgroup limit threshold injected by the mutant)
    "R7-P5": (SRC_PATH, "    return max(1, min(DEFAULT_MEM_CAP_MIB, int(mem_total_kb) * 60 // 100 // 1024))",
              "    return max(1, int(mem_total_kb) * 60 // 100 // 1024)"),
    # review r7 branch sweep: the two "no chain found" exits of the walk (unreadable /proc/self/cgroup, no 0:: line)
    "R7-P6": (SRC_PATH, "    except OSError:\n        return None\n    if not rel:\n", "    except OSError:\n        return 0\n    if not rel:\n"),
    "R7-P7": (SRC_PATH, "    if not rel:\n        return None\n", "    if not rel:\n        return 0\n"),
    "R7-P8": (SRC_PATH, "    except OSError:\n        return None\n    if not rel:\n", "    except ValueError:\n        return None\n    if not rel:\n"),
    # review r7 fallback table: the malformed-value refusal of the walk, and the floor of the derived cap
    "R7-P9": (SRC_PATH, "                    if not v.isdigit() or len(v) > 18:   # >18 digits: hc_cg_walk (POSIX sh, int64) refuses too (review r8 F9, N13)\n                        raise ValueError(f\"{fp}: {v!r}\")\n",
              "                    if not v.isdigit() or len(v) > 18:   # >18 digits: hc_cg_walk (POSIX sh, int64) refuses too (review r8 F9, N13)\n                        continue\n"),
    "R7-P10": (SRC_PATH, "    return max(1, min(DEFAULT_MEM_CAP_MIB,", "    return max(0, min(DEFAULT_MEM_CAP_MIB,"),
    # review r8 F1: every call site of the derived cap, observed at the launcher boundary (MemoryMax=<n>M of every systemd-run argv)
    "R8-P1": (SRC_PATH, 'mem_cap = opts.get("mem_cap_mib") or default_mem_cap_mib()', 'mem_cap = opts.get("mem_cap_mib") or DEFAULT_MEM_CAP_MIB'),
    "R8-P2": (SRC_PATH, 'mem_cap = opts.get("mem_cap_mib") or default_mem_cap_mib()', 'mem_cap = default_mem_cap_mib()'),
    "R8-P3": (SRC_PATH, "cap_problem = _probe_cap(mem_cap)", "cap_problem = _probe_cap(DEFAULT_MEM_CAP_MIB)"),
    "R8-P4": (SRC_PATH, "version = _shellcheck_version(mem_cap) if", "version = _shellcheck_version(DEFAULT_MEM_CAP_MIB) if"),
    "R8-P5": (SRC_PATH, "lint = _make_lint(remaining, timeout, flag, mem_cap)", "lint = _make_lint(remaining, timeout, flag, DEFAULT_MEM_CAP_MIB)"),
    "R8-P6": (SRC_PATH, '"exception_timeout_s": ex_timeout, "memory_cap_mib": mem_cap,', '"exception_timeout_s": ex_timeout, "memory_cap_mib": DEFAULT_MEM_CAP_MIB,'),
    "R8-P7": (BR_PATH, '("memory cap (MiB)", None, "memory_cap_mib", gate.default_mem_cap_mib()),', '("memory cap (MiB)", None, "memory_cap_mib", gate.DEFAULT_MEM_CAP_MIB),'),
    "R8-P8": (SRC_PATH, "_capped_argv(_shellcheck_argv(flag), empty, mem_cap_mib)", "_capped_argv(_shellcheck_argv(flag), empty, DEFAULT_MEM_CAP_MIB)"),
    "R8-P9": (SRC_PATH, "if not v.isdigit() or len(v) > 18:", "if not v.isdigit():"),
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
# review r7 fallback table: the floor. 60% of 1000 kB is 0 MiB; the cap is never 0 (a zero cap would refuse every
# lint), it is floored at 1 MiB (R7-P10)
check("tiny 1000 kB host -> floored at 1 MiB, never 0", fn(1000), 1)  # host-limit: test-fixture simulated tiny host (kB)
live = fn()
check("live host value in range", isinstance(live, int) and 1 <= live <= g.DEFAULT_MEM_CAP_MIB, True)
with open("/proc/meminfo") as fh:
    tot = int([ln.split()[1] for ln in fh if ln.startswith("MemTotal:")][0])
check("live value never above 60% of live MemTotal", live * 1024 <= tot * 60 // 100 + 1024, True)


def _no_meminfo(path, *a, **k):
    if str(path) == "/proc/meminfo":
        raise OSError("simulated unreadable meminfo")
    return _real_open(path, *a, **k)


# the live (no-argument) call applies the cgroup chain limit. review r7 N1: the expected value is computed from the live
# MemTotal for EVERY host (the old check was vacuous below 4 GiB MemTotal): min(MemTotal, chain limit) * 60%, clamped
_real_cg = g._cgroup_mem_limit_kb


def _want(eff_kb):
    return max(1, min(g.DEFAULT_MEM_CAP_MIB, eff_kb * 60 // 100 // 1024))


try:
    for lim_kb in (4 * GIB_KB, GIB_KB, 512 * 1024, 1 << 40):   # host-limit: test-fixture simulated chain limits (kB)
        g._cgroup_mem_limit_kb = lambda *a, _l=lim_kb, **k: _l
        check(f"live call, chain limit {lim_kb} kB -> {_want(min(tot, lim_kb))} (live MemTotal {tot})", fn(), _want(min(tot, lim_kb)))
    g._cgroup_mem_limit_kb = lambda *a, **k: None
    check(f"live call, no chain limit -> {_want(tot)}", fn(), _want(tot))
finally:
    g._cgroup_mem_limit_kb = _real_cg


# review r7 N1 (RP-A): a chain limit LARGER than MemTotal never raises the cap (min, not replace). The meminfo read is fed
# a fixed 2 GiB MemTotal so the case is exact on any host; the chain reports 64 GiB.
def _fake_meminfo(text):
    def _open(path, *a, **k):
        if str(path) == "/proc/meminfo":
            return io.StringIO(text)
        return _real_open(path, *a, **k)
    return _open


def _call(meminfo_text, cg_fn):
    g._cgroup_mem_limit_kb = cg_fn
    builtins.open = _fake_meminfo(meminfo_text)
    try:
        return fn()
    except Exception as exc:  # an escaping exception is the defect itself, reported as a value
        return f"raised {type(exc).__name__}"
    finally:
        builtins.open = _real_open
        g._cgroup_mem_limit_kb = _real_cg


def _raises(exc):
    def _f(*a, **k):
        raise exc
    return _f


MI2 = "MemTotal:        2097152 kB\nMemFree:          100 kB\n"   # host-limit: test-fixture simulated 2 GiB MemTotal
check("RP-A chain limit 64 GiB above MemTotal 2 GiB -> 60% of 2 GiB = 1228", _call(MI2, lambda *a, **k: 64 * GIB_KB), 1228)  # host-limit: test-fixture case label naming the simulated MemTotal
check("RP-A chain limit 1 GiB below MemTotal 2 GiB -> 614", _call(MI2, lambda *a, **k: GIB_KB), 614)  # host-limit: test-fixture case label naming the simulated MemTotal
check("chain limit None -> MemTotal 2 GiB -> 1228", _call(MI2, lambda *a, **k: None), 1228)  # host-limit: test-fixture case label naming the simulated MemTotal
MI64 = "MemTotal:       67108864 kB\n"   # host-limit: test-fixture simulated 64 GiB MemTotal
check("chain limit 8 GiB below MemTotal 64 GiB -> 4915", _call(MI64, lambda *a, **k: 8 * GIB_KB), 4915)  # host-limit: test-fixture case label naming the simulated MemTotal
# review r7 N1 (RP-B) and the enumerated error branches: every unreadable or malformed input gives the FALLBACK, exactly
check("RP-B malformed chain value (ValueError) -> FALLBACK", _call(MI2, _raises(ValueError("garbage"))), g.FALLBACK_MEM_CAP_MIB)
check("unreadable chain file (OSError) -> FALLBACK", _call(MI2, _raises(OSError("denied"))), g.FALLBACK_MEM_CAP_MIB)
check("MemTotal not a number (ValueError) -> FALLBACK", _call("MemTotal: lots kB\n", lambda *a, **k: None), g.FALLBACK_MEM_CAP_MIB)
check("no MemTotal line (StopIteration) -> FALLBACK", _call("MemFree: 1 kB\n", lambda *a, **k: None), g.FALLBACK_MEM_CAP_MIB)
check("MemTotal without a value (IndexError) -> FALLBACK", _call("MemTotal:\n", lambda *a, **k: None), g.FALLBACK_MEM_CAP_MIB)
check("FALLBACK is exactly 1024 MiB (documented value)", g.FALLBACK_MEM_CAP_MIB, 1024)   # host-limit: test-fixture documented fallback
check("a huge MemTotal is clamped to DEFAULT (8192)", fn(1 << 50), 8192)   # host-limit: test-fixture simulated huge host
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
    # review r7 branch sweep (R7-P6..P8): the walk's two "no chain" exits return exactly None (no limit), never 0 and
    # never an escaping OSError: an unreadable /proc/self/cgroup, and a cgroup file without a v2 "0::" line
    try:
        got = g._cgroup_mem_limit_kb(cg, os.path.join(td, "no-such-proc-file"))
    except Exception as exc:
        got = f"raised {type(exc).__name__}"
    check("unreadable /proc/self/cgroup -> None (no limit), exactly", got, None)
    _w(os.path.join(td, "proc_v1"), "12:memory:/app.slice\n")
    check("no 0:: line (cgroup v1 only) -> None, exactly", g._cgroup_mem_limit_kb(cg, os.path.join(td, "proc_v1")), None)
    _w(os.path.join(td, "proc_empty_rel"), "0::\n")
    check("0:: line with an empty path -> None, exactly", g._cgroup_mem_limit_kb(cg, os.path.join(td, "proc_empty_rel")), None)
    _w(os.path.join(cg, "app.slice", "memory.max"), str(4 * GIB) + "\n")  # host-limit: test-fixture simulated cgroup limit (restored)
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
    # review r7 N13: TWO implementations of the walk exist (this Python one and hc_cg_walk in scripts/lib/host_capacity.sh;
    # a Python module cannot source the POSIX sh library without a subprocess per call). Besides the shared oracle, the
    # two are compared DIRECTLY on the same generated chains: hc_cg_walk's memory-limit field must equal this walk's.
    hc_lib = os.path.join(HERE, "..", "..", "lib", "host_capacity.sh")
    direct = differ = 0
    for line in buf.getvalue().splitlines():
        root, rel = line.split("\t")
        r = subprocess.run(["sh", "-c", '. "$1"; hc_cg_walk "$2" "$3" memory', "_", hc_lib, root, rel],
                           capture_output=True, text=True, timeout=60)   # host-limit: test-fixture bound of one sh walk
        if r.returncode != 0:
            continue   # the shell walk refuses (e.g. memory.current missing): this walk does not read it, out of scope
        sh_lim = r.stdout.split()[0]
        sh_lim = None if sh_lim == "max" else int(sh_lim)
        _w(proc, "0::" + rel + "\n")
        try:
            py_lim = g._cgroup_mem_limit_kb(root, proc)
        except (OSError, ValueError) as exc:
            py_lim = f"raised {type(exc).__name__}"
        direct += 1
        if py_lim != sh_lim:
            differ += 1
            print(f"  direct mismatch {root}{rel}: python {py_lim!r} hc_cg_walk {sh_lim!r}")
    check("N13: the Python walk equals hc_cg_walk's memory limit on every chain both accept", differ, 0)
    check("N13: at least 30 chains compared directly", direct >= 30, True)
    # review r8 F9: the shell library holds integers in int64 (<= 18 digits) and REFUSES a longer limit; the Python walk used to
    # accept it. Both now refuse (Python raises ValueError, which default_mem_cap_mib turns into the small fallback).
    with tempfile.TemporaryDirectory() as long_td:
        lroot = os.path.join(long_td, "cg")
        _w(os.path.join(lroot, "a", "memory.max"), "9223372036854771712\n")    # 19 digits, the cgroup v1 'unlimited' page-aligned value
        _w(os.path.join(lroot, "a", "memory.current"), "1\n")
        lproc = os.path.join(long_td, "proc")
        _w(lproc, "0::/a\n")
        try:
            py_long = g._cgroup_mem_limit_kb(lroot, lproc)
        except ValueError:
            py_long = "refused"
        rr = subprocess.run(["sh", "-c", '. "$1"; hc_cg_walk "$2" "$3" memory', "_", hc_lib, lroot, "/a"], capture_output=True, text=True, timeout=60)  # host-limit: test-fixture bound of one sh walk
        check("N13/F9: a 19-digit memory.max is refused by the Python walk", py_long, "refused")
        check("N13/F9: a 19-digit memory.max is refused by hc_cg_walk too (rc != 0)", rr.returncode != 0, True)
        saved_cg = g._cgroup_mem_limit_kb
        g._cgroup_mem_limit_kb = lambda *a_, **k_: saved_cg(lroot, lproc)
        try:
            check("N13/F9: default_mem_cap_mib turns the refused limit into the small fallback", g.default_mem_cap_mib(), g.FALLBACK_MEM_CAP_MIB)
        finally:
            g._cgroup_mem_limit_kb = saved_cg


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

# review r8 F1: the cap is observed where it is USED. check_shellcheck is driven with the launcher (subprocess.run) replaced by
# a recorder that returns what a real systemd-run scope would report; the cap that reaches the probe, the version call and
# the lint call is read back from each argv's MemoryMax=<n>M, and the cap recorded in the evidence must equal it.
def _launcher_caps(opts, derived):
    calls = []

    def fake(argv, *a, **k):
        calls.append(list(argv))
        mc = [x for x in argv if isinstance(x, str) and x.startswith("MemoryMax=")]
        out = b""
        if mc and argv[-3:-1] == ["sh", "-c"]:
            out = str(int(mc[0][10:-1]) * 1024 * 1024).encode()   # the probe reads its own scope's memory.max back
        elif "shellcheck" in argv and "--version" not in argv:
            out = b'{"comments": []}'
        return subprocess.CompletedProcess(argv, 0, stdout=out, stderr=b"")
    saved = (g._have, g.subprocess.run, g.default_mem_cap_mib, os.getcwd())
    with tempfile.TemporaryDirectory() as td:
        _w(os.path.join(td, "a.sh"), "#!/bin/sh\necho hi\n")
        try:
            os.chdir(td)
            g._have = lambda name: True
            g.subprocess.run = fake
            g.default_mem_cap_mib = lambda mem_total_kb=None: derived
            res = g.check_shellcheck(td, {"files": ["a.sh"], "note": ""}, opts=opts)
        finally:
            g._have, g.subprocess.run, g.default_mem_cap_mib = saved[0], saved[1], saved[2]
            os.chdir(saved[3])
    caps = [int(x[10:-1]) for c in calls for x in c if isinstance(x, str) and x.startswith("MemoryMax=")]
    return caps, (res["evidence"].get("tool") or {}).get("memory_cap_mib")


check("F1 call site: no option -> the DERIVED cap reaches probe, version and lint, and the evidence", _launcher_caps({}, 321), ([321, 321, 321], 321))
check("F1 call site: a given option wins over the derived cap at all three launcher calls", _launcher_caps({"mem_cap_mib": 77}, 321), ([77, 77, 77], 77))
check("F1 call site: an option of 0 or None means 'not given' -> derived", (_launcher_caps({"mem_cap_mib": 0}, 55), _launcher_caps({"mem_cap_mib": None}, 55)), (([55, 55, 55], 55), ([55, 55, 55], 55)))
check("F1 call site: the derived upper ceiling (8192) is handed through unchanged", _launcher_caps({}, 8192), ([8192, 8192, 8192], 8192))
check("F1 call site: a small derived cap (1 MiB floor) is handed through, never raised", _launcher_caps({}, 1), ([1, 1, 1], 1))

# the cache-staleness default (precheck_pack_build_run._params_mismatch): a pack built with this host's derived cap is not stale,
# one built with any other cap is. The builder's default is the derived cap, never the upper clamp.
def _mismatch(cap, derived):
    tool = {"timeout_s": g.DEFAULT_SC_TIMEOUT, "exception_timeout_s": g.DEFAULT_EXCEPTION_TIMEOUT, "memory_cap_mib": cap, "max_lines": g.DEFAULT_MAX_LINES}
    saved = g.default_mem_cap_mib
    g.default_mem_cap_mib = lambda mem_total_kb=None: derived
    try:
        return br._params_mismatch({"checks": [{"check": "shellcheck", "evidence": {"tool": tool}}]}, None, None)
    finally:
        g.default_mem_cap_mib = saved


check("F1 call site: a pack built with this host's derived cap (100) is not stale", _mismatch(100, 100), [])
r_ = _mismatch(g.DEFAULT_MEM_CAP_MIB, 100)
check("F1 call site: a pack built with the upper clamp on a 100 MiB-derived host is stale (names the memory cap)", len(r_) == 1 and "memory cap" in r_[0], True)

print(f"precheck mem cap: {fails} failed")
sys.exit(1 if fails else 0)
